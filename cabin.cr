module JeepneyJam
  # The jeepney's passenger cabin, in the jeepney's local frame (see
  # JeepneyModel: +Z forward, +X to the driver's left, floor at DECK): the
  # seat layout on the two long benches, the fixtures built into the shell,
  # and the detail only the comic-panel cameras get close enough to see.
  module Cabin
    include JeepneyModel::Colors

    BODY_TOP = JeepneyModel::BODY_TOP
    # Top of the cabin floor.
    DECK     = 0.82_f32
    SEAT_Y   = 1.17_f32
    # Hip line of a seated rider, in from each side wall.
    SEAT_X   = 0.68_f32
    # The benches run from the back wall to just behind the front bench.
    BENCH_FRONT = 0.55_f32
    BENCH_BACK  = -3.28_f32
    BENCH       = BENCH_FRONT - BENCH_BACK
    PER_SIDE    = 6
    # Elbow room of an average rider, used when nobody has measured them.
    ROOM     = 0.52_f32
    ROOM_MIN = 0.44_f32
    ROOM_MAX = 0.66_f32
    HALF_PI  = ::Math::PI.to_f32 / 2

    # The fare box on top of the front bench's backrest, by the driver's
    # right shoulder: the centre of its floor.
    TRAY      = JeepneyJam.v(0.1, 1.73, 0.7)
    TRAY_SIZE = JeepneyJam.v(0.44, 0.08, 0.2)
    # Bin centres across the box, and the bin ₱10 coins go in.
    BINS     = [-0.165_f32, -0.055_f32, 0.055_f32, 0.165_f32]
    TEN_BIN  = 2
    COIN     = 0.06_f32
    COIN_T   = 0.011_f32

    # Where a seated rider sits: their actor root in the jeepney frame, the
    # way they face (across the aisle), their bench (+1 left, -1 right) and
    # how crowded that bench is (0 empty .. 1 full).
    record Spot, position : V, yaw : Float32, side : Int32, crowd : Float32

    def self.v(x, y, z) : V
      JeepneyJam.v(x, y, z)
    end

    # Bench of a seat index: 0..5 on the left (+X) bench, 6..11 on the right.
    def self.side(index : Int32) : Int32
      index < PER_SIDE ? 1 : -1
    end

    # Facing across the aisle from a bench.
    def self.yaw(side : Int32) : Float32
      side > 0 ? -HALF_PI : HALF_PI
    end

    # Centres along one bench, front to back, for riders needing `widths` of
    # elbow room. The bench's spare length is shared out evenly, so a lone
    # rider sits in the middle, a few spread out, and as more get on the gaps
    # close up until a full bench sits shoulder to shoulder. If they need more
    # than the bench has, everyone squeezes in proportionally.
    def self.bench(widths : Array(Float32)) : Array(Float32)
      return [] of Float32 if widths.empty?
      total = widths.sum
      squeeze = total > BENCH ? BENCH / total : 1_f32
      gap = {BENCH - total * squeeze, 0_f32}.max / widths.size
      z = BENCH_FRONT
      widths.map do |w|
        span = w * squeeze + gap
        centre = z - span / 2
        z -= span
        centre
      end
    end

    # The seated actor root for a rider of `height` at `z` on a bench: hips
    # just above the cushion.
    def self.seat(side : Int32, z : Float32, height : Float32) : V
      v(side * SEAT_X, SEAT_Y + 0.1_f32 - 0.86_f32 * height, z)
    end

    # How much bench a rider takes: the width across their shoulders and
    # arms at rest, from their rig's colliders.
    def self.room(blueprint : Blueprint) : Float32
      lo, hi = Float32::MAX, -Float32::MAX
      frames = blueprint.frames(nil)
      blueprint.pieces.each_with_index do |piece, i|
        next unless {People::TORSO, People::ARM_L, People::ARM_R, People::FOREARM_L, People::FOREARM_R}.includes?(i)
        piece.colliders.each do |c|
          x, _, _, _ = frames[i].transform(c.offset.x, c.offset.y, c.offset.z)
          half = c.dimensions.x # a box's half width or a sphere's radius
          lo = {lo, x - half}.min
          hi = {hi, x + half}.max
        end
      end
      return ROOM if lo > hi
      ((hi - lo) * 1.02_f32).clamp(ROOM_MIN, ROOM_MAX)
    end

    # --- Fixtures in the shell ------------------------------------------------

    # Benches, rails, ceiling, the rear doorway's inside and the front bench
    # with its backrest: built into the jeepney body, so the exterior view
    # sees the same cabin through the windows and the open back.
    def self.fixtures(p : Parts) : Nil
      mid = (BENCH_FRONT + BENCH_BACK) / 2
      pads = 9
      pad = BENCH / pads
      [-1, 1].each do |side|
        # Painted plywood skirt under the seat with a pinstripe and a chrome kick strip.
        p.box(v(side * 0.545, 0.955, mid), v(0.03, 0.27, BENCH), WHITE, ink: false)
        p.box(v(side * 0.528, 0.97, mid), v(0.006, 0.05, BENCH - 0.04), BODY3, ink: false)
        p.box(v(side * 0.528, 0.91, mid), v(0.006, 0.018, BENCH - 0.04), PINK, ink: false)
        p.box(v(side * 0.527, 0.845, mid), v(0.012, 0.045, BENCH), CHROME, ink: false)
        p.box(v(side * 0.74, 1.085, mid), v(0.42, 0.04, BENCH), FLOOR, ink: false)
        pads.times do |i|
          z = BENCH_BACK + pad * (i + 0.5_f32)
          # Buttoned vinyl seat cushions and backrest pads, each its own
          # puffy block so the bench reads as upholstery.
          p.box(v(side * 0.74, 1.13, z), v(0.39, 0.08, pad - 0.022), VINYL)
          p.box(v(side * 0.74, 1.172, z), v(0.012, 0.006, 0.012), VINYL_DK, ink: false)
          p.box(v(side * 0.95, 1.39, z), v(0.07, 0.36, pad - 0.03), VINYL)
          [1.3, 1.48].each do |y|
            p.box(v(side * 0.913, y, z), v(0.008, 0.022, 0.022), VINYL_DK, rotation: JeepneyModel.pitch(::Math::PI / 4), ink: false)
          end
          p.box(v(side * 0.913, 1.39, z + pad / 2 - 0.005), v(0.006, 0.34, 0.01), WHITE, ink: false)
        end
        # Rolled front edge with white piping, and a padded roll on top of
        # the backrest under a chrome capping.
        p.cylinder(v(side * 0.548, 1.13, mid), v(0.09, BENCH, 0.09), VINYL, rotation: JeepneyModel.pitch(HALF_PI))
        p.box(v(side * 0.55, 1.178, mid), v(0.03, 0.008, BENCH), WHITE, ink: false)
        p.cylinder(v(side * 0.955, 1.585, mid), v(0.075, BENCH, 0.075), VINYL, rotation: JeepneyModel.pitch(HALF_PI))
        p.box(v(side * 0.978, 1.632, mid), v(0.03, 0.02, BENCH), CHROME, ink: false)
        # Chrome window sill and head trim inside the window band.
        p.box(v(side * 0.985, 1.462, -0.9), v(0.03, 0.025, 4.9), CHROME, ink: false)
        p.box(v(side * 0.985, 2.085, -0.9), v(0.03, 0.03, 4.9), CHROME, ink: false)
        # Ceiling grab rail on hangers, with plastic hand loops.
        p.rod(v(side * 0.46, 2.2, BENCH_BACK - 0.02), v(side * 0.46, 2.2, 0.38), 0.04, CHROME)
        6.times do |i|
          z = BENCH_BACK + 0.05 + i * (BENCH - 0.32) / 5
          p.box(v(side * 0.46, 2.29, z), v(0.025, 0.16, 0.025), CHROME, ink: false)
        end
        5.times do |i|
          z = BENCH_BACK + 0.45 + i * 0.75
          strap = RIBBONS[(i + side + 1) % RIBBONS.size]
          p.box(v(side * 0.46, 2.12, z - 0.03), v(0.012, 0.13, 0.012), strap, ink: false)
          p.box(v(side * 0.46, 2.12, z + 0.03), v(0.012, 0.13, 0.012), strap, ink: false)
          p.box(v(side * 0.46, 2.055, z), v(0.016, 0.016, 0.075), strap)
        end
        # Inside the rear doorway: full-height grab poles at the corners,
        # with a step plate on the threshold.
        p.rod(v(side * 0.6, DECK, -3.35), v(side * 0.6, 2.36, -3.35), 0.045, CHROME)
        [1.25, 1.75].each { |y| p.box(v(side * 0.63, y, -3.35), v(0.06, 0.03, 0.03), CHROME, ink: false) }
      end
      # Ceiling liner, quilted in stainless strips, with fluorescent tubes.
      p.box(v(0, BODY_TOP - 0.02, -0.9), v(1.98, 0.02, 4.9), WHITE, ink: false)
      [-0.25, 0.25].each { |x| p.box(v(x, BODY_TOP - 0.045, -0.9), v(0.05, 0.03, 3.6), LAMP, ink: false) }
      9.times { |i| p.box(v(0, BODY_TOP - 0.033, -3.1 + i * 0.5), v(1.9, 0.006, 0.035), i.even? ? STAINLESS : PINK, ink: false) }
      p.box(v(0, BODY_TOP - 0.036, -0.9), v(0.08, 0.008, 4.8), STAINLESS, ink: false)
      # Speakers in the front ceiling corners.
      [-0.8, 0.8].each { |x| p.box(v(x, BODY_TOP - 0.1, 1.2), v(0.25, 0.14, 0.18), SHADOW, ink: false) }
      # Ribbed rubber runner down the aisle and a chrome threshold plate.
      p.box(v(0, DECK + 0.004, -1.35), v(0.9, 0.008, 3.9), RUBBER, ink: false)
      14.times { |i| p.box(v(0, DECK + 0.01, -3.2 + i * 0.28), v(0.86, 0.006, 0.04), STEEL, ink: false) }
      p.box(v(0, DECK + 0.01, -3.36), v(1.18, 0.02, 0.1), CHROME, ink: false)
      # The front bench for the driver and two riders, with its backrest
      # (the partition fares are handed over) and a chrome rail either side
      # of the fare box.
      p.box(v(0, 1.12, 0.97), v(1.9, 0.12, 0.48), VINYL, ink: false)
      p.box(v(0, 1.0, 0.97), v(1.9, 0.12, 0.44), WHITE, ink: false)
      p.box(v(0, 1.45, 0.7), v(1.94, 0.52, 0.06), VINYL)
      p.box(v(0, 1.45, 0.668), v(1.86, 0.46, 0.006), WHITE, ink: false)
      p.box(v(0, 1.45, 0.665), v(1.8, 0.03, 0.004), BODY3, ink: false)
      [{-0.94, -0.16}, {0.36, 0.94}].each do |(a, b)|
        p.rod(v(a, 1.76, 0.7), v(b, 1.76, 0.7), 0.035, CHROME)
        [a, b].each { |x| p.box(v(x, 1.735, 0.7), v(0.03, 0.05, 0.03), CHROME, ink: false) }
      end
      # Shelf the fare box sits on.
      p.box(v(TRAY.x, TRAY.y - 0.01, TRAY.z), v(TRAY_SIZE.x + 0.06, 0.02, TRAY_SIZE.z + 0.04), FLOOR)
      wheel(p)
    end

    # The steering wheel: a rim of short bars, three spokes and a chrome hub.
    private def self.wheel(p : Parts) : Nil
      centre = v(0.48, 1.55, 1.25)
      tilt = JeepneyModel.pitch(1.0)
      across = v(1, 0, 0)
      up = tilt.rotate(v(0, 0, 1))
      radius = 0.2_f32
      sides = 16
      sides.times do |i|
        a0 = i * 2 * ::Math::PI.to_f32 / sides
        a1 = (i + 1) * 2 * ::Math::PI.to_f32 / sides
        p0 = centre + across * (::Math.cos(a0) * radius).to_f32 + up * (::Math.sin(a0) * radius).to_f32
        p1 = centre + across * (::Math.cos(a1) * radius).to_f32 + up * (::Math.sin(a1) * radius).to_f32
        d = p1 - p0
        p.box((p0 + p1) * 0.5_f32, v(0.032, ::Math.sqrt(d.x * d.x + d.y * d.y + d.z * d.z) + 0.01, 0.032), RUBBER,
          rotation: Parts.align(UP, d))
      end
      [0.0, 2.2, 4.1].each do |a|
        tip = centre + across * (::Math.cos(a) * radius).to_f32 + up * (::Math.sin(a) * radius).to_f32
        d = tip - centre
        p.box((centre + tip) * 0.5_f32, v(0.02, radius, 0.012), CHROME, rotation: Parts.align(UP, d), ink: false)
      end
      p.cylinder(centre, v(0.08, 0.04, 0.08), CHROME, rotation: tilt)
      p.cylinder(centre + tilt.rotate(v(0, 0.022, 0)), v(0.05, 0.01, 0.05), BODY, rotation: tilt, ink: false)
      p.rod(centre, v(0.48, 1.4, 1.43), 0.05, STEEL)
    end

    # --- Panel-only detail ----------------------------------------------------

    @@details : Array(G::Draw3D)? = nil

    # Fine detail the exterior camera never sees: the dashboard altar and
    # gauges, the rosary, ceiling mirrors and stickers, the fare box and the
    # sign boards. Built once and cached.
    def self.details : Array(G::Draw3D)
      @@details ||= begin
        p = Parts.new
        dashboard(p)
        ceiling(p)
        fare_box(p)
        boards(p)
        p.draws
      end
    end

    private def self.dashboard(p : Parts) : Nil
      # Gauge cluster in front of the driver: three white dials in chrome bezels.
      p.box(v(0.48, 1.52, 1.5), v(0.42, 0.13, 0.08), SHADOW)
      [-0.13, 0.0, 0.13].each_with_index do |dx, i|
        p.cylinder(v(0.48 + dx, 1.525, 1.455), v(0.1, 0.012, 0.1), CHROME, rotation: JeepneyModel.facing_z, ink: false)
        p.cylinder(v(0.48 + dx, 1.525, 1.448), v(0.08, 0.008, 0.08), WHITE, rotation: JeepneyModel.facing_z, ink: false)
        p.box(v(0.48 + dx, 1.525 + 0.012, 1.443), v(0.006, 0.035, 0.004), i == 1 ? BODY : INK_BLACK,
          rotation: JeepneyModel.roll(0.6 - i * 0.5), ink: false)
      end
      # Knobs and a cassette deck.
      p.box(v(-0.05, 1.43, 1.29), v(0.26, 0.08, 0.05), SHADOW)
      p.box(v(-0.05, 1.44, 1.264), v(0.14, 0.02, 0.004), CHROME, ink: false)
      [-0.14, 0.04].each { |x| p.cylinder(v(x, 1.43, 1.262), v(0.025, 0.012, 0.025), CHROME, rotation: JeepneyModel.facing_z, ink: false) }
      # A row of chrome horses and a bobble-head dog along the dash top.
      [-0.78, -0.62].each { |x| JeepneyModel.horse(p, v(x, 1.5, 1.4), 0.55_f32) }
      p.box(v(-0.3, 1.53, 1.4), v(0.07, 0.06, 0.1), DOG)
      p.sphere(v(-0.3, 1.6, 1.38), v(0.075, 0.07, 0.08), DOG)
      p.box(v(-0.3, 1.6, 1.34), v(0.03, 0.025, 0.03), INK_BLACK, ink: false)
      # A pink plastic flower garland (sampaguita and roses) along the visor.
      12.times do |i|
        x = -0.85 + i * 0.155
        next if x.abs < 0.22 # clear of the mirror
        p.sphere(v(x, 2.205 - (i % 2) * 0.015, 1.5), v(0.05, 0.05, 0.05), i % 3 == 0 ? PINK : (i % 3 == 1 ? WHITE : BODY), ink: false)
        p.box(v(x + 0.07, 2.21, 1.5), v(0.06, 0.012, 0.012), PALM, rotation: JeepneyModel.roll(0.3 * (i.even? ? 1 : -1)), ink: false)
      end
      # The rosary hanging from the rear-view mirror: a loop of beads, an
      # Our Father bead every ten, and a little crucifix.
      beads = 22
      beads.times do |i|
        a = i * ::Math::PI / (beads - 1)
        x = ::Math.cos(a) * 0.045
        y = 2.15 - ::Math.sin(a) * 0.15
        big = i % 7 == 3
        p.sphere(v(x, y, 1.535), v(big ? 0.022 : 0.015, big ? 0.022 : 0.015, big ? 0.022 : 0.015), big ? BODY2 : PEARL, ink: false)
      end
      p.box(v(0, 1.975, 1.535), v(0.008, 0.035, 0.006), BODY2, ink: false)
      p.box(v(0, 1.94, 1.535), v(0.012, 0.06, 0.008), GOLDEN)
      p.box(v(0, 1.952, 1.535), v(0.04, 0.012, 0.008), GOLDEN, ink: false)
      # Little stickers on the windscreen corners.
      p.box(v(0.75, 1.5, 1.6), v(0.12, 0.12, 0.004), MINT, rotation: JeepneyModel.roll(0.2), ink: false)
      p.box(v(-0.78, 1.48, 1.6), v(0.1, 0.1, 0.004), BODY2, rotation: JeepneyModel.roll(-0.4), ink: false)
    end

    private def self.ceiling(p : Parts) : Nil
      # Convex mirrors down the middle of the ceiling, each on a chrome stalk.
      [-2.6, -1.6, -0.6, 0.3].each do |z|
        p.box(v(0, BODY_TOP - 0.07, z), v(0.02, 0.06, 0.02), CHROME, ink: false)
        p.cylinder(v(0, BODY_TOP - 0.1, z), v(0.17, 0.025, 0.17), CHROME)
        p.cylinder(v(0, BODY_TOP - 0.114, z), v(0.14, 0.006, 0.14), GLASS, ink: false)
      end
      # Star, heart and diamond stickers scattered over the liner.
      dice = Dice.new(77)
      26.times do |i|
        x = dice.range(-0.85, 0.85)
        z = dice.range(-3.2, 0.6)
        next if x.abs < 0.12 || (x.abs - 0.46).abs < 0.06 || (x.abs - 0.25).abs < 0.05
        size = dice.range(0.04, 0.08)
        mat = {PINK, MINT, BODY2, BODY3, ORANGE}[i % 5]
        p.box(v(x, BODY_TOP - 0.038, z), v(size, 0.004, size), mat, rotation: JeepneyJam.yaw(dice.range(0, 1.5)), ink: false)
      end
      # Tassels and plastic flowers hanging off the rails.
      [-1, 1].each do |side|
        4.times do |i|
          z = BENCH_BACK + 0.8 + i * 0.95
          p.box(v(side * 0.46, 2.12, z), v(0.012, 0.1, 0.012), ROPE, ink: false)
          p.sphere(v(side * 0.46, 2.06, z), v(0.035, 0.035, 0.035), i.even? ? PINK : BODY2, ink: false)
        end
      end
    end

    # The wooden fare box: four bins for ₱1, ₱5, ₱10 and ₱20 coins with some
    # change already in them, and a folded banknote tucked behind.
    private def self.fare_box(p : Parts) : Nil
      w, h, d = TRAY_SIZE.x, TRAY_SIZE.y, TRAY_SIZE.z
      base = TRAY.y
      p.box(v(TRAY.x, base + 0.008, TRAY.z), v(w, 0.016, d), WOOD_DK)
      [-1, 1].each do |s|
        p.box(v(TRAY.x + s * (w / 2 - 0.008), base + h / 2, TRAY.z), v(0.016, h, d), WOOD)
        p.box(v(TRAY.x, base + h / 2 + (s > 0 ? 0.02 : 0), TRAY.z + s * (d / 2 - 0.008)), v(w, h + (s > 0 ? 0.04 : 0), 0.016), WOOD)
      end
      # Dividers between the bins.
      3.times do |i|
        x = TRAY.x + (BINS[i] + BINS[i + 1]) / 2
        p.box(v(x, base + h * 0.4, TRAY.z), v(0.01, h * 0.8, d - 0.02), WOOD_DK, ink: false)
      end
      # Painted front with a stripe, brass corners.
      p.box(v(TRAY.x, base + h * 0.5, TRAY.z - d / 2 - 0.001), v(w - 0.04, 0.02, 0.004), BODY, ink: false)
      [-1, 1].each { |s| p.box(v(TRAY.x + s * (w / 2 - 0.006), base + h - 0.008, TRAY.z - d / 2), v(0.02, 0.02, 0.02), GOLDEN, ink: false) }
      # Change already in the bins: silver pisos, brass fives, a few tens.
      [{0, 5, SILVER}, {1, 3, BRASS}, {2, 2, BRASS}, {3, 4, BRASS}].each do |(bin, count, mat)|
        count.times do |k|
          x = TRAY.x + BINS[bin] + ((k % 2) - 0.5) * 0.02
          z = TRAY.z + ((k // 2) - 0.5) * 0.06
          p.cylinder(v(x, base + 0.02 + k * 0.004, z), v(COIN * 0.85, COIN_T, COIN * 0.85), mat,
            rotation: JeepneyModel.roll(0.08 * (k % 3 - 1)), ink: false)
        end
      end
      # A folded red ₱50 note tucked behind.
      p.box(v(TRAY.x - 0.12, base + h + 0.03, TRAY.z + d / 2 - 0.02), v(0.09, 0.045, 0.006), BILL, rotation: JeepneyModel.roll(0.25))
    end

    # Boards behind the sign lettering (see `signs`).
    private def self.boards(p : Parts) : Nil
      BOARDS.each do |board|
        p.box(board.centre - board.normal * 0.006_f32, board.size, board.backing)
      end
    end

    # A lettered board in the cabin: where its face is, which way it faces,
    # its size (box dimensions, thin along its normal), its backing paint
    # and any lines lettered under its title.
    record Board, label : String, centre : V, normal : V, size : V, backing : G::Material3D, lines : Array(String) = [] of String

    FARE_LINES = ["REGULAR  ₱13.00", "STUDENT/SENIOR  ₱10.40", "SUCCEEDING KM  ₱1.80"]
    BOARDS = [
      Board.new("GOD BLESS OUR TRIP", JeepneyJam.v(0, 2.3, 1.55), JeepneyJam.v(0, 0, -1), JeepneyJam.v(1.1, 0.13, 0.012), JeepneyModel::Colors::BODY2),
      Board.new("BAYAD PO", JeepneyJam.v(0.62, 1.5, 0.655), JeepneyJam.v(0, 0, -1), JeepneyJam.v(0.42, 0.13, 0.012), JeepneyModel::Colors::PAPER),
      Board.new("BARYA LANG PO SA UMAGA", JeepneyJam.v(-0.975, 2.2, -1.2), JeepneyJam.v(1, 0, 0), JeepneyJam.v(0.012, 0.1, 1.2), JeepneyModel::Colors::PAPER),
      Board.new("BAWAL MANIGARILYO", JeepneyJam.v(0.975, 2.2, -1.6), JeepneyJam.v(-1, 0, 0), JeepneyJam.v(0.012, 0.1, 1.0), JeepneyModel::Colors::BODY2),
      Board.new("INGAT PO SA PAGBABA", JeepneyJam.v(0, 2.28, -3.36), JeepneyJam.v(0, 0, 1), JeepneyJam.v(1.0, 0.12, 0.012), JeepneyModel::Colors::PAPER),
      Board.new("FARE MATRIX", JeepneyJam.v(-0.62, 2.17, 0.5), JeepneyJam.v(0, 0, -1), JeepneyJam.v(0.5, 0.36, 0.012), JeepneyModel::Colors::PAPER, FARE_LINES),
    ]

    # Every label the cabin letters, for its sign atlas.
    def self.labels : Array(String)
      BOARDS.flat_map { |b| [b.label] + b.lines }.uniq
    end

    @@signs = {} of UInt64 => Array(G::Draw3D)

    # The sign lettering, through an atlas made from `labels`.
    def self.signs(atlas : SignAtlas) : Array(G::Draw3D)
      @@signs[atlas.object_id] ||= begin
        @@signs.clear
        b = MeshBuilder.new
        BOARDS.each do |board|
          right = UP.cross(board.normal)
          front = board.centre + board.normal * 0.002_f32
          width = {board.size.x, board.size.z}.max * 0.92_f32
          if board.lines.empty?
            atlas.quad(b, board.label, front, right, UP, board.normal, width, board.size.y * 0.8_f32)
          else
            row = board.size.y / (board.lines.size + 1.6_f32)
            top = front + UP * (board.size.y / 2 - row * 0.7_f32)
            atlas.quad(b, board.label, top, right, UP, board.normal, width * 0.7_f32, row * 1.1_f32)
            board.lines.each_with_index do |line, i|
              atlas.quad(b, line, top - UP * (row * (i + 1.3_f32)), right, UP, board.normal, width, row * 0.85_f32)
            end
          end
        end
        [G::Draw3D.new(b.build, material: atlas.material)]
      end
    end

    # --- Coins ------------------------------------------------------------------

    @@coin : Array(G::Draw3D)? = nil

    # A ₱10 coin, comic-sized: a brass ring round a silver centre with a
    # raised rim, flat in XZ (faces along ±Y).
    def self.coin : Array(G::Draw3D)
      @@coin ||= begin
        p = Parts.new
        p.cylinder(v(0, 0, 0), v(COIN, COIN_T, COIN), BRASS)
        p.cylinder(v(0, 0, 0), v(COIN * 0.6, COIN_T * 1.12, COIN * 0.6), SILVER, ink: false)
        p.cylinder(v(0, 0, 0), v(COIN * 0.26, COIN_T * 1.2, COIN * 0.26), SILVER_DK, ink: false)
        p.cylinder(v(0, 0, 0), v(COIN * 0.86, COIN_T * 1.04, COIN * 0.86), BRASS_DK, ink: false)
        p.draws
      end
    end

    @@lid : Array(G::Draw3D)? = nil

    # The fare box's hinged lid, built about its hinge along the back edge.
    def self.lid : Array(G::Draw3D)
      @@lid ||= begin
        p = Parts.new
        p.box(v(0, 0.008, -TRAY_SIZE.z / 2), v(TRAY_SIZE.x + 0.01, 0.016, TRAY_SIZE.z + 0.01), WOOD)
        p.box(v(0, 0.02, -TRAY_SIZE.z * 0.8), v(0.08, 0.012, 0.025), GOLDEN, ink: false)
        p.draws
      end
    end

    # Where the hinge of the lid is.
    def self.hinge : V
      v(TRAY.x, TRAY.y + TRAY_SIZE.y + 0.02, TRAY.z + TRAY_SIZE.z / 2)
    end

    # --- The street outside -----------------------------------------------------

    STREET_LENGTH = 32_f32
    @@street : Array(G::Draw3D)? = nil

    # A stretch of street for the panel cameras to see through the windows
    # and the open back: asphalt with lane marks, curbs, pavements and shop
    # fronts. Tiled along Z and scrolled past the jeepney.
    def self.street : Array(G::Draw3D)
      @@street ||= begin
        p = Parts.new
        len = STREET_LENGTH
        p.box(v(0, -0.05, len / 2), v(9, 0.1, len), ASPHALT, ink: false)
        4.times { |i| p.box(v(0, 0.005, i * 8 + 2), v(0.14, 0.01, 3.0), LINE, ink: false) }
        dice = Dice.new(31)
        [-1, 1].each do |side|
          p.box(v(side * 4.7, 0.09, len / 2), v(0.2, 0.18, len), CURB, ink: false)
          p.box(v(side * 5.9, 0.08, len / 2), v(2.2, 0.16, len), PAVEMENT, ink: false)
          z = 0_f32
          while z < len - 1
            width = dice.range(3.2, 5.0)
            width = len - z if z + width > len
            height = dice.range(4.5, 8.5)
            wall = Paint.toon(dice.pick(Street::WALLS), Finish::Plaster, 2)
            trim = Paint.toon(dice.pick(Street::TRIM), Finish::Paint, 2)
            x = side * 8.0
            p.box(v(x, height / 2, z + width / 2), v(2.4, height, width - 0.08), wall)
            # Shopfront: dark opening, a striped awning and upper windows.
            face = side * 6.79
            p.box(v(face, 1.2, z + width / 2), v(0.04, 2.2, width * 0.7), SHADOW, ink: false)
            p.box(v(side * 6.4, 2.6, z + width / 2), v(0.9, 0.08, width * 0.8), dice.chance?(0.5) ? BODY : BODY3,
              rotation: JeepneyModel.roll(side * 0.25))
            p.box(v(face, 3.0, z + width / 2), v(0.04, 0.4, width * 0.6), trim, ink: false)
            (width / 1.4).to_i.times do |k|
              p.box(v(face, 4.0, z + 0.7 + k * 1.4), v(0.05, 0.9, 0.7), GLASS, ink: false)
            end
            z += width
          end
          # Power poles along the curb.
          2.times { |k| p.box(v(side * 5.0, 3.5, 6 + k * 16), v(0.22, 7, 0.22), CURB) }
        end
        p.draws
      end
    end
  end
end
