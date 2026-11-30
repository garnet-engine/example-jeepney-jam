require "json"
require "./kit"
require "./parts"
require "./actors"
require "./png"
require "./heads"
require "./morphs"
require "./skin"
require "./profiles"

module JeepneyJam
  # Sculpted, skinned people. The models are authored by `art/characters.py`
  # (Blender) and exported as glTF binaries into `assets/characters/`. Each file
  # holds the eleven-bone person rig and many named pieces (body chunks, heads,
  # hair, tops, bottoms, footwear, hats, props). A Look picks a model and a set
  # of pieces, recolours the shared materials and skins them to the rig.
  # Everyone is morphed per person from one model per sex (morphs.cr): crowd
  # locals from values sampled from their look, special roles from fixed
  # profiles (profiles.cr).
  module Characters
    # iOS bundles the models in the app's `characters` folder next to the executable.
    ASSETS = ENV["JEEPNEY_JAM_CHARACTERS"]? || {% if flag?(:ios) %}File.join(File.dirname(Process.executable_path || "."), "characters"){% elsif flag?(:wasm32) %}"/assets/characters"{% else %}"#{__DIR__}/assets/characters"{% end %}
    BONES  = %w(pelvis torso head arm_l forearm_l arm_r forearm_r thigh_l shin_l thigh_r shin_r)
    PARENT = [nil, 0, 1, 1, 3, 1, 5, 0, 7, 0, 9]
    # People's outline is the world's screen-space ink (`Paint::INK`), thinned
    # across the face (0.35x) and on hands (0.6x) so close-ups don't look heavy.
    INK_FACE  =  0.35_f32
    INK_HAND  =   0.6_f32
    NO_INK    = {"eyes_white", "eyes_dark", "mouth", "iris", "hair_card"}
    # Alpha-tested strand strips, drawn apart from the opaque mesh.
    CARDS = "hair_card"

    # One glTF primitive: geometry, skin indices remapped to the rig, material name.
    class Primitive
      getter material : String
      getter positions : Array(Float32)
      getter normals : Array(Float32)
      getter uvs : Array(Float32)
      getter joints : Array(UInt32)
      getter weights : Array(Float32)
      getter indices : Array(UInt32)
      # Morph targets that move this primitive, as (slot in the model's
      # `target_names`, sparse deltas); empty for a rigid piece.
      property targets = [] of Tuple(Int32, Heads::Target)
      # Per vertex, its group of coincident rest positions across the whole
      # model (so ink hulls weld across pieces); set by `Model#weld!`.
      property weld = [] of Int32
      # Per vertex, the bone weighted at least 0.5, else -1 (for colliders).
      @bones : Array(Int8)? = nil

      def initialize(@material, @positions, @normals, @uvs, @joints, @weights, @indices)
      end

      def bones : Array(Int8)
        @bones ||= Array(Int8).new(vertex_count) do |v|
          best, weight = 0, -1_f32
          4.times do |s|
            if @weights[v * 4 + s] > weight
              weight = @weights[v * 4 + s]
              best = @joints[v * 4 + s].to_i
            end
          end
          weight < 0.5 ? -1_i8 : best.to_i8
        end
      end

      def vertex_count : Int32
        @positions.size // 3
      end
    end

    # A loaded model file: rest pivots per rig bone and named pieces.
    class Model
      getter name : String
      getter pivots : Array(V)
      getter pieces : Hash(String, Array(Primitive))
      # The baked detail atlas every piece's TEXCOORD_0 points into, if there is one.
      property atlas : G::Texture? = nil
      # Morph target names, in the slot order of `Primitive#targets`.
      getter target_names : Array(String)
      getter weld_groups = 0

      def initialize(@name, @pivots, @pieces, @target_names = [] of String)
      end

      # Groups every vertex of every piece by rest position (as `Shape.hull`
      # welds), once, so per-person ink hulls need no hashing. Morph deltas
      # move coincident vertices together, so the groups hold for every blend.
      def weld! : Int32
        return @weld_groups if @weld_groups > 0
        ids = {} of Tuple(Int32, Int32, Int32) => Int32
        @pieces.each_value do |prims|
          prims.each do |p|
            pos = p.positions
            p.weld = Array(Int32).new(p.vertex_count) do |v|
              key = {(pos[v * 3] * 2000).round.to_i, (pos[v * 3 + 1] * 2000).round.to_i, (pos[v * 3 + 2] * 2000).round.to_i}
              ids[key] ||= ids.size
            end
          end
        end
        @weld_groups = {ids.size, 1}.max
      end

      # The character material for this model: its atlas, or a neutral one.
      def material : G::Material3D
        Paint.person(@name, @atlas)
      end

      def piece?(name : String) : Bool
        @pieces.has_key?(name)
      end

      # Names of everything to draw for the chosen pieces: the pieces with their
      # unlined parts, plus every body chunk none of the chosen pieces covers.
      def resolve(chosen : Array(String)) : Array(String)
        set = chosen.to_set
        @pieces.keys.select do |key|
          if key.starts_with?("body~")
            covers = key[5..].split(',', remove_empty: true)
            covers.none? { |c| set.includes?(c) }
          else
            set.includes?(key.split('#').first)
          end
        end.sort
      end
    end

    # Minimal GLB reader for what the character files use.
    module GLB
      # The JSON chunk and a reader over the binary chunk.
      def self.parse(bytes : Bytes, path : String) : Tuple(JSON::Any, Reader)
        raise "#{path}: not a GLB" unless bytes.size > 20 && String.new(bytes[0, 4]) == "glTF"
        json_len = IO::ByteFormat::LittleEndian.decode(UInt32, bytes[12, 4])
        doc = JSON.parse(String.new(bytes[20, json_len]))
        bin_at = 20 + json_len
        bin = bin_at + 8 <= bytes.size ? bytes[bin_at + 8, IO::ByteFormat::LittleEndian.decode(UInt32, bytes[bin_at, 4])] : Bytes.empty
        {doc, Reader.new(doc, bin, bytes)}
      end

      def self.load(path : String, name : String, rigid : Int32 = People::HEAD) : Model
        load(File.open(path, "rb") { |f| f.getb_to_end }, name, path, rigid)
      end

      # Every mesh node becomes a piece. Skinned nodes are remapped to the
      # rig, with pivots from the skin's inverse bind matrices; a file with no
      # skin has zero pivots and its vertices ride bone `rigid`. Morph targets
      # (named by each mesh's `extras.targetNames`) are kept sparsely per
      # primitive, in one model-wide slot order.
      def self.load(bytes : Bytes, name : String, path : String, rigid : Int32 = People::HEAD) : Model
        doc, reader = parse(bytes, path)
        nodes = doc["nodes"].as_a
        materials = doc["materials"]?.try(&.as_a.map { |m| m["name"]?.try(&.as_s) || "" }) || [] of String
        # Rig joints: name -> rig index; pivots from inverse bind matrices.
        pivots = Array(V).new(BONES.size) { V.new }
        remap = [] of Int32
        if skin = doc["skins"]?.try(&.as_a.first?)
          joint_nodes = skin["joints"].as_a.map(&.as_i)
          ibm = reader.floats(skin["inverseBindMatrices"].as_i)
          remap = joint_nodes.map_with_index do |node, slot|
            BONES.index(nodes[node]["name"].as_s) || raise "#{path}: unknown joint #{nodes[node]["name"]}"
          end
          joint_nodes.size.times do |slot|
            m = Mat.new { |i| ibm[slot * 16 + i] }
            inv = m.inverse_affine_3d? || raise "#{path}: bad bind matrix"
            x, y, z, _ = inv.transform(0_f32, 0_f32, 0_f32)
            pivots[remap[slot]] = V.new(x, y, z)
          end
        end
        target_names = [] of String
        slots = {} of String => Int32
        pieces = {} of String => Array(Primitive)
        meshes = doc["meshes"].as_a
        nodes.each do |node|
          next unless mesh_index = node["mesh"]?.try(&.as_i)
          node_name = node["name"]?.try(&.as_s) || next
          prims = pieces[node_name] = [] of Primitive
          mesh = meshes[mesh_index]
          names = mesh["extras"]?.try(&.["targetNames"]?).try(&.as_a.map(&.as_s)) || [] of String
          mesh["primitives"].as_a.each do |prim|
            attrs = prim["attributes"]
            positions = reader.floats(attrs["POSITION"].as_i)
            count = positions.size // 3
            normals = attrs["NORMAL"]?.try { |a| reader.floats(a.as_i) } || Array(Float32).new(count * 3, 0_f32)
            uvs = attrs["TEXCOORD_0"]?.try { |a| reader.floats(a.as_i) } || Array(Float32).new(count * 2, 0_f32)
            if (j = attrs["JOINTS_0"]?) && !remap.empty?
              joints = reader.uints(j.as_i).map { |k| remap[k].to_u32 }
              weights = reader.floats(attrs["WEIGHTS_0"].as_i)
            else
              joints = Array(UInt32).new(count * 4) { |i| i % 4 == 0 ? rigid.to_u32 : 0_u32 }
              weights = Array(Float32).new(count * 4) { |i| i % 4 == 0 ? 1_f32 : 0_f32 }
            end
            indices = prim["indices"]?.try { |i| reader.uints(i.as_i) } || Array(UInt32).new(count) { |i| i.to_u32 }
            material = prim["material"]?.try { |m| materials[m.as_i] } || "skin"
            p = Primitive.new(material, positions, normals, uvs, joints, weights, indices)
            prim["targets"]?.try(&.as_a).try &.each_with_index do |target, t|
              tname = names[t]? || "target#{t}"
              slot = slots[tname] ||= (target_names << tname; target_names.size - 1)
              if sparse = reader.target(tname, target["POSITION"]?.try(&.as_i), target["NORMAL"]?.try(&.as_i), count)
                p.targets << {slot, sparse}
              end
            end
            prims << p
          end
        end
        Model.new(name, pivots, pieces, target_names)
      end

      # An unskinned morphing head (`heads_<sex>.glb`): the first mesh node's
      # primitives merged into one vertex list, regions named by material,
      # and morph targets named by the mesh's `extras.targetNames`. Every
      # primitive carries the same targets.
      def self.load_head(path : String, name : String) : Heads::Base
        load_head(File.open(path, "rb") { |f| f.getb_to_end }, name, path)
      end

      def self.load_head(bytes : Bytes, name : String, path = name) : Heads::Base
        doc, reader = parse(bytes, path)
        materials = doc["materials"]?.try(&.as_a.map { |m| m["name"]?.try(&.as_s) || "" }) || [] of String
        node = doc["nodes"].as_a.find { |n| n["mesh"]? && n["name"]?.try(&.as_s) == "head" } ||
               doc["nodes"].as_a.find { |n| n["mesh"]? } || raise "#{path}: no head mesh"
        mesh = doc["meshes"][node["mesh"].as_i]
        prims = mesh["primitives"].as_a
        names = mesh["extras"]?.try(&.["targetNames"]?).try(&.as_a.map(&.as_s)) || [] of String
        target_count = prims.map { |p| p["targets"]?.try(&.as_a.size) || 0 }.max? || 0
        names = names + (names.size...target_count).map { |i| "target#{i}" } if names.size < target_count
        regions = [] of String
        region_of = [] of UInt8
        positions = [] of Float32
        normals = [] of Float32
        uvs = [] of Float32
        indices = [] of UInt32
        deltas = Array(Tuple(Array(Float32), Array(Float32))).new(names.size) { {[] of Float32, [] of Float32} }
        skin_start, skin_count = 0, 0
        prims.each do |prim|
          attrs = prim["attributes"]
          p = reader.floats(attrs["POSITION"].as_i)
          count = p.size // 3
          base = (positions.size // 3).to_u32
          material = prim["material"]?.try { |m| materials[m.as_i] } || "skin"
          region = regions.index(material) || (regions << material; regions.size - 1)
          if material == "skin" && skin_count == 0
            skin_start, skin_count = base.to_i, count
          end
          count.times { region_of << region.to_u8 }
          positions.concat(p)
          normals.concat(attrs["NORMAL"]?.try { |a| reader.floats(a.as_i) } || Array(Float32).new(count * 3, 0_f32))
          uvs.concat(attrs["TEXCOORD_0"]?.try { |a| reader.floats(a.as_i) } || Array(Float32).new(count * 2, 0_f32))
          if idx = prim["indices"]?
            reader.uints(idx.as_i).each { |i| indices << i + base }
          else
            count.times { |i| indices << base + i }
          end
          targets = prim["targets"]?.try(&.as_a) || [] of JSON::Any
          deltas.each_with_index do |(dp, dn), t|
            target = targets[t]?
            dp.concat(target.try(&.["POSITION"]?).try { |a| reader.floats(a.as_i) } || Array(Float32).new(count * 3, 0_f32))
            dn.concat(target.try(&.["NORMAL"]?).try { |a| reader.floats(a.as_i) } || Array(Float32).new(count * 3, 0_f32))
          end
        end
        targets = names.map_with_index { |n, t| Heads::Target.sparse(n, deltas[t][0], deltas[t][1]) }
        Heads::Base.new(name, regions, region_of, positions, normals, uvs, indices, targets, skin_start, skin_count)
      end

      class Reader
        # *file* is the whole GLB that *bin* slices. Holding its start keeps it
        # alive on the web build, whose collector ignores pointers that land
        # deep inside large pointer-free buffers.
        def initialize(@doc : JSON::Any, @bin : Bytes, @file : Bytes = Bytes.empty)
        end

        private def view(index : Int32) : Tuple(Bytes, Int32, Int32, Int32, Bool)
          acc = @doc["accessors"][index]
          bv = @doc["bufferViews"][acc["bufferView"].as_i]
          offset = (bv["byteOffset"]?.try(&.as_i) || 0) + (acc["byteOffset"]?.try(&.as_i) || 0)
          comps = {"SCALAR" => 1, "VEC2" => 2, "VEC3" => 3, "VEC4" => 4, "MAT4" => 16}[acc["type"].as_s]
          type = acc["componentType"].as_i
          size = {5120 => 1, 5121 => 1, 5122 => 2, 5123 => 2, 5125 => 4, 5126 => 4}[type]
          stride = bv["byteStride"]?.try(&.as_i) || size * comps
          count = acc["count"].as_i
          {@bin[offset, stride * (count - 1) + size * comps], comps, type, stride, acc["normalized"]?.try(&.as_bool) || false}
        end

        def floats(index : Int32) : Array(Float32)
          acc = @doc["accessors"][index]
          if acc["bufferView"]?.nil? || acc["sparse"]?
            return sparse(acc, index)
          end
          data, comps, type, stride, normalized = view(index)
          if type == 5126 && stride == 4 * comps && IO::ByteFormat::SystemEndian == IO::ByteFormat::LittleEndian
            # Tightly packed floats: one copy.
            count = acc["count"].as_i * comps
            return Array(Float32).build(count) do |buffer|
              buffer.to_slice(count).to_unsafe_bytes.copy_from(data[0, count * 4])
              count
            end
          end
          count = (data.size - size_of(type) * comps) // stride + 1
          out = Array(Float32).new(count * comps)
          count.times do |i|
            comps.times do |c|
              at = i * stride + c * size_of(type)
              out << case type
              when 5126 then IO::ByteFormat::LittleEndian.decode(Float32, data[at, 4])
              when 5121 then normalized ? data[at] / 255_f32 : data[at].to_f32
              when 5123 then (v = IO::ByteFormat::LittleEndian.decode(UInt16, data[at, 2]); normalized ? v / 65535_f32 : v.to_f32)
              else           raise "Unsupported float accessor #{type}"
              end
            end
          end
          out
        end

        def uints(index : Int32) : Array(UInt32)
          data, comps, type, stride, _ = view(index)
          count = (data.size - size_of(type) * comps) // stride + 1
          out = Array(UInt32).new(count * comps)
          count.times do |i|
            comps.times do |c|
              at = i * stride + c * size_of(type)
              out << case type
              when 5121 then data[at].to_u32
              when 5123 then IO::ByteFormat::LittleEndian.decode(UInt16, data[at, 2]).to_u32
              when 5125 then IO::ByteFormat::LittleEndian.decode(UInt32, data[at, 4])
              else           raise "Unsupported index accessor #{type}"
              end
            end
          end
          out
        end

        # A morph target of `count` vertices from its POSITION and NORMAL
        # delta accessors, kept sparse: nil when nothing moves. Zero
        # accessors (no buffer view) and glTF sparse accessors are read
        # without ever expanding to every vertex.
        def target(name : String, positions : Int32?, normals : Int32?, count : Int32) : Heads::Target?
          dp = positions.try { |i| listed(i) }
          dn = normals.try { |i| listed(i) }
          if (positions.nil? || dp) && (normals.nil? || dn)
            ids_p, vals_p = dp || {[] of Int32, [] of Float32}
            ids_n, vals_n = dn || {[] of Int32, [] of Float32}
            return nil if ids_p.empty? && ids_n.empty?
            # Merge the two (strictly increasing) index lists.
            vertices = [] of Int32
            out_p = [] of Float32
            out_n = [] of Float32
            a = b = 0
            while a < ids_p.size || b < ids_n.size
              v = {ids_p[a]? || Int32::MAX, ids_n[b]? || Int32::MAX}.min
              vertices << v
              if ids_p[a]? == v
                3.times { |c| out_p << vals_p[a * 3 + c] }
                a += 1
              else
                3.times { out_p << 0_f32 }
              end
              if ids_n[b]? == v
                3.times { |c| out_n << vals_n[b * 3 + c] }
                b += 1
              else
                3.times { out_n << 0_f32 }
              end
            end
            [out_p, out_n].each { |list| list.map! { |x| x.finite? ? x : 0_f32 } }
            return Heads::Target.new(name, vertices, out_p, out_n)
          end
          zeros = Array(Float32).new(count * 3, 0_f32)
          t = Heads::Target.sparse(name, positions.try { |i| floats(i) } || zeros.dup, normals.try { |i| floats(i) } || zeros)
          t.vertices.empty? ? nil : t
        end

        # A VEC3 float accessor with no base view as (indices, values): empty
        # for an all-zero accessor, the listed elements for a sparse one. Nil
        # for an accessor with a buffer view (read it with `floats`).
        private def listed(index : Int32) : Tuple(Array(Int32), Array(Float32))?
          acc = @doc["accessors"][index]
          return nil if acc["bufferView"]? || acc["type"].as_s != "VEC3" || acc["componentType"].as_i != 5126
          return {[] of Int32, [] of Float32} unless sp = acc["sparse"]?
          n = sp["count"].as_i
          ids = sp["indices"]
          vals = sp["values"]
          which = raw(ids["bufferView"].as_i, ids["byteOffset"]?.try(&.as_i) || 0, ids["componentType"].as_i, n)
          values = raw(vals["bufferView"].as_i, vals["byteOffset"]?.try(&.as_i) || 0, 5126, n * 3)
          {which.map(&.to_i), values.map(&.to_f32)}
        end

        # `count` tightly packed little-endian scalars from a buffer view.
        private def raw(view : Int32, offset : Int32, type : Int32, count : Int32) : Array(Float32 | UInt32)
          bv = @doc["bufferViews"][view]
          at = (bv["byteOffset"]?.try(&.as_i) || 0) + offset
          size = size_of(type)
          data = @bin[at, count * size]
          Array(Float32 | UInt32).new(count) do |i|
            case type
            when 5126 then IO::ByteFormat::LittleEndian.decode(Float32, data[i * 4, 4]).as(Float32 | UInt32)
            when 5125 then IO::ByteFormat::LittleEndian.decode(UInt32, data[i * 4, 4]).as(Float32 | UInt32)
            when 5123 then IO::ByteFormat::LittleEndian.decode(UInt16, data[i * 2, 2]).to_u32.as(Float32 | UInt32)
            when 5121 then data[i].to_u32.as(Float32 | UInt32)
            else           raise "Unsupported sparse accessor #{type}"
            end
          end
        end

        # A sparse accessor (as morph targets may be): zeros, or the base
        # view, with the listed elements replaced.
        private def sparse(acc : JSON::Any, index : Int32) : Array(Float32)
          comps = {"SCALAR" => 1, "VEC2" => 2, "VEC3" => 3, "VEC4" => 4, "MAT4" => 16}[acc["type"].as_s]
          count = acc["count"].as_i
          result = if acc["bufferView"]?
                     plain = JSON.parse(acc.to_json).as_h
                     plain.delete("sparse")
                     Reader.new(JSON.parse({"accessors" => [plain], "bufferViews" => @doc["bufferViews"]}.to_json), @bin, @file).floats(0)
                   else
                     Array(Float32).new(count * comps, 0_f32)
                   end
          return result unless sp = acc["sparse"]?
          n = sp["count"].as_i
          ids = sp["indices"]
          vals = sp["values"]
          proxy = JSON.parse({"accessors" => [
            {"bufferView" => ids["bufferView"], "byteOffset" => ids["byteOffset"]? || 0, "componentType" => ids["componentType"], "count" => n, "type" => "SCALAR"},
            {"bufferView" => vals["bufferView"], "byteOffset" => vals["byteOffset"]? || 0, "componentType" => acc["componentType"], "count" => n, "type" => acc["type"]},
          ], "bufferViews" => @doc["bufferViews"]}.to_json)
          reader = Reader.new(proxy, @bin, @file)
          which = reader.uints(0)
          values = reader.floats(1)
          which.each_with_index do |v, k|
            comps.times { |c| result[v * comps + c] = values[k * comps + c] }
          end
          result
        end

        private def size_of(type : Int32) : Int32
          {5120 => 1, 5121 => 1, 5122 => 2, 5123 => 2, 5125 => 4, 5126 => 4}[type]
        end
      end
    end

    # Merged, skinned geometry for one model and piece set, shared by every
    # person who wears the same pieces regardless of colour. All regions are
    # one mesh; each vertex remembers its region so a look can colour it.
    class Shape
      getter model : Model
      # Region (material) names, and the region index of every vertex.
      getter regions = [] of String
      getter region_of : Array(UInt8)
      getter positions : G::Stream(Float32)
      getter normals : G::Stream(Float32)
      getter uvs : G::Stream(Float32)
      getter indices : G::Stream(UInt32)
      getter binding : G::SkinBinding3D
      # Hair cards: their own geometry and skin binding, coloured like the rest.
      getter cards : G::Mesh3D?
      getter cards_binding : G::SkinBinding3D?
      @cards_region_of = [] of UInt8
      getter hull : G::Mesh3D?
      getter hull_binding : G::SkinBinding3D?
      getter triangles : Int32
      # Rest-pose bounds of the body per bone (min, max), for colliders.
      getter bounds : Array(Tuple(V, V)?)

      def initialize(@model, names : Array(String))
        prims = [] of Primitive
        cards = [] of Primitive
        inked = [] of Tuple(Primitive, Symbol)
        body = [] of Primitive
        names.each do |name|
          @model.pieces[name].each do |prim|
            (prim.material == CARDS ? cards : prims) << prim
            if !name.ends_with?("#noink") && !NO_INK.includes?(prim.material)
              inked << {prim, name.starts_with?("head_") ? :face : (name.starts_with?("hand_") ? :hand : :body)}
            end
            body << prim if name.starts_with?("body~") || name.starts_with?("top_") || name.starts_with?("bottom_") ||
                            name.starts_with?("feet_") || name.starts_with?("hand_") || name.starts_with?("head_")
          end
        end
        positions, normals, uvs, indices, joints, weights = Shape.concat(prims)
        @region_of = Array(UInt8).new(positions.size // 3)
        prims.each do |p|
          index = @regions.index(p.material) || (@regions << p.material; @regions.size - 1)
          p.vertex_count.times { @region_of << index.to_u8 }
        end
        unless cards.empty?
          card_positions, card_normals, card_uvs, card_indices, card_joints, card_weights = Shape.concat(cards)
          cards.each do |p|
            index = @regions.index(p.material) || (@regions << p.material; @regions.size - 1)
            p.vertex_count.times { @cards_region_of << index.to_u8 }
          end
          @cards = G::Mesh3D.new(G::Stream(Float32).new(card_positions), G::Stream(UInt32).new(card_indices),
            uvs: G::Stream(Float32).new(card_uvs), normals: G::Stream(Float32).new(card_normals))
          @cards_binding = G::SkinBinding3D.new(card_joints, card_weights)
        end
        @triangles = indices.size // 3
        @positions = G::Stream(Float32).new(positions)
        @normals = G::Stream(Float32).new(normals)
        @uvs = G::Stream(Float32).new(uvs)
        @indices = G::Stream(UInt32).new(indices)
        @binding = G::SkinBinding3D.new(joints, weights)
        unless inked.empty?
          @hull, @hull_binding = Shape.hull(inked)
        end
        @bounds = Shape.bone_bounds(body, @model.pivots)
      end

      # The mesh with per-vertex toon codes for one set of region colours.
      # Geometry, index and skin streams are shared across colour variants.
      # A mesh sharing this shape's geometry with its own colour stream. Not
      # cached here: `Characters.model` caches whole characters, and most
      # colourings are one-offs.
      def colored(codes : Array(StaticArray(Float32, 4))) : G::Mesh3D
        colors = Array(Float32).new(@region_of.size * 4)
        @region_of.each { |r| colors.concat(codes[r]) }
        G::Mesh3D.new(@positions, @indices, uvs: @uvs, normals: @normals, colors: G::Stream(Float32).new(colors))
      end

      # The hair cards with the same region colours, or nil without cards.
      def colored_cards(codes : Array(StaticArray(Float32, 4))) : G::Mesh3D?
        return nil unless mesh = @cards
        colors = Array(Float32).new(@cards_region_of.size * 4)
        @cards_region_of.each { |r| colors.concat(codes[r]) }
        G::Mesh3D.new(mesh.positions, mesh.indices, uvs: mesh.uvs, normals: mesh.normals, colors: G::Stream(Float32).new(colors))
      end

      def self.concat(prims : Array(Primitive), flip = false)
        positions = [] of Float32
        normals = [] of Float32
        uvs = [] of Float32
        joints = [] of UInt32
        weights = [] of Float32
        indices = [] of UInt32
        prims.each do |p|
          base = (positions.size // 3).to_u32
          positions.concat(p.positions)
          normals.concat(p.normals)
          uvs.concat(p.uvs)
          joints.concat(p.joints)
          weights.concat(p.weights)
          if flip
            p.indices.each_slice(3) { |t| indices.push(t[0] + base, t[2] + base, t[1] + base) }
          else
            p.indices.each { |i| indices << i + base }
          end
        end
        {positions, normals, uvs, indices, joints, weights}
      end

      # The ink shell: the inked pieces with flipped winding and normals
      # averaged over coincident positions, which the renderer pushes out a
      # constant number of pixels. Each normal's length scales its vertex's
      # width: INK_FACE where a head piece faces forward (+Z in the rest pose),
      # blended in over normal z 0.05..0.35, and INK_HAND on hands. Coincident
      # vertices average their scales too, so seams between pieces don't split.
      def self.hull(inked : Array(Tuple(Primitive, Symbol))) : Tuple(G::Mesh3D, G::SkinBinding3D)
        prims = inked.map(&.[0])
        positions, normals, uvs, indices, joints, weights = concat(prims, flip: true)
        welded = {} of Tuple(Int32, Int32, Int32) => Tuple(Float32, Float32, Float32)
        count = positions.size // 3
        keys = Array(Tuple(Int32, Int32, Int32)).new(count) do |i|
          {(positions[i * 3] * 2000).round.to_i, (positions[i * 3 + 1] * 2000).round.to_i, (positions[i * 3 + 2] * 2000).round.to_i}
        end
        count.times do |i|
          n = welded[keys[i]]? || {0_f32, 0_f32, 0_f32}
          welded[keys[i]] = {n[0] + normals[i * 3], n[1] + normals[i * 3 + 1], n[2] + normals[i * 3 + 2]}
        end
        kinds = Array(Symbol).new(count)
        inked.each { |(p, kind)| p.vertex_count.times { kinds << kind } }
        scales = {} of Tuple(Int32, Int32, Int32) => Tuple(Float32, Int32)
        units = Array(Tuple(Float32, Float32, Float32)).new(count) do |i|
          n = welded[keys[i]]
          length = ::Math.sqrt(n[0] * n[0] + n[1] * n[1] + n[2] * n[2])
          length = 1_f32 if length < 1e-6
          unit = {(n[0] / length).to_f32, (n[1] / length).to_f32, (n[2] / length).to_f32}
          scale = ink_scale(kinds[i], unit[2])
          sum = scales[keys[i]]? || {0_f32, 0}
          scales[keys[i]] = {sum[0] + scale, sum[1] + 1}
          unit
        end
        count.times do |i|
          sum = scales[keys[i]]
          w = sum[0] / sum[1]
          unit = units[i]
          3.times { |c| normals[i * 3 + c] = unit[c] * w }
        end
        mesh = G::Mesh3D.new(G::Stream(Float32).new(positions), G::Stream(UInt32).new(indices),
          normals: G::Stream(Float32).new(normals))
        {mesh, G::SkinBinding3D.new(joints, weights)}
      end

      # The ink width scale for a kind of piece and a welded normal's z.
      def self.ink_scale(kind : Symbol, normal_z : Float32) : Float32
        case kind
        when :face
          t = ((normal_z - 0.05_f32) / 0.3_f32).clamp(0_f32, 1_f32)
          1_f32 + (INK_FACE - 1_f32) * t * t * (3_f32 - 2_f32 * t)
        when :hand then INK_HAND
        else            1_f32
        end
      end

      def self.bone_bounds(prims : Array(Primitive), pivots : Array(V)) : Array(Tuple(V, V)?)
        lo = Array(V?).new(BONES.size, nil)
        hi = Array(V?).new(BONES.size, nil)
        prims.each do |p|
          p.vertex_count.times do |v|
            best, weight = 0, -1_f32
            4.times do |s|
              if p.weights[v * 4 + s] > weight
                weight = p.weights[v * 4 + s]
                best = p.joints[v * 4 + s].to_i
              end
            end
            next if weight < 0.5
            q = V.new(p.positions[v * 3], p.positions[v * 3 + 1], p.positions[v * 3 + 2]) - pivots[best]
            a, b = lo[best], hi[best]
            lo[best] = a ? V.new({a.x, q.x}.min, {a.y, q.y}.min, {a.z, q.z}.min) : q
            hi[best] = b ? V.new({b.x, q.x}.max, {b.y, q.y}.max, {b.z, q.z}.max) : q
          end
        end
        Array(Tuple(V, V)?).new(BONES.size) do |i|
          a, b = lo[i], hi[i]
          a && b ? {a, b} : nil
        end
      end
    end

    # A person's skinned appearance: their skinned layers, rest pivots and
    # proportions. Baked models (the crowd fallback) draw in up to three calls: the
    # vertex-coloured mesh, its ink hull and the alpha-tested hair cards.
    # Morphed crowd locals (morphs.cr) draw a mesh and its ink hull per
    # material source (one with the full people model, plus one for pieces
    # borrowed from a crowd body), then their hair cards.
    class Character
      # One skinned draw: geometry, its skin binding and material.
      record Layer, mesh : G::Mesh3D, binding : G::SkinBinding3D, material : G::Material3D

      getter layers : Array(Layer)
      # Rest pivots of this person's skeleton, in model space.
      getter pivots : Array(V)
      # Rest-pose bounds of the body per bone (min, max) relative to its pivot.
      getter bounds : Array(Tuple(V, V)?)
      getter triangles : Int32
      getter scales : Array(V)
      getter offsets : Array(V)
      # The baked shape this character shares, nil for a morphed person.
      getter shape : Shape?
      @bind : Array(Mat)

      def self.new(shape : Shape, mesh : G::Mesh3D, height : Float32, girth : Float32, cards : G::Mesh3D? = nil) : Character
        layers = [Layer.new(mesh, shape.binding, shape.model.material)]
        if (hull = shape.hull) && (binding = shape.hull_binding)
          layers << Layer.new(hull, binding, Paint::INK)
        end
        if cards && (binding = shape.cards_binding)
          layers << Layer.new(cards, binding, Characters.hair_cards)
        end
        new(layers, shape.model.pivots, shape.bounds, shape.triangles, height, girth, shape)
      end

      # Bones are scaled by `height` and `girth` about the pivots; a morphed
      # person has both at 1 since stature and weight come from the morph.
      def initialize(@layers, @pivots, @bounds, @triangles, height : Float32 = 1_f32, girth : Float32 = 1_f32,
                     @shape = nil)
        pivots = @pivots
        head = height ** 0.35_f32
        limb = ::Math.sqrt(girth).to_f32
        @scales = Array(V).new(BONES.size) do |i|
          case i
          when People::PELVIS, People::TORSO then V.new(girth * height ** 0.5_f32, height, girth * height ** 0.5_f32)
          when People::HEAD                  then V.new(head, head, head)
          else                                    V.new(limb, height, limb)
          end
        end
        # Rest inverse per bone: into the bone's scaled local frame.
        @bind = Array(Mat).new(BONES.size) do |i|
          s = @scales[i]
          p = pivots[i]
          Mat.identity.scale(s.x, s.y, s.z).translate(-p.x, -p.y, -p.z)
        end
        @offsets = Array(V).new(BONES.size) do |i|
          if parent = PARENT[i]
            d = pivots[i] - pivots[parent]
            s = @scales[parent]
            V.new(d.x * s.x, d.y * s.y, d.z * s.z)
          else
            V.new(0_f32, pivots[i].y * height, 0_f32)
          end
        end
      end

      # The hair-card mesh, if this person has any.
      def cards : G::Mesh3D?
        @layers.find { |l| l.material == Characters.hair_cards }.try(&.mesh)
      end

      # Skinned draws for each layer's current frame relative to the actor root.
      def draws(frames : Array(Mat)) : Array(G::Draw3D)
        skinned(@layers, frames)
      end

      # The same person far off: each surface simplified (`far_layers`), and
      # no ink hull or hair strands, which are sub-pixel there anyway.
      def far_draws(frames : Array(Mat)) : Array(G::Draw3D)
        skinned(far_layers, frames)
      end

      private def skinned(layers : Array(Layer), frames : Array(Mat)) : Array(G::Draw3D)
        # One palette shared by every layer (they're all posed by the same
        # bones), rather than a copy each.
        palette = Array(Mat).new(BONES.size) { |i| frames[i] * @bind[i] }
        skinned_with_palette(layers, palette)
      end

      def skinned_with_palette(layers : Array(Layer), palette : Array(Mat)) : Array(G::Draw3D)
        layers.map do |layer|
          G::Draw3D.new(layer.mesh, Mat.identity, material: layer.material, skin: G::SkinPose3D.adopt(layer.binding, palette))
        end
      end

      # Grid cell the far mesh merges vertices within, in metres.
      FAR_CELL = 0.065_f32
      @far : Array(Layer)? = nil

      # Simplified layers for drawing far off, built once.
      def far_layers : Array(Layer)
        @far ||= @layers.compact_map do |layer|
          next if layer.material == Paint::INK || layer.material == Characters.hair_cards
          Characters.decimate(layer, FAR_CELL)
        end
      end

      # The person rig: eleven ragdoll pieces with fitted colliders, drawn by skinning.
      def blueprint : Blueprint
        bp = Blueprint.new
        empty = Parts.new
        o = @offsets
        bp.add(:pelvis, empty, o[0], density: 1.2, colliders: collider(0))
        bp.add(:torso, empty, o[1], parent: 0, attach: Attach::Ball, axis: UP, swing: 0.5, twist: 0.35, density: 1.1, colliders: collider(1))
        bp.add(:head, empty, o[2], parent: 1, attach: Attach::Ball, axis: UP, swing: 0.6, twist: 0.6, density: 1.0, colliders: collider(2))
        bp.add(:arm_l, empty, o[3], parent: 1, attach: Attach::Ball, swing: 1.4, twist: 0.5, density: 0.9, colliders: collider(3))
        bp.add(:forearm_l, empty, o[4], parent: 3, attach: Attach::Ball, swing: 1.2, twist: 0.3, density: 0.8, colliders: collider(4))
        bp.add(:arm_r, empty, o[5], parent: 1, attach: Attach::Ball, swing: 1.4, twist: 0.5, density: 0.9, colliders: collider(5))
        bp.add(:forearm_r, empty, o[6], parent: 5, attach: Attach::Ball, swing: 1.2, twist: 0.3, density: 0.8, colliders: collider(6))
        bp.add(:thigh_l, empty, o[7], parent: 0, attach: Attach::Ball, swing: 1.2, twist: 0.3, density: 1.1, colliders: collider(7))
        bp.add(:shin_l, empty, o[8], parent: 7, attach: Attach::Ball, swing: 1.0, twist: 0.2, density: 1.0, colliders: collider(8))
        bp.add(:thigh_r, empty, o[9], parent: 0, attach: Attach::Ball, swing: 1.2, twist: 0.3, density: 1.1, colliders: collider(9))
        bp.add(:shin_r, empty, o[10], parent: 9, attach: Attach::Ball, swing: 1.0, twist: 0.2, density: 1.0, colliders: collider(10))
        bp.skin = ->(frames : Array(Mat)) { draws(frames) }
        bp.far_skin = ->(frames : Array(Mat)) { far_draws(frames) }
        bp.skin_bind = @bind
        bp.skin_layers = ->(far : Bool, palette : Array(Mat)) { skinned_with_palette(far ? far_layers : @layers, palette) }
        bp
      end

      # A box around the bone's share of the body, shrunk a little so limbs don't
      # overlap their neighbours; the head gets a sphere.
      private def collider(i : Int32) : Array(P::ColliderPart)
        s = @scales[i]
        bounds = @bounds[i]
        return [P::ColliderPart.new(:sphere, JeepneyJam.v(0.06, 0, 0))] unless bounds
        lo, hi = bounds
        lo = V.new(lo.x * s.x, lo.y * s.y, lo.z * s.z)
        hi = V.new(hi.x * s.x, hi.y * s.y, hi.z * s.z)
        center = (lo + hi) * 0.5_f32
        half = (hi - lo) * 0.5_f32
        if i == People::HEAD
          r = {half.x, half.y, half.z}.max * 0.82_f32
          return [P::ColliderPart.new(:sphere, V.new(r, 0_f32, 0_f32), center)]
        end
        half = V.new({half.x * 0.85_f32, 0.03_f32}.max, {half.y * 0.9_f32, 0.03_f32}.max, {half.z * 0.85_f32, 0.03_f32}.max)
        [P::ColliderPart.new(:box, half, center)]
      end
    end

    # A coarser copy of a skinned layer, by vertex clustering: vertices in
    # the same `cell`-sized box (and of the same colour, so seams between
    # clothes stay put) merge into one at their average, keeping the first
    # one's skin weights and UVs; triangles that collapse are dropped. A
    # sculpted person of 6-7k triangles comes down to around a tenth.
    def self.decimate(layer : Character::Layer, cell : Float32) : Character::Layer
      mesh = layer.mesh
      positions = mesh.positions.to_a
      normals = mesh.normals.try(&.to_a)
      uvs = mesh.uvs.try(&.to_a)
      colors = mesh.colors.try(&.to_a)
      joints = layer.binding.joints.to_a
      weights = layer.binding.weights.to_a
      indices = mesh.indices.to_a
      n = positions.size // 3
      cluster = Array(Int32).new(n, 0)
      keys = {} of Tuple(Int32, Int32, Int32, Int32) => Int32
      firsts = [] of Int32
      sums = [] of Float32
      counts = [] of Int32
      n.times do |v|
        x, y, z = positions[v * 3], positions[v * 3 + 1], positions[v * 3 + 2]
        shade = colors ? ((colors[v * 4] * 31).round.to_i * 1024 + (colors[v * 4 + 1] * 31).round.to_i * 32 + (colors[v * 4 + 2] * 31).round.to_i) : 0
        key = {(x / cell).floor.to_i, (y / cell).floor.to_i, (z / cell).floor.to_i, shade}
        c = keys[key]?
        unless c
          c = firsts.size
          keys[key] = c
          firsts << v
          sums.concat({0_f32, 0_f32, 0_f32, 0_f32, 0_f32, 0_f32})
          counts << 0
        end
        cluster[v] = c
        sums[c * 6] += x
        sums[c * 6 + 1] += y
        sums[c * 6 + 2] += z
        if nn = normals
          sums[c * 6 + 3] += nn[v * 3]
          sums[c * 6 + 4] += nn[v * 3 + 1]
          sums[c * 6 + 5] += nn[v * 3 + 2]
        end
        counts[c] += 1
      end
      m = firsts.size
      out_positions = Array(Float32).new(m * 3) { |i| sums[(i // 3) * 6 + i % 3] / counts[i // 3] }
      out_normals = normals.try do
        Array(Float32).new(m * 3) do |i|
          c = i // 3
          x, y, z = sums[c * 6 + 3], sums[c * 6 + 4], sums[c * 6 + 5]
          length = ::Math.sqrt(x * x + y * y + z * z)
          length = 1_f32 if length < 1e-6
          sums[c * 6 + 3 + i % 3] / length
        end
      end
      out_uvs = uvs.try { |u| Array(Float32).new(m * 2) { |i| u[firsts[i // 2] * 2 + i % 2] } }
      out_colors = colors.try { |col| Array(Float32).new(m * 4) { |i| col[firsts[i // 4] * 4 + i % 4] } }
      out_joints = Array(UInt32).new(m * 4) { |i| joints[firsts[i // 4] * 4 + i % 4].to_u32 }
      out_weights = Array(Float32).new(m * 4) { |i| weights[firsts[i // 4] * 4 + i % 4] }
      out_indices = [] of UInt32
      seen = Set(Tuple(Int32, Int32, Int32)).new
      (indices.size // 3).times do |t|
        a, b, c = cluster[indices[t * 3]], cluster[indices[t * 3 + 1]], cluster[indices[t * 3 + 2]]
        next if a == b || b == c || a == c
        # The same triangle from either winding's start only once.
        low = {a, b, c}.min
        key = low == a ? {a, b, c} : (low == b ? {b, c, a} : {c, a, b})
        next unless seen.add?(key)
        out_indices << a.to_u32 << b.to_u32 << c.to_u32
      end
      out_indices = [0_u32, 0_u32, 0_u32] if out_indices.empty?
      simple = G::Mesh3D.new(G::Stream(Float32).new(out_positions), G::Stream(UInt32).new(out_indices),
        uvs: out_uvs.try { |u| G::Stream(Float32).new(u) }, normals: out_normals.try { |nn| G::Stream(Float32).new(nn) },
        colors: out_colors.try { |col| G::Stream(Float32).new(col) })
      Character::Layer.new(simple, G::SkinBinding3D.new(out_joints, out_weights), layer.material)
    end

    @@models = {} of String => Model
    @@shapes = {} of String => Shape
    @@characters = {} of String => Character

    def self.load(name : String) : Model
      @@models[name] ||= begin
        model = GLB.load(File.join(ASSETS, "#{name}.glb"), name)
        model.atlas = atlas(File.join(ASSETS, "#{name}.png"))
        model
      end
    end

    @@strands : G::Texture? = nil
    @@strands_loaded = false

    # The hair-card material over the shared strand texture `hair_strands.png`
    # (a placeholder when it is missing), loaded once.
    def self.hair_cards : G::Material3D
      unless @@strands_loaded
        @@strands_loaded = true
        @@strands = atlas(File.join(ASSETS, "hair_strands.png"))
      end
      Paint.hair_cards(@@strands)
    end

    # A model's detail atlas (linear data, not colour), or nil without one.
    # Mipmapped so distant people and hair cards sample a filtered level
    # instead of aliasing; see `Paint::PERSON_SAMPLER`.
    def self.atlas(path : String) : G::Texture?
      return nil unless File.exists?(path)
      width, height, pixels = PNG.read(path)
      G::Texture.new(G::Image.new(width, height, pixels, color_space: G::ColorSpace::Linear), mipmaps: true)
    end

    # Pieces and colours chosen for a look. `morph` is set for people built
    # on the morphing people model (morphs.cr); `model` is then the baked
    # body whose pieces (props) stand in for any the people model lacks.
    record Outfit, model : String, pieces : Array(String), shirt2 : Int32, height : Float32, girth : Float32,
      body : Body? = nil, morph : Bool = false

    FEMALE_HAIR = {:long, :bun, :bob, :ponytail, :styled, :dreads}
    ELDER_HAIR  = 0xb8b2aa
    # A baked passer-by body from the character builder (art/builder.py), its
    # sliders sampled offline. Locals wear one when no morphing people model
    # is installed; morphed locals borrow its pieces where theirs are missing.
    record Body, name : String, female : Bool, girth : Float32, head_scale : Float32 = 1_f32, neck : Float32? = nil

    @@crowd : Array(Body)? = nil

    def self.crowd : Array(Body)
      @@crowd ||= JSON.parse(File.read(File.join(ASSETS, "crowd.json"))).as_a.map do |e|
        Body.new(e["name"].as_s, e["female"].as_bool, e["girth"].as_f.to_f32,
          e["head_scale"]?.try(&.as_f.to_f32) || 1_f32, e["neck"]?.try(&.as_f.to_f32))
      end
    end

    # The crowd body for a sex and girth: one of the two nearest in build.
    def self.crowd_body(female : Bool, girth : Float32, pick : Int32) : Body
      near = crowd.select { |b| b.female == female }.sort_by { |b| (b.girth - girth).abs }
      near[pick % {near.size, 2}.min]
    end

    # The outfit for a look, or for a fixed profile (a special role's by
    # default; pass one to dress the same look differently).
    def self.outfit(look : Look, profile : Profile? = Profiles.for(look.role)) : Outfit
      h = (look.skin &* 31 ^ look.hair &* 7 ^ look.shirt &* 13 ^ look.pants &* 17 ^ look.accent &* 3 ^ (look.height * 1000).to_i).abs
      return profile_outfit(look, profile) if profile
      female = FEMALE_HAIR.includes?(look.hair_style)
      g = look.girth
      body = crowd_body(female, g, h // 7)
      model = body.name
      # Bodies already vary in stature; the look only nudges it.
      height = 1_f32 + (look.height - 0.97_f32) * 0.25_f32
      m = load(model)
      morph = Morphs.base(female)
      # A piece exists if the people model or the stand-in crowd body has it.
      has = ->(piece : String) { m.piece?(piece) || !!morph.try(&.model.piece?(piece)) }
      elder = look.hair == ELDER_HAIR
      pieces = [] of String
      pieces << (elder ? "head_old" : {"head_a", "head_b", "head_c"}[h % 3]) unless morph
      hair = look.hair_style.to_s
      capped = {:cap, :face_cap, :towel}.includes?(look.hat)
      hair = "buzz" if capped && {"short", "spiky", "messy"}.includes?(hair)
      pieces << "hair_#{hair}"
      pieces << "top_#{look.shirt_style}"
      bottom = "bottom_#{look.pants_style}"
      pieces << (has.call(bottom) ? bottom : "bottom_jeans")
      pieces << (look.shirt_style.in?(:uniform, :jersey) || h % 3 == 0 ? "feet_sneakers" : "feet_slippers")
      pieces << "hand_l"
      held = look.prop.in?(:umbrella, :bag, :phone, :fan, :bilao)
      pieces << (held ? "hand_r_grip" : "hand_r")
      pieces << "prop_#{look.prop}" if held
      pieces << "hat_#{look.hat}" unless look.hat == :none
      case look.shirt_style
      when :uniform
        pieces << "acc_belt" unless look.pants_style == :skirt
        pieces << ((female && look.pants_style == :skirt) || h % 3 == 0 ? "acc_necktie" : "acc_lanyard")
      when :polo
        pieces << "acc_lanyard" if h % 4 == 1
      end
      pieces << "acc_glasses" if elder && h % 2 == 0
      pieces << "acc_earrings" if female && h % 3 == 1 && has.call("acc_earrings")
      pieces.select! { |p| has.call(p) }
      shirt2 = case look.shirt_style
               when :jersey  then luminance(look.shirt) > 0.6 ? 0x1a2a55 : 0xffffff
               when :uniform then look.shirt
               else               look.shirt
               end
      Outfit.new(model, pieces, shirt2, height, 1_f32 + (g - body.girth) * 0.3_f32, body, !morph.nil?)
    end

    # Pieces a profile may name before the people model has them, and what
    # stands in meanwhile.
    PIECE_FALLBACKS = {"top_shirtup" => "top_rolled"}

    # A profile on the people model. Pieces the people model lacks (props)
    # are borrowed from the profile's `props` model, else a crowd body. With
    # no people model installed it falls back to a crowd body's pieces.
    def self.profile_outfit(look : Look, profile : Profile) : Outfit
      female = profile.female
      pieces = profile.pieces
      if look.role.driver? && look.hat == :face_cap
        pieces = pieces.map { |p| p == "hat_cap" ? "hat_face_cap" : p }
      end
      morph = Morphs.base(female)
      if base = morph
        pieces = pieces.map { |p| base.model.piece?(p) ? p : PIECE_FALLBACKS.fetch(p, p) }
      end
      stand_in = profile.props || crowd_body(female, look.girth, 0).name
      body = Body.new(stand_in, female, 1_f32)
      unless morph
        crowd = crowd_body(female, look.girth, 0)
        m = load(crowd.name)
        return Outfit.new(crowd.name, ["head_a"] + pieces.select { |p| m.piece?(p) }, profile.shirt2, 1_f32, 1_f32, crowd)
      end
      Outfit.new(stand_in, pieces, profile.shirt2, 1_f32, 1_f32, body, true)
    end

    def self.luminance(hex : Int32) : Float64
      (0.3 * ((hex >> 16) & 255) + 0.59 * ((hex >> 8) & 255) + 0.11 * (hex & 255)) / 255.0
    end

    # The skinned character for a look, cached by model, pieces, colours and
    # proportions (and, for a morphed local, the look's face and body seed).
    #
    # `profile` fixes the body and face (a special role's by default).
    def self.model(look : Look, profile : Profile? = Profiles.for(look.role)) : Character
      outfit = outfit(look, profile)
      height = (outfit.height * 50).round / 50_f32
      girth = outfit.girth.clamp(0.88_f32, 1.12_f32)
      girth = (girth * 50).round / 50_f32
      key = "#{outfit.model}|#{outfit.pieces.sort.join(',')}|#{look.skin},#{look.hair},#{look.shirt},#{outfit.shirt2},#{look.pants},#{look.shoes},#{look.accent}|#{height},#{girth}"
      key += "|morph#{profile ? profile.key : Heads.seed(look)}" if outfit.morph
      # Most random passers-by are unique, so this is a small least-recently
      # used cache rather than a permanent one: live actors keep their own
      # meshes, and characters nobody uses any more can be freed.
      if cached = @@characters.delete(key)
        return @@characters[key] = cached
      end
      @@characters.shift if @@characters.size >= CHARACTER_CACHE
      @@characters[key] = begin
        if outfit.morph && (body = outfit.body) && (base = Morphs.base(body.female))
          Morphs.character(base, look, outfit, profile)
        else
          m = load(outfit.model)
          names = m.resolve(outfit.pieces)
          shape_key = "#{outfit.model}|#{names.join(',')}"
          shape = cached_shape(shape_key) { Shape.new(m, names) }
          codes = shape.regions.map { |r| Paint.code(material(r, look, outfit.shirt2)).not_nil! }
          Character.new(shape, shape.colored(codes), height, girth, shape.colored_cards(codes))
        end
      end
    end

    # Drops every cached character (after swapping a people base in specs).
    def self.forget_characters : Nil
      @@characters.clear
    end

    # Room for the whole cast of passers-by (People::CAST) and the specials.
    CHARACTER_CACHE = 72
    # Piece combinations are nearly unique per person, so shapes (each with its
    # own geometry and ink hull) are cached least-recently-used as well.
    SHAPE_CACHE = 32

    private def self.cached_shape(key : String, & : -> Shape) : Shape
      if shape = @@shapes.delete(key)
        return @@shapes[key] = shape
      end
      @@shapes.shift if @@shapes.size >= SHAPE_CACHE
      @@shapes[key] = yield
    end

    def self.cached_characters : Int32
      @@characters.size
    end

    def self.cache_report : String
      "characters=#{@@characters.size} shapes=#{@@shapes.size} models=#{@@models.size} #{Morphs.cache_report}"
    end

    def self.material(name : String, look : Look, shirt2 : Int32) : G::Material3D
      case name
      when "skin"       then Paint.toon(look.skin, Finish::Skin, 0)
      when "hair"       then Paint.toon(look.hair, Finish::Hair, 0)
      when "hair_card"  then Paint.toon(look.hair, Finish::Hair, 0)
      when "shirt"      then Paint.toon(look.shirt, Finish::Cloth, 1)
      when "shirt2"     then Paint.toon(shirt2, Finish::Cloth, 1)
      when "pants"      then Paint.toon(look.pants, Finish::Cloth, 2)
      when "shoes"      then Paint.toon(look.shoes, Finish::Plastic, 1)
      when "accent"     then Paint.toon(look.accent, Finish::Cloth, 1)
      when "eyes_white" then Paint.toon(0xfbf7ee, Finish::Plastic, 0)
      when "eyes_dark"  then Paint.toon(0x1c1412, Finish::Plastic, 0)
      when "mouth"      then Paint.toon(0x3a1418, Finish::Plastic, 0)
      when "lips"       then Paint.toon(Skin.lips(look.skin), Finish::Skin, 0)
      when "iris"       then Paint.toon(0x3b2414, Finish::Plastic, 0)
      else
        if name.starts_with?("fixed_")
          _, hex, finish = name.split('_')
          Paint.toon(hex.to_i(16), finish_for(finish), finish == "cloth" ? 1 : 0)
        else
          Paint.toon(0xff00ff, Finish::Plastic, 0)
        end
      end
    end

    # Mixes two 0xRRGGBB colours, `t` of the way from `a` to `b`.
    def self.blend(a : Int32, b : Int32, t : Float64) : Int32
      channel = ->(shift : Int32) { (((a >> shift) & 0xff) * (1 - t) + ((b >> shift) & 0xff) * t).round.to_i }
      (channel.call(16) << 16) | (channel.call(8) << 8) | channel.call(0)
    end

    def self.finish_for(name : String) : Finish
      case name
      when "cloth"   then Finish::Cloth
      when "wood"    then Finish::Wood
      when "metal"   then Finish::Metal
      when "glass"   then Finish::Glass
      when "plastic" then Finish::Plastic
      else                Finish::Plastic
      end
    end
  end
end
