module JeepneyJam
  # How a piece hangs off its parent once its assembly breaks apart.
  enum Attach
    Loose # flies free as its own body
    Stuck # stays rigidly attached to its parent piece, sharing its body
    Ball  # ball joint with swing and twist limits (ragdoll limbs)
    Hinge # revolute joint about the piece axis (wheels, lids)
    Glue  # welded until a hard knock snaps it off
  end

  # One rigid piece of a breakable assembly, in its parent's frame.
  class Piece
    getter name : Symbol
    getter parts : Parts
    getter parent : Int32?
    getter offset : V
    getter rotation : Q
    getter attach : Attach
    getter axis : V
    getter swing : Float32
    getter twist : Float32
    getter density : Float32
    getter colliders : Array(P::ColliderPart)

    def initialize(@name, @parts, @parent, @offset, @rotation, @attach, @axis, @swing, @twist, @density, colliders)
      @colliders = colliders || Piece.fit(@parts)
    end

    # A box around the piece's geometry when no explicit collider is given.
    def self.fit(parts : Parts) : Array(P::ColliderPart)
      explicit = parts.colliders
      return explicit unless explicit.empty?
      return [] of P::ColliderPart if parts.items.empty?
      lo = V.new(Float32::MAX, Float32::MAX, Float32::MAX)
      hi = V.new(-Float32::MAX, -Float32::MAX, -Float32::MAX)
      parts.items.each do |item|
        if custom = item.mesh
          bounds = custom.bounds
          size = V.new((bounds.maximum.x - bounds.minimum.x) * item.size.x, (bounds.maximum.y - bounds.minimum.y) * item.size.y,
            (bounds.maximum.z - bounds.minimum.z) * item.size.z)
          mid = V.new((bounds.maximum.x + bounds.minimum.x) / 2 * item.size.x, (bounds.maximum.y + bounds.minimum.y) / 2 * item.size.y,
            (bounds.maximum.z + bounds.minimum.z) / 2 * item.size.z)
          half = Parts.rotated_half(size * 0.5_f32, item.rotation)
          center = item.center + item.rotation.rotate(mid)
        else
          half = Parts.rotated_half(item.size * 0.5_f32, item.rotation)
          center = item.center
        end
        a, b = center - half, center + half
        lo = V.new({lo.x, a.x}.min, {lo.y, a.y}.min, {lo.z, a.z}.min)
        hi = V.new({hi.x, b.x}.max, {hi.y, b.y}.max, {hi.z, b.z}.max)
      end
      half = (hi - lo) * 0.5_f32
      half = V.new({half.x, 0.04_f32}.max, {half.y, 0.04_f32}.max, {half.z, 0.04_f32}.max)
      [P::ColliderPart.new(:box, half, (lo + hi) * 0.5_f32)]
    end
  end

  # The pieces of a breakable thing. Piece 0 is the root, placed in the actor frame.
  class Blueprint
    getter pieces = [] of Piece
    # Optional skinned visual: given each piece's current frame relative to the
    # actor root, returns the draws for a mesh skinned to those frames.
    property skin : Proc(Array(Mat), Array(G::Draw3D))? = nil
    # A cheaper skinned visual for far off (Actor#far), if there is one.
    property far_skin : Proc(Array(Mat), Array(G::Draw3D))? = nil
    # Optional inverse-bind matrices and palette-sharing layer builder so
    # actors can update their bone palette in place each frame without allocating.
    property skin_bind : Array(Mat)? = nil
    property skin_layers : Proc(Bool, Array(Mat), Array(G::Draw3D))? = nil
    # Rigid blueprints draw intact as one baked mesh; pieces split only on break.
    property merged = true
    @intact : Array(G::Draw3D)? = nil

    def intact_draws : Array(G::Draw3D)
      @intact ||= begin
        sink = Parts::Sink.new
        frames = frames(nil)
        @pieces.each_with_index { |piece, i| sink.add(piece.parts, frames[i]) }
        sink.draws
      end
    end

    def add(name : Symbol, parts : Parts, offset : V = V.new, rotation : Q = Q.new, *, parent : Int32? = nil,
            attach : Attach = Attach::Loose, axis : V = JeepneyJam.v(0, -1, 0), swing = 0.9, twist = 0.4, density = 1.0,
            colliders : Array(P::ColliderPart)? = nil) : Int32
      raise ArgumentError.new("Parent piece must come first") if parent && parent >= @pieces.size
      @pieces << Piece.new(name, parts, parent, offset, rotation, attach, axis, swing.to_f32, twist.to_f32, density.to_f32, colliders)
      @pieces.size - 1
    end

    def index(name : Symbol) : Int32
      @pieces.index! { |piece| piece.name == name }
    end

    # Each piece's frame in the actor frame for a pose of extra local rotations.
    def frames(pose : Array(Q)?) : Array(Mat)
      frames_into(pose, Array(Mat).new(@pieces.size))
    end

    # Writes each piece's frame into *result*, reusing its backing storage.
    def frames_into(pose : Array(Q)?, result : Array(Mat)) : Array(Mat)
      result.clear
      @pieces.each_with_index do |piece, i|
        extra = pose.try(&.[i]?) || Q.new
        local = M::Transform3D.new(piece.offset, piece.rotation * extra).matrix
        result << ((parent = piece.parent) ? result[parent] * local : local)
      end
      result
    end

    # All colliders gathered into one compound in the actor frame, at rest.
    def compound : Array(P::ColliderPart)
      frames = frames(nil)
      result = [] of P::ColliderPart
      @pieces.each_with_index do |piece, i|
        q = Parts.matrix_rotation(frames[i])
        piece.colliders.each do |c|
          x, y, z, _ = frames[i].transform(c.offset.x, c.offset.y, c.offset.z)
          if c.kind.box?
            result << P::ColliderPart.new(:box, Parts.rotated_half(c.dimensions, q), V.new(x, y, z))
          else
            result << c.copy_with(offset: V.new(x, y, z))
          end
        end
      end
      result
    end
  end

  # What kind of thing an actor is, for scoring, reactions and collision layers.
  enum Kind
    Person
    Vehicle
    Stall
    Prop
  end

  # A live breakable assembly: intact it moves as one kinematic or fixed body;
  # shattered, each piece becomes a dynamic body tied together by its links.
  class Actor
    enum State
      Intact
      Broken
    end

    getter blueprint : Blueprint
    getter kind : Kind
    getter state = State::Intact
    getter root : Garnet::Entity
    getter body : P::Body?
    getter bodies = [] of P::Body
    getter joints = [] of P::Joint
    getter position : V
    getter yaw : Float32
    property pitch = 0_f32
    property lift = 0_f32
    property velocity = V.new
    property pose : Array(Q)
    property charged = false
    property broken_time = 0.0
    property tag : Symbol = :none
    @entities = [] of Garnet::Entity
    @body_of = {} of Int32 => Int32
    @movable : Bool
    @frame_buf = [] of Mat
    @skin_palette = [] of Mat
    @skin_draws_near : S::Drawables3D? = nil
    @skin_draws_far : S::Drawables3D? = nil
    @applied_far : Bool? = nil

    def initialize(@blueprint, @kind, world : Garnet::World, @container : Garnet::Entity, physics : P::World,
                   @position : V, @yaw : Float32, *, movable = true, solid = true)
      @movable = movable
      @pose = Array(Q).new(@blueprint.pieces.size) { Q.new }
      @root = world.create(@container)
      build_tree(world)
      place_root
      apply_pose if @blueprint.skin
      if solid
        category = case @kind
                   when .person?  then Layers::PEOPLE
                   when .vehicle? then Layers::TRAFFIC
                   else                Layers::WORLD
                   end
        compound = @blueprint.compound
        unless compound.empty?
          body = physics.compound(movable ? P::Kind::Kinematic : P::Kind::Fixed, compound, at: @position,
            category: category, mask: Layers::ALL)
          physics.teleport(body, @position, orientation)
          @body = body
        end
      end
    end

    def orientation : Q
      JeepneyJam.yaw(@yaw) * Q.axis_angle(JeepneyJam.v(1, 0, 0), @pitch)
    end

    def intact? : Bool
      @state.intact?
    end

    # Moves an intact actor; kinematic bodies follow on the next physics step.
    def move(physics : P::World, position : V, yaw : Float32, dt : Float64) : Nil
      return unless intact? && !@released
      @velocity = (position - @position) * (1 / {dt, 1e-4}.max).to_f32 if dt > 0
      @position = position
      @yaw = yaw
      place_root
      if (body = @body) && @movable
        physics.kinematic_target(body, @position + JeepneyJam.v(0, @lift, 0), orientation)
      end
    end

    # Jumps straight to `position` without sweeping the body through
    # everything in between (the tutorial's rewinds).
    def teleport(physics : P::World, position : V, yaw : Float32) : Nil
      return unless intact? && !@released
      @velocity = V.new
      @position = position
      @yaw = yaw
      place_root
      if (body = @body) && @movable
        physics.teleport(body, @position + JeepneyJam.v(0, @lift, 0), orientation)
      end
    end

    def apply_pose : Nil
      return unless intact? && !@released
      return if @blueprint.merged && @blueprint.skin.nil?
      if (bind = @blueprint.skin_bind) && (make_layers = @blueprint.skin_layers)
        frames = @blueprint.frames_into(@pose, @frame_buf)
        if @skin_palette.size != bind.size
          @skin_palette = Array(Mat).new(bind.size) { |i| frames[i] * bind[i] }
          @skin_draws_near = nil
          @skin_draws_far = nil
          @applied_far = nil
        else
          ptr = @skin_palette.to_unsafe
          bind.size.times { |i| ptr[i] = frames.unsafe_fetch(i) * bind.unsafe_fetch(i) }
        end
        if @applied_far != @far
          draws = if @far
                    @skin_draws_far ||= S::Drawables3D.adopt(make_layers.call(true, @skin_palette))
                  else
                    @skin_draws_near ||= S::Drawables3D.adopt(make_layers.call(false, @skin_palette))
                  end
          @root << draws
          @applied_far = @far
        end
        return
      end
      @blueprint.pieces.each_with_index do |piece, i|
        @entities[i] << S::Transform3D.new(position: piece.offset, orientation: piece.rotation * @pose[i])
      end
      if skin = (@far ? @blueprint.far_skin : nil) || @blueprint.skin
        @root << S::Drawables3D.adopt(skin.call(@blueprint.frames_into(@pose, @frame_buf)))
      end
    end

    # Whether it's far from the camera, to draw its far visual.
    property? far = false

    # Breaks the actor into dynamic bodies thrown by `kick`, spinning by `spin`.
    # The lowest a piece's joint may start when an actor breaks apart.
    FLOOR = 0.1_f32

    def shatter(world : Garnet::World, physics : P::World, kick : V, spin : V = V.new) : Nil
      return unless intact? && !@released
      frames = @blueprint.frames(@pose)
      origin = M::Transform3D.new(@position + JeepneyJam.v(0, @lift, 0), orientation).matrix
      # Never break apart below the ground: pieces started inside the ground
      # slab get pushed out of its underside and fall through the road.
      lowest = frames.min_of { |f| (origin * f).transform(0_f32, 0_f32, 0_f32)[1] }
      if lowest < FLOOR
        origin = Mat.identity.translate(0_f32, FLOOR - lowest, 0_f32) * origin
      end
      if body = @body
        physics.remove(body)
        @body = nil
      end
      @root.kill!
      @entities.clear
      @root = world.create(@container)
      owners = Array(Int32).new(@blueprint.pieces.size, -1)
      @blueprint.pieces.each_with_index do |piece, i|
        parent = piece.parent
        owners[i] = (piece.attach.stuck? && parent) ? owners[parent] : i
      end
      # Create a body for every piece that owns one, with the colliders of its stuck children.
      @blueprint.pieces.each_with_index do |piece, i|
        next unless owners[i] == i
        world_frame = origin * frames[i]
        q = Parts.matrix_rotation(world_frame)
        x, y, z, _ = world_frame.transform(0_f32, 0_f32, 0_f32)
        colliders = [] of P::ColliderPart
        inverse = frames[i].inverse_affine_3d?.not_nil!
        @blueprint.pieces.each_with_index do |other, k|
          next unless owners[k] == i
          relative = inverse * frames[k]
          rq = Parts.matrix_rotation(relative)
          other.colliders.each do |c|
            cx, cy, cz, _ = relative.transform(c.offset.x, c.offset.y, c.offset.z)
            colliders << (c.kind.box? ? P::ColliderPart.new(:box, Parts.rotated_half(c.dimensions, rq), V.new(cx, cy, cz)) : c.copy_with(offset: V.new(cx, cy, cz)))
          end
        end
        colliders << P::ColliderPart.new(:sphere, JeepneyJam.v(0.05, 0, 0)) if colliders.empty?
        body = physics.compound(:dynamic, colliders, at: V.new(x, y, z), category: Layers::DEBRIS, mask: Layers::ALL & ~Layers::SENSORS)
        physics.teleport(body, V.new(x, y, z), q)
        physics.material(body, friction: 0.7_f32, restitution: 0.25_f32, density: piece.density * 300_f32)
        physics.damping(body, linear: 0.05_f32, angular: 0.4_f32)
        physics.sleep_threshold(body, linear: 0.25_f32, angular: 0.4_f32)
        @body_of[i] = @bodies.size
        @bodies << body
        # Exaggerated launch: inherited motion plus the kick, a little randomness per piece.
        jitter = JeepneyJam.v(::Math.sin(i * 12.9898) * 0.25, ::Math.cos(i * 4.1414) * 0.2, ::Math.sin(i * 7.31) * 0.25)
        physics.velocity(body, @velocity + kick * (1_f32 + jitter.y).to_f32 + jitter * (kick.y.abs * 0.6_f32).to_f32)
        physics.angular_velocity(body, spin + jitter * 6_f32)
      end
      # Links between owning pieces, defined at the blueprint's rest pose.
      rest_frames = @blueprint.frames(nil)
      @blueprint.pieces.each_with_index do |piece, i|
        next unless owners[i] == i
        next unless parent = piece.parent
        owner = owners[parent]
        a, b = @bodies[@body_of[owner]], @bodies[@body_of[i]]
        relative = rest_frames[owner].inverse_affine_3d?.not_nil! * rest_frames[i]
        anchor = relative.transform(0_f32, 0_f32, 0_f32)
        first_anchor = V.new(anchor[0], anchor[1], anchor[2])
        case piece.attach
        when .ball?
          rest = Parts.matrix_rotation(relative)
          axis = piece.axis
          @joints << physics.spherical_joint(a, b, first_anchor: first_anchor, axis: rest.rotate(axis), second_axis: axis,
            swing: piece.swing, twist: -piece.twist..piece.twist, break_impulse: 900_f32)
        when .hinge?
          rest = Parts.matrix_rotation(relative)
          @joints << physics.revolute_joint(a, b, first_anchor: first_anchor, axis: rest.rotate(piece.axis), second_axis: piece.axis,
            break_impulse: 60_f32)
        when .glue?
          @joints << physics.fixed_joint(a, b, first_anchor: first_anchor, break_impulse: 25_f32)
        else
        end
      end
      # Rebuild visuals: owners follow their bodies, stuck pieces ride along.
      @entities = Array(Garnet::Entity).new(@blueprint.pieces.size) { @root }
      @blueprint.pieces.each_with_index do |piece, i|
        owner = owners[i]
        if owner == i
          e = world.create(@root)
        else
          relative = frames[owner].inverse_affine_3d?.not_nil! * frames[i]
          e = world.create(@entities[owner])
          e << S::Transform3D.new(relative)
        end
        e << S::Drawables3D.new(piece.parts.draws)
        @entities[i] = e
      end
      @owners = owners
      @state = State::Broken
      @broken_time = 0.0
      sync(physics)
    end

    @owners : Array(Int32)? = nil

    # Copies body poses onto shattered pieces.
    def sync(physics : P::World) : Nil
      return unless @state.broken? && !@released
      owners = @owners.not_nil!
      worlds = Array(Mat?).new(owners.size, nil)
      owners.each_with_index do |owner, i|
        next unless owner == i
        pose = physics.pose(@bodies[@body_of[i]])
        @entities[i] << S::Transform3D.new(position: pose.position, orientation: pose.orientation)
        worlds[i] = M::Transform3D.new(pose.position, pose.orientation).matrix
      end
      if skin = @blueprint.skin
        rest = @blueprint.frames(@pose)
        frames = owners.map_with_index do |owner, i|
          base = worlds[owner].not_nil!
          owner == i ? base : base * (rest[owner].inverse_affine_3d?.not_nil! * rest[i])
        end
        @root << S::Drawables3D.new(skin.call(frames))
      end
    end

    # Body of the piece named `name` once broken.
    def body_for(name : Symbol) : P::Body?
      i = @blueprint.index(name)
      owner = @owners.try(&.[i]) || return nil
      @body_of[owner]?.try { |b| @bodies[b]? }
    end

    def piece_position(physics : P::World, name : Symbol) : V?
      body_for(name).try { |b| physics.position(b) }
    end

    def settled?(physics : P::World) : Bool
      @bodies.all? { |b| physics.sleeping?(b) || physics.velocity(b).x.abs + physics.velocity(b).y.abs + physics.velocity(b).z.abs < 0.6 }
    end

    getter? released = false

    def release(physics : P::World) : Nil
      return if @released
      @released = true
      @body_of.clear
      @body.try { |b| physics.remove(b) }
      @body = nil
      @bodies.each { |b| physics.remove(b) }
      @bodies.clear
      @joints.clear
      @root.kill!
    end

    private def build_tree(world : Garnet::World) : Nil
      if @blueprint.merged && @blueprint.skin.nil?
        @root << S::Drawables3D.new(@blueprint.intact_draws)
        @blueprint.pieces.size.times { @entities << @root }
        return
      end
      @blueprint.pieces.each_with_index do |piece, i|
        parent = piece.parent
        e = world.create(parent ? @entities[parent] : @root)
        e << S::Transform3D.new(position: piece.offset, orientation: piece.rotation)
        e << S::Drawables3D.new(piece.parts.draws) unless piece.parts.items.empty?
        @entities << e
      end
    end

    private def place_root : Nil
      @root << S::Transform3D.new(position: @position + JeepneyJam.v(0, @lift, 0), orientation: orientation)
    end
  end
end
