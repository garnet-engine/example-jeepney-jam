require "./signs"

module JeepneyJam
  # A doorway on a building facade that can be a passenger's destination.
  class Doorway
    getter s : Float64
    getter side : Int32
    getter position : V
    # Unit vector from the doorway toward the road.
    getter facing : V
    getter width : Float32
    getter name : String
    property claimed = false
    # Planned as a drop-off: its approach is kept clear (see Planner).
    property fare = false

    def initialize(@s, @side, @position, @facing, @width, @name)
    end
  end

  # A pavement spot where population systems may place people and things.
  record Spot, s : Float64, side : Int32, lateral : Float64, kind : Symbol

  # A Makati signalized intersection: road distance, heading, and the world
  # positions of its overhead traffic signal heads.
  record IntersectionSite, s : Float64, heading : Float32, heads : Array(V)

  # One streamed 40 m stretch of street: static geometry, colliders and spots.
  class Segment
    LENGTH = 40.0

    getter index : Int64
    property! entity : Garnet::Entity
    getter doorways = [] of Doorway
    getter spots = [] of Spot
    getter intersections = [] of IntersectionSite
    getter bodies = [] of P::Body
    # The yard's lot (from, to, side) where it runs through this segment:
    # nothing parks or stands in front of it.
    property lot : Tuple(Float64, Float64, Int32)? = nil

    def initialize(@index, @entity = nil)
    end

    def start_s : Float64
      @index * LENGTH
    end
  end

  # Builds street segments from the road: asphalt, curbs, sidewalks and frontage.
  class Street
    WALLS = [0xf2c4a8, 0xa8dcc8, 0xf5e08a, 0xb9c8f0, 0xf0b4c8, 0xe9e2d0, 0xc8e6a0, 0xf7cf9a, 0x9fd6e6, 0xd9b8e8, 0xffffff, 0xe0d0b0]
    TRIM  = [0x2f6f9f, 0x8a2c2c, 0x2f7a4a, 0x6b4a8a, 0xd06a1a, 0x1c1c1c, 0xb03060]
    SHOPS = ["SARI-SARI", "VULCANIZING", "LOAD NA DITO", "BIGASAN", "FOTOCOPY", "CARINDERIA", "BARBERSHOP", "LAUNDRY",
             "PHARMACY", "INTERNET CAFE", "BAKERY", "HARDWARE", "TAILOR", "WATER REFILL", "LECHON", "KARAOKE"]
    # Wall paintings and tarpaulin banners on upper storeys (lettered through the SignAtlas).
    PAINTED = ["BAWAL UMIHI DITO", "ICE FOR SALE", "BUY 1 TAKE 1", "BAWAL TUMAMBAY"]
    BANNERS = ["CONGRATS GRADUATE!", "HAPPY FIESTA", "VOTE KAP. NENE", "FOR RENT"]
    ADS     = PAINTED + BANNERS

    CONCRETE = Paint.toon(0xc9c1b4, Finish::Plaster, 3)
    CURB_Y   = Paint.toon(0xf2d23c, Finish::Paint, 4)
    CURB_K   = Paint.toon(0x2c2a2a, Finish::Paint, 4)
    CURB_RAW = Paint.toon(0xa49d92, Finish::Plaster, 4)
    GUTTER   = Paint.toon(0x6e6a62, Finish::Plaster, 4)
    JOINT    = Paint.toon(0x8f887c, Finish::Plaster, 3)
    PATCHES  = [0xb5ad9f, 0xd8d1c4, 0xa9a397].map { |c| Paint.toon(c, Finish::Plaster, 4) }
    DARK     = Paint.toon(0x2a2228, Finish::Plastic, 1)
    GALV     = Paint.toon(0xa9b2b8, Finish::Metal, 3)
    RUSTY    = Paint.toon(0x9c6a4a, Finish::Metal, 4)
    ALU      = Paint.toon(0xc9cdd1, Finish::Metal, 2)
    POLE     = Paint.toon(0xa8a39a, Finish::Plaster, 4)
    WIRE     = Paint.toon(0x15151a, Finish::Plastic, 0)
    TANK     = Paint.toon(0x2f6fd0, Finish::Plastic, 2)
    STEEL    = Paint.toon(0xd4dade, Finish::Chrome, 2)
    GLASS    = Paint.toon(0x86b9cc, Finish::Glass, 1)
    LOUVRE   = Paint.toon(0xbfe0e6, Finish::Glass, 2)
    STAIN    = Paint.toon(0x564b42, Finish::Plaster, 4)
    SOOT     = Paint.toon(0x77706a, Finish::Plaster, 4)
    AIRCON   = Paint.toon(0xe8e8e0, Finish::Plastic, 3)
    METER    = Paint.toon(0x9aa3a8, Finish::Metal, 3)
    POT      = Paint.toon(0xb5562f, Finish::Plaster, 3)
    TUBE     = Paint.toon(0xfffdf0, Finish::Glow, 1)
    TYRE     = Paint.toon(0x2a2a2a, Finish::Plastic, 3)
    TARP_W   = Paint.toon(0xf6f4ee, Finish::Cloth, 2)
    GOODS    = [0xff3b30, 0xffcc00, 0x34c759, 0x007aff, 0xff9500, 0xaf52de, 0xffffff].map { |c| Paint.toon(c, Finish::Plastic, 1) }
    LAUNDRY  = [0xff5e7e, 0x5ec8ff, 0xffe066, 0xffffff, 0x7be07b, 0xc58cff].map { |c| Paint.toon(c, Finish::Cloth, 2) }
    TARPS    = [0x1e88e5, 0xe53935, 0x43a047, 0xfb8c00].map { |c| Paint.toon(c, Finish::Cloth, 3) }
    LEAVES   = [0x3fa34d, 0x2e7d32, 0x7cc242].map { |c| Paint.toon(c, Finish::Cloth, 1) }
    WOODS    = [0x8a5a3a, 0x75492c, 0x9c6b45, 0x6e4a33].map { |c| Paint.toon(c, Finish::Wood, 3) }
    GRILLS   = [0x1c1c1c, 0xf4f4f0, 0x2f7a4a, 0x8a2c2c, 0x2f6f9f].map { |c| Paint.toon(c, Finish::Paint, 3) }
    PIPES    = [0xe07a2a, 0x8d9196, 0xf2f2ec].map { |c| Paint.toon(c, Finish::Plastic, 3) }
    LPG      = [0xd03030, 0x2f6fd0, 0xe8e8e0].map { |c| Paint.toon(c, Finish::Paint, 3) }
    SPRAY    = [0xff3b6b, 0x2fe0ff, 0xb6ff3b, 0xffffff, 0x1c1c1c, 0xffcc00].map { |c| Paint.toon(c, Finish::Paint, 2) }
    BOARDS   = [0xffe14d, 0xffffff, 0x9fe0ff, 0xffd6e8, 0xb8f08a, 0xffb36b]
    COLUMNS  = [0xe8e2d6, 0xcfc6b8, 0xbdb5a8].map { |c| Paint.toon(c, Finish::Plaster, 3) }
    BACKLOT  = Paint.toon(0xb5ab98, Finish::Plaster, 3)
    BGC_WALK = Paint.toon(0xded8cc, Finish::Plaster, 1)
    BGC_CURB = Paint.toon(0x525964, Finish::Plaster, 1)
    BGC_BACK = Paint.toon(0x4c525e, Finish::Plaster, 1)
    SAND     = Paint.toon(0xe6d2a2, Finish::Plaster, 2)
    WET_SAND = Paint.toon(0xc8aa74, Finish::Plaster, 2)
    FOAM     = Paint.toon(0xf4fbfc, Finish::Paint, 0)
    LAGOON   = Paint.toon(0x1fb6c8, Finish::Glass, 0)
    DEEP_SEA = Paint.toon(0x0d7fa0, Finish::Glass, 0)
    HILLSIDE = Paint.toon(0x3a6e38, Finish::Plaster, 2)
    CROSS_ASPHALT = Paint.toon(0x4b4f58, Finish::Plaster, 1)
    ZEBRA_W  = Paint.toon(0xf4f5f6, Finish::Paint, 0)

    # How far the bare ground runs out from the back of the pavement.
    REACH = 55.0
    # Rows of plain blocks behind the frontage: how far the row's front sits
    # behind the facade line (plus up to `jitter`), its depth, and its range
    # of storeys. Taller toward the back so each row shows over the last.
    record Row, back : Float64, jitter : Float64, depth : Float64, floors : Range(Int32, Int32)
    ROWS = [Row.new(12.0, 2.0, 6.0, 2..4), Row.new(21.0, 2.0, 6.0, 3..5), Row.new(30.0, 3.0, 7.0, 4..6)]
    # Nothing goes up this far behind the facade line in the yard's gap:
    # the yard builds its own neighbours and skyline there.
    YARD_BACK = 34.0
    # Behind-the-street blocks keep this clear of the frontage on any part
    # of the road (bends bring other stretches round behind a lot).
    FRONTAGE_DEPTH = 10.0

    # Per-building styling shared by every storey.
    record Look, cant : Float32, clad : Symbol, window : Symbol, grill : G::Material3D, column : G::Material3D,
      trim : G::Material3D, wall : G::Material3D

    getter road : Road
    getter location : Location
    # A stretch of frontage (from, to, side) left open as a lot: the
    # driver's yard at the end of the run. Buildings that overlap it and
    # poles inside it are left out; `cleared` widens to the open stretch.
    getter gap : Tuple(Float64, Float64, Int32)? = nil
    getter cleared : Tuple(Float64, Float64)? = nil

    def gap=(gap : Tuple(Float64, Float64, Int32)?) : Nil
      @gap = gap
      @cleared = nil
    end

    private def in_gap?(from : Float64, to : Float64, side : Int32) : Bool
      return false unless g = @gap
      side == g[2] && from < g[1] && to > g[0]
    end

    def initialize(@road : Road, @world : Garnet::World?, @root : Garnet::Entity?, @physics : P::World?, @seed : Int32,
                   @signs : SignAtlas? = nil, @location : Location = Location::Barangay)
    end

    # A segment's geometry before it's in a world: its draws, its
    # buildings' collider boxes (min, max and frame), doorways, spots and intersections.
    record Baked, draws : Array(G::Draw3D), walls : Array(Tuple(V, V, Mat)), doorways : Array(Doorway),
      spots : Array(Spot), intersections : Array(IntersectionSite)

    # --- The home stretch -----------------------------------------------------
    #
    # The start and the end of every run happen on the same few hundred
    # metres of street: the driver's yard, the stretch just past it where the
    # title's crash happens, and the road the tutorial plays out on. It's laid
    # out once, from its own seed on a straight of fixed width, so it's the
    # same every time (and can be tuned as a set), and built once: each time a
    # run reaches it (Run#splice_home), its segments go back into the world
    # where the road's home stretch now starts, without being built again.

    HOME_SEED = 20261
    # The yard's middle and half width along the home stretch, on the left.
    YARD_S    = 52.0
    YARD_LOT  = 17.0
    YARD_SIDE = 1
    # The title's crash: where the jeepney's front axle is when it hits.
    CRASH_S = 150.0
    HOME_SEGMENTS = (Road::HOME_LENGTH / Segment::LENGTH).to_i

    # Home stretches spliced into this street: their first segment's index
    # and where their start sits in the world (its frame).
    @homes = [] of Tuple(Int64, Mat)

    # Lays the home stretch out from `start` (a segment boundary, where the
    # road's home stretch begins). Its segments are built from then on.
    def add_home(start : Float64) : Nil
      index = (start / Segment::LENGTH).round.to_i64
      @homes.reject! { |(first, _)| first + HOME_SEGMENTS > index }
      @homes << {index, frame(start, 0.0)}
    end

    @@homes_cache = {} of Location => Array(Baked)
    @@homes_signs = {} of Location => SignAtlas?
    @@homes_cleared = {} of Location => Tuple(Float64, Float64)

    # The home stretch's segments in its own frame (its road starting at the
    # origin heading +Z), built the first time they're needed for `location`.
    def self.home(signs : SignAtlas?, location : Location = Location::Barangay) : Array(Baked)
      if (cached = @@homes_cache[location]?) && @@homes_signs[location]?.same?(signs)
        return cached
      end
      road = Road.new(HOME_SEED, windiness: location.windiness, home: true, base_width: location.road_width)
      street = Street.new(road, nil, nil, nil, HOME_SEED, signs, location: location)
      street.gap = {YARD_S - YARD_LOT, YARD_S + YARD_LOT, YARD_SIDE}
      baked = Array.new(HOME_SEGMENTS) { |i| street.bake(i.to_i64) }
      @@homes_cleared[location] = street.cleared || {YARD_S - YARD_LOT, YARD_S + YARD_LOT}
      @@homes_signs[location] = signs
      @@homes_cache[location] = baked
    end

    # The stretch of home frontage left open for the yard (from, to), along
    # the home stretch.
    def self.home_cleared(location : Location = Location::Barangay) : Tuple(Float64, Float64)
      @@homes_cleared[location]? || {YARD_S - YARD_LOT, YARD_S + YARD_LOT}
    end

    def build(index : Int64) : Segment
      @homes.reverse_each do |(first, place)|
        next unless first <= index < first + HOME_SEGMENTS
        offset = first * Segment::LENGTH
        from, to = Street.home_cleared(@location)
        segment = instance(Street.home(@signs, @location)[index - first], index, place, offset)
        segment.lot = {offset + from, offset + to, YARD_SIDE}
        return segment
      end
      instance(bake(index), index, nil, 0.0)
    end

    private def intersection_s(index : Int64, s0 : Float64) : Float64?
      return nil unless @location.intersections?
      return nil unless index >= 2 && index % 3 == 2
      mid = s0 + Segment::LENGTH * 0.5
      return nil if in_gap?(mid - 14.0, mid + 14.0, YARD_SIDE)
      mid
    end

    # Lays a segment's geometry out from scratch along the road.
    def bake(index : Int64) : Baked
      dice = Dice.new(@seed &* 7919 &+ index.to_i32!)
      holder = Segment.new(index)
      s0 = holder.start_s
      s1 = s0 + Segment::LENGTH
      batch = Batch.new
      inter_s = intersection_s(index, s0)
      surface(batch, s0, s1, inter_s, holder)
      walls = [] of Tuple(V, V, Mat)
      {1, -1}.each { |side| frontage(batch, holder, dice, side, s0, s1, walls, inter_s) }
      poles(batch, dice, s0, s1, inter_s)
      backlot(batch, s0, s1)
      hinterland(batch, index, s0, s1)
      Baked.new(batch.draws, walls, holder.doorways, holder.spots, holder.intersections)
    end

    # *p* moved by *place*, or unchanged without one. A method rather than a
    # closure: LLVM miscompiled the closure for the web build (a direct call
    # with the wrong argument count that WebAssembly rejects).
    private def moved(p : V, place : Mat?) : V
      return p unless place
      x, y, z, _ = place.transform(p.x, p.y, p.z)
      V.new(x, y, z)
    end

    # Puts baked geometry into the world as segment `index`: moved by
    # `place` (and `offset` metres further along the road) when it was
    # laid out in a frame of its own.
    private def instance(baked : Baked, index : Int64, place : Mat?, offset : Float64) : Segment
      physics = @physics.not_nil!
      segment = Segment.new(index, @world.not_nil!.create(@root.not_nil!))
      # Each building is one oriented fixed box.
      baked.walls.each do |(min, max, t)|
        t = place * t if place
        half = (max - min) * 0.5_f32
        cx, cy, cz, _ = t.transform((min.x + max.x) / 2, (min.y + max.y) / 2, (min.z + max.z) / 2)
        center = V.new(cx, cy, cz)
        body = physics.box(:fixed, half, at: center, category: Layers::WORLD, mask: Layers::ALL)
        physics.teleport(body, center, Parts.matrix_rotation(t))
        segment.bodies << body
      end
      baked.doorways.each do |d|
        facing = d.facing
        if m = place
          fx, fy, fz, _ = m.transform(facing.x, facing.y, facing.z, 0_f32)
          facing = V.new(fx, fy, fz)
        end
        segment.doorways << Doorway.new(d.s + offset, d.side, moved(d.position, place), facing, d.width, d.name)
      end
      baked.spots.each { |spot| segment.spots << spot.copy_with(s: spot.s + offset) }
      baked.intersections.each do |inter|
        heading = inter.heading
        if m = place
          fx, _, fz, _ = m.transform(::Math.sin(heading).to_f32, 0_f32, ::Math.cos(heading).to_f32, 0_f32)
          heading = ::Math.atan2(fx.to_f64, fz.to_f64).to_f32
        end
        segment.intersections << IntersectionSite.new(inter.s + offset, heading, inter.heads.map { |h| moved(h, place) })
      end
      if m = place
        segment.entity << S::Transform3D.new(position: moved(V.new, place), orientation: Parts.matrix_rotation(m))
      end
      segment.entity << S::Drawables3D.new(baked.draws)
      segment
    end

    def release(segment : Segment) : Nil
      segment.bodies.each { |body| @physics.not_nil!.remove(body) }
      segment.entity.kill!
    end

    private def frame(s : Float64, lateral : Float64) : Mat
      sample = @road.at(s)
      p = @road.point(s, lateral)
      Mat.identity.translate(p.x, p.y, p.z) * Mat.identity.rotate_y(sample.heading.to_f32)
    end

    # Asphalt, gutters, painted curbs and sidewalks lofted along the centreline.
    private def surface(batch : Batch, s0 : Float64, s1 : Float64, inter_s : Float64?, holder : Segment) : Nil
      # Its own dice, so pavement wear never shifts the frontage layout.
      dice = Dice.new(@seed &* 31337 &+ s0.to_i32!)
      road = batch.builder(Paint.road(@location))
      walk_mat = @location.coastal? ? SAND : (@location.makati? ? BGC_WALK : CONCRETE)
      side_walk = batch.builder(walk_mat)
      gutter = batch.builder(@location.coastal? ? SAND : GUTTER)
      joint = batch.builder(JOINT)
      step = 2.0
      drains = { {1, s0 + dice.range(4, 36)}, {-1, s0 + dice.range(4, 36)} }
      s = s0
      while s < s1 - 1e-6
        a, b = s, {s + step, s1}.min
        hw_a, hw_b = @road.half_width(a), @road.half_width(b)
        quad_strip(road, a, b, -hw_a, hw_a, -hw_b, hw_b, 0.0, true)
        mid = (a + b) / 2
        in_cross = inter_s && (mid - inter_s).abs < 6.2
        {1, -1}.each do |side|
          next if in_cross
          quad_strip(gutter, a, b, side * (hw_a - 0.35), side * hw_a, side * (hw_b - 0.35), side * hw_b, 0.005, false)
          outer_a, outer_b = hw_a + Road::SIDEWALK + 0.4, hw_b + Road::SIDEWALK + 0.4
          walk_h = @location.coastal? ? 0.06 : 0.16
          quad_strip(side_walk, a, b, side * (hw_a + 0.22), side * outer_a, side * (hw_b + 0.22), side * outer_b, walk_h, false)
          if @location.barangay?
            # Slab joints: one across every two metres and one running down the middle.
            quad_strip(joint, a, a + 0.05, side * (hw_a + 0.22), side * outer_a, side * (hw_a + 0.22), side * outer_a, 0.163, false)
            quad_strip(joint, a, b, side * (hw_a + 1.3), side * (hw_a + 1.35), side * (hw_b + 1.3), side * (hw_b + 1.35), 0.163, false)
            # Patched and recast slabs in odd shades.
            if dice.chance?(0.3)
              inner = dice.chance?(0.5)
              la, lb = inner ? {0.24, 1.28} : {1.37, Road::SIDEWALK + 0.38}
              patch = batch.builder(dice.pick(PATCHES))
              quad_strip(patch, a + 0.07, b - 0.02, side * (hw_a + la), side * (hw_a + lb), side * (hw_b + la), side * (hw_b + lb), 0.162, false)
            end
            # Curb blocks painted alternately yellow and black, chipped to bare concrete.
            material = ((mid / 2).floor.to_i % 2 == 0) ? CURB_Y : CURB_K
            curb = frame(mid, side * (@road.half_width(mid) + 0.11))
            batch.box(JeepneyJam.v(-0.11, 0, -(b - a) / 2), JeepneyJam.v(0.11, 0.17, (b - a) / 2), material, transform: curb, ink: false)
            dice.int(3).times do
              z = dice.range(-0.85, 0.75)
              len = dice.range(0.08, 0.3)
              top = dice.range(0.06, 0.12)
              batch.box(JeepneyJam.v(-0.115, top, z), JeepneyJam.v(0.115, 0.175, z + len), CURB_RAW, transform: curb, ink: false)
            end
          elsif @location.makati?
            quad_strip(joint, a, a + 0.04, side * (hw_a + 0.22), side * outer_a, side * (hw_a + 0.22), side * outer_a, 0.163, false)
            curb = frame(mid, side * (@road.half_width(mid) + 0.11))
            batch.box(JeepneyJam.v(-0.11, 0, -(b - a) / 2), JeepneyJam.v(0.11, 0.17, (b - a) / 2), BGC_CURB, transform: curb, ink: false)
          else
            # Coastal: low sandy curb transition
            curb = frame(mid, side * (@road.half_width(mid) + 0.11))
            batch.box(JeepneyJam.v(-0.12, 0, -(b - a) / 2), JeepneyJam.v(0.12, 0.07, (b - a) / 2), WET_SAND, transform: curb, ink: false)
          end
        end
        s += step
      end
      if @location.barangay?
        drains.each { |(side, at)| drain(batch, side, at) }
        # A manhole cover now and then.
        if dice.chance?(0.5)
          at = s0 + dice.range(3, 37)
          side = dice.sign
          m = frame(at, side * (@road.half_width(at) + dice.range(0.9, 1.9)))
          shape(batch, m, :cylinder, JeepneyJam.v(0, 0.165, 0), JeepneyJam.v(0.7, 0.012, 0.7), RUSTY)
          shape(batch, m, :cylinder, JeepneyJam.v(0, 0.17, 0), JeepneyJam.v(0.5, 0.01, 0.5), GUTTER)
        end
      end
      if is = inter_s
        build_intersection(batch, is, holder)
      end
    end

    # Makati signalized cross-street: transverse asphalt, zebra crosswalks and overhead traffic gantry.
    private def build_intersection(batch : Batch, is : Float64, holder : Segment) : Nil
      hw = @road.half_width(is)
      t = frame(is, 0.0)
      # Cross-street asphalt deck extending out to both flanks
      batch.box(JeepneyJam.v(-hw - 36.0, -0.02, -5.8), JeepneyJam.v(-hw - 0.1, 0.02, 5.8), CROSS_ASPHALT, transform: t, ink: false)
      batch.box(JeepneyJam.v(hw + 0.1, -0.02, -5.8), JeepneyJam.v(hw + 36.0, 0.02, 5.8), CROSS_ASPHALT, transform: t, ink: false)
      # Crisp white zebra crosswalk stripes on both sides of the junction
      {-6.8_f32, 6.8_f32}.each do |zz|
        x = (-hw + 0.9).to_f32
        while x < hw - 0.9
          batch.box(JeepneyJam.v(x, 0.012, zz - 1.15), JeepneyJam.v(x + 0.52, 0.024, zz + 1.15), ZEBRA_W, transform: t, ink: false)
          x += 1.15_f32
        end
      end
      # Stop line before the near crosswalk
      batch.box(JeepneyJam.v(-hw + 0.4, 0.014, -8.8), JeepneyJam.v(-0.2, 0.026, -8.35), ZEBRA_W, transform: t, ink: false)
      # Overhead traffic signal gantry placed at far side of junction so approaching driver sees it clearly!
      gt = frame(is + 6.4, 0.0)
      heads = LocationModels.build_traffic_gantry(batch, gt, hw)
      holder.intersections << IntersectionSite.new(is, @road.at(is).heading.to_f32, heads)
    end

    # A storm drain: a barred grate in the gutter and a slot in the curb face.
    private def drain(batch : Batch, side : Int32, at : Float64) : Nil
      hw = @road.half_width(at)
      g = frame(at, side * (hw - 0.18))
      batch.box(JeepneyJam.v(-0.16, 0, -0.45), JeepneyJam.v(0.16, 0.012, 0.45), DARK, transform: g, ink: false)
      6.times do |k|
        z = -0.4 + k * 0.16
        batch.box(JeepneyJam.v(-0.16, 0.012, z - 0.025), JeepneyJam.v(0.16, 0.026, z + 0.025), RUSTY, transform: g, ink: false)
      end
      slot = frame(at, side * hw)
      batch.box(JeepneyJam.v(-0.012, 0.03, -0.45), JeepneyJam.v(0.012, 0.12, 0.45), DARK, transform: slot, ink: false)
    end

    # Quad strip across the road between two distances. Road UVs carry lateral
    # metres and distance; other surfaces use world metres.
    private def quad_strip(b : MeshBuilder, sa, sb, la0, la1, lb0, lb1, height, road_uv) : Nil
      p0 = @road.point(sa, la0, height)
      p1 = @road.point(sa, la1, height)
      p2 = @road.point(sb, lb1, height)
      p3 = @road.point(sb, lb0, height)
      # Lateral offsets grow to the left, so order the corners counter-clockwise from above.
      corners = la0 < la1 ? {p1, p0, p3, p2} : {p0, p1, p2, p3}
      lat = la0 < la1 ? {la1, la0, lb0, lb1} : {la0, la1, lb1, lb0}
      dist = {sa, sa, sb, sb}
      first = 0_u32
      4.times do |k|
        c = corners[k]
        u, w = road_uv ? {lat[k].to_f32, dist[k].to_f32} : {c.x * 0.5_f32, c.z * 0.5_f32}
        i = b.vertex(c, UP, u, w)
        first = i if k == 0
      end
      b.triangle(first, first + 1, first + 2)
      b.triangle(first, first + 2, first + 3)
    end

    # Bare dusty ground from the back of the pavement out past the
    # backstreets, so alleys and the spaces between rooftops show dirt and
    # concrete, never sky. Just under the road, so bends that swing another
    # stretch of street over it never fight it.
    private def backlot(batch : Batch, s0 : Float64, s1 : Float64) : Nil
      if @location.coastal?
        sand = batch.builder(SAND)
        wet = batch.builder(WET_SAND)
        foam = batch.builder(FOAM)
        lagoon = batch.builder(LAGOON)
        sea = batch.builder(DEEP_SEA)
        hill = batch.builder(HILLSIDE)
        step = 4.0
        s = s0
        while s < s1 - 1e-6
          a, b = s, {s + step, s1}.min
          in_a, in_b = @road.half_width(a) + Road::SIDEWALK + 0.4, @road.half_width(b) + Road::SIDEWALK + 0.4
          # Left (+1): inland sandy verge + tropical green hillside
          unless in_gap?(a, b, 1)
            r_a, r_b = reach(a, 1, in_a), reach(b, 1, in_b)
            s_a, s_b = {r_a, 8.0}.min, {r_b, 8.0}.min
            quad_strip(sand, a, b, in_a, in_a + s_a, in_b, in_b + s_b, -0.02, false)
            if r_a > 8.0 && r_b > 8.0
              quad_strip(hill, a, b, in_a + 8.0, in_a + r_a, in_b + 8.0, in_b + r_b, -0.04, false)
            end
          end
          # Right (-1): golden beach -> wet sand -> white surf foam -> turquoise lagoon -> deep sea!
          unless in_gap?(a, b, -1)
            r_a, r_b = reach(a, -1, in_a), reach(b, -1, in_b)
            b1_a, b1_b = {r_a, 9.0}.min, {r_b, 9.0}.min
            quad_strip(sand, a, b, -in_a, -(in_a + b1_a), -in_b, -(in_b + b1_b), -0.03, false)
            if r_a > 9.0 && r_b > 9.0
              b2_a, b2_b = {r_a, 12.0}.min, {r_b, 12.0}.min
              quad_strip(wet, a, b, -(in_a + 9.0), -(in_a + b2_a), -(in_b + 9.0), -(in_b + b2_b), -0.06, false)
            end
            if r_a > 12.0 && r_b > 12.0
              f_a, f_b = {r_a, 13.4}.min, {r_b, 13.4}.min
              quad_strip(foam, a, b, -(in_a + 12.0), -(in_a + f_a), -(in_b + 12.0), -(in_b + f_b), -0.07, false)
            end
            if r_a > 13.4 && r_b > 13.4
              l_a, l_b = {r_a, 34.0}.min, {r_b, 34.0}.min
              quad_strip(lagoon, a, b, -(in_a + 13.4), -(in_a + l_a), -(in_b + 13.4), -(in_b + l_b), -0.09, false)
            end
            if r_a > 34.0 && r_b > 34.0
              quad_strip(sea, a, b, -(in_a + 34.0), -(in_a + r_a), -(in_b + 34.0), -(in_b + r_b), -0.10, false)
            end
          end
          s += step
        end
        return
      end

      ground = batch.builder(@location.makati? ? BGC_BACK : BACKLOT)
      step = 4.0
      s = s0
      while s < s1 - 1e-6
        a, b = s, {s + step, s1}.min
        {1, -1}.each do |side|
          next if in_gap?(a, b, side)
          in_a, in_b = @road.half_width(a) + Road::SIDEWALK + 0.4, @road.half_width(b) + Road::SIDEWALK + 0.4
          out_a, out_b = in_a + reach(a, side, in_a), in_b + reach(b, side, in_b)
          quad_strip(ground, a, b, side * in_a, side * out_a, side * in_b, side * out_b, -0.05, false)
        end
        s += step
      end
    end

    # The ground's reach at s: on the inside of a bend it stops short of the
    # bend's centre, where the strips would fold back over each other.
    private def reach(s : Float64, side : Int32, inner : Float64) : Float64
      k = @road.at(s).curvature
      max_r = @location.coastal? ? 95.0 : REACH
      return max_r unless k * side > 0
      {max_r, 0.95 / k.abs - inner}.min.clamp(0.0, max_r)
    end

    # Rows of plain blocks and the odd tree behind the frontage, so the town
    # reads as dense and running on past the street. Just boxes, window
    # plates and a roof feature, no ink or colliders: a few thousand
    # triangles a segment. Its own dice, so the frontage never shifts.
    private def hinterland(batch : Batch, index : Int64, s0 : Float64, s1 : Float64) : Nil
      dice = Dice.new(@seed &* 104729 &+ index.to_i32! &* 7703 &+ 4241)
      if @location.makati?
        {1, -1}.each do |side|
          { {16.0, 10.0}, {32.0, 11.5} }.each do |(back_base, depth)|
            s = s0 + dice.range(0, 4)
            while s < s1 - 4
              width = {dice.range(9.5, 14.5).to_f64, s1 - s}.min
              mid = s + width / 2
              back = back_base + dice.range(0, 3.0)
              s += width + dice.range(2.0, 5.0)
              next if width < 6.0
              next if back < YARD_BACK && in_gap?(mid - width / 2 - 6, mid + width / 2 + 6, side)
              setback = @road.half_width(mid) + Road::SIDEWALK + 0.4
              t = frame(mid, side * (setback + back)) * Mat.identity.rotate_y(side > 0 ? (::Math::PI / 2).to_f32 : (-::Math::PI / 2).to_f32)
              next unless clear_of_frontage?(t, (width / 2 - 0.1).to_f32, depth, mid)
              LocationModels.build_bgc_hinterland_tower(batch, dice, t, width, depth)
            end
          end
        end
        return
      end

      if @location.coastal?
        # Inland (+1): lush tropical forest wall + dramatic El Nido limestone karst cliffs!
        s = s0 + dice.range(0, 3)
        while s < s1 - 4
          width = {dice.range(9.0, 15.0).to_f64, s1 - s}.min
          mid = s + width / 2
          s += width + dice.range(0.5, 2.5)
          next if in_gap?(mid - width / 2 - 6, mid + width / 2 + 6, 1)
          setback = @road.half_width(mid) + Road::SIDEWALK + 0.4
          ft = frame(mid, setback + 10.0) * Mat.identity.rotate_y((::Math::PI / 2).to_f32)
          if clear_of_frontage?(ft, (width / 2).to_f32, 9.0, mid)
            LocationModels.build_tropical_forest(batch, dice, ft, width, 9.0)
          end
          kt = frame(mid, setback + 22.0) * Mat.identity.rotate_y((::Math::PI / 2).to_f32)
          LocationModels.build_karst_cliff(batch, dice, kt, width + 3.0, 13.0, dice.range(16.0, 30.0).to_f64)
        end
        # Ocean (-1): floating Philippine bangka boats & distant El Nido karst sea stacks!
        if dice.chance?(0.7)
          mid = s0 + dice.range(8, 32)
          setback = @road.half_width(mid) + Road::SIDEWALK + 0.4
          bt = frame(mid, -(setback + dice.range(18.0, 27.0))) * Mat.identity.rotate_y(dice.range(-0.4, 0.4))
          LocationModels.build_bangka_boat(batch, dice, bt)
        end
        if dice.chance?(0.55)
          mid = s0 + dice.range(6, 34)
          setback = @road.half_width(mid) + Road::SIDEWALK + 0.4
          kt = frame(mid, -(setback + dice.range(34.0, 44.0))) * Mat.identity.rotate_y((-::Math::PI / 2).to_f32)
          LocationModels.build_karst_cliff(batch, dice, kt, dice.range(10.0, 16.0).to_f64, 10.0, dice.range(14.0, 26.0).to_f64)
        end
        return
      end

      {1, -1}.each do |side|
        ROWS.each_with_index do |row, r|
          s = s0 + dice.range(0, 3)
          while s < s1 - 2
            width = {dice.range(5.5, 10.0).to_f64, s1 - s}.min
            mid = s + width / 2
            back = row.back + dice.range(0, row.jitter)
            depth = row.depth
            roll = dice.float
            s += width + (dice.chance?(0.15) ? dice.range(1, 3) : 0.2)
            next if width < 3.0 || roll < 0.08
            next if back < YARD_BACK && in_gap?(mid - width / 2 - 6, mid + width / 2 + 6, side)
            setback = @road.half_width(mid) + Road::SIDEWALK + 0.4
            t = frame(mid, side * (setback + back)) * Mat.identity.rotate_y(side > 0 ? (::Math::PI / 2).to_f32 : (-::Math::PI / 2).to_f32)
            w = (width / 2 - 0.1).to_f32
            next unless clear_of_frontage?(t, w, depth, mid)
            if r < 2 && roll < 0.22
              tree(batch, dice, t, w, depth)
            else
              block(batch, dice, t, w, depth, dice.int(row.floors.size) + row.floors.begin)
            end
          end
        end
      end
    end

    # Whether a footprint (w either side of x = 0, z from 0 to depth in frame
    # t) stays out of the frontage lots along every nearby stretch of road.
    private def clear_of_frontage?(t : Mat, w : Float32, depth : Float64, mid : Float64) : Bool
      corners = { {-w, 0_f32}, {w, 0_f32}, {-w, depth.to_f32}, {w, depth.to_f32} }.map do |(x, z)|
        cx, _, cz, _ = t.transform(x, 0_f32, z)
        {cx.to_f64, cz.to_f64}
      end
      s = mid - 90
      while s <= mid + 90
        sample = @road.at(s)
        clear = sample.width / 2 + Road::SIDEWALK + 0.4 + FRONTAGE_DEPTH
        return false if corners.any? { |(x, z)| (x - sample.x) ** 2 + (z - sample.z) ** 2 < clear * clear }
        s += 3.0
      end
      true
    end

    # A plain block of flats in frame t (facade on z = 0 facing the road):
    # windows on the storeys that show over the frontage, and a roof.
    private def block(batch : Batch, dice : Dice, t : Mat, w : Float32, depth : Float64, floors : Int32) : Nil
      h = floors * 3.0_f32
      wall = Paint.toon(dice.pick(WALLS), Finish::Plaster, dice.int(2) + 3)
      batch.box(JeepneyJam.v(-w, 0, 0), JeepneyJam.v(w, h, depth), wall, transform: t, ink: false)
      bays = {(w * 2 / 2.4).to_i, 1}.max
      bay = w * 2 / bays
      (1...floors).each do |f|
        y = f * 3.0
        bays.times do |i|
          next unless dice.chance?(0.75)
          cx = -w + (i + 0.5_f32) * bay
          roll = dice.float
          pane = roll < 0.5 ? DARK : (roll < 0.75 ? LOUVRE : dice.pick(LAUNDRY))
          plate(batch, t, cx - 0.5, y + 0.9, cx + 0.5, y + 2.1, -0.01, pane)
        end
      end
      x = dice.range(-w + 0.3, w - 0.6)
      plate(batch, t, x, h - dice.range(1.5, 4.0), x + dice.range(0.2, 0.5), h - 0.1, -0.012, STAIN) if dice.chance?(0.6)
      if dice.chance?(0.35)
        # Corrugated lean-to roof.
        sheet = dice.chance?(0.6) ? RUSTY : GALV
        tilt = t * Mat.identity.translate(0_f32, h, (depth / 2).to_f32) * Mat.identity.rotate_x(0.14_f32)
        batch.box(JeepneyJam.v(-w - 0.2, 0, -depth / 2 - 0.4), JeepneyJam.v(w + 0.2, 0.08, depth / 2), sheet, transform: tilt, ink: false)
      else
        # Flat roof behind a coping, with a water tank on a stand.
        part(batch, t, -w - 0.08, h, -0.08, w + 0.08, h + 0.35, depth + 0.08, dice.pick(COLUMNS))
        if dice.chance?(0.55)
          tx, tz = dice.sign * (w - 1.0), depth * dice.range(0.3, 0.7)
          part(batch, t, tx - 0.45, h + 0.35, tz - 0.45, tx + 0.45, h + 1.1, tz + 0.45, RUSTY)
          shape(batch, t, :cylinder, JeepneyJam.v(tx, h + 1.75, tz), JeepneyJam.v(1.1, 1.3, 1.1), dice.chance?(0.6) ? TANK : STEEL)
        elsif w > 2.4 && dice.chance?(0.4)
          # A rooftop room of plywood and tin.
          rx = dice.sign * (w - 1.4)
          part(batch, t, rx - 1.1, h + 0.35, depth * 0.3, rx + 1.1, h + 2.4, depth * 0.3 + 2.0, dice.pick(WOODS))
          part(batch, t, rx - 1.25, h + 2.4, depth * 0.3 - 0.2, rx + 1.25, h + 2.5, depth * 0.3 + 2.2, dice.chance?(0.5) ? RUSTY : GALV)
        end
      end
    end

    # A round-canopied mango or acacia tree in a backyard.
    private def tree(batch : Batch, dice : Dice, t : Mat, w : Float32, depth : Float64) : Nil
      x, z = dice.range(-w + 1.5, w - 1.5), depth / 2
      height = dice.range(4.5, 7.0)
      part(batch, t, x - 0.18, 0, z - 0.18, x + 0.18, height, z + 0.18, dice.pick(WOODS))
      size = dice.range(3.5, 5.0)
      shape(batch, t, :sphere, JeepneyJam.v(x, height + size * 0.15, z), JeepneyJam.v(size, size * 0.75, size), dice.pick(LEAVES))
    end

    # Shopfronts along one side. Each lot is a box building facing the road.
    private def frontage(batch : Batch, segment : Segment, dice : Dice, side : Int32, s0 : Float64, s1 : Float64,
                         walls : Array(Tuple(V, V, Mat)), inter_s : Float64?) : Nil
      s = s0 + dice.range(0, 2)
      while s < s1 - 2
        width = @location.makati? ? dice.range(8.5, 13.0).to_f64 : (@location.coastal? ? dice.range(6.2, 9.2).to_f64 : dice.range(4.5, 8.5).to_f64)
        width = s1 - s if s + width > s1
        break if width < 3.4
        mid = s + width / 2
        # Keep Makati intersection cross-streets completely open!
        if inter_s && (mid - inter_s).abs < width / 2 + 6.5
          s += width + 1.0
          next
        end
        if in_gap?(s, s + width, side)
          # Built and thrown away, so the dice and the street beyond stay put.
          doors = segment.doorways.size
          building(Batch.new, segment, dice, side, mid, width, [] of Tuple(V, V, Mat))
          segment.doorways.pop(segment.doorways.size - doors)
          from, to = s, s + width
          @cleared = @cleared.try { |(a, b)| { {a, from}.min, {b, to}.max } } || {from, to}
        else
          building(batch, segment, dice, side, mid, width, walls)
        end
        # Occasional alley gaps between buildings.
        gap = if @location.coastal?
                dice.range(1.8, 3.6)
              elsif @location.makati?
                dice.range(1.2, 2.4)
              else
                dice.chance?(0.12) ? dice.range(1.2, 2.2) : 0.0
              end
        s += width + gap
      end
      # Pavement spots for vendors, walkers and hailers.
      spot = s0 + dice.range(2, 6)
      while spot < s1
        if inter_s && (spot - inter_s).abs < 7.5
          spot += 4.5
          next
        end
        kind = dice.chance?(0.18) ? :vendor : :walk
        lateral = side * (@road.half_width(spot) + dice.range(0.7, 1.6))
        segment.spots << Spot.new(spot, side, lateral, kind) unless in_gap?(spot - 2, spot + 2, side)
        spot += dice.range(3.5, 7)
      end
    end

    # A box in a lot frame from one corner to the other.
    private def part(batch : Batch, t : Mat, x0, y0, z0, x1, y1, z1, material : G::Material3D, ink = false) : Nil
      batch.box(JeepneyJam.v(x0, y0, z0), JeepneyJam.v(x1, y1, z1), material, transform: t, ink: ink)
    end

    # A flat panel facing the road (-Z) in a lot frame: flush paint, stains, glass.
    private def plate(batch : Batch, t : Mat, x0, y0, x1, y1, z, material : G::Material3D) : Nil
      b = batch.builder(material)
      n = b.direction(JeepneyJam.v(0, 0, -1), t)
      b.quad(b.point(JeepneyJam.v(x1, y0, z), t), b.point(JeepneyJam.v(x0, y0, z), t), b.point(JeepneyJam.v(x0, y1, z), t),
        b.point(JeepneyJam.v(x1, y1, z), t), n)
    end

    # A unit primitive (cylinder or wedge) placed in a lot frame.
    private def shape(batch : Batch, t : Mat, kind : Symbol, center : V, size : V, material : G::Material3D,
                      rotation : Q = Q.new, ink = false) : Nil
      source = Shapes.builder(kind)
      Parts.append(batch.builder(material), source, center, rotation, size, false, t)
      Parts.append(batch.hull_builder, source, center, rotation, size, false, t) if ink
    end

    # A frame moved to (x, y, z) and turned about the facade normal by `angle`.
    private def turned(t : Mat, x, y, z, angle) : Mat
      t * Mat.identity.translate(x.to_f32, y.to_f32, z.to_f32) * Q.axis_angle(JeepneyJam.v(0, 0, 1), angle.to_f32).matrix
    end

    # Lettering facing the road, centred at (cx, cy) just in front of plane z.
    private def letter(batch : Batch, t : Mat, label : String, cx, cy, z, width, height) : Nil
      return unless signs = @signs
      x, y, zz, _ = t.transform(cx.to_f32, cy.to_f32, z.to_f32)
      rx, ry, rz, _ = t.transform(-1_f32, 0_f32, 0_f32, 0_f32)
      nx, ny, nz, _ = t.transform(0_f32, 0_f32, -1_f32, 0_f32)
      signs.quad(batch.builder(signs.material), label, V.new(x, y, zz), V.new(rx, ry, rz).normalized, UP,
        V.new(nx, ny, nz).normalized, width.to_f32, height.to_f32)
    end

    private def building(batch : Batch, segment : Segment, dice : Dice, side : Int32, mid : Float64, width : Float64,
                         walls : Array(Tuple(V, V, Mat))) : Nil
      hw = @road.half_width(mid)
      setback = hw + Road::SIDEWALK + 0.4
      # Local frame: +X along the road, -Z toward the road for side 1 (mirrored for side -1).
      t = frame(mid, side * setback) * Mat.identity.rotate_y(side > 0 ? (::Math::PI / 2).to_f32 : (-::Math::PI / 2).to_f32)
      # Decoration draws from its own dice so the lot layout stays put.
      d = Dice.new(@seed &* 104729 &+ (mid * 16).to_i32! &* 31 &+ side)
      if @location.makati?
        door_x, door_w, name, _ = LocationModels.build_makati_building(batch, d, t, width, walls, @signs)
        dx, dy, dz, _ = t.transform(door_x, 0_f32, -0.1_f32)
        fx, _, fz, _ = t.transform(0_f32, 0_f32, -1_f32, 0_f32)
        segment.doorways << Doorway.new(mid, side, JeepneyJam.v(dx, dy, dz), JeepneyJam.v(fx, 0, fz).normalized, door_w, name)
        return
      elsif @location.coastal?
        ct = frame(mid, side * (hw + Road::SIDEWALK + 0.6)) * Mat.identity.rotate_y(side > 0 ? (::Math::PI / 2).to_f32 : (-::Math::PI / 2).to_f32)
        # Mix beachfront nipa/surf shacks with wide open ocean/palm & tropical forest views (matching Godot)!
        want_shack = d.chance?(side < 0 ? 0.28 : 0.50)
        if want_shack
          door_x, door_w, name, _ = LocationModels.build_coastal_shack(batch, d, ct, width, walls, @signs)
          dx, dy, dz, _ = ct.transform(door_x, 0_f32, -0.25_f32)
          fx, _, fz, _ = ct.transform(0_f32, 0_f32, -1_f32, 0_f32)
          segment.doorways << Doorway.new(mid, side, JeepneyJam.v(dx, dy, dz), JeepneyJam.v(fx, 0, fz).normalized, door_w, name)
        elsif side < 0
          LocationModels.build_palm_tree(batch, d, ct * Mat.identity.translate(d.range(-width * 0.25, width * 0.25), 0_f32, d.range(1.5, 4.5)))
        else
          LocationModels.build_tropical_forest(batch, d, ct, width, 7.5)
        end
        return
      end
      door_x, door_w, name, _ = facade(batch, dice, d, t, width, walls, {mid, side})
      # Doorway position and facing in world space.
      dx, dy, dz, _ = t.transform(door_x, 0_f32, -0.1_f32)
      fx, _, fz, _ = t.transform(0_f32, 0_f32, -1_f32, 0_f32)
      segment.doorways << Doorway.new(mid, side, JeepneyJam.v(dx, dy, dz), JeepneyJam.v(fx, 0, fz).normalized, door_w, name)
    end

    # A house or shop like the street's in any frame (facade on z = 0,
    # facing -Z): the driver's house and his neighbours in the yard.
    # Returns its height to the roof.
    def house(batch : Batch, t : Mat, width : Float64, seed : Int32, floors : Int32? = nil, depth : Float64? = nil,
              sign : String? = nil) : Float32
      facade(batch, Dice.new(seed), Dice.new(seed &* 31 &+ 7), t, width, [] of Tuple(V, V, Mat), nil, floors, depth, sign)[3]
    end

    # The building itself in its lot frame t (+Z away from the road, X along
    # it). Returns the door's x, its width and the shop's name. `drop` is
    # where a service drop runs out to the street's poles, if anywhere.
    private def facade(batch : Batch, dice : Dice, d : Dice, t : Mat, width : Float64, walls : Array(Tuple(V, V, Mat)),
                       drop : Tuple(Float64, Int32)?, force_floors : Int32? = nil, force_depth : Float64? = nil,
                       sign_name : String? = nil) : Tuple(Float32, Float32, String, Float32)
      # In the lot frame +Z points away from the road and X runs along it.
      w = (width / 2 - 0.05).to_f32
      floors = dice.chance?(0.15) ? 1 : (dice.chance?(0.5) ? 2 : 3)
      floors = force_floors if force_floors
      h = floors * 3.0_f32
      depth = dice.range(6, 9)
      depth = force_depth.to_f32 if force_depth
      wall = Paint.toon(dice.pick(WALLS), dice.chance?(0.5) ? Finish::Plaster : Finish::Paint, dice.int(3) + 2)
      trim = Paint.toon(dice.pick(TRIM), Finish::Paint, 3)
      cant = floors > 1 && d.chance?(0.3) ? d.range(0.45, 0.8) : 0_f32
      clad = floors > 1 && d.chance?(0.3) ? (d.chance?(0.5) ? :tin : :wood) : :plaster
      roll = d.float
      window = roll < 0.4 ? :jalousie : (roll < 0.75 ? :grill : :sliding)
      look = Look.new(cant, clad, window, d.pick(GRILLS), d.chance?(0.4) ? trim : d.pick(COLUMNS), trim, wall)

      batch.box(JeepneyJam.v(-w, 0, 0), JeepneyJam.v(w, h, depth), wall, transform: t)
      walls << {JeepneyJam.v(-w, 0, 0.05), JeepneyJam.v(w, h, depth), t}
      # Cantilevered upper storeys hang out over the pavement on joists and braces.
      if cant > 0
        part(batch, t, -w, 3.0, -cant, w, h, 0, wall, ink: true)
        joists = {(w * 2 / 1.2).to_i, 2}.max
        joists.times do |k|
          x = -w + 0.15 + k * (w * 2 - 0.3) / (joists - 1)
          part(batch, t, x - 0.07, 2.84, -cant, x + 0.07, 3.0, 0, d.pick(WOODS))
        end
        brace = ::Math.sqrt(cant * cant + 0.7 * 0.7).to_f32
        angle = ::Math.atan2(-cant, 0.7).to_f32
        [-w + 0.12_f32, w - 0.12_f32].each do |x|
          b = t * Mat.identity.translate(x, 2.6_f32, -cant / 2) * Mat.identity.rotate_x(angle)
          batch.box(JeepneyJam.v(-0.05, -brace / 2, -0.05), JeepneyJam.v(0.05, brace / 2, 0.05), RUSTY, transform: b)
        end
      end
      # Corner pilasters, the base grime band and slab edges between floors.
      top = cant > 0 ? 3.0_f32 : h
      [-1, 1].each do |e|
        x = e * w
        part(batch, t, x - 0.17, 0, -0.14, x + 0.17, top, 0.02, look.column, ink: true)
        part(batch, t, x - 0.17, top - 3.0 + 2.55, -0.2, x + 0.17, top - 3.0 + 2.7, 0.02, look.column) if cant == 0 && floors == 1
        part(batch, t, x - 0.17, 3.0, -cant - 0.14, x + 0.17, h, -cant + 0.02, look.column, ink: true) if cant > 0
      end
      batch.box(JeepneyJam.v(-w - 0.02, 0, -0.03), JeepneyJam.v(w + 0.02, 0.5, 0.05), SOOT, transform: t, ink: false)
      (1...floors).each { |f| batch.box(JeepneyJam.v(-w - 0.04, f * 3 - 0.12, -0.12 - cant), JeepneyJam.v(w + 0.04, f * 3 + 0.05, 0.05), trim, transform: t) }

      # Ground floor: a shop opening or a roll-up shutter, plus a doorway.
      door_x = dice.range(-w + 1.0, w - 1.0)
      door_w = 1.1_f32
      shop_left, shop_right = -w + 0.4_f32, w - 0.4_f32
      if door_x > 0
        shop_right = door_x - door_w / 2 - 0.3_f32
      else
        shop_left = door_x + door_w / 2 + 0.3_f32
      end
      if shop_right - shop_left > 1.2
        if dice.chance?(0.7)
          shop(batch, d, t, shop_left, shop_right)
        else
          shutter(batch, d, t, shop_left, shop_right)
        end
        # A worn concrete step up into the opening.
        part(batch, t, shop_left - 0.05, 0, -0.38, shop_right + 0.05, 0.3, 0, CONCRETE)
        part(batch, t, shop_left - 0.05, 0.26, -0.4, shop_right + 0.05, 0.31, -0.3, SOOT)
      end
      name = dice.pick(SHOPS)
      name = sign_name if sign_name
      # Doorway: dark opening, painted frame and a door slab swung open.
      batch.box(JeepneyJam.v(door_x - door_w / 2, 0.15, -0.02), JeepneyJam.v(door_x + door_w / 2, 2.3, 0.4), DARK, transform: t, ink: false)
      batch.box(JeepneyJam.v(door_x - door_w / 2 - 0.12, 0.15, -0.08), JeepneyJam.v(door_x - door_w / 2, 2.42, 0.02), trim, transform: t)
      batch.box(JeepneyJam.v(door_x + door_w / 2, 0.15, -0.08), JeepneyJam.v(door_x + door_w / 2 + 0.12, 2.42, 0.02), trim, transform: t)
      batch.box(JeepneyJam.v(door_x - door_w / 2 - 0.12, 2.3, -0.08), JeepneyJam.v(door_x + door_w / 2 + 0.12, 2.42, 0.02), trim, transform: t)
      leaf = t * Mat.identity.translate(door_x - door_w / 2, 0_f32, 0.35_f32) * Mat.identity.rotate_y(-1.2_f32)
      batch.box(JeepneyJam.v(0, 0.15, -0.03), JeepneyJam.v(door_w, 2.25, 0.03), Paint.toon(dice.pick(TRIM), Finish::Wood, 3), transform: leaf)
      part(batch, t, door_x - door_w / 2 - 0.1, 0, -0.3, door_x + door_w / 2 + 0.1, 0.27, 0, CONCRETE)
      services(batch, d, t, w, h, door_x, door_w, look, drop)

      # Hand-painted signboard above the awning, naming the shop.
      sign = Paint.toon(dice.pick([0xffffff, 0xffe14d, 0xff8a3d, 0x9fe0ff, 0xb8f08a, 0xffd6e8]), Finish::Paint, 3)
      board_w = {w * 2 - 0.6_f32, 4.6_f32}.min
      batch.box(JeepneyJam.v(-board_w / 2, 3.15, -0.22 - cant), JeepneyJam.v(board_w / 2, 3.75, -0.04 - cant), sign, transform: t)
      part(batch, t, -board_w / 2 - 0.05, 3.1, -0.25 - cant, board_w / 2 + 0.05, 3.17, -0.04 - cant, trim)
      part(batch, t, -board_w / 2 - 0.05, 3.73, -0.25 - cant, board_w / 2 + 0.05, 3.8, -0.04 - cant, trim)
      if d.chance?(0.45)
        # Gooseneck lamps leaning over the board.
        [-board_w / 4, board_w / 4].each do |x|
          part(batch, t, x - 0.02, 3.8, -0.12 - cant, x + 0.02, 4.0, -0.08 - cant, WIRE)
          part(batch, t, x - 0.02, 3.96, -0.45 - cant, x + 0.02, 4.0, -0.08 - cant, WIRE)
          part(batch, t, x - 0.09, 3.88, -0.55 - cant, x + 0.09, 3.98, -0.38 - cant, DARK)
        end
      end
      if signs = @signs
        cx, cy, cz, _ = t.transform(0_f32, 3.45_f32, -0.235_f32 - cant)
        rx, ry, rz, _ = t.transform(-1_f32, 0_f32, 0_f32, 0_f32)
        nx, ny, nz, _ = t.transform(0_f32, 0_f32, -1_f32, 0_f32)
        signs.quad(batch.builder(signs.material), name, V.new(cx, cy, cz), V.new(rx, ry, rz).normalized, UP,
          V.new(nx, ny, nz).normalized, board_w - 0.25_f32, 0.48_f32)
      end
      awning(batch, d, t, w, -cant) if dice.chance?(0.75)

      (1...floors).each { |f| upper_floor(batch, d, t, w, f * 3.0_f32, look) }
      flanks(batch, d, t, w, h, depth) if floors > 1
      roof(batch, d, t, w, h, depth, look)
      {door_x.to_f32, door_w, name, h}
    end

    # Side walls that show above lower neighbours: painted ads, vents and streaks.
    # Where a neighbour abuts, they sit hidden in the gap between the two.
    private def flanks(batch, d : Dice, t : Mat, w, h, depth) : Nil
      [-1, 1].each do |e|
        wall = t * Mat.identity.translate((e * w).to_f32, 0_f32, (depth / 2).to_f32) * Mat.identity.rotate_y((-e * ::Math::PI / 2).to_f32)
        half = depth / 2
        if d.chance?(0.55)
          span = {depth - 1.2_f32, 4.6_f32}.min
          y0 = h - 2.9_f32
          colour = Paint.toon(d.pick(BOARDS), Finish::Plaster, 4)
          plate(batch, wall, -span / 2, y0, span / 2, y0 + 2.2, -0.004, colour)
          plate(batch, wall, -span / 2, y0, span / 2, y0 + 0.2, -0.006, TRIM_RED)
          plate(batch, wall, -span / 2, y0 + 2.0, span / 2, y0 + 2.2, -0.006, TRIM_RED)
          letter(batch, wall, d.pick(PAINTED), 0, y0 + 1.1, -0.01, span - 0.4, 1.2)
        else
          # A vent window with a sill and a bare hollow-block patch.
          vx = d.range(-half + 0.8, half - 0.8)
          vy = h - d.range(1.6, 2.4)
          plate(batch, wall, vx - 0.3, vy, vx + 0.3, vy + 0.5, -0.004, DARK)
          part(batch, wall, vx - 0.38, vy - 0.08, -0.14, vx + 0.38, vy, 0, CONCRETE)
          4.times { |k| part(batch, wall, vx - 0.3, vy + 0.06 + k * 0.11, -0.05, vx + 0.3, vy + 0.09 + k * 0.11, -0.01, LOUVRE) }
          px = d.range(-half + 0.5, half - 2.0)
          py = d.range(3.2, {h - 1.5_f32, 3.3_f32}.max)
          plate(batch, wall, px, py, px + d.range(0.8, 1.8), py + d.range(0.5, 1.2), -0.002, HOLLOW_BLOCK)
        end
        (d.int(3) + 1).times do
          x = d.range(-half + 0.3, half - 0.5)
          plate(batch, wall, x, h - d.range(1.0, 3.0), x + d.range(0.15, 0.45), h - 0.05, -0.008, STAIN)
        end
      end
    end

    # Pipes, meters and grime that run over the whole facade.
    private def services(batch, d : Dice, t : Mat, w, h, door_x, door_w, look : Look, drop : Tuple(Float64, Int32)?) : Nil
      cant = look.cant
      # Electric meter beside the door, its cable climbing the wall.
      mx = door_x + (door_x > 0 ? -1 : 1) * (door_w / 2 + 0.32)
      mx = door_x + (door_x > 0 ? 1 : -1) * (door_w / 2 + 0.32) if mx.abs > w - 0.35
      part(batch, t, mx - 0.17, 2.45, -0.16, mx + 0.17, 2.9, 0, METER, ink: true)
      plate(batch, t, mx - 0.09, 2.62, mx + 0.09, 2.8, -0.165, LOUVRE)
      part(batch, t, mx - 0.03, 2.67, -0.18, mx + 0.03, 2.73, -0.16, TRIM_RED)
      top = cant > 0 ? 2.84_f32 : (h - 0.25_f32).to_f32
      part(batch, t, mx + 0.04, 2.9, -0.06, mx + 0.08, top, -0.02, WIRE)
      part(batch, t, mx - 0.08, 2.9, -0.06, mx - 0.05, top, -0.03, WIRE) if d.chance?(0.5)
      # A service drop sagging from the facade out to the wires on the poles.
      if d.chance?(0.7) && (drop_at = drop)
        mid, side = drop_at
        hx, hy, hz, _ = t.transform(mx.to_f32, {top, 6.5_f32}.min, -0.05_f32 - cant)
        at = mid + d.range(-8, 8)
        target = @road.point(at, side * (@road.half_width(at) + Road::SIDEWALK - 0.1), 7.3)
        wire = batch.builder(WIRE)
        sag = d.range(0.3, 0.9)
        from = JeepneyJam.v(hx, hy, hz)
        6.times do |i|
          t0, t1 = i / 6_f32, (i + 1) / 6_f32
          p0 = from + (target - from) * t0 - JeepneyJam.v(0, sag * 4 * t0 * (1 - t0), 0)
          p1 = from + (target - from) * t1 - JeepneyJam.v(0, sag * 4 * t1 * (1 - t1), 0)
          ribbon(wire, p0, p1, 0.025_f32)
        end
      end
      # Downspout from the roof gutter, stepping in under any overhang.
      px = d.sign * (w - 0.42)
      pipe = d.pick(PIPES)
      if cant > 0
        part(batch, t, px - 0.06, 3.0, -cant - 0.2, px + 0.06, h - 0.1, -cant - 0.08, pipe, ink: true)
        part(batch, t, px - 0.06, 2.75, -cant - 0.2, px + 0.06, 2.87, -0.08, pipe)
        part(batch, t, px - 0.06, 0.16, -0.2, px + 0.06, 2.87, -0.08, pipe, ink: true)
      else
        part(batch, t, px - 0.06, 0.16, -0.2, px + 0.06, h - 0.1, -0.08, pipe, ink: true)
      end
      part(batch, t, px - 0.1, 0.16, -0.36, px + 0.1, 0.24, -0.08, pipe)
      [1.4, 4.4, 7.4].each { |y| part(batch, t, px - 0.08, y, -0.22, px + 0.08, y + 0.06, -0.06, GALV) if y < h - 0.3 }
      # Rain streaks and soot below the roof line.
      face = cant > 0 ? -cant : 0_f32
      d.int(4).times do
        x = d.range(-w + 0.3, w - 0.5)
        plate(batch, t, x, h - d.range(0.8, 2.2), x + d.range(0.15, 0.5), h - 0.05, face - 0.006, STAIN)
      end
    end

    TRIM_RED = Paint.toon(0xd83a2a, Finish::Paint, 2)
    HOLLOW_BLOCK = Paint.toon(0x8e8a84, Finish::Plaster, 4)

    private def shop(batch, dice, t, left, right) : Nil
      batch.box(JeepneyJam.v(left, 0.15, -0.02), JeepneyJam.v(right, 2.3, 0.6), DARK, transform: t, ink: false)
      counter = Paint.toon(dice.pick(TRIM), Finish::Wood, 4)
      batch.box(JeepneyJam.v(left, 0.15, -0.3), JeepneyJam.v(right, 1.0, 0.0), counter, transform: t)
      part(batch, t, left - 0.04, 1.0, -0.36, right + 0.04, 1.05, 0.02, dice.pick(WOODS))
      # Painted panels on the counter front.
      x = left + 0.1
      while x < right - 0.5
        plate(batch, t, x, 0.3, x + 0.4, 0.85, -0.305, dice.pick(GOODS)) if dice.chance?(0.35)
        x += 0.55
      end
      # Shelves of colourful goods and hanging sachet strips.
      part(batch, t, left, 1.6, 0.3, right, 1.64, 0.55, dice.pick(WOODS))
      x = left + 0.15
      while x < right - 0.3
        good = dice.pick(GOODS)
        batch.box(JeepneyJam.v(x, 1.0, -0.25), JeepneyJam.v(x + 0.22, 1.0 + dice.range(0.15, 0.32), -0.05), good, transform: t, ink: false)
        part(batch, t, x, 1.64, 0.32, x + 0.2, 1.64 + dice.range(0.15, 0.4), 0.5, dice.pick(GOODS)) if dice.chance?(0.6)
        if dice.chance?(0.5)
          batch.box(JeepneyJam.v(x, dice.range(1.4, 1.8), -0.12), JeepneyJam.v(x + 0.1, 2.25, -0.1), dice.pick(GOODS), transform: t, ink: false)
        end
        x += dice.range(0.25, 0.4)
      end
      # A bare fluorescent tube lighting the back of the shop.
      part(batch, t, (left + right) / 2 - 0.6, 2.18, 0.2, (left + right) / 2 + 0.6, 2.24, 0.26, TUBE)
      # Grille bars over the opening.
      bars = ((right - left) / 0.35).to_i
      part(batch, t, left, 2.2, -0.11, right, 2.25, -0.07, GALV)
      bars.times do |i|
        bx = left + (i + 0.5_f32) * (right - left) / bars
        batch.box(JeepneyJam.v(bx - 0.015, 1.0, -0.1), JeepneyJam.v(bx + 0.015, 2.3, -0.07), GALV, transform: t, ink: false) if dice.chance?(0.6)
      end
      # Gas tanks or crates waiting out front.
      if dice.chance?(0.35)
        n = dice.int(3) + 1
        n.times do |k|
          x = left + 0.3 + k * 0.4
          next if x > right - 0.2
          shape(batch, t, :cylinder, JeepneyJam.v(x, 0.62, -0.62), JeepneyJam.v(0.32, 0.6, 0.32), dice.pick(LPG), ink: true)
          shape(batch, t, :cylinder, JeepneyJam.v(x, 0.97, -0.62), JeepneyJam.v(0.14, 0.1, 0.14), GALV)
        end
      elsif dice.chance?(0.3)
        x = right - 0.6
        crate = dice.pick(TARPS)
        part(batch, t, x - 0.25, 0.32, -0.8, x + 0.25, 0.62, -0.42, crate, ink: true)
        part(batch, t, x - 0.22, 0.62, -0.77, x + 0.28, 0.92, -0.42, dice.pick(TARPS), ink: true) if dice.chance?(0.6)
      end
    end

    private def shutter(batch, dice, t, left, right) : Nil
      open = dice.range(0.6, 2.0)
      batch.box(JeepneyJam.v(left, 0.15, -0.02), JeepneyJam.v(right, open, 0.5), DARK, transform: t, ink: false)
      metal = dice.chance?(0.5) ? GALV : RUSTY
      batch.box(JeepneyJam.v(left, open, -0.08), JeepneyJam.v(right, 2.4, 0.0), metal, transform: t)
      y = open + 0.12
      while y < 2.4
        batch.box(JeepneyJam.v(left, y, -0.1), JeepneyJam.v(right, y + 0.03, -0.08), metal, transform: t, ink: false)
        y += 0.15
      end
      # Roller drum housing, guide rails and the pull handle on the bottom lip.
      part(batch, t, left - 0.08, 2.4, -0.3, right + 0.08, 2.72, 0, metal, ink: true)
      part(batch, t, left - 0.08, 0.15, -0.12, left, 2.4, 0, GALV)
      part(batch, t, right, 0.15, -0.12, right + 0.08, 2.4, 0, GALV)
      part(batch, t, left, open - 0.06, -0.13, right, open + 0.02, -0.06, DARK)
      hx = (left + right) / 2
      part(batch, t, hx - 0.12, open + 0.05, -0.16, hx + 0.12, open + 0.09, -0.1, WIRE)
      # Spray-painted tags.
      if dice.chance?(0.65)
        colour = dice.pick(SPRAY)
        cx = dice.range(left + 0.5, {right - 0.5_f32, left + 0.6_f32}.max)
        cy = dice.range(open + 0.35, {2.2_f32, open + 0.4_f32}.max)
        (dice.int(4) + 3).times do |k|
          angle = dice.range(-1.2, 1.2)
          len = dice.range(0.2, 0.5)
          g = turned(t, cx + k * 0.18 - 0.4, cy + dice.range(-0.12, 0.12), -0.105, angle)
          batch.box(JeepneyJam.v(-len / 2, -0.03, -0.004), JeepneyJam.v(len / 2, 0.03, 0.004), colour, transform: g, ink: false)
        end
      end
    end

    private def awning(batch, dice, t, w, z0) : Nil
      depth = dice.range(1.3, 2.0)
      tarp = !dice.chance?(0.5)
      material = tarp ? dice.pick(TARPS) : (dice.chance?(0.5) ? GALV : RUSTY)
      tilt = t * Mat.identity.translate(0_f32, 3.05_f32, z0.to_f32) * Mat.identity.rotate_x(-0.28_f32)
      batch.box(JeepneyJam.v(-w, -0.03, -depth), JeepneyJam.v(w, 0.03, 0), material, transform: tilt)
      if tarp
        # Striped canvas with a hanging valance.
        x = -w + 0.25_f32
        while x < w - 0.2
          batch.box(JeepneyJam.v(x, 0.03, -depth), JeepneyJam.v({x + 0.35_f32, w}.min, 0.04, 0), TARP_W, transform: tilt, ink: false)
          x += 0.7_f32
        end
        batch.box(JeepneyJam.v(-w, -0.3, -depth - 0.02), JeepneyJam.v(w, 0.03, -depth + 0.02), material, transform: tilt)
        x = -w + 0.25_f32
        while x < w - 0.2
          batch.box(JeepneyJam.v(x, -0.32, -depth - 0.03), JeepneyJam.v({x + 0.35_f32, w}.min, -0.02, -depth - 0.025), TARP_W, transform: tilt, ink: false)
          x += 0.7_f32
        end
      else
        # Corrugation ribs and a bent-down drip edge.
        x = -w + 0.2_f32
        while x < w
          batch.box(JeepneyJam.v(x, 0.03, -depth), JeepneyJam.v(x + 0.04, 0.06, 0), material, transform: tilt, ink: false)
          x += 0.3_f32
        end
        batch.box(JeepneyJam.v(-w, -0.12, -depth - 0.03), JeepneyJam.v(w, 0.03, -depth + 0.01), material, transform: tilt, ink: false)
      end
      # Angle-iron brackets under the canopy.
      [-w + 0.25_f32, w - 0.25_f32].each do |x|
        brace = t * Mat.identity.translate(x, 2.65_f32, z0.to_f32 - 0.45_f32) * Mat.identity.rotate_x(-0.95_f32)
        batch.box(JeepneyJam.v(-0.03, -0.55, -0.03), JeepneyJam.v(0.03, 0.55, 0.03), RUSTY, transform: brace, ink: false)
      end
      if dice.chance?(0.5)
        drop = 3.05_f32 - ::Math.sin(0.28) * depth
        [-w + 0.2_f32, w - 0.2_f32].each do |x0|
          batch.box(JeepneyJam.v(x0 - 0.04, 0.15, -depth + 0.05 + z0), JeepneyJam.v(x0 + 0.04, drop.to_f32, -depth + 0.13 + z0), GALV, transform: t)
        end
      end
    end

    private def upper_floor(batch, dice, t, w, y, look : Look) : Nil
      z = -look.cant
      face = z
      unless look.clad == :plaster
        cladding(batch, dice, t, w, y, z, look.clad)
        face = z - 0.09_f32
      end
      count = {(w * 2 / 2.2).to_i, 1}.max
      bay = w * 2 / count
      ad = false
      count.times do |i|
        cx = -w + (i + 0.5_f32) * bay
        roll = dice.float
        if roll < 0.2 && look.cant == 0 && look.clad == :plaster
          balcony(batch, dice, t, cx, y, look)
        elsif roll < 0.34 && !ad && bay >= 2.0 && @signs
          ad = true
          advert(batch, dice, t, cx, y, face, look.clad == :plaster)
        else
          window(batch, dice, t, cx, y, face, look)
        end
      end
    end

    # Corrugated tin sheeting or overlapping timber boards over a whole storey.
    private def cladding(batch, dice, t, w, y, z, clad : Symbol) : Nil
      if clad == :tin
        sheet = dice.chance?(0.5) ? RUSTY : GALV
        part(batch, t, -w, y + 0.06, z - 0.05, w, y + 3, z, sheet)
        x = -w + 0.1_f32
        while x < w - 0.05
          part(batch, t, x, y + 0.06, z - 0.09, x + 0.06, y + 3, z - 0.05, sheet)
          x += 0.3_f32
        end
        # Patch sheets in the other metal.
        2.times do
          px = dice.range(-w, w - 1.0)
          py = y + dice.range(0.1, 1.5)
          plate(batch, t, px, py, px + dice.range(0.6, 1.0), py + dice.range(0.6, 1.2), z - 0.095, sheet == RUSTY ? GALV : RUSTY)
        end
      else
        yy = y + 0.06_f32
        k = 0
        while yy < y + 3
          part(batch, t, -w, yy, z - 0.05 - (k % 2) * 0.03, w, {yy + 0.24_f32, y + 3}.min, z, dice.pick(WOODS))
          yy += 0.22_f32
          k += 1
        end
        # Battens over the board ends.
        [-w + 0.05_f32, w - 0.15_f32].each { |x| part(batch, t, x, y + 0.06, z - 0.11, x + 0.1, y + 3, z - 0.05, WOODS[3]) }
      end
    end

    private def balcony(batch, dice, t, cx, y, look : Look) : Nil
      batch.box(JeepneyJam.v(cx - 0.9, y + 0.0, -0.9), JeepneyJam.v(cx + 0.9, y + 0.12, 0), CONCRETE, transform: t)
      batch.box(JeepneyJam.v(cx - 0.9, y + 0.12, -0.92), JeepneyJam.v(cx + 0.9, y + 0.5, -0.86), look.trim, transform: t)
      # Balusters and a handrail of wrought iron.
      part(batch, t, cx - 0.92, y + 1.0, -0.94, cx + 0.92, y + 1.06, -0.84, look.grill, ink: true)
      7.times do |k|
        bx = cx - 0.8 + k * 0.267
        part(batch, t, bx - 0.015, y + 0.5, -0.91, bx + 0.015, y + 1.0, -0.88, look.grill)
      end
      [-1, 1].each { |e| part(batch, t, cx + e * 0.9 - 0.02, y + 0.12, -0.9, cx + e * 0.9 + 0.02, y + 1.0, 0, look.grill) }
      batch.box(JeepneyJam.v(cx - 0.6, y + 0.12, -0.02), JeepneyJam.v(cx + 0.6, y + 2.3, 0.3), DARK, transform: t, ink: false)
      part(batch, t, cx - 0.68, y + 0.12, -0.06, cx - 0.6, y + 2.38, 0, look.trim)
      part(batch, t, cx + 0.6, y + 0.12, -0.06, cx + 0.68, y + 2.38, 0, look.trim)
      part(batch, t, cx - 0.68, y + 2.3, -0.06, cx + 0.68, y + 2.38, 0, look.trim)
      4.times do |k|
        lx = cx - 0.75 + k * 0.42
        batch.box(JeepneyJam.v(lx, y + 1.25, -0.75), JeepneyJam.v(lx + 0.34, y + 1.8 - dice.range(0, 0.3), -0.72), dice.pick(LAUNDRY), transform: t, ink: false)
      end
      batch.box(JeepneyJam.v(cx - 0.9, y + 1.8, -0.76), JeepneyJam.v(cx + 0.9, y + 1.82, -0.74), WIRE, transform: t, ink: false)
      plants(batch, dice, t, cx - 0.75, y + 1.06, -0.89, 2) if dice.chance?(0.5)
    end

    # A row of potted plants standing on a ledge at height y, front edge at z.
    private def plants(batch, dice, t, x, y, z, count) : Nil
      count.times do |k|
        px = x + k * 0.3
        part(batch, t, px - 0.09, y, z + 0.02, px + 0.09, y + 0.16, z + 0.18, POT)
        leaf = dice.pick(LEAVES)
        g = turned(t, px, y + 0.27, z + 0.1, dice.range(-0.4, 0.4))
        batch.box(JeepneyJam.v(-0.13, -0.1, -0.08), JeepneyJam.v(0.13, 0.1, 0.08), leaf, transform: g)
        batch.box(JeepneyJam.v(-0.05, 0.05, -0.05), JeepneyJam.v(0.05, 0.22, 0.05), dice.pick(LEAVES), transform: g, ink: false)
      end
    end

    private def window(batch, dice, t, cx, y, z, look : Look) : Nil
      x0, x1 = cx - 0.55, cx + 0.55
      y0, y1 = y + 0.9, y + 2.1
      plate(batch, t, x0, y0, x1, y1, z - 0.004, DARK)
      curtain = dice.pick(LAUNDRY)
      case look.window
      when :jalousie
        # Louvred glass slats tilted open in an aluminium frame.
        broken = dice.chance?(0.35) ? dice.int(7) : -1
        7.times do |k|
          slat = t * Mat.identity.translate(cx.to_f32, (y0 + 0.1 + k * 0.165).to_f32, (z - 0.05).to_f32) * Mat.identity.rotate_x(0.55_f32)
          material = k == broken ? WOODS[0] : LOUVRE
          batch.box(JeepneyJam.v(-0.52, -0.075, -0.006), JeepneyJam.v(0.52, 0.075, 0.006), material, transform: slat, ink: false)
        end
        part(batch, t, x0, y0, z - 0.08, x0 + 0.05, y1, z, ALU)
        part(batch, t, x1 - 0.05, y0, z - 0.08, x1, y1, z, ALU)
      when :grill
        # Half-drawn curtain behind a bulging wrought-iron cage.
        plate(batch, t, x0, y0, cx + dice.range(-0.2, 0.4), y1, z - 0.008, curtain)
        g = 0.24
        grill = look.grill
        part(batch, t, x0 - 0.04, y0, z - g, x1 + 0.04, y0 + 0.04, z, grill)
        part(batch, t, x0 - 0.04, y1 - 0.04, z - g, x1 + 0.04, y1, z, grill)
        [x0 - 0.04, x1].each { |x| part(batch, t, x, y0, z - g, x + 0.04, y1, z - g + 0.04, grill) }
        4.times do |k|
          bx = x0 + (k + 1) * 0.22
          part(batch, t, bx - 0.012, y0, z - g, bx + 0.012, y1, z - g + 0.024, grill)
        end
        # Diamond scrollwork across the middle.
        my = (y0 + y1) / 2
        {-0.275, 0.275}.each do |ox|
          {0.78, -0.78}.each do |angle|
            bar = turned(t, cx + ox, my, z - g + 0.012, angle)
            batch.box(JeepneyJam.v(-0.3, -0.014, -0.012), JeepneyJam.v(0.3, 0.014, 0.012), grill, transform: bar, ink: false)
          end
        end
      else
        # Sliding glass panes, one pushed aside behind a curtain.
        plate(batch, t, x0, y0, x1, y1, z - 0.01, GLASS)
        plate(batch, t, cx, y0 + 0.05, x1 - 0.05, y1 - 0.05, z - 0.014, curtain) if dice.chance?(0.7)
        part(batch, t, cx - 0.03, y0, z - 0.07, cx + 0.03, y1, z, ALU)
        part(batch, t, x0, y1 - 0.35, z - 0.06, x1, y1 - 0.31, z, ALU)
      end
      # Frame: jambs, a deep lintel and a sill that catches the light.
      part(batch, t, x0 - 0.1, y0, z - 0.08, x0, y1, z, look.trim)
      part(batch, t, x1, y0, z - 0.08, x1 + 0.1, y1, z, look.trim)
      part(batch, t, x0 - 0.16, y1, z - 0.14, x1 + 0.16, y1 + 0.13, z, look.trim, ink: true)
      part(batch, t, x0 - 0.14, y0 - 0.1, z - 0.2, x1 + 0.14, y0, z, CONCRETE, ink: true)
      if dice.chance?(0.3)
        aircon(batch, dice, t, cx + dice.range(-0.15, 0.15), y, z)
      elsif look.window != :grill && dice.chance?(0.3)
        plants(batch, dice, t, x0 + 0.15, y0, z - 0.2, 3)
      end
      # Rust and grime weeping from the sill.
      plate(batch, t, x0 + 0.1, y0 - dice.range(0.4, 0.9), x0 + 0.3, y0 - 0.1, z - 0.003, STAIN) if dice.chance?(0.4)
    end

    # A window unit air conditioner on brackets below the sill, dripping down the wall.
    private def aircon(batch, dice, t, cx, y, z) : Nil
      part(batch, t, cx - 0.36, y + 0.3, z - 0.55, cx + 0.36, y + 0.76, z + 0.02, AIRCON, ink: true)
      4.times do |k|
        vy = y + 0.38 + k * 0.08
        part(batch, t, cx - 0.3, vy, z - 0.57, cx + 0.12, vy + 0.035, z - 0.54, GALV)
      end
      part(batch, t, cx + 0.17, y + 0.38, z - 0.57, cx + 0.31, y + 0.68, z - 0.54, DARK)
      # Bracket arms and their diagonal struts.
      [-0.26, 0.26].each do |ox|
        part(batch, t, cx + ox - 0.025, y + 0.25, z - 0.5, cx + ox + 0.025, y + 0.3, z, RUSTY)
        strut = t * Mat.identity.translate((cx + ox).to_f32, (y + 0.06).to_f32, (z - 0.22).to_f32) * Mat.identity.rotate_x(-0.75_f32)
        batch.box(JeepneyJam.v(-0.02, -0.3, -0.02), JeepneyJam.v(0.02, 0.3, 0.02), RUSTY, transform: strut, ink: false)
      end
      # Drip hose and the dark streak it leaves.
      part(batch, t, cx - 0.3, y + 0.05, z - 0.3, cx - 0.27, y + 0.3, z - 0.27, WIRE)
      plate(batch, t, cx - 0.36, y - dice.range(0.6, 1.6), cx - 0.18, y + 0.3, z - 0.003, STAIN)
    end

    # A painted wall advert or a tarpaulin banner filling one bay.
    private def advert(batch, dice, t, cx, y, z, painted : Bool) : Nil
      if painted
        label = dice.pick(PAINTED)
        colour = Paint.toon(dice.pick(BOARDS), Finish::Plaster, 4)
        plate(batch, t, cx - 1.0, y + 0.55, cx + 1.0, y + 2.25, z - 0.004, colour)
        plate(batch, t, cx - 1.0, y + 0.55, cx + 1.0, y + 0.7, z - 0.006, TRIM_RED)
        plate(batch, t, cx - 1.0, y + 2.1, cx + 1.0, y + 2.25, z - 0.006, TRIM_RED)
        letter(batch, t, label, cx, y + 1.4, z - 0.01, 1.8, 0.7)
      else
        label = dice.pick(BANNERS)
        part(batch, t, cx - 1.0, y + 0.6, z - 0.08, cx + 1.0, y + 2.1, z - 0.05, TARP_W, ink: true)
        band = dice.pick(TARPS)
        plate(batch, t, cx - 1.0, y + 1.85, cx + 1.0, y + 2.1, z - 0.085, band)
        plate(batch, t, cx - 1.0, y + 0.6, cx + 1.0, y + 0.8, z - 0.085, band)
        plate(batch, t, cx - 0.95, y + 0.85, cx - 0.55, y + 1.8, z - 0.086, dice.pick(LAUNDRY))
        letter(batch, t, label, cx + 0.2, y + 1.32, z - 0.09, 1.45, 0.75)
        # Tied off at the corners with twine.
        { {-1.0, 2.1}, {1.0, 2.1}, {-1.0, 0.6}, {1.0, 0.6} }.each do |(ox, oy)|
          part(batch, t, cx + ox - 0.03, y + oy - 0.03, z - 0.05, cx + ox + 0.03, y + oy + 0.03, z, WIRE)
        end
      end
    end

    private def roof(batch, dice, t, w, h, depth, look : Look) : Nil
      zf = -look.cant
      if dice.chance?(0.4)
        # Corrugated lean-to roof weighed down with tyres and rocks.
        sheet = dice.chance?(0.6) ? RUSTY : GALV
        tilt = t * Mat.identity.translate(0_f32, h, depth / 2) * Mat.identity.rotate_x(0.18_f32)
        front = -depth / 2 - 0.5 + zf
        batch.box(JeepneyJam.v(-w - 0.2, 0, front), JeepneyJam.v(w + 0.2, 0.06, depth / 2), sheet, transform: tilt)
        x = -w
        while x < w
          batch.box(JeepneyJam.v(x, 0.06, front), JeepneyJam.v(x + 0.06, 0.1, depth / 2), sheet, transform: tilt, ink: false)
          x += 0.4_f32
        end
        batch.box(JeepneyJam.v(-w - 0.22, -0.25, front - 0.05), JeepneyJam.v(w + 0.22, 0.08, front + 0.02), dice.pick(WOODS), transform: tilt)
        (dice.int(3) + 1).times do
          shape(batch, tilt, :cylinder, JeepneyJam.v(dice.range(-w + 0.4, w - 0.4), 0.15, dice.range(front + 0.6, 0)),
            JeepneyJam.v(0.6, 0.18, 0.6), TYRE, ink: true)
        end
        (dice.int(3)).times do
          rx, rz = dice.range(-w + 0.3, w - 0.3), dice.range(front + 0.4, depth / 2 - 0.3)
          batch.box(JeepneyJam.v(rx - 0.12, 0.06, rz - 0.1), JeepneyJam.v(rx + 0.14, 0.24, rz + 0.12), CONCRETE, transform: tilt)
        end
      else
        # Flat roof behind a capped parapet, with exposed rebar on unfinished columns.
        batch.box(JeepneyJam.v(-w - 0.05, h, zf - 0.05), JeepneyJam.v(w + 0.05, h + 0.45, zf + 0.15), CONCRETE, transform: t)
        part(batch, t, -w - 0.1, h + 0.45, zf - 0.12, w + 0.1, h + 0.53, zf + 0.2, COLUMNS[0])
        [-1, 1].each { |e| part(batch, t, e * w - 0.08, h, zf + 0.15, e * w + 0.08, h + 0.4, depth, CONCRETE, ink: true) }
        [-w + 0.1, w - 0.1].each do |x|
          part(batch, t, x - 0.17, h + 0.53, zf - 0.08, x + 0.17, h + 0.9, zf + 0.22, CONCRETE, ink: true)
          4.times { |k| batch.box(JeepneyJam.v(x + (k % 2) * 0.12 - 0.06, h + 0.9, zf + 0.02 + (k // 2) * 0.12), JeepneyJam.v(x + (k % 2) * 0.12 - 0.04, h + 0.9 + dice.range(0.4, 1.0), zf + 0.04 + (k // 2) * 0.12), RUSTY, transform: t, ink: false) }
        end
        tank_side = dice.sign
        if dice.chance?(0.65)
          # Water tank on a steel stand.
          tx, tz = tank_side * (w - 1.0), depth * 0.6
          [-0.4, 0.4].each { |ox| [-0.4, 0.4].each { |oz| part(batch, t, tx + ox - 0.03, h, tz + oz - 0.03, tx + ox + 0.03, h + 0.8, tz + oz + 0.03, RUSTY) } }
          part(batch, t, tx - 0.5, h + 0.8, tz - 0.5, tx + 0.5, h + 0.86, tz + 0.5, RUSTY)
          material = dice.chance?(0.6) ? TANK : STEEL
          shape(batch, t, :cylinder, JeepneyJam.v(tx, h + 1.5, tz), JeepneyJam.v(1.0, 1.3, 1.0), material, ink: true)
          shape(batch, t, :cylinder, JeepneyJam.v(tx, h + 2.2, tz), JeepneyJam.v(0.36, 0.12, 0.36), material)
          part(batch, t, tx - 0.03, h + 0.2, tz - 0.56, tx + 0.03, h + 1.0, tz - 0.5, PIPES[1])
        end
        if dice.chance?(0.45)
          # Fishbone TV antenna on a guyed mast.
          ax, az = -tank_side * (w - 0.6), depth - 0.8
          part(batch, t, ax - 0.03, h, az - 0.03, ax + 0.03, h + 3.2, az + 0.03, GALV, ink: true)
          yaw = t * Mat.identity.translate(ax.to_f32, 0_f32, az.to_f32) * Mat.identity.rotate_y(dice.range(-0.8, 0.8))
          5.times do |k|
            half = 0.65 - k * 0.1
            batch.box(JeepneyJam.v(-half, h + 2.2 + k * 0.22, -0.015), JeepneyJam.v(half, h + 2.23 + k * 0.22, 0.015), GALV, transform: yaw, ink: false)
          end
          batch.box(JeepneyJam.v(-0.015, h + 2.6, -0.6), JeepneyJam.v(0.015, h + 2.63, 0.6), GALV, transform: yaw, ink: false)
        end
        if dice.chance?(0.3)
          # Satellite dish clamped to the parapet.
          sx = tank_side * (w - 0.45)
          dish = Q.axis_angle(JeepneyJam.v(1, 0, 0), 1.1_f32) * Q.axis_angle(JeepneyJam.v(0, 0, 1), dice.range(-0.4, 0.4))
          part(batch, t, sx - 0.04, h + 0.53, zf + 0.15, sx + 0.04, h + 1.15, zf + 0.25, GALV)
          shape(batch, t, :cylinder, JeepneyJam.v(sx, h + 1.25, zf + 0.12), JeepneyJam.v(0.75, 0.07, 0.75), AIRCON, rotation: dish, ink: true)
          part(batch, t, sx - 0.02, h + 1.2, zf - 0.25, sx + 0.02, h + 1.24, zf + 0.12, GALV)
        end
        if w > 2.6 && dice.chance?(0.3)
          # A rooftop shanty room of plywood and tin.
          rx = -tank_side * (w - 1.3)
          rz = depth * 0.45
          part(batch, t, rx - 1.1, h, rz - 1.0, rx + 1.1, h + 2.1, rz + 1.0, dice.pick(WOODS), ink: true)
          part(batch, t, rx - 1.25, h + 2.1, rz - 1.2, rx + 1.25, h + 2.18, rz + 1.15, dice.chance?(0.5) ? RUSTY : GALV, ink: true)
          part(batch, t, rx - 0.35, h + 0.05, rz - 1.02, rx + 0.35, h + 1.8, rz - 0.98, DARK)
          shape(batch, t, :cylinder, JeepneyJam.v(rx + 0.6, h + 2.3, rz), JeepneyJam.v(0.6, 0.18, 0.6), TYRE)
        elsif dice.chance?(0.4)
          # Laundry strung across the roof.
          lz = depth * 0.35
          [-w + 0.4, w - 0.4].each { |x| part(batch, t, x - 0.03, h, lz - 0.03, x + 0.03, h + 1.8, lz + 0.03, GALV) }
          part(batch, t, -w + 0.4, h + 1.76, lz - 0.01, w - 0.4, h + 1.78, lz + 0.01, WIRE)
          x = -w + 0.7_f32
          while x < w - 0.8
            part(batch, t, x, h + 1.76 - dice.range(0.4, 0.75), lz - 0.015, x + dice.range(0.3, 0.55), h + 1.76, lz + 0.015, dice.pick(LAUNDRY))
            x += dice.range(0.5, 0.8)
          end
        end
        # Potted plants and junk along the parapet.
        plants(batch, dice, t, dice.range(-w + 0.5, 0), h + 0.53, zf - 0.08, dice.int(3) + 1) if dice.chance?(0.35)
      end
    end

    # Power poles (Barangay), sleek BGC streetlamps (Makati), or roadside palms & beach lamps (Coastal).
    private def poles(street : Batch, dice : Dice, s0 : Float64, s1 : Float64, inter_s : Float64?) : Nil
      if @location.makati?
        spacing = 18.0
        s = (s0 / spacing).ceil * spacing
        while s < s1
          if inter_s && (s - inter_s).abs < 8.5
            s += spacing
            next
          end
          {1, -1}.each do |side|
            next if in_gap?(s - 18, s + 18, side)
            lat = side * (@road.half_width(s) + 0.55)
            LocationModels.build_bgc_streetlamp(street, frame(s, lat), side)
          end
          s += spacing
        end
        return
      end

      if @location.coastal?
        spacing = 16.0
        s = (s0 / spacing).ceil * spacing
        while s < s1
          {1, -1}.each do |side|
            next if in_gap?(s - 18, s + 18, side)
            lat = side * (@road.half_width(s) + Road::SIDEWALK + 0.6)
            t = frame(s, lat)
            LocationModels.build_palm_tree(street, dice, t, dice.range(7.2, 10.6))
            if dice.chance?(0.45)
              # Warm bamboo beach post lantern
              lt = frame(s + 3.0, side * (@road.half_width(s) + 0.65))
              street.shape(:cylinder, lt, JeepneyJam.v(0, 1.5, 0), JeepneyJam.v(0.14, 3.0, 0.14), LocationModels::BAMBOO)
              street.shape(:sphere, lt, JeepneyJam.v(0, 3.05, 0), JeepneyJam.v(0.28, 0.34, 0.28), LocationModels::GLOW_WARM)
            end
          end
          s += spacing
        end
        return
      end

      spacing = 20.0
      first = (s0 / spacing).ceil * spacing
      s = first
      while s < s1
        {1, -1}.each do |side|
          next unless (s / spacing).to_i % 2 == (side > 0 ? 0 : 1)
          # A pole in the yard's gap is built and dropped, keeping the dice.
          batch = in_gap?(s - 22, s + 22, side) ? Batch.new : street
          lat = side * (@road.half_width(s) + Road::SIDEWALK - 0.1)
          t = frame(s, lat)
          batch.box(JeepneyJam.v(-0.13, 0, -0.13), JeepneyJam.v(0.13, 8.2, 0.13), POLE, transform: t)
          # Painted base band, step bolts and posters stapled round the pole.
          batch.box(JeepneyJam.v(-0.14, 0, -0.14), JeepneyJam.v(0.14, 0.9, 0.14), CURB_Y, transform: t, ink: false)
          batch.box(JeepneyJam.v(-0.141, 0.3, -0.141), JeepneyJam.v(0.141, 0.6, 0.141), CURB_K, transform: t, ink: false)
          k = 0
          while k < 8
            y = 2.6 + k * 0.45
            if k.even?
              batch.box(JeepneyJam.v(-0.3, y, -0.02), JeepneyJam.v(0.3, y + 0.04, 0.02), RUSTY, transform: t, ink: false)
            else
              batch.box(JeepneyJam.v(-0.02, y, -0.3), JeepneyJam.v(0.02, y + 0.04, 0.3), RUSTY, transform: t, ink: false)
            end
            k += 1
          end
          seed = Dice.new(@seed &+ (s * 3).to_i32! &* 13 &+ side)
          (seed.int(3) + 1).times do |p|
            face = t * Mat.identity.rotate_y((p * ::Math::PI / 2).to_f32)
            y = seed.range(1.2, 2.2)
            colour = seed.pick(BOARDS)
            batch.box(JeepneyJam.v(-0.12, y, -0.145), JeepneyJam.v(0.12, y + seed.range(0.3, 0.45), -0.13), Paint.toon(colour, Finish::Paint, 4), transform: face, ink: false)
          end
          batch.box(JeepneyJam.v(-1.0, 7.6, -0.06), JeepneyJam.v(1.0, 7.72, 0.06), POLE, transform: t * Mat.identity.rotate_y((::Math::PI / 2).to_f32))
          # Insulators along the crossarm.
          {-0.8, -0.3, 0.3, 0.8}.each do |o|
            batch.box(JeepneyJam.v(-0.05, 7.72, o - 0.05), JeepneyJam.v(0.05, 7.88, o + 0.05), AIRCON, transform: t, ink: false)
          end
          # Pole-top transformer can.
          shape(batch, t, :cylinder, JeepneyJam.v(0, 6.95, -0.42), JeepneyJam.v(0.55, 0.8, 0.55), GALV, ink: true)
          shape(batch, t, :cylinder, JeepneyJam.v(0, 7.38, -0.42), JeepneyJam.v(0.6, 0.06, 0.6), GALV)
          batch.box(JeepneyJam.v(-0.05, 6.8, -0.2), JeepneyJam.v(0.05, 6.9, -0.12), GALV, transform: t, ink: false)
          # Street lamp arm reaching over the road.
          road_dir = @road.point(s, 0.0, 0.0) - @road.point(s, lat, 0.0)
          lamp = Mat.identity.translate(@road.point(s, lat, 0.0).x, 0_f32, @road.point(s, lat, 0.0).z) *
                 Mat.identity.rotate_y(::Math.atan2(road_dir.x, road_dir.z).to_f32)
          batch.box(JeepneyJam.v(-0.04, 6.2, 0), JeepneyJam.v(0.04, 6.28, 1.6), GALV, transform: lamp, ink: false)
          batch.box(JeepneyJam.v(-0.14, 6.1, 1.45), JeepneyJam.v(0.14, 6.25, 1.95), GALV, transform: lamp)
          batch.box(JeepneyJam.v(-0.1, 6.08, 1.5), JeepneyJam.v(0.1, 6.1, 1.9), TUBE, transform: lamp, ink: false)
          # Wires sag to the next pole on the same side and across the road.
          target = s + spacing * 2
          other_lat = side * (@road.half_width(target) + Road::SIDEWALK - 0.1)
          wires(batch, dice, @road.point(s, lat, 7.4), @road.point(target, other_lat, 7.4), 4)
          across = @road.point(s + spacing, -side * (@road.half_width(s + spacing) + Road::SIDEWALK - 0.1), 7.2)
          wires(batch, dice, @road.point(s, lat, 7.2), across, 2) if dice.chance?(0.6)
        end
        s += spacing
      end
    end

    private def wires(batch, dice, a : V, b : V, count : Int32) : Nil
      wire = batch.builder(WIRE)
      count.times do |k|
        sag = dice.range(0.6, 1.8)
        offset = JeepneyJam.v(0, -k * 0.12, 0)
        steps = 8
        steps.times do |i|
          t0, t1 = i / steps.to_f32, (i + 1) / steps.to_f32
          p0 = a + (b - a) * t0 + offset - JeepneyJam.v(0, sag * 4 * t0 * (1 - t0), 0)
          p1 = a + (b - a) * t1 + offset - JeepneyJam.v(0, sag * 4 * t1 * (1 - t1), 0)
          ribbon(wire, p0, p1, 0.035_f32)
        end
      end
    end

    # A thin cross-shaped strip so a wire reads from any angle.
    private def ribbon(b : MeshBuilder, p0 : V, p1 : V, width : Float32) : Nil
      {JeepneyJam.v(0, width, 0), JeepneyJam.v(width, 0, width)}.each do |o|
        i = b.vertex(p0 - o, UP, 0_f32, 0_f32)
        b.vertex(p1 - o, UP, 1_f32, 0_f32)
        b.vertex(p1 + o, UP, 1_f32, 1_f32)
        b.vertex(p0 + o, UP, 0_f32, 1_f32)
        b.triangle(i, i + 1, i + 2)
        b.triangle(i, i + 2, i + 3)
        b.triangle(i, i + 2, i + 1)
        b.triangle(i, i + 3, i + 2)
      end
    end

    private def collider_box(vertices : Array(V), indices : Array(UInt32), min : V, max : V, t : Mat) : Nil
      base = vertices.size.to_u32
      8.times do |i|
        x = (i & 1) == 0 ? min.x : max.x
        y = (i & 2) == 0 ? min.y : max.y
        z = (i & 4) == 0 ? min.z : max.z
        wx, wy, wz, _ = t.transform(x, y, z)
        vertices << V.new(wx, wy, wz)
      end
      { {0, 1, 3, 2}, {4, 6, 7, 5}, {0, 4, 5, 1}, {2, 3, 7, 6}, {0, 2, 6, 4}, {1, 5, 7, 3} }.each do |(a, b, c, d)|
        indices.push(base + a, base + b, base + c, base + a, base + c, base + d)
      end
    end
  end

  # Physics collision layers.
  module Layers
    WORLD     = 1_u32
    JEEPNEY   = 2_u32
    TRAFFIC   = 4_u32
    PEOPLE    = 8_u32
    DEBRIS    = 16_u32
    FLYING    = 32_u32
    SENSORS   = 64_u32
    GROUND    = 128_u32
    ALL       = UInt32::MAX
  end
end
