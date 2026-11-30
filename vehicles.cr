require "./kit"
require "./parts"
require "./actors"
require "./designs"

module JeepneyJam
  # Procedural traffic: underbones, trikes, scooters, e-trikes and pedicabs,
  # each built as a breakable blueprint in its local frame (+Z forward, +X to
  # the vehicle's left, +Y up, origin on the ground at the vehicle centre).
  # Riders are not modelled; designs return seats for person actors instead.
  module Vehicles
    HALF_PI = (::Math::PI / 2).to_f32
    PI      = ::Math::PI.to_f32
    # Cylinder axis turned onto X (wheels, grips) or Z (lamps, mufflers).
    ACROSS = Q.axis_angle(JeepneyJam.v(0, 0, 1), HALF_PI)
    ALONG  = Q.axis_angle(JeepneyJam.v(1, 0, 0), HALF_PI)
    AXLE   = JeepneyJam.v(1, 0, 0)

    RUBBER   = Paint.toon(0x2a2626, Finish::Plastic, 3)
    STEEL    = Paint.toon(0x3b3a40, Finish::Metal, 3)
    RUST     = Paint.toon(0x8a4a22, Finish::Metal, 4)
    CHROME   = Paint.toon(0xdfe4ec, Finish::Chrome, 1)
    DARK     = Paint.toon(0x2b2430, Finish::Plastic, 2)
    GLASS    = Paint.toon(0x9ad4e8, Finish::Glass, 1)
    CURTAIN  = Paint.toon(0xd4ecf2, Finish::Glass, 2)
    LAMP     = Paint.toon(0xfff6c8, Finish::Glass, 0)
    RED_LAMP = Paint.toon(0xff2a2a, Finish::Glass, 0)
    AMBER    = Paint.toon(0xffa51f, Finish::Glass, 0)
    TAPE     = Paint.toon(0xb9b6ad, Finish::Plastic, 3)
    PLATE    = Paint.toon(0xf4efe4, Finish::Paint, 3)
    WHITE    = Paint.toon(0xf4efe4, Finish::Paint, 2)
    WOOD     = Paint.toon(0xc08a50, Finish::Wood, 3)
    WOOD_DK  = Paint.toon(0x6e4b2a, Finish::Wood, 4)
    SACK     = Paint.toon(0xd9b36c, Finish::Cloth, 3)
    SACK2    = Paint.toon(0xe8e0c8, Finish::Cloth, 3)
    ROPE     = Paint.toon(0xff7a1a, Finish::Cloth, 2)
    FEATHER  = Paint.toon(0xf4efe4, Finish::Cloth, 2)
    FEATHER2 = Paint.toon(0xb5642a, Finish::Cloth, 2)
    COMB     = Paint.toon(0xe3262f, Finish::Plastic, 1)
    JUG      = Paint.toon(0x2f8fe8, Finish::Glass, 2)
    CAP      = Paint.toon(0xf4efe4, Finish::Plastic, 2)
    INK_BLACK = Paint.toon(0x151215, Finish::Plastic, 1)
    TREAD     = Paint.toon(0x3d3838, Finish::Plastic, 3)
    RECESS    = Paint.toon(0x1e1b20, Finish::Metal, 2)
    FIN       = Paint.toon(0x77777e, Finish::Metal, 3)
    SPOKE     = Paint.toon(0xc8c8cc, Finish::Metal, 2)
    REFLECTOR = Paint.toon(0xff5a1f, Finish::Glass, 0)
    BOLT      = Paint.toon(0xa8a8ae, Finish::Metal, 2)

    BODIES  = [0xe3262f, 0x1f6fe0, 0xf7c31f, 0x28c48a, 0xff4fa3, 0xff7a1a, 0x7b3fe4, 0x1b1b22, 0xf4efe4, 0x18a8c8]
    ACCENTS = [0xffd60a, 0xf4efe4, 0xff2d55, 0x30d158, 0x0a84ff, 0xbf5af2, 0xff9f0a]
    PATCHES = [0x8f8f86, 0x5c7a3a, 0x9a2a1e, 0x2b4f9a, 0xd8d2bf]
    VINYLS  = [0x1d1a1c, 0x8a1c2b, 0x2b3f8a, 0x5a3a22]
    CARGO   = [0xd9b36c, 0x3b78c4, 0xe8708a, 0x2fb34a, 0xe3262f, 0xf7c31f, 0xb48cde]

    MOTORBIKE_VARIANTS = [:plain, :chickens, :family, :delivery, :habal]
    TRICYCLE_VARIANTS  = [:plain, :cargo, :roof_riders, :school_run]
    SCOOTER_VARIANTS   = [:plain, :umbrella, :shopping]
    ETRIKE_VARIANTS    = [:passengers, :jugs]
    PEDICAB_VARIANTS   = [:plain, :laden, :sleeper]

    # Underbone dimensions shared by the motorbike and the trike's bike half.
    BIKE_R     = 0.3_f32
    BIKE_FRONT = 0.64_f32
    BIKE_REAR  = -0.62_f32

    # A vehicle's paint scheme. `panel` is a mismatched replacement panel or the body colour.
    record Livery, body : G::Material3D, alt : G::Material3D, accent : G::Material3D, accent2 : G::Material3D,
      panel : G::Material3D, vinyl : G::Material3D, wear : Int32

    # Builds pieces in vehicle coordinates and stores them relative to their own origins.
    class Rig
      getter blueprint = Blueprint.new
      @origins = [] of V

      def piece(name : Symbol, origin : V, *, parent : Int32? = nil, attach : Attach = Attach::Loose,
                axis : V = AXLE, density = 1.0, &) : Int32
        local = Parts.new
        yield local
        parts = Parts.new
        parts.concat(local, M::Transform3D.new(V.new - origin).matrix)
        offset = parent ? origin - @origins[parent] : origin
        @origins << origin
        @blueprint.add(name, parts, offset, parent: parent, attach: attach, axis: axis, density: density)
      end
    end

    def self.v(x, y, z) : V
      JeepneyJam.v(x, y, z)
    end

    def self.tilt(angle) : Q
      Q.axis_angle(v(1, 0, 0), angle.to_f32)
    end

    def self.roll(angle) : Q
      Q.axis_angle(v(0, 0, 1), angle.to_f32)
    end

    # Any traffic vehicle, motorbikes and trikes most often.
    def self.random(dice : Dice) : VehicleDesign
      case weighted(dice, [{:motorbike, 34}, {:tricycle, 30}, {:scooter, 16}, {:etrike, 10}, {:pedicab, 10}])
      when :motorbike then motorbike(dice)
      when :tricycle  then tricycle(dice)
      when :scooter   then scooter(dice)
      when :etrike    then etrike(dice)
      else                 pedicab(dice)
      end
    end

    def self.weighted(dice : Dice, table : Array(Tuple(Symbol, Int32))) : Symbol
      roll = dice.int(table.sum(&.[1]))
      table.each do |(name, weight)|
        return name if roll < weight
        roll -= weight
      end
      table.last[0]
    end

    def self.livery(dice : Dice, bodies = BODIES) : Livery
      wear = 2 + dice.int(3)
      body = dice.pick(bodies)
      alt = dice.pick(bodies)
      alt = bodies[(bodies.index(body).not_nil! + 3) % bodies.size] if alt == body
      accent = dice.pick(ACCENTS)
      accent = 0xffd60a if accent == body
      accent2 = dice.pick(ACCENTS)
      panel = dice.chance?(0.35) ? Paint.toon(dice.pick(PATCHES), Finish::Paint, 4) : Paint.toon(body, Finish::Paint, wear)
      Livery.new(Paint.toon(body, Finish::Paint, wear), Paint.toon(alt, Finish::Paint, wear),
        Paint.toon(accent, Finish::Paint, {wear - 1, 1}.max), Paint.toon(accent2, Finish::Paint, {wear - 1, 1}.max),
        panel, Paint.toon(dice.pick(VINYLS), Finish::Plastic, 3), wear)
    end

    # ---------------------------------------------------------------- shared bits

    # A wheel centred on `c`, axle along X: a knobbly tyre around a five-spoke mag rim.
    def self.wheel(p : Parts, c : V, r : Float32, width : Float32, rim : G::Material3D, hub = true) : Nil
      p.cylinder(c, v(r * 2, width, r * 2), RUBBER, rotation: ACROSS, collide: true)
      tread(p, c, r, width)
      p.cylinder(c, v(r * 1.3, width + 0.02, r * 1.3), rim, rotation: ACROSS)
      # Dark recess behind the spokes, so the rim reads as a ring.
      p.cylinder(c, v(r * 1.04, width + 0.03, r * 1.04), RECESS, rotation: ACROSS, ink: false)
      5.times do |i|
        a = i * 2 * PI / 5 + 0.3
        p.box(c + v(0, ::Math.cos(a) * r * 0.32, ::Math.sin(a) * r * 0.32), v(width + 0.045, r * 0.4, r * 0.13), rim,
          rotation: tilt(a), ink: false)
      end
      p.cylinder(c, v(r * 0.45, width + 0.06, r * 0.45), STEEL, rotation: ACROSS) if hub
    end

    # Chunky tread blocks standing proud of a tyre's crown.
    def self.tread(p : Parts, c : V, r : Float32, width : Float32, count = 12) : Nil
      count.times do |i|
        a = i * 2 * PI / count
        p.box(c + v(0, ::Math.cos(a) * r, ::Math.sin(a) * r), v(width * 0.8, 0.035, r * 0.26), TREAD, rotation: tilt(a), ink: false)
      end
    end

    # A bicycle-style wheel: an open ring of tyre with wire spokes and a hub,
    # so the street shows through it.
    def self.spoked_wheel(p : Parts, c : V, r : Float32, width : Float32, rim : G::Material3D) : Nil
      count = 12
      seg = 2 * PI * r / count * 1.1_f32
      count.times do |i|
        a = i * 2 * PI / count
        p.box(c + v(0, ::Math.cos(a) * r, ::Math.sin(a) * r), v(width, 0.06, seg), RUBBER, rotation: tilt(a))
        p.box(c + v(0, ::Math.cos(a) * (r - 0.04), ::Math.sin(a) * (r - 0.04)), v(width * 0.7, 0.025, seg), rim,
          rotation: tilt(a), ink: false)
      end
      # Spokes cross the hub in pairs, laced a little off the axis for the crossing pattern.
      6.times do |i|
        a = i * PI / 6
        p.box(c + v(i.even? ? 0.012 : -0.012, 0, 0), v(0.008, r * 1.9, 0.008), SPOKE, rotation: tilt(a), ink: false)
      end
      p.cylinder(c, v(0.07, width + 0.05, 0.07), rim, rotation: ACROSS)
    end

    # A painted name on a wall facing out along `side` * X: a panel and chunky letter strokes.
    def self.side_name(p : Parts, x : Float32, side : Int32, y : Float32, z : Float32, length : Float32, height : Float32,
                       bg : G::Material3D, fg : G::Material3D, fg2 : G::Material3D, dice : Dice, letters = 4) : Nil
      p.box(v(x + side * 0.008, y, z), v(0.014, height, length), bg)
      step = (length - 0.06) / letters
      letters.times do |i|
        h = height * dice.range(0.5, 0.72)
        w = step * dice.range(0.55, 0.8)
        p.box(v(x + side * 0.018, y + dice.range(-0.015, 0.015), z - length / 2 + 0.03 + step * (i + 0.5)), v(0.01, h, w),
          i.even? ? fg : fg2, ink: false)
      end
    end

    # A painted name on a panel facing out along `side` * Z.
    def self.front_name(p : Parts, x : Float32, y : Float32, z : Float32, side : Int32, length : Float32, height : Float32,
                        bg : G::Material3D, fg : G::Material3D, fg2 : G::Material3D, dice : Dice, letters = 4) : Nil
      p.box(v(x, y, z + side * 0.008), v(length, height, 0.014), bg)
      step = (length - 0.06) / letters
      letters.times do |i|
        h = height * dice.range(0.5, 0.72)
        w = step * dice.range(0.55, 0.8)
        p.box(v(x - length / 2 + 0.03 + step * (i + 0.5), y + dice.range(-0.015, 0.015), z + side * 0.018), v(w, h, 0.01),
          i.even? ? fg : fg2, ink: false)
      end
    end

    # ------------------------------------------------------------- underbone bike

    # Frame, engine, exhaust, swingarm, rear body and tail of an underbone at x = bx.
    def self.bike_frame(p : Parts, bx : Float32, l : Livery, dice : Dice, *, rack : Bool, full : Bool) : Nil
      x = bx
      # Underbone spine under a fat plastic leg shield.
      p.rod(v(x, 0.98, 0.42), v(x, 0.5, 0.02), 0.1, STEEL)
      p.box(v(x, 0.72, 0.33), v(0.46, 0.62, 0.1), l.body, rotation: tilt(0.38), collide: true)
      if full
        p.box(v(x, 0.7, 0.27), v(0.3, 0.46, 0.04), DARK, rotation: tilt(0.38), ink: false)
        p.box(v(x, 0.44, 0.1), v(0.24, 0.08, 0.32), DARK)
      end
      # Spine cover shaped like a slim tank in the step-through, with a stripe and filler cap.
      p.box(v(x, 0.74, 0.22), v(0.2, 0.15, 0.56), l.alt, rotation: tilt(-0.876))
      p.box(v(x, 0.74, 0.22), v(0.206, 0.035, 0.46), l.accent, rotation: tilt(-0.876), ink: false)
      p.cylinder(v(x, 0.86, 0.33), v(0.08, 0.03, 0.08), CHROME, rotation: tilt(-0.876), ink: false) if full
      # Engine block, forward-leaning finned cylinder, clutch cover and stator cover.
      p.box(v(x, 0.32, -0.04), v(0.28, 0.26, 0.38), STEEL, collide: true)
      p.box(v(x, 0.38, 0.17), v(0.2, 0.22, 0.18), STEEL, rotation: tilt(0.9))
      [-0.07, -0.02, 0.03, 0.08].each do |k|
        p.box(v(x, 0.38 + 0.62 * k, 0.17 + 0.78 * k), v(0.27, 0.018, 0.22), FIN, rotation: tilt(0.9), ink: false)
      end
      p.box(v(x, 0.47, 0.28), v(0.05, 0.05, 0.08), COMB, rotation: tilt(0.9), ink: false)
      p.box(v(x - 0.11, 0.45, 0.05), v(0.08, 0.08, 0.1), CHROME, ink: false)
      p.box(v(x, 0.19, -0.04), v(0.22, 0.03, 0.3), DARK, ink: false)
      p.cylinder(v(x + 0.15, 0.3, -0.06), v(0.22, 0.04, 0.22), CHROME, rotation: ACROSS)
      p.cylinder(v(x + 0.172, 0.3, -0.06), v(0.1, 0.01, 0.1), BOLT, rotation: ACROSS, ink: false) if full
      # Kick-start lever on the right, gear shifter on the left.
      p.rod(v(x - 0.16, 0.34, -0.14), v(x - 0.18, 0.44, -0.32), 0.025, STEEL, ink: false)
      p.box(v(x - 0.2, 0.44, -0.32), v(0.07, 0.025, 0.03), DARK, ink: false)
      p.rod(v(x + 0.15, 0.3, 0.04), v(x + 0.2, 0.26, 0.17), 0.022, STEEL, ink: false)
      # Exhaust down the right side: header, muffler, perforated heat shield and a black tip.
      p.rod(v(x - 0.06, 0.28, 0.24), v(x - 0.16, 0.24, -0.22), 0.06, CHROME, ink: false)
      p.cylinder(v(x - 0.17, 0.32, -0.55), v(0.13, 0.62, 0.13), CHROME, rotation: tilt(HALF_PI - 0.15))
      p.cylinder(v(x - 0.17, 0.268, -0.875), v(0.085, 0.07, 0.085), DARK, rotation: tilt(HALF_PI - 0.15))
      p.box(v(x - 0.15, 0.27, -0.36), v(0.06, 0.03, 0.05), STEEL, ink: false)
      if full
        p.box(v(x - 0.23, 0.34, -0.5), v(0.03, 0.1, 0.32), STEEL)
        3.times { |i| p.box(v(x - 0.247, 0.34, -0.6 + i * 0.1), v(0.006, 0.05, 0.035), INK_BLACK, ink: false) }
      end
      # Chain, chain guard and rear sprocket on the left.
      p.box(v(x + 0.1, 0.36, -0.33), v(0.025, 0.09, 0.6), l.alt, rotation: tilt(-0.05))
      p.rod(v(x + 0.09, 0.24, -0.06), v(x + 0.09, BIKE_R - 0.07, BIKE_REAR), 0.02, INK_BLACK, ink: false)
      # Swingarm and shocks with bright springs over dark dampers.
      [-1, 1].each do |s|
        p.rod(v(x + s * 0.08, 0.32, -0.12), v(x + s * 0.08, BIKE_R, BIKE_REAR), 0.05, STEEL, ink: false)
        p.rod(v(x + s * 0.1, BIKE_R + 0.04, BIKE_REAR + 0.04), v(x + s * 0.1, 0.76, -0.46), 0.04, DARK, ink: false)
        p.rod(v(x + s * 0.1, BIKE_R + 0.12, BIKE_REAR + 0.1), v(x + s * 0.1, 0.66, -0.5), 0.075, l.accent2)
      end
      # Rear body side covers (sometimes a mismatched replacement) and tail.
      p.box(v(x, 0.64, -0.32), v(0.32, 0.26, 0.62), l.panel, collide: true)
      p.box(v(x, 0.51, -0.32), v(0.3, 0.02, 0.58), DARK, ink: false)
      p.box(v(x, 0.74, -0.7), v(0.26, 0.15, 0.28), l.body)
      p.box(v(x, 0.75, -0.85), v(0.2, 0.09, 0.04), RED_LAMP)
      p.box(v(x, 0.75, -0.874), v(0.14, 0.03, 0.01), Paint.toon(0xff8a8a, Finish::Glass, 0), ink: false)
      p.box(v(x, 0.62, -0.84), v(0.14, 0.04, 0.22), l.body)
      p.box(v(x, 0.48, -0.94), v(0.22, 0.14, 0.02), PLATE)
      p.box(v(x, 0.48, -0.935), v(0.24, 0.16, 0.01), DARK, ink: false)
      p.box(v(x, 0.57, -0.93), v(0.06, 0.03, 0.03), DARK, ink: false)
      # Rubber mud flap with a reflector under the plate.
      p.box(v(x, 0.32, -0.95), v(0.17, 0.2, 0.015), RUBBER)
      p.box(v(x, 0.28, -0.96), v(0.06, 0.04, 0.008), REFLECTOR, ink: false)
      # Footpegs with rubbers, and passenger pegs.
      p.box(v(x, 0.27, -0.2), v(0.52, 0.03, 0.04), STEEL)
      [-1, 1].each { |s| p.box(v(x + s * 0.23, 0.275, -0.2), v(0.08, 0.045, 0.055), DARK, ink: false) }
      p.box(v(x, 0.36, -0.46), v(0.5, 0.025, 0.035), STEEL, ink: false)
      if full
        # Plate number, decal stripes, rear turn signals and the kickstand.
        4.times { |i| p.box(v(x - 0.072 + i * 0.048, 0.47, -0.952), v(0.028, 0.06, 0.006), INK_BLACK, ink: false) }
        p.box(v(x, 0.525, -0.952), v(0.16, 0.012, 0.006), l.accent2, ink: false)
        [-1, 1].each do |s|
          p.box(v(x + s * 0.164, 0.66, -0.3), v(0.01, 0.07, 0.56), l.accent, ink: false)
          p.box(v(x + s * 0.164, 0.6, -0.3), v(0.01, 0.025, 0.5), l.accent2, ink: false)
          p.box(v(x + s * 0.164, 0.7, -0.08), v(0.012, 0.035, 0.06), INK_BLACK, ink: false)
          p.rod(v(x + s * 0.11, 0.72, -0.78), v(x + s * 0.18, 0.72, -0.8), 0.02, DARK, ink: false)
          p.box(v(x + s * 0.2, 0.72, -0.8), v(0.07, 0.05, 0.06), AMBER)
        end
        p.rod(v(x + 0.1, 0.26, -0.08), v(x + 0.22, 0.02, -0.14), 0.03, STEEL, ink: false)
        p.box(v(x + 0.22, 0.015, -0.14), v(0.06, 0.02, 0.08), STEEL, ink: false)
        p.box(v(x - 0.14, 0.58, -0.3), v(0.01, 0.06, 0.12), TAPE, rotation: tilt(0.5), ink: false) if dice.chance?(0.5)
        p.box(v(x + 0.165, 0.68, -0.48), v(0.01, 0.09, 0.09), Paint.toon(dice.pick(ACCENTS), Finish::Plastic, 2), ink: false)
      end
      if rack
        # Welded rack with cross bars, braced to the frame.
        p.box(v(x, 0.86, -0.7), v(0.32, 0.03, 0.36), STEEL)
        [-0.1, 0.0, 0.1].each { |dz| p.box(v(x, 0.88, -0.7 + dz), v(0.3, 0.015, 0.02), BOLT, ink: false) }
        p.rod(v(x + 0.15, 0.86, -0.86), v(x + 0.15, 0.7, -0.64), 0.03, STEEL, ink: false)
        p.rod(v(x - 0.15, 0.86, -0.86), v(x - 0.15, 0.7, -0.64), 0.03, STEEL, ink: false)
      elsif full
        # Chrome grab rail around the tail.
        [-1, 1].each { |s| p.rod(v(x + s * 0.15, 0.8, -0.5), v(x + s * 0.14, 0.84, -0.8), 0.025, CHROME, ink: false) }
        p.rod(v(x + 0.14, 0.84, -0.8), v(x - 0.14, 0.84, -0.8), 0.025, CHROME, ink: false)
      end
    end

    # Forks, headlight cowl, front fender, bars, mirrors and tassels.
    def self.bike_fork(p : Parts, bx : Float32, l : Livery, *, full : Bool) : Nil
      x = bx
      # Chrome stanchions into fat dark sliders, a brake caliper on the left.
      [-1, 1].each do |s|
        p.rod(v(x + s * 0.075, BIKE_R, BIKE_FRONT), v(x + s * 0.075, 0.98, 0.44), 0.055, CHROME)
        p.rod(v(x + s * 0.075, BIKE_R - 0.03, BIKE_FRONT + 0.01), v(x + s * 0.075, BIKE_R + 0.24, BIKE_FRONT - 0.07), 0.08, STEEL)
      end
      p.box(v(x + 0.1, BIKE_R + 0.1, BIKE_FRONT - 0.1), v(0.035, 0.1, 0.07), COMB, ink: false) if full
      # Front fender with stays and a rubber mud flap.
      p.box(v(x, BIKE_R + 0.34, BIKE_FRONT - 0.02), v(0.16, 0.05, 0.46), l.alt, rotation: tilt(0.12))
      p.wedge(v(x, BIKE_R + 0.33, BIKE_FRONT + 0.26), v(0.16, 0.05, 0.1), l.alt, rotation: tilt(0.5))
      p.box(v(x, BIKE_R + 0.364, BIKE_FRONT - 0.02), v(0.04, 0.008, 0.4), l.accent, rotation: tilt(0.12), ink: false)
      p.box(v(x, BIKE_R + 0.2, BIKE_FRONT + 0.32), v(0.12, 0.16, 0.012), RUBBER)
      p.box(v(x, BIKE_R + 0.17, BIKE_FRONT + 0.328), v(0.08, 0.03, 0.006), WHITE, ink: false)
      # Chunky headlight cowl with the bars poking out.
      p.box(v(x, 1.02, 0.5), v(0.32, 0.22, 0.24), l.body)
      p.box(v(x, 1.12, 0.52), v(0.3, 0.03, 0.2), l.alt, ink: false)
      p.cylinder(v(x, 1.01, 0.62), v(0.22, 0.03, 0.22), CHROME, rotation: ALONG, ink: false)
      p.cylinder(v(x, 1.01, 0.63), v(0.18, 0.04, 0.18), LAMP, rotation: ALONG)
      p.box(v(x, 0.91, 0.625), v(0.12, 0.022, 0.01), CHROME, ink: false)
      p.box(v(x, 0.88, 0.58), v(0.07, 0.06, 0.06), DARK, ink: false)
      if full
        # Speedo pod with a white dial and a red needle.
        p.box(v(x, 1.15, 0.46), v(0.2, 0.06, 0.12), DARK)
        p.cylinder(v(x + 0.04, 1.183, 0.46), v(0.08, 0.01, 0.08), WHITE, ink: false)
        p.box(v(x + 0.05, 1.19, 0.46), v(0.03, 0.006, 0.006), COMB, rotation: JeepneyJam.yaw(0.6), ink: false)
        p.box(v(x - 0.05, 1.183, 0.46), v(0.05, 0.01, 0.05), AMBER, ink: false)
      end
      p.rod(v(x + 0.4, 1.1, 0.38), v(x - 0.4, 1.1, 0.38), 0.035, CHROME)
      [-1, 1].each do |s|
        p.cylinder(v(x + s * 0.37, 1.1, 0.38), v(0.055, 0.13, 0.055), DARK, rotation: ACROSS)
        # Switch pods and brake levers.
        p.box(v(x + s * 0.26, 1.1, 0.38), v(0.06, 0.06, 0.06), DARK, ink: false)
        p.box(v(x + s * 0.33, 1.12, 0.45), v(0.16, 0.018, 0.025), STEEL, rotation: JeepneyJam.yaw(s * 0.25), ink: false)
        p.box(v(x + s * 0.17, 1.0, 0.6), v(0.07, 0.05, 0.06), AMBER) if full
        # Round mirrors on tall stalks (a trike only keeps the one away from its sidecar).
        next unless full || s > 0
        p.rod(v(x + s * 0.2, 1.12, 0.4), v(x + s * 0.28, 1.38, 0.37), 0.02, CHROME, ink: false)
        p.cylinder(v(x + s * 0.29, 1.42, 0.37), v(0.13, 0.03, 0.13), CHROME, rotation: ALONG)
        p.cylinder(v(x + s * 0.29, 1.42, 0.385), v(0.145, 0.015, 0.145), DARK, rotation: ALONG, ink: false)
      end
      if full
        # Plastic streamers from the bar ends.
        [-1, 1].each_with_index do |s, i|
          p.box(v(x + s * 0.45, 1.0, 0.38), v(0.025, 0.2, 0.025), i == 0 ? l.accent : l.accent2, rotation: roll(s * 0.2), ink: false)
        end
      end
    end

    def self.bike_seat(p : Parts, bx : Float32, l : Livery, dice : Dice, *, long : Bool) : Nil
      length = long ? 0.92_f32 : 0.7_f32
      z = long ? -0.36_f32 : -0.25_f32
      p.box(v(bx, 0.83, z), v(0.3, 0.11, length), l.vinyl, collide: true)
      # Tapered nose, a pan underneath and contrast piping along the top edges.
      p.wedge(v(bx, 0.82, z + length / 2 + 0.05), v(0.26, 0.09, 0.1), l.vinyl)
      p.box(v(bx, 0.77, z), v(0.27, 0.03, length - 0.04), DARK, ink: false)
      [-1, 1].each { |s| p.box(v(bx + s * 0.15, 0.875, z), v(0.012, 0.018, length - 0.02), l.accent, ink: false) }
      # Tuck-and-roll top: a bright centre panel cut into pleats by stitched seams.
      p.box(v(bx, 0.89, z + 0.02), v(0.22, 0.02, length - 0.14), l.accent2, ink: false)
      pleats = long ? 6 : 4
      step = (length - 0.14) / pleats
      (pleats - 1).times do |i|
        p.box(v(bx, 0.9, z + 0.02 - (length - 0.14) / 2 + step * (i + 1)), v(0.23, 0.008, 0.014), l.vinyl, ink: false)
      end
      p.box(v(bx, 0.9, z - 0.05), v(0.31, 0.02, 0.07), TAPE, ink: false) if dice.chance?(0.5)
    end

    # The bike pieces shared by the motorbike and the trike; the frame is piece 0.
    def self.bike(rig : Rig, bx : Float32, l : Livery, dice : Dice, *, rack : Bool, full : Bool, long : Bool,
                  extra : Proc(Parts, Nil)? = nil) : Nil
      rig.piece(:frame, v(0, 0, 0)) do |p|
        bike_frame(p, bx, l, dice, rack: rack, full: full)
        extra.try &.call(p)
      end
      fork = rig.piece(:fork, v(bx, 0.98, 0.44), parent: 0, attach: Attach::Glue) { |p| bike_fork(p, bx, l, full: full) }
      # Chrome rims, or loud painted mags on a full bike.
      rim = full && dice.chance?(0.45) ? Paint.toon(dice.pick([0xffd60a, 0xe3262f, 0x1f6fe0, 0xff7a1a]), Finish::Paint, 2) : CHROME
      front = v(bx, BIKE_R, BIKE_FRONT)
      rig.piece(:front_wheel, front, parent: fork, attach: Attach::Hinge) do |p|
        wheel(p, front, BIKE_R, 0.13_f32, rim, full)
        # Drilled brake disc on the left.
        if full
          p.cylinder(front + v(0.085, 0, 0), v(0.34, 0.012, 0.34), CHROME, rotation: ACROSS, ink: false)
          p.cylinder(front + v(0.088, 0, 0), v(0.18, 0.012, 0.18), DARK, rotation: ACROSS, ink: false)
        end
      end
      rear = v(bx, BIKE_R, BIKE_REAR)
      rig.piece(:rear_wheel, rear, parent: 0, attach: Attach::Hinge) do |p|
        wheel(p, rear, BIKE_R, 0.14_f32, rim, full)
        # Drum brake on the right, sprocket on the left.
        p.cylinder(rear + v(-0.08, 0, 0), v(0.24, 0.03, 0.24), STEEL, rotation: ACROSS, ink: false)
        p.cylinder(rear + v(0.09, 0, 0), v(0.2, 0.012, 0.2), FIN, rotation: ACROSS, ink: false)
      end
      rig.piece(:seat, v(bx, 0.83, -0.3), parent: 0, attach: Attach::Glue) { |p| bike_seat(p, bx, l, dice, long: long) }
    end

    # ------------------------------------------------------------------ motorbike

    def self.motorbike(dice : Dice, variant : Symbol? = nil) : VehicleDesign
      variant ||= weighted(dice, [{:plain, 3}, {:chickens, 2}, {:family, 2}, {:delivery, 2}, {:habal, 2}])
      l = livery(dice)
      rig = Rig.new
      rack = variant.in?(:chickens, :habal, :family) || dice.chance?(0.4)
      bike(rig, 0_f32, l, dice, rack: rack, full: true, long: variant.in?(:family, :habal))
      seats = [Seat.new(v(0, 0.9, -0.12), 0_f32, :straddle)]
      case variant
      when :chickens
        chicken_crate(rig, dice)
      when :family
        # A little cane seat on the spine for the youngest, mum side-saddle, one more on the rack.
        rig.piece(:kid_seat, v(0, 0.86, 0.17), parent: 0, attach: Attach::Glue) do |p|
          p.box(v(0, 0.86, 0.17), v(0.24, 0.07, 0.22), WOOD)
          p.box(v(0, 0.9, 0.17), v(0.2, 0.03, 0.18), l.accent, ink: false)
          p.rod(v(0, 0.82, 0.17), v(0, 0.66, 0.24), 0.04, STEEL, ink: false)
          # Woven cane sides and a little grab bar for small hands.
          [-1, 1].each { |s| p.box(v(s * 0.122, 0.86, 0.17), v(0.006, 0.05, 0.2), WOOD_DK, ink: false) }
          [-1, 1].each { |s| p.rod(v(s * 0.1, 0.89, 0.27), v(s * 0.1, 1.0, 0.29), 0.025, CHROME, ink: false) }
          p.rod(v(0.1, 1.0, 0.29), v(-0.1, 1.0, 0.29), 0.03, l.accent2)
        end
        seats = [Seat.new(v(0, 0.92, 0.2), 0_f32, :straddle), Seat.new(v(0, 0.9, -0.1), 0_f32, :straddle),
                 Seat.new(v(0, 0.9, -0.42), HALF_PI, :sit), Seat.new(v(0, 0.9, -0.7), 0_f32, :straddle)]
      when :delivery
        delivery_box(rig, dice)
      when :habal
        habal_plank(rig, dice)
        seats << Seat.new(v(0, 0.92, -0.46), 0_f32, :straddle)
      else
        seats << Seat.new(v(0, 0.92, -0.46), 0_f32, :straddle) if dice.chance?(0.4)
      end
      VehicleDesign.new(:motorbike, rig.blueprint, seats, 1.9_f32, 0.85_f32, 7_f32..11_f32, :horn_beep)
    end

    private def self.chicken_crate(rig : Rig, dice : Dice) : Nil
      c = v(0, 1.08, -0.72)
      rig.piece(:crate, c, parent: 0, attach: Attach::Glue, density: 0.5) do |p|
        p.box(c, v(0.6, 0.38, 0.48), WOOD, collide: true)
        [-0.1, 0.06].each { |dy| p.box(c + v(0, dy, 0), v(0.61, 0.045, 0.49), WOOD_DK, ink: false) }
        p.box(c + v(0, 0.19, 0), v(0.62, 0.03, 0.5), WOOD_DK)
        # Dark gaps between the slats, corner posts and a bundle of feed.
        [-0.2, -0.067, 0.067, 0.2].each do |dx|
          [-1, 1].each { |s| p.box(c + v(dx, -0.02, s * 0.242), v(0.025, 0.3, 0.006), INK_BLACK, ink: false) }
        end
        [-1, 1].each do |sx|
          [-1, 1].each { |sz| p.box(c + v(sx * 0.29, 0, sz * 0.23), v(0.04, 0.4, 0.04), WOOD_DK, ink: false) }
          p.box(c + v(sx * 0.302, -0.02, 0), v(0.006, 0.3, 0.025), INK_BLACK, ink: false)
        end
        # Bungee cords over the top and down the sides to the rack, with hooks.
        [-0.14, 0.14].each do |dz|
          p.box(c + v(0, 0.215, dz), v(0.64, 0.025, 0.025), ROPE, ink: false)
          [-1, 1].each do |s|
            p.box(c + v(s * 0.315, 0.02, dz), v(0.018, 0.4, 0.025), ROPE, ink: false)
            p.box(c + v(s * 0.315, -0.19, dz), v(0.03, 0.03, 0.03), CHROME, ink: false)
          end
        end
      end
      # Chickens poking out the top; each one flaps off on its own.
      [{-0.16, 0.08}, {0.16, -0.08}].each_with_index do |(dx, dz), i|
        at = c + v(dx, 0.3, dz)
        rig.piece({:chicken_a, :chicken_b}[i], at, parent: 0, attach: Attach::Loose, density: 0.3) do |p|
          feather = dice.chance?(0.5) ? FEATHER : FEATHER2
          p.sphere(at, v(0.2, 0.18, 0.24), feather)
          p.sphere(at + v(0, 0.12, 0.1), v(0.11, 0.12, 0.11), feather)
          p.box(at + v(0, 0.19, 0.1), v(0.025, 0.06, 0.07), COMB)
          p.wedge(at + v(0, 0.12, 0.17), v(0.04, 0.03, 0.05), AMBER, ink: false)
          p.box(at + v(0, 0.06, -0.12), v(0.08, 0.1, 0.04), feather, rotation: tilt(-0.5))
        end
      end
    end

    private def self.delivery_box(rig : Rig, dice : Dice) : Nil
      c = v(0, 1.36, -0.44)
      colour = Paint.toon(dice.pick([0x1fae4b, 0xff6a13, 0xffd21f, 0xe2136e, 0x1f6fe0]), Finish::Plastic, 3)
      rig.piece(:backpack, c, parent: 0, attach: Attach::Loose, density: 0.4) do |p|
        p.box(c, v(0.54, 0.54, 0.36), colour, collide: true)
        p.box(c + v(0, 0.29, 0), v(0.56, 0.05, 0.38), DARK)
        # Lid zip, carry handle, corner bumpers and silver reflective strips.
        p.box(c + v(0, 0.255, 0), v(0.55, 0.012, 0.37), INK_BLACK, ink: false)
        p.box(c + v(0, 0.33, 0), v(0.2, 0.03, 0.03), DARK)
        [-1, 1].each do |sx|
          [-1, 1].each { |sz| p.box(c + v(sx * 0.27, -0.25, sz * 0.18), v(0.05, 0.05, 0.05), DARK, ink: false) }
          p.box(c + v(sx * 0.272, 0.1, 0), v(0.006, 0.04, 0.3), TAPE, ink: false)
          p.box(c + v(sx * 0.272, -0.05, 0), v(0.006, 0.18, 0.22), WHITE, ink: false)
          p.box(c + v(sx * 0.274, -0.05, 0), v(0.006, 0.1, 0.12), colour, ink: false)
        end
        p.box(c + v(0, 0.2, -0.185), v(0.5, 0.03, 0.01), TAPE, ink: false)
        p.box(c + v(0, -0.12, -0.185), v(0.5, 0.05, 0.01), WHITE, ink: false)
        p.cylinder(c + v(0, 0.06, -0.185), v(0.26, 0.02, 0.26), WHITE, rotation: ALONG, ink: false)
        p.cylinder(c + v(0, 0.06, -0.195), v(0.16, 0.02, 0.16), colour, rotation: ALONG, ink: false)
        [-1, 1].each { |s| p.rod(c + v(s * 0.15, 0.2, 0.18), c + v(s * 0.15, -0.2, 0.2), 0.035, DARK, ink: false) }
      end
    end

    private def self.habal_plank(rig : Rig, dice : Dice) : Nil
      c = v(0, 0.92, -0.74)
      plank = rig.piece(:plank, c, parent: 0, attach: Attach::Glue) do |p|
        p.box(c, v(2.1, 0.05, 0.3), WOOD, collide: true)
        p.box(c + v(0, 0.03, 0), v(2.0, 0.01, 0.05), WOOD_DK, ink: false)
        # Painted ends, nail heads and a steel bracket to the rack.
        [-1, 1].each do |s|
          p.box(c + v(s * 1.02, 0, 0), v(0.07, 0.056, 0.305), Paint.toon(0xe3262f, Finish::Paint, 3), ink: false)
          [-0.08, 0.08].each { |dz| p.box(c + v(s * 0.5, 0.027, dz), v(0.02, 0.006, 0.02), BOLT, ink: false) }
        end
        p.box(c + v(0, -0.04, 0), v(0.34, 0.03, 0.26), STEEL, ink: false)
        [-0.12, 0.12].each { |dx| p.box(c + v(dx, 0.02, 0), v(0.025, 0.08, 0.34), ROPE, ink: false) }
      end
      [-1, 1].each_with_index do |s, i|
        at = c + v(s * 0.78, 0.17, 0)
        rig.piece({:load_left, :load_right}[i], at, parent: plank, attach: Attach::Loose, density: 0.6) do |p|
          if i == 0 || dice.chance?(0.5)
            p.box(at, v(0.46, 0.28, 0.34), dice.chance?(0.5) ? SACK : SACK2, collide: true)
            p.box(at + v(0, 0.08, 0), v(0.47, 0.04, 0.35), Paint.toon(dice.pick(CARGO), Finish::Cloth, 2), ink: false)
            p.sphere(at + v(0, 0.2, 0), v(0.3, 0.16, 0.26), SACK2)
          else
            p.cylinder(at + v(0, 0.06, 0), v(0.38, 0.42, 0.38), Paint.toon(dice.pick(CARGO), Finish::Plastic, 3), collide: true)
            p.cylinder(at + v(0, 0.28, 0), v(0.4, 0.04, 0.4), DARK)
          end
        end
      end
    end

    # ------------------------------------------------------------------- tricycle

    def self.tricycle(dice : Dice, variant : Symbol? = nil) : VehicleDesign
      variant ||= weighted(dice, [{:plain, 3}, {:cargo, 3}, {:roof_riders, 2}, {:school_run, 2}])
      l = livery(dice)
      rig = Rig.new
      bx = 0.4_f32
      sx = -0.4_f32
      struts = ->(p : Parts) do
        # Sidecar mounting struts off the bike frame.
        [0.42, -0.5].each { |z| p.rod(v(bx - 0.05, 0.3, z), v(-0.05, 0.36, z), 0.05, STEEL, ink: false) }
        p.rod(v(bx - 0.1, 0.74, -0.62), v(-0.05, 0.9, -0.62), 0.04, STEEL, ink: false)
        nil
      end
      bike(rig, bx, l, dice, rack: false, full: false, long: true, extra: struts)
      side = rig.piece(:sidecar, v(sx, 0.6, 0.1), parent: 0, attach: Attach::Glue, density: 0.8) do |p|
        sidecar_body(p, sx, l, dice, variant == :school_run)
      end
      rig.piece(:side_wheel, v(-0.68, 0.24, -0.08), parent: side, attach: Attach::Hinge) do |p|
        wheel(p, v(-0.68, 0.24, -0.08), 0.24_f32, 0.13_f32, CHROME, false)
      end
      roof = rig.piece(:roof, v(-0.06, 1.96, 0), parent: side, attach: Attach::Glue, density: 0.6) do |p|
        trike_roof(p, bx, l, dice, variant)
      end
      seats = [Seat.new(v(bx, 0.9, -0.12), 0_f32, :straddle)]
      case variant
      when :cargo
        trike_cargo(rig, roof, dice)
        seats << Seat.new(v(sx, 0.66, -0.58), 0_f32, :sit)
      when :roof_riders
        seats << Seat.new(v(sx - 0.17, 0.66, -0.58), 0_f32, :sit) << Seat.new(v(sx + 0.17, 0.66, -0.58), 0_f32, :sit)
        seats << Seat.new(v(sx, 0.66, 0.42), ::Math::PI.to_f32, :sit) << Seat.new(v(bx, 0.92, -0.45), 0_f32, :straddle)
        seats << Seat.new(v(-0.74, 2.04, -0.3), -HALF_PI, :perch) << Seat.new(v(0.62, 2.04, -0.4), HALF_PI, :perch)
        seats << Seat.new(v(-0.2, 2.04, -0.9), ::Math::PI.to_f32, :perch)
      when :school_run
        [-0.17, 0.17].each do |dx|
          seats << Seat.new(v(sx + dx, 0.66, -0.58), 0_f32, :sit) << Seat.new(v(sx + dx, 0.66, 0.42), ::Math::PI.to_f32, :sit)
        end
        seats << Seat.new(v(bx, 0.94, 0.2), 0_f32, :straddle)
        seats << Seat.new(v(bx, 0.92, -0.42), 0_f32, :straddle) << Seat.new(v(bx, 0.92, -0.66), 0_f32, :straddle)
        seats << Seat.new(v(sx, 0.48, -1.0), ::Math::PI.to_f32, :perch)
      else
        seats << Seat.new(v(sx - 0.17, 0.66, -0.58), 0_f32, :sit) if dice.chance?(0.7)
        seats << Seat.new(v(sx + 0.17, 0.66, -0.58), 0_f32, :sit) if dice.chance?(0.5)
        seats << Seat.new(v(bx, 0.92, -0.45), 0_f32, :straddle) if dice.chance?(0.4)
      end
      VehicleDesign.new(:tricycle, rig.blueprint, seats, 2.4_f32, 1.55_f32, 5_f32..8_f32, :horn_trike)
    end

    # The boxy covered sidecar: floor, walls, nose, windscreen, benches and paint.
    private def self.sidecar_body(p : Parts, sx : Float32, l : Livery, dice : Dice, school : Bool) : Nil
      outer = -0.76_f32
      inner = -0.04_f32
      width = inner - outer
      p.box(v(sx, 0.36, 0.08), v(width + 0.04, 0.07, 1.96), DARK, collide: true)
      # Outer wall stops short of the back: that's the way in.
      p.box(v(outer, 0.7, 0.3), v(0.05, 0.62, 0.92), l.body, collide: true)
      p.box(v(outer, 0.55, -0.62), v(0.05, 0.32, 0.4), l.body)
      p.box(v(inner, 0.68, 0.1), v(0.05, 0.58, 1.86), l.body)
      p.box(v(sx, 0.75, -0.86), v(width, 0.72, 0.05), l.panel, collide: true)
      # Sloped nose, painted front and chrome bumper.
      p.wedge(v(sx, 0.78, 0.9), v(width, 0.36, 0.36), l.body)
      p.box(v(sx, 0.55, 1.07), v(width + 0.02, 0.38, 0.05), l.alt, collide: true)
      p.box(v(sx, 0.4, 1.13), v(width + 0.1, 0.08, 0.08), CHROME)
      p.box(v(sx, 0.4, 1.175), v(width + 0.06, 0.025, 0.01), INK_BLACK, ink: false)
      [-1, 1].each { |s| p.box(v(sx + s * 0.4, 0.4, 1.1), v(0.06, 0.1, 0.12), RUBBER, ink: false) }
      p.box(v(sx, 0.73, 1.1), v(width, 0.03, 0.025), CHROME, ink: false)
      [-1, 1].each do |s|
        p.cylinder(v(sx + s * 0.24, 0.64, 1.096), v(0.16, 0.03, 0.16), CHROME, rotation: ALONG, ink: false)
        p.cylinder(v(sx + s * 0.24, 0.64, 1.1), v(0.13, 0.04, 0.13), LAMP, rotation: ALONG)
        # Painted eyebrow visor over each lamp.
        p.box(v(sx + s * 0.24, 0.72, 1.12), v(0.16, 0.025, 0.06), l.accent, ink: false)
      end
      # Fender skirt over the side wheel, mud flaps behind it and at the back.
      p.box(v(outer - 0.01, 0.43, -0.08), v(0.06, 0.08, 0.62), l.alt)
      p.box(v(-0.68, 0.22, -0.38), v(0.16, 0.2, 0.014), RUBBER)
      p.box(v(-0.68, 0.18, -0.39), v(0.06, 0.04, 0.008), REFLECTOR, ink: false)
      # Entrance step with grip ribs and a chrome grab handle.
      p.box(v(outer - 0.08, 0.3, -0.29), v(0.14, 0.03, 0.26), STEEL)
      [-0.08, 0.0, 0.08].each { |dz| p.box(v(outer - 0.08, 0.318, -0.29 + dz), v(0.12, 0.008, 0.02), BOLT, ink: false) }
      p.rod(v(outer + 0.02, 0.76, -0.42), v(outer + 0.02, 1.4, -0.42), 0.03, CHROME, ink: false)
      # Body number in big digits across the front.
      front_name(p, sx, 0.49, 1.1, 1, 0.3_f32, 0.14_f32, WHITE, INK_BLACK, l.accent, dice, 2)
      # Windscreen in a chrome frame, with a wiper parked across it and a sticker strip.
      screen = tilt(-0.18)
      glass_at = v(sx, 1.42, 0.72)
      p.box(glass_at, v(width - 0.04, 0.78, 0.03), GLASS, rotation: screen)
      p.box(glass_at + screen.rotate(v(0, 0.39, 0)), v(width - 0.02, 0.04, 0.05), CHROME, rotation: screen, ink: false)
      p.box(glass_at + screen.rotate(v(0, -0.39, 0)), v(width - 0.02, 0.04, 0.05), CHROME, rotation: screen, ink: false)
      p.box(glass_at + screen.rotate(v(0, 0.31, 0.02)), v(width - 0.06, 0.09, 0.008), l.accent2, rotation: screen, ink: false)
      p.box(glass_at + screen.rotate(v(-0.08, -0.22, 0.025)), v(0.4, 0.018, 0.01), INK_BLACK, rotation: screen * roll(0.35), ink: false)
      # Corner posts carry the roof.
      [{outer, 0.74}, {inner, 0.74}, {outer, -0.84}, {inner, -0.84}].each do |(x, z)|
        p.rod(v(x, 1.0, z), v(x, 1.93, z), 0.04, CHROME)
      end
      # Painted name, stripes and stickers on the outer wall, a route board up top.
      side_name(p, outer, -1, 0.82_f32, 0.3_f32, 0.8_f32, 0.2_f32, l.accent, l.alt, INK_BLACK, dice, 3)
      p.box(v(outer - 0.03, 0.96, 0.3), v(0.06, 0.04, 0.94), CHROME)
      p.box(v(outer - 0.03, 0.5, 0.3), v(0.04, 0.03, 0.94), CHROME, ink: false)
      p.box(v(outer - 0.03, 0.62, -0.62), v(0.04, 0.03, 0.4), CHROME, ink: false)
      p.box(v(outer - 0.028, 0.6, 0.62), v(0.006, 0.12, 0.14), Paint.toon(dice.pick(ACCENTS), Finish::Plastic, 1), ink: false)
      p.box(v(outer - 0.028, 0.6, 0.0), v(0.006, 0.09, 0.09), WHITE, ink: false)
      side_name(p, outer, -1, 1.8_f32, -0.05_f32, 1.4_f32, 0.15_f32, WHITE, INK_BLACK, COMB, dice, 6)
      p.rod(v(outer + 0.04, 1.86, 0.7), v(outer + 0.04, 1.86, -0.8), 0.03, CHROME, ink: false)
      # Tail lamps and plate on the back.
      [-1, 1].each do |s|
        p.box(v(sx + s * 0.28, 0.9, -0.89), v(0.1, 0.12, 0.03), RED_LAMP)
        p.box(v(sx + s * 0.28, 0.9, -0.88), v(0.13, 0.15, 0.02), CHROME, ink: false)
        p.box(v(sx + s * 0.28, 0.5, -0.89), v(0.06, 0.04, 0.02), REFLECTOR, ink: false)
      end
      p.box(v(sx, 0.62, -0.89), v(0.24, 0.12, 0.02), PLATE)
      4.times { |i| p.box(v(sx - 0.075 + i * 0.05, 0.615, -0.902), v(0.03, 0.06, 0.006), INK_BLACK, ink: false) }
      p.box(v(sx, 0.32, -0.93), v(0.46, 0.16, 0.014), RUBBER)
      front_name(p, sx, 1.02_f32, -0.89_f32, -1, 0.56_f32, 0.12_f32, l.accent, INK_BLACK, WHITE, dice, 5)
      # Benches: one facing forward at the back, one facing back behind the nose,
      # piped vinyl with tufted backrests.
      p.box(v(sx, 0.58, -0.6), v(width - 0.06, 0.1, 0.36), l.vinyl)
      p.box(v(sx, 0.86, -0.8), v(width - 0.06, 0.4, 0.07), l.vinyl, ink: false)
      p.box(v(sx, 0.58, 0.44), v(width - 0.06, 0.1, 0.3), l.vinyl)
      p.box(v(sx, 0.82, 0.6), v(width - 0.06, 0.36, 0.06), l.vinyl)
      [-0.6, 0.44].each { |z| p.box(v(sx, 0.635, z + (z < 0 ? 0.18 : -0.15)), v(width - 0.06, 0.02, 0.02), l.accent2, ink: false) }
      [-0.16, 0.0, 0.16].each do |dx|
        p.box(v(sx + dx, 0.88, -0.762), v(0.012, 0.3, 0.008), l.accent2, ink: false)
        p.box(v(sx + dx, 0.84, 0.568), v(0.012, 0.26, 0.008), l.accent2, ink: false)
      end
      if school
        # A step plank at the back for one more kid.
        p.box(v(sx, 0.42, -1.0), v(0.6, 0.04, 0.26), WOOD)
      end
    end

    # The roof, spanning the sidecar and the rider, with fringe and a sign.
    private def self.trike_roof(p : Parts, bx : Float32, l : Livery, dice : Dice, variant : Symbol) : Nil
      p.box(v(-0.06, 1.96, 0), v(1.52, 0.07, 2.0), l.alt, collide: true)
      p.box(v(-0.06, 1.92, 1.0), v(1.52, 0.1, 0.04), l.accent)
      # Raised centre panel, side drip rails and a rear valance.
      p.box(v(-0.06, 2.0, -0.05), v(1.3, 0.025, 1.7), l.body, ink: false)
      [-1, 1].each { |s| p.box(v(-0.06 + s * 0.77, 1.95, 0), v(0.03, 0.05, 2.0), CHROME, ink: false) }
      p.box(v(-0.06, 1.91, -1.0), v(1.52, 0.08, 0.03), l.accent)
      # Fringe of plastic tassels hanging off the front edge.
      first = dice.int(3)
      7.times do |i|
        p.box(v(-0.78 + i * 0.24, 1.82, 1.025), v(0.05, 0.14, 0.01), Paint.toon(ACCENTS[(i + first) % ACCENTS.size], Finish::Cloth, 1), ink: false)
      end
      # Back post down to the bike's rear, with a pennant on a whip antenna.
      p.rod(v(bx + 0.14, 0.86, -0.84), v(bx + 0.14, 1.93, -0.84), 0.04, CHROME)
      p.rod(v(0.66, 1.99, -0.96), v(0.7, 2.55, -1.02), 0.015, DARK, ink: false)
      p.box(v(0.7, 2.46, -1.13), v(0.008, 0.14, 0.2), l.accent2, rotation: tilt(0.1))
      # Thank-you board across the back.
      front_name(p, -0.06_f32, 1.83_f32, -1.0_f32, -1, 0.9_f32, 0.12_f32, WHITE, l.body, INK_BLACK, dice, 6)
      # Rails for cargo and riders.
      if variant.in?(:cargo, :roof_riders)
        [-0.72, 0.6].each do |x|
          p.box(v(x, 2.04, -0.05), v(0.04, 0.05, 1.7), CHROME)
          [-0.7, 0.0, 0.7].each { |z| p.box(v(x, 2.01, z), v(0.04, 0.06, 0.04), CHROME, ink: false) }
        end
        [-0.6, 0.5].each { |z| p.box(v(-0.06, 2.04, z), v(1.3, 0.03, 0.03), CHROME, ink: false) }
      end
      if variant == :school_run
        p.box(v(-0.06, 2.2, 0.86), v(0.9, 0.3, 0.05), Paint.toon(0xffd60a, Finish::Paint, 2))
        p.box(v(-0.06, 2.2, 0.89), v(0.76, 0.12, 0.01), INK_BLACK, ink: false)
        p.box(v(-0.06, 2.2, 0.892), v(0.68, 0.04, 0.01), Paint.toon(0xffd60a, Finish::Paint, 2), ink: false)
      else
        front_name(p, -0.06_f32, 2.15_f32, 0.9_f32, 1, 0.7_f32, 0.2_f32, WHITE, l.body, l.accent2, dice, 3)
        p.box(v(-0.06, 2.15, 0.885), v(0.76, 0.26, 0.02), CHROME, ink: false)
      end
      # Sign brackets.
      [-0.3, 0.18].each { |x| p.box(v(x, 2.02, 0.87), v(0.03, 0.1, 0.03), STEEL, ink: false) }
    end

    private def self.trike_cargo(rig : Rig, roof : Int32, dice : Dice) : Nil
      # Rice sacks, a stack of plastic crates and a rolled mattress lashed on top.
      a = v(-0.36, 2.17, -0.45)
      rig.piece(:sacks, a, parent: roof, attach: Attach::Loose, density: 0.7) do |p|
        p.box(a, v(0.58, 0.3, 0.42), SACK, collide: true)
        p.box(a + v(0.06, 0.26, 0.04), v(0.5, 0.24, 0.38), SACK2, rotation: JeepneyJam.yaw(0.2))
        # Printed brand bands, stitched mouths and a rope over the lot.
        p.box(a + v(0, 0.02, 0.213), v(0.4, 0.1, 0.006), Paint.toon(0x2fb34a, Finish::Cloth, 2), ink: false)
        p.box(a + v(0, 0.02, 0.217), v(0.2, 0.04, 0.006), COMB, ink: false)
        p.box(a + v(0.06, 0.26, 0.04), v(0.08, 0.2, 0.39), Paint.toon(0x3b78c4, Finish::Cloth, 2), rotation: JeepneyJam.yaw(0.2), ink: false)
        p.box(a + v(0.3, 0.1, 0), v(0.02, 0.36, 0.44), ROPE, ink: false)
      end
      b = v(0.3, 2.22, -0.35)
      crate = Paint.toon(dice.pick(CARGO), Finish::Plastic, 3)
      rig.piece(:crates, b, parent: roof, attach: Attach::Loose, density: 0.4) do |p|
        p.box(b, v(0.44, 0.4, 0.36), crate, collide: true)
        top = Paint.toon(dice.pick(CARGO), Finish::Plastic, 3)
        p.box(b + v(0, 0.36, 0), v(0.44, 0.32, 0.36), top)
        # Handle slots and moulded grid on the long faces.
        [-1, 1].each do |sz|
          p.box(b + v(0, 0.12, sz * 0.182), v(0.14, 0.04, 0.006), INK_BLACK, ink: false)
          p.box(b + v(0, 0.44, sz * 0.182), v(0.14, 0.04, 0.006), INK_BLACK, ink: false)
          [-0.12, 0.0, 0.12].each { |dx| p.box(b + v(dx, -0.06, sz * 0.182), v(0.05, 0.14, 0.006), INK_BLACK, ink: false) }
        end
      end
      c = v(-0.06, 2.18, 0.45)
      rig.piece(:mattress, c, parent: roof, attach: Attach::Loose, density: 0.3) do |p|
        p.cylinder(c, v(0.36, 1.3, 0.36), Paint.toon(dice.pick([0xe8708a, 0x6fb7e8, 0xf4c95a]), Finish::Cloth, 3), rotation: roll(HALF_PI), collide: true)
        [-0.4, 0.0, 0.4].each { |dx| p.cylinder(c + v(dx, 0, 0), v(0.38, 0.05, 0.38), ROPE, rotation: roll(HALF_PI), ink: false) }
        p.cylinder(c + v(0.651, 0, 0), v(0.26, 0.005, 0.26), WHITE, rotation: roll(HALF_PI), ink: false)
      end
    end

    # -------------------------------------------------------------------- scooter

    SCOOT_R     = 0.22_f32
    SCOOT_FRONT = 0.62_f32
    SCOOT_REAR  = -0.56_f32

    def self.scooter(dice : Dice, variant : Symbol? = nil) : VehicleDesign
      variant ||= weighted(dice, [{:plain, 3}, {:umbrella, 2}, {:shopping, 2}])
      l = livery(dice, [0xf4efe4, 0xff4fa3, 0x18a8c8, 0xf7c31f, 0x28c48a, 0xe3262f, 0x1b1b22, 0xb48cde])
      rig = Rig.new
      rig.piece(:frame, v(0, 0, 0)) do |p|
        # Floorboard with a ribbed rubber mat and side trims.
        p.box(v(0, 0.27, 0.06), v(0.4, 0.14, 0.56), l.body, collide: true)
        p.box(v(0, 0.345, 0.06), v(0.32, 0.02, 0.5), DARK, ink: false)
        5.times { |i| p.box(v(0, 0.358, -0.14 + i * 0.1), v(0.28, 0.01, 0.025), RUBBER, ink: false) }
        [-1, 1].each { |s| p.box(v(s * 0.203, 0.3, 0.06), v(0.01, 0.03, 0.52), CHROME, ink: false) }
        # Tall front apron with an emblem, side indicators and an inner leg shield with a bag hook.
        p.box(v(0, 0.64, 0.42), v(0.56, 0.66, 0.14), l.body, rotation: tilt(0.28), collide: true)
        p.box(v(0, 0.62, 0.35), v(0.38, 0.56, 0.04), DARK, rotation: tilt(0.28), ink: false)
        p.box(v(0, 0.72, 0.49), v(0.06, 0.5, 0.02), l.accent, rotation: tilt(0.28), ink: false)
        p.box(v(0, 0.5, 0.49), v(0.14, 0.05, 0.02), CHROME, rotation: tilt(0.28), ink: false)
        p.box(v(0, 0.36, 0.45), v(0.3, 0.06, 0.03), INK_BLACK, rotation: tilt(0.28), ink: false)
        [-1, 1].each { |s| p.box(v(s * 0.2, 0.88, 0.53), v(0.1, 0.05, 0.04), AMBER, rotation: tilt(0.28)) }
        p.box(v(0, 0.86, 0.32), v(0.05, 0.03, 0.06), CHROME, ink: false)
        # Fat rear body and rounded tail, with louvres on the side covers.
        p.box(v(0, 0.52, -0.3), v(0.38, 0.36, 0.62), l.panel, collide: true)
        p.sphere(v(0, 0.55, -0.6), v(0.38, 0.34, 0.34), l.body)
        p.box(v(0, 0.35, -0.3), v(0.36, 0.025, 0.6), DARK, ink: false)
        [-1, 1].each do |s|
          p.box(v(s * 0.195, 0.5, -0.3), v(0.01, 0.06, 0.5), l.accent, ink: false)
          3.times { |i| p.box(v(s * 0.192, 0.6, -0.12 - i * 0.05), v(0.01, 0.08, 0.02), INK_BLACK, ink: false) }
          p.box(v(s * 0.15, 0.62, -0.74), v(0.08, 0.05, 0.05), AMBER)
        end
        p.box(v(0, 0.62, -0.77), v(0.18, 0.08, 0.04), RED_LAMP)
        p.box(v(0, 0.62, -0.765), v(0.22, 0.11, 0.03), CHROME, ink: false)
        # CVT case on the left, muffler with heat shield on the right, rear hugger, plate and flap.
        p.box(v(0.13, 0.3, -0.4), v(0.1, 0.16, 0.5), STEEL)
        p.box(v(0.183, 0.31, -0.4), v(0.01, 0.1, 0.36), FIN, ink: false)
        3.times { |i| p.box(v(0.186, 0.32, -0.3 - i * 0.08), v(0.006, 0.06, 0.02), INK_BLACK, ink: false) }
        p.cylinder(v(-0.16, 0.3, -0.52), v(0.12, 0.42, 0.12), DARK, rotation: ALONG)
        p.box(v(-0.225, 0.32, -0.5), v(0.02, 0.09, 0.3), CHROME)
        p.box(v(-0.16, 0.3, -0.74), v(0.08, 0.08, 0.04), CHROME)
        p.rod(v(-0.12, 0.33, -0.3), v(-0.04, 0.3, -0.12), 0.04, STEEL, ink: false)
        p.box(v(0, 0.42, -0.8), v(0.2, 0.12, 0.02), PLATE)
        4.times { |i| p.box(v(-0.06 + i * 0.04, 0.41, -0.812), v(0.024, 0.05, 0.006), INK_BLACK, ink: false) }
        p.box(v(0, 0.26, -0.8), v(0.15, 0.17, 0.014), RUBBER)
        p.rod(v(0.16, 0.8, -0.62), v(-0.16, 0.8, -0.62), 0.03, CHROME)
        [-1, 1].each { |s| p.rod(v(s * 0.16, 0.8, -0.62), v(s * 0.17, 0.74, -0.3), 0.03, CHROME, ink: false) }
        # Centre stand folded up under the floor.
        p.box(v(0, 0.12, -0.2), v(0.26, 0.04, 0.05), STEEL, ink: false)
        p.box(v(0, 0.32, 0.2), v(0.07, 0.07, 0.07), Paint.toon(dice.pick(ACCENTS), Finish::Plastic, 2), ink: false) if variant != :shopping
      end
      fork = rig.piece(:fork, v(0, 0.95, 0.44), parent: 0, attach: Attach::Glue) do |p|
        p.rod(v(0.09, SCOOT_R, SCOOT_FRONT), v(0.04, 0.72, 0.5), 0.06, CHROME)
        p.rod(v(0.09, SCOOT_R - 0.02, SCOOT_FRONT), v(0.075, SCOOT_R + 0.2, SCOOT_FRONT - 0.04), 0.085, STEEL)
        p.box(v(0.1, SCOOT_R + 0.08, SCOOT_FRONT - 0.08), v(0.035, 0.08, 0.07), COMB, ink: false)
        # Deep front mudguard hugging the wheel, with a stripe.
        p.box(v(0, SCOOT_R + 0.25, SCOOT_FRONT), v(0.2, 0.08, 0.4), l.alt)
        p.box(v(0, SCOOT_R + 0.12, SCOOT_FRONT + 0.2), v(0.2, 0.22, 0.06), l.alt, rotation: tilt(0.4))
        p.box(v(0, SCOOT_R + 0.292, SCOOT_FRONT), v(0.05, 0.008, 0.36), l.accent, ink: false)
        p.box(v(0, 0.82, 0.48), v(0.16, 0.38, 0.12), l.body, rotation: tilt(0.28))
        # Handlebar cowl with a bezelled headlight, speedo and round mirrors.
        p.box(v(0, 1.03, 0.4), v(0.54, 0.13, 0.2), l.body)
        p.box(v(0, 1.0, 0.4), v(0.56, 0.025, 0.22), l.accent, ink: false)
        p.cylinder(v(0, 1.03, 0.5), v(0.19, 0.03, 0.19), CHROME, rotation: ALONG, ink: false)
        p.cylinder(v(0, 1.03, 0.51), v(0.15, 0.04, 0.15), LAMP, rotation: ALONG)
        p.box(v(0, 1.1, 0.38), v(0.18, 0.04, 0.12), DARK, ink: false)
        p.cylinder(v(0.03, 1.122, 0.38), v(0.08, 0.008, 0.08), WHITE, ink: false)
        p.box(v(0.04, 1.128, 0.38), v(0.03, 0.005, 0.005), COMB, rotation: JeepneyJam.yaw(0.5), ink: false)
        [-1, 1].each do |s|
          p.cylinder(v(s * 0.33, 1.04, 0.38), v(0.05, 0.13, 0.05), DARK, rotation: ACROSS)
          p.box(v(s * 0.3, 1.07, 0.45), v(0.14, 0.018, 0.025), STEEL, rotation: JeepneyJam.yaw(s * 0.25), ink: false)
          p.rod(v(s * 0.2, 1.08, 0.4), v(s * 0.26, 1.32, 0.38), 0.02, CHROME, ink: false)
          p.cylinder(v(s * 0.27, 1.35, 0.38), v(0.11, 0.03, 0.11), CHROME, rotation: ALONG)
          p.cylinder(v(s * 0.27, 1.35, 0.395), v(0.125, 0.012, 0.125), DARK, rotation: ALONG, ink: false)
        end
      end
      rig.piece(:front_wheel, v(0, SCOOT_R, SCOOT_FRONT), parent: fork, attach: Attach::Hinge) do |p|
        wheel(p, v(0, SCOOT_R, SCOOT_FRONT), SCOOT_R, 0.14_f32, Paint.toon(0x6a6a70, Finish::Metal, 2))
        p.cylinder(v(0.085, SCOOT_R, SCOOT_FRONT), v(0.26, 0.012, 0.26), CHROME, rotation: ACROSS, ink: false)
      end
      rig.piece(:rear_wheel, v(0, SCOOT_R, SCOOT_REAR), parent: 0, attach: Attach::Hinge) do |p|
        wheel(p, v(0, SCOOT_R, SCOOT_REAR), SCOOT_R, 0.15_f32, Paint.toon(0x6a6a70, Finish::Metal, 2))
      end
      rig.piece(:seat, v(0, 0.76, -0.28), parent: 0, attach: Attach::Glue) do |p|
        p.box(v(0, 0.76, -0.28), v(0.32, 0.13, 0.64), l.vinyl, collide: true)
        p.box(v(0, 0.79, -0.54), v(0.3, 0.06, 0.12), l.vinyl)
        p.box(v(0, 0.7, -0.28), v(0.3, 0.03, 0.6), DARK, ink: false)
        [-1, 1].each { |s| p.box(v(s * 0.162, 0.81, -0.28), v(0.012, 0.018, 0.62), l.accent, ink: false) }
        p.box(v(0, 0.83, -0.24), v(0.24, 0.02, 0.5), l.accent2, ink: false)
        [-0.38, -0.24, -0.1].each { |z| p.box(v(0, 0.842, z), v(0.25, 0.008, 0.014), l.vinyl, ink: false) }
        p.box(v(0, 0.77, 0.05), v(0.06, 0.04, 0.03), CHROME, ink: false)
        p.box(v(0, 0.84, -0.4), v(0.33, 0.02, 0.07), TAPE, ink: false) if dice.chance?(0.4)
      end
      seats = [Seat.new(v(0, 0.86, -0.16), 0_f32, :straddle)]
      case variant
      when :umbrella then umbrella(rig, dice)
      when :shopping then shopping_bag(rig, dice)
      else
        seats << Seat.new(v(0, 0.86, -0.46), 0_f32, :straddle) if dice.chance?(0.35)
      end
      VehicleDesign.new(:scooter, rig.blueprint, seats, 1.75_f32, 0.75_f32, 7_f32..10_f32, :horn_tiny)
    end

    # A tiered rainbow umbrella held up in the rider's left hand.
    private def self.umbrella(rig : Rig, dice : Dice) : Nil
      grip = v(0.28, 1.12, 0.1)
      top = v(0.2, 2.02, -0.06)
      palette = [0xff2d55, 0xffd60a, 0x30d158, 0x0a84ff, 0xbf5af2, 0xff9f0a, 0xf4efe4]
      first = dice.int(palette.size)
      colours = [palette[first], palette[(first + 1 + dice.int(palette.size - 1)) % palette.size], dice.pick(palette)]
      rig.piece(:umbrella, grip, parent: 0, attach: Attach::Loose, density: 0.15) do |p|
        p.rod(grip, top + v(0, 0.12, 0), 0.025, CHROME, ink: false)
        p.box(grip + v(0, -0.04, 0), v(0.04, 0.1, 0.04), DARK)
        # Eight sloping panels in alternating colours around the pole.
        8.times do |i|
          angle = i * ::Math::PI / 4
          out = v(::Math.sin(angle), 0, ::Math.cos(angle))
          p.wedge(top + out * 0.3_f32 + v(0, 0.06, 0), v(0.46, 0.2, 0.6), Paint.toon(colours[i % 2], Finish::Cloth, 2),
            rotation: JeepneyJam.yaw(angle))
        end
        p.cylinder(top + v(0, 0.1, 0), v(0.3, 0.12, 0.3), Paint.toon(colours[2], Finish::Cloth, 2))
        p.cylinder(top + v(0, 0.19, 0), v(0.06, 0.08, 0.06), CHROME)
        # Wire ribs under the canopy with white tips at the hem, and a runner on the pole.
        8.times do |i|
          angle = i * PI / 4 + PI / 8
          out = v(::Math.sin(angle), 0, ::Math.cos(angle))
          p.rod(top + v(0, 0.02, 0), top + out * 0.62_f32 + v(0, -0.08, 0), 0.012, DARK, ink: false)
          p.box(top + out * 0.63_f32 + v(0, -0.09, 0), v(0.025, 0.04, 0.025), WHITE, ink: false)
        end
        p.cylinder(grip + (top - grip) * 0.8_f32, v(0.05, 0.06, 0.05), DARK, rotation: Parts.align(UP, top - grip), ink: false)
        p.box(grip + v(0, -0.12, 0), v(0.012, 0.08, 0.012), ROPE, ink: false)
      end
    end

    private def self.shopping_bag(rig : Rig, dice : Dice) : Nil
      c = v(0, 0.6, 0.12)
      bag = Paint.toon(dice.pick([0xff2d55, 0xffd60a, 0x30d158, 0xf4efe4]), Finish::Plastic, 2)
      rig.piece(:bag, c, parent: 0, attach: Attach::Loose, density: 0.3) do |p|
        p.box(c, v(0.32, 0.32, 0.22), bag, collide: true)
        [-0.08, 0.08].each { |dx| p.box(c + v(dx, 0, 0), v(0.03, 0.33, 0.225), WHITE, ink: false) }
        p.box(c + v(0, 0.02, 0.112), v(0.2, 0.06, 0.01), Paint.toon(0x1f6fe0, Finish::Plastic, 1), ink: false)
        [-1, 1].each { |s| p.rod(c + v(s * 0.1, 0.16, 0), c + v(0, 0.42, 0.08), 0.025, bag, ink: false) }
        # Groceries poking out: leeks, a loaf, a bottle.
        p.cylinder(c + v(-0.07, 0.26, -0.03), v(0.05, 0.32, 0.05), Paint.toon(0x3fbf4a, Finish::Plastic, 1), rotation: tilt(-0.25))
        p.box(c + v(0.06, 0.2, -0.02), v(0.12, 0.12, 0.16), Paint.toon(0xd99a4e, Finish::Cloth, 2))
        p.cylinder(c + v(0.08, 0.22, 0.06), v(0.06, 0.24, 0.06), Paint.toon(0xe3262f, Finish::Plastic, 1))
      end
    end

    # ---------------------------------------------------------------------- etrike

    def self.etrike(dice : Dice, variant : Symbol? = nil) : VehicleDesign
      variant ||= weighted(dice, [{:passengers, 3}, {:jugs, 2}])
      l = livery(dice, [0x1f6fe0, 0x28c48a, 0xf4efe4, 0xf7c31f, 0x18a8c8, 0xff7a1a])
      rig = Rig.new
      front_r, rear_r = 0.22_f32, 0.25_f32
      front_z, rear_z = 0.86_f32, -0.68_f32
      rig.piece(:body, v(0, 0, 0)) do |p|
        # Tub: floor, skirts, fat nose cowl over the front wheel and a dashboard.
        p.box(v(0, 0.4, -0.08), v(1.02, 0.08, 1.9), DARK, collide: true)
        [-1, 1].each do |s|
          p.box(v(s * 0.52, 0.5, -0.08), v(0.05, 0.3, 1.9), l.body, collide: true)
          p.box(v(s * 0.548, 0.48, -0.08), v(0.01, 0.06, 1.8), l.accent, ink: false)
          # Arches over the back wheels.
          p.box(v(s * 0.55, 0.66, rear_z), v(0.16, 0.06, 0.66), l.alt)
          p.box(v(s * 0.42, 0.75, -1.04), v(0.12, 0.12, 0.03), RED_LAMP)
        end
        p.box(v(0, 0.66, 0.84), v(0.62, 0.52, 0.5), l.body, collide: true)
        p.wedge(v(0, 0.98, 0.78), v(0.62, 0.14, 0.38), l.body)
        p.box(v(0, 0.98, 0.56), v(1.0, 0.24, 0.16), l.alt)
        p.box(v(0, 1.11, 0.56), v(0.92, 0.03, 0.12), DARK, ink: false)
        [-1, 1].each do |s|
          p.cylinder(v(s * 0.2, 0.74, 1.095), v(0.18, 0.03, 0.18), CHROME, rotation: ALONG, ink: false)
          p.cylinder(v(s * 0.2, 0.74, 1.1), v(0.14, 0.04, 0.14), LAMP, rotation: ALONG)
          p.box(v(s * 0.29, 0.62, 1.1), v(0.06, 0.04, 0.03), AMBER, ink: false)
          # Mud flaps behind the rear wheels and a reflector on each corner.
          p.box(v(s * 0.55, 0.22, rear_z - 0.32), v(0.16, 0.22, 0.014), RUBBER)
          p.box(v(s * 0.5, 0.5, -1.055), v(0.06, 0.04, 0.01), REFLECTOR, ink: false)
          # Side step by the passenger door.
          p.box(v(s * 0.6, 0.3, -0.2), v(0.12, 0.03, 0.36), STEEL)
          p.box(v(s * 0.6, 0.318, -0.2), v(0.1, 0.008, 0.3), BOLT, ink: false)
        end
        p.box(v(0, 0.52, 1.1), v(0.5, 0.08, 0.03), l.accent, ink: false)
        # Grille slats between the lamps and a rubber-capped front bumper.
        3.times { |i| p.box(v(0, 0.66 + i * 0.05, 1.1), v(0.18, 0.02, 0.02), CHROME, ink: false) }
        p.box(v(0, 0.4, 1.12), v(0.68, 0.07, 0.07), CHROME)
        [-1, 1].each { |s| p.box(v(s * 0.34, 0.4, 1.12), v(0.06, 0.09, 0.09), RUBBER, ink: false) }
        # "E-TRIKE" lettering on the nose, battery box with vents and cables, rear bumper.
        front_name(p, 0_f32, 0.88_f32, 1.09_f32, 1, 0.5_f32, 0.12_f32, WHITE, l.alt, INK_BLACK, dice, 3)
        battery = Paint.toon(0x2a5a3a, Finish::Plastic, 3)
        p.box(v(0, 0.52, -0.35), v(0.6, 0.18, 0.4), battery)
        4.times { |i| p.box(v(-0.18 + i * 0.12, 0.612, -0.35), v(0.06, 0.008, 0.3), INK_BLACK, ink: false) }
        p.box(v(0.22, 0.63, -0.2), v(0.06, 0.04, 0.06), COMB, ink: false)
        p.box(v(-0.22, 0.63, -0.2), v(0.06, 0.04, 0.06), INK_BLACK, ink: false)
        p.rod(v(0.22, 0.63, -0.2), v(0.3, 0.5, 0.3), 0.025, COMB, ink: false)
        p.box(v(0, 0.42, -1.06), v(1.06, 0.1, 0.08), CHROME)
        p.box(v(0, 0.42, -1.105), v(1.0, 0.025, 0.01), INK_BLACK, ink: false)
        p.box(v(0, 0.6, -1.03), v(0.24, 0.12, 0.02), PLATE)
        4.times { |i| p.box(v(-0.075 + i * 0.05, 0.595, -1.042), v(0.03, 0.06, 0.006), INK_BLACK, ink: false) }
        p.box(v(0, 0.68, -1.036), v(0.26, 0.02, 0.01), l.accent2, ink: false)
        side_name(p, 0.525_f32, 1, 0.58_f32, 0.3_f32, 0.7_f32, 0.14_f32, l.accent, l.alt, INK_BLACK, dice, 3)
        side_name(p, -0.525_f32, -1, 0.58_f32, 0.3_f32, 0.7_f32, 0.14_f32, l.accent, l.alt, INK_BLACK, dice, 3)
      end
      fork = rig.piece(:bars, v(0, 1.1, 0.5), parent: 0, attach: Attach::Glue) do |p|
        p.rod(v(0, 0.98, 0.58), v(0, 1.2, 0.42), 0.05, STEEL)
        p.rod(v(0.32, 1.22, 0.4), v(-0.32, 1.22, 0.4), 0.035, CHROME)
        [-1, 1].each do |s|
          p.cylinder(v(s * 0.3, 1.22, 0.4), v(0.05, 0.12, 0.05), DARK, rotation: ACROSS)
          p.box(v(s * 0.26, 1.24, 0.46), v(0.14, 0.018, 0.025), STEEL, rotation: JeepneyJam.yaw(s * 0.25), ink: false)
          # Mirrors on stalks off the screen frame.
          p.rod(v(s * 0.5, 1.5, 0.68), v(s * 0.66, 1.56, 0.7), 0.02, DARK, ink: false)
          p.box(v(s * 0.69, 1.56, 0.7), v(0.1, 0.13, 0.03), DARK)
          p.box(v(s * 0.69, 1.56, 0.684), v(0.08, 0.11, 0.01), CHROME, ink: false)
        end
        # Throttle display, then the windscreen in a frame with a pair of wipers.
        p.box(v(0, 1.26, 0.44), v(0.16, 0.06, 0.08), DARK, ink: false)
        p.box(v(0, 1.29, 0.445), v(0.12, 0.008, 0.05), Paint.toon(0x30d158, Finish::Glass, 0), ink: false)
        screen = tilt(-0.15)
        glass_at = v(0, 1.42, 0.66)
        p.box(glass_at, v(0.96, 0.6, 0.03), GLASS, rotation: screen, ink: false)
        p.box(v(0, 1.72, 0.7), v(1.0, 0.05, 0.06), CHROME)
        p.box(glass_at + screen.rotate(v(0, -0.3, 0)), v(1.0, 0.04, 0.05), CHROME, rotation: screen, ink: false)
        [-1, 1].each do |s|
          p.box(glass_at + screen.rotate(v(s * 0.49, 0, 0)), v(0.03, 0.62, 0.05), CHROME, rotation: screen, ink: false)
          p.box(glass_at + screen.rotate(v(s * 0.22, -0.24, 0.022)), v(0.36, 0.018, 0.01), INK_BLACK, rotation: screen * roll(0.12), ink: false)
        end
        p.box(glass_at + screen.rotate(v(0, 0.24, 0.02)), v(0.9, 0.08, 0.008), l.accent, rotation: screen, ink: false)
      end
      rig.piece(:front_wheel, v(0, front_r, front_z), parent: fork, attach: Attach::Hinge) do |p|
        wheel(p, v(0, front_r, front_z), front_r, 0.15_f32, Paint.toon(0x6a6a70, Finish::Metal, 2))
      end
      [-1, 1].each_with_index do |s, i|
        at = v(s * 0.55, rear_r, rear_z)
        rig.piece({:rear_wheel_right, :rear_wheel_left}[i], at, parent: 0, attach: Attach::Hinge) { |p| wheel(p, at, rear_r, 0.16_f32, CHROME) }
      end
      rig.piece(:front_seat, v(0, 0.74, 0.14), parent: 0, attach: Attach::Stuck) do |p|
        p.box(v(0, 0.72, 0.14), v(0.92, 0.12, 0.42), l.vinyl, collide: true)
        p.box(v(0, 1.0, -0.07), v(0.92, 0.44, 0.08), l.vinyl)
        p.box(v(0, 0.785, 0.35), v(0.92, 0.02, 0.02), l.accent2, ink: false)
        [-0.3, -0.1, 0.1, 0.3].each { |x| p.box(v(x, 1.0, -0.028), v(0.014, 0.36, 0.008), l.accent2, ink: false) }
        p.box(v(0.2, 0.79, 0.16), v(0.2, 0.02, 0.2), TAPE, ink: false) if dice.chance?(0.5)
      end
      seats = [Seat.new(v(0.08, 0.8, 0.16), 0_f32, :sit)]
      if variant == :jugs
        bed = rig.piece(:bed, v(0, 0.66, -0.64), parent: 0, attach: Attach::Glue) do |p|
          p.box(v(0, 0.66, -0.64), v(1.0, 0.05, 0.8), STEEL, collide: true)
          [-1, 1].each { |s| p.box(v(s * 0.49, 0.8, -0.64), v(0.03, 0.24, 0.8), RUST) }
          p.box(v(0, 0.8, -1.03), v(1.0, 0.24, 0.03), RUST)
        end
        # Two rows of blue water jugs, then two more lying on top.
        [-0.44, -0.84].each_with_index do |z, row|
          at = v(0, 0.9, z)
          rig.piece({:jugs_front, :jugs_back}[row], at, parent: bed, attach: Attach::Loose, density: 1.6) do |p|
            [-0.3, 0.0, 0.3].each do |x|
              p.cylinder(at + v(x, 0, 0), v(0.27, 0.42, 0.27), JUG, collide: true)
              p.cylinder(at + v(x, 0.25, 0), v(0.1, 0.08, 0.1), CAP, ink: false) if row == 0
            end
          end
        end
        top = v(0, 1.25, -0.64)
        rig.piece(:jugs_top, top, parent: bed, attach: Attach::Loose, density: 1.6) do |p|
          [-0.16, 0.16].each do |x|
            p.cylinder(top + v(x, 0, 0), v(0.27, 0.42, 0.27), JUG, rotation: ALONG, collide: true)
          end
        end
      else
        rig.piece(:rear_seat, v(0, 0.74, -0.56), parent: 0, attach: Attach::Glue) do |p|
          p.box(v(0, 0.72, -0.58), v(0.92, 0.12, 0.4), l.vinyl, collide: true)
          p.box(v(0, 1.0, -0.36), v(0.92, 0.44, 0.08), l.vinyl)
          p.box(v(0, 0.785, -0.78), v(0.92, 0.02, 0.02), l.accent2, ink: false)
          [-0.3, -0.1, 0.1, 0.3].each { |x| p.box(v(x, 1.0, -0.402), v(0.014, 0.36, 0.008), l.accent2, ink: false) }
        end
        [-0.24, 0.24].each { |x| seats << Seat.new(v(x, 0.8, -0.6), ::Math::PI.to_f32, :sit) if dice.chance?(0.8) }
        seats << Seat.new(v(-0.3, 0.8, 0.16), 0_f32, :sit) if dice.chance?(0.5)
      end
      roof = rig.piece(:roof, v(0, 2.0, -0.15), parent: 0, attach: Attach::Glue, density: 0.5) do |p|
        [{0.5, 0.42}, {-0.5, 0.42}, {0.5, -0.98}, {-0.5, -0.98}].each do |(x, z)|
          p.rod(v(x, 0.56, z), v(x, 1.98, z), 0.045, CHROME)
        end
        p.box(v(0, 2.02, -0.2), v(1.2, 0.08, 2.0), l.alt, collide: true)
        p.box(v(0, 2.07, -0.2), v(1.08, 0.03, 1.86), WHITE, ink: false)
        [-1, 1].each { |s| p.box(v(s * 0.61, 1.94, -0.2), v(0.02, 0.12, 2.0), l.accent) }
        p.box(v(0, 1.94, 0.81), v(1.24, 0.12, 0.02), l.accent)
        # Solar-panel style ribs on the roof, a route board up front and a rear valance.
        [-0.7, -0.2, 0.3].each { |z| p.box(v(0, 2.09, z), v(1.0, 0.012, 0.03), l.alt, ink: false) }
        front_name(p, 0_f32, 2.18_f32, 0.72_f32, 1, 0.9_f32, 0.16_f32, WHITE, l.body, INK_BLACK, dice, 6)
        [-0.36, 0.36].each { |x| p.box(v(x, 2.08, 0.72), v(0.03, 0.08, 0.03), STEEL, ink: false) }
        p.box(v(0, 1.94, -1.21), v(1.24, 0.12, 0.02), l.accent)
        # Blue LED strip under the front edge.
        p.box(v(0, 1.875, 0.79), v(1.1, 0.02, 0.02), Paint.toon(0x5ac8fa, Finish::Glass, 0), ink: false)
      end
      # Clear plastic curtains half rolled up on each side.
      [-1, 1].each_with_index do |s, i|
        rig.piece({:curtain_right, :curtain_left}[i], v(s * 0.6, 1.7, -0.3), parent: roof, attach: Attach::Loose, density: 0.1) do |p|
          p.box(v(s * 0.6, 1.72, -0.3), v(0.015, 0.36, 1.3), CURTAIN)
          p.cylinder(v(s * 0.6, 1.52, -0.3), v(0.08, 1.32, 0.08), CURTAIN, rotation: ALONG)
          [-0.7, 0.1].each { |z| p.box(v(s * 0.6, 1.6, z), v(0.03, 0.22, 0.03), l.accent2, ink: false) }
        end
      end
      VehicleDesign.new(:etrike, rig.blueprint, seats, 2.3_f32, 1.25_f32, 4_f32..6_f32, :horn_tiny)
    end

    # --------------------------------------------------------------------- pedicab

    def self.pedicab(dice : Dice, variant : Symbol? = nil) : VehicleDesign
      variant ||= weighted(dice, [{:plain, 4}, {:laden, 2}, {:sleeper, 1}])
      l = livery(dice)
      rig = Rig.new
      bx = 0.32_f32
      sx = -0.36_f32
      r = 0.33_f32
      front_z, rear_z = 0.64_f32, -0.46_f32
      frame_colour = Paint.toon(dice.pick([0x1f6fe0, 0xe3262f, 0x1b1b22, 0x28c48a]), Finish::Paint, 4)
      rig.piece(:frame, v(0, 0, 0)) do |p|
        bb = v(bx, 0.3, -0.02)
        seat_top = v(bx, 0.88, -0.24)
        head = v(bx, 0.9, 0.44)
        p.rod(bb, seat_top, 0.045, frame_colour)
        p.rod(seat_top, head, 0.045, frame_colour)
        p.rod(bb, v(bx, 0.8, 0.46), 0.05, frame_colour)
        [-1, 1].each do |s|
          p.rod(bb, v(bx + s * 0.05, r, rear_z), 0.03, frame_colour, ink: false)
          p.rod(seat_top, v(bx + s * 0.05, r, rear_z), 0.03, frame_colour, ink: false)
        end
        # Chainring, chain run to the rear hub under a painted guard, cranks and pedals.
        p.cylinder(bb + v(-0.06, 0, 0), v(0.22, 0.02, 0.22), CHROME, rotation: ACROSS)
        p.cylinder(bb + v(-0.065, 0, 0), v(0.12, 0.02, 0.12), DARK, rotation: ACROSS, ink: false)
        [0.1, -0.1].each { |dy| p.rod(bb + v(-0.06, dy, 0), v(bx - 0.06, r + dy * 0.5, rear_z), 0.015, INK_BLACK, ink: false) }
        p.box(v(bx - 0.08, 0.38, (rear_z - 0.02) / 2), v(0.012, 0.08, 0.4), l.accent)
        p.cylinder(v(bx - 0.06, r, rear_z), v(0.1, 0.02, 0.1), STEEL, rotation: ACROSS, ink: false)
        p.rod(bb + v(-0.09, 0.0, 0), bb + v(-0.09, -0.04, 0.16), 0.03, STEEL, ink: false)
        p.rod(bb + v(0.06, 0.0, 0), bb + v(0.06, 0.04, -0.16), 0.03, STEEL, ink: false)
        p.box(bb + v(-0.14, -0.04, 0.16), v(0.09, 0.03, 0.05), DARK)
        p.box(bb + v(0.11, 0.04, -0.16), v(0.09, 0.03, 0.05), DARK)
        # Rear fender with a carrier rack, mud flap and a reflector.
        p.box(v(bx, r + 0.37, rear_z - 0.05), v(0.08, 0.03, 0.5), frame_colour, rotation: tilt(-0.2))
        p.box(v(bx, 0.62, rear_z - 0.36), v(0.06, 0.08, 0.02), RED_LAMP)
        p.box(v(bx, 0.8, rear_z), v(0.18, 0.02, 0.34), STEEL)
        [-1, 1].each { |s| p.rod(v(bx + s * 0.08, 0.8, rear_z - 0.15), v(bx + s * 0.05, r, rear_z), 0.018, STEEL, ink: false) }
        p.box(v(bx, 0.2, rear_z - 0.37), v(0.1, 0.18, 0.012), RUBBER)
        # Water bottle cage on the down tube and a dynamo light wire.
        p.cylinder(v(bx - 0.06, 0.58, 0.2), v(0.07, 0.2, 0.07), Paint.toon(dice.pick([0xff2d55, 0x30d158, 0x0a84ff]), Finish::Plastic, 1),
          rotation: tilt(0.8), ink: false)
        # Sidecar struts.
        [0.3, -0.36].each { |z| p.rod(v(bx, 0.32, z), v(-0.02, 0.3, z), 0.04, STEEL, ink: false) }
      end
      fork = rig.piece(:fork, v(bx, 0.9, 0.46), parent: 0, attach: Attach::Glue) do |p|
        [-1, 1].each { |s| p.rod(v(bx + s * 0.04, r, front_z), v(bx, 0.9, 0.46), 0.03, frame_colour, ink: false) }
        p.rod(v(bx, 0.86, 0.46), v(bx, 1.12, 0.4), 0.035, CHROME)
        p.rod(v(bx + 0.28, 1.14, 0.34), v(bx - 0.28, 1.14, 0.34), 0.03, CHROME)
        [-1, 1].each { |s| p.cylinder(v(bx + s * 0.26, 1.14, 0.34), v(0.045, 0.1, 0.045), DARK, rotation: ACROSS) }
        p.cylinder(v(bx + 0.16, 1.18, 0.34), v(0.07, 0.04, 0.07), CHROME)
        p.cylinder(v(bx + 0.16, 1.21, 0.34), v(0.02, 0.03, 0.02), CHROME, ink: false)
        p.cylinder(v(bx, 1.02, 0.52), v(0.11, 0.06, 0.11), CHROME, rotation: ALONG)
        p.cylinder(v(bx, 1.02, 0.552), v(0.08, 0.01, 0.08), LAMP, rotation: ALONG, ink: false)
        # Front mudguard and a wire basket on the bars.
        p.box(v(bx, r + 0.36, front_z + 0.02), v(0.07, 0.025, 0.46), frame_colour, rotation: tilt(0.1))
        p.box(v(bx, 1.0, 0.66), v(0.3, 0.02, 0.24), SPOKE)
        [-1, 1].each do |s|
          p.box(v(bx + s * 0.15, 1.18, 0.66), v(0.015, 0.015, 0.25), SPOKE, ink: false)
          p.box(v(bx, 1.18, 0.66 + s * 0.12), v(0.3, 0.015, 0.015), SPOKE, ink: false)
          [-1, 1].each { |t| p.box(v(bx + s * 0.15, 1.09, 0.66 + t * 0.12), v(0.012, 0.18, 0.012), SPOKE, ink: false) }
          p.box(v(bx + s * 0.075, 1.09, 0.78), v(0.008, 0.18, 0.008), SPOKE, ink: false)
        end
        p.rod(v(bx, 1.0, 0.56), v(bx, 0.86, 0.48), 0.02, STEEL, ink: false)
      end
      spokes = Paint.toon(0xc8c8cc, Finish::Metal, 2)
      rig.piece(:front_wheel, v(bx, r, front_z), parent: fork, attach: Attach::Hinge) { |p| spoked_wheel(p, v(bx, r, front_z), r, 0.05_f32, spokes) }
      rig.piece(:rear_wheel, v(bx, r, rear_z), parent: 0, attach: Attach::Hinge) { |p| spoked_wheel(p, v(bx, r, rear_z), r, 0.06_f32, spokes) }
      rig.piece(:saddle, v(bx, 0.94, -0.26), parent: 0, attach: Attach::Glue) do |p|
        p.box(v(bx, 0.94, -0.26), v(0.15, 0.07, 0.26), DARK, collide: true)
        p.wedge(v(bx, 0.94, -0.06), v(0.08, 0.06, 0.14), DARK)
        p.box(v(bx, 0.976, -0.28), v(0.1, 0.008, 0.16), l.accent, ink: false)
        p.rod(v(bx, 0.9, -0.24), v(bx, 0.84, -0.22), 0.03, CHROME, ink: false)
        [-1, 1].each { |s| p.rod(v(bx + s * 0.05, 0.9, -0.36), v(bx + s * 0.05, 0.86, -0.3), 0.02, CHROME, ink: false) }
      end
      side = rig.piece(:sidecar, v(sx, 0.5, -0.05), parent: 0, attach: Attach::Glue, density: 0.7) do |p|
        outer = -0.72_f32
        inner = -0.02_f32
        width = inner - outer
        p.box(v(sx, 0.32, -0.05), v(width, 0.05, 1.2), WOOD_DK, collide: true)
        p.box(v(outer, 0.55, -0.05), v(0.04, 0.42, 1.2), l.body, collide: true)
        p.box(v(inner, 0.5, -0.05), v(0.04, 0.32, 1.2), l.body)
        p.box(v(sx, 0.62, 0.55), v(width, 0.6, 0.04), l.panel, rotation: tilt(0.15))
        p.box(v(sx, 0.7, -0.65), v(width, 0.76, 0.04), l.body, collide: true)
        # Plank floor, steel edging and corner caps on the hand-built tub.
        [-0.2, 0.0, 0.2].each { |dx| p.box(v(sx + dx, 0.347, -0.05), v(0.008, 0.004, 1.18), INK_BLACK, ink: false) }
        p.box(v(outer - 0.022, 0.35, -0.05), v(0.01, 0.04, 1.2), STEEL, ink: false)
        p.box(v(outer - 0.02, 0.77, -0.05), v(0.03, 0.03, 1.22), STEEL)
        [0.55, -0.65].each { |z| p.box(v(outer - 0.01, 0.55, z), v(0.05, 0.44, 0.05), STEEL, ink: false) }
        # Piped vinyl cushion with a tufted backrest and a floor mat.
        p.box(v(sx, 0.56, -0.38), v(width - 0.06, 0.08, 0.34), l.vinyl)
        p.box(v(sx, 0.85, -0.6), v(width - 0.06, 0.4, 0.06), l.vinyl, ink: false)
        p.box(v(sx, 0.605, -0.21), v(width - 0.06, 0.016, 0.016), l.accent2, ink: false)
        [-0.18, 0.0, 0.18].each { |dx| p.box(v(sx + dx, 0.86, -0.566), v(0.012, 0.32, 0.008), l.accent2, ink: false) }
        p.box(v(sx, 0.35, 0.2), v(width - 0.12, 0.01, 0.4), Paint.toon(dice.pick(CARGO), Finish::Cloth, 3), ink: false)
        # Back: painted body number, a reflector pair and a mud flap.
        front_name(p, sx, 0.78_f32, -0.67_f32, -1, 0.42_f32, 0.16_f32, WHITE, INK_BLACK, l.accent, dice, 3)
        [-1, 1].each { |s| p.box(v(sx + s * 0.28, 0.48, -0.68), v(0.06, 0.06, 0.01), REFLECTOR, ink: false) }
        p.box(v(-0.76, 0.2, -0.43), v(0.12, 0.16, 0.012), RUBBER)
        p.box(v(outer - 0.022, 0.76, -0.05), v(0.01, 0.04, 1.2), l.accent2, ink: false)
        side_name(p, outer, -1, 0.56_f32, 0.0_f32, 0.8_f32, 0.18_f32, WHITE, l.alt, l.accent, dice, 4)
        front_name(p, sx, 0.66_f32, 0.58_f32, 1, 0.5_f32, 0.16_f32, l.accent, l.alt, WHITE, dice, 3)
        p.box(v(sx - 0.2, 0.86, -0.675), v(0.12, 0.12, 0.01), Paint.toon(dice.pick(ACCENTS), Finish::Plastic, 2), ink: false)
        # Posts for the tarp roof.
        [{outer, 0.5}, {inner, 0.5}, {outer, -0.64}, {inner, -0.64}].each do |(x, z)|
          p.rod(v(x, 0.6, z), v(x, 1.73, z), 0.03, STEEL, ink: false)
        end
      end
      rig.piece(:side_wheel, v(-0.76, 0.28, -0.1), parent: side, attach: Attach::Hinge) do |p|
        spoked_wheel(p, v(-0.76, 0.28, -0.1), 0.28_f32, 0.06_f32, spokes)
      end
      tarp = Paint.toon(dice.pick([0x1f6fe0, 0xff7a1a, 0x28c48a, 0xe3262f, 0xf7c31f]), Finish::Cloth, 3)
      rig.piece(:roof, v(sx, 1.75, -0.07), parent: side, attach: Attach::Glue, density: 0.3) do |p|
        p.box(v(sx, 1.75, -0.07), v(0.86, 0.05, 1.36), tarp, rotation: tilt(0.06), collide: true)
        p.box(v(sx, 1.67, 0.6), v(0.86, 0.14, 0.02), WHITE)
        p.box(v(sx, 1.67, 0.615), v(0.6, 0.06, 0.01), tarp, ink: false)
        [-1, 1].each { |s| p.box(v(sx + s * 0.43, 1.69, -0.07), v(0.02, 0.1, 1.36), tarp, ink: false) }
        # Scalloped valance along the sides and bamboo hoops holding the tarp up, tied with string.
        [-1, 1].each do |s|
          5.times { |i| p.box(v(sx + s * 0.44, 1.6, -0.6 + i * 0.27), v(0.012, 0.08, 0.16), i.even? ? WHITE : tarp, ink: false) }
        end
        [-0.5, 0.0, 0.4].each { |z| p.box(v(sx, 1.72 - z * 0.06, z), v(0.86, 0.03, 0.03), WOOD, ink: false) }
        [{-1, 0.5}, {1, 0.5}, {-1, -0.64}, {1, -0.64}].each do |(s, z)|
          p.box(v(sx + s * 0.35, 1.71, z), v(0.04, 0.04, 0.04), ROPE, ink: false)
        end
      end
      seats = [] of Seat
      case variant
      when :laden
        seats << Seat.new(v(bx, 1.0, -0.24), 0_f32, :pedal)
        a = v(sx, 0.6, -0.05)
        rig.piece(:load, a, parent: side, attach: Attach::Loose, density: 0.7) do |p|
          p.box(a + v(0, 0.02, -0.3), v(0.6, 0.38, 0.42), SACK, collide: true)
          p.box(a + v(0.02, 0.1, 0.16), v(0.46, 0.5, 0.4), Paint.toon(dice.pick(CARGO), Finish::Plastic, 3))
          p.box(a + v(0, 0.38, -0.25), v(0.52, 0.26, 0.38), SACK2, rotation: JeepneyJam.yaw(0.25))
          p.sphere(a + v(0.05, 0.45, 0.2), v(0.3, 0.2, 0.3), Paint.toon(0x3fbf4a, Finish::Cloth, 2))
        end
      when :sleeper
        # Parked: the driver naps in the sidecar with feet up on the front.
        seats << Seat.new(v(sx, 0.62, -0.38), 0_f32, :perch)
      else
        seats << Seat.new(v(bx, 1.0, -0.24), 0_f32, :pedal)
        seats << Seat.new(v(sx, 0.62, -0.38), 0_f32, :sit) if dice.chance?(0.7)
      end
      VehicleDesign.new(:pedicab, rig.blueprint, seats, 1.85_f32, 1.3_f32, 3_f32..4_f32, :bell)
    end
  end
end
