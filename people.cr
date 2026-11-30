require "./characters"

module JeepneyJam
  # Who a person is, for looks and special-fare rules.
  enum Role
    Local
    Husband   # The Couple: big sunburnt foreigner in a floral shirt
    Wife      # The Couple: his Filipina wife, who runs the outing
    Backpacker
    FreeSpirit
    Veteran
    Driver
  end

  # A person's appearance, generated from dice or a special role.
  record Look, role : Role, skin : Int32, hair : Int32, hair_style : Symbol, shirt : Int32, shirt_style : Symbol,
    pants : Int32, pants_style : Symbol, shoes : Int32, height : Float32, girth : Float32, prop : Symbol, hat : Symbol,
    accent : Int32

  # The person rig: eleven pieces that hang along -Y from their pivots and
  # become a ragdoll joined by ball joints when the person is hit.
  module People
    PELVIS    =  0
    TORSO     =  1
    HEAD      =  2
    ARM_L     =  3
    FOREARM_L =  4
    ARM_R     =  5
    FOREARM_R =  6
    THIGH_L   =  7
    SHIN_L    =  8
    THIGH_R   =  9
    SHIN_R    = 10
    COUNT     = 11

    SKINS     = [0x8a5a3c, 0xa86f4c, 0xc48a62, 0x7a4c30, 0xd9a47c, 0x9c6844]
    HAIRS     = [0x16110f, 0x221a16, 0x2e2420, 0x5a3a26, 0xb0aaa4]
    SHIRTS    = [0xff3b5c, 0xffd23f, 0x3ec1ff, 0x2fd17a, 0xffffff, 0xff8a2a, 0xa36bff, 0x1a3c8c, 0xe8e0d0, 0x14a39a, 0xff6fb5]
    PANTS     = [0x2b3a67, 0x3c3c44, 0x6b5a46, 0x1f2a3a, 0x8a7d6b, 0x203d2f, 0x4a2c2c]
    SHOES     = [0x2a6fff, 0xff3355, 0x23c06a, 0x222222, 0xffffff, 0xffb020]
    LOCAL_PROPS = [:none, :none, :none, :umbrella, :bag, :phone, :fan, :bilao, :bag, :none]
    LOCAL_HATS  = [:none, :none, :none, :none, :cap, :cap, :salakot, :towel]

    def self.v(x, y, z)
      JeepneyJam.v(x, y, z)
    end

    # Passers-by come from a fixed cast: each is a morphed character that
    # takes a long while to build on a phone, so they're built ahead (see
    # `warm`) rather than one per spawn while driving.
    CAST = 40
    @@cast : Array(Look)? = nil
    @@warmed = 0

    def self.cast : Array(Look)
      @@cast ||= Array.new(CAST) { |i| fresh_local(Dice.new(7001 + i * 7919)) }
    end

    def self.local(dice : Dice) : Look
      cast[dice.int(CAST)]
    end

    # Builds the next of the cast; true once they're all built.
    def self.warm : Bool
      return true if @@warmed >= CAST
      blueprint(cast[@@warmed])
      @@warmed += 1
      @@warmed >= CAST
    end

    def self.fresh_local(dice : Dice) : Look
      female = dice.chance?(0.5)
      style = female ? dice.pick([:long, :bun, :bob, :ponytail]) : dice.pick([:short, :short, :buzz, :spiky])
      shirt_style = dice.pick([:tee, :tee, :tee, :polo, :jersey, :uniform, :sando])
      shirt = shirt_style == :uniform ? 0xf4f2ea : dice.pick(SHIRTS)
      pants_style = female ? dice.pick([:skirt, :jeans, :shorts, :jeans]) : dice.pick([:jeans, :shorts, :shorts, :jeans])
      pants = shirt_style == :uniform ? 0x1c2a55 : dice.pick(PANTS)
      age = dice.float
      hair = age > 0.85 ? 0xb8b2aa : dice.pick(HAIRS[0, 4])
      Look.new(Role::Local, dice.pick(SKINS), hair, style, shirt, shirt_style, pants, pants_style, dice.pick(SHOES),
        dice.range(0.88, 1.06), dice.range(0.85, 1.35), dice.pick(LOCAL_PROPS), dice.pick(LOCAL_HATS), dice.pick(SHIRTS))
    end

    def self.special(role : Role, dice : Dice) : Look
      case role
      when .husband?
        Look.new(role, 0xf0a890, 0xd8cfc0, :bald, 0x2ec4b6, :floral, 0xc8b68a, :cargo, 0xffffff, 1.12_f32, 1.75_f32, :none, :none, 0xff5d8f)
      when .wife?
        Look.new(role, 0xb07850, 0x140f0c, :long, 0xff4fa3, :blouse, 0xffffff, :jeans, 0xffd23f, 0.9_f32, 0.95_f32, :umbrella, :none, 0xffd23f)
      when .backpacker?
        Look.new(role, 0xf2c4a8, 0x8a6a3a, :messy, 0xe9dcc0, :linen, 0x6a3fb5, :elephant, 0x7a5a3a, 1.08_f32, 0.9_f32, :backpack, :none, 0x2fd17a)
      when .free_spirit?
        Look.new(role, 0xf5d0b5, 0x9a6a3a, :dreads, 0x6b7a4a, :layers, 0x5a4a6a, :skirt, 0x4a3a2a, 1.0_f32, 0.9_f32, :hammock, :none, 0xd16b2a)
      when .veteran?
        Look.new(role, 0xf0b89a, 0xc8c0b8, :buzz, 0x55603a, :polo, 0xc4b48c, :cargo, 0x3a2a1a, 1.05_f32, 1.4_f32, :cigar, :cap, 0x1a2a4a)
      when .driver?
        Look.new(role, 0x8a5a3c, 0x16110f, :short, 0xf4f0e6, :rolled, 0x3a3a44, :shorts, 0x2a6fff, 0.98_f32, 1.45_f32, :towel, :cap, 0xe3262f)
      else
        local(dice)
      end
    end

    # Builds the rig blueprint for a look: a sculpted, skinned character (see
    # characters.cr), from a fixed profile (a special role's by default) or
    # sampled from the look.
    def self.blueprint(look : Look, profile : Characters::Profile? = Characters::Profiles.for(look.role)) : Blueprint
      bp = Characters.model(look, profile).blueprint
      bp.merged = false
      bp
    end

    # --- Poses ---------------------------------------------------------------

    private def self.rx(a) : Q
      Q.axis_angle(v(1, 0, 0), a.to_f32)
    end

    private def self.rz(a) : Q
      Q.axis_angle(v(0, 0, 1), a.to_f32)
    end

    private def self.ry(a) : Q
      Q.axis_angle(v(0, 1, 0), a.to_f32)
    end

    def self.rest : Array(Q)
      Array(Q).new(COUNT) { Q.new }
    end

    def self.smooth(k : Float64) : Float64
      t = k.clamp(0.0, 1.0)
      t * t * (3 - 2 * t)
    end

    def self.blend(a : Array(Q), b : Array(Q), k : Float64, into : Array(Q)? = nil) : Array(Q)
      t = k.clamp(0.0, 1.0).to_f32
      out = into || Array(Q).new(COUNT) { Q.new }
      COUNT.times { |i| out[i] = a[i].slerp(b[i], t) }
      out
    end

    # Rotations per rig piece for a named pose. `t` is time in seconds and
    # `amount` a pose-specific intensity in 0..1.
    def self.pose(name : Symbol, t : Float64, amount : Float64 = 1.0, into : Array(Q)? = nil) : Array(Q)
      q = into || Array(Q).new(COUNT) { Q.new }
      (0...COUNT).each { |i| q[i] = Q.new }
      case name
      when :walk
        phase = t * 7.5
        swing = ::Math.sin(phase) * 0.55
        q[THIGH_L] = rx(-swing)
        q[THIGH_R] = rx(swing)
        q[SHIN_L] = rx({::Math.cos(phase) * 0.6, 0.0}.max)
        q[SHIN_R] = rx({-::Math.cos(phase) * 0.6, 0.0}.max)
        q[ARM_L] = rx(swing * 0.8) * rz(0.12)
        q[ARM_R] = rx(-swing * 0.8) * rz(-0.12)
        q[FOREARM_L] = rx(-0.3)
        q[FOREARM_R] = rx(-0.3)
        q[TORSO] = ry(swing * 0.15)
      when :stand
        breathe = ::Math.sin(t * 2) * 0.03
        q[ARM_L] = rz(0.12 + breathe)
        q[ARM_R] = rz(-0.12 - breathe)
        q[FOREARM_L] = rx(-0.15)
        q[FOREARM_R] = rx(-0.15 - amount * 1.25)
        q[HEAD] = ry(::Math.sin(t * 0.7) * 0.4)
      when :chat
        q[ARM_L] = rx(-0.4) * rz(0.2)
        q[FOREARM_L] = rx(-1.2 - ::Math.sin(t * 5) * 0.4)
        q[ARM_R] = rz(-0.12)
        q[HEAD] = rx(::Math.sin(t * 3) * 0.15) * ry(-0.3)
      when :hail
        # Arm up, waving harder as the jeepney nears.
        wave = ::Math.sin(t * (6 + amount * 10)) * (0.25 + amount * 0.45)
        q[ARM_R] = rz(-2.7 - amount * 0.25) * rx(-0.2)
        q[FOREARM_R] = rz(wave) * rx(-0.2)
        q[ARM_L] = rz(0.2 + amount * 0.3)
        q[TORSO] = rz(wave * 0.1 * amount) * rx(-0.05 * amount)
        q[HEAD] = rx(-0.15 * amount)
        bounce = amount > 0.6 ? ::Math.sin(t * 14).abs * 0.25 * amount : 0.0
        q[THIGH_L] = rx(-bounce)
        q[SHIN_L] = rx(bounce * 1.5)
      when :dive
        # Superman dive: arms out ahead, legs kicking.
        q[ARM_L] = rx(-2.9) * rz(0.25)
        q[ARM_R] = rx(-2.9) * rz(-0.25)
        q[THIGH_L] = rx(0.2 + ::Math.sin(t * 20) * 0.3)
        q[THIGH_R] = rx(0.2 - ::Math.sin(t * 20) * 0.3)
        q[SHIN_L] = rx(0.5)
        q[SHIN_R] = rx(0.7)
        q[HEAD] = rx(-0.4)
      when :flail
        q[ARM_L] = rx(-2.0 + ::Math.sin(t * 17) * 1.1) * rz(0.6 + ::Math.sin(t * 13) * 0.5)
        q[ARM_R] = rx(-1.4 + ::Math.cos(t * 15) * 1.1) * rz(-0.6 - ::Math.cos(t * 11) * 0.5)
        q[FOREARM_L] = rx(-0.8 + ::Math.sin(t * 21) * 0.6)
        q[FOREARM_R] = rx(-0.8 + ::Math.cos(t * 19) * 0.6)
        q[THIGH_L] = rx(-0.6 + ::Math.sin(t * 16) * 0.8)
        q[THIGH_R] = rx(-0.6 + ::Math.cos(t * 14) * 0.8)
        q[SHIN_L] = rx(0.8 + ::Math.sin(t * 18) * 0.5)
        q[SHIN_R] = rx(0.8 + ::Math.cos(t * 17) * 0.5)
        q[HEAD] = rx(::Math.sin(t * 9) * 0.4)
      when :sit
        # `amount` is how crowded the bench is: 0 roomy, 1 shoulder to shoulder.
        sit(q, t, 0.0, amount)
      when :panic
        sit(q, t, amount)
      when :pass
        # Seated, passing a fare along the aisle: `amount` is the reach (0..1),
        # positive with the left arm, negative with the right.
        pass(q, t, amount)
      when :catch
        # Catching the rear vertical grab bars on a moving jeepney: at
        # amount=0 arms reach forward and wide onto the chrome bars while
        # legs trail back in the wind; as amount rises to 1 elbows pull the
        # chest in and the left knee swings up toward the rear step.
        k = amount.clamp(0.0, 1.0)
        q[ARM_L] = ry(0.48 + 0.38 * k) * rx(-1.72 + 0.52 * k)
        q[ARM_R] = ry(-0.48 - 0.38 * k) * rx(-1.72 + 0.52 * k)
        q[FOREARM_L] = rx(-0.45 - 0.65 * k)
        q[FOREARM_R] = rx(-0.45 - 0.65 * k)
        q[THIGH_L] = rx(0.45 - 1.55 * k)
        q[SHIN_L] = rx(0.7 + 0.65 * k)
        q[THIGH_R] = rx(0.3 - 0.55 * k)
        q[SHIN_R] = rx(0.55 + 0.15 * k)
        q[TORSO] = rx(0.18 + 0.34 * k)
        q[HEAD] = rx(-0.22 - 0.18 * k)
      when :climb
        # Pulling up off the rear step into the doorway: hands still on the
        # vertical grab bars either side of the entrance, elbows tucked in
        # as the knee drives up and torso ducks under the header.
        k = amount.clamp(0.0, 1.0)
        lift = ::Math.sin(k * ::Math::PI)
        q[ARM_L] = ry(0.68 + 0.08 * k) * rx(-1.35 + 0.2 * k)
        q[ARM_R] = ry(-0.68 - 0.08 * k) * rx(-1.35 + 0.2 * k)
        q[FOREARM_L] = rx(-1.25 + 0.1 * k)
        q[FOREARM_R] = rx(-1.25 + 0.1 * k)
        q[THIGH_L] = rx(-1.15 * lift - 0.2 * k)
        q[SHIN_L] = rx(1.4 * lift + 0.3 * k)
        q[THIGH_R] = rx(0.15 * lift - 0.35 * k)
        q[SHIN_R] = rx(0.45 * k)
        q[TORSO] = rx(0.48 + 0.34 * k)
        q[HEAD] = rx(-0.38 - 0.2 * k)
      when :stoop
        # Ducking under the low roof and rear header: bent well forward,
        # knees soft, chin up to see the cabin and one hand up on the
        # ceiling grab rail. `amount` 0..1.
        k = amount.clamp(0.0, 1.0)
        q[TORSO] = rx(0.84 * k)
        q[HEAD] = rx(-0.62 * k)
        q[THIGH_L] = rx(-0.52 * k)
        q[THIGH_R] = rx(-0.44 * k)
        q[SHIN_L] = rx(0.76 * k)
        q[SHIN_R] = rx(0.66 * k)
        q[ARM_R] = rz(0.22 * k) * rx(-3.35 * k)
        q[FOREARM_R] = rx(-0.45 * k)
        q[ARM_L] = rx(-0.55 * k) * rz(0.18)
        q[FOREARM_L] = rx(-0.85 * k)
      when :straddle
        q[THIGH_L] = rx(-1.25) * rz(0.25)
        q[THIGH_R] = rx(-1.25) * rz(-0.25)
        q[SHIN_L] = rx(1.0)
        q[SHIN_R] = rx(1.0)
        q[ARM_L] = rx(-1.0) * rz(0.25)
        q[ARM_R] = rx(-1.0) * rz(-0.25)
        q[FOREARM_L] = rx(-0.4)
        q[FOREARM_R] = rx(-0.4)
        q[TORSO] = rx(0.12)
      when :pedal
        phase = t * 6
        q[THIGH_L] = rx(-1.2 - ::Math.sin(phase) * 0.35)
        q[THIGH_R] = rx(-1.2 + ::Math.sin(phase) * 0.35)
        q[SHIN_L] = rx(1.1 + ::Math.cos(phase) * 0.35)
        q[SHIN_R] = rx(1.1 - ::Math.cos(phase) * 0.35)
        q[ARM_L] = rx(-1.1) * rz(0.2)
        q[ARM_R] = rx(-1.1) * rz(-0.2)
        q[TORSO] = rx(0.3)
      when :perch
        q[THIGH_L] = rx(-1.5)
        q[THIGH_R] = rx(-1.45)
        q[SHIN_L] = rx(1.3 + ::Math.sin(t * 3) * 0.3)
        q[SHIN_R] = rx(1.3 + ::Math.cos(t * 3) * 0.3)
        q[ARM_L] = rz(0.5) * rx(0.4)
        q[ARM_R] = rz(-0.5) * rx(0.4)
      when :fist
        shake = ::Math.sin(t * 22) * 0.35
        q[ARM_R] = rx(-2.2) * rz(-0.4)
        q[FOREARM_R] = rx(-1.0 + shake)
        q[ARM_L] = rz(0.5)
        q[FOREARM_L] = rx(-1.6)
        q[TORSO] = rx(-0.1 + shake * 0.1)
        q[HEAD] = rx(-0.2) * ry(shake * 0.3)
      when :cheer
        bounce = ::Math.sin(t * 12)
        q[ARM_L] = rz(2.6 + bounce * 0.2)
        q[ARM_R] = rz(-2.6 - bounce * 0.2)
        q[FOREARM_L] = rz(0.3 * bounce)
        q[FOREARM_R] = rz(-0.3 * bounce)
      when :vend
        q[ARM_L] = rx(-0.9) * rz(0.2)
        q[ARM_R] = rx(-0.7 - ::Math.sin(t * 4) * 0.3) * rz(-0.2)
        q[FOREARM_L] = rx(-0.6)
        q[FOREARM_R] = rx(-0.9 + ::Math.sin(t * 8) * 0.3)
        q[TORSO] = rx(0.15)
      when :drive
        # Seated at the wheel, one elbow resting out of the window.
        q[THIGH_L] = rx(-1.5)
        q[THIGH_R] = rx(-1.5)
        q[SHIN_L] = rx(1.45)
        q[SHIN_R] = rx(1.45)
        turn = amount * 0.6
        q[ARM_R] = rx(-1.0) * rz(-0.15)
        q[FOREARM_R] = rx(-0.6 + turn * 0.3)
        q[ARM_L] = rz(1.1) * rx(-0.2)
        q[FOREARM_L] = rx(-1.9)
        q[TORSO] = rz(-turn * 0.15) * rx(-0.1)
        q[HEAD] = ry(::Math.sin(t * 0.8) * 0.3 - turn * 0.4)
      when :lounge
        # Slumped back in a lawn chair, legs out, arms dangling, breathing
        # slowly; his head lolls forward so it rests clear of the chair back.
        breathe = ::Math.sin(t * 1.3) * 0.04
        # Leaning back into the chair, head rolled back and to one side.
        q[TORSO] = rx(-0.62 + breathe)
        q[HEAD] = rx(-0.18 - breathe * 0.5) * rz(0.28)
        q[THIGH_L] = rx(-1.35) * rz(0.25)
        q[THIGH_R] = rx(-1.3) * rz(-0.25)
        q[SHIN_L] = rx(0.6)
        q[SHIN_R] = rx(0.75)
        # Forearms laid along the chair arms, hands over their front ends.
        q[ARM_L] = rz(0.22) * rx(0.45)
        q[ARM_R] = rz(-0.22) * rx(0.45)
        q[FOREARM_L] = rx(-1.35)
        q[FOREARM_R] = rx(-1.35)
      end
      q
    end

    # Bench sitting with escalating panic: 0 calm, 1 gripping, 2 clinging,
    # 3 half standing, 4 legs flying while hanging on with both hands.
    private def self.sit(q : Array(Q), t : Float64, panic : Float64, crowd : Float64 = 0.0) : Nil
      level = (panic * 4).clamp(0.0, 4.0)
      jitter = ::Math.sin(t * (9 + level * 4)) * 0.1 * level
      q[THIGH_L] = rx(-1.5 + (level > 3 ? ::Math.sin(t * 16) * 0.9 * (level - 3) : 0.0))
      q[THIGH_R] = rx(-1.5 + (level > 3 ? ::Math.cos(t * 15) * 0.9 * (level - 3) : 0.0))
      q[SHIN_L] = rx(1.5 - (level > 3 ? 0.8 : 0.0))
      q[SHIN_R] = rx(1.5 - (level > 3 ? 0.6 : 0.0))
      if level < 1
        # Hands in the lap, elbows tucked in tighter the more crowded the
        # bench, swaying gently with the ride.
        tuck = crowd.clamp(0.0, 1.0)
        q[ARM_L] = rx(-0.5 - 0.1 * tuck) * rz(0.1 - 0.12 * tuck)
        q[ARM_R] = rx(-0.5 - 0.1 * tuck) * rz(-0.1 + 0.12 * tuck)
        q[FOREARM_L] = rx(-0.9 - 0.25 * tuck)
        q[FOREARM_R] = rx(-0.9 - 0.25 * tuck)
        sway = ::Math.sin(t * 1.9) * 0.035 + ::Math.sin(t * 4.3) * 0.012
        q[TORSO] = rz(sway) * rx(::Math.sin(t * 1.3) * 0.02)
        q[HEAD] = rx(0.25) * rz(-sway * 0.8) # looking at the phone
      else
        # Grip the overhead rail; more frantic as panic rises.
        q[ARM_L] = rz(2.4 + jitter) * rx(-0.3)
        q[ARM_R] = level > 2 ? rz(-1.4 + jitter) * rx(-0.5) : rz(-2.4 - jitter) * rx(-0.3)
        q[FOREARM_L] = rx(-0.3 + jitter)
        q[FOREARM_R] = rx(-0.8 - jitter)
        q[TORSO] = rz(jitter * 1.5) * rx(level > 2 ? -0.35 : 0.0)
        q[HEAD] = rx(-0.3 * level / 4) * ry(::Math.sin(t * 11) * 0.3 * level / 4)
      end
    end

    # Seated with one arm reaching out along the aisle to pass a fare on.
    private def self.pass(q : Array(Q), t : Float64, amount : Float64) : Nil
      sit(q, t, 0.0, 0.5)
      reach = amount.abs.clamp(0.0, 1.0)
      if amount >= 0
        q[ARM_L] = rx(-0.5 - 1.0 * reach) * rz(0.1 + 0.35 * reach)
        q[FOREARM_L] = rx(-0.9 + 0.75 * reach)
        q[TORSO] = rz(0.1 * reach) * rx(0.12 * reach)
        q[HEAD] = ry(0.45 * reach) * rx(0.1)
      else
        q[ARM_R] = rx(-0.5 - 1.0 * reach) * rz(-0.1 - 0.35 * reach)
        q[FOREARM_R] = rx(-0.9 + 0.75 * reach)
        q[TORSO] = rz(-0.1 * reach) * rx(0.12 * reach)
        q[HEAD] = ry(-0.45 * reach) * rx(0.1)
      end
    end
  end
end
