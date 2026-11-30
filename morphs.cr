require "json"

module JeepneyJam
  module Characters
    # Fully morphing crowd locals, as in a character creator. Each sex has
    # one person model (`people_<sex>.glb`) whose every piece (the welded
    # head-and-body skin split into `body~<covers>` chunks, eyes, clothes,
    # hair, hands, feet) is skinned to the rig and carries the same morph
    # targets: face fields and body sliders. `people.json` holds per sex the
    # target rules, the face-field and body-slider distributions, the elder
    # and heavy overrides and the skeleton's pivots with each target's pivot
    # deltas, so every person also gets their own skeleton.
    #
    # Until those files exist the prototype assets stand in: the morphing
    # body alone (`bodies_<sex>.glb`, `bodies.json`), the separate morphing
    # head (`heads_<sex>.glb`, `heads.json`) seated on the morphed head pivot,
    # and clothes, hands and feet taken rigidly from a crowd body.
    #
    # A person is built from their values: body sliders, face fields and
    # skin (skin.cr), either fixed by a profile (profiles.cr; the special
    # roles) or sampled from the look's stable hash (stature and weight
    # follow the look's height and girth). They are blended into the chosen
    # pieces and given an ink hull, colliders and bind matrices from their
    # own morphed pivots.
    module Morphs
      # How a source's pieces follow the person.
      enum Follow
        # Moved by the morph targets (people pieces, the prototype body).
        Morph
        # A stand-in piece from a baked crowd body: each vertex moves with
        # its bones' pivots, from the source's rest pivots to the person's.
        Rigid
        # The prototype's separate morphing head: blended, scaled by the
        # person's head scale and seated on their head pivot.
        Head
      end

      # Per-vertex ink kinds, as `Shape.ink_scale` takes them.
      INK_KINDS = {:body, :face, :hand}

      # One sex's base: the person model, the target names every piece's
      # target slots index, the sampling spec and the pivot deltas.
      class Base
        getter female : Bool
        getter model : Model
        # The prototype's separate head model (nil once `people_*` exists).
        getter head : Model?
        getter names : Array(String)
        getter spec : Heads::Spec
        # Per target slot, how far each bone's pivot moves at weight 1.
        getter deltas : Array(Array(V)?)
        @layouts = {} of String => Layout

        # Layouts hold about half a megabyte of shared streams each and most
        # outfits are near-unique, so only a few are kept beyond live people.
        LAYOUT_CACHE = 16

        def initialize(@female, @model, @names, @spec, @deltas, @head = nil)
        end

        # Whether this is the final single-model asset (not the prototype).
        def people? : Bool
          @head.nil?
        end

        # The rest pivots for a set of target weights: base + sum of w * delta.
        def pivots(weights : Array(Float32)) : Array(V)
          xs = Array(Float32).new(BONES.size * 3, 0_f32)
          BONES.size.times do |b|
            p = @model.pivots[b]
            xs[b * 3], xs[b * 3 + 1], xs[b * 3 + 2] = p.x, p.y, p.z
          end
          @deltas.each_with_index do |bones, t|
            next unless bones
            w = weights[t]? || 0_f32
            next if w.abs < Heads::MIN_WEIGHT
            bones.each_with_index do |d, b|
              xs[b * 3] += w * d.x
              xs[b * 3 + 1] += w * d.y
              xs[b * 3 + 2] += w * d.z
            end
          end
          Array(V).new(BONES.size) { |b| V.new(xs[b * 3], xs[b * 3 + 1], xs[b * 3 + 2]) }
        end

        # The shared, look-independent geometry for one outfit (least
        # recently used, like the baked shapes).
        def layout(outfit : Outfit) : Layout
          stand_in = Characters.load(outfit.model)
          chosen = outfit.pieces
          own = people? ? @model.resolve(chosen) : @model.pieces.keys.sort
          missing = people? ? chosen.reject { |c| @model.piece?(c) } : chosen
          set = missing.to_set
          borrowed = stand_in.pieces.keys.select { |k| !k.starts_with?("body~") && set.includes?(k.split('#').first) }.sort
          key = "#{outfit.model}|#{own.join(',')}|#{borrowed.join(',')}"
          if cached = @layouts.delete(key)
            return @layouts[key] = cached
          end
          @layouts.shift if @layouts.size >= LAYOUT_CACHE
          sources = [{@model, Follow::Morph, own}]
          if head = @head
            sources << {head, Follow::Head, head.pieces.keys.sort}
          end
          sources << {stand_in, Follow::Rigid, borrowed}
          @layouts[key] = Layout.new(sources)
        end

        def cached_layouts : Int32
          @layouts.size
        end
      end

      # One entry of a layout: a primitive placed at `start` in the person's
      # vertex list.
      record Entry, prim : Primitive, follow : Follow, rest : Array(V), start : Int32

      # Look-independent data for one set of pieces: where each primitive's
      # vertices go; per part (one per material source, plus the hair cards)
      # the shared UV, index and skin streams and the ink hull's triangles;
      # and per vertex its region, collider bone, ink kind and weld group.
      #
      # A part's ink hull reuses the part's vertex range and skin binding:
      # it is the part's inked triangles with flipped winding over a copy of
      # its positions pushed outward, so only positions are per person.
      class Layout
        # A draw's vertex range, shared streams and ink hull triangles.
        record Part, start : Int32, count : Int32, material : G::Material3D, uvs : G::Stream(Float32),
          indices : G::Stream(UInt32), binding : G::SkinBinding3D, triangles : Int32, hull : G::Stream(UInt32)?

        getter entries = [] of Entry
        getter parts = [] of Part
        getter regions = [] of String
        getter region_of = [] of UInt8
        getter count = 0
        # Per vertex, the bone whose collider it shapes, else -1.
        getter bones = [] of Int8
        # Per vertex, its weld group and ink kind (an INK_KINDS index, or
        # 255 for a vertex with no ink).
        getter weld = [] of Int32
        getter ink = [] of UInt8
        getter groups = 0

        def initialize(sources : Array(Tuple(Model, Follow, Array(String))))
          opaque = [] of Tuple(Model, Follow, Array(Tuple(String, Primitive)))
          cards = [] of Tuple(Model, Follow, String, Primitive)
          weld_bases = {} of String => Int32
          sources.each do |(model, follow, names)|
            next if names.empty?
            unless weld_bases.has_key?(model.name)
              weld_bases[model.name] = @groups
              @groups += model.weld!
            end
            list = [] of Tuple(String, Primitive)
            names.each do |name|
              model.pieces[name]?.try &.each do |prim|
                if prim.material == CARDS
                  cards << {model, follow, name, prim}
                else
                  list << {name, prim}
                end
              end
            end
            opaque << {model, follow, list}
          end
          opaque.each do |(model, follow, list)|
            add_part(model.material, list.map { |(name, prim)| {model, follow, name, prim} }, weld_bases)
          end
          add_part(Characters.hair_cards, cards, weld_bases)
        end

        private def add_part(material : G::Material3D, prims : Array(Tuple(Model, Follow, String, Primitive)),
                             weld_bases : Hash(String, Int32)) : Nil
          return if prims.empty?
          from = @count
          vertices = prims.sum(&.[3].vertex_count)
          corners = prims.sum(&.[3].indices.size)
          uvs = Array(Float32).new(vertices * 2)
          joints = Array(UInt32).new(vertices * 4)
          weights = Array(Float32).new(vertices * 4)
          indices = Array(UInt32).new(corners)
          hull = Array(UInt32).new(corners)
          prims.each do |(model, follow, name, prim)|
            start = @count
            local = (start - from).to_u32
            @entries << Entry.new(prim, follow, model.pivots, start)
            region = @regions.index(prim.material) || (@regions << prim.material; @regions.size - 1)
            kind = name.starts_with?("head") ? 1_u8 : (name.starts_with?("hand_") ? 2_u8 : 0_u8)
            skin = name.starts_with?("body")
            body = skin || name.starts_with?("head") || name.starts_with?("top_") ||
                   name.starts_with?("bottom_") || name.starts_with?("feet_") || name.starts_with?("hand_")
            inked = !name.ends_with?("#noink") && !NO_INK.includes?(prim.material)
            bones = prim.bones
            weld_base = weld_bases[model.name]
            prim.vertex_count.times do |v|
              @region_of << region.to_u8
              @bones << (body ? bones[v] : -1_i8)
              @weld << weld_base + prim.weld[v]
              # Welded skin: what rides the head is face.
              @ink << (inked ? (skin && bones[v] == People::HEAD ? 1_u8 : kind) : 255_u8)
            end
            uvs.concat(prim.uvs)
            joints.concat(prim.joints)
            weights.concat(prim.weights)
            ip = prim.indices.to_unsafe
            prim.indices.size.times { |i| indices << ip[i] + local }
            if inked
              (prim.indices.size // 3).times { |t| hull.push(ip[t * 3] + local, ip[t * 3 + 2] + local, ip[t * 3 + 1] + local) }
            end
            @count += prim.vertex_count
          end
          @parts << Part.new(from, @count - from, material, G::Stream(Float32).new(uvs), G::Stream(UInt32).new(indices),
            G::SkinBinding3D.new(joints, weights), indices.size // 3, hull.empty? ? nil : G::Stream(UInt32).new(hull))
        end

        # One person: their target weights, morphed pivots, head scale (the
        # prototype's separate head) and a toon code per region.
        def build(weights : Array(Float32), pivots : Array(V), head_scale : Float32,
                  codes : Array(StaticArray(Float32, 4))) : Character
          positions = Array(Float32).new(@count * 3, 0_f32)
          normals = Array(Float32).new(@count * 3, 0_f32)
          pp = positions.to_unsafe
          np = normals.to_unsafe
          @entries.each do |e|
            p = e.prim
            n = p.vertex_count
            o = e.start * 3
            (pp + o).copy_from(p.positions.to_unsafe, n * 3)
            (np + o).copy_from(p.normals.to_unsafe, n * 3)
            moved = false
            p.targets.each { |(slot, target)| moved = target.add(positions, normals, e.start, weights[slot]) || moved }
            Heads.normalize(normals, e.start, n) if moved
            case e.follow
            when .rigid?
              Layout.follow_pivots(pp + o, p, e.rest, pivots)
            when .head?
              seat = pivots[People::HEAD]
              rest = e.rest[People::HEAD]
              n.times do |v|
                q = pp + o + v * 3
                q[0] = (q[0] - rest.x) * head_scale + seat.x
                q[1] = (q[1] - rest.y) * head_scale + seat.y
                q[2] = (q[2] - rest.z) * head_scale + seat.z
              end
            end
          end
          colors = Array(Float32).new(@count * 4, 0_f32)
          cp = colors.to_unsafe
          @region_of.each_with_index do |r, v|
            code = codes[r]
            4.times { |c| cp[v * 4 + c] = code[c] }
          end
          # Streams copy what they are given, so these views need not outlive the build.
          view = ->(array : Array(Float32), part : Part, width : Int32) do
            G::Stream(Float32).new(array.to_unsafe.to_slice(array.size)[part.start * width, part.count * width])
          end
          hull_normals = @parts.any?(&.hull) ? inked(normals) : normals
          layers = [] of Character::Layer
          @parts.each do |part|
            mesh = G::Mesh3D.new(view.call(positions, part, 3), part.indices, uvs: part.uvs,
              normals: view.call(normals, part, 3), colors: view.call(colors, part, 4))
            layers << Character::Layer.new(mesh, part.binding, part.material)
            if hull = part.hull
              layers << Character::Layer.new(G::Mesh3D.new(view.call(positions, part, 3), hull,
                normals: view.call(hull_normals, part, 3)), part.binding, Paint::INK)
            end
          end
          triangles = @parts.sum { |p| p.material == Characters.hair_cards ? 0 : p.triangles }
          Character.new(layers, pivots, bounds(positions, pivots), triangles)
        end

        # Moves a stand-in primitive's vertices from its source's rest
        # pivots to the person's: each by its bones' pivot offsets, weighted.
        def self.follow_pivots(q : Pointer(Float32), p : Primitive, rest : Array(V), pivots : Array(V)) : Nil
          dx = StaticArray(Float32, 11).new(0_f32)
          dy = StaticArray(Float32, 11).new(0_f32)
          dz = StaticArray(Float32, 11).new(0_f32)
          BONES.size.times do |b|
            d = pivots[b] - rest[b]
            dx[b], dy[b], dz[b] = d.x, d.y, d.z
          end
          jp = p.joints.to_unsafe
          wp = p.weights.to_unsafe
          p.vertex_count.times do |v|
            x = y = z = 0_f32
            4.times do |s|
              w = wp[v * 4 + s]
              next if w == 0
              j = jp[v * 4 + s]
              x += w * dx[j]
              y += w * dy[j]
              z += w * dz[j]
            end
            q[v * 3] += x
            q[v * 3 + 1] += y
            q[v * 3 + 2] += z
          end
        end

        # The ink shell's normals, as `Shape.hull` builds them: averaged over
        # each weld group and scaled by the group's mean width (thinned across
        # the face and on hands). Vertices without ink get a zero normal.
        def inked(normals : Array(Float32)) : Array(Float32)
          count = @count
          sums = Array(Float32).new(@groups * 3, 0_f32)
          scale = Array(Float32).new(@groups, 0_f32)
          tally = Array(Int32).new(@groups, 0)
          sp = sums.to_unsafe
          np = normals.to_unsafe
          grp = @weld.to_unsafe
          kinds = @ink.to_unsafe
          count.times do |i|
            next if kinds[i] == 255
            g = grp[i] * 3
            o = i * 3
            sp[g] += np[o]
            sp[g + 1] += np[o + 1]
            sp[g + 2] += np[o + 2]
          end
          count.times do |i|
            next if kinds[i] == 255
            g = grp[i]
            o = g * 3
            if tally[g] == 0
              length = ::Math.sqrt(sp[o] * sp[o] + sp[o + 1] * sp[o + 1] + sp[o + 2] * sp[o + 2])
              length = 1_f32 if length < 1e-6
              sp[o] /= length
              sp[o + 1] /= length
              sp[o + 2] /= length
            end
            scale[g] += Shape.ink_scale(INK_KINDS[kinds[i]], sp[o + 2])
            tally[g] += 1
          end
          hull_normals = Array(Float32).new(count * 3, 0_f32)
          hp = hull_normals.to_unsafe
          count.times do |i|
            next if kinds[i] == 255
            g = grp[i]
            w = scale[g] / tally[g]
            o = i * 3
            3.times { |c| hp[o + c] = sp[g * 3 + c] * w }
          end
          hull_normals
        end

        # Rest-pose bounds of the body per bone relative to the person's pivots.
        def bounds(positions : Array(Float32), pivots : Array(V)) : Array(Tuple(V, V)?)
          lo = Array(Float32).new(BONES.size * 3, Float32::INFINITY)
          hi = Array(Float32).new(BONES.size * 3, -Float32::INFINITY)
          pp = positions.to_unsafe
          @bones.each_with_index do |b, v|
            next if b < 0
            pivot = pivots[b]
            o = b * 3
            x = pp[v * 3] - pivot.x
            y = pp[v * 3 + 1] - pivot.y
            z = pp[v * 3 + 2] - pivot.z
            lo[o] = x if x < lo[o]
            lo[o + 1] = y if y < lo[o + 1]
            lo[o + 2] = z if z < lo[o + 2]
            hi[o] = x if x > hi[o]
            hi[o + 1] = y if y > hi[o + 1]
            hi[o + 2] = z if z > hi[o + 2]
          end
          Array(Tuple(V, V)?).new(BONES.size) do |b|
            o = b * 3
            lo[o].finite? ? {V.new(lo[o], lo[o + 1], lo[o + 2]), V.new(hi[o], hi[o + 1], hi[o + 2])} : nil
          end
        end
      end

      # Stature and weight follow the look: its height (0.88..1.06) and girth
      # (0.85..1.35, uniform) as standard scores on the sliders' distributions.
      HEIGHT_MEAN =  0.97_f32
      HEIGHT_SD   = 0.052_f32
      GIRTH_MEAN  =   1.1_f32
      GIRTH_SD    = 0.144_f32
      # Body age a local without grey hair stays under.
      YOUNG_AGE = 0.6_f32

      # Body slider and face field values for a look: drawn from its stable
      # hash, with stature and weight from its height and girth, the elder
      # and heavy overrides, and age pinned high for elders.
      def self.values(base : Base, look : Look) : Hash(String, Float32)
        spec = base.spec
        seed = Heads.seed(look)
        elder = look.hair == ELDER_HAIR
        fixed = {} of String => Float32
        if f = spec.fields["stature"]?
          fixed["stature"] = (f.mean + f.sd * (look.height - HEIGHT_MEAN) / HEIGHT_SD).clamp(f.lo, f.hi)
        end
        if f = spec.fields["weight"]?
          fixed["weight"] = (f.mean + f.sd * (look.girth - GIRTH_MEAN) / GIRTH_SD).clamp(f.lo, f.hi)
        end
        if (f = spec.fields["age"]?) && f.hi.finite?
          u = ((seed >> 40) & 0xffff).to_f32 / 65535_f32
          if elder
            low = {f.mean + 1.5_f32 * f.sd, f.hi}.min
            fixed["age"] = low + (f.hi - low) * u
          end
        end
        values = spec.sample(seed, elder, Heads.heaviness(look.girth), fixed)
        if !elder && (age = values["age"]?)
          values["age"] = {age, YOUNG_AGE}.min
        end
        values.merge!(Skin.sample(seed))
        Prototype.adjust(values, base.female) unless base.people?
        values
      end

      # A fixed person's values: every field and slider at its population
      # mean, then the profile's own values (clamped to each field's range).
      def self.values(base : Base, profile : Profile) : Hash(String, Float32)
        spec = base.spec
        values = {} of String => Float32
        spec.fields.each { |name, f| values[name] = f.mean }
        profile.values.each do |name, v|
          values[name] = (f = spec.fields[name]?) ? v.clamp(f.lo, f.hi) : v
        end
        Prototype.adjust(values, base.female) unless base.people?
        values
      end

      # A person's character: blended from their values (a profile's, else
      # sampled from the look) and rigged on their own pivots.
      def self.character(base : Base, look : Look, outfit : Outfit, profile : Profile? = nil) : Character
        values = profile ? values(base, profile) : values(base, look)
        weights = base.spec.weights(base.names, values)
        pivots = base.pivots(weights)
        layout = base.layout(outfit)
        # Skin colour comes from their values (the look's own for older profiles).
        look = look.copy_with(skin: Skin.hex(values) || look.skin)
        codes = layout.regions.map { |r| Paint.code(Characters.material(r, look, outfit.shirt2)).not_nil! }
        head_scale = base.people? ? 1_f32 : Prototype.head_scale(values, base.female)
        layout.build(weights, pivots, head_scale, codes)
      end

      @@bases = {} of Bool => Base?

      # The morphing base for a sex, loaded once: `people_<sex>.glb` with
      # `people.json` when present, else the prototype bodies and heads; nil
      # when neither is there (locals then wear baked crowd bodies).
      def self.base(female : Bool) : Base?
        return @@bases[female] if @@bases.has_key?(female)
        @@bases[female] = load(female)
      end

      # Replaces (or with nil, forgets) a sex's base, dropping cached
      # characters built from the old one. For specs.
      def self.base=(pair : Tuple(Bool, Base?))
        female, base = pair
        if base
          @@bases[female] = base
        else
          @@bases.delete(female)
        end
        Characters.forget_characters
      end

      def self.cache_report : String
        "morphs=#{@@bases.count { |_, b| b }} layouts=#{@@bases.sum { |_, b| b.try(&.cached_layouts) || 0 }}"
      end

      def self.load(female : Bool) : Base?
        sex = female ? "female" : "male"
        people = File.join(ASSETS, "people_#{sex}.glb")
        if File.exists?(people) && (json = section(File.join(ASSETS, "people.json"), sex))
          model = GLB.load(people, "people_#{sex}")
          model.atlas = Characters.atlas(File.join(ASSETS, "people_#{sex}.png"))
          spec = Heads::Spec.parse(json)
          Base.new(female, model, model.target_names, spec, pivot_deltas(json, model.target_names))
        else
          Prototype.load(female)
        end
      end

      # A sex's entry in a JSON file of `male`/`female` sections, or nil.
      def self.section(path : String, sex : String) : JSON::Any?
        return nil unless File.exists?(path)
        json = JSON.parse(File.read(path))
        json[sex]? || json[sex[0].to_s]?
      end

      # Per target name, how far each bone's pivot moves at weight 1:
      # `pivots.deltas` (people.json) or `pivot_deltas` (bodies.json).
      def self.pivot_deltas(json : JSON::Any, names : Array(String)) : Array(Array(V)?)
        deltas = json["pivots"]?.try(&.["deltas"]?) || json["pivot_deltas"]?
        names.map do |name|
          next nil unless entry = deltas.try(&.[name]?)
          BONES.map do |bone|
            d = entry[bone]?.try(&.as_a.map { |x| (x.as_f? || x.as_i64?.try(&.to_f64) || 0.0).to_f32 })
            d ? V.new(d[0], d[1], d[2]) : V.new
          end
        end
      end

      # The prototype assembly: the morphing body (`bodies_<sex>.glb`) and
      # the separate morphing head (`heads_<sex>.glb`), whose target and
      # field names are prefixed `face:` where they would clash. Goes away
      # with `people_*`.
      module Prototype
        PREFIX = "face:"
        # Reference body measurements from art/builder.py (REF_MALE, REF_FEMALE).
        HEIGHT = {false => 1.68_f32, true => 1.57_f32}
        NECK   = {false => 0.057_f32, true => 0.05_f32}

        def self.load(female : Bool) : Base?
          sex = female ? "female" : "male"
          path = File.join(ASSETS, "bodies_#{sex}.glb")
          head_path = File.join(ASSETS, "heads_#{sex}.glb")
          return nil unless File.exists?(path) && File.exists?(head_path)
          return nil unless (json = Morphs.section(File.join(ASSETS, "bodies.json"), sex))
          body = GLB.load(path, "bodies_#{sex}")
          head = GLB.load(head_path, "heads_#{sex}")
          # Rename the head's node so it inks and collides as a head.
          head = Model.new(head.name, head.pivots, head.pieces.transform_keys { |k| "head_morph#{k.lchop("head")}" },
            head.target_names.map { |n| PREFIX + n })
          head.atlas = Characters.atlas(File.join(ASSETS, "heads_#{sex}.png"))
          offset = body.target_names.size
          head.pieces.each_value { |prims| prims.each { |p| p.targets = p.targets.map { |(slot, t)| {slot + offset, t} } } }
          names = body.target_names + head.target_names
          spec = Heads::Spec.parse(json)
          if face = Morphs.section(File.join(ASSETS, "heads.json"), sex)
            spec = spec.merge(Heads::Spec.parse(face).prefixed(PREFIX))
          end
          Base.new(female, body, names, spec, Morphs.pivot_deltas(json, names), head)
        end

        # The head's neck follows the body's (art/builder.py `body_build`).
        def self.adjust(values : Hash(String, Float32), female : Bool) : Nil
          w = values["weight"]? || 0_f32
          m = values["muscle"]? || 0_f32
          n = values["neck"]? || 0_f32
          values[PREFIX + "neck"] = NECK[female] * (1 + 0.1_f32 * w + 0.07_f32 * m + 0.06_f32 * n)
        end

        # The separate head's scale for a body (art/builder.py `body_build`).
        def self.head_scale(values : Hash(String, Float32), female : Bool) : Float32
          k = (values["stature"]? || HEIGHT[female]) / HEIGHT[female]
          (female ? 0.96_f32 : 1_f32) * k ** 0.25_f32
        end
      end
    end
  end
end
