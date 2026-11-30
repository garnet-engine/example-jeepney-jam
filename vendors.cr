require "./kit"
require "./parts"
require "./actors"
require "./designs"

module JeepneyJam
  # Shared modelling kit for street stalls, props and critters: palettes and
  # small builders (wheels, umbrellas, painted signs, crowds). Every model is in
  # its local frame: origin on the ground at the centre, +Z toward the road
  # (the side customers face), +X left, +Y up, metres.
  module StreetKit
    extend self

    HALF_PI = (::Math::PI / 2).to_f32
    PI      = ::Math::PI.to_f32
    # Rotations that lay the Y-axis unit cylinder along X or Z.
    ALONG_X = Q.axis_angle(JeepneyJam.v(0, 0, 1), HALF_PI)
    ALONG_Z = Q.axis_angle(JeepneyJam.v(1, 0, 0), HALF_PI)
    ONE     = JeepneyJam.v(1, 1, 1)

    GAUDY = [0xff2d55, 0xffd60a, 0x30d158, 0x0a84ff, 0xbf5af2, 0xff9f0a, 0x00c7be, 0xff4fa3, 0xe3262f, 0x1f6fe0]

    STEEL      = Paint.toon(0xb9c2ca, Finish::Metal, 3)
    ALU        = Paint.toon(0xd8dee4, Finish::Metal, 2)
    DARK_STEEL = Paint.toon(0x3b3a40, Finish::Metal, 3)
    RUSTY      = Paint.toon(0x6e4a38, Finish::Metal, 4)
    CHROME     = Paint.toon(0xdfe4ec, Finish::Chrome, 2)
    RUBBER     = Paint.toon(0x2a2626, Finish::Plastic, 3)
    WOOD       = Paint.toon(0xa8743f, Finish::Wood, 3)
    DARK_WOOD  = Paint.toon(0x6b4423, Finish::Wood, 4)
    BAMBOO     = Paint.toon(0xd9b56a, Finish::Wood, 3)
    BAMBOO_DK  = Paint.toon(0xa8823a, Finish::Wood, 3)
    CREAM      = Paint.toon(0xf4efe4, Finish::Paint, 3)
    WHITE      = Paint.toon(0xfbfbf6, Finish::Plastic, 2)
    INKY       = Paint.toon(0x1c1a1e, Finish::Plastic, 2)
    TAPE       = Paint.toon(0xa6abb0, Finish::Cloth, 3)
    MASKING    = Paint.toon(0xe3d49a, Finish::Cloth, 3)
    CARDBOARD  = Paint.toon(0xc99a5b, Finish::Cloth, 4)
    GLASS      = Paint.toon(0xbfe6f0, Finish::Glass, 1)
    BRASS      = Paint.toon(0xe0a83a, Finish::Metal, 2)
    EMBER      = Paint.toon(0xff6a1a, Finish::Glass, 0)
    CHARCOAL   = Paint.toon(0x262224, Finish::Plaster, 4)
    ROPE       = Paint.toon(0x5a4632, Finish::Cloth, 3)
    LAMP       = Paint.toon(0xfff2a8, Finish::Glass, 0)
    TREAD      = Paint.toon(0x3d3838, Finish::Plastic, 3)
    LEAF       = [0x2f9e44, 0x3fbf4f, 0x1f7a3a, 0x7ccf3a].map { |c| Paint.toon(c, Finish::Cloth, 2) }
    RED_TEXT   = Paint.toon(0xd81e2a, Finish::Paint, 2)
    BLUE_TEXT  = Paint.toon(0x1a3fb0, Finish::Paint, 2)

    def v(x, y, z) : V
      JeepneyJam.v(x, y, z)
    end

    def paint(hex : Int32, finish : Finish = Finish::Paint, wear : Int32 = 3) : G::Material3D
      Paint.toon(hex, finish, wear)
    end

    # `count` different gaudy paints.
    def gaudy(dice : Dice, count : Int32, finish : Finish = Finish::Paint, wear : Int32 = 3) : Array(G::Material3D)
      pool = GAUDY.dup
      Array(G::Material3D).new(count) { Paint.toon(pool.delete_at(dice.int(pool.size)), finish, wear) }
    end

    def pitch(angle) : Q
      Q.axis_angle(v(1, 0, 0), angle.to_f32)
    end

    def roll(angle) : Q
      Q.axis_angle(v(0, 0, 1), angle.to_f32)
    end

    def turn(angle) : Q
      JeepneyJam.yaw(angle)
    end

    # Copies `sub` into `p`, placed at `at` with rotation `rotation`.
    def place(p : Parts, sub : Parts, at : V, rotation : Q = Q.new) : Nil
      p.concat(sub, M::Transform3D.new(at, rotation, ONE).matrix)
    end

    # A hand-painted board facing +Z (before `rotation`) with blocky lettering.
    def sign(p : Parts, at : V, width, height, board, letters : Array(G::Material3D), dice : Dice, *,
             rotation : Q = Q.new, count : Int32? = nil, depth = 0.04) : Nil
      w, h, d = width.to_f32, height.to_f32, depth.to_f32
      p.box(at, v(w, h, d), board, rotation: rotation)
      n = count || (w / (h * 0.62_f32)).to_i.clamp(2, 7)
      step = w * 0.86_f32 / n
      n.times do |i|
        x = -w * 0.43_f32 + step * (i + 0.5_f32)
        size = v(step * dice.range(0.55, 0.78), h * dice.range(0.48, 0.66), 0.012)
        tilt = roll(dice.range(-0.08, 0.08))
        p.box(at + rotation.rotate(v(x, h * dice.range(-0.04, 0.04), d / 2 + 0.006)), size, letters[i % letters.size],
          rotation: rotation * tilt, ink: false)
      end
    end

    # A strip of tape over a repair.
    def tape(p : Parts, at : V, size : V, rotation : Q = Q.new, material = TAPE) : Nil
      p.box(at, size, material, rotation: rotation, ink: false)
    end

    # A solid cart wheel centred on its axle, which runs along X: treaded tyre,
    # painted rim over a dark well, six flat spokes, a hub cap and its bolts.
    def cart_wheel(radius, width, rim : G::Material3D) : Parts
      r, w = radius.to_f32, width.to_f32
      p = Parts.new
      p.cylinder(v(0, 0, 0), v(r * 2, w, r * 2), RUBBER, rotation: ALONG_X)
      10.times do |i|
        a = i * 2 * PI / 10
        p.box(v(0, ::Math.cos(a) * r, ::Math.sin(a) * r), v(w * 0.8, 0.03, r * 0.3), TREAD, rotation: pitch(a), ink: false)
      end
      p.cylinder(v(0, 0, 0), v(r * 1.35, w + 0.02, r * 1.35), rim, rotation: ALONG_X)
      p.cylinder(v(0, 0, 0), v(r * 1.1, w + 0.03, r * 1.1), INKY, rotation: ALONG_X, ink: false)
      3.times { |i| p.box(v(0, 0, 0), v(w + 0.045, r * 1.12, 0.035), rim, rotation: pitch(i * PI / 3 + 0.3), ink: false) }
      p.cylinder(v(0, 0, 0), v(r * 0.4, w + 0.06, r * 0.4), STEEL, rotation: ALONG_X)
      [-1, 1].each { |s| p.box(v(s * (w / 2 + 0.032), 0, 0), v(0.008, 0.03, 0.03), BRASS, ink: false) }
      p
    end

    # A spoked bicycle wheel: a ring of tyre segments, spokes and hub, axle along X.
    def ring_wheel(radius, width, rim : G::Material3D, segments = 10) : Parts
      r, w = radius.to_f32, width.to_f32
      p = Parts.new
      seg = 2 * PI * r / segments * 1.08_f32
      segments.times do |i|
        a = i * 2 * PI / segments
        p.box(v(0, ::Math.cos(a) * r, ::Math.sin(a) * r), v(w, 0.05, seg), RUBBER, rotation: pitch(a))
        p.box(v(0, ::Math.cos(a) * (r - 0.035), ::Math.sin(a) * (r - 0.035)), v(w * 0.7, 0.02, seg), rim, rotation: pitch(a), ink: false)
      end
      p.cylinder(v(0, 0, 0), v(0.08, w + 0.04, 0.08), rim, rotation: ALONG_X)
      6.times { |i| p.box(v(i.even? ? 0.01 : -0.01, 0, 0), v(0.008, r * 1.86, 0.008), STEEL, rotation: pitch(i * PI / 6), ink: false) }
      p
    end

    # Hinged wheel piece that rolls about local X, with a sphere collider.
    def add_wheel(bp : Blueprint, parent : Int32, at : V, parts : Parts, radius) : Int32
      bp.add(:wheel, parts, at, parent: parent, attach: Attach::Hinge, axis: v(1, 0, 0), density: 1.2,
        colliders: [P::ColliderPart.new(:sphere, v(radius, 0, 0))])
    end

    # A beach umbrella: pole from the local origin, gaudy two-tone canopy at `height`.
    def umbrella(dice : Dice, height, radius) : {Parts, Array(P::ColliderPart)}
      h, r = height.to_f32, radius.to_f32
      a, b = gaudy(dice, 2, Finish::Cloth, 3)
      p = Parts.new
      p.rod(v(0, 0, 0), v(0, h + 0.12, 0), 0.04, STEEL)
      # Eight sloped panels in alternating colours make a striped, ridged canopy.
      chord = 2 * r * ::Math.sin(PI / 8).to_f32 * 1.04_f32
      8.times do |i|
        ang = i * PI / 4
        p.wedge(v(::Math.cos(ang) * r * 0.5, h + 0.17, ::Math.sin(ang) * r * 0.5), v(chord, 0.34, r), i.even? ? a : b,
          rotation: turn(HALF_PI - ang))
      end
      p.cylinder(v(0, h + 0.36, 0), v(0.08, 0.1, 0.08), CHROME)
      p.cylinder(v(0, h + 0.3, 0), v(0.16, 0.04, 0.16), b)
      # Wire ribs under each seam with white tips, a scalloped valance and a runner.
      8.times do |i|
        ang = i * PI / 4 + PI / 8
        out = v(::Math.cos(ang), 0, ::Math.sin(ang))
        p.rod(v(0, h + 0.1, 0) + out * (r * 0.1_f32), v(0, h, 0) + out * (r * 0.98_f32), 0.014, DARK_STEEL, ink: false)
        p.box(v(0, h - 0.01, 0) + out * r, v(0.03, 0.05, 0.03), WHITE, ink: false)
        ang2 = i * PI / 4
        p.box(v(::Math.cos(ang2) * r * 0.93, h - 0.04, ::Math.sin(ang2) * r * 0.93), v(chord * 0.7, 0.09, 0.012), i.even? ? b : a,
          rotation: turn(HALF_PI - ang2), ink: false)
      end
      p.cylinder(v(0, h * 0.82, 0), v(0.07, 0.08, 0.07), DARK_STEEL, ink: false)
      p.box(v(0.03, h * 0.6, 0), v(0.025, 0.12, 0.025), INKY, ink: false)
      tape(p, v(0, h * 0.45, 0), v(0.06, 0.12, 0.06), Q.new, MASKING)
      colliders = [P::ColliderPart.new(:box, v(r * 0.75, 0.12, r * 0.75), v(0, h, 0)),
                   P::ColliderPart.new(:box, v(0.03, h / 2, 0.03), v(0, h / 2, 0))]
      {p, colliders}
    end

    # A plain glass or plastic jar of something, lid on top and a paper label facing +Z.
    def jar(p : Parts, at : V, diameter, height, contents : G::Material3D, lid : G::Material3D, label : G::Material3D? = nil) : Nil
      d, h = diameter.to_f32, height.to_f32
      p.cylinder(at + v(0, h / 2, 0), v(d, h, d), contents)
      p.cylinder(at + v(0, h + 0.015, 0), v(d * 1.08, 0.03, d * 1.08), lid)
      if l = label
        p.box(at + v(0, h * 0.45, d / 2 - 0.004), v(d * 0.62, h * 0.38, 0.012), l, ink: false)
        p.box(at + v(0, h * 0.45, d / 2 + 0.003), v(d * 0.4, h * 0.08, 0.004), RED_TEXT, ink: false)
      end
    end

    # A price card on a stick: a white card with a red peso sign and a black number.
    def price_card(p : Parts, at : V, rotation : Q = Q.new, height = 0.16) : Nil
      h = height.to_f32
      p.box(at + rotation.rotate(v(0, -h / 2, 0)), v(0.012, h, 0.012), BAMBOO, rotation: rotation, ink: false)
      p.box(at, v(0.11, 0.075, 0.008), WHITE, rotation: rotation)
      p.box(at + rotation.rotate(v(-0.03, 0, 0.006)), v(0.025, 0.05, 0.004), RED_TEXT, rotation: rotation, ink: false)
      p.box(at + rotation.rotate(v(0.02, 0, 0.006)), v(0.045, 0.04, 0.004), INKY, rotation: rotation, ink: false)
    end

    # A knotted cluster of plastic bags hanging from `at` (local origin at the knot).
    def bag_bundle(dice : Dice, colours : Int32 = 3) : Parts
      p = Parts.new
      p.box(v(0, -0.03, 0), v(0.03, 0.06, 0.03), INKY, ink: false)
      palette = [0xf4f4ee, 0xff2d55, 0xffd60a, 0x30d158, 0x0a84ff]
      first = dice.int(palette.size)
      colours.times do |i|
        a = i * 2 * PI / colours
        mat = Paint.toon(palette[(first + i) % palette.size], Finish::Plastic, 1)
        at = v(::Math.cos(a) * 0.05, -0.17, ::Math.sin(a) * 0.05)
        p.box(at, v(0.11, 0.18, 0.06), mat, rotation: turn(a) * roll(0.12 * (i - 1)))
        p.box(at + v(0, 0.12, 0), v(0.04, 0.08, 0.04), mat, ink: false)
      end
      p
    end

    # Monobloc plastic chair facing +Z, seat 0.44 m up.
    def monobloc(color : G::Material3D, with_back = true) : Parts
      p = Parts.new
      p.box(v(0, 0.44, 0.02), v(0.46, 0.04, 0.44), color, collide: true)
      p.box(v(0, 0.415, 0.235), v(0.46, 0.07, 0.03), color)
      [-1, 1].each do |sx|
        [-1, 1].each do |sz|
          p.rod(v(sx * 0.2, 0.43, sz * 0.18), v(sx * 0.25, 0, sz * 0.23), 0.05, color)
          p.box(v(sx * 0.25, 0.012, sz * 0.23), v(0.07, 0.025, 0.07), INKY, ink: false)
        end
      end
      # Rolled front lip, drain holes and the moulded brand badge under the seat.
      p.box(v(0, 0.43, 0.245), v(0.44, 0.05, 0.03), color)
      [-0.08, 0.08].each { |x| p.box(v(x, 0.461, 0.05), v(0.03, 0.006, 0.03), INKY, ink: false) }
      p.box(v(0, 0.415, -0.19), v(0.12, 0.03, 0.006), INKY, ink: false)
      monobloc_back(p, color, v(0, 0, 0)) if with_back
      p
    end

    def monobloc_back(p : Parts, color : G::Material3D, at : V) : Nil
      p.box(at + v(0, 0.7, -0.22), v(0.44, 0.42, 0.035), color, rotation: pitch(-0.16), collide: true)
      shade = Paint.toon(0x1c1a1e, Finish::Plastic, 1)
      3.times { |i| p.box(at + v(-0.12 + i * 0.12, 0.74, -0.2), v(0.05, 0.2, 0.03), shade, rotation: pitch(-0.16), ink: false) }
      [-1, 1].each do |sx|
        p.box(at + v(sx * 0.245, 0.62, -0.01), v(0.045, 0.03, 0.38), color)
        p.rod(at + v(sx * 0.245, 0.62, 0.17), at + v(sx * 0.235, 0.45, 0.2), 0.035, color)
      end
    end

    # A ring of people facing `target`, in front of the stall (toward +Z).
    def crowd(dice : Dice, target : V, near, half_width, min = 3, max = 8) : Array(Seat)
      n = min + dice.int(max - min + 1)
      front = n > 5 ? (n + 1) // 2 : n
      seats = [] of Seat
      n.times do |i|
        row = i < front ? 0 : 1
        k = row == 0 ? i : i - front
        count = row == 0 ? front : n - front
        spread = {half_width.to_f32 + 0.3_f32, count * 0.33_f32}.max + row * 0.2_f32
        t = count == 1 ? 0.5_f32 : k / (count - 1).to_f32
        x = (t - 0.5_f32) * 2 * spread + (row == 1 ? 0.3_f32 : 0_f32) + dice.range(-0.1, 0.1)
        edge = (x / spread).clamp(-1, 1)
        z = near.to_f32 + 0.3_f32 * (1 - edge * edge) + row * 0.7_f32 + dice.range(-0.1, 0.1)
        yaw = ::Math.atan2(target.x - x, target.z - z).to_f32
        seats << Seat.new(v(x, 0, z), yaw, :stand)
      end
      seats
    end
  end

  # Street vendor stalls. Each factory returns a breakable stall, where its
  # vendor stands and where a crowd of 3–8 gathers in front.
  module Stalls
    extend StreetKit
    alias K = StreetKit

    KINDS = [:fishball, :taho, :isaw, :sorbetes, :fruit, :halo_halo, :balut]

    def self.random(dice : Dice) : StallDesign
      build(dice.pick(KINDS), dice)
    end

    def self.build(kind : Symbol, dice : Dice) : StallDesign
      case kind
      when :fishball  then fishball(dice)
      when :taho      then taho(dice)
      when :isaw      then isaw(dice)
      when :sorbetes  then sorbetes(dice)
      when :fruit     then fruit(dice)
      when :halo_halo then halo_halo(dice)
      when :balut     then balut(dice)
      else                 raise ArgumentError.new("Unknown stall #{kind}")
      end
    end

    # Wheeled fishball cart: hot oil wok, skewers, sauce jars, gas canister, umbrella.
    def self.fishball(dice : Dice) : StallDesign
      bp = Blueprint.new
      body, trim, lid = gaudy(dice, 3)
      p = Parts.new
      p.box(v(0, 0.62, 0), v(1.3, 0.5, 0.74), body, collide: true)
      p.box(v(0, 0.885, 0), v(1.42, 0.05, 0.84), K::STEEL)
      p.box(v(0, 0.36, 0), v(1.34, 0.06, 0.78), trim)
      sign(p, v(0, 0.64, 0.385), 1.06, 0.3, K::CREAM, [K::RED_TEXT, K::BLUE_TEXT], dice, count: 5)
      # Front stand legs, a low shelf for the gas, a push handle at the back.
      [-1, 1].each { |s| p.rod(v(s * 0.55, 0.36, 0.3), v(s * 0.58, 0, 0.33), 0.045, K::STEEL) }
      p.box(v(0, 0.2, 0.0), v(1.1, 0.04, 0.6), K::WOOD)
      [-1, 1].each { |s| p.rod(v(s * 0.5, 0.36, -0.1), v(s * 0.5, 0.2, -0.1), 0.03, K::STEEL, ink: false) }
      [-1, 1].each { |s| p.rod(v(s * 0.45, 0.8, -0.37), v(s * 0.45, 0.96, -0.62), 0.035, K::STEEL) }
      p.rod(v(-0.52, 0.96, -0.62), v(0.52, 0.96, -0.62), 0.045, K::RUBBER)
      tape(p, v(0.3, 0.96, -0.62), v(0.14, 0.06, 0.06), Q.new, K::MASKING)
      tape(p, v(-0.48, 0.48, 0.373), v(0.24, 0.06, 0.012), roll(0.5))
      tape(p, v(-0.48, 0.48, 0.373), v(0.24, 0.06, 0.012), roll(-0.5))
      # Steel corner guards, a rolled top edge and a kick plate.
      [-1, 1].each do |sx|
        [-1, 1].each { |sz| p.box(v(sx * 0.65, 0.62, sz * 0.37), v(0.035, 0.5, 0.035), K::STEEL, ink: false) }
        p.box(v(sx * 0.653, 0.62, 0), v(0.01, 0.34, 0.5), trim, ink: false)
        p.box(v(sx * 0.658, 0.62, 0), v(0.01, 0.2, 0.3), K::CREAM, ink: false)
      end
      p.box(v(0, 0.86, 0.425), v(1.42, 0.03, 0.02), K::CHROME, ink: false)
      p.box(v(0, 0.41, 0.374), v(1.2, 0.04, 0.012), K::DARK_STEEL, ink: false)
      price_card(p, v(0.62, 1.04, 0.38), K.turn(0.2))
      # Burner ring with a flame guard, a stack of plastic cups, a tissue roll and a vinegar bottle.
      p.cylinder(v(0.25, 0.93, 0.02), v(0.44, 0.06, 0.44), K::DARK_STEEL)
      4.times { |i| p.box(v(0.25, 0.92, 0.02), v(0.5, 0.05, 0.03), K::DARK_STEEL, rotation: K.turn(i * K::PI / 4), ink: false) }
      p.cylinder(v(0.6, 1.0, -0.3), v(0.1, 0.2, 0.1), Paint.toon(0xe8f4ff, Finish::Glass, 1))
      3.times { |i| p.cylinder(v(0.6, 0.93 + i * 0.05, -0.3), v(0.108, 0.012, 0.108), K::WHITE, ink: false) }
      p.cylinder(v(0.6, 0.97, -0.08), v(0.11, 0.1, 0.11), K::WHITE)
      p.cylinder(v(0.6, 0.97, -0.08), v(0.035, 0.105, 0.035), K::DARK_STEEL, ink: false)
      p.cylinder(v(-0.6, 1.0, 0.25), v(0.06, 0.18, 0.06), Paint.toon(0xf0f0e0, Finish::Glass, 1))
      p.cylinder(v(-0.6, 1.1, 0.25), v(0.03, 0.05, 0.03), K::RED_TEXT, ink: false)
      cart = bp.add(:cart, p, density: 1.5)

      [-1, 1].each { |s| add_wheel(bp, cart, v(s * 0.73, 0.3, -0.08), cart_wheel(0.3, 0.08, trim), 0.3) }

      w = Parts.new
      w.sphere(v(0, 0.06, 0), v(0.6, 0.18, 0.6), K::DARK_STEEL)
      w.cylinder(v(0, 0.11, 0), v(0.62, 0.08, 0.62), K::DARK_STEEL)
      w.cylinder(v(0, 0.152, 0), v(0.55, 0.02, 0.55), Paint.toon(0xe0a020, Finish::Glass, 1), ink: false)
      balls = [Paint.toon(0xc8782a, Finish::Plastic, 2), Paint.toon(0xe89a3a, Finish::Plastic, 2), Paint.toon(0xf2d0a0, Finish::Plastic, 2)]
      5.times do |i|
        a = i * 2 * K::PI / 5 + dice.range(0, 0.4)
        r = dice.range(0.05, 0.2)
        w.sphere(v(::Math.cos(a) * r, 0.17, ::Math.sin(a) * r), v(0.07, 0.065, 0.07), balls[i % 3])
      end
      1.times { |i| w.box(v(-0.1 + i * 0.18, 0.165, 0.06 - i * 0.12), v(0.16, 0.035, 0.045), Paint.toon(0x8a4a22, Finish::Plastic, 2), rotation: K.turn(dice.range(0, 3))) }
      [-1, 1].each { |s| w.box(v(s * 0.34, 0.13, 0), v(0.08, 0.03, 0.06), K::RUBBER) }
      w.rod(v(-0.1, 0.16, -0.15), v(-0.25, 0.45, -0.35), 0.015, K::STEEL)
      w.cylinder(v(-0.08, 0.165, -0.12), v(0.12, 0.02, 0.12), K::STEEL, rotation: K.pitch(0.3), ink: false)
      # Tempura kwek-kwek draining on a rack hooked over the rim.
      w.box(v(0.0, 0.2, -0.28), v(0.26, 0.012, 0.1), K::STEEL, ink: false)
      3.times { |i| w.box(v(-0.08 + i * 0.08, 0.225, -0.28), v(0.05, 0.04, 0.06), Paint.toon(0xff7a1a, Finish::Plastic, 2), ink: false) }
      bp.add(:wok, w, v(0.25, 0.96, 0.02), parent: cart, attach: Attach::Glue, density: 1.4)

      s = Parts.new
      s.cylinder(v(0, 0.07, 0), v(0.11, 0.14, 0.11), lid)
      6.times do |i|
        a = i * 2 * K::PI / 6
        tip = v(::Math.cos(a) * 0.08, 0.36 + dice.range(-0.04, 0.04), ::Math.sin(a) * 0.08)
        s.rod(v(0, 0.03, 0), tip, 0.012, K::BAMBOO, ink: false)
        s.sphere(tip - v(0, 0.06, 0), v(0.05, 0.05, 0.05), balls[i % 3]) if i < 3
      end
      bp.add(:skewers, s, v(-0.55, 0.91, -0.22), parent: cart, density: 0.5)

      sauces = [0x7a3a16, 0xd2321e, 0xe8d9a0]
      sauces.each_with_index do |hex, i|
        j = Parts.new
        jar(j, v(0, 0, 0), 0.12, 0.18, Paint.toon(hex, Finish::Glass, 2), lid, K::CREAM)
        j.rod(v(0.02, 0.1, 0), v(0.05, 0.3, -0.02), 0.012, K::STEEL, ink: false)
        j.box(v(0.055, 0.3, -0.02), v(0.02, 0.015, 0.04), K::STEEL, ink: false)
        bp.add(:jar, j, v(-0.12 - i * 0.17, 0.91, 0.25), parent: cart, density: 0.8)
      end

      g = Parts.new
      tank = Paint.toon(dice.pick([0xd8262f, 0x1f5fbf, 0xf2c21a]), Finish::Paint, 4)
      g.cylinder(v(0, 0.2, 0), v(0.3, 0.36, 0.3), tank)
      g.sphere(v(0, 0.38, 0), v(0.3, 0.12, 0.3), tank)
      g.cylinder(v(0, 0.47, 0), v(0.16, 0.07, 0.16), K::STEEL)
      g.cylinder(v(0, 0.52, 0), v(0.06, 0.06, 0.06), K::BRASS)
      g.rod(v(0, 0.53, 0), v(0.4, 0.66, 0.05), 0.03, Paint.toon(0xe05a1a, Finish::Plastic, 3))
      # Collar with carry slots, a foot ring and a white brand band.
      [-1, 1].each { |s| g.box(v(s * 0.07, 0.5, 0), v(0.03, 0.08, 0.14), K::STEEL) }
      g.cylinder(v(0, 0.025, 0), v(0.26, 0.05, 0.26), K::DARK_STEEL, ink: false)
      g.cylinder(v(0, 0.22, 0), v(0.305, 0.06, 0.305), K::CREAM, ink: false)
      g.box(v(0, 0.22, 0.152), v(0.1, 0.03, 0.006), K::RED_TEXT, ink: false)
      g.box(v(0.03, 0.535, 0.03), v(0.06, 0.03, 0.06), Paint.toon(0xf2c21a, Finish::Plastic, 3), ink: false)
      bp.add(:canister, g, v(-0.2, 0.22, 0.0), parent: cart, density: 2.0)

      # A styro cooler of frozen fishballs on the low shelf.
      o = Parts.new
      o.box(v(0, 0.13, 0), v(0.36, 0.26, 0.28), K::WHITE)
      o.box(v(0, 0.275, 0), v(0.38, 0.04, 0.3), K::WHITE)
      tape(o, v(0, 0.2, 0.141), v(0.05, 0.16, 0.012), Q.new, Paint.toon(0x2a6fd0, Finish::Cloth, 3))
      o.box(v(0.1, 0.12, 0.141), v(0.1, 0.06, 0.006), K::RED_TEXT, ink: false)
      bp.add(:cooler, o, v(0.3, 0.22, 0.02), K.turn(dice.range(-0.2, 0.2)), parent: cart, density: 0.5)

      # Plastic bags for take-away sauce, knotted to the push handle.
      bp.add(:bags, bag_bundle(dice), v(-0.36, 0.96, -0.63), parent: cart, attach: Attach::Ball, swing: 0.8, density: 0.2)

      up, cols = umbrella(dice, 1.5, 1.0)
      bp.add(:umbrella, up, v(-0.6, 0.9, -0.33), K.roll(dice.range(-0.1, 0.1)) * K.pitch(dice.range(0.02, 0.12)),
        parent: cart, attach: Attach::Glue, density: 0.3, colliders: cols)

      StallDesign.new(:fishball, bp, Seat.new(v(0, 0, -0.95), 0_f32, :stand),
        crowd(dice, v(0, 0, 0), 0.9, 0.8), v(0.85, 1.25, 0.75), :none)
    end

    # The taho vendor's bamboo shoulder pole with two swinging aluminium buckets.
    # The vendor stands at the centre facing +X, pole on the right shoulder.
    def self.taho(dice : Dice) : StallDesign
      bp = Blueprint.new
      towel, band = gaudy(dice, 2, Finish::Cloth, 3)
      y, z = 1.38_f32, 0.18_f32
      p = Parts.new
      p.rod(v(-0.9, y, z), v(0.9, y + 0.02, z), 0.065, K::BAMBOO)
      [-0.6, -0.2, 0.25, 0.65].each { |x| p.cylinder(v(x, y, z), v(0.08, 0.025, 0.08), K::BAMBOO_DK, rotation: K::ALONG_X, ink: false) }
      p.box(v(0.02, y + 0.02, z), v(0.3, 0.06, 0.13), towel)
      p.box(v(0.1, y - 0.1, z + 0.06), v(0.14, 0.22, 0.02), towel, ink: false)
      tape(p, v(-0.82, y, z), v(0.08, 0.08, 0.08), Q.new, K::TAPE)
      tape(p, v(0.84, y, z), v(0.08, 0.08, 0.08), Q.new, K::MASKING)
      # Rope loops and a strainer and ladle hooked on the pole.
      [-0.82, 0.82].each { |x| p.box(v(x, y + 0.05, z), v(0.03, 0.05, 0.09), K::ROPE, ink: false) }
      p.rod(v(-0.4, y, z + 0.04), v(-0.42, y - 0.38, z + 0.06), 0.014, K::ALU, ink: false)
      p.cylinder(v(-0.42, y - 0.42, z + 0.06), v(0.11, 0.04, 0.11), K::ALU)
      p.rod(v(0.4, y, z + 0.04), v(0.38, y - 0.3, z + 0.08), 0.012, K::ALU, ink: false)
      p.box(v(0.38, y - 0.33, z + 0.08), v(0.1, 0.012, 0.1), K::STEEL, ink: false)
      pole = bp.add(:pole, p, density: 0.6)

      bp.add(:bags, bag_bundle(dice, 2), v(-0.6, y - 0.02, z - 0.02), parent: pole, attach: Attach::Ball, swing: 0.8, density: 0.2)

      [-1, 1].each do |side|
        b = Parts.new
        3.times do |i|
          a = i * 2 * K::PI / 3 + 0.5
          b.rod(v(0, 0, 0), v(::Math.cos(a) * 0.18, -0.7, ::Math.sin(a) * 0.18), 0.014, K::ROPE, ink: false)
        end
        b.box(v(0, -0.02, 0), v(0.05, 0.06, 0.05), K::DARK_STEEL)
        b.cylinder(v(0, -0.92, 0), v(0.38, 0.4, 0.38), K::ALU)
        b.cylinder(v(0, -0.725, 0), v(0.42, 0.035, 0.42), K::ALU)
        b.cylinder(v(0, -0.95, 0), v(0.39, 0.04, 0.39), band, ink: false)
        b.box(v(0.15, -0.85, 0.12), v(0.08, 0.12, 0.03), Paint.toon(0x9aa2a8, Finish::Metal, 4), rotation: K.turn(0.8), ink: false)
        # Rolled foot, riveted rope lugs and a hand-painted name facing the street.
        b.cylinder(v(0, -1.11, 0), v(0.4, 0.03, 0.4), K::ALU, ink: false)
        3.times do |i|
          a = i * 2 * K::PI / 3 + 0.5
          b.box(v(::Math.cos(a) * 0.19, -0.76, ::Math.sin(a) * 0.19), v(0.05, 0.05, 0.05), K::DARK_STEEL, rotation: K.turn(-a), ink: false)
        end
        b.box(v(0, -0.86, 0.191), v(0.22, 0.09, 0.006), K::CREAM, ink: false)
        3.times { |i| b.box(v(-0.06 + i * 0.06, -0.86, 0.195), v(0.035, 0.06, 0.004), i == 1 ? band : K::RED_TEXT, ink: false) }
        bucket = bp.add(:bucket, b, v(side * 0.82, y, z), parent: pole, attach: Attach::Ball, swing: 0.7, density: 1.6,
          colliders: [P::ColliderPart.new(:box, v(0.2, 0.2, 0.2), v(0, -0.92, 0))])
        l = Parts.new
        l.cylinder(v(0, 0, 0), v(0.4, 0.03, 0.4), K::ALU)
        l.cylinder(v(0, 0.03, 0), v(0.07, 0.05, 0.07), K::INKY)
        l.cylinder(v(0, 0.016, 0), v(0.3, 0.008, 0.3), K::STEEL, ink: false)
        # Lid handles and a towel tucked under the rim.
        [-1, 1].each { |k| l.box(v(k * 0.19, 0.0, 0), v(0.04, 0.02, 0.08), K::DARK_STEEL, ink: false) }
        l.box(v(0, -0.06, 0.19), v(0.14, 0.12, 0.012), towel, rotation: K.roll(0.15) * K.pitch(0.1))
        lid = bp.add(:lid, l, v(0, -0.69, 0), parent: bucket, attach: Attach::Glue, density: 0.5)
        if side > 0
          c = Parts.new
          cup = Paint.toon(0xeef6ff, Finish::Glass, 1)
          [-0.06, 0.07].each_with_index do |x, k|
            c.cylinder(v(x, 0.15 + k * 0.03, 0), v(0.09, 0.3 + k * 0.06, 0.09), cup)
            3.times { |r| c.cylinder(v(x, 0.05 + r * 0.09, 0), v(0.098, 0.015, 0.098), K::ALU, ink: false) }
          end
          bp.add(:cups, c, v(0, 0.02, 0), parent: lid, density: 0.3)
        else
          j = Parts.new
          jar(j, v(0, 0, 0), 0.14, 0.14, Paint.toon(0x8a3a12, Finish::Glass, 1), K::INKY)
          j.rod(v(0.04, 0.1, 0), v(0.12, 0.3, 0.05), 0.016, K::ALU)
          j.cylinder(v(0.12, 0.3, 0.05), v(0.07, 0.04, 0.07), K::ALU)
          # A sago jar beside the arnibal.
          jar(j, v(-0.12, 0, 0.03), 0.1, 0.11, Paint.toon(0xf0e6d0, Finish::Glass, 1), K::INKY)
          4.times { |k| j.box(v(-0.14 + (k % 2) * 0.04, 0.05 + (k // 2) * 0.035, 0.08), v(0.02, 0.02, 0.006), Paint.toon(0x6b3a1e, Finish::Plastic, 1), ink: false) }
          bp.add(:syrup, j, v(0.02, 0.02, 0.02), parent: lid, density: 0.6)
        end
      end

      StallDesign.new(:taho, bp, Seat.new(v(0, 0, 0), K::HALF_PI, :stand),
        crowd(dice, v(0, 0, 0.18), 1.0, 0.9), v(1.05, 0.75, 0.45), :tahoo)
    end

    # Street barbecue: charcoal trough, grate, two rows of skewers, a fan on a small table.
    def self.isaw(dice : Dice) : StallDesign
      bp = Blueprint.new
      cloth, panel = gaudy(dice, 2, Finish::Plastic, 3)
      gx = 0.35_f32
      p = Parts.new
      p.box(v(gx, 0.78, 0), v(1.0, 0.18, 0.42), K::RUSTY, collide: true)
      p.box(v(gx, 0.86, 0), v(0.92, 0.02, 0.34), K::CHARCOAL, ink: false)
      [-1, 1].each do |sx|
        [-1, 1].each { |sz| p.rod(v(gx + sx * 0.44, 0.7, sz * 0.17), v(gx + sx * 0.48, 0, sz * 0.2), 0.04, K::DARK_STEEL) }
      end
      p.rod(v(gx - 0.46, 0.3, 0.18), v(gx + 0.46, 0.3, 0.18), 0.03, K::DARK_STEEL, ink: false)
      sign(p, v(gx, 0.78, 0.215), 0.8, 0.14, panel, [K::CREAM], dice, count: 4, depth: 0.012)
      tape(p, v(gx + 0.42, 0.74, 0.215), v(0.05, 0.2, 0.014))
      # Rolled lip, air vents along the back, wire handles at each end and an ash pan.
      p.box(v(gx, 0.875, 0), v(1.03, 0.02, 0.45), K::RUSTY, ink: false)
      5.times { |i| p.box(v(gx - 0.32 + i * 0.16, 0.74, -0.212), v(0.08, 0.04, 0.006), K::CHARCOAL, ink: false) }
      [-1, 1].each do |sx|
        p.rod(v(gx + sx * 0.5, 0.82, -0.12), v(gx + sx * 0.6, 0.84, -0.1), 0.02, K::DARK_STEEL, ink: false)
        p.rod(v(gx + sx * 0.5, 0.82, 0.12), v(gx + sx * 0.6, 0.84, 0.1), 0.02, K::DARK_STEEL, ink: false)
        p.rod(v(gx + sx * 0.6, 0.84, -0.1), v(gx + sx * 0.6, 0.84, 0.1), 0.035, K::DARK_WOOD)
      end
      p.box(v(gx, 0.3, 0), v(0.8, 0.03, 0.34), K::DARK_STEEL)
      [{-0.2, 0.04}, {0.1, -0.06}, {0.28, 0.08}].each { |(dx, dz)| p.box(v(gx + dx, 0.33, dz), v(0.06, 0.03, 0.05), K::CHARCOAL, ink: false) }
      # A sack of charcoal slumped against a leg.
      p.box(v(gx + 0.36, 0.17, -0.34), v(0.3, 0.34, 0.2), Paint.toon(0xd9c9a0, Finish::Cloth, 4), rotation: K.turn(0.3) * K.roll(0.1))
      p.box(v(gx + 0.36, 0.2, -0.235), v(0.18, 0.1, 0.006), K::INKY, rotation: K.turn(0.3) * K.roll(0.1), ink: false)
      # A pamaypay (woven fan) left on the grill's corner.
      p.box(v(gx - 0.42, 0.9, 0.16), v(0.16, 0.012, 0.18), K::BAMBOO, rotation: K.turn(0.4))
      p.rod(v(gx - 0.42, 0.9, 0.16), v(gx - 0.56, 0.9, 0.24), 0.02, K::BAMBOO_DK, ink: false)
      grill = bp.add(:grill, p, density: 1.5)

      g = Parts.new
      [-1, 1].each { |sz| g.box(v(0, 0, sz * 0.19), v(1.02, 0.02, 0.02), K::DARK_STEEL) }
      7.times { |i| g.box(v(-0.45 + i * 0.15, 0, 0), v(0.012, 0.012, 0.4), K::DARK_STEEL, ink: false) }
      bp.add(:grate, g, v(gx, 0.885, 0), parent: grill, attach: Attach::Glue, density: 1.2)

      meats = [0x7a2410, 0xc0451a, 0xd8762a].map { |c| Paint.toon(c, Finish::Plastic, 1) }
      [-1, 1].each do |row|
        s = Parts.new
        5.times do |i|
          x = row * (0.07 + i * 0.085)
          s.rod(v(x, 0, -0.32), v(x, 0, 0.12), 0.012, K::BAMBOO, ink: false)
          s.box(v(x, 0.02, 0.02), v(0.055, 0.05, 0.24), meats[(i + (row > 0 ? 1 : 0)) % 3], rotation: K.turn(dice.range(-0.08, 0.08)))
        end
        bp.add(:skewers, s, v(gx, 0.905, 0.02), parent: grill, density: 0.6)
      end

      c = Parts.new
      7.times do |i|
        mat = i % 3 == 0 ? K::EMBER : K::CHARCOAL
        c.box(v(dice.range(-0.42, 0.42), dice.range(0, 0.02), dice.range(-0.14, 0.14)), v(0.09, 0.06, 0.08), mat,
          rotation: K.turn(dice.range(0, 3)) * K.roll(dice.range(-0.3, 0.3)), ink: mat != K::EMBER)
      end
      bp.add(:charcoal, c, v(gx, 0.87, 0), parent: grill, density: 0.8)

      t = Parts.new
      t.box(v(0, 0.75, 0), v(0.66, 0.04, 0.55), K::WOOD, collide: true)
      t.box(v(0, 0.775, 0), v(0.68, 0.012, 0.57), cloth, ink: false)
      [-1, 1].each do |sx|
        [-1, 1].each { |sz| t.rod(v(sx * 0.28, 0.73, sz * 0.22), v(sx * 0.29, 0, sz * 0.23), 0.04, K::DARK_WOOD) }
      end
      jar(t, v(-0.22, 0.78, 0.15), 0.08, 0.2, Paint.toon(0xe8dca0, Finish::Glass, 1), K::RED_TEXT, K::CREAM)
      jar(t, v(-0.1, 0.78, 0.18), 0.08, 0.16, Paint.toon(0x3a1a0e, Finish::Glass, 1), K::RED_TEXT, K::CREAM)
      # Spiced vinegar bowl with onion and cucumber bits, a stack of paper plates, a cup of sticks.
      t.cylinder(v(0.23, 0.81, 0.17), v(0.16, 0.06, 0.16), K::WHITE)
      t.cylinder(v(0.23, 0.835, 0.17), v(0.13, 0.012, 0.13), Paint.toon(0xc8a050, Finish::Glass, 1), ink: false)
      4.times { |i| t.box(v(0.2 + (i % 2) * 0.06, 0.845, 0.14 + (i // 2) * 0.06), v(0.03, 0.015, 0.03), i.even? ? K::LEAF[1] : K::CREAM, ink: false) }
      t.cylinder(v(-0.22, 0.8, -0.17), v(0.16, 0.05, 0.16), K::CREAM)
      t.cylinder(v(-0.22, 0.826, -0.17), v(0.14, 0.008, 0.14), K::RED_TEXT, ink: false)
      t.cylinder(v(-0.02, 0.84, -0.2), v(0.08, 0.13, 0.08), Paint.toon(0x1f6fe0, Finish::Plastic, 2))
      5.times { |i| t.rod(v(-0.02, 0.84, -0.2), v(-0.02 + (i - 2) * 0.02, 1.02, -0.2 + (i % 2) * 0.02), 0.008, K::BAMBOO, ink: false) }
      # Cloth skirt hem and a cross brace.
      t.box(v(0, 0.72, 0.284), v(0.68, 0.06, 0.008), cloth, ink: false)
      t.rod(v(-0.28, 0.25, 0.22), v(0.28, 0.25, 0.22), 0.025, K::DARK_WOOD, ink: false)
      price_card(t, v(0.27, 0.95, 0.2), K.turn(-0.2))
      sign(t, v(0, 0.58, 0.28), 0.46, 0.2, K::CARDBOARD, [K::INKY, K::RED_TEXT], dice, count: 4, depth: 0.01, rotation: K.pitch(-0.1))
      table = bp.add(:table, t, v(-0.55, 0, 0), parent: grill, attach: Attach::Glue)

      r = Parts.new
      r.box(v(0, 0.015, 0), v(0.4, 0.03, 0.26), K::STEEL)
      raw = [0xe8a0a0, 0xd06a6a, 0xf0d0b0].map { |c| Paint.toon(c, Finish::Plastic, 1) }
      4.times do |i|
        r.rod(v(-0.15 + i * 0.1, 0.04, -0.12), v(-0.15 + i * 0.1, 0.04, 0.16), 0.01, K::BAMBOO, ink: false)
        r.box(v(-0.15 + i * 0.1, 0.05, 0.03), v(0.04, 0.03, 0.16), raw[i % 3])
        r.box(v(-0.15 + i * 0.1, 0.07, 0.03), v(0.03, 0.01, 0.14), raw[(i + 1) % 3], ink: false)
      end
      bp.add(:tray, r, v(-0.05, 0.78, 0.05), parent: table, density: 0.7)

      f = Parts.new
      blade = Paint.toon(dice.pick([0x1f6fe0, 0x30d158, 0xff4fa3]), Finish::Plastic, 2)
      f.cylinder(v(0, 0.02, 0), v(0.2, 0.04, 0.2), K::WHITE)
      f.rod(v(0, 0.04, 0), v(0, 0.3, 0), 0.03, K::WHITE)
      f.cylinder(v(-0.04, 0.32, 0), v(0.11, 0.14, 0.11), K::WHITE, rotation: K::ALONG_X)
      f.cylinder(v(0.06, 0.32, 0), v(0.34, 0.06, 0.34), Paint.toon(0xcfd6dc, Finish::Glass, 2), rotation: K::ALONG_X)
      3.times { |i| f.box(v(0.1, 0.32, 0), v(0.015, 0.26, 0.08), blade, rotation: K.pitch(i * 2 * K::PI / 3 + 0.3), ink: false) }
      # Guard bars across the face, a hub badge and the speed buttons.
      4.times { |i| f.box(v(0.13, 0.32, 0), v(0.008, 0.33, 0.012), K::WHITE, rotation: K.pitch(i * K::PI / 4), ink: false) }
      f.cylinder(v(0.14, 0.32, 0), v(0.07, 0.01, 0.07), blade, rotation: K::ALONG_X, ink: false)
      3.times { |i| f.box(v(-0.05 + i * 0.04, 0.045, 0.06), v(0.025, 0.012, 0.025), i == 0 ? K::RED_TEXT : K::INKY, ink: false) }
      bp.add(:fan, f, v(0.18, 0.77, -0.15), K.turn(0.25), parent: table, density: 0.6)

      StallDesign.new(:isaw, bp, Seat.new(v(gx, 0, -0.62), 0_f32, :stand),
        crowd(dice, v(0, 0, 0), 0.85, 0.95), v(1.0, 0.5, 0.45), :none)
    end

    # Painted wooden ice cream cart: three tub lids, cones, a hand bell, umbrella.
    def self.sorbetes(dice : Dice) : StallDesign
      bp = Blueprint.new
      body, trim, band, dot = gaudy(dice, 4, Finish::Paint, 3)
      p = Parts.new
      p.box(v(0, 0.68, 0), v(1.0, 0.58, 0.62), body, collide: true)
      p.box(v(0, 0.985, 0), v(1.12, 0.05, 0.72), K::CREAM)
      p.box(v(0, 0.41, 0), v(1.06, 0.06, 0.68), trim)
      [-1, 1].each do |sx|
        [-1, 1].each { |sz| p.box(v(sx * 0.5, 0.68, sz * 0.31), v(0.07, 0.6, 0.07), trim) }
      end
      p.box(v(0, 0.53, 0.312), v(0.92, 0.07, 0.01), band, ink: false)
      sign(p, v(0, 0.76, 0.32), 0.82, 0.24, K::CREAM, [K::RED_TEXT, K::BLUE_TEXT], dice, count: 6, depth: 0.015)
      [-0.3, 0.0, 0.3].each { |x| p.cylinder(v(x, 0.53, 0.318), v(0.07, 0.01, 0.07), dot, rotation: K::ALONG_Z, ink: false) }
      [-1, 1].each do |sx|
        p.box(v(sx * 0.503, 0.7, 0), v(0.01, 0.34, 0.46), band, ink: false)
        p.cylinder(v(sx * 0.509, 0.7, 0), v(0.16, 0.01, 0.16), dot, rotation: K::ALONG_X, ink: false)
      end
      # Pinstriped frames around the side panels and the front.
      [-1, 1].each do |sx|
        [-1, 1].each do |k|
          p.box(v(sx * 0.507, 0.7 + k * 0.2, 0), v(0.008, 0.02, 0.5), dot, ink: false)
          p.box(v(sx * 0.507, 0.7, k * 0.25), v(0.008, 0.42, 0.02), dot, ink: false)
        end
        # Carved corner finials on the top.
        [-1, 1].each do |sz|
          p.box(v(sx * 0.52, 1.04, sz * 0.33), v(0.08, 0.06, 0.08), trim)
          p.wedge(v(sx * 0.52, 1.1, sz * 0.33), v(0.06, 0.07, 0.06), band, rotation: K.pitch(-K::HALF_PI))
        end
      end
      [-1, 1].each { |k| p.box(v(0, 0.53 + k * 0.05, 0.315), v(0.94, 0.012, 0.008), dot, ink: false) }
      # Crown board at the back with the vendor's painted name, a scalloped crest and stars.
      sign(p, v(0, 1.18, -0.33), 1.0, 0.34, trim, [K::CREAM, dot], dice, count: 4, depth: 0.04)
      5.times do |i|
        x = -0.4 + i * 0.2
        p.box(v(x, 1.39 - (i - 2).abs * 0.03, -0.33), v(0.16, 0.1, 0.035), i.even? ? band : dot)
      end
      [-1, 1].each { |sx| p.box(v(sx * 0.46, 1.18, -0.305), v(0.06, 0.06, 0.012), K::CREAM, rotation: K.roll(0.785), ink: false) }
      # Axle bar, bottom shelf and the hand-scoop on top.
      p.rod(v(-0.58, 0.32, -0.05), v(0.58, 0.32, -0.05), 0.04, K::DARK_STEEL, ink: false)
      p.box(v(0, 0.2, -0.05), v(0.8, 0.03, 0.4), K::DARK_WOOD)
      p.cylinder(v(-0.47, 1.04, 0.27), v(0.07, 0.05, 0.07), K::CHROME)
      p.rod(v(-0.47, 1.04, 0.27), v(-0.3, 1.06, 0.32), 0.02, K::CHROME, ink: false)
      # A bag of pandesal for ice cream sandwiches.
      p.box(v(-0.12, 1.06, -0.22), v(0.2, 0.12, 0.14), Paint.toon(0xf4e8c8, Finish::Plastic, 1), rotation: K.turn(0.3))
      p.box(v(-0.12, 1.06, -0.22), v(0.21, 0.04, 0.145), K::RED_TEXT, rotation: K.turn(0.3), ink: false)
      [-1, 1].each { |s| p.rod(v(s * 0.4, 0.62, 0.3), v(s * 0.42, 0, 0.32), 0.05, K::DARK_WOOD) }
      [-1, 1].each { |s| p.rod(v(s * 0.4, 0.85, -0.31), v(s * 0.4, 0.92, -0.62), 0.04, K::DARK_WOOD) }
      p.rod(v(-0.46, 0.92, -0.62), v(0.46, 0.92, -0.62), 0.05, K::WOOD)
      tape(p, v(-0.2, 0.92, -0.62), v(0.12, 0.07, 0.07))
      tape(p, v(0.42, 0.5, 0.315), v(0.18, 0.05, 0.012), K.roll(0.3), K::MASKING)
      cart = bp.add(:cart, p, density: 1.3)

      [-1, 1].each { |s| add_wheel(bp, cart, v(s * 0.6, 0.32, -0.05), cart_wheel(0.32, 0.07, band), 0.32) }

      flavours = [0x8a4fc8, 0xf6c344, 0x6b3a1e, 0xff8fb0, 0x8fd16a]
      [-0.3, 0.0, 0.3].each_with_index do |x, i|
        t = Parts.new
        t.cylinder(v(0, 0.03, 0), v(0.25, 0.06, 0.25), K::ALU)
        t.cylinder(v(0, 0.065, 0), v(0.26, 0.025, 0.26), Paint.toon(flavours[(i + dice.int(2)) % 5], Finish::Paint, 2), ink: false)
        t.cylinder(v(0, 0.09, 0), v(0.29, 0.03, 0.29), K::CHROME)
        t.cylinder(v(0, 0.12, 0), v(0.07, 0.05, 0.07), K::CHROME)
        t.box(v(0, 0.15, 0), v(0.1, 0.02, 0.02), K::CHROME, ink: false)
        bp.add(:tub, t, v(x, 1.0, 0.07), parent: cart, density: 0.9)
      end

      c = Parts.new
      cone = Paint.toon(0xd9a55a, Finish::Wood, 2)
      c.cylinder(v(0, 0.09, 0), v(0.13, 0.18, 0.13), trim)
      c.cylinder(v(0, 0.25, 0), v(0.075, 0.22, 0.075), cone)
      # Waffle lines on the stacked cones and a sleeve of sugar cones in paper.
      3.times { |k| c.cylinder(v(0, 0.17 + k * 0.06, 0), v(0.078, 0.008, 0.078), Paint.toon(0xa8703a, Finish::Wood, 2), ink: false) }
      c.box(v(-0.14, 0.1, 0.13), v(0.08, 0.2, 0.08), K::WHITE, rotation: K.turn(0.4))
      c.box(v(-0.14, 0.1, 0.13), v(0.082, 0.05, 0.082), K::RED_TEXT, rotation: K.turn(0.4), ink: false)
      [{-0.12, 0.0}, {0.0, 0.12}, {0.1, -0.06}].each_with_index do |(x, z), i|
        c.cylinder(v(x, 0.24, z), v(0.06, 0.1, 0.06), cone)
        c.sphere(v(x, 0.31, z), v(0.085, 0.08, 0.085), Paint.toon(flavours[i], Finish::Plastic, 1))
      end
      bp.add(:cones, c, v(0.6, 1.0, -0.22), parent: cart, density: 0.3)

      b = Parts.new
      b.box(v(0, -0.04, 0), v(0.02, 0.08, 0.02), K::ROPE, ink: false)
      b.sphere(v(0, -0.12, 0), v(0.11, 0.13, 0.11), K::BRASS)
      b.cylinder(v(0, -0.17, 0), v(0.14, 0.03, 0.14), K::BRASS)
      b.rod(v(0, -0.08, 0), v(0, 0.06, 0), 0.03, K::DARK_WOOD)
      bp.add(:bell, b, v(0.25, 0.9, -0.62), parent: cart, attach: Attach::Ball, swing: 0.8, density: 1.5)

      up, cols = umbrella(dice, 1.45, 0.95)
      bp.add(:umbrella, up, v(-0.5, 0.98, -0.3), K.roll(dice.range(-0.12, 0.12)) * K.pitch(dice.range(0.02, 0.1)),
        parent: cart, attach: Attach::Glue, density: 0.3, colliders: cols)

      StallDesign.new(:sorbetes, bp, Seat.new(v(0, 0, -0.95), 0_f32, :stand),
        crowd(dice, v(0, 0, 0), 0.85, 0.7), v(0.8, 1.25, 0.75), :bell)
    end

    # Fruit stand under a tarp: mango pyramids on trays, banana bunches, a scale.
    def self.fruit(dice : Dice) : StallDesign
      bp = Blueprint.new
      cloth, crate = gaudy(dice, 2, Finish::Plastic, 3)
      tarp = Paint.toon(dice.pick([0x1e88e5, 0xe53935, 0x43a047, 0xfb8c00]), Finish::Cloth, 3)
      patch = Paint.toon(dice.pick([0xffd60a, 0xbf5af2, 0x00c7be]), Finish::Cloth, 3)
      p = Parts.new
      p.box(v(0, 0.78, 0), v(1.6, 0.05, 0.8), K::WOOD, collide: true)
      p.box(v(0, 0.81, 0), v(1.62, 0.012, 0.82), cloth, ink: false)
      p.box(v(0, 0.71, 0.405), v(1.6, 0.12, 0.02), K::DARK_WOOD)
      [-1, 1].each do |sx|
        [-1, 1].each { |sz| p.box(v(sx * 0.74, 0.38, sz * 0.34), v(0.06, 0.76, 0.06), K::DARK_WOOD) }
      end
      p.box(v(0.35, 0.17, 0), v(0.5, 0.3, 0.36), crate)
      [0.0].each { |dz| p.sphere(v(0.3 + dz, 0.33, dz), v(0.1, 0.08, 0.12), Paint.toon(0x9ccf3a, Finish::Skin, 0)) }
      # Handle slots and ribs on the crate, a second crate and a cardboard box beside it.
      [-1, 1].each do |sz|
        p.box(v(0.35, 0.26, sz * 0.182), v(0.14, 0.04, 0.006), K::INKY, ink: false)
        [-0.15, 0.0, 0.15].each { |dx| p.box(v(0.35 + dx, 0.12, sz * 0.182), v(0.06, 0.12, 0.006), K::INKY, ink: false) }
      end
      p.box(v(-0.3, 0.14, -0.05), v(0.42, 0.28, 0.34), K::CARDBOARD, rotation: K.turn(0.15))
      p.box(v(-0.3, 0.282, -0.05), v(0.02, 0.006, 0.34), K::TAPE, rotation: K.turn(0.15), ink: false)
      p.box(v(-0.3, 0.16, 0.122), v(0.16, 0.08, 0.006), K::RED_TEXT, rotation: K.turn(0.15), ink: false)
      # Table cross braces and a striped oilcloth edge.
      [-1, 1].each { |sz| p.rod(v(-0.74, 0.3, sz * 0.34), v(0.74, 0.3, sz * 0.34), 0.03, K::DARK_WOOD, ink: false) }
      4.times { |i| p.box(v(-0.6 + i * 0.4, 0.71, 0.417), v(0.2, 0.1, 0.006), cloth, ink: false) }
      sign(p, v(-0.35, 0.56, 0.43), 0.5, 0.24, K::CARDBOARD, [K::INKY, K::RED_TEXT], dice, count: 5, depth: 0.01, rotation: K.roll(0.06))
      tape(p, v(-0.58, 0.67, 0.44), v(0.06, 0.08, 0.012), Q.new, K::MASKING)
      table = bp.add(:table, p, density: 1.2)

      t = Parts.new
      [-1, 1].each do |sx|
        t.rod(v(sx * 0.86, 0, 0.5), v(sx * 0.86, 1.95, 0.5), 0.05, K::BAMBOO)
        t.rod(v(sx * 0.86, 0, -0.45), v(sx * 0.86, 2.25, -0.45), 0.05, K::BAMBOO)
      end
      t.rod(v(-0.9, 1.92, 0.5), v(0.9, 1.92, 0.5), 0.045, K::BAMBOO)
      t.box(v(0, 2.12, 0.02), v(2.05, 0.03, 1.25), tarp, rotation: K.pitch(0.26))
      t.box(v(0.45, 2.15, -0.12), v(0.5, 0.012, 0.4), patch, rotation: K.pitch(0.26), ink: false)
      tape(t, v(-0.5, 2.06, 0.28), v(0.4, 0.012, 0.08), K.pitch(0.26) * K.turn(0.3))
      3.times { |i| t.box(v(-0.68 + i * 0.68, 1.88, 0.63), v(0.66, 0.16, 0.02), i.even? ? patch : tarp, rotation: K.pitch(0.08)) }
      # Rope lashings at the post tops, a back rail and a painted "FRESH" board.
      [-1, 1].each do |sx|
        t.box(v(sx * 0.86, 1.92, 0.5), v(0.07, 0.06, 0.07), K::ROPE, ink: false)
        t.box(v(sx * 0.86, 2.2, -0.45), v(0.07, 0.06, 0.07), K::ROPE, ink: false)
        t.rod(v(sx * 0.86, 1.2, 0.5), v(sx * 0.86, 1.2, -0.45), 0.035, K::BAMBOO, ink: false)
      end
      t.rod(v(-0.9, 2.2, -0.45), v(0.9, 2.2, -0.45), 0.045, K::BAMBOO)
      sign(t, v(0, 1.62, -0.45), 0.8, 0.2, K::CREAM, [K::RED_TEXT, Paint.toon(0x2f9e44, Finish::Paint, 2)], dice, count: 5, depth: 0.02)
      [-1, 1].each { |sx| t.rod(v(sx * 0.3, 1.72, -0.45), v(sx * 0.3, 2.2, -0.45), 0.012, K::ROPE, ink: false) }
      canopy = bp.add(:canopy, t, parent: table, attach: Attach::Glue, density: 0.4,
        colliders: [P::ColliderPart.new(:box, v(1.0, 0.18, 0.6), v(0, 2.1, 0)),
                    P::ColliderPart.new(:box, v(0.9, 0.95, 0.04), v(0, 0.95, 0.5))])

      ripe = [0xffb52e, 0xf7d23e, 0xf29a1e, 0xb8c83a].map { |c| Paint.toon(c, Finish::Skin, 0) }
      [-0.55, -0.15, 0.25].each_with_index do |x, i|
        m = Parts.new
        m.cylinder(v(0, 0.015, 0), v(0.38, 0.03, 0.38), K::BAMBOO)
        5.times do |k|
          a = k * 2 * K::PI / 5 + dice.range(0, 0.3)
          m.sphere(v(::Math.cos(a) * 0.11, 0.07, ::Math.sin(a) * 0.11), v(0.1, 0.085, 0.13), ripe[(k + i) % 4], rotation: K.turn(a))
        end
        [-1, 1].each { |s| m.sphere(v(s * 0.05, 0.14, 0.0), v(0.1, 0.085, 0.13), ripe[(i + s + 4) % 4], rotation: K.turn(dice.range(0, 3))) }
        m.sphere(v(0, 0.21, 0), v(0.1, 0.085, 0.13), ripe[i % 4], rotation: K.turn(0.4))
        price_card(m, v(0.15, 0.24, 0.1), K.turn(dice.range(-0.3, 0.3)), 0.2)
        bp.add(:mangoes, m, v(x, 0.82, 0.12 - (i % 2) * 0.12), parent: table, density: 0.7)
      end

      yellow = Paint.toon(0xffd23a, Finish::Skin, 0)
      green = Paint.toon(0xa8d040, Finish::Skin, 0)
      stem = Paint.toon(0x5a4022, Finish::Wood, 3)
      [-0.5, 0.45].each_with_index do |x, i|
        h = Parts.new
        h.rod(v(0, 0.05, 0), v(0, -0.38, 0), 0.04, stem)
        h.rod(v(0, 0.05, 0), v(0, 0.12, 0), 0.015, K::ROPE, ink: false)
        6.times do |k|
          a = k * 2 * K::PI / 6 + i
          h.box(v(::Math.sin(a) * 0.07, -0.12 - (k % 3) * 0.08, ::Math.cos(a) * 0.07), v(0.045, 0.2, 0.045),
            k == 4 ? green : yellow, rotation: K.turn(a) * K.pitch(0.45))
        end
        bp.add(:bananas, h, v(x, 1.8, 0.5), parent: canopy, attach: Attach::Ball, swing: 0.8, density: 0.6)
      end
      l = Parts.new
      l.rod(v(-0.12, 0.03, 0), v(0.14, 0.03, 0), 0.035, stem)
      5.times do |k|
        l.box(v(-0.06 + (k % 3) * 0.05, 0.04 + (k // 3) * 0.035, 0.09), v(0.045, 0.04, 0.2), yellow, rotation: K.turn(-0.15 + k * 0.05) * K.pitch(-0.25))
      end
      bp.add(:bananas, l, v(0.6, 0.82, 0.05), K.turn(0.3), parent: table, density: 0.6)

      s = Parts.new
      s.box(v(0, 0.08, 0), v(0.2, 0.16, 0.16), K::RED_TEXT)
      s.cylinder(v(0, 0.1, 0.085), v(0.12, 0.01, 0.12), K::WHITE, rotation: K::ALONG_Z)
      s.cylinder(v(0, 0.18, 0), v(0.26, 0.02, 0.26), K::STEEL)
      s.box(v(0, 0.1, 0.088), v(0.08, 0.008, 0.004), K::INKY, rotation: K.roll(0.4), ink: false)
      s.cylinder(v(0, 0.1, 0.087), v(0.02, 0.006, 0.02), K::RED_TEXT, rotation: K::ALONG_Z, ink: false)
      s.cylinder(v(0, 0.17, 0), v(0.06, 0.02, 0.06), K::DARK_STEEL, ink: false)
      bp.add(:scale, s, v(0.35, 0.815, -0.22), parent: table, density: 1.5)

      # Two pineapples with spiky crowns, and a bundle of take-away bags on the post.
      pa = Parts.new
      pine = Paint.toon(0xd89a2a, Finish::Skin, 1)
      [{-0.06, 0.0}, {0.08, 0.04}].each_with_index do |(x, z), i|
        pa.cylinder(v(x, 0.11, z), v(0.13, 0.22, 0.13), pine)
        [-1, 1].each { |k| pa.box(v(x, 0.11 + k * 0.05, z), v(0.135, 0.012, 0.135), Paint.toon(0x8a5a1a, Finish::Skin, 1), rotation: K.turn(0.785), ink: false) }
        4.times do |k|
          ang = k * K::HALF_PI + i * 0.4
          pa.box(v(x + ::Math.cos(ang) * 0.025, 0.28, z + ::Math.sin(ang) * 0.025), v(0.025, 0.14, 0.06), K::LEAF[k % 2 == 0 ? 2 : 0],
            rotation: K.turn(-ang) * K.roll(0.35))
        end
      end
      bp.add(:pineapples, pa, v(-0.6, 0.805, -0.25), K.turn(dice.range(0, 1)), parent: table, density: 0.8)
      bp.add(:bags, bag_bundle(dice), v(0.86, 1.6, 0.53), parent: canopy, attach: Attach::Ball, swing: 0.8, density: 0.2)

      StallDesign.new(:fruit, bp, Seat.new(v(0, 0, -0.75), 0_f32, :stand),
        crowd(dice, v(0, 0, 0), 1.0, 0.9), v(1.05, 1.15, 0.65), :none)
    end

    # Halo-halo stand: skirted counter, an ice shaver with a cranked wheel,
    # layered glass cups, ingredient jars and a sign on posts.
    def self.halo_halo(dice : Dice) : StallDesign
      bp = Blueprint.new
      skirt, board, post = gaudy(dice, 3, Finish::Cloth, 3)
      p = Parts.new
      p.box(v(0, 0.43, 0), v(1.36, 0.8, 0.62), skirt, collide: true)
      p.box(v(0, 0.855, 0), v(1.44, 0.05, 0.7), K::CREAM)
      p.box(v(0, 0.6, 0.312), v(1.3, 0.06, 0.01), K::CREAM, ink: false)
      p.box(v(0, 0.3, 0.312), v(1.3, 0.06, 0.01), K::CREAM, ink: false)
      6.times { |i| p.box(v(-0.6 + i * 0.24, 0.78, 0.33), v(0.2, 0.1, 0.03), i.even? ? board : post) }
      [-1, 1].each { |s| p.rod(v(s * 0.66, 0.88, -0.3), v(s * 0.66, 1.95, -0.3), 0.05, K::BAMBOO) }
      p.cylinder(v(0.05, 0.94, -0.18), v(0.08, 0.13, 0.08), Paint.toon(0x2a6fd0, Finish::Paint, 3))
      p.cylinder(v(0.15, 0.94, -0.2), v(0.08, 0.13, 0.08), Paint.toon(0xf4efe4, Finish::Paint, 3))
      tape(p, v(-0.5, 0.45, 0.313), v(0.2, 0.05, 0.012), K.roll(0.6))
      # Pleats in the skirt, a scalloped hem and plastic milk cans on the counter.
      8.times { |i| p.box(v(-0.6 + i * 0.17, 0.43, 0.313), v(0.012, 0.76, 0.008), post, ink: false) }
      [-1, 1].each { |sx| 3.times { |i| p.box(v(sx * 0.683, 0.43, -0.2 + i * 0.2), v(0.008, 0.76, 0.012), post, ink: false) } }
      p.box(v(0, 0.05, 0.314), v(1.32, 0.04, 0.008), board, ink: false)
      p.box(v(0.05, 0.94, -0.24), v(0.06, 0.08, 0.006), K::RED_TEXT, ink: false)
      p.box(v(0.15, 0.94, -0.26), v(0.06, 0.08, 0.006), Paint.toon(0x2a6fd0, Finish::Paint, 2), ink: false)
      # Long spoons in a glass and a stack of fresh glasses.
      p.cylinder(v(-0.62, 0.95, 0.2), v(0.08, 0.14, 0.08), Paint.toon(0xd8f0f8, Finish::Glass, 1))
      4.times { |i| p.rod(v(-0.62, 0.92, 0.2), v(-0.62 + (i - 1.5) * 0.02, 1.12, 0.2 + (i % 2) * 0.02), 0.01, K::ALU, ink: false) }
      3.times { |i| p.cylinder(v(0.62, 0.92 + i * 0.05, 0.22), v(0.1 - i * 0.004, 0.06, 0.1 - i * 0.004), Paint.toon(0xd8f0f8, Finish::Glass, 1), ink: i == 2) }
      counter = bp.add(:counter, p, density: 1.2)

      n = Parts.new
      sign(n, v(0, 0, 0), 1.4, 0.36, Paint.toon(0xf4efe4, Finish::Paint, 3), [K::RED_TEXT, K::BLUE_TEXT, Paint.toon(0x9a3fd0, Finish::Paint, 2)], dice, count: 7)
      n.box(v(0, -0.21, 0), v(1.44, 0.06, 0.06), board)
      n.box(v(0, 0.21, 0), v(1.44, 0.06, 0.06), board)
      # Christmas lights strung along the bottom rail and a little painted glass of halo-halo.
      bulbs = [K::RED_TEXT, Paint.toon(0xffd60a, Finish::Glass, 0), Paint.toon(0x30d158, Finish::Glass, 0), Paint.toon(0x0a84ff, Finish::Glass, 0)]
      9.times { |i| n.box(v(-0.64 + i * 0.16, -0.26 - (i % 2) * 0.02, 0.03), v(0.03, 0.04, 0.03), bulbs[i % 4], ink: false) }
      n.box(v(0, -0.25, 0.03), v(1.36, 0.008, 0.008), K::INKY, ink: false)
      [-1, 1].each do |sx|
        n.box(v(sx * 0.58, 0.02, 0.024), v(0.1, 0.16, 0.008), Paint.toon(0x7a3fb0, Finish::Paint, 2), ink: false)
        n.box(v(sx * 0.58, 0.08, 0.026), v(0.11, 0.04, 0.008), K::CREAM, ink: false)
      end
      bp.add(:sign, n, v(0, 1.75, -0.28), K.pitch(-0.05), parent: counter, attach: Attach::Glue, density: 0.5)

      iron = Paint.toon(0xc0262a, Finish::Paint, 4)
      h = Parts.new
      h.box(v(0, 0.03, 0), v(0.3, 0.06, 0.3), iron)
      [-1, 1].each { |s| h.box(v(s * 0.12, 0.25, 0), v(0.05, 0.42, 0.05), iron) }
      h.box(v(0, 0.47, 0), v(0.3, 0.05, 0.12), iron)
      h.rod(v(0, 0.3, 0), v(0, 0.6, 0), 0.03, K::CHROME)
      h.box(v(0, 0.22, 0), v(0.17, 0.14, 0.17), Paint.toon(0xe0f4ff, Finish::Glass, 1))
      h.cylinder(v(0, 0.08, 0.02), v(0.16, 0.04, 0.16), Paint.toon(0xf0f0f0, Finish::Glass, 1))
      shaver = bp.add(:shaver, h, v(0.38, 0.88, -0.05), parent: counter, attach: Attach::Glue, density: 2.5)

      w = Parts.new
      w.cylinder(v(0, 0, 0), v(0.36, 0.035, 0.36), iron, rotation: K::ALONG_X)
      w.cylinder(v(0, 0, 0), v(0.24, 0.04, 0.24), K::CREAM, rotation: K::ALONG_X, ink: false)
      2.times { |i| w.box(v(0, 0, 0), v(0.045, 0.32, 0.03), iron, rotation: K.pitch(i * K::HALF_PI), ink: false) }
      w.rod(v(0.02, 0, 0.13), v(0.12, 0, 0.13), 0.025, K::CHROME)
      w.cylinder(v(0.14, 0, 0.13), v(0.035, 0.07, 0.035), Paint.toon(0x2a2626, Finish::Wood, 3), rotation: K::ALONG_X)
      bp.add(:wheel, w, v(0.17, 0.3, 0), parent: shaver, attach: Attach::Hinge, axis: v(1, 0, 0), density: 2.0)

      layers = [0x7a3fb0, 0x7a2a2a, 0xf6c344, 0x50c050, 0xe0283c].map { |c| Paint.toon(c, Finish::Plastic, 1) }
      ice = Paint.toon(0xf4fbff, Finish::Glass, 0)
      glass = Paint.toon(0xd8f0f8, Finish::Glass, 1)
      [-0.5, -0.32, -0.14].each_with_index do |x, i|
        c = Parts.new
        c.cylinder(v(0, 0.035, 0), v(0.1, 0.07, 0.1), layers[i % 5])
        c.cylinder(v(0, 0.09, 0), v(0.1, 0.04, 0.1), layers[(i + 1) % 5])
        c.cylinder(v(0, 0.15, 0), v(0.105, 0.08, 0.105), ice)
        c.cylinder(v(0, 0.2, 0), v(0.115, 0.02, 0.115), glass, ink: false)
        c.sphere(v(0, 0.22, 0), v(0.11, 0.09, 0.11), ice)
        c.sphere(v(0.01, 0.28, 0), v(0.06, 0.05, 0.06), layers[0])
        c.box(v(-0.03, 0.27, 0.02), v(0.04, 0.025, 0.04), layers[2]) if i != 1
        c.rod(v(0.02, 0.12, 0.02), v(0.05, 0.36, 0.04), 0.012, K::STEEL, ink: false) if i == 1
        bp.add(:cup, c, v(x, 0.88, 0.17), parent: counter, density: 0.6)
      end

      j = Parts.new
      5.times do |i|
        jar(j, v(-0.3 + i * 0.15, 0, 0), 0.12, 0.17, Paint.toon([0xe0283c, 0x50c050, 0xf6c344, 0x7a3fb0, 0xf0f0e8][i], Finish::Glass, 1),
          i.even? ? K::RED_TEXT : K::INKY, K::CREAM)
      end
      bp.add(:jars, j, v(-0.3, 0.88, -0.18), parent: counter, density: 0.8)

      o = Parts.new
      o.box(v(0, 0.17, 0), v(0.5, 0.34, 0.36), K::WHITE)
      o.box(v(0, 0.36, 0), v(0.52, 0.05, 0.38), K::WHITE)
      [-1, 1].each { |sx| o.box(v(sx * 0.255, 0.26, 0), v(0.02, 0.04, 0.14), Paint.toon(0x2a6fd0, Finish::Plastic, 2), ink: false) }
      o.box(v(0, 0.17, 0.182), v(0.3, 0.1, 0.006), Paint.toon(0x2a6fd0, Finish::Plastic, 2), ink: false)
      o.box(v(0, 0.17, 0.185), v(0.2, 0.05, 0.004), K::WHITE, ink: false)
      # A block of ice in a steel basin on the lid, wrapped in a sack.
      o.cylinder(v(0, 0.43, 0), v(0.34, 0.1, 0.34), K::ALU)
      o.box(v(0, 0.5, 0), v(0.22, 0.12, 0.18), Paint.toon(0xeaf8ff, Finish::Glass, 0), rotation: K.turn(0.4))
      o.box(v(0.04, 0.53, 0), v(0.2, 0.08, 0.2), Paint.toon(0xd9c9a0, Finish::Cloth, 4), rotation: K.turn(1.1) * K.roll(0.2))
      tape(o, v(0, 0.3, 0.181), v(0.06, 0.16, 0.012), Q.new, Paint.toon(0x2a6fd0, Finish::Cloth, 3))
      bp.add(:cooler, o, v(0.98, 0, 0.0), K.turn(dice.range(-0.3, 0.3)), parent: counter, density: 0.6)

      StallDesign.new(:halo_halo, bp, Seat.new(v(0, 0, -0.72), 0_f32, :stand),
        crowd(dice, v(0, 0, 0), 0.85, 0.85), v(1.25, 1.0, 0.6), :none)
    end

    # The balut seller's basket of eggs on a stool, with a hanging lamp and a styro box.
    def self.balut(dice : Dice) : StallDesign
      bp = Blueprint.new
      cloth = gaudy(dice, 1, Finish::Cloth, 3).first
      p = Parts.new
      p.cylinder(v(0, 0.45, 0), v(0.42, 0.04, 0.42), K::WOOD, collide: true)
      4.times do |i|
        a = i * K::HALF_PI + 0.78
        p.rod(v(::Math.cos(a) * 0.14, 0.44, ::Math.sin(a) * 0.14), v(::Math.cos(a) * 0.2, 0, ::Math.sin(a) * 0.2), 0.035, K::DARK_WOOD)
      end
      p.rod(v(-0.17, 0.15, -0.0), v(0.17, 0.15, 0.0), 0.025, K::DARK_WOOD, ink: false)
      p.rod(v(0.0, 0.15, -0.17), v(0.0, 0.15, 0.17), 0.025, K::DARK_WOOD, ink: false)
      p.cylinder(v(0, 0.425, 0), v(0.38, 0.01, 0.38), K::BAMBOO_DK, ink: false)
      tape(p, v(0.12, 0.3, 0.12), v(0.06, 0.06, 0.06))
      # A bottle of spiced vinegar and twists of rock salt in paper on the floor by the stool.
      p.cylinder(v(-0.3, 0.1, 0.15), v(0.08, 0.2, 0.08), Paint.toon(0xe8dca0, Finish::Glass, 1))
      p.cylinder(v(-0.3, 0.22, 0.15), v(0.04, 0.05, 0.04), K::RED_TEXT, ink: false)
      p.box(v(-0.3, 0.1, 0.19), v(0.05, 0.08, 0.004), K::CREAM, ink: false)
      # A cardboard sign on a stick leaning on the stool.
      sign(p, v(-0.38, 0.96, -0.2), 0.34, 0.16, K::CARDBOARD, [K::INKY, K::RED_TEXT], dice, count: 5, depth: 0.01, rotation: K.turn(0.3))
      p.rod(v(-0.38, 0.88, -0.2), v(-0.42, 0, -0.26), 0.02, K::BAMBOO, ink: false)
      stool = bp.add(:stool, p, density: 1.0)

      b = Parts.new
      b.cylinder(v(0, 0.15, 0), v(0.5, 0.3, 0.5), Paint.toon(0xc8964a, Finish::Wood, 4))
      b.cylinder(v(0, 0.3, 0), v(0.54, 0.04, 0.54), K::DARK_WOOD)
      b.cylinder(v(0, 0.1, 0), v(0.51, 0.025, 0.51), K::BAMBOO_DK, ink: false)
      b.cylinder(v(0, 0.2, 0), v(0.51, 0.025, 0.51), K::BAMBOO_DK, ink: false)
      [-1, 1].each { |s| b.rod(v(s * 0.25, 0.3, 0), v(s * 0.06, 0.72, 0), 0.03, K::BAMBOO) }
      b.box(v(0, 0.73, 0), v(0.16, 0.035, 0.035), K::BAMBOO)
      b.box(v(-0.12, 0.31, -0.05), v(0.3, 0.025, 0.36), cloth, rotation: K.turn(0.3))
      [-0.08, 0.08].each { |dz| b.box(v(-0.12, 0.324, -0.05 + dz), v(0.3, 0.004, 0.03), K::CREAM, rotation: K.turn(0.3), ink: false) }
      # Woven ribs around the basket and a towel draped over the rim.
      8.times do |i|
        ang = i * K::PI / 4
        b.box(v(::Math.cos(ang) * 0.252, 0.15, ::Math.sin(ang) * 0.252), v(0.02, 0.28, 0.025), K::BAMBOO_DK, rotation: K.turn(-ang), ink: false)
      end
      b.box(v(-0.22, 0.22, -0.1), v(0.03, 0.2, 0.18), cloth, rotation: K.turn(0.3) * K.roll(0.1))
      b.box(v(-0.225, 0.13, -0.1), v(0.032, 0.02, 0.18), K::CREAM, rotation: K.turn(0.3) * K.roll(0.1), ink: false)
      # Paper twists of salt on the cloth.
      3.times { |i| b.wedge(v(0.08 + i * 0.05, 0.34, -0.12), v(0.04, 0.04, 0.07), K::WHITE, rotation: K.turn(i * 0.9)) }
      basket = bp.add(:basket, b, v(0, 0.47, 0), parent: stool, attach: Attach::Glue, density: 0.6)

      eggs = [0xf1e6cc, 0xe8d6b0, 0xf7efe0].map { |c| Paint.toon(c, Finish::Skin, 0) }
      [{0.1, 0.06}, {-0.02, 0.13}, {0.12, -0.1}].each_with_index do |(x, z), i|
        e = Parts.new
        4.times do |k|
          a = k * K::HALF_PI + i
          e.sphere(v(::Math.cos(a) * 0.05, 0.04 + (k == 3 ? 0.05 : 0), ::Math.sin(a) * 0.05), v(0.075, 0.095, 0.075), eggs[(k + i) % 3])
        end
        bp.add(:eggs, e, v(x, 0.32, z), parent: basket, density: 0.5)
      end

      l = Parts.new
      l.rod(v(0, 0, 0), v(0, -0.08, 0), 0.01, K::DARK_STEEL, ink: false)
      l.cylinder(v(0, -0.1, 0), v(0.07, 0.03, 0.07), K::DARK_STEEL)
      l.sphere(v(0, -0.17, 0), v(0.1, 0.13, 0.1), K::LAMP)
      l.cylinder(v(0, -0.25, 0), v(0.1, 0.04, 0.1), Paint.toon(0x2f7a4a, Finish::Paint, 4))
      # Wire cage around the bulb.
      4.times { |k| l.box(v(::Math.cos(k * K::HALF_PI) * 0.052, -0.17, ::Math.sin(k * K::HALF_PI) * 0.052), v(0.008, 0.13, 0.008), K::DARK_STEEL, ink: false) }
      l.box(v(0, -0.17, 0), v(0.11, 0.008, 0.11), K::DARK_STEEL, ink: false)
      bp.add(:lamp, l, v(0, 0.75, 0), parent: basket, attach: Attach::Ball, swing: 0.8, density: 0.7)

      s = Parts.new
      s.box(v(0, 0.16, 0), v(0.42, 0.32, 0.3), K::WHITE)
      s.box(v(0, 0.335, 0), v(0.44, 0.04, 0.32), K::WHITE)
      sign(s, v(0, 0.17, 0.152), 0.34, 0.12, K::WHITE, [K::RED_TEXT], dice, count: 5, depth: 0.004)
      tape(s, v(0.15, 0.3, 0.152), v(0.05, 0.12, 0.012), Q.new, K::MASKING)
      bp.add(:styro, s, v(0.48, 0, 0.05), K.turn(dice.range(-0.4, 0.4)), parent: stool, density: 0.4)

      StallDesign.new(:balut, bp, Seat.new(v(0, 0, -0.55), 0_f32, :stand),
        crowd(dice, v(0, 0, 0), 0.75, 0.45, 3, 6), v(0.7, 0.65, 0.4), :balut)
    end
  end

  # Loose street props: furniture, clutter and signs that scatter when hit.
  module Props
    extend StreetKit
    alias K = StreetKit

    KINDS = [:chair, :table_set, :crates, :rice, :gas, :plants, :bin, :load_sign, :cone, :jugs, :bicycle, :sari_sari, :hoop]

    def self.random(dice : Dice) : PropDesign
      build(dice.pick(KINDS), dice)
    end

    def self.build(kind : Symbol, dice : Dice) : PropDesign
      case kind
      when :chair     then chair(dice)
      when :table_set then table_set(dice)
      when :crates    then crates(dice)
      when :rice      then rice(dice)
      when :gas       then gas(dice)
      when :plants    then plants(dice)
      when :bin       then bin(dice)
      when :load_sign then load_sign(dice)
      when :cone      then cone(dice)
      when :jugs      then jugs(dice)
      when :bicycle   then bicycle(dice)
      when :sari_sari then sari_sari(dice)
      when :hoop      then hoop(dice)
      else                 raise ArgumentError.new("Unknown prop #{kind}")
      end
    end

    def self.plastic(dice : Dice) : G::Material3D
      Paint.toon(dice.pick([0xf4f4ee, 0x2fb34a, 0xd8262f, 0x1f6fe0, 0x7a5a3a, 0xf2c21a]), Finish::Plastic, 3)
    end

    # A monobloc plastic chair whose back snaps off.
    def self.chair(dice : Dice) : PropDesign
      bp = Blueprint.new
      color = plastic(dice)
      seat = bp.add(:seat, monobloc(color, false), density: 0.3)
      back = Parts.new
      monobloc_back(back, color, v(0, 0, 0))
      bp.add(:back, back, parent: seat, attach: Attach::Glue, density: 0.3)
      PropDesign.new(:chair, bp, v(0.28, 0.45, 0.28))
    end

    # A plastic table with a few chairs and some bottles.
    def self.table_set(dice : Dice) : PropDesign
      bp = Blueprint.new
      color = plastic(dice)
      p = Parts.new
      p.cylinder(v(0, 0.72, 0), v(0.84, 0.04, 0.84), color, collide: true)
      p.cylinder(v(0, 0.69, 0), v(0.8, 0.05, 0.8), color, ink: false)
      4.times do |i|
        a = i * K::HALF_PI + 0.78
        p.rod(v(::Math.cos(a) * 0.28, 0.7, ::Math.sin(a) * 0.28), v(::Math.cos(a) * 0.34, 0, ::Math.sin(a) * 0.34), 0.05, color)
      end
      # Centre column, a ring brace and a checked oilcloth.
      p.cylinder(v(0, 0.6, 0), v(0.12, 0.16, 0.12), color, ink: false)
      4.times do |i|
        a = i * K::HALF_PI + 0.78
        p.rod(v(::Math.cos(a) * 0.31, 0.3, ::Math.sin(a) * 0.31), v(::Math.cos(a + K::HALF_PI) * 0.31, 0.3, ::Math.sin(a + K::HALF_PI) * 0.31), 0.03, color, ink: false)
      end
      check = Paint.toon(dice.pick([0xd8262f, 0x1f6fe0, 0x2fa04a]), Finish::Plastic, 2)
      p.box(v(0, 0.745, 0), v(0.6, 0.012, 0.6), K::WHITE, ink: false)
      16.times do |i|
        row, col = i // 4, i % 4
        p.box(v(-0.225 + col * 0.15, 0.752, -0.225 + row * 0.15), v(0.15, 0.006, 0.15), check, ink: false) if (row + col).even?
      end
      # Beer bottles with labels and caps, a glass, an ashtray and a plate of chicharon.
      bottle = Paint.toon(dice.pick([0x2f7a3a, 0x6b3a1e, 0x4a2a1a]), Finish::Glass, 1)
      label = Paint.toon(dice.pick([0xf4efe4, 0xffd60a, 0xe3262f]), Finish::Paint, 2)
      [{0.1, 0.05}, {-0.12, 0.1}].each do |(x, z)|
        p.cylinder(v(x, 0.84, z), v(0.07, 0.2, 0.07), bottle)
        p.cylinder(v(x, 0.97, z), v(0.03, 0.07, 0.03), bottle)
        p.box(v(x, 0.84, z + 0.034), v(0.05, 0.07, 0.006), label, ink: false)
        p.box(v(x, 1.01, z), v(0.035, 0.015, 0.035), K::BRASS, ink: false)
      end
      p.cylinder(v(-0.05, 0.79, -0.15), v(0.09, 0.1, 0.09), Paint.toon(0xf0f8ff, Finish::Glass, 1))
      p.cylinder(v(-0.05, 0.775, -0.15), v(0.08, 0.05, 0.08), Paint.toon(0xe0a030, Finish::Glass, 1), ink: false)
      p.cylinder(v(0.2, 0.755, -0.12), v(0.1, 0.02, 0.1), K::GLASS)
      p.box(v(0.21, 0.768, -0.11), v(0.04, 0.01, 0.01), K::WHITE, rotation: K.turn(0.5), ink: false)
      p.cylinder(v(-0.18, 0.755, -0.05), v(0.2, 0.015, 0.2), K::WHITE)
      5.times { |i| p.box(v(-0.18 + ::Math.cos(i * 1.3) * 0.05, 0.775, -0.05 + ::Math.sin(i * 1.3) * 0.05), v(0.05, 0.025, 0.035), Paint.toon(0xd99a4e, Finish::Plastic, 2), rotation: K.turn(i), ink: false) }
      table = bp.add(:table, p, density: 0.4)
      chairs = 2 + dice.int(2)
      [{0.72, 0.0, -K::HALF_PI}, {-0.72, 0.0, K::HALF_PI}, {0.0, -0.72, 0.0}].first(chairs).each do |(x, z, yaw)|
        bp.add(:chair, monobloc(color), v(x, 0, z), K.turn(yaw + dice.range(-0.3, 0.3)), parent: table, density: 0.3)
      end
      PropDesign.new(:table_set, bp, v(1.0, 0.5, 0.95))
    end

    def self.crate_parts(color : G::Material3D, bottle : G::Material3D, cap : G::Material3D) : Parts
      p = Parts.new
      w, h, d = 0.46_f32, 0.28_f32, 0.33_f32
      p.box(v(0, 0.02, 0), v(w, 0.04, d), color, collide: true)
      [-1, 1].each do |s|
        p.box(v(0, h / 2, s * (d / 2 - 0.015)), v(w, h, 0.03), color, collide: true)
        p.box(v(s * (w / 2 - 0.015), h / 2, 0), v(0.03, h, d), color, collide: true)
        p.box(v(s * (w / 2 - 0.01), h - 0.07, 0), v(0.012, 0.05, 0.14), K::INKY, ink: false)
      end
      6.times do |i|
        x, z = -0.13 + (i % 3) * 0.13, -0.075 + (i // 3) * 0.15
        p.cylinder(v(x, h - 0.02, z), v(0.06, 0.08, 0.06), bottle, ink: false)
        p.cylinder(v(x, h + 0.025, z), v(0.035, 0.02, 0.035), cap, ink: false)
      end
      # Moulded logo panels, rib slots and a rim lip on the long faces.
      [-1, 1].each do |s|
        p.box(v(0, h / 2 - 0.02, s * (d / 2 + 0.002)), v(0.2, 0.09, 0.006), K::WHITE, ink: false)
        p.box(v(0, h / 2 - 0.02, s * (d / 2 + 0.005)), v(0.14, 0.04, 0.004), cap, ink: false)
        [-1, 1].each { |k| p.box(v(k * 0.17, h / 2, s * (d / 2 + 0.002)), v(0.03, 0.16, 0.006), K::INKY, ink: false) }
        p.box(v(0, h - 0.01, s * (d / 2 + 0.004)), v(w + 0.01, 0.02, 0.012), color, ink: false)
      end
      p
    end

    # Soft-drink crates stacked a little crooked.
    def self.crates(dice : Dice) : PropDesign
      bp = Blueprint.new
      count = 3 + dice.int(2)
      bottle = Paint.toon(0x3a2a1a, Finish::Glass, 1)
      root = 0
      count.times do |i|
        color = Paint.toon(dice.pick([0xd8262f, 0xf2c21a, 0x1f6fe0, 0x2fb34a]), Finish::Plastic, 3)
        cap = Paint.toon(dice.pick([0xff2d55, 0xffd60a, 0xdfe4ec]), Finish::Metal, 2)
        parts = crate_parts(color, bottle, cap)
        if i == 0
          root = bp.add(:crate, parts, density: 0.8)
        else
          at = i < 3 ? v(dice.range(-0.04, 0.04), i * 0.29, dice.range(-0.03, 0.03)) : v(0.5, 0, 0.05)
          bp.add(:crate, parts, at, K.turn(dice.range(-0.15, 0.15)), parent: root, density: 0.8)
        end
      end
      PropDesign.new(:crates, bp, v(count > 3 ? 0.5 : 0.25, 0.45, 0.2))
    end

    def self.sack_parts(dice : Dice, cloth : G::Material3D, print : G::Material3D) : Parts
      p = Parts.new
      p.box(v(0, 0.12, 0), v(0.48, 0.22, 0.6), cloth, collide: true)
      [-1, 1].each { |s| p.sphere(v(0, 0.12, s * 0.3), v(0.46, 0.22, 0.22), cloth) }
      p.box(v(0, 0.12, 0.42), v(0.12, 0.08, 0.06), cloth)
      p.box(v(0, 0.235, 0), v(0.34, 0.012, 0.36), print, ink: false)
      3.times { |i| p.box(v(-0.1 + i * 0.1, 0.243, 0.04), v(0.06, 0.008, 0.12), K::RED_TEXT, ink: false) }
      p.box(v(0, 0.243, -0.12), v(0.26, 0.008, 0.04), K::BLUE_TEXT, ink: false)
      # Stitched seam and tied ear at the mouth, a woven-weave stripe and a weight tag.
      p.box(v(0, 0.14, 0.44), v(0.18, 0.025, 0.02), K::ROPE, ink: false)
      p.box(v(0, 0.12, 0.47), v(0.08, 0.04, 0.04), cloth)
      [-1, 1].each { |s| p.box(v(s * 0.241, 0.12, 0), v(0.006, 0.03, 0.56), Paint.toon(0x30a0d0, Finish::Cloth, 2), ink: false) }
      p.box(v(0.12, 0.244, 0.16), v(0.08, 0.006, 0.06), K::WHITE, rotation: K.turn(0.3), ink: false)
      p.box(v(0.12, 0.248, 0.16), v(0.05, 0.004, 0.02), K::INKY, rotation: K.turn(0.3), ink: false)
      p
    end

    # Sacks of rice slumped in a pile.
    def self.rice(dice : Dice) : PropDesign
      bp = Blueprint.new
      cloth = Paint.toon(0xe8dcc0, Finish::Cloth, 4)
      root = bp.add(:sack, sack_parts(dice, cloth, Paint.toon(0x30d158, Finish::Cloth, 2)), v(0.26, 0, 0), K.turn(0.1), density: 1.8)
      bp.add(:sack, sack_parts(dice, cloth, Paint.toon(0xffd60a, Finish::Cloth, 2)), v(-0.52, 0, 0.02), K.turn(-0.12), parent: root, density: 1.8)
      bp.add(:sack, sack_parts(dice, cloth, Paint.toon(0x0a84ff, Finish::Cloth, 2)), v(-0.24, 0.22, 0.0), K.turn(K::HALF_PI + dice.range(-0.2, 0.2)) * K.roll(0.05), parent: root, density: 1.8)
      PropDesign.new(:rice, bp, v(0.55, 0.35, 0.45))
    end

    # An LPG canister with a regulator and hose that rips off.
    def self.gas(dice : Dice) : PropDesign
      bp = Blueprint.new
      tank = Paint.toon(dice.pick([0xd8262f, 0x1f5fbf, 0xf2c21a, 0x2fa04a]), Finish::Paint, 4)
      p = Parts.new
      p.cylinder(v(0, 0.03, 0), v(0.3, 0.06, 0.3), K::DARK_STEEL)
      p.cylinder(v(0, 0.28, 0), v(0.34, 0.46, 0.34), tank, collide: true)
      p.sphere(v(0, 0.51, 0), v(0.34, 0.14, 0.34), tank)
      p.cylinder(v(0, 0.6, 0), v(0.2, 0.1, 0.2), K::STEEL)
      p.cylinder(v(0, 0.3, 0), v(0.345, 0.06, 0.345), K::CREAM, ink: false)
      tape(p, v(0.1, 0.4, 0.165), v(0.1, 0.06, 0.012), K.roll(0.4))
      # Collar guards with carry slots, a brand mark, a weld seam and a seal sticker.
      [-1, 1].each do |s|
        p.box(v(s * 0.08, 0.62, 0), v(0.03, 0.12, 0.18), K::STEEL)
        p.box(v(s * 0.096, 0.63, 0), v(0.006, 0.04, 0.08), K::INKY, ink: false)
      end
      p.box(v(0, 0.3, 0.174), v(0.12, 0.035, 0.006), K::RED_TEXT, ink: false)
      p.cylinder(v(0, 0.42, 0), v(0.347, 0.012, 0.347), K::INKY, ink: false)
      p.box(v(-0.1, 0.18, 0.15), v(0.07, 0.07, 0.006), K::WHITE, rotation: K.turn(-0.6), ink: false)
      p.cylinder(v(0, 0.66, 0), v(0.06, 0.04, 0.06), K::BRASS, ink: false)
      root = bp.add(:canister, p, density: 3.0)
      r = Parts.new
      r.cylinder(v(0, 0, 0), v(0.07, 0.06, 0.07), K::BRASS)
      r.box(v(0.05, 0.05, 0), v(0.1, 0.06, 0.08), Paint.toon(0xf2c21a, Finish::Plastic, 3))
      r.rod(v(0.1, 0.05, 0), v(0.45, -0.05, 0.25), 0.03, Paint.toon(0xe05a1a, Finish::Plastic, 3))
      r.rod(v(0.45, -0.05, 0.25), v(0.6, -0.6, 0.3), 0.03, Paint.toon(0xe05a1a, Finish::Plastic, 3))
      r.cylinder(v(0.05, 0.1, 0), v(0.05, 0.04, 0.05), K::INKY, ink: false)
      r.box(v(0.1, 0.05, 0), v(0.04, 0.04, 0.04), K::STEEL, ink: false)
      r.box(v(0.45, -0.05, 0.25), v(0.05, 0.05, 0.05), K::STEEL, ink: false)
      bp.add(:regulator, r, v(0, 0.68, 0), parent: root, attach: Attach::Glue, density: 1.0)
      PropDesign.new(:gas, bp, v(0.3, 0.4, 0.3))
    end

    def self.can_parts(dice : Dice, size, kind : Int32) : Parts
      s = size.to_f32
      p = Parts.new
      label = gaudy(dice, 1, Finish::Paint, 4).first
      if kind == 3
        # An old tyre painted white and planted.
        p.cylinder(v(0, 0.1 * s, 0), v(0.6 * s, 0.2 * s, 0.6 * s), K::RUBBER, collide: true)
        p.cylinder(v(0, 0.2 * s, 0), v(0.62 * s, 0.03, 0.62 * s), K::CREAM, ink: false)
        p.cylinder(v(0, 0.205 * s, 0), v(0.4 * s, 0.02, 0.4 * s), K::CHARCOAL, ink: false)
        # Painted zig-zag tread around the tyre wall.
        8.times do |i|
          a = i * K::PI / 4
          p.box(v(::Math.cos(a) * 0.3 * s, 0.1 * s, ::Math.sin(a) * 0.3 * s), v(0.02, 0.12 * s, 0.1 * s), i.even? ? label : K::CREAM,
            rotation: K.turn(-a) * K.roll(0.5), ink: false)
        end
        top = 0.2_f32 * s
      else
        p.cylinder(v(0, 0.14 * s, 0), v(0.26 * s, 0.28 * s, 0.26 * s), K::STEEL, collide: true)
        p.cylinder(v(0, 0.13 * s, 0), v(0.265 * s, 0.16 * s, 0.265 * s), label, ink: false)
        p.cylinder(v(0, 0.275 * s, 0), v(0.24 * s, 0.02, 0.24 * s), K::CHARCOAL, ink: false)
        # Rolled rim, a wire bail handle, rust drips and a few pebbles on the soil.
        p.cylinder(v(0, 0.272 * s, 0), v(0.27 * s, 0.025, 0.27 * s), K::STEEL, ink: false)
        p.rod(v(-0.13 * s, 0.24 * s, 0), v(0, 0.36 * s, 0.02), 0.01, K::DARK_STEEL, ink: false)
        p.rod(v(0.13 * s, 0.24 * s, 0), v(0, 0.36 * s, 0.02), 0.01, K::DARK_STEEL, ink: false)
        2.times { |i| p.box(v(-0.04 + i * 0.07, 0.22 * s, 0.133 * s), v(0.02, 0.06 * s, 0.006), K::RUSTY, ink: false) }
        p.box(v(0, 0.13 * s, 0.135 * s), v(0.12 * s, 0.05 * s, 0.006), K::CREAM, ink: false)
        3.times { |i| p.box(v(-0.06 + i * 0.05, 0.29 * s, 0.05 - i * 0.04), v(0.03, 0.02, 0.025), K::CREAM, rotation: K.turn(i), ink: false) }
        top = 0.28_f32 * s
      end
      case kind % 3
      when 0 # snake plant: tall blades
        5.times do |i|
          a = i * 2 * K::PI / 5
          p.box(v(::Math.sin(a) * 0.06, top + 0.2, ::Math.cos(a) * 0.06), v(0.06, 0.4 + (i % 2) * 0.12, 0.015), K::LEAF[i % 2 == 0 ? 0 : 3],
            rotation: K.turn(a) * K.pitch(0.28))
        end
      when 1 # bushy herb
        4.times { |i| p.sphere(v(dice.range(-0.06, 0.06), top + 0.1 + i * 0.04, dice.range(-0.06, 0.06)), v(0.2, 0.16, 0.2), K::LEAF[i % 3]) }
        p.sphere(v(0.05, top + 0.26, 0.02), v(0.06, 0.06, 0.06), Paint.toon(0xff4fa3, Finish::Cloth, 1))
      else # leafy fan with flowers
        6.times do |i|
          a = i * 2 * K::PI / 6
          p.box(v(::Math.cos(a) * 0.1, top + 0.14, ::Math.sin(a) * 0.1), v(0.08, 0.02, 0.24), K::LEAF[(i + 1) % 4],
            rotation: K.turn(-a + K::HALF_PI) * K.pitch(-0.6))
        end
        2.times { |i| p.sphere(v(-0.03 + i * 0.06, top + 0.25, 0.02), v(0.07, 0.07, 0.07), Paint.toon(i == 0 ? 0xff2d55 : 0xffd60a, Finish::Cloth, 1)) }
      end
      p
    end

    # Potted plants in old paint cans (and one tyre planter).
    def self.plants(dice : Dice) : PropDesign
      bp = Blueprint.new
      root = bp.add(:pot, can_parts(dice, 1.3, dice.chance?(0.4) ? 3 : 0), density: 1.5)
      bp.add(:pot, can_parts(dice, 1.0, 1), v(0.38, 0, 0.08), parent: root, density: 1.5)
      bp.add(:pot, can_parts(dice, 0.9, 2), v(-0.36, 0, 0.1), parent: root, density: 1.5)
      PropDesign.new(:plants, bp, v(0.6, 0.45, 0.3))
    end

    # A painted oil drum bin with a loose lid and a bag of rubbish on top.
    def self.bin(dice : Dice) : PropDesign
      bp = Blueprint.new
      drum = Paint.toon(dice.pick([0x2f6fd0, 0x2fa04a, 0xd8262f, 0xf2c21a]), Finish::Paint, 4)
      p = Parts.new
      p.cylinder(v(0, 0.44, 0), v(0.58, 0.88, 0.58), drum, collide: true)
      [0.25, 0.6].each { |y| p.cylinder(v(0, y, 0), v(0.6, 0.03, 0.6), drum) }
      sign(p, v(0, 0.42, 0.29), 0.4, 0.12, K::CREAM, [K::INKY], dice, count: 6, depth: 0.012)
      tape(p, v(-0.2, 0.75, 0.24), v(0.12, 0.05, 0.012), K.turn(-0.6) * K.roll(0.3))
      # Rolled top rim, a dent, rust runs and the barangay stencil on the side.
      p.cylinder(v(0, 0.875, 0), v(0.61, 0.025, 0.61), drum, ink: false)
      p.cylinder(v(0, 0.86, 0), v(0.52, 0.02, 0.52), K::CHARCOAL, ink: false)
      p.box(v(0.22, 0.3, 0.19), v(0.12, 0.14, 0.04), K::RUSTY, rotation: K.turn(0.85), ink: false)
      3.times { |i| p.box(v(::Math.sin(i * 0.9 - 0.9) * 0.291, 0.72, ::Math.cos(i * 0.9 - 0.9) * 0.291), v(0.03, 0.18, 0.006), K::RUSTY, rotation: K.turn(i * 0.9 - 0.9), ink: false) }
      sign(p, v(0.291, 0.6, 0), 0.24, 0.08, drum, [K::CREAM], dice, count: 4, depth: 0.004, rotation: K.turn(K::HALF_PI))
      root = bp.add(:drum, p, density: 1.0)

      # A walis tingting leaning on the drum: a stick handle and a fan of midribs.
      w = Parts.new
      w.rod(v(0, 0, 0), v(0, 0.55, 0), 0.03, K::BAMBOO)
      w.box(v(0, 0.02, 0), v(0.05, 0.05, 0.05), K::RED_TEXT, ink: false)
      7.times do |i|
        a = (i - 3) * 0.12
        w.box(v(::Math.sin(a) * 0.12, -0.14, 0), v(0.012, 0.3, 0.012), K::BAMBOO_DK, rotation: K.roll(-a), ink: i.even?)
      end
      bp.add(:broom, w, v(0.34, 0.3, -0.12), K.roll(0.35) * K.turn(0.4), parent: root, density: 0.2)
      l = Parts.new
      l.cylinder(v(0, 0, 0), v(0.62, 0.035, 0.62), K::STEEL)
      l.box(v(0, 0.04, 0), v(0.16, 0.04, 0.04), K::DARK_STEEL)
      bp.add(:lid, l, v(0.06, 0.95, 0.02), K.roll(0.12) * K.pitch(-0.1), parent: root, density: 0.6)
      t = Parts.new
      t.sphere(v(0, 0.12, 0), v(0.38, 0.3, 0.34), Paint.toon(0x2a2a30, Finish::Plastic, 2))
      t.box(v(0.0, 0.29, 0.0), v(0.06, 0.08, 0.04), Paint.toon(0x2a2a30, Finish::Plastic, 2))
      t.box(v(0.12, 0.08, 0.15), v(0.12, 0.04, 0.08), Paint.toon(0xf2c21a, Finish::Skin, 0), rotation: K.turn(0.6))
      t.cylinder(v(-0.14, 0.05, 0.14), v(0.06, 0.12, 0.06), K::RED_TEXT, rotation: K::ALONG_X)
      bp.add(:trash, t, v(-0.3, 0, 0.32), parent: root, density: 0.3)
      PropDesign.new(:bin, bp, v(0.45, 0.5, 0.5))
    end

    # The A-frame "LOAD" board a phone-credit seller props by the curb.
    def self.load_sign(dice : Dice) : PropDesign
      bp = Blueprint.new
      face = Paint.toon(0xffd60a, Finish::Paint, 3)
      frame = Paint.toon(0x6b4423, Finish::Wood, 4)
      lean = 0.22_f32
      p = Parts.new
      p.box(v(0, 0.47, 0.11), v(0.62, 0.92, 0.03), face, rotation: K.pitch(-lean), collide: true)
      [-1, 1].each { |s| p.box(v(s * 0.32, 0.47, 0.11), v(0.04, 0.95, 0.045), frame, rotation: K.pitch(-lean)) }
      q = K.pitch(-lean)
      4.times { |i| p.box(v(0, 0.47, 0.11) + q.rotate(v(-0.19 + i * 0.127, 0.2, 0.02)), v(0.1, 0.22, 0.012), K::RED_TEXT, rotation: q * K.roll(dice.range(-0.08, 0.08)), ink: false) }
      [0x1a3fb0, 0x30d158, 0xff2d55].each_with_index do |c, i|
        p.box(v(0, 0.47, 0.11) + q.rotate(v(0, -0.06 - i * 0.1, 0.02)), v(0.5, 0.06, 0.01), Paint.toon(c, Finish::Paint, 2), rotation: q, ink: false)
      end
      tape(p, v(0, 0.47, 0.11) + q.rotate(v(0.2, -0.36, 0.025)), v(0.12, 0.05, 0.01), q * K.roll(0.4))
      # Frame rails top and bottom, network logo tiles, a peso sign and a doodled phone.
      [-1, 1].each { |k| p.box(v(0, 0.47, 0.11) + q.rotate(v(0, k * 0.455, 0)), v(0.66, 0.04, 0.045), frame, rotation: q) }
      [0x1f6fe0, 0x30d158, 0xe3262f].each_with_index do |c, i|
        p.box(v(0, 0.47, 0.11) + q.rotate(v(-0.2 + i * 0.2, -0.36, 0.02)), v(0.12, 0.08, 0.008), Paint.toon(c, Finish::Paint, 2), rotation: q, ink: false)
        p.box(v(0, 0.47, 0.11) + q.rotate(v(-0.2 + i * 0.2, -0.36, 0.026)), v(0.07, 0.025, 0.004), K::WHITE, rotation: q, ink: false)
      end
      p.box(v(0, 0.47, 0.11) + q.rotate(v(0.22, 0.38, 0.02)), v(0.08, 0.06, 0.006), K::BLUE_TEXT, rotation: q * K.roll(0.2), ink: false)
      p.box(v(0, 0.47, 0.11) + q.rotate(v(-0.24, 0.37, 0.02)), v(0.06, 0.09, 0.006), K::INKY, rotation: q * K.roll(-0.15), ink: false)
      p.box(v(0, 0.47, 0.11) + q.rotate(v(-0.24, 0.375, 0.024)), v(0.045, 0.06, 0.004), Paint.toon(0x9ad4e8, Finish::Glass, 1), rotation: q * K.roll(-0.15), ink: false)
      # Hinge plates at the top and a string between the legs.
      [-1, 1].each { |s| p.box(v(s * 0.2, 0.93, 0.0), v(0.08, 0.03, 0.05), K::DARK_STEEL, ink: false) }
      [-1, 1].each { |s| p.rod(v(s * 0.31, 0.2, 0.17), v(s * 0.31, 0.2, -0.17), 0.008, K::ROPE, ink: false) }
      front = bp.add(:front, p, density: 0.5)
      b = Parts.new
      b.box(v(0, -0.47, -0.11), v(0.62, 0.95, 0.03), Paint.toon(0xe8e0c8, Finish::Wood, 4), rotation: K.pitch(lean))
      # The back face doubles as an e-load price list, with old stickers.
      bq = K.pitch(lean)
      [-1, 1].each { |s| b.box(v(0, -0.47, -0.11) + bq.rotate(v(s * 0.32, 0, 0)), v(0.04, 0.95, 0.045), frame, rotation: bq) }
      4.times do |i|
        b.box(v(0, -0.47, -0.11) + bq.rotate(v(-0.1, 0.25 - i * 0.12, -0.02)), v(0.3, 0.05, 0.006), K::INKY, rotation: bq, ink: false)
        b.box(v(0, -0.47, -0.11) + bq.rotate(v(0.18, 0.25 - i * 0.12, -0.02)), v(0.12, 0.05, 0.006), K::RED_TEXT, rotation: bq, ink: false)
      end
      b.box(v(0, -0.47, -0.11) + bq.rotate(v(0.12, -0.32, -0.02)), v(0.14, 0.1, 0.006), Paint.toon(0xff4fa3, Finish::Plastic, 1), rotation: bq * K.roll(0.3), ink: false)
      bp.add(:back, b, v(0, 0.93, 0.0), parent: front, attach: Attach::Hinge, axis: v(1, 0, 0), density: 0.5)
      PropDesign.new(:load_sign, bp, v(0.35, 0.47, 0.3))
    end

    # A scuffed traffic cone.
    def self.cone(dice : Dice) : PropDesign
      bp = Blueprint.new
      orange = Paint.toon(0xff6a10, Finish::Plastic, 4)
      p = Parts.new
      p.box(v(0, 0.02, 0), v(0.38, 0.04, 0.38), K::INKY, collide: true)
      5.times do |i|
        d = 0.28 - i * 0.05
        p.cylinder(v(0, 0.08 + i * 0.12, 0), v(d, 0.13, d), orange, collide: i == 0)
      end
      [0.3, 0.48].each_with_index { |y, i| p.cylinder(v(0, y, 0), v(0.235 - i * 0.075, 0.06, 0.235 - i * 0.075), K::WHITE, ink: false) }
      # Corner feet on the base, the open top, scuffs and a stencilled agency mark.
      [-1, 1].each { |sx| [-1, 1].each { |sz| p.box(v(sx * 0.17, 0.045, sz * 0.17), v(0.06, 0.02, 0.06), K::INKY, ink: false) } }
      p.cylinder(v(0, 0.665, 0), v(0.04, 0.012, 0.04), K::INKY, ink: false)
      p.box(v(0.02, 0.2, 0.123), v(0.08, 0.02, 0.006), K::CHARCOAL, rotation: K.roll(0.3), ink: false)
      p.box(v(-0.1, 0.13, 0.11), v(0.05, 0.03, 0.006), K::CHARCOAL, rotation: K.turn(-0.7) * K.roll(-0.4), ink: false)
      p.box(v(0, 0.39, 0.098), v(0.06, 0.03, 0.006), K::INKY, ink: false)
      bp.add(:cone, p, density: 0.6)
      PropDesign.new(:cone, bp, v(0.19, 0.38, 0.19))
    end

    def self.jug_parts(cap : G::Material3D) : Parts
      blue = Paint.toon(0x3f8fe0, Finish::Glass, 2)
      p = Parts.new
      p.cylinder(v(0, 0.17, 0), v(0.27, 0.34, 0.27), blue, collide: true)
      p.sphere(v(0, 0.34, 0), v(0.27, 0.12, 0.27), blue)
      p.cylinder(v(0, 0.42, 0), v(0.07, 0.07, 0.07), blue)
      p.cylinder(v(0, 0.46, 0), v(0.085, 0.03, 0.085), cap)
      [0.1, 0.24].each { |y| p.cylinder(v(0, y, 0), v(0.275, 0.02, 0.275), Paint.toon(0x2a6fc0, Finish::Glass, 2), ink: false) }
      p.cylinder(v(0, 0.17, 0), v(0.272, 0.08, 0.272), K::WHITE, ink: false)
      # Shrink seal over the cap, a moulded grip and the refill station's sticker.
      p.cylinder(v(0, 0.47, 0), v(0.09, 0.02, 0.09), Paint.toon(0xf4f4ee, Finish::Glass, 1), ink: false)
      p.box(v(0, 0.38, 0.09), v(0.1, 0.03, 0.04), blue)
      p.box(v(0, 0.17, 0.139), v(0.12, 0.05, 0.004), Paint.toon(0x1a3fb0, Finish::Paint, 2), ink: false)
      p.box(v(0, 0.17, 0.142), v(0.08, 0.02, 0.003), K::WHITE, ink: false)
      p
    end

    # Blue water-refill jugs: a row with one knocked over on top.
    def self.jugs(dice : Dice) : PropDesign
      bp = Blueprint.new
      caps = gaudy(dice, 3, Finish::Plastic, 2)
      root = bp.add(:jug, jug_parts(caps[0]), density: 1.2)
      bp.add(:jug, jug_parts(caps[1]), v(0.3, 0, 0.02), parent: root, density: 1.2)
      bp.add(:jug, jug_parts(caps[2]), v(-0.3, 0, -0.03), parent: root, density: 1.2)
      bp.add(:jug, jug_parts(caps[0]), v(0.05, 0.49, -0.2), K.turn(dice.range(-0.5, 0.5)) * K.pitch(K::HALF_PI), parent: root, density: 1.2)
      PropDesign.new(:jugs, bp, v(0.45, 0.4, 0.25))
    end

    # A parked bicycle on its kickstand, with a front basket.
    def self.bicycle(dice : Dice) : PropDesign
      bp = Blueprint.new
      paint = gaudy(dice, 1, Finish::Paint, 3).first
      r = 0.33_f32
      bb = v(0, 0.32, -0.05)
      seat_top = v(0, 0.82, -0.2)
      head = v(0, 0.86, 0.35)
      rear, front = v(0, r, -0.52), v(0, r, 0.55)
      p = Parts.new
      p.rod(bb, seat_top, 0.04, paint)
      p.rod(seat_top, head, 0.04, paint)
      p.rod(bb, head, 0.045, paint)
      p.rod(bb, rear, 0.03, paint)
      p.rod(seat_top, rear, 0.03, paint)
      p.rod(head, head + v(0, 0.14, -0.03), 0.05, paint)
      [-1, 1].each { |s| p.rod(head + v(s * 0.03, 0, 0), front + v(s * 0.03, 0, 0), 0.03, K::CHROME) }
      p.rod(head + v(0, 0.14, -0.03), v(0, 1.02, 0.28), 0.03, K::CHROME)
      p.rod(v(-0.28, 1.02, 0.26), v(0.28, 1.02, 0.26), 0.03, K::CHROME)
      [-1, 1].each { |s| p.cylinder(v(s * 0.25, 1.02, 0.26), v(0.04, 0.08, 0.04), K::RUBBER, rotation: K::ALONG_X) }
      p.rod(seat_top, seat_top + v(0, 0.1, -0.02), 0.03, K::CHROME)
      p.box(seat_top + v(0, 0.13, -0.02), v(0.13, 0.06, 0.24), K::RUBBER)
      p.cylinder(bb, v(0.16, 0.03, 0.16), K::CHROME, rotation: K::ALONG_X)
      p.rod(bb + v(0.06, 0, 0), bb + v(0.06, -0.14, 0.08), 0.025, K::DARK_STEEL)
      p.rod(bb + v(-0.04, 0, -0.08), v(-0.2, 0, -0.2), 0.025, K::DARK_STEEL)
      p.box(rear + v(0, 0.36, 0.0), v(0.09, 0.02, 0.5), paint, rotation: K.pitch(0.05))
      tape(p, (bb + head) * 0.5_f32, v(0.06, 0.08, 0.08), K.pitch(-0.6), K::TAPE)
      # Chain run and guard, pedals, front fender, carrier rack, bell and reflectors.
      [0.07, -0.07].each { |dy| p.rod(bb + v(0.05, dy, 0), rear + v(0.05, dy * 0.45, 0), 0.012, K::INKY, ink: false) }
      p.box(v(0.06, 0.34, -0.29), v(0.012, 0.07, 0.42), paint)
      p.cylinder(rear + v(0.05, 0, 0), v(0.08, 0.012, 0.08), K::DARK_STEEL, rotation: K::ALONG_X, ink: false)
      p.box(bb + v(0.1, -0.14, 0.08), v(0.08, 0.025, 0.05), K::RUBBER, ink: false)
      p.rod(bb + v(-0.06, 0, 0), bb + v(-0.06, 0.14, -0.08), 0.025, K::DARK_STEEL, ink: false)
      p.box(bb + v(-0.1, 0.14, -0.08), v(0.08, 0.025, 0.05), K::RUBBER, ink: false)
      p.box(front + v(0, 0.36, -0.03), v(0.08, 0.02, 0.4), paint, rotation: K.pitch(-0.1))
      p.box(rear + v(0, 0.42, 0.04), v(0.2, 0.015, 0.34), K::DARK_STEEL)
      [-1, 1].each { |s| p.rod(rear + v(s * 0.09, 0.42, -0.1), rear + v(s * 0.04, 0, 0), 0.015, K::DARK_STEEL, ink: false) }
      p.cylinder(v(-0.18, 1.04, 0.26), v(0.06, 0.03, 0.06), K::CHROME)
      p.box(rear + v(0, 0.36, -0.26), v(0.05, 0.04, 0.012), K::RED_TEXT, ink: false)
      [-1, 1].each { |s| p.box(front + v(s * 0.06, 0.12, 0.1), v(0.012, 0.03, 0.05), Paint.toon(0xff9f0a, Finish::Glass, 0), ink: false) }
      p.cylinder(v(0, 0.76, 0.45), v(0.08, 0.05, 0.08), K::CHROME, rotation: K::ALONG_Z)
      p.cylinder(v(0, 0.76, 0.476), v(0.06, 0.006, 0.06), K::LAMP, rotation: K::ALONG_Z, ink: false)
      frame = bp.add(:frame, p, v(0, 0, 0), K.roll(0.07), density: 0.7)
      [rear, front].each { |at| add_wheel(bp, frame, at, ring_wheel(r, 0.045, K::CHROME, 10), r) }
      k = Parts.new
      k.box(v(0, 0, 0), v(0.32, 0.02, 0.25), K::STEEL)
      [-1, 1].each do |s|
        k.box(v(s * 0.16, 0.1, 0), v(0.012, 0.2, 0.25), K::STEEL, ink: false)
        k.box(v(0, 0.1, s * 0.125), v(0.32, 0.2, 0.012), K::STEEL, ink: false)
      end
      k.box(v(0.04, 0.12, 0), v(0.2, 0.18, 0.16), Paint.toon(0xc99a5b, Finish::Cloth, 3), rotation: K.turn(0.3))
      k.sphere(v(-0.08, 0.2, 0.04), v(0.14, 0.12, 0.12), K::LEAF[1])
      bp.add(:basket, k, v(0, 0.88, 0.5), parent: frame, attach: Attach::Glue, density: 0.4)
      PropDesign.new(:bicycle, bp, v(0.3, 0.55, 0.9))
    end

    # A sari-sari rack: strips of snack sachets hung from a pole, candy jars, a crate.
    def self.sari_sari(dice : Dice) : PropDesign
      bp = Blueprint.new
      p = Parts.new
      [-1, 1].each { |s| p.rod(v(s * 0.5, 0, -0.05), v(s * 0.5, 1.75, -0.05), 0.045, K::BAMBOO) }
      p.rod(v(-0.58, 1.66, -0.05), v(0.58, 1.66, -0.05), 0.04, K::BAMBOO)
      p.box(v(0, 0.78, -0.05), v(0.95, 0.04, 0.4), K::WOOD, collide: true)
      sign(p, v(0, 1.82, -0.05), 0.9, 0.18, Paint.toon(0xff2d55, Finish::Paint, 3), [K::CREAM, Paint.toon(0xffd60a, Finish::Paint, 2)], dice, count: 6, depth: 0.02)
      p.box(v(0.2, 0.15, 0), v(0.46, 0.3, 0.33), Paint.toon(dice.pick([0xd8262f, 0xf2c21a]), Finish::Plastic, 3))
      tape(p, v(0.5, 1.2, -0.05), v(0.07, 0.1, 0.07), Q.new, K::MASKING)
      # Shelf lip, legs braced under it, a row of soft-drink bottles and a cooking-oil bottle.
      p.box(v(0, 0.81, 0.15), v(0.95, 0.05, 0.02), K::DARK_WOOD, ink: false)
      [-1, 1].each { |sx| p.rod(v(sx * 0.5, 0.4, -0.05), v(sx * 0.2, 0.78, -0.05), 0.025, K::BAMBOO_DK, ink: false) }
      soda = [0x3a1a0e, 0x30d158, 0xff9f0a, 0x3a1a0e].map { |c| Paint.toon(c, Finish::Glass, 1) }
      4.times do |i|
        p.cylinder(v(0.12 + i * 0.09, 0.9, -0.14), v(0.06, 0.18, 0.06), soda[i])
        p.box(v(0.12 + i * 0.09, 0.9, -0.109), v(0.045, 0.05, 0.004), K::RED_TEXT, ink: false)
        p.cylinder(v(0.12 + i * 0.09, 1.01, -0.14), v(0.03, 0.04, 0.03), soda[i], ink: false)
      end
      # Cigarette and candy packs stacked by the bottles, and a coin dish.
      [K::WHITE, K::RED_TEXT, K::BLUE_TEXT].each_with_index { |m, i| p.box(v(0.4, 0.82 + i * 0.03 + 0.015, 0.07), v(0.1, 0.028, 0.06), m, rotation: K.turn(i * 0.15)) }
      p.cylinder(v(-0.4, 0.81, -0.16), v(0.1, 0.02, 0.1), K::ALU)
      # A strip of shampoo sachets on a nail at the side post.
      5.times { |k| p.box(v(-0.5, 1.4 - k * 0.07, -0.02), v(0.06, 0.065, 0.006), [K::RED_TEXT, K::BLUE_TEXT, K::CREAM][k % 3], ink: false) }
      rack = bp.add(:rack, p, density: 0.6)
      sachets = gaudy(dice, 4, Finish::Plastic, 1)
      [-0.33, 0.0, 0.33].each_with_index do |x, i|
        s = Parts.new
        s.box(v(0, -0.02, 0), v(0.06, 0.04, 0.03), K::INKY)
        6.times do |k|
          s.box(v(dice.range(-0.015, 0.015), -0.12 - k * 0.15, 0), v(0.15, 0.14, 0.03), sachets[(k + i) % 4],
            rotation: K.roll(dice.range(-0.12, 0.12)) * K.turn(dice.range(-0.2, 0.2)))
          # Crimped tops, brand bursts and a glint of foil on each sachet.
          s.box(v(0, -0.055 - k * 0.15, 0), v(0.15, 0.012, 0.032), sachets[(k + i + 1) % 4], ink: false)
          s.box(v(0, -0.12 - k * 0.15, 0.017), v(0.07, 0.05, 0.005), k.even? ? K::CREAM : K::RED_TEXT, ink: false)
          s.box(v(0.045, -0.15 - k * 0.15, 0.017), v(0.03, 0.02, 0.005), K::WHITE, ink: false)
        end
        bp.add(:strip, s, v(x, 1.64, -0.05), parent: rack, attach: Attach::Ball, swing: 0.6, density: 0.2)
      end
      j = Parts.new
      candy = [0xff2d55, 0x30d158, 0xffd60a].map { |c| Paint.toon(c, Finish::Glass, 1) }
      3.times do |i|
        jar(j, v(-0.2 + i * 0.17, 0, 0), 0.14, 0.2, candy[i], K::RED_TEXT, K::CREAM)
        3.times { |k| j.box(v(-0.2 + i * 0.17 + (k - 1) * 0.035, 0.13 + (k % 2) * 0.03, 0.035), v(0.03, 0.02, 0.03), candy[(i + k + 1) % 3], rotation: K.turn(k), ink: false) }
      end
      bp.add(:jars, j, v(-0.15, 0.8, 0.0), parent: rack, density: 0.6)
      PropDesign.new(:sari_sari, bp, v(0.6, 0.95, 0.3))
    end

    # A basketball hoop nailed to a leaning pole set in a concrete-filled tyre.
    def self.hoop(dice : Dice) : PropDesign
      bp = Blueprint.new
      p = Parts.new
      p.cylinder(v(0, 0.12, -0.2), v(0.62, 0.24, 0.62), K::RUBBER, collide: true)
      p.cylinder(v(0, 0.235, -0.2), v(0.44, 0.02, 0.44), Paint.toon(0xb8b0a4, Finish::Plaster, 4), ink: false)
      p.rod(v(0, 0.1, -0.2), v(0.0, 3.4, -0.12), 0.1, Paint.toon(dice.pick([0x2f6f9f, 0x8a2c2c, 0x7a7a72]), Finish::Paint, 4), collide: true)
      [2.95, 3.3].each { |y| p.rod(v(0, y, -0.15), v(0, y - 0.1, 0.0), 0.05, K::DARK_STEEL) }
      # Painted bands on the pole, bolts through the brackets and a tyre tread pattern.
      [0.6, 1.4].each { |y| p.cylinder(v(0, y, -0.2 + y * 0.0235), v(0.105, 0.12, 0.105), K::CREAM, ink: false) }
      [2.95, 3.3].each { |y| p.box(v(0, y - 0.1, 0.01), v(0.08, 0.04, 0.03), K::DARK_STEEL, ink: false) }
      8.times do |i|
        a = i * K::PI / 4
        p.box(v(::Math.cos(a) * 0.31, 0.12, -0.2 + ::Math.sin(a) * 0.31), v(0.02, 0.2, 0.1), K::CHARCOAL, rotation: K.turn(-a) * K.roll(0.4), ink: false)
      end
      root = bp.add(:pole, p, density: 2.0)
      b = Parts.new
      b.box(v(0, 0, 0), v(1.1, 0.75, 0.04), Paint.toon(0xf0e8d8, Finish::Wood, 4), collide: true)
      b.box(v(0, -0.1, 0.022), v(0.42, 0.32, 0.006), K::RED_TEXT, ink: false)
      b.box(v(0, -0.1, 0.026), v(0.34, 0.24, 0.006), Paint.toon(0xf0e8d8, Finish::Wood, 4), ink: false)
      b.box(v(0.3, 0.26, 0.022), v(0.3, 0.08, 0.006), Paint.toon(0x1a3fb0, Finish::Paint, 3), ink: false)
      tape(b, v(-0.48, -0.3, 0.025), v(0.14, 0.05, 0.006), K.roll(0.5))
      # A painted border round the board, nail heads and a sponsor's name.
      [-1, 1].each do |k|
        b.box(v(0, k * 0.355, 0.022), v(1.1, 0.04, 0.006), K::RED_TEXT, ink: false)
        b.box(v(k * 0.53, 0, 0.022), v(0.04, 0.75, 0.006), K::RED_TEXT, ink: false)
        [-1, 1].each { |j| b.box(v(k * 0.5, j * 0.32, 0.026), v(0.02, 0.02, 0.006), K::DARK_STEEL, ink: false) }
      end
      4.times { |i| b.box(v(-0.42 + i * 0.07, 0.26, 0.026), v(0.05, 0.06, 0.004), K::INKY, rotation: K.roll(dice.range(-0.1, 0.1)), ink: false) }
      board = bp.add(:board, b, v(0, 3.15, 0.02), K.roll(dice.range(-0.05, 0.05)), parent: root, attach: Attach::Glue, density: 0.6)
      r = Parts.new
      orange = Paint.toon(0xff6a10, Finish::Metal, 4)
      10.times do |i|
        a = i * 2 * K::PI / 10
        r.box(v(::Math.cos(a) * 0.23, 0, 0.25 + ::Math.sin(a) * 0.23), v(0.15, 0.025, 0.025), orange, rotation: K.turn(-a + K::HALF_PI), ink: i.even?)
      end
      net = Paint.toon(0xf4f4ee, Finish::Cloth, 3)
      6.times do |i|
        a = i * 2 * K::PI / 6
        r.rod(v(::Math.cos(a) * 0.22, 0, 0.25 + ::Math.sin(a) * 0.22), v(::Math.cos(a + 0.5) * 0.13, -0.38, 0.25 + ::Math.sin(a + 0.5) * 0.13), 0.012, net, ink: false)
      end
      r.box(v(0, 0, 0.05), v(0.2, 0.08, 0.1), orange)
      r.rod(v(-0.08, -0.04, 0.0), v(-0.08, -0.12, 0.08), 0.02, orange, ink: false)
      r.rod(v(0.08, -0.04, 0.0), v(0.08, -0.12, 0.08), 0.02, orange, ink: false)
      # A second, tattered ring of net lower down.
      6.times do |i|
        a = i * 2 * K::PI / 6 + 0.5
        r.box(v(::Math.cos(a) * 0.15, -0.2, 0.25 + ::Math.sin(a) * 0.15), v(0.15, 0.012, 0.012), net, rotation: K.turn(-a + K::HALF_PI), ink: false) if i != 4
      end
      bp.add(:rim, r, v(0, -0.25, 0.02), parent: board, attach: Attach::Glue, density: 0.8,
        colliders: [P::ColliderPart.new(:box, v(0.25, 0.06, 0.25), v(0, 0, 0.25))])
      # A scuffed ball left beside the tyre.
      ball = Parts.new
      ball.sphere(v(0, 0, 0), v(0.24, 0.24, 0.24), Paint.toon(0xe86a1a, Finish::Plastic, 3))
      ball.cylinder(v(0, 0, 0), v(0.244, 0.008, 0.244), K::INKY, ink: false)
      ball.cylinder(v(0, 0, 0), v(0.244, 0.008, 0.244), K::INKY, rotation: K::ALONG_X, ink: false)
      bp.add(:ball, ball, v(0.38, 0.12, 0.12), parent: root, density: 0.3)
      PropDesign.new(:hoop, bp, v(0.55, 1.8, 0.5))
    end
  end

  # Stray animals that dodge (almost) every time: cartoon chickens and aspin dogs.
  module Critters
    extend StreetKit
    alias K = StreetKit

    def self.random(dice : Dice) : PropDesign
      dice.chance?(0.6) ? chicken(dice) : dog(dice)
    end

    # A street chicken facing +Z: body root, head and tail on ball joints, legs.
    # `rigged` gives it a leg each, posed by the caller (see Critters.walk),
    # instead of one stiff pair merged into the body.
    def self.chicken(dice : Dice, rigged = false) : PropDesign
      bp = Blueprint.new
      bp.merged = false if rigged
      hex = dice.pick([0xb5532a, 0xf4efe4, 0x2b2b30, 0xd8902a])
      feather = Paint.toon(hex, Finish::Cloth, 2)
      wing = Paint.toon(hex == 0xf4efe4 ? 0xd8d0c0 : 0x6a2a14, Finish::Cloth, 2)
      red = Paint.toon(0xe0202a, Finish::Skin, 0)
      yellow = Paint.toon(0xf2b21a, Finish::Skin, 0)
      p = Parts.new
      p.sphere(v(0, 0.3, 0), v(0.26, 0.25, 0.34), feather, collide: true)
      p.sphere(v(0, 0.33, 0.1), v(0.2, 0.22, 0.2), feather)
      [-1, 1].each { |s| p.sphere(v(s * 0.12, 0.31, -0.02), v(0.06, 0.15, 0.24), wing, rotation: K.pitch(0.25)) }
      # Layered flight feathers at the wing tips and a ruff of hackles at the neck.
      [-1, 1].each do |s|
        3.times { |i| p.box(v(s * 0.145, 0.27 - i * 0.025, -0.12 - i * 0.03), v(0.02, 0.05, 0.12), i.even? ? wing : feather, rotation: K.pitch(0.35), ink: false) }
      end
      hackle = Paint.toon(hex == 0x2b2b30 ? 0x8a6a3a : 0xf2b21a, Finish::Cloth, 2)
      5.times do |i|
        a = (i - 2) * 0.5
        p.box(v(::Math.sin(a) * 0.09, 0.4, 0.14 + ::Math.cos(a) * 0.02), v(0.04, 0.1, 0.03), hex == 0xf4efe4 ? feather : hackle,
          rotation: K.turn(a) * K.pitch(0.3), ink: false)
      end
      body = bp.add(:body, p, density: 0.5)
      h = Parts.new
      h.sphere(v(0, 0.08, 0.02), v(0.13, 0.15, 0.14), feather)
      3.times { |i| h.box(v(0, 0.17 + (i == 1 ? 0.02 : 0), -0.02 + i * 0.045), v(0.025, 0.06, 0.04), red) }
      h.wedge(v(0, 0.08, 0.11), v(0.04, 0.035, 0.07), yellow)
      h.sphere(v(0, 0.03, 0.08), v(0.035, 0.06, 0.035), red)
      [-1, 1].each { |s| h.sphere(v(s * 0.055, 0.1, 0.06), v(0.025, 0.025, 0.025), K::INKY, ink: false) }
      bp.add(:head, h, v(0, 0.42, 0.14), parent: body, attach: Attach::Ball, swing: 0.7, density: 0.4)
      t = Parts.new
      tail = Paint.toon(hex == 0xf4efe4 ? 0xf4efe4 : 0x1f3a2e, Finish::Cloth, 2)
      3.times { |i| t.box(v((i - 1) * 0.03, 0.08, -0.02), v(0.02, 0.2, 0.06), tail, rotation: K.pitch(-0.5 - i * 0.2) * K.roll((i - 1) * 0.25)) }
      # Two long sickle feathers curling over.
      [-1, 1].each { |s| t.box(v(s * 0.02, 0.16, -0.1), v(0.015, 0.05, 0.16), tail, rotation: K.pitch(0.6) * K.roll(s * 0.2), ink: false) }
      bp.add(:tail, t, v(0, 0.36, -0.14), parent: body, attach: Attach::Ball, swing: 0.5, density: 0.2)
      leg = ->(l : Parts, x : Float64) do
        # A feathered thigh into the body, the scaly shank, and three
        # splayed front toes with a back claw.
        l.sphere(v(x, 0.02, 0), v(0.07, 0.09, 0.08), feather, ink: false)
        l.rod(v(x, 0, 0), v(x, -0.18, 0.01), 0.025, yellow)
        [-0.5, 0.0, 0.5].each { |a| l.box(v(x + ::Math.sin(a) * 0.04, -0.185, 0.03 + ::Math.cos(a) * 0.04), v(0.015, 0.012, 0.07), yellow, rotation: K.turn(a), ink: false) }
        l.box(v(x, -0.185, -0.03), v(0.012, 0.012, 0.04), yellow, ink: false)
      end
      if rigged
        [-1, 1].each do |s|
          l = Parts.new
          leg.call(l, 0.0)
          bp.add(s < 0 ? :leg_l : :leg_r, l, v(s * 0.05, 0.19, 0), parent: body, attach: Attach::Ball, swing: 0.6, density: 0.15)
        end
      else
        l = Parts.new
        [-1, 1].each { |s| leg.call(l, s * 0.05) }
        bp.add(:legs, l, v(0, 0.19, 0), parent: body, attach: Attach::Ball, swing: 0.6, density: 0.3)
      end
      PropDesign.new(:chicken, bp, v(0.15, 0.27, 0.22))
    end

    # Poses a rigged chicken (pieces: body, head, tail, leg_l, leg_r).
    # `phase` advances with the ground covered, so the feet don't slide;
    # `walking` blends the stride in, `peck` from 0 to 1 dips the head to
    # the ground. The head holds still and then thrusts forward with each
    # step, as a walking chicken's does.
    def self.walk(pose : Array(Q), phase : Float64, walking : Float64, peck : Float64) : Nil
      stride = ::Math.sin(phase) * 0.55 * walking
      pose[3] = K.pitch(stride)
      pose[4] = K.pitch(-stride)
      pose[0] = K.roll(::Math.sin(phase) * 0.07 * walking)
      k = (phase / ::Math::PI) % 1.0
      thrust = (k < 0.7 ? -0.18 * k / 0.7 : -0.18 + 0.18 * (k - 0.7) / 0.3) * walking
      dip = peck > 0 ? 1.1 * ::Math.sin(peck * ::Math::PI) ** 0.5 : 0.0
      pose[1] = K.pitch(thrust + dip)
      pose[2] = K.turn(::Math.sin(phase * 0.5) * 0.15 * walking) * K.pitch(0.1 * (1 - walking))
    end

    # An aspin street dog facing +Z: body root, head and tail on ball joints, leg pairs.
    def self.dog(dice : Dice) : PropDesign
      bp = Blueprint.new
      coat_hex, patch_hex = dice.pick([{0xc9925a, 0x8a5a30}, {0xe8d8b8, 0x3a2e28}, {0x3a2e28, 0xc9925a}, {0xb87838, 0xf4efe4}])
      coat = Paint.toon(coat_hex, Finish::Cloth, 3)
      patch = Paint.toon(patch_hex, Finish::Cloth, 3)
      pale = Paint.toon(0xf0e4cc, Finish::Cloth, 3)
      p = Parts.new
      p.box(v(0, 0.43, 0), v(0.24, 0.22, 0.46), coat, collide: true)
      p.sphere(v(0, 0.45, 0.2), v(0.27, 0.28, 0.26), coat)
      p.sphere(v(0, 0.44, -0.2), v(0.25, 0.25, 0.24), coat)
      p.sphere(v(0, 0.39, 0.25), v(0.16, 0.18, 0.12), pale, ink: false)
      p.box(v(0.05, 0.545, -0.06), v(0.14, 0.02, 0.18), patch, rotation: K.turn(0.3), ink: false)
      p.box(v(0.123, 0.47, -0.16), v(0.02, 0.1, 0.12), patch, ink: false)
      # A frayed rope collar with a tag, and ribs showing on a lean street dog.
      p.box(v(0, 0.53, 0.28), v(0.25, 0.04, 0.17), K::RED_TEXT, rotation: K.pitch(-0.6), ink: false) if dice.chance?(0.5)
      [-1, 1].each { |s| 3.times { |i| p.box(v(s * 0.122, 0.42, 0.04 - i * 0.05), v(0.006, 0.08, 0.012), patch, ink: false) } }
      body = bp.add(:body, p, density: 0.8)
      h = Parts.new
      h.sphere(v(0, 0.06, 0.04), v(0.2, 0.19, 0.2), coat)
      h.box(v(0, 0.02, 0.16), v(0.1, 0.09, 0.14), pale)
      h.sphere(v(0, 0.06, 0.235), v(0.05, 0.04, 0.04), K::INKY)
      h.box(v(0, -0.03, 0.19), v(0.04, 0.012, 0.06), Paint.toon(0xff6a8a, Finish::Skin, 0), rotation: K.pitch(0.4), ink: false)
      # Mouth line, whisker dots and a scar over one eye.
      h.box(v(0, -0.005, 0.225), v(0.07, 0.008, 0.008), K::INKY, ink: false)
      [-1, 1].each do |s|
        h.sphere(v(s * 0.055, 0.1, 0.13), v(0.035, 0.035, 0.02), K::INKY, ink: false)
        h.box(v(s * 0.05, 0.11, 0.14), v(0.012, 0.012, 0.006), K::WHITE, ink: false)
        h.box(v(s * 0.06, 0.15, 0.125), v(0.05, 0.012, 0.01), patch, rotation: K.roll(s * 0.3), ink: false)
        h.wedge(v(s * 0.07, 0.19, 0.0), v(0.03, 0.08, 0.11), patch, rotation: K.roll(s * -0.35) * K.pitch(-K::HALF_PI))
        h.wedge(v(s * 0.072, 0.18, 0.012), v(0.012, 0.05, 0.07), Paint.toon(0xe8a0a0, Finish::Skin, 0), rotation: K.roll(s * -0.35) * K.pitch(-K::HALF_PI), ink: false)
        3.times { |k| h.box(v(s * 0.03, 0.03 - k * 0.015, 0.232), v(0.008, 0.008, 0.004), K::INKY, ink: false) }
      end
      bp.add(:head, h, v(0, 0.56, 0.3), K.pitch(0.1), parent: body, attach: Attach::Ball, swing: 0.6, density: 0.6)
      [{:front_legs, 0.2}, {:back_legs, -0.2}].each do |(name, z)|
        l = Parts.new
        [-1, 1].each do |s|
          l.rod(v(s * 0.08, 0, 0), v(s * 0.08, -0.31, 0.02), 0.06, coat)
          l.sphere(v(s * 0.08, -0.31, 0.04), v(0.07, 0.05, 0.09), pale)
          [-0.02, 0.0, 0.02].each { |dx| l.box(v(s * 0.08 + dx, -0.32, 0.085), v(0.006, 0.02, 0.01), K::INKY, ink: false) }
        end
        l.sphere(v(0, 0.02, 0), v(0.22, 0.12, 0.14), coat, ink: false) if z < 0
        bp.add(name, l, v(0, 0.32, z), parent: body, attach: Attach::Ball, swing: 0.5, density: 0.5)
      end
      t = Parts.new
      t.rod(v(0, 0, 0), v(0, 0.14, -0.1), 0.045, coat)
      t.rod(v(0, 0.14, -0.1), v(0, 0.22, 0.0), 0.04, coat)
      t.sphere(v(0, 0.22, 0.0), v(0.05, 0.05, 0.05), patch)
      bp.add(:tail, t, v(0, 0.5, -0.31), parent: body, attach: Attach::Ball, swing: 0.6, density: 0.2)
      PropDesign.new(:dog, bp, v(0.15, 0.4, 0.42))
    end
  end
end
