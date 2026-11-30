module JeepneyJam
  # The gaudy jeepney, built in its local frame: origin on the ground under the
  # body centre, +Z forward, +X to the driver's left, +Y up.
  module JeepneyModel
    # The jeepney's paints, shared with the cabin (cabin.cr).
    module Colors
      CHROME    = Paint.toon(0xdfe4ec, Finish::Chrome, 1)
      STAINLESS = Paint.toon(0xb4bac4, Finish::Metal, 2)
      RUBBER    = Paint.toon(0x2a2626, Finish::Plastic, 3)
      STEEL     = Paint.toon(0x3b3a40, Finish::Metal, 3)
      GLASS     = Paint.toon(0x9ad4e8, Finish::Glass, 1)
      SEAT      = Paint.toon(0x8a1c2b, Finish::Plastic, 3)
      FLOOR     = Paint.toon(0x4a3a2c, Finish::Wood, 4)
      SHADOW    = Paint.toon(0x2b2430, Finish::Plastic, 2)
      BODY      = Paint.toon(0xe3262f, Finish::Paint, 2)
      BODY2     = Paint.toon(0xf7c31f, Finish::Paint, 2)
      BODY3     = Paint.toon(0x1f6fe0, Finish::Paint, 3)
      MINT      = Paint.toon(0x28c48a, Finish::Paint, 2)
      PINK      = Paint.toon(0xff4fa3, Finish::Paint, 2)
      WHITE     = Paint.toon(0xf4efe4, Finish::Paint, 2)
      ORANGE    = Paint.toon(0xff7a1a, Finish::Paint, 2)
      LAMP      = Paint.toon(0xfff6c8, Finish::Glass, 0)
      RED_LAMP  = Paint.toon(0xff2a2a, Finish::Glass, 0)
      AMBER     = Paint.toon(0xffa21a, Finish::Glass, 0)
      BLUE_LAMP = Paint.toon(0x4fc3ff, Finish::Glass, 0)
      RIBBONS   = [0xff2d55, 0xffd60a, 0x30d158, 0x0a84ff, 0xbf5af2, 0xff9f0a].map { |c| Paint.toon(c, Finish::Cloth, 1) }
      CURTAINS  = [0xff4fa3, 0xf4efe4, 0x28c48a, 0xffd60a].map { |c| Paint.toon(c, Finish::Cloth, 2) }
      # Airbrushed mural colours: a Mayon sunset over the sea.
      SKY_TOP    = Paint.toon(0x1c2a78, Finish::Paint, 1)
      SKY_MID    = Paint.toon(0x7b3fe4, Finish::Paint, 1)
      SKY_LOW    = Paint.toon(0xff4f7a, Finish::Paint, 1)
      SKY_GLOW   = Paint.toon(0xff9a2a, Finish::Paint, 1)
      SUN        = Paint.toon(0xffe14a, Finish::Paint, 0)
      VOLCANO    = Paint.toon(0x4a3a7a, Finish::Paint, 1)
      SNOW       = Paint.toon(0xf4efe4, Finish::Paint, 1)
      SEA        = Paint.toon(0x0f6fb8, Finish::Paint, 1)
      PALM       = Paint.toon(0x1f9a4a, Finish::Paint, 1)
      TRUNK      = Paint.toon(0x6a3e1e, Finish::Paint, 1)
      ROPE       = Paint.toon(0xf0c419, Finish::Cloth, 2)
      TARP       = Paint.toon(0x2a6fd6, Finish::Cloth, 3)
      CRATE      = Paint.toon(0xb07a3c, Finish::Wood, 3)
      SACK       = Paint.toon(0xd9b36c, Finish::Cloth, 3)
      CHAIR      = Paint.toon(0x2fb34a, Finish::Plastic, 2)
      INK_BLACK  = Paint.toon(0x111111, Finish::Plastic, 0)
      # Cabin trim for the panel close-ups (cabin.cr).
      VINYL     = Paint.toon(0x9a1830, Finish::Plastic, 2)
      VINYL_DK  = Paint.toon(0x4a0c18, Finish::Plastic, 2)
      WOOD      = Paint.toon(0xb07a3c, Finish::Wood, 2)
      WOOD_DK   = Paint.toon(0x6a3e1e, Finish::Wood, 3)
      BRASS     = Paint.toon(0xe2b23a, Finish::Metal, 1)
      BRASS_DK  = Paint.toon(0xa8781c, Finish::Metal, 1)
      SILVER    = Paint.toon(0xd4d8de, Finish::Metal, 1)
      SILVER_DK = Paint.toon(0x9aa0a8, Finish::Metal, 1)
      GOLDEN    = Paint.toon(0xf2c23a, Finish::Chrome, 1)
      PEARL     = Paint.toon(0xf2ece0, Finish::Plastic, 0)
      PAPER     = Paint.toon(0xf6f1e2, Finish::Paint, 1)
      BILL      = Paint.toon(0xd8504a, Finish::Cloth, 2)
      DOG       = Paint.toon(0xc89a5a, Finish::Plastic, 1)
      ASPHALT   = Paint.toon(0x5d5a5c, Finish::Plaster, 3)
      LINE      = Paint.toon(0xf4efe4, Finish::Paint, 3)
      CURB      = Paint.toon(0xa49d92, Finish::Plaster, 3)
      PAVEMENT  = Paint.toon(0xc9c1b4, Finish::Plaster, 3)
    end

    include Colors

    FRONT_AXLE = 2.7_f32
    REAR_AXLE  = -2.1_f32
    WHEEL_R    = 0.42_f32
    BODY_TOP   = 2.4_f32

    HALF_PI = ::Math::PI.to_f32 / 2

    def self.v(x, y, z)
      JeepneyJam.v(x, y, z)
    end

    # Rotation about +X (tilts a part in the side, Y-Z, plane).
    def self.pitch(angle) : Q
      Q.axis_angle(v(1, 0, 0), angle.to_f32)
    end

    # Rotation about +Z (tilts a part in the front, X-Y, plane).
    def self.roll(angle) : Q
      Q.axis_angle(v(0, 0, 1), angle.to_f32)
    end

    # A cylinder's axis pointed along Z (a lamp or disc facing forward/back).
    def self.facing_z : Q
      pitch(HALF_PI)
    end

    # A cylinder's axis pointed along X (a disc on a side panel).
    def self.facing_x : Q
      roll(HALF_PI)
    end

    # The rigid body shell. Wheels, driver and passengers are separate.
    def self.body : Parts
      p = Parts.new
      # Chassis and running boards.
      p.box(v(0, 0.58, -0.1), v(1.86, 0.32, 6.7), STEEL, collide: true)
      [-1, 1].each do |side|
        # Running boards between the wheels, with ribbed treads and brackets.
        p.box(v(side * 1.06, 0.52, 0.17), v(0.22, 0.06, 3.5), CHROME)
        p.box(v(side * 1.18, 0.5, 0.17), v(0.03, 0.04, 3.4), PINK, ink: false)
        12.times { |i| p.box(v(side * 1.06, 0.556, -1.38 + i * 0.28), v(0.18, 0.014, 0.05), STEEL, ink: false) }
        [-1.3, 0.2, 1.7].each { |z| p.box(v(side * 0.98, 0.45, z), v(0.1, 0.1, 0.06), STEEL, ink: false) }
        # Exhaust pipe and leaf springs visible under the sills.
        p.box(v(side * 0.7, 0.36, REAR_AXLE), v(0.08, 0.06, 1.2), STEEL, ink: false)
        p.box(v(side * 0.7, 0.36, FRONT_AXLE), v(0.08, 0.06, 1.1), STEEL, ink: false)
      end
      p.rod(v(-0.6, 0.38, -2.8), v(-0.6, 0.38, -3.55), 0.08, CHROME)

      hood(p)
      cab(p)
      passenger_body(p)
      roof(p)
      rear(p)
      interior(p)
      p
    end

    # A thin square bar between two points: a cheap stand-in for a rod on small trim.
    private def self.bar(p : Parts, a : V, b : V, width, material) : Nil
      d = b - a
      length = ::Math.sqrt(d.x * d.x + d.y * d.y + d.z * d.z)
      p.box((a + b) * 0.5_f32, v(width, length, width), material, rotation: Parts.align(UP, d), ink: false)
    end

    # A thin decal on a side face at |x| = `face`, `layer` steps further out.
    private def self.decal(p : Parts, side : Int32, face, y, z, h, len, material, layer = 0, rotation : Q = Q.new) : Nil
      x = face.to_f32 + 0.007_f32 + layer * 0.011_f32
      p.box(v(side * x, y, z), v(0.012, h, len), material, rotation: rotation, ink: false)
    end

    # A thin decal on a face pointing along Z (`dir` = +1 front, -1 back).
    private def self.back_decal(p : Parts, dir : Int32, face, x, y, w, h, material, layer = 0, rotation : Q = Q.new) : Nil
      z = face.to_f32 + dir * (0.007_f32 + layer * 0.011_f32)
      p.box(v(x, y, z), v(w, h, 0.012), material, rotation: rotation, ink: false)
    end

    private def self.hood(p : Parts) : Nil
      # Long army-jeep nose, lower and narrower than the body.
      p.box(v(0, 1.02, 2.55), v(1.62, 0.56, 1.75), BODY, collide: true)
      p.box(v(0, 1.32, 2.55), v(1.5, 0.06, 1.7), BODY2)
      # Chrome spine and edge strips along the hood top, with painted flames.
      p.box(v(0, 1.362, 2.55), v(0.1, 0.025, 1.7), CHROME, ink: false)
      [-1, 1].each do |side|
        p.box(v(side * 0.7, 1.358, 2.55), v(0.04, 0.02, 1.68), CHROME, ink: false)
        3.times do |i|
          p.box(v(side * (0.2 + i * 0.14), 1.354, 3.0 - i * 0.12), v(0.07, 0.012, 0.75 - i * 0.15),
            i == 1 ? BODY : ORANGE, rotation: JeepneyJam.yaw(side * (0.12 + i * 0.06)), ink: false)
        end
      end
      face = 0.81_f32
      [-1, 1].each do |side|
        # Stainless skirt with embossed ribs and a rivet line.
        decal(p, side, face, 0.84, 2.55, 0.16, 1.72, STAINLESS)
        [0.8, 0.88].each { |y| decal(p, side, face, y, 2.55, 0.014, 1.7, CHROME, 1) }
        14.times { |i| decal(p, side, face, 1.27, 1.77 + i * 0.12, 0.022, 0.022, CHROME, 1) }
        # Flame tongues licking back from the grille.
        [{1.1, 0.12, 1.5, BODY2}, {1.02, 0.07, 1.25, ORANGE}, {1.18, 0.05, 1.05, WHITE}].each_with_index do |(y, h, len, mat), i|
          decal(p, side, face, y, 3.38 - len / 2, h, len, mat, i % 2, pitch((i - 1) * 0.04))
        end
        # Cooling louvres near the cowl.
        8.times { |i| decal(p, side, face, 1.2, 1.85 + i * 0.07, 0.11, 0.03, CHROME, 2, pitch(0.25)) }
        # Wide flared fenders over the front wheels, chrome edged, with cowl lamps.
        p.box(v(side * 0.92, 0.95, FRONT_AXLE), v(0.32, 0.12, 1.15), BODY3)
        p.box(v(side * 0.92, 0.88, FRONT_AXLE - 0.55), v(0.32, 0.2, 0.1), BODY3)
        p.box(v(side * 1.085, 0.95, FRONT_AXLE), v(0.02, 0.13, 1.16), CHROME, ink: false)
        p.box(v(side * 0.92, 1.012, FRONT_AXLE), v(0.26, 0.012, 1.1), WHITE, ink: false)
        p.cylinder(v(side * 0.93, 1.1, 3.05), v(0.13, 0.24, 0.13), CHROME, rotation: facing_z)
        p.cylinder(v(side * 0.93, 1.1, 3.18), v(0.1, 0.02, 0.1), AMBER, rotation: facing_z, ink: false)
        horse(p, v(side * 0.92, 1.01, 2.55), 0.8_f32)
        # Front mudflaps behind the wheels.
        mudflap(p, side, FRONT_AXLE - 0.58, 0.32)
      end
      # Grille: dark backing, vertical chrome bars, cross bars and a framed badge.
      p.box(v(0, 0.98, 3.44), v(1.4, 0.55, 0.06), SHADOW)
      9.times { |i| p.box(v(-0.6 + i * 0.15, 0.98, 3.48), v(0.05, 0.5, 0.04), CHROME, ink: false) }
      [0.82, 1.12].each { |y| p.box(v(0, y, 3.5), v(1.3, 0.025, 0.02), STAINLESS, ink: false) }
      p.box(v(0, 1.28, 3.47), v(1.48, 0.07, 0.08), CHROME)
      p.box(v(0, 0.7, 3.47), v(1.48, 0.05, 0.08), CHROME, ink: false)
      [-0.72, 0.72].each { |x| p.box(v(x, 0.98, 3.47), v(0.05, 0.6, 0.08), CHROME, ink: false) }
      p.cylinder(v(0, 1.0, 3.52), v(0.18, 0.03, 0.18), CHROME, rotation: facing_z)
      p.cylinder(v(0, 1.0, 3.537), v(0.11, 0.01, 0.11), BODY, rotation: facing_z, ink: false)
      # Bumper with a horn rack and a row of extra lamps.
      p.box(v(0, 0.62, 3.6), v(2.0, 0.16, 0.18), CHROME, collide: true)
      back_decal(p, 1, 3.69, 0, 0.62, 1.96, 0.035, BODY)
      back_decal(p, 1, 3.69, 0, 0.62, 0.36, 0.13, WHITE, 1)
      [-0.12, -0.04, 0.04, 0.12].each { |x| back_decal(p, 1, 3.69, x, 0.62, 0.035, 0.07, INK_BLACK, 2) }
      [-0.92, 0.92].each { |x| p.box(v(x, 0.72, 3.64), v(0.08, 0.34, 0.12), CHROME) }
      [-0.75, -0.45, 0.45, 0.75].each do |x|
        p.cylinder(v(x, 0.82, 3.62), v(0.16, 0.06, 0.16), LAMP, rotation: facing_z)
        p.cylinder(v(x, 0.82, 3.59), v(0.2, 0.06, 0.2), CHROME, rotation: facing_z, ink: false)
      end
      [-0.55, 0.55].each do |x|
        p.cylinder(v(x, 1.02, 3.47), v(0.26, 0.06, 0.26), LAMP, rotation: facing_z)
        p.cylinder(v(x, 1.02, 3.45), v(0.32, 0.05, 0.32), CHROME, rotation: facing_z)
        p.box(v(x, 1.16, 3.5), v(0.3, 0.025, 0.06), CHROME, ink: false)
      end
      # Twin trumpet horns on the bumper.
      [-0.25, 0.25].each do |x|
        p.cylinder(v(x, 0.78, 3.62), v(0.08, 0.35, 0.08), CHROME, rotation: facing_z)
        p.cylinder(v(x, 0.78, 3.8), v(0.15, 0.03, 0.15), CHROME, rotation: facing_z, ink: false)
      end
      # Tubular bull bar with a pair of fog lamps on top.
      [-0.6, 0.6].each do |x|
        p.rod(v(x, 0.7, 3.66), v(x, 1.44, 3.62), 0.055, CHROME)
        p.rod(v(x, 1.44, 3.62), v(x * 0.85, 1.36, 3.3), 0.04, CHROME, ink: false)
      end
      p.rod(v(-0.64, 1.44, 3.62), v(0.64, 1.44, 3.62), 0.055, CHROME)
      p.rod(v(-0.6, 1.2, 3.66), v(0.6, 1.2, 3.66), 0.04, CHROME, ink: false)
      [-0.32, 0.32].each do |x|
        p.cylinder(v(x, 1.55, 3.62), v(0.2, 0.1, 0.2), CHROME, rotation: facing_z)
        p.cylinder(v(x, 1.55, 3.675), v(0.16, 0.02, 0.16), AMBER, rotation: facing_z, ink: false)
        p.box(v(x, 1.48, 3.62), v(0.04, 0.06, 0.04), CHROME, ink: false)
      end
      # The herd of chrome horses charging across the hood, a winged one leading.
      [{0.0, 3.25, 1.35}, {-0.5, 3.15, 1.0}, {0.5, 3.15, 1.0}, {-0.25, 2.85, 1.0}, {0.25, 2.85, 1.0},
       {-0.55, 2.55, 0.9}, {0.55, 2.55, 0.9}, {-0.3, 2.2, 0.85}, {0.3, 2.2, 0.85}].each_with_index do |(x, z, s), i|
        horse(p, v(x, 1.35, z), s.to_f32, wings: i == 0)
      end
      # Whip antennas on the bumper corners, streaming ribbons.
      [-1, 1].each { |side| antenna(p, v(side * 0.97, 0.72, 3.62), v(side * 0.2, 1.9, -1.1), side + 1, 5) }
      # A fan of side mirrors on stalks.
      [-1, 1].each do |side|
        [{1.75, 1.95, 0.0}, {1.95, 1.75, 0.25}, {1.55, 1.6, -0.2}].each do |(z, y, lean)|
          stalk = v(side * 0.95, 1.3, z)
          head = v(side * (1.28 + lean.abs * 0.3), y, z + 0.08)
          turn = JeepneyJam.yaw(-side * 0.3)
          bar(p, stalk, head, 0.03, CHROME)
          p.box(head, v(0.24, 0.17, 0.05), CHROME, rotation: turn)
          p.box(head + turn.rotate(v(0, 0, -0.03)), v(0.2, 0.13, 0.012), GLASS, rotation: turn, ink: false)
        end
      end
    end

    # A whip antenna from `base` along `reach`, hung with `count` ribbons.
    private def self.antenna(p : Parts, base : V, reach : V, colour : Int32, count : Int32) : Nil
      tip = base + reach
      p.box(base, v(0.06, 0.08, 0.06), CHROME, ink: false)
      bar(p, base, tip, 0.025, CHROME)
      p.box(tip, v(0.05, 0.05, 0.05), RED_LAMP, ink: false)
      count.times do |i|
        t = 0.3_f32 + i * (0.65_f32 / count)
        at = base + reach * t
        p.box(at + v(0, -0.05, -0.2), v(0.015, 0.06, 0.4 - i * 0.03), RIBBONS[(i + colour) % RIBBONS.size],
          rotation: pitch(0.25 + i * 0.08), ink: false)
      end
    end

    # A rubber mudflap hanging behind a wheel, with a reflector and lettering-like stripes.
    private def self.mudflap(p : Parts, side : Int32, z, width) : Nil
      x = side * 0.95_f32
      p.box(v(x, 0.5, z), v(width, 0.42, 0.03), RUBBER)
      p.box(v(x, 0.73, z), v(width + 0.02, 0.04, 0.05), CHROME, ink: false)
      f = z.to_f32 - 0.016_f32
      back_decal(p, -1, f, x, 0.62, width - 0.06, 0.05, BODY2)
      back_decal(p, -1, f, x, 0.62, width - 0.12, 0.02, BODY, 1)
      [-0.09, -0.03, 0.03, 0.09].each_with_index do |dx, i|
        back_decal(p, -1, f, x + dx * width / 0.3, 0.5, 0.03, i.even? ? 0.1 : 0.07, WHITE)
      end
      back_decal(p, -1, f, x, 0.46, width - 0.1, 0.02, WHITE)
      p.cylinder(v(x, 0.36, f), v(0.08, 0.012, 0.08), RED_LAMP, rotation: facing_z, ink: false)
    end

    def self.horse(p : Parts, base : V, scale : Float32, wings = false) : Nil
      s = scale * 0.55_f32
      # Plinth, barrel, chest, neck and head.
      p.box(base + v(0, 0.02, 0.02) * s, v(0.1, 0.04, 0.34) * s, CHROME, ink: false)
      p.box(base + v(0, 0.24, 0) * s, v(0.11, 0.12, 0.3) * s, CHROME)
      p.box(base + v(0, 0.28, 0.13) * s, v(0.11, 0.13, 0.1) * s, CHROME, ink: false)
      p.box(base + v(0, 0.39, 0.18) * s, v(0.08, 0.22, 0.09) * s, CHROME, rotation: pitch(-0.6))
      p.box(base + v(0, 0.48, 0.26) * s, v(0.07, 0.08, 0.16) * s, CHROME)
      p.box(base + v(0, 0.45, 0.34) * s, v(0.06, 0.06, 0.06) * s, CHROME, ink: false)
      # Mane, ears and a flowing tail.
      p.box(base + v(0, 0.44, 0.13) * s, v(0.03, 0.2, 0.05) * s, CHROME, rotation: pitch(-0.6), ink: false)
      [-1, 1].each { |side| p.box(base + v(side * 0.025, 0.54, 0.23) * s, v(0.02, 0.06, 0.02) * s, CHROME, ink: false) }
      p.box(base + v(0, 0.24, -0.19) * s, v(0.03, 0.03, 0.18) * s, CHROME, rotation: pitch(0.7), ink: false)
      # Rearing front legs (two segments) and planted hind legs.
      [-1, 1].each do |side|
        p.box(base + v(side * 0.04, 0.27, 0.2) * s, v(0.03, 0.14, 0.03) * s, CHROME, rotation: pitch(-1.1), ink: false)
        p.box(base + v(side * 0.04, 0.22, 0.28) * s, v(0.03, 0.1, 0.03) * s, CHROME, rotation: pitch(0.3), ink: false)
        p.box(base + v(side * 0.04, 0.12, -0.11) * s, v(0.035, 0.2, 0.035) * s, CHROME, rotation: pitch(0.15), ink: false)
      end
      if wings
        [-1, 1].each do |side|
          p.box(base + v(side * 0.12, 0.38, -0.02) * s, v(0.2, 0.02, 0.14) * s, CHROME, rotation: roll(side * 0.6))
          p.box(base + v(side * 0.2, 0.5, -0.06) * s, v(0.14, 0.02, 0.1) * s, CHROME, rotation: roll(side * 0.9), ink: false)
        end
      end
    end

    private def self.cab(p : Parts) : Nil
      # Split windscreen: frame, glass, centre bar and wipers, under a painted visor.
      p.box(v(0, 1.82, 1.62), v(1.9, 0.9, 0.05), GLASS, ink: false)
      [-0.97, 0.97].each { |x| p.box(v(x, 1.82, 1.62), v(0.07, 1.0, 0.09), CHROME) }
      p.box(v(0, 2.32, 1.62), v(2.0, 0.08, 0.1), CHROME)
      p.box(v(0, 1.36, 1.62), v(2.0, 0.08, 0.1), CHROME)
      p.box(v(0, 1.82, 1.65), v(0.05, 0.9, 0.04), CHROME, ink: false)
      [-0.5, 0.45].each do |x|
        bar(p, v(x, 1.42, 1.655), v(x - 0.25, 1.85, 1.655), 0.02, STEEL)
        p.box(v(x - 0.12, 1.635, 1.662), v(0.02, 0.4, 0.01), RUBBER, rotation: roll(0.53), ink: false)
      end
      p.box(v(0, 2.42, 1.78), v(2.06, 0.12, 0.38), BODY3)
      p.box(v(0, 2.42, 1.975), v(2.08, 0.04, 0.02), CHROME, ink: false)
      p.box(v(0, 2.46, 1.975), v(1.6, 0.02, 0.01), BODY2, ink: false)
      # Tasselled fringe hanging off the visor.
      24.times do |i|
        x = -0.98 + i * (1.96 / 23)
        p.box(v(x, 2.31, 1.95), v(0.03, 0.09 + (i % 3) * 0.02, 0.012), RIBBONS[i % RIBBONS.size], ink: false)
      end
      # Dashboard and altar: a Santo Nino, flowers, fare box and a rosary.
      p.box(v(0, 1.4, 1.42), v(1.8, 0.16, 0.3), SHADOW, ink: false)
      p.box(v(0, 1.49, 1.42), v(1.8, 0.02, 0.3), PINK, ink: false)
      p.box(v(-0.5, 1.56, 1.45), v(0.16, 0.18, 0.1), BODY2)
      p.box(v(-0.5, 1.6, 1.45), v(0.2, 0.05, 0.12), BODY, ink: false)
      p.sphere(v(-0.5, 1.7, 1.45), v(0.09, 0.09, 0.09), WHITE, ink: false)
      p.box(v(-0.5, 1.77, 1.45), v(0.06, 0.04, 0.06), BODY2, ink: false)
      [-0.72, -0.28].each_with_index do |x, i|
        bar(p, v(x, 1.5, 1.45), v(x, 1.68, 1.45), 0.015, PALM)
        p.box(v(x, 1.7, 1.45), v(0.06, 0.06, 0.06), CURTAINS[i * 3 % CURTAINS.size], ink: false)
      end
      p.box(v(0.45, 1.53, 1.48), v(0.12, 0.12, 0.12), PINK, rotation: JeepneyJam.yaw(0.5))
      p.box(v(0.05, 1.56, 1.4), v(0.14, 0.14, 0.12), CHROME, ink: false)
      # Rear-view mirror with a hanging rosary.
      p.box(v(0, 2.2, 1.55), v(0.36, 0.08, 0.03), SHADOW, ink: false)
      bar(p, v(0, 2.16, 1.54), v(0.03, 1.98, 1.54), 0.012, WHITE)
      p.box(v(0.03, 1.95, 1.54), v(0.04, 0.06, 0.012), BODY2, ink: false)
      # Left-hand drive: the driver sits on the +X side (the wheel is in cabin.cr).
      bar(p, v(0.12, 0.82, 1.15), v(0.16, 1.15, 1.08), 0.025, CHROME)
      p.box(v(0.16, 1.17, 1.08), v(0.06, 0.06, 0.06), BODY, ink: false)
      # Side cab doorways are open; the cab sides are short panels.
      [-1, 1].each do |side|
        p.box(v(side * 1.0, 1.08, 1.2), v(0.06, 0.62, 0.8), BODY)
        bar(p, v(side * 1.08, 1.0, 1.62), v(side * 1.08, 1.9, 1.62), 0.035, CHROME)
      end
    end

    private def self.passenger_body(p : Parts) : Nil
      length = 5.0_f32
      center_z = -0.9_f32
      front = center_z + length / 2
      back = center_z - length / 2
      face = 1.07_f32
      [-1, 1].each do |side|
        x = side * 1.03_f32
        p.box(v(x, 1.08, center_z), v(0.08, 0.66, length), BODY, collide: true)
        side_mural(p, side, face, back + 0.06_f32, front - 0.06_f32)
        # Chrome side trim and the open window band with posts.
        p.box(v(x + side * 0.03, 1.43, center_z), v(0.08, 0.06, length), CHROME)
        p.box(v(x, 2.2, center_z), v(0.08, 0.22, length), BODY2)
        decal(p, side, face, 2.12, center_z, 0.03, length - 0.04, BODY)
        decal(p, side, face, 2.29, center_z, 0.02, length - 0.04, BODY3)
        # A chain of painted diamonds along the upper band.
        18.times do |i|
          z = back + 0.2 + i * (length - 0.4) / 17
          decal(p, side, face, 2.205, z, 0.1, 0.1, i.even? ? PINK : MINT, 1, pitch(::Math::PI / 4))
          decal(p, side, face, 2.205, z, 0.04, 0.04, WHITE, 2, pitch(::Math::PI / 4))
        end
        posts = 9
        posts.times do |i|
          z = back + 0.15 + i * (length - 0.3) / (posts - 1)
          p.box(v(x, 1.8, z), v(0.07, 0.62, 0.06), CHROME)
          # Curtains tied back to each post with a gold tie.
          unless i == posts - 1
            curtain = CURTAINS[i % CURTAINS.size]
            p.box(v(side * 1.0, 1.82, z + 0.09), v(0.04, 0.46, 0.1), curtain, ink: false)
            p.box(v(side * 1.005, 1.78, z + 0.09), v(0.045, 0.03, 0.11), ROPE, ink: false)
          end
        end
        # Frilled valances with tassels across the top of each window.
        (posts - 1).times do |i|
          z0 = back + 0.15 + i * (length - 0.3) / (posts - 1)
          span = (length - 0.3) / (posts - 1)
          mid = z0 + span / 2
          p.box(v(side * 0.995, 2.0, mid), v(0.03, 0.1, span - 0.06), CURTAINS[(i + 1) % CURTAINS.size], ink: false)
          p.box(v(side * 1.0, 1.95, mid), v(0.032, 0.015, span - 0.06), WHITE, ink: false)
          5.times do |t|
            p.box(v(side * 1.0, 1.91, z0 + 0.12 + t * (span - 0.18) / 4), v(0.02, 0.06, 0.02), RIBBONS[(i + t) % RIBBONS.size], ink: false)
          end
        end
        # Rolled-up rain tarp above the windows, strapped every metre.
        p.cylinder(v(x + side * 0.06, 2.06, center_z), v(0.12, length - 0.3, 0.12), ORANGE, rotation: pitch(HALF_PI))
        5.times { |i| p.box(v(x + side * 0.06, 2.06, back + 0.5 + i), v(0.13, 0.13, 0.04), STEEL, ink: false) }
        # Rear fender with a chrome wheel arch, and the mudflaps.
        p.box(v(side * 0.98, 0.95, REAR_AXLE), v(0.3, 0.12, 1.1), BODY3)
        p.box(v(side * 1.135, 0.95, REAR_AXLE), v(0.02, 0.13, 1.1), CHROME, ink: false)
        mudflap(p, side, REAR_AXLE - 0.62, 0.3)
      end
      # Floor with rubber matting strips.
      p.box(v(0, 0.78, center_z), v(1.98, 0.08, length), FLOOR, ink: false)
      9.times { |i| p.box(v(0, 0.825, back + 0.3 + i * 0.55), v(0.9, 0.01, 0.2), RUBBER, ink: false) }
    end

    # The airbrushed side mural over a stainless skirt: a Mayon sunset with palms,
    # framed by rivet lines and chrome pinstripes.
    private def self.side_mural(p : Parts, side : Int32, face : Float32, z0 : Float32, z1 : Float32) : Nil
      len = z1 - z0
      mid = (z0 + z1) / 2
      # Stainless skirt with embossed ribs, then a rivet line.
      decal(p, side, face, 0.835, mid, 0.17, len, STAINLESS)
      [0.79, 0.86].each { |y| decal(p, side, face, y, mid, 0.016, len, CHROME, 1) }
      24.times { |i| decal(p, side, face, 0.94, z0 + 0.1 + i * (len - 0.2) / 23, 0.024, 0.024, CHROME, 1) }
      # Sky bands from glow to night.
      decal(p, side, face, 1.0, mid, 0.09, len, SKY_GLOW)
      decal(p, side, face, 1.08, mid, 0.08, len, SKY_LOW)
      decal(p, side, face, 1.17, mid, 0.1, len, SKY_MID)
      decal(p, side, face, 1.28, mid, 0.13, len, SKY_TOP)
      # The sun behind the volcano and stars in the dark band.
      p.cylinder(v(side * (face + 0.018), 1.1, mid + 0.55), v(0.3, 0.012, 0.3), SUN, rotation: facing_x, ink: false)
      7.times do |i|
        decal(p, side, face, 1.27 + (i % 2) * 0.05, z0 + 0.4 + i * (len - 0.8) / 6, 0.025, 0.025, SUN, 1, pitch(::Math::PI / 4))
      end
      # Mayon: a broad cone with a snowy cap, and two lesser hills.
      mountain(p, side, face, mid - 0.1, 0.96, 0.33, 0.75, VOLCANO, 2)
      mountain(p, side, face, mid - 0.1, 0.96 + 0.33 * 0.7, 0.33 * 0.3, 0.75 * 0.3, SNOW, 3)
      mountain(p, side, face, mid - 1.0, 0.96, 0.16, 0.6, PALM, 3)
      mountain(p, side, face, mid + 1.1, 0.96, 0.13, 0.5, PALM, 3)
      # The sea along the bottom with white wave flecks.
      decal(p, side, face, 0.985, mid, 0.06, len, SEA, 4)
      10.times { |i| decal(p, side, face, 0.99, z0 + 0.25 + i * (len - 0.5) / 9, 0.016, 0.12, WHITE, 5, pitch(0.25)) }
      # Palm trees at either end of the scene.
      [z0 + 0.45_f32, z1 - 0.55_f32].each_with_index do |pz, k|
        lean = k == 0 ? 0.2_f32 : -0.2_f32
        decal(p, side, face, 1.13, pz, 0.32, 0.035, TRUNK, 4, pitch(lean))
        top = v(0, 1.29, pz - lean * 0.16)
        5.times do |f|
          a = -1.1_f32 + f * 0.55_f32
          decal(p, side, face, top.y - ::Math.cos(a).abs * 0.02, top.z + ::Math.sin(a) * 0.08, 0.035, 0.18, PALM, 5, pitch(a))
        end
      end
      # Chrome swoosh pinstripes framing the mural.
      decal(p, side, face, 1.355, mid, 0.022, len, MINT, 1)
      decal(p, side, face, 1.385, mid, 0.012, len, CHROME, 1)
      [z0 + 0.06_f32, z1 - 0.06_f32].each { |z| decal(p, side, face, 1.15, z, 0.42, 0.04, CHROME, 1) }
      # Chrome arch over the rear wheel.
      5.times do |i|
        a = (i - 2) * 0.42_f32
        r = 0.53_f32
        decal(p, side, face, WHEEL_R + ::Math.cos(a) * r, REAR_AXLE + ::Math.sin(a) * r, 0.035, 0.24, CHROME, 6, pitch(a))
      end
    end

    # A painted triangular peak on a side panel, built from two wedges.
    private def self.mountain(p : Parts, side : Int32, face, z, base, height, half, material, layer) : Nil
      x = side * (face.to_f32 + 0.007_f32 + layer * 0.011_f32)
      y = base + height / 2
      p.wedge(v(x, y, z + half / 2), v(0.012, height, half), material, ink: false)
      p.wedge(v(x, y, z - half / 2), v(0.012, height, half), material, rotation: JeepneyJam.yaw(::Math::PI), ink: false)
    end

    private def self.roof(p : Parts) : Nil
      top = BODY_TOP + 0.13_f32
      p.box(v(0, BODY_TOP + 0.04, -0.8), v(2.2, 0.1, 5.4), WHITE, collide: true)
      p.box(v(0, BODY_TOP + 0.11, -0.8), v(2.05, 0.04, 5.2), BODY3, ink: false)
      # Painted roof stripes and a chrome drip rail hung with marker lamps.
      p.box(v(0, top + 0.005, -0.8), v(0.5, 0.01, 5.1), BODY, ink: false)
      [-0.32, 0.32].each { |x| p.box(v(x, top + 0.005, -0.8), v(0.06, 0.01, 5.1), BODY2, ink: false) }
      [-1, 1].each do |side|
        p.box(v(side * 1.108, BODY_TOP + 0.04, -0.8), v(0.016, 0.06, 5.4), CHROME, ink: false)
        13.times do |i|
          mat = {LAMP, AMBER, RED_LAMP, BLUE_LAMP}[i % 4]
          p.box(v(side * 1.12, BODY_TOP + 0.04, -3.3 + i * 0.4), v(0.03, 0.05, 0.08), mat, ink: false)
        end
      end
      # Roof rack: perimeter rails on posts, cross bars and a top fence.
      [-1, 1].each do |side|
        p.box(v(side * 1.0, BODY_TOP + 0.24, -0.9), v(0.05, 0.05, 4.8), CHROME)
        p.box(v(side * 1.0, BODY_TOP + 0.42, -1.3), v(0.04, 0.04, 3.8), CHROME, ink: false)
        7.times do |i|
          z = -3.25 + i * 0.75
          p.box(v(side * 1.0, BODY_TOP + 0.18, z), v(0.04, 0.12, 0.04), CHROME, ink: false)
          p.box(v(side * 1.0, BODY_TOP + 0.33, z), v(0.03, 0.18, 0.03), CHROME, ink: false) if z < 0.7
        end
      end
      5.times { |i| p.box(v(0, BODY_TOP + 0.24, -3.1 + i * 1.1), v(2.0, 0.04, 0.05), CHROME, ink: false) }
      [-3.3, 1.45].each { |z| p.box(v(0, BODY_TOP + 0.24, z), v(2.05, 0.05, 0.05), CHROME) }
      cargo(p)
      # Route signboard across the front of the roof, chrome framed and lit.
      p.box(v(0, BODY_TOP + 0.36, 1.55), v(1.9, 0.42, 0.08), WHITE)
      p.box(v(0, BODY_TOP + 0.36, 1.6), v(1.7, 0.3, 0.02), INK_BLACK, ink: false)
      [0.165, 0.555].each { |dy| p.box(v(0, BODY_TOP + dy, 1.6), v(1.88, 0.025, 0.02), CHROME, ink: false) }
      [-0.93, 0.93].each { |x| p.box(v(x, BODY_TOP + 0.36, 1.6), v(0.03, 0.42, 0.02), CHROME, ink: false) }
      p.box(v(0, BODY_TOP + 0.36, 1.503), v(1.7, 0.3, 0.012), BODY, ink: false)
      p.box(v(0, BODY_TOP + 0.36, 1.492), v(1.4, 0.06, 0.012), BODY2, ink: false)
      7.times { |i| p.box(v(-0.84 + i * 0.28, BODY_TOP + 0.6, 1.55), v(0.06, 0.05, 0.06), i.even? ? AMBER : LAMP, ink: false) }
      [-1, 1].each { |side| horse(p, v(side * 0.8, BODY_TOP + 0.57, 1.55), 0.9_f32) }
      # Whip antennas at the roof corners with plastic streamers.
      [-1, 1].each do |side|
        antenna(p, v(side * 1.02, BODY_TOP + 0.1, 1.4), v(side * 0.15, 1.5, -0.7), side + 1, 4)
        antenna(p, v(side * 1.02, BODY_TOP + 0.1, -3.3), v(side * 0.1, 1.0, -0.6), side + 4, 3)
      end
      # Roof lamps.
      [-0.7, -0.35, 0.0, 0.35, 0.7].each do |x|
        p.box(v(x, BODY_TOP + 0.11, 1.75), v(0.14, 0.04, 0.14), CHROME, ink: false)
        p.cylinder(v(x, BODY_TOP + 0.16, 1.75), v(0.12, 0.08, 0.12), x.abs > 0.5 ? RED_LAMP : LAMP)
        p.box(v(x, BODY_TOP + 0.21, 1.75), v(0.07, 0.03, 0.07), x.abs > 0.5 ? RED_LAMP : LAMP, ink: false)
      end
    end

    # Cargo lashed on the rack: spare tyre, crate, sacks, a tarp bundle, a rolled
    # mattress, a basket and a plastic chair, all roped down.
    private def self.cargo(p : Parts) : Nil
      base = BODY_TOP + 0.26_f32
      # Spare tyre lying flat at the back.
      p.cylinder(v(0.42, base + 0.11, -2.92), v(0.76, 0.22, 0.76), RUBBER)
      p.cylinder(v(0.42, base + 0.11, -2.92), v(0.44, 0.23, 0.44), CHROME, ink: false)
      p.cylinder(v(0.42, base + 0.12, -2.92), v(0.2, 0.24, 0.2), STEEL, ink: false)
      # Slatted wooden crate.
      p.box(v(-0.45, base + 0.21, -2.9), v(0.6, 0.42, 0.6), CRATE)
      [-1, 1].each do |s|
        p.box(v(-0.45 + s * 0.305, base + 0.21, -2.9), v(0.012, 0.06, 0.6), FLOOR, ink: false)
        p.box(v(-0.45, base + 0.21, -2.9 + s * 0.305), v(0.6, 0.06, 0.012), FLOOR, ink: false)
      end
      # Rice sacks and a blue plastic tub.
      p.box(v(0.4, base + 0.18, -2.15), v(0.7, 0.36, 0.6), SACK)
      p.box(v(0.4, base + 0.37, -2.15), v(0.5, 0.04, 0.4), SACK, ink: false)
      p.box(v(0.4, base + 0.18, -1.84), v(0.3, 0.12, 0.01), BODY, ink: false)
      p.box(v(-0.38, base + 0.15, -2.25), v(0.6, 0.3, 0.5), Paint.toon(0x3b78c4, Finish::Plastic, 3))
      p.box(v(-0.38, base + 0.31, -2.25), v(0.64, 0.03, 0.54), Paint.toon(0x3b78c4, Finish::Plastic, 3), ink: false)
      # Tarp-wrapped bundle with rope ties.
      p.box(v(0, base + 0.22, -1.4), v(1.3, 0.44, 0.7), TARP)
      p.box(v(0, base + 0.45, -1.4), v(1.1, 0.04, 0.5), TARP, ink: false)
      [-1.6, -1.2].each { |z| rope(p, z, base + 0.47_f32, 0.66_f32) }
      # Rolled mattress.
      p.cylinder(v(-0.1, base + 0.2, -0.85), v(0.4, 1.6, 0.4), Paint.toon(0xe8708a, Finish::Cloth, 3), rotation: roll(HALF_PI))
      [-0.6, 0.4].each { |x| p.cylinder(v(x, base + 0.2, -0.85), v(0.06, 0.42, 0.42), ROPE, rotation: roll(HALF_PI), ink: false) }
      rope(p, -0.85, base + 0.41_f32, 0.8_f32)
      # A woven basket of produce.
      p.cylinder(v(-0.5, base + 0.17, -0.15), v(0.42, 0.34, 0.42), CRATE)
      p.cylinder(v(-0.5, base + 0.32, -0.15), v(0.45, 0.05, 0.45), FLOOR, ink: false)
      3.times { |i| p.box(v(-0.58 + i * 0.08, base + 0.36, -0.15 + (i - 1) * 0.06), v(0.1, 0.08, 0.1), i == 1 ? ORANGE : PALM, ink: false) }
      # A monobloc chair.
      p.box(v(0.5, base + 0.24, -0.1), v(0.45, 0.06, 0.45), CHAIR)
      p.box(v(0.5, base + 0.49, -0.3), v(0.45, 0.5, 0.05), CHAIR)
      [-1, 1].each do |sx|
        bar(p, v(0.5 + sx * 0.18, base + 0.21, 0.08), v(0.5 + sx * 0.2, base, 0.12), 0.04, CHAIR)
      end
      # A strapped duffel at the front.
      p.box(v(0, base + 0.12, 0.7), v(1.4, 0.24, 0.5), Paint.toon(0x7a3fa0, Finish::Cloth, 3))
      rope(p, 0.7, base + 0.25_f32, 0.72_f32)
    end

    # A rope thrown over a load: up from each side rail and across the top.
    private def self.rope(p : Parts, z, height : Float32, half : Float32) : Nil
      rail = BODY_TOP + 0.24_f32
      bar(p, v(-1.0, rail, z), v(-half, height, z), 0.025, ROPE)
      bar(p, v(-half, height, z), v(half, height, z), 0.025, ROPE)
      bar(p, v(half, height, z), v(1.0, rail, z), 0.025, ROPE)
    end

    private def self.rear(p : Parts) : Nil
      z = -3.42_f32
      face = z - 0.04_f32
      # Rear corner panels either side of the open entrance.
      [-1, 1].each do |side|
        cx = side * 0.82_f32
        p.box(v(cx, 1.5, z), v(0.46, 1.9, 0.08), BODY, collide: true)
        # Stainless lower panel with embossed ribs.
        back_decal(p, -1, face, cx, 0.8, 0.44, 0.46, STAINLESS)
        [0.66, 0.76, 0.86, 0.96].each { |y| back_decal(p, -1, face, cx, y, 0.42, 0.014, CHROME, 1) }
        back_decal(p, -1, face, cx, 1.05, 0.44, 0.05, BODY2)
        # Tail light cluster: red, amber, red in a chrome bezel.
        tx = side * 0.93_f32
        back_decal(p, -1, face, tx, 1.33, 0.17, 0.48, CHROME, 1)
        [{1.5, RED_LAMP}, {1.33, AMBER}, {1.16, RED_LAMP}].each do |(y, lamp)|
          p.cylinder(v(tx, y, face - 0.03), v(0.13, 0.04, 0.13), lamp, rotation: facing_z)
        end
        # Painted panel: a diamond on a blue field with pinstripes.
        px = side * 0.75_f32
        back_decal(p, -1, face, px, 1.65, 0.24, 0.6, BODY3)
        back_decal(p, -1, face, px, 1.65, 0.16, 0.16, PINK, 1, roll(::Math::PI / 4))
        back_decal(p, -1, face, px, 1.65, 0.07, 0.07, SUN, 2, roll(::Math::PI / 4))
        [1.42, 1.88].each { |y| back_decal(p, -1, face, px, y, 0.22, 0.02, WHITE, 1) }
        back_decal(p, -1, face, cx, 2.08, 0.44, 0.05, BODY2)
        6.times { |i| back_decal(p, -1, face, cx - 0.19 + i * 0.076, 2.0, 0.025, 0.025, CHROME, 1) }
        # Grab bars on standoffs.
        p.rod(v(side * 0.56, 0.9, z - 0.1), v(side * 0.56, 2.2, z - 0.1), 0.05, CHROME)
        [0.95, 2.15].each { |y| p.box(v(side * 0.56, y, z - 0.07), v(0.04, 0.04, 0.06), CHROME, ink: false) }
        # Rear bumper ends and the mudflap rail.
        p.box(v(side * 0.8, 0.6, z - 0.1), v(0.5, 0.12, 0.12), CHROME)
        p.box(v(side * 1.0, 0.6, z - 0.12), v(0.08, 0.2, 0.12), CHROME, ink: false)
      end
      # Ladder up to the roof rack on the -X side.
      [-0.64, -1.0].each { |x| p.rod(v(x, 1.6, z - 0.12), v(x, BODY_TOP + 0.3, z - 0.12), 0.035, CHROME) }
      6.times { |i| bar(p, v(-0.64, 1.7 + i * 0.19, z - 0.12), v(-1.0, 1.7 + i * 0.19, z - 0.12), 0.025, CHROME) }
      # Header board for the nickname, chrome framed.
      p.box(v(0, 2.3, z), v(1.2, 0.2, 0.08), BODY2)
      [2.415, 2.185].each { |y| p.box(v(0, y, face - 0.01), v(1.24, 0.025, 0.02), CHROME, ink: false) }
      p.rod(v(-0.5, 2.1, z - 0.06), v(0.5, 2.1, z - 0.06), 0.035, CHROME)
      # The step with a tread plate, and a lower hanging step.
      p.box(v(0, 0.55, z - 0.25), v(1.1, 0.06, 0.4), CHROME, collide: true)
      5.times { |i| p.box(v(0, 0.585, z - 0.09 - i * 0.08), v(1.0, 0.012, 0.025), STEEL, ink: false) }
      p.box(v(0, 0.36, z - 0.3), v(0.8, 0.05, 0.24), CHROME)
      [-0.36, 0.36].each { |x| bar(p, v(x, 0.53, z - 0.3), v(x, 0.36, z - 0.3), 0.03, STEEL) }
    end

    # Benches, rails, ceiling and the front bench (cabin.cr).
    private def self.interior(p : Parts) : Nil
      Cabin.fixtures(p)
    end

    # One wheel in its own frame, centred on the axle. Symmetric across X so the
    # same mesh serves both sides.
    def self.wheel : Parts
      p = Parts.new
      side = facing_x
      p.cylinder(v(0, 0, 0), v(WHEEL_R * 2, 0.3, WHEEL_R * 2), RUBBER, rotation: side)
      # Chunky tread blocks around the rim.
      14.times do |i|
        a = i * 2 * ::Math::PI.to_f32 / 14
        p.box(v(0, ::Math.cos(a) * (WHEEL_R - 0.005), ::Math.sin(a) * (WHEEL_R - 0.005)), v(0.26, 0.05, 0.1), RUBBER, rotation: pitch(a))
      end
      # Chrome rim, painted hub and a chrome cap.
      p.cylinder(v(0, 0, 0), v(0.56, 0.31, 0.56), CHROME, rotation: side)
      p.cylinder(v(0, 0, 0), v(0.42, 0.316, 0.42), BODY, rotation: side, ink: false)
      p.cylinder(v(0, 0, 0), v(0.24, 0.36, 0.24), CHROME, rotation: side, ink: false)
      p.cylinder(v(0, 0, 0), v(0.1, 0.4, 0.1), CHROME, rotation: side, ink: false)
      [-1, 1].each do |s|
        # Lug nuts and rim slots.
        6.times do |i|
          a = i * ::Math::PI.to_f32 / 3
          p.box(v(s * 0.185, ::Math.cos(a) * 0.15, ::Math.sin(a) * 0.15), v(0.025, 0.035, 0.035), CHROME, ink: false)
          b = a + ::Math::PI.to_f32 / 6
          p.box(v(s * 0.16, ::Math.cos(b) * 0.245, ::Math.sin(b) * 0.245), v(0.01, 0.05, 0.03), SHADOW, rotation: pitch(b), ink: false)
        end
        # A three-eared spinner.
        3.times do |i|
          a = i * 2 * ::Math::PI.to_f32 / 3
          p.box(v(s * 0.2, ::Math.cos(a) * 0.08, ::Math.sin(a) * 0.08), v(0.02, 0.1, 0.03), CHROME, rotation: pitch(a), ink: false)
        end
      end
      p.box(v(0, 0, 0), v(0.33, 0.1, 0.1), STEEL, ink: false)
      p
    end

    def self.wheel_positions : Array(V)
      [v(0.95, WHEEL_R, FRONT_AXLE), v(-0.95, WHEEL_R, FRONT_AXLE), v(0.95, WHEEL_R, REAR_AXLE), v(-0.95, WHEEL_R, REAR_AXLE)]
    end
  end
end

# The cabin builds on the jeepney's paints, so it loads after them.
require "./cabin"
