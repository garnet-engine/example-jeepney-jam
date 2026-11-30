module JeepneyJam
  # The driver's yard: his house, the hot concrete, the lawn chair where he
  # naps after a run, and the spot where the jeepney parks. Laid out in its
  # own frame: +Z faces the street, the jeepney parks across the middle and
  # the chair sits in front of it. The finish screen builds it on its own;
  # a run builds it into a gap in the street's frontage at the end of the
  # route, so the ride home drives straight in.
  class Yard
    # The chair's seat height, and his hip joints' height above it.
    SEAT = 0.45_f32
    HIPS = 0.16_f32
    # Distance from the yard's origin to the line of the street frontage.
    FRONT = 8_f32
    # Where the jeepney parks: its body centre and heading (yaw).
    PARK     = JeepneyJam.v(1.0, 0, -3.8)
    PARK_YAW = -1.05_f32
    CHAIR    = JeepneyJam.v(-1.0, 0, 0.4)

    getter root : Garnet::Entity
    getter origin : V
    getter yaw : Float32
    getter location : Location
    getter driver : Actor? = nil
    @time = 0.0
    @chicken : Actor? = nil
    @dog : Actor? = nil
    @street : Street
    @fronts : Tuple(Float32, Float32, Float32)

    # The nearest the frontage line comes, across the lot.
    private def front : Float32
      {@fronts[0], @fronts[1], @fronts[2]}.min
    end

    # `left` and `right` are the open stretch of frontage in yard x, when
    # the yard is embedded in a street.
    def initialize(@world : Garnet::World, parent : Garnet::Entity, @physics : P::World, @origin : V, @yaw : Float32,
                   @look : Look, *, @embedded = false, @left = -17_f32, @right = 17_f32, jeepney = false,
                   street : Street? = nil, staged = false, fronts : Tuple(Float32, Float32, Float32)? = nil,
                   @location : Location = Location::Barangay)
      # Where the street's frontage line runs at the left wall, the middle
      # and the right wall (the road may bend past the lot); nothing of
      # the yard reaches past it onto the pavement.
      @fronts = fronts || {FRONT, FRONT, FRONT}
      @root = @world.create(parent)
      @root << S::Transform3D.new(position: @origin, orientation: JeepneyJam.yaw(@yaw))
      root = @root
      # The street's own builder puts up the houses, so they match the route.
      @street = street || Street.new(Road.new(1), @world, @root, @physics, 1, location: @location)
      dice = Dice.new(31)
      # Built a piece at a time (see `build`), so putting it up on the way
      # home never holds up a frame.
      case @location
      in .makati?
        @stages << -> { makati_yard(root) }
        @stages << -> { Sets.jeepney(@world, root, PARK, PARK_YAW); nil } if jeepney
        @stages << -> { makati_props(root) }
      in .coastal?
        @stages << -> { coastal_yard(root) }
        @stages << -> { Sets.jeepney(@world, root, PARK, PARK_YAW); nil } if jeepney
        @stages << -> { coastal_props(root) }
      in .barangay?
        @stages << -> { yard(root) }
        @stages << -> { house(root, dice) }
        5.times { |row| @stages << -> { neighbours(root, row) } }
        @stages << -> { back_wall(root, dice) }
        @stages << -> { side_walls(root, dice) }
        @stages << -> { gate(root) }
        @stages << -> { Sets.backdrop(@world, root, -24_f32, 9) }
        @stages << -> { utility_pole(root, JeepneyJam.v(1.8, 0, -8.6)) }
        @stages << -> { clutter(root, Dice.new(57)) }
        @stages << -> { laundry(root, dice, JeepneyJam.v(-2.6, 0, -8.2), JeepneyJam.v(-8.4, 0, -8.6)) }
        # The jeepney, washed and parked right behind him, its side and front
        # flair catching the sun (a run parks its own jeepney here instead).
        @stages << -> { Sets.jeepney(@world, root, PARK, PARK_YAW); nil } if jeepney
        @stages << -> do
          chair(CHAIR)
          table(CHAIR + JeepneyJam.v(-0.95, 0, 0.3))
          water_drum(root, JeepneyJam.v(12.6, 0, -7.6))
        end
        @stages << -> { props(dice) }
      end
      build(Float64::MAX) unless staged
    end

    # Runs build stages for up to `budget` milliseconds; true once it's all up.
    def build(budget : Float64) : Bool
      start = Time.instant
      while stage = @stages.shift?
        stage.call
        break if (Time.instant - start).total_milliseconds > budget
      end
      @stages.empty?
    end

    def built? : Bool
      @stages.empty?
    end

    # The meshes of everything built so far, to upload before it's in view,
    # and how many of them have been.
    getter meshes = [] of G::Mesh3D
    property warmed = 0

    @stages = Deque(Proc(Nil)).new

    private def place(root : Garnet::Entity, draws : Array(G::Draw3D)) : Garnet::Entity
      draws.each { |d| @meshes << d.mesh }
      e = @world.create(root)
      e << S::Drawables3D.new(draws)
      e
    end

    # The houses' footprints and roof heights in the yard's frame: a centre
    # on the facade line, the facade's heading, its width, depth and height.
    getter roofs = [] of Tuple(V, Float64, Float64, Float64, Float32)

    private def skyline(facade : V, yaw : Float64, width : Float64, depth : Float64, height : Float32) : Nil
      @roofs << {facade, yaw, width, depth, height}
    end

    # The highest angle above the horizon the rooftops reach, seen from
    # `eye` looking along `bearing` (a horizontal direction), in the
    # yard's frame. Tanks and parapets stand a little above the roof.
    def roofline(eye : V, bearing : V) : Float64
      best = -1.0
      dir = JeepneyJam.v(bearing.x, 0, bearing.z).normalized
      d = 1.0
      while d < 70
        p = eye + dir * d.to_f32
        @roofs.each do |(c, yaw, width, depth, height)|
          # Into the lot's frame: X along the facade, +Z away from it.
          dx, dz = (p.x - c.x).to_f64, (p.z - c.z).to_f64
          lx = dx * ::Math.cos(yaw) - dz * ::Math.sin(yaw)
          lz = dx * ::Math.sin(yaw) + dz * ::Math.cos(yaw)
          next unless lx.abs <= width / 2 && 0 <= lz <= depth
          best = {best, ::Math.atan2(height + 1.6 - eye.y, d)}.max
        end
        d += 0.5
      end
      best
    end

    # The lowest angle above the horizon that clears every roof along
    # `bearing` from `eye` (both in the yard's frame): the yard's own houses
    # from their footprints, the street's frontage from its colliders.
    def clear_elevation(eye : V, bearing : V) : Float64
      roof = roofline(eye, bearing)
      flat = JeepneyJam.v(bearing.x, 0, bearing.z).normalized
      turn = JeepneyJam.yaw(@yaw)
      from = world(eye)
      e = 0.05
      while e < 0.75
        local = JeepneyJam.v(flat.x * ::Math.cos(e), ::Math.sin(e), flat.z * ::Math.cos(e))
        break unless @physics.raycast(from, turn.rotate(local), 90_f32, mask: Layers::WORLD)
        e += 0.01
      end
      # Parapets, tanks and aerials stand a little above the colliders.
      {roof, e + 0.04}.max
    end

    private def props(dice : Dice) : Nil
      {
        {:hoop, JeepneyJam.v(14.0, 0, -6.4), -0.9},
        {:plants, JeepneyJam.v(-6.6, 0, -6.6), 0.2},
        {:plants, JeepneyJam.v(-4.2, 0, -8.3), 0.0},
        {:jugs, JeepneyJam.v(11.6, 0, -8.3), 0.5},
        {:crates, JeepneyJam.v(14.6, 0, -8.2), -0.3},
        {:bicycle, JeepneyJam.v(-7.4, 0, -4.0), 1.2},
        {:sari_sari, JeepneyJam.v(-10.2, 0, -6.6), 0.0},
      }.each do |(kind, at, yaw)|
        prop(Props.build(kind, dice).blueprint, at, yaw.to_f32)
      end
      @chicken = Actor.new(Critters.chicken(Dice.new(77), rigged: true).blueprint, Kind::Prop, @world, @root, @physics, JeepneyJam.v(-2.5, 0, 1.5), 1.2_f32, solid: false)
      settle_driver unless @embedded
    end

    # A point in the yard's frame, in the world.
    def world(local : V) : V
      @origin + JeepneyJam.yaw(@yaw).rotate(local)
    end

    # A heading in the yard's frame, in the world.
    def heading(local_yaw : Float64) : Float64
      local_yaw + @yaw
    end

    # Puts him in the chair, asleep, with the dog in the jeepney's shade.
    def settle_driver : Nil
      return if @driver
      look = @look.copy_with(hat: :face_cap)
      profile = Characters::Profiles::DRIVER_NAPPING
      # His hips settle a little above and in front of the seat.
      seat = SEAT + HIPS - Characters.model(look, profile).pivots[People::PELVIS].y
      @driver = Actor.new(People.blueprint(look, profile), Kind::Person, @world, @root, @physics,
        CHAIR + JeepneyJam.v(0, seat, -0.07), 0_f32, solid: false)
      @driver.not_nil!.pitch = 0_f32
      # The dog has found the only shade: under the jeepney.
      @dog = prop(Critters.dog(Dice.new(5)).blueprint, PARK + JeepneyJam.v(-1.2, 0, 0.6), 2.4_f32)
      update(0.0)
    end

    # What a vehicle in the yard has to keep clear of, in its frame: solid
    # things as circles (centre, radius) on the ground...
    def obstacles : Array(Tuple(V, Float32))
      [
        {JeepneyJam.v(@right - 1.7, 0, 3.4), 1.6_f32},  # tree by the gate (its canopy hangs low)
        {JeepneyJam.v(@left + 3.0, 0, -2.5), 1.4_f32},  # tree by the store
        {JeepneyJam.v(@left + 2.6, 0, 4.4), 1.3_f32},   # tricycle
        {JeepneyJam.v(@right - 2.6, 0, 0.6), 1.0_f32},  # motorbike
        {JeepneyJam.v(-8.6, 0, 1.4), 1.1_f32},          # table set
        {CHAIR, 0.5_f32},
        {CHAIR + JeepneyJam.v(-0.95, 0, 0.3), 0.45_f32}, # side table
        {JeepneyJam.v(12.6, 0, -7.6), 0.45_f32},         # water drum
        {JeepneyJam.v(-2.4, 0, -6.9), 0.8_f32},          # wash basin
        {JeepneyJam.v(@right - 1.0, 0, -5.0), 0.8_f32},  # tyre planter
        {JeepneyJam.v(@right - 1.9, 0, -3.8), 0.8_f32},  # tyre
        {JeepneyJam.v(14.0, 0, -6.4), 0.4_f32},          # hoop
        {JeepneyJam.v(11.6, 0, -8.3), 0.5_f32},          # jugs
        {JeepneyJam.v(14.6, 0, -8.2), 0.6_f32},          # crates
        {JeepneyJam.v(-7.4, 0, -4.0), 1.0_f32},          # bicycle
        {JeepneyJam.v(-6.0, 0, -6.7), 0.4_f32},          # gas bottle
        {JeepneyJam.v(-5.4, 0, -5.6), 0.4_f32},          # crate stool
      ]
    end

    # ... and walls as segments: the side walls with the gate's leaves
    # folded against them, and the back wall.
    def walls : Array(Tuple(V, V))
      [
        {JeepneyJam.v(@left + 0.45, 0, -9.2), JeepneyJam.v(@left + 0.45, 0, @fronts[0] - 0.3)},
        {JeepneyJam.v(@right - 0.45, 0, -9.2), JeepneyJam.v(@right - 0.45, 0, @fronts[2] - 0.3)},
        {JeepneyJam.v(@left, 0, -9.0), JeepneyJam.v(@right, 0, -9.0)},
      ]
    end

    # Moves the whole yard, built or not, to a new spot (the next home
    # stretch along the road).
    def relocate(@origin : V, @yaw : Float32) : Nil
      @root << S::Transform3D.new(position: @origin, orientation: JeepneyJam.yaw(@yaw))
    end

    # He gets up for another run: the chair empties and the dog wanders off.
    def wake : Nil
      @driver.try(&.release(@physics))
      @driver = nil
      @dog.try(&.release(@physics))
      @dog = nil
    end

    # His head, in the world.
    def driver_head : V
      world(CHAIR + JeepneyJam.v(0, 1.25, 0.03))
    end

    def update(dt : Float64) : Nil
      @time += dt
      if d = @driver
        People.pose(:lounge, @time, 1.0, d.pose)
        d.apply_pose
      end
      @chicken.try { |c| scratch_about(c, dt) }
    end

    # The rooster wanders the front of the yard: struts to a spot, pecks at
    # the ground a few times, and picks another.
    CHICKEN_AREA = {-4.5..0.5, 0.8..2.6}
    STRIDE       = 0.11
    @chick_at = JeepneyJam.v(-2.5, 0, 1.5)
    @chick_yaw = 1.2
    @chick_to : V? = nil
    @chick_peck = 0.0
    @chick_phase = 0.0
    @chick_walk = 0.0
    @chick_dice = Dice.new(78)

    private def scratch_about(c : Actor, dt : Float64) : Nil
      if @chick_peck > 0
        @chick_peck -= dt
        @chick_walk = {@chick_walk - dt * 4, 0.0}.max
        peck = (@chick_peck % 0.55) / 0.55
      else
        peck = 0.0
        to = @chick_to ||= JeepneyJam.v(@chick_dice.range(CHICKEN_AREA[0].begin, CHICKEN_AREA[0].end), 0,
          @chick_dice.range(CHICKEN_AREA[1].begin, CHICKEN_AREA[1].end))
        d = to - @chick_at
        distance = ::Math.sqrt((d.x * d.x + d.z * d.z).to_f64)
        if distance < 0.05
          @chick_to = nil
          @chick_peck = 0.55 * (@chick_dice.int(3) + 1)
        else
          # Turn toward it, then strut.
          want = ::Math.atan2(d.x.to_f64, d.z.to_f64)
          turn = ((want - @chick_yaw + ::Math::PI) % (2 * ::Math::PI)) - ::Math::PI
          @chick_yaw += turn.clamp(-dt * 4, dt * 4)
          @chick_walk = {@chick_walk + dt * 4, turn.abs < 0.6 ? 1.0 : 0.3}.min
          step = {0.45 * @chick_walk * dt, distance}.min
          @chick_at = @chick_at + d * (step / distance).to_f32
          @chick_phase += step / STRIDE * ::Math::PI
        end
      end
      bob = (::Math.sin(@chick_phase * 2).abs * 0.012 * @chick_walk).to_f32
      c.move(@physics, @chick_at + JeepneyJam.v(0, bob, 0), @chick_yaw.to_f32, dt)
      Critters.walk(c.pose, @chick_phase, @chick_walk, peck)
      c.apply_pose
    end

    private def prop(blueprint : Blueprint, at : V, yaw : Float32) : Actor
      Actor.new(blueprint, Kind::Prop, @world, @root, @physics, at, yaw, movable: false, solid: false)
    end

    BLOCK   = Paint.toon(0xb8b0a4, Finish::Plaster, 4)
    MORTAR  = Paint.toon(0x8f887c, Finish::Plaster, 4)
    SLAB    = Paint.toon(0xddd6c6, Finish::Plaster, 3)
    SLABS   = [0xd6cfbe, 0xe2dccb, 0xcfc7b6, 0xdad2c0].map { |c| Paint.toon(c, Finish::Plaster, 4) }
    OIL     = Paint.toon(0x4a4440, Finish::Plaster, 4)
    DIRT    = Paint.toon(0xc9a878, Finish::Plaster, 3)
    PEBBLE  = Paint.toon(0x9a8f80, Finish::Plaster, 4)
    MOSS    = Paint.toon(0x6d7a3a, Finish::Plaster, 4)
    GATE    = Paint.toon(0x2f7a4a, Finish::Paint, 4)

    # A hollow-block wall from (x0, z0) to (x1, z1), 2.3 m tall: mortar
    # courses, pilasters every few metres, a rendered and painted stretch,
    # damp at the foot and broken bottle glass along the top.
    private def block_wall(b : Batch, dice : Dice, x0 : Float32, z0 : Float32, x1 : Float32, z1 : Float32, paint : G::Material3D? = nil) : Nil
      dx, dz = x1 - x0, z1 - z0
      length = ::Math.sqrt(dx * dx + dz * dz).to_f32
      t = Mat.identity.translate(x0, 0_f32, z0) * Mat.identity.rotate_y(::Math.atan2(dx, dz).to_f32 - (::Math::PI / 2).to_f32)
      # Wall frame: +X along the wall, faces at z = -0.1 and +0.1.
      b.box(JeepneyJam.v(0, 0, -0.1), JeepneyJam.v(length, 2.3, 0.1), BLOCK, transform: t)
      painted_to = paint ? dice.range(length * 0.3, length * 0.7) : 0_f32
      [-1, 1].each do |face|
        z = face * 0.102_f32
        lo, hi = face < 0 ? {z - 0.006_f32, z} : {z, z + 0.006_f32}
        # Courses every 0.2 m, with staggered head joints.
        (1..10).each do |course|
          y = course * 0.2_f32
          b.box(JeepneyJam.v(0, y - 0.012, lo), JeepneyJam.v(length, y + 0.012, hi), MORTAR, transform: t, ink: false)
        end
        (0...11).each do |course|
          x = course.odd? ? 0.2_f32 : 0.4_f32
          while x < length
            if x > painted_to || face > 0
              b.box(JeepneyJam.v(x - 0.012, course * 0.2, lo), JeepneyJam.v(x + 0.012, course * 0.2 + 0.2, hi), MORTAR, transform: t, ink: false)
            end
            x += 0.4_f32
          end
        end
        # Damp creeping up from the ground, and moss in the corner.
        b.box(JeepneyJam.v(0, 0, lo - 0.002), JeepneyJam.v(length, dice.range(0.18, 0.35), hi + 0.002), Street::SOOT, transform: t, ink: false)
        3.times do
          mx = dice.range(0, length - 1)
          b.box(JeepneyJam.v(mx, 0, lo - 0.004), JeepneyJam.v(mx + dice.range(0.4, 1.2), dice.range(0.1, 0.5), hi + 0.004), MOSS, transform: t, ink: false)
        end
        # Rust and rain streaks from the top.
        (dice.int(4) + 2).times do
          sx = dice.range(0.2, length - 0.4)
          b.box(JeepneyJam.v(sx, dice.range(0.8, 1.7), lo - 0.006), JeepneyJam.v(sx + dice.range(0.08, 0.3), 2.3, hi + 0.006), Street::STAIN, transform: t, ink: false)
        end
      end
      # A rendered, painted stretch on the yard side.
      if paint
        b.box(JeepneyJam.v(0, 0.25, -0.112), JeepneyJam.v(painted_to, 2.05, -0.1), paint, transform: t, ink: false)
        b.box(JeepneyJam.v(painted_to - dice.range(0.3, 0.8), 0.25, -0.114), JeepneyJam.v(painted_to, dice.range(0.8, 1.6), -0.108), BLOCK, transform: t, ink: false)
      end
      # Pilasters and the cap.
      x = 0_f32
      while x <= length + 0.01
        b.box(JeepneyJam.v(x - 0.15, 0, -0.16), JeepneyJam.v(x + 0.15, 2.45, 0.16), Street::COLUMNS[1], transform: t)
        # Rebar left sticking out for the next storey that never came.
        2.times { |k| b.box(JeepneyJam.v(x - 0.06 + k * 0.1, 2.45, -0.02), JeepneyJam.v(x - 0.04 + k * 0.1, 2.45 + dice.range(0.2, 0.6), 0.0), Street::RUSTY, transform: t, ink: false) }
        x += 3_f32
      end
      b.box(JeepneyJam.v(0, 2.3, -0.12), JeepneyJam.v(length, 2.36, 0.12), Street::CONCRETE, transform: t)
      shards = [0x2f8a3a, 0x7a3a12, 0xe8f4f0].map { |c| Paint.toon(c, Finish::Glass, 0) }
      x = 0.15_f32
      while x < length - 0.1
        h = dice.range(0.06, 0.16)
        g = t * Mat.identity.translate(x, 2.36_f32, dice.range(-0.06, 0.06)) * Mat.identity.rotate_z(dice.range(-0.3, 0.3))
        b.box(JeepneyJam.v(-0.04, 0, -0.01), JeepneyJam.v(0.04, h, 0.01), shards[dice.int(3)], transform: g, ink: false)
        x += dice.range(0.1, 0.25)
      end
    end

    # Hollow-block walls closing the yard off from the neighbours' lots.
    private def side_walls(root, dice) : Nil
      b = Batch.new
      block_wall(b, dice, @left, -9.2_f32, @left, @fronts[0] - 0.9_f32, Paint.toon(0xf0b4c8, Finish::Paint, 4))
      block_wall(b, dice, @right, @fronts[2] - 0.9_f32, @right, -9.2_f32, nil)
      # A concrete apron from the pavement in to the yard, where he turns in.
      b.box(JeepneyJam.v(@left + 0.3, 0, 3.1), JeepneyJam.v(@right - 0.3, 0.05, front - 0.3), Paint.toon(0xd6cfbe, Finish::Plaster, 3), ink: false)
      # Tyre tracks worn into it.
      [-1.0, 1.0].each do |off|
        b.box(JeepneyJam.v(-6, 0.05, 3.3 + off), JeepneyJam.v(10, 0.052, 3.7 + off), Paint.toon(0xc2b9a7, Finish::Plaster, 4), ink: false)
      end
      place(root, b.draws)
    end

    # The front gateway: block gateposts with lamps, and a welded steel gate
    # folded back against the side walls.
    private def gate(root) : Nil
      p = Parts.new
      [{@left, @fronts[0]}, {@right, @fronts[2]}].each do |(x, line)|
        front = line - 0.7_f32
        side = x < 0 ? 1_f32 : -1_f32
        p.box(JeepneyJam.v(x, 1.4, front), JeepneyJam.v(0.5, 2.8, 0.5), Street::COLUMNS[0])
        p.box(JeepneyJam.v(x, 2.86, front), JeepneyJam.v(0.62, 0.12, 0.62), Street::CONCRETE)
        p.sphere(JeepneyJam.v(x, 3.1, front), JeepneyJam.v(0.32, 0.36, 0.32), Paint.toon(0xfff6d8, Finish::Glass, 1))
        p.cylinder(JeepneyJam.v(x, 2.95, front), JeepneyJam.v(0.2, 0.08, 0.2), Street::DARK)
        # Two leaves, each 2 m, folded flat along the wall on the yard side.
        2.times do |leaf|
          z0 = front - 0.4_f32 - leaf * 2.05_f32
          gx = x + side * (0.3_f32 + leaf * 0.08_f32)
          rot = JeepneyJam.yaw(::Math::PI / 2)
          p.box(JeepneyJam.v(gx, 1.0, z0 - 1.0), JeepneyJam.v(2.0, 0.08, 0.06), GATE, rotation: rot)
          p.box(JeepneyJam.v(gx, 2.1, z0 - 1.0), JeepneyJam.v(2.0, 0.08, 0.06), GATE, rotation: rot)
          p.box(JeepneyJam.v(gx, 0.15, z0 - 1.0), JeepneyJam.v(2.0, 0.08, 0.06), GATE, rotation: rot)
          # Sheet on the lower half, bars above with spear tips.
          p.box(JeepneyJam.v(gx, 0.58, z0 - 1.0), JeepneyJam.v(1.96, 0.82, 0.02), GATE, rotation: rot, ink: false)
          p.box(JeepneyJam.v(gx + side * 0.012, 0.58, z0 - 1.0), JeepneyJam.v(1.2, 0.3, 0.01), Street::RUSTY, rotation: rot, ink: false) if leaf == 0
          9.times do |k|
            bz = z0 - 0.1_f32 - k * 0.225_f32
            p.box(JeepneyJam.v(gx, 1.62, bz), JeepneyJam.v(0.03, 1.2, 0.03), GATE, ink: false)
            p.wedge(JeepneyJam.v(gx, 2.28, bz), JeepneyJam.v(0.06, 0.12, 0.06), GATE, ink: false)
          end
          [0.0, 2.0].each { |o| p.box(JeepneyJam.v(gx, 1.15, z0 - o), JeepneyJam.v(0.07, 2.3, 0.07), GATE) }
        end
      end
      place(root, p.draws)
    end

    # Bleached, cracked concrete slabs with oil stains and patch repairs, a
    # gutter along the front and baked dirt with weeds round the edges.
    # Placed in the run's street, the dirt stops short of the pavement and
    # spreads out behind the neighbours instead.
    private def yard(root) : Nil
      b = Batch.new
      dice = Dice.new(3)
      if @embedded
        b.box(JeepneyJam.v(@left, -0.1, -30), JeepneyJam.v(@right, 0.02, front - 0.3), DIRT, ink: false)
        # Under the pavement's edge too, wherever the road bends away, so no
        # sky shows between the lot and the kerb.
        b.box(JeepneyJam.v(@left - 2, -0.2, front - 1), JeepneyJam.v(@right + 2, -0.03, FRONT + 3), DIRT, ink: false)
        b.box(JeepneyJam.v(-60, -0.1, -60), JeepneyJam.v(60, 0, -1.5), DIRT, ink: false)
      else
        b.box(JeepneyJam.v(-40, -0.1, -40), JeepneyJam.v(40, 0, 40), DIRT, ink: false)
      end
      # Slabs poured a bay at a time, each a slightly different pour.
      x0, x1, z0, z1 = @left + 0.3_f32, @right - 0.3_f32, -9_f32, 3.2_f32
      x = x0
      while x < x1
        z = z0
        nx = {x + 3_f32, x1}.min
        while z < z1
          nz = {z + 3_f32, z1}.min
          lift = dice.range(0.045, 0.06)
          b.box(JeepneyJam.v(x + 0.02, 0, z + 0.02), JeepneyJam.v(nx - 0.02, lift, nz - 0.02), dice.pick(SLABS), ink: false)
          z = nz
        end
        x = nx
      end
      b.box(JeepneyJam.v(x0, 0, z0), JeepneyJam.v(x1, 0.04, z1), MORTAR, ink: false)
      # Cracks: jagged chains of short segments.
      18.times do
        cx, cz = dice.range(x0 + 1, x1 - 1), dice.range(z0 + 0.5, z1 - 0.5)
        a = dice.range(0, 3.1)
        (dice.int(4) + 2).times do
          l = dice.range(0.25, 0.7)
          t = Mat.identity.translate(cx, 0.062_f32, cz) * Mat.identity.rotate_y(a)
          b.box(JeepneyJam.v(0, 0, -0.012), JeepneyJam.v(l, 0.003, 0.012), MORTAR, transform: t, ink: false)
          cx += ::Math.cos(a).to_f32 * l
          cz -= ::Math.sin(a).to_f32 * l
          a += dice.range(-0.7, 0.7)
        end
      end
      # Patch repairs and oil drips where the jeepney always parks.
      6.times do
        px, pz = dice.range(x0 + 1, x1 - 2), dice.range(z0 + 1, z1 - 1)
        b.box(JeepneyJam.v(px, 0, pz), JeepneyJam.v(px + dice.range(0.5, 1.4), 0.064, pz + dice.range(0.4, 1.0)), dice.pick(Street::PATCHES), ink: false)
      end
      p = Parts.new
      10.times do
        at = PARK + JeepneyJam.v(dice.range(-2.5, 2.5), 0.062, dice.range(-1.2, 1.2))
        size = dice.range(0.2, 0.7)
        p.cylinder(at, JeepneyJam.v(size, 0.004, size * dice.range(0.6, 1.0)), OIL, rotation: JeepneyJam.yaw(dice.range(0, 3)), ink: false)
      end
      # Pebbles and weeds along the walls and in the slab joints.
      40.times do
        # At the foot of the walls, where nobody walks.
        along_back = dice.chance?(0.5)
        wx = along_back ? dice.range(-6.0, x1) : (dice.chance?(0.5) ? @left + 0.35_f32 : @right - 0.35_f32)
        wz = along_back ? -8.85_f32 + dice.range(0, 0.15) : dice.range(z0, 6)
        g = dice.range(0.08, 0.22)
        leaf = dice.pick(Street::LEAVES)
        3.times do |k|
          p.box(JeepneyJam.v(wx + dice.range(-0.06, 0.06), 0.05 + g / 2, wz + dice.range(-0.06, 0.06)), JeepneyJam.v(0.03, g, 0.1),
            leaf, rotation: JeepneyJam.yaw(k * 1.05) * Q.axis_angle(JeepneyJam.v(1, 0, 0), dice.range(-0.4, 0.4)), ink: false)
        end
      end
      25.times do
        p.sphere(JeepneyJam.v(dice.range(x0, x1), 0.06, dice.range(z1, FRONT - 0.5)), JeepneyJam.v(dice.range(0.05, 0.14), 0.05, dice.range(0.05, 0.14)), PEBBLE, ink: false)
      end
      # A gutter with a grate running across the front of the slab.
      b.box(JeepneyJam.v(x0, -0.02, z1), JeepneyJam.v(x1, 0.03, z1 + 0.3), Street::GUTTER, ink: false)
      gx = x0 + 0.1_f32
      while gx < x1
        b.box(JeepneyJam.v(gx, 0.03, z1 + 0.02), JeepneyJam.v(gx + 0.03, 0.045, z1 + 0.28), Street::DARK, ink: false)
        gx += 0.12_f32
      end
      place(root, b.draws + p.draws)
    end

    # The driver's two-storey house, built like the route's: a sari-sari
    # window on the yard, grilled windows, a meter, pipes and a roof tank.
    private def house(root, dice) : Nil
      b = Batch.new
      t = Mat.identity.translate(-10.75_f32, 0_f32, -7.4_f32) * Mat.identity.rotate_y(::Math::PI.to_f32)
      h = @street.house(b, t, 8.5, 4242, floors: 2, depth: 5.0, sign: "SARI-SARI")
      skyline(JeepneyJam.v(-10.75, 0, -7.4), ::Math::PI, 8.5, 5.0, h)
      # A wooden bench under the window and slippers left by the door.
      bench = Street::WOODS[1]
      b.box(JeepneyJam.v(-13.8, 0.42, -6.9), JeepneyJam.v(-11.6, 0.48, -6.5), bench)
      [-13.6, -11.8].each { |x| b.box(JeepneyJam.v(x - 0.04, 0, -6.85), JeepneyJam.v(x + 0.04, 0.42, -6.55), bench) }
      slipper = Paint.toon(0x1f6fe0, Finish::Plastic, 3)
      [{-8.4, -6.8, 0.2}, {-8.15, -6.7, -0.3}, {-7.7, -6.9, 0.6}].each do |(x, z, a)|
        g = Mat.identity.translate(x.to_f32, 0.06_f32, z.to_f32) * Mat.identity.rotate_y(a.to_f32)
        b.box(JeepneyJam.v(-0.05, 0, -0.13), JeepneyJam.v(0.05, 0.02, 0.13), slipper, transform: g)
      end
      place(root, b.draws)
    end

    # The neighbours' houses all round, over the tops of the walls: a row
    # behind the back wall, rows down both sides behind the street's
    # frontage, and a taller row further back on the skyline.
    # One neighbour's house as a build stage (its own scope, so each stage
    # keeps its own place and seed).
    private def house_stage(root, t : Mat, spot : V, yaw : Float64, width : Float64, seed : Int32, floors : Int32?) : Proc(Nil)
      -> do
        b = Batch.new
        h = @street.house(b, t, width, seed, floors: floors, depth: 6.0)
        skyline(spot, yaw, width, 6.0, h)
        place(root, b.draws)
        nil
      end
    end

    # Queues a row of the neighbours' houses, one build stage per house.
    private def neighbours(root, which : Int32) : Nil
      seed = 900 + which * 1000
      houses = [] of Proc(Nil)
      row = ->(from : Float64, to : Float64, at : Float32, yaw : Float64, along_x : Bool, floors : Int32?) do
        x = from
        while x < to - 3
          width = {Dice.new(seed).range(5.0, 7.5).to_f64, to - x}.min
          c = (x + width / 2).to_f32
          spot = along_x ? JeepneyJam.v(c, 0, at) : JeepneyJam.v(at, 0, c)
          t = Mat.identity.translate(spot.x, 0_f32, spot.z) * Mat.identity.rotate_y(yaw.to_f32)
          # Lower houses behind the back wall on the left of the finish's
          # shot, so there's sky over them for the sun to peek into.
          low = which == 0 && c < 3
          houses << house_stage(root, t, spot, yaw, width, seed, low ? 1 + (seed % 2) : floors)
          x += width + 0.1
          seed += 13
        end
      end
      case which
      # Behind the back wall, either side of his house.
      when 0 then row.call(-6.0, @right.to_f64 + 10.0, -10.6_f32, ::Math::PI, true, nil)
      when 1 then row.call(@left.to_f64 - 10.0, -15.2, -9.6_f32, ::Math::PI, true, nil)
      # Down the sides, facing in over the side walls.
      when 2 then row.call(-10.0, -0.8, @right + 0.5_f32, ::Math::PI / 2, false, nil)
      when 3 then row.call(-10.0, -0.8, @left - 0.5_f32, -::Math::PI / 2, false, nil)
      # The skyline.
      else        row.call(@left.to_f64 - 16.0, @right.to_f64 + 16.0, -18.5_f32, ::Math::PI, true, 3)
      end
      houses.reverse_each { |house| @stages.unshift(house) }
    end

    # The back wall, with a painted stretch facing the yard.
    private def back_wall(root, dice) : Nil
      b = Batch.new
      block_wall(b, dice, @right - 0.2_f32, -9.2_f32, -6.5_f32, -9.2_f32, Paint.toon(0xf5e08a, Finish::Paint, 4))
      place(root, b.draws)
    end

    # Everyday clutter: tyres, an LPG tank, basins and a washboard by the
    # drum, a broom, a hose, a bamboo coop and potted plants in old cans.
    private def clutter(root, dice) : Nil
      p = Parts.new
      tyre = Street::TYRE
      # A stack of old tyres against the right wall, one planted with herbs.
      4.times do |k|
        p.cylinder(JeepneyJam.v(@right - 1.0, 0.13 + k * 0.24, -5.0 + dice.range(-0.05, 0.05)), JeepneyJam.v(0.75, 0.24, 0.75), tyre)
      end
      p.cylinder(JeepneyJam.v(@right - 1.0, 1.0, -5.0), JeepneyJam.v(0.5, 0.05, 0.5), DIRT, ink: false)
      5.times { |k| p.box(JeepneyJam.v(@right - 1.0 + dice.range(-0.15, 0.15), 1.12, -5.0 + dice.range(-0.15, 0.15)), JeepneyJam.v(0.04, 0.28, 0.16), dice.pick(Street::LEAVES), rotation: JeepneyJam.yaw(k), ink: false) }
      p.cylinder(JeepneyJam.v(@right - 1.9, 0.38, -3.8), JeepneyJam.v(0.75, 0.24, 0.75), tyre, rotation: Q.axis_angle(JeepneyJam.v(1, 0, 0), 1.45_f32))
      # LPG tank and a plastic basin with a washboard by the drum.
      p.cylinder(JeepneyJam.v(-6.0, 0.36, -6.7), JeepneyJam.v(0.36, 0.62, 0.36), Street::LPG[0])
      p.cylinder(JeepneyJam.v(-6.0, 0.72, -6.7), JeepneyJam.v(0.18, 0.1, 0.18), Street::GALV)
      p.rod(JeepneyJam.v(-6.0, 0.7, -6.7), JeepneyJam.v(-6.6, 1.0, -7.3), 0.02, Street::WIRE, ink: false)
      basin = Paint.toon(0xd8262f, Finish::Plastic, 3)
      p.cylinder(JeepneyJam.v(-2.4, 0.14, -6.9), JeepneyJam.v(0.8, 0.22, 0.8), basin)
      p.cylinder(JeepneyJam.v(-2.4, 0.2, -6.9), JeepneyJam.v(0.7, 0.02, 0.7), Street::LOUVRE, ink: false)
      p.box(JeepneyJam.v(-2.05, 0.4, -7.2), JeepneyJam.v(0.36, 0.6, 0.03), Street::WOODS[2], rotation: Q.axis_angle(JeepneyJam.v(1, 0, 0), 0.35_f32))
      p.cylinder(JeepneyJam.v(5.0, 0.12, -6.4), JeepneyJam.v(0.5, 0.2, 0.5), Paint.toon(0x1f6fe0, Finish::Plastic, 3))
      # The hose from the drum's tap, snaking over to where he washes the jeepney.
      hose = Paint.toon(0x2fb34a, Finish::Plastic, 2)
      points = [JeepneyJam.v(12.3, 0.2, -7.3), JeepneyJam.v(10.6, 0.07, -6.6), JeepneyJam.v(8.4, 0.07, -7.0),
                JeepneyJam.v(6.6, 0.07, -6.1), JeepneyJam.v(5.4, 0.07, -4.6), JeepneyJam.v(4.6, 0.07, -3.2)]
      points.each_cons(2) { |(a, c)| p.rod(a, c, 0.04, hose, ink: false) }
      # A stick broom and a dustpan leaning on the house.
      p.rod(JeepneyJam.v(-6.7, 0.05, -7.1), JeepneyJam.v(-6.55, 1.5, -7.3), 0.03, Street::WOODS[0])
      p.wedge(JeepneyJam.v(-6.72, 0.25, -7.05), JeepneyJam.v(0.3, 0.5, 0.08), Paint.toon(0xc9a35a, Finish::Wood, 3))
      # A bamboo coop for the rooster.
      cane = Paint.toon(0xc9a35a, Finish::Wood, 3)
      cx, cz = -4.6_f32, -7.8_f32
      10.times do |k|
        a = k * ::Math::PI / 5
        bx, bz = cx + ::Math.cos(a).to_f32 * 0.4_f32, cz + ::Math.sin(a).to_f32 * 0.4_f32
        p.rod(JeepneyJam.v(bx, 0.0, bz), JeepneyJam.v(cx + (bx - cx) * 0.3_f32, 0.7, cz + (bz - cz) * 0.3_f32), 0.025, cane, ink: false)
      end
      p.cylinder(JeepneyJam.v(cx, 0.08, cz), JeepneyJam.v(0.84, 0.04, 0.84), cane, ink: false)
      p.cylinder(JeepneyJam.v(cx, 0.35, cz), JeepneyJam.v(0.62, 0.03, 0.62), cane, ink: false)
      # Plants in old paint cans and pots along the back wall.
      x = -5.6_f32
      while x < 0.6
        pot = dice.chance?(0.5) ? Street::POT : Paint.toon(dice.pick([0xd4dade, 0xf2c21a, 0x1f6fe0]), Finish::Metal, 4)
        h = dice.range(0.2, 0.35)
        p.cylinder(JeepneyJam.v(x, h / 2, -8.75), JeepneyJam.v(0.3, h, 0.3), pot)
        (dice.int(3) + 3).times do |k|
          p.box(JeepneyJam.v(x + dice.range(-0.08, 0.08), h + 0.16, -8.75 + dice.range(-0.08, 0.08)), JeepneyJam.v(0.05, dice.range(0.25, 0.45), 0.18),
            dice.pick(Street::LEAVES), rotation: JeepneyJam.yaw(k * 0.9) * Q.axis_angle(JeepneyJam.v(1, 0, 0), dice.range(-0.5, 0.5)), ink: false)
        end
        x += dice.range(0.45, 0.8)
      end
      # Two old mango trees throwing shade on the slab, clear of the
      # camera's way down onto his chair.
      tree(p, dice, JeepneyJam.v(@right - 1.7, 0, 3.4), 1.0)
      tree(p, dice, JeepneyJam.v(@left + 3.0, 0, -2.5), 0.85)
      # A plastic crate turned into a stool by the store.
      p.box(JeepneyJam.v(-5.4, 0.2, -5.6), JeepneyJam.v(0.5, 0.4, 0.36), Paint.toon(0xf2c21a, Finish::Plastic, 3))
      place(root, p.draws)
      # The neighbours' tricycle and motorbike parked by the gate, and a
      # table set in the far tree's shade.
      prop(Vehicles.tricycle(Dice.new(12), :plain).blueprint, JeepneyJam.v(@left + 2.6, 0, 4.4), 2.6_f32)
      prop(Vehicles.motorbike(Dice.new(5)).blueprint, JeepneyJam.v(@right - 2.6, 0, 0.6), -0.4_f32)
      prop(Props.build(:table_set, Dice.new(8)).blueprint, JeepneyJam.v(-8.6, 0, 1.4), 0.3_f32)
    end

    # A gnarled tree: a leaning trunk forking into boughs under a lumpy
    # canopy, with its shade pooled on the ground.
    private def tree(p : Parts, dice : Dice, at : V, scale : Float64) : Nil
      bark = Paint.toon(0x6e4a33, Finish::Wood, 4)
      k = scale.to_f32
      fork = at + JeepneyJam.v(0.3, 2.4, 0.1) * k
      p.rod(at, fork, 0.42 * k, bark)
      p.cylinder(at + JeepneyJam.v(0, 0.1, 0), JeepneyJam.v(0.75, 0.2, 0.75) * k, bark)
      crown = fork + JeepneyJam.v(0, 1.6, 0) * k
      4.times do |i|
        a = i * ::Math::PI / 2 + dice.range(-0.4, 0.4)
        tip = fork + JeepneyJam.v(::Math.cos(a) * 1.8, 1.4 + dice.range(0, 0.8), ::Math.sin(a) * 1.8) * k
        p.rod(fork, tip, 0.2 * k, bark)
      end
      12.times do
        off = JeepneyJam.v(dice.range(-2.4, 2.4), dice.range(-0.6, 1.4), dice.range(-2.4, 2.4)) * k
        r = dice.range(1.4, 2.4) * k
        p.sphere(crown + off, JeepneyJam.v(r, r * 0.8, r), dice.pick(Street::LEAVES))
      end
      p.cylinder(JeepneyJam.v(at.x + 0.5 * k, 0.066, at.z + 0.4 * k), JeepneyJam.v(5.0, 0.004, 4.2) * k, Paint.toon(0xa59d8c, Finish::Plaster, 4), ink: false)
    end

    # A leaning concrete pole with a transformer and a tangle of wires.
    private def utility_pole(root, at : V) : Nil
      p = Parts.new
      p.rod(JeepneyJam.v(0, 0, 0), JeepneyJam.v(0.3, 9.0, 0), 0.32, Paint.toon(0xa8a39a, Finish::Plaster, 4))
      p.box(JeepneyJam.v(0.28, 8.2, 0), JeepneyJam.v(2.6, 0.14, 0.14), Paint.toon(0x6a4a32, Finish::Wood, 4))
      p.cylinder(JeepneyJam.v(0.75, 6.8, 0.2), JeepneyJam.v(0.6, 0.9, 0.6), Paint.toon(0x7a8288, Finish::Metal, 3))
      wire = Paint.toon(0x15151a, Finish::Plastic, 0)
      [-0.9, 0.3, 1.2].each_with_index do |off, i|
        p.rod(JeepneyJam.v(off + 0.28, 8.25, 0), JeepneyJam.v(off + 16, 6.4 - i * 0.4, -3 + i), 0.025, wire, ink: false)
        p.rod(JeepneyJam.v(off + 0.28, 8.25, 0), JeepneyJam.v(off - 14, 6.8 - i * 0.3, 2 + i), 0.025, wire, ink: false)
      end
      e = place(root, p.draws)
      e << S::Transform3D.new(position: at)
    end

    # A line of washing strung across the yard, bright in the sun.
    private def laundry(root, dice, from : V, to : V) : Nil
      p = Parts.new
      wood = Paint.toon(0x8a6a4a, Finish::Wood, 4)
      [from, to].each { |post| p.rod(post, post + JeepneyJam.v(0, 2.4, 0), 0.08, wood) }
      a, b = from + JeepneyJam.v(0, 2.3, 0), to + JeepneyJam.v(0, 2.3, 0)
      p.rod(a, b, 0.015, Paint.toon(0xf4efe4, Finish::Plastic, 2), ink: false)
      colours = [0xff5e7e, 0x5ec8ff, 0xffe066, 0xffffff, 0x7be07b, 0xc58cff, 0xff9f43]
      9.times do |i|
        t = (i + 0.7) / 9.6
        at = a + (b - a) * t.to_f32 - JeepneyJam.v(0, 0.12 + ::Math.sin(t * ::Math::PI) * 0.18, 0)
        w, h = dice.range(0.35, 0.7), dice.range(0.4, 0.8)
        dir = (b - a).normalized
        yaw = ::Math.atan2(dir.x.to_f64, dir.z.to_f64).to_f32 + (::Math::PI / 2).to_f32
        p.box(at - JeepneyJam.v(0, h / 2, 0), JeepneyJam.v(w, h, 0.03), Paint.toon(colours[i % colours.size], Finish::Cloth, 2), rotation: JeepneyJam.yaw(yaw))
      end
      place(root, p.draws)
    end

    # A blue plastic water drum.
    private def water_drum(root, at : V) : Nil
      p = Parts.new
      blue = Paint.toon(0x1f6fd0, Finish::Plastic, 3)
      p.cylinder(JeepneyJam.v(0, 0.45, 0), JeepneyJam.v(0.6, 0.9, 0.6), blue)
      [0.25, 0.65].each { |y| p.cylinder(JeepneyJam.v(0, y, 0), JeepneyJam.v(0.63, 0.04, 0.63), Paint.toon(0x1a5aa8, Finish::Plastic, 3), ink: false) }
      p.cylinder(JeepneyJam.v(0.15, 0.91, 0.1), JeepneyJam.v(0.12, 0.02, 0.12), Paint.toon(0xe8e8e8, Finish::Plastic, 2), ink: false)
      e = place(root, p.draws)
      e << S::Transform3D.new(position: at)
    end

    # A white monobloc lawn chair: a dished seat, a slatted back that leans
    # well back, scroll arms and flared legs (same footprint as ever, so
    # he still sits in it the same way).
    private def chair(at : V) : Nil
      p = Parts.new
      white = Paint.toon(0xf2f0ea, Finish::Plastic, 3)
      shade = Paint.toon(0xd9d6cc, Finish::Plastic, 3)
      p.box(JeepneyJam.v(0, 0.42, 0.04), JeepneyJam.v(0.72, 0.05, 0.44), white)
      # The seat's rolled front lip and its dished centre.
      p.cylinder(JeepneyJam.v(0, 0.415, 0.26), JeepneyJam.v(0.06, 0.72, 0.06), white, rotation: Q.axis_angle(JeepneyJam.v(0, 0, 1), (::Math::PI / 2).to_f32))
      p.box(JeepneyJam.v(0, 0.446, 0.04), JeepneyJam.v(0.56, 0.006, 0.34), shade, ink: false)
      # A low back, so his lolling head rests in front of it, not through it:
      # a frame with slats.
      back = Q.axis_angle(JeepneyJam.v(1, 0, 0), -0.5_f32)
      centre = JeepneyJam.v(0, 0.7, -0.26)
      p.box(centre + back.rotate(JeepneyJam.v(0, 0.22, 0)), JeepneyJam.v(0.7, 0.08, 0.06), white, rotation: back)
      p.box(centre + back.rotate(JeepneyJam.v(0, -0.2, 0)), JeepneyJam.v(0.7, 0.06, 0.05), white, rotation: back)
      [-0.32, 0.32].each { |x| p.box(centre + back.rotate(JeepneyJam.v(x, 0, 0)), JeepneyJam.v(0.06, 0.5, 0.06), white, rotation: back) }
      5.times do |k|
        x = -0.24 + k * 0.12
        p.box(centre + back.rotate(JeepneyJam.v(x, 0.01, 0)), JeepneyJam.v(0.07, 0.36, 0.035), white, rotation: back, ink: false)
      end
      [-0.33, 0.33].each do |x|
        # Flared, rounded legs.
        [-0.17, 0.24].each do |z|
          p.rod(JeepneyJam.v(x * 1.08, 0, z * 1.15), JeepneyJam.v(x, 0.42, z), 0.065, white)
          p.cylinder(JeepneyJam.v(x * 1.08, 0.01, z * 1.15), JeepneyJam.v(0.08, 0.02, 0.08), shade, ink: false)
        end
        # Arms: a flat rest on a scrolled front support.
        p.box(JeepneyJam.v(x, 0.62, 0.02), JeepneyJam.v(0.08, 0.04, 0.44), white)
        p.cylinder(JeepneyJam.v(x, 0.62, 0.24), JeepneyJam.v(0.09, 0.08, 0.09), white, rotation: Q.axis_angle(JeepneyJam.v(0, 0, 1), (::Math::PI / 2).to_f32))
        p.rod(JeepneyJam.v(x, 0.44, 0.2), JeepneyJam.v(x, 0.6, 0.22), 0.05, white)
      end
      e = place(@root, p.draws)
      e << S::Transform3D.new(position: at)
    end

    # Folding table with an Alfonso brandy bottle turned so only part of its
    # label shows, and a mostly empty glass.
    private def table(at : V) : Nil
      p = Parts.new
      top = Paint.toon(0x3a6fa8, Finish::Paint, 3)
      leg = Paint.toon(0x9aa2a8, Finish::Metal, 3)
      p.box(JeepneyJam.v(0, 0.55, 0), JeepneyJam.v(0.5, 0.04, 0.5), top)
      p.rod(JeepneyJam.v(-0.2, 0, -0.2), JeepneyJam.v(0.2, 0.54, 0.2), 0.03, leg)
      p.rod(JeepneyJam.v(0.2, 0, -0.2), JeepneyJam.v(-0.2, 0.54, 0.2), 0.03, leg)
      amber = Paint.toon(0x7a3a12, Finish::Glass, 0)
      p.cylinder(JeepneyJam.v(0.08, 0.72, -0.05), JeepneyJam.v(0.13, 0.3, 0.13), amber)
      p.cylinder(JeepneyJam.v(0.08, 0.9, -0.05), JeepneyJam.v(0.06, 0.08, 0.06), amber)
      p.cylinder(JeepneyJam.v(0.08, 0.97, -0.05), JeepneyJam.v(0.065, 0.05, 0.065), Paint.toon(0xc8a040, Finish::Chrome, 0))
      # Label band on the far side; a sliver of its crest and lettering peeks round the edge.
      cream = Paint.toon(0xf1e6c8, Finish::Paint, 1)
      red = Paint.toon(0xb0182a, Finish::Paint, 0)
      gold = Paint.toon(0xd8a830, Finish::Chrome, 0)
      label_yaw = 1.9_f32
      3.times do |i|
        a = label_yaw + (i - 1) * 0.42_f32
        offset = JeepneyJam.v(::Math.sin(a) * 0.066, 0, ::Math.cos(a) * 0.066)
        p.box(JeepneyJam.v(0.08, 0.71, -0.05) + offset, JeepneyJam.v(0.055, 0.15, 0.006), cream, rotation: JeepneyJam.yaw(a), ink: false)
      end
      edge = label_yaw - 0.55_f32
      crest = JeepneyJam.v(0.08 + ::Math.sin(edge) * 0.068, 0.75, -0.05 + ::Math.cos(edge) * 0.068)
      p.box(crest, JeepneyJam.v(0.03, 0.04, 0.004), red, rotation: JeepneyJam.yaw(edge), ink: false)
      p.box(crest - JeepneyJam.v(0, 0.05, 0), JeepneyJam.v(0.028, 0.012, 0.004), gold, rotation: JeepneyJam.yaw(edge), ink: false)
      p.box(crest - JeepneyJam.v(0, 0.07, 0), JeepneyJam.v(0.02, 0.008, 0.004), gold, rotation: JeepneyJam.yaw(edge), ink: false)
      # The glass with a last swallow at the bottom.
      glass = G::Material3D.new(tint: Color.new(0.8_f32, 0.9_f32, 0.95_f32, 0.35_f32), alpha: :blend, casts_shadow: false)
      p.cylinder(JeepneyJam.v(-0.12, 0.64, 0.1), JeepneyJam.v(0.09, 0.14, 0.09), glass, ink: false)
      p.cylinder(JeepneyJam.v(-0.12, 0.585, 0.1), JeepneyJam.v(0.08, 0.025, 0.08), Paint.toon(0x9a4a1a, Finish::Glass, 0), ink: false)
      e = place(@root, p.draws)
      e << S::Transform3D.new(position: at, orientation: JeepneyJam.yaw(-0.4))
    end

    # =========================================================================
    # MAKATI / BGC COMPLETION COURTYARD — High Street Lounge & Skyline
    # =========================================================================
    private def makati_yard(root : Garnet::Entity) : Nil
      dice = Dice.new(404)
      b = Batch.new
      p = Parts.new
      slate0 = Paint.toon(0x7c8390, Finish::Plaster, 1)
      slate1 = Paint.toon(0x89909e, Finish::Plaster, 1)
      trav0 = Paint.toon(0xe2dcd2, Finish::Plaster, 1)
      trav1 = Paint.toon(0xebe6dc, Finish::Plaster, 1)
      joint = Paint.toon(0x3a3f48, Finish::Plaster, 1)
      steel = LocationModels::STEEL
      chrome = LocationModels::CHROME
      teak = LocationModels::TEAK
      glass = LocationModels::GLASS_SKY
      glow_w = LocationModels::GLOW_WARM
      glow_c = LocationModels::GLOW_CYAN
      paint_w = LocationModels::WHITE_P
      paint_y = LocationModels::YELLOW_P
      grass = Paint.toon(0x3d8b46, Finish::Cloth, 1)

      b.box(JeepneyJam.v(-60, -0.14, -60), JeepneyJam.v(60, 0, -1.5), slate0, ink: false)
      b.box(JeepneyJam.v(@left - 2, -0.2, FRONT - 1), JeepneyJam.v(@right + 2, -0.03, FRONT + 3), slate0, ink: false)
      b.box(JeepneyJam.v(@left + 0.2, 0, -9.2), JeepneyJam.v(@right - 0.2, 0.04, FRONT - 0.3), joint, ink: false)

      x = @left + 0.3_f32
      col_i = 0
      while x < @right - 0.3
        nx = {x + 2.8_f32, @right - 0.3_f32}.min
        z = -9.0_f32
        row_i = 0
        while z < FRONT - 0.3
          nz = {z + 2.8_f32, FRONT - 0.3_f32}.min
          in_bay = x > -5.5 && x < 11.5 && z < 3.4
          mat = in_bay ? ((col_i + row_i).even? ? slate0 : slate1) : ((col_i + row_i).even? ? trav0 : trav1)
          b.box(JeepneyJam.v(x + 0.03, 0, z + 0.03), JeepneyJam.v(nx - 0.03, 0.056, nz - 0.03), mat, ink: false)
          z = nz
          row_i += 1
        end
        x = nx
        col_i += 1
      end

      bay_xf = Mat.identity.translate(PARK.x, PARK.y, PARK.z) * Mat.identity.rotate_y(PARK_YAW)
      {-1.55_f32, 1.55_f32}.each { |sx| b.box(JeepneyJam.v(sx - 0.08, 0.058, -3.7), JeepneyJam.v(sx + 0.08, 0.066, 3.7), paint_y, transform: bay_xf, ink: false) }
      b.box(JeepneyJam.v(-1.55, 0.058, -3.7), JeepneyJam.v(1.55, 0.066, -3.54), paint_y, transform: bay_xf, ink: false)
      b.box(JeepneyJam.v(-1.55, 0.058, 3.54), JeepneyJam.v(1.55, 0.066, 3.7), paint_w, transform: bay_xf, ink: false)
      b.box(JeepneyJam.v(-1.05, 0.06, -3.35), JeepneyJam.v(1.05, 0.22, -3.15), paint_y, transform: bay_xf, ink: true)

      b.box(JeepneyJam.v(@left - 0.3, 0, -9.4), JeepneyJam.v(@left + 0.45, 0.72, FRONT - 0.9), trav0, ink: true)
      b.box(JeepneyJam.v(@left - 0.18, 0.72, -9.2), JeepneyJam.v(@left + 0.32, 0.84, FRONT - 1.1), grass, ink: false)
      b.box(JeepneyJam.v(@right - 0.45, 0, -9.4), JeepneyJam.v(@right + 0.3, 0.72, FRONT - 0.9), trav0, ink: true)
      b.box(JeepneyJam.v(@right - 0.32, 0.72, -9.2), JeepneyJam.v(@right + 0.18, 0.84, FRONT - 1.1), grass, ink: false)
      {1.05, 1.38, 1.71, 2.04, 2.37}.each { |sy| b.box(JeepneyJam.v(@right + 0.05, sy, -9.3), JeepneyJam.v(@right + 0.24, sy + 0.18, FRONT - 1.0), teak, ink: true) }
      b.box(JeepneyJam.v(-6.2, 0, -9.6), JeepneyJam.v(@right + 0.2, 0.76, -8.85), trav0, ink: true)
      b.box(JeepneyJam.v(-6.0, 0.76, -9.48), JeepneyJam.v(@right, 0.88, -8.98), grass, ink: false)
      b.box(JeepneyJam.v(-6.2, 0.88, -9.30), JeepneyJam.v(@right + 0.1, 2.05, -9.22), glass, ink: false)
      b.box(JeepneyJam.v(-6.2, 2.04, -9.34), JeepneyJam.v(@right + 0.1, 2.12, -9.18), chrome, ink: true)

      front_z = FRONT - 0.7_f32
      {@left, @right}.each do |xf|
        p.box(JeepneyJam.v(xf, 1.85, front_z), JeepneyJam.v(0.68, 3.7, 0.68), steel)
        p.box(JeepneyJam.v(xf, 1.9, front_z + 0.36), JeepneyJam.v(0.14, 3.2, 0.06), glow_w, ink: false)
        p.box(JeepneyJam.v(xf, 3.78, front_z), JeepneyJam.v(0.84, 0.16, 0.84), chrome)
      end
      p.box(JeepneyJam.v(@right - 0.95, 0.62, front_z - 0.1), JeepneyJam.v(0.42, 1.24, 0.42), paint_y)
      p.rod(JeepneyJam.v(@right - 0.95, 1.05, front_z - 0.1), JeepneyJam.v(@right - 1.35, 4.45, front_z - 0.1), 0.09, paint_w)

      pv = Mat.identity.translate(-11.4_f32, 0_f32, -7.8_f32)
      b.box(JeepneyJam.v(-4.6, 0, -3.2), JeepneyJam.v(4.6, 0.26, 2.2), teak, transform: pv, ink: true)
      b.box(JeepneyJam.v(-4.4, 0.26, -3.0), JeepneyJam.v(4.4, 6.8, 1.4), trav0, transform: pv, ink: true)
      b.box(JeepneyJam.v(-4.0, 0.40, 1.32), JeepneyJam.v(4.0, 3.30, 1.46), glow_w, transform: pv, ink: false)
      b.box(JeepneyJam.v(-4.0, 3.95, 1.32), JeepneyJam.v(4.0, 6.25, 1.46), glass, transform: pv, ink: false)
      b.box(JeepneyJam.v(-4.8, 3.45, 1.35), JeepneyJam.v(4.8, 3.68, 3.35), steel, transform: pv, ink: true)
      b.box(JeepneyJam.v(-4.6, 6.8, -3.2), JeepneyJam.v(4.6, 7.25, 1.7), steel, transform: pv, ink: true)
      b.box(JeepneyJam.v(-4.65, 6.95, 1.65), JeepneyJam.v(4.65, 7.12, 1.76), glow_c, transform: pv, ink: false)

      [
        {JeepneyJam.v(-26, 0, -32), 10.5, 10.0, ::Math::PI},
        {JeepneyJam.v(-12.5, 0, -38), 10.0, 10.0, ::Math::PI},
        {JeepneyJam.v(0.5, 0, -34), 10.5, 10.0, ::Math::PI},
        {JeepneyJam.v(14.0, 0, -30), 11.0, 10.0, ::Math::PI},
        {JeepneyJam.v(28.0, 0, -28), 10.5, 10.0, ::Math::PI},
        {JeepneyJam.v(7.5, 0, -52), 12.5, 11.0, ::Math::PI},
      ].each_with_index do |(pos, w, d, rot), i|
        tt = Mat.identity.translate(pos.x, pos.y, pos.z) * Mat.identity.rotate_y(rot.to_f32)
        LocationModels.build_bgc_hinterland_tower(b, Dice.new(7400 + i * 29), tt, w, d)
      end

      [JeepneyJam.v(@right - 1.8, 0.05, 3.6), JeepneyJam.v(@right - 1.8, 0.05, -7.8),
       JeepneyJam.v(@left + 2.2, 0.05, -2.0), JeepneyJam.v(-5.0, 0.05, -8.3), JeepneyJam.v(6.8, 0.05, -8.3)].each do |pt|
        LocationModels.build_palm_tree(b, dice, Mat.identity.translate(pt.x, pt.y, pt.z), dice.range(6.8, 9.2))
      end
      LocationModels.build_bgc_streetlamp(b, Mat.identity.translate(@right - 0.7_f32, 0.05_f32, 0.5_f32) * Mat.identity.rotate_y((::Math::PI * 0.5).to_f32), 1)
      LocationModels.build_bgc_streetlamp(b, Mat.identity.translate(@left + 0.7_f32, 0.05_f32, 0.5_f32) * Mat.identity.rotate_y((-::Math::PI * 0.5).to_f32), -1)

      makati_chair(p, CHAIR)
      makati_table(p, CHAIR + JeepneyJam.v(-0.95, 0, 0.3))

      place(root, b.draws)
      place(root, p.draws)
    end

    private def makati_chair(p : Parts, at : V) : Nil
      teak = LocationModels::TEAK
      cushion = Paint.toon(0xf4efe4, Finish::Cloth, 1)
      frame = LocationModels::STEEL
      base = at + JeepneyJam.v(0, 0.05, 0)
      p.box(base + JeepneyJam.v(0, 0.38, 0.04), JeepneyJam.v(0.76, 0.07, 0.50), teak)
      p.box(base + JeepneyJam.v(0, 0.46, 0.04), JeepneyJam.v(0.70, 0.11, 0.46), cushion)
      back = Q.axis_angle(JeepneyJam.v(1, 0, 0), -0.45_f32)
      cen = base + JeepneyJam.v(0, 0.72, -0.25)
      p.box(cen, JeepneyJam.v(0.74, 0.48, 0.06), teak, rotation: back)
      p.box(cen + back.rotate(JeepneyJam.v(0, 0.02, 0.06)), JeepneyJam.v(0.66, 0.42, 0.09), cushion, rotation: back)
      {-0.36, 0.36}.each do |sx|
        {-0.18, 0.24}.each { |sz| p.rod(base + JeepneyJam.v(sx, 0, sz), base + JeepneyJam.v(sx, 0.40, sz), 0.045, frame) }
        p.box(base + JeepneyJam.v(sx, 0.62, 0.02), JeepneyJam.v(0.09, 0.05, 0.50), teak)
      end
    end

    private def makati_table(p : Parts, at : V) : Nil
      marble = Paint.toon(0xf2efe8, Finish::Plaster, 0)
      brass = Paint.toon(0xd4aa42, Finish::Chrome, 0)
      coffee = Paint.toon(0x6b3e20, Finish::Plastic, 0)
      cream = Paint.toon(0xf8f0dc, Finish::Plastic, 0)
      base = at + JeepneyJam.v(0, 0.05, 0)
      p.cylinder(base + JeepneyJam.v(0, 0.03, 0), JeepneyJam.v(0.42, 0.05, 0.42), brass)
      p.cylinder(base + JeepneyJam.v(0, 0.29, 0), JeepneyJam.v(0.06, 0.52, 0.06), brass)
      p.cylinder(base + JeepneyJam.v(0, 0.56, 0), JeepneyJam.v(0.58, 0.04, 0.58), marble)
      p.cylinder(base + JeepneyJam.v(0.09, 0.66, -0.04), JeepneyJam.v(0.09, 0.14, 0.09), coffee)
      p.cylinder(base + JeepneyJam.v(0.09, 0.74, -0.04), JeepneyJam.v(0.095, 0.04, 0.095), cream)
      p.rod(base + JeepneyJam.v(0.09, 0.72, -0.04), base + JeepneyJam.v(0.14, 0.87, 0), 0.014, Paint.toon(0x20a868, Finish::Plastic, 0), ink: false)
    end

    private def makati_props(root : Garnet::Entity) : Nil
      prop(LocationModels.sports_coupe(Dice.new(311)).blueprint, JeepneyJam.v(@left + 3.2, 0.05, 3.8), 2.55_f32)
      prop(LocationModels.luxury_suv(Dice.new(319)).blueprint, JeepneyJam.v(@right - 2.3, 0.05, -4.0), -0.42_f32)
      prop(LocationModels.bgc_prop(Dice.new(7101)).blueprint, JeepneyJam.v(-8.8, 0.05, 1.2), 0.2_f32)
      prop(LocationModels.bgc_prop(Dice.new(7100)).blueprint, JeepneyJam.v(-7.0, 0.05, -6.4), 0.0_f32)
      @chicken = Actor.new(Critters.chicken(Dice.new(77), rigged: true).blueprint, Kind::Prop, @world, @root, @physics, JeepneyJam.v(-2.5, 0, 1.5), 1.2_f32, solid: false)
      settle_driver unless @embedded
    end

    # =========================================================================
    # COASTAL / ISLAND COMPLETION COVE — Surfer's Cove, Lagoon & Karst Islands
    # =========================================================================
    private def coastal_yard(root : Garnet::Entity) : Nil
      dice = Dice.new(808)
      b = Batch.new
      p = Parts.new
      sand0 = Street::SAND
      sand1 = Paint.toon(0xdcc48e, Finish::Plaster, 2)
      wet = Street::WET_SAND
      lagoon = Street::LAGOON
      sea = Street::DEEP_SEA
      foam = Street::FOAM
      bamboo = LocationModels::BAMBOO
      dark_w = LocationModels::BARK_DK
      thatch = LocationModels::THATCH
      glow_w = LocationModels::GLOW_WARM

      b.box(JeepneyJam.v(@left - 2, -0.2, FRONT - 1), JeepneyJam.v(@right + 2, -0.03, FRONT + 3), sand1, ink: false)
      b.box(JeepneyJam.v(-42, -0.14, -10.8), JeepneyJam.v(42, 0.04, FRONT - 0.3), sand0, ink: false)
      b.box(JeepneyJam.v(-42, -0.12, -12.6), JeepneyJam.v(42, 0.025, -10.5), wet, ink: false)
      b.box(JeepneyJam.v(-110, -0.20, -48.0), JeepneyJam.v(110, 0.015, -12.0), lagoon, ink: false)
      b.box(JeepneyJam.v(-130, -0.22, -110.0), JeepneyJam.v(130, 0.005, -47.5), sea, ink: false)
      {-12.1_f32, -12.7_f32, -13.5_f32}.each do |fz|
        fx = -38.0_f32
        while fx < 38.0
          fw = dice.range(2.4, 5.2)
          b.box(JeepneyJam.v(fx, 0.018, fz - 0.14), JeepneyJam.v(fx + fw, 0.028, fz + 0.14), foam, ink: false)
          fx += fw + dice.range(0.8, 2.2)
        end
      end

      14.times do |i|
        bx = -7.8_f32 + i * 0.56_f32
        b.box(JeepneyJam.v(bx, 0.04, -5.6), JeepneyJam.v(bx + 0.44, 0.075, -3.4), i.even? ? dark_w : bamboo, ink: false)
      end
      front_z = FRONT - 0.7_f32
      {@left, @right}.each do |xf|
        p.cylinder(JeepneyJam.v(xf, 2.5, front_z), JeepneyJam.v(0.32, 5.0, 0.32), dark_w)
        p.box(JeepneyJam.v(xf, 4.95, front_z), JeepneyJam.v(0.85, 0.26, 0.85), thatch)
        p.sphere(JeepneyJam.v(xf, 4.45, front_z + 0.35), JeepneyJam.v(0.32, 0.38, 0.32), glow_w, ink: false)
      end
      pa, pb = JeepneyJam.v(@left, 4.9, front_z), JeepneyJam.v(@right, 4.9, front_z)
      p.rod(pa, pb, 0.025, Paint.toon(0xd8c290, Finish::Cloth, 2), ink: false)
      13.times do |k|
        u = (k + 1) / 14_f32
        bp = pa + (pb - pa) * u - JeepneyJam.v(0, ::Math.sin(u * ::Math::PI) * 0.42 + 0.12, 0)
        p.sphere(bp, JeepneyJam.v(0.18, 0.22, 0.18), glow_w, ink: false)
      end

      sh = Mat.identity.translate(-11.4_f32, 0_f32, -7.8_f32)
      b.box(JeepneyJam.v(-4.4, 0, -2.6), JeepneyJam.v(4.4, 0.38, 2.2), dark_w, transform: sh, ink: true)
      b.box(JeepneyJam.v(-4.0, 0.38, -2.4), JeepneyJam.v(4.0, 3.35, 1.0), bamboo, transform: sh, ink: true)
      {-3.8_f32, 0_f32, 3.8_f32}.each do |px|
        b.shape(:cylinder, sh, JeepneyJam.v(px, 1.85_f32, 1.95_f32), JeepneyJam.v(0.18, 3.3, 0.18), bamboo, ink: true)
      end
      rf = sh * Mat.identity.translate(0_f32, 4.02_f32, 1.05_f32) * Mat.identity.rotate_x(0.44_f32)
      b.box(JeepneyJam.v(-4.9, -0.15, -1.7), JeepneyJam.v(4.9, 0.15, 1.7), thatch, transform: rf, ink: true)
      rb = sh * Mat.identity.translate(0_f32, 4.02_f32, -1.55_f32) * Mat.identity.rotate_x(-0.44_f32)
      b.box(JeepneyJam.v(-4.9, -0.15, -1.7), JeepneyJam.v(4.9, 0.15, 1.7), thatch, transform: rb, ink: true)
      b.shape(:cylinder, sh, JeepneyJam.v(0_f32, 4.82_f32, -0.25_f32), JeepneyJam.v(0.24, 10.0, 0.24), bamboo, LocationModels::ACROSS, ink: true)
      7.times { |k| b.shape(:sphere, sh, JeepneyJam.v(-4.1_f32 + k * (8.2_f32 / 6_f32), 3.22_f32, 2.18_f32), JeepneyJam.v(0.18, 0.18, 0.18), glow_w) }

      LocationModels.build_bangka_boat(b, Dice.new(901), Mat.identity.translate(7.6_f32, 0.02_f32, -15.2_f32) * Mat.identity.rotate_y(1.15_f32))
      LocationModels.build_bangka_boat(b, Dice.new(907), Mat.identity.translate(-2.5_f32, 0.02_f32, -23.0_f32) * Mat.identity.rotate_y(-1.28_f32))
      LocationModels.build_karst_cliff(b, Dice.new(921), Mat.identity.translate(-26.0_f32, -0.1_f32, -44.0_f32), 18.0, 12.0, 15.0)
      LocationModels.build_karst_cliff(b, Dice.new(925), Mat.identity.translate(6.5_f32, -0.1_f32, -56.0_f32), 22.0, 14.0, 21.0)
      LocationModels.build_karst_cliff(b, Dice.new(929), Mat.identity.translate(34.0_f32, -0.1_f32, -42.0_f32), 20.0, 13.0, 17.0)

      [JeepneyJam.v(@right - 1.8, 0.04, 3.4), JeepneyJam.v(@right - 2.0, 0.04, -8.2),
       JeepneyJam.v(11.6, 0.04, -9.2), JeepneyJam.v(@left + 2.4, 0.04, -2.2), JeepneyJam.v(-5.8, 0.04, -9.4)].each do |pt|
        LocationModels.build_palm_tree(b, dice, Mat.identity.translate(pt.x, pt.y, pt.z), dice.range(7.5, 11.0))
      end
      fire_c = JeepneyJam.v(8.4, 0.05, -8.2)
      p.sphere(fire_c + JeepneyJam.v(0, 0.18, 0), JeepneyJam.v(0.45, 0.22, 0.45), Paint.toon(0xff6b24, Finish::Glow, 0), ink: false)

      coastal_chair(p, CHAIR)
      coastal_table(p, CHAIR + JeepneyJam.v(-0.95, 0, 0.3))

      place(root, b.draws)
      place(root, p.draws)
    end

    private def coastal_chair(p : Parts, at : V) : Nil
      wood = Paint.toon(0xb28246, Finish::Wood, 2)
      stripe_a = Paint.toon(0x22b8cf, Finish::Cloth, 1)
      stripe_b = Paint.toon(0xf7f2e4, Finish::Cloth, 1)
      base = at + JeepneyJam.v(0, 0.05, 0)
      5.times do |k|
        kx = -0.24_f32 + k * 0.12_f32
        p.box(base + JeepneyJam.v(kx, 0.42, 0.04), JeepneyJam.v(0.115, 0.05, 0.48), k.even? ? stripe_a : stripe_b, ink: false)
      end
      back = Q.axis_angle(JeepneyJam.v(1, 0, 0), -0.52_f32)
      cen = base + JeepneyJam.v(0, 0.72, -0.26)
      5.times do |k|
        kx = -0.24_f32 + k * 0.12_f32
        p.box(cen + back.rotate(JeepneyJam.v(kx, 0, 0)), JeepneyJam.v(0.115, 0.50, 0.045), k.even? ? stripe_a : stripe_b, rotation: back, ink: false)
      end
      {-0.34, 0.34}.each do |sx|
        p.rod(base + JeepneyJam.v(sx, 0, -0.24), base + JeepneyJam.v(sx, 0.42, 0.26), 0.055, wood)
        p.rod(base + JeepneyJam.v(sx, 0, 0.26), base + JeepneyJam.v(sx, 0.94, -0.40), 0.055, wood)
      end
    end

    private def coastal_table(p : Parts, at : V) : Nil
      bamboo = LocationModels::BAMBOO
      buko = Paint.toon(0x4ea832, Finish::Cloth, 1)
      base = at + JeepneyJam.v(0, 0.05, 0)
      p.box(base + JeepneyJam.v(0, 0.54, 0), JeepneyJam.v(0.54, 0.05, 0.50), bamboo)
      {-0.20, 0.20}.each { |sx| {-0.18, 0.18}.each { |sz| p.cylinder(base + JeepneyJam.v(sx, 0.27, sz), JeepneyJam.v(0.06, 0.54, 0.06), bamboo) } }
      p.sphere(base + JeepneyJam.v(0.06, 0.68, -0.04), JeepneyJam.v(0.22, 0.24, 0.22), buko)
      p.rod(base + JeepneyJam.v(0.06, 0.76, -0.04), base + JeepneyJam.v(0.13, 0.94, 0.03), 0.016, Paint.toon(0xff4f8b, Finish::Plastic, 0), ink: false)
    end

    private def coastal_props(root : Garnet::Entity) : Nil
      prop(LocationModels.surf_van(Dice.new(521)).blueprint, JeepneyJam.v(@left + 3.2, 0.05, 3.8), 2.55_f32)
      prop(LocationModels.island_scooter(Dice.new(529)).blueprint, JeepneyJam.v(@right - 1.9, 0.05, -3.5), -0.45_f32)
      prop(LocationModels.coastal_prop(Dice.new(8200)).blueprint, JeepneyJam.v(-8.4, 0.05, 1.2), 0.35_f32)
      prop(LocationModels.coastal_prop(Dice.new(8217)).blueprint, JeepneyJam.v(-6.8, 0.05, -6.5), 0.15_f32)
      @chicken = Actor.new(Critters.dog(Dice.new(52)).blueprint, Kind::Prop, @world, @root, @physics, JeepneyJam.v(-2.5, 0, 1.5), 1.2_f32, solid: false)
      settle_driver unless @embedded
    end
  end
end
