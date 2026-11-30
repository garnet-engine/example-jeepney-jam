module JeepneyJam
  # Keeps the street fair. Pickups and drop-offs are planned with the street,
  # before anything is placed around them, so the curb where the rear swings out
  # stays free of parked vehicles and the pavement the passenger crosses stays
  # free of stalls and clutter. Moving traffic uses `gap?` to make sure it never
  # closes both sides of the road where the jeepney is about to pass.
  class Planner
    # A stretch of one side of the road kept clear for a pickup or a drop-off.
    # Nothing parks along `curb`; nothing stands on the pavement along `walk`.
    record Zone, kind : Symbol, side : Int32, s : Float64, curb : Range(Float64, Float64), walk : Range(Float64, Float64)

    # A hailer to spawn when the jeepney comes within range.
    record Hail, s : Float64, side : Int32, value : Int32, role : Role

    # The approach to a pickup: the rear swings out from a little before the
    # hailer until the front has passed them.
    PICKUP_CURB = -12.0..8.0
    PICKUP_WALK = -5.0..4.0
    # The stretch before a doorway where the drop-off dial can open.
    DROP_ZONE = 25.0
    # Drop-offs: the whole zone where the dial can open, and the pavement in
    # front of the doorway that the passenger flies across.
    DROP_AFTER = 5.0
    DROP_WALK  = -6.0..3.0
    # Free road width the jeepney needs to get by (2.1 m body plus margin).
    PASS_GAP = 3.6
    # How far in from the curb the swinging rear reaches during a pickup or drop.
    SWING_BAND = 3.2

    getter zones = [] of Zone
    getter hails = Deque(Hail).new

    def initialize(@dice : Dice)
      @next_hail = 40.0
      @next_special = 300.0
      @next_door = {-1 => 30.0, 1 => 30.0}
    end

    # Plans one segment's drop-off doorways and hailers. Segments are planned
    # one ahead of being populated, so every zone (which reaches at most
    # DROP_ZONE back) is known before anything near it is placed.
    def plan(segment : Segment) : Nil
      segment.doorways.sort_by(&.s).each do |door|
        next if door.s < @next_door[door.side] || door.s - DROP_ZONE < 30
        door.fare = true
        @next_door[door.side] = door.s + @dice.range(55, 110).to_f
        @zones << Zone.new(:drop, door.side, door.s, (door.s - DROP_ZONE - 2)..(door.s + DROP_AFTER),
          (door.s + DROP_WALK.begin)..(door.s + DROP_WALK.end))
      end
      finish = segment.start_s + Segment::LENGTH
      while @next_hail < finish
        s = @next_hail
        @next_hail += @dice.range(22, 48).to_f
        side = @dice.sign.to_i
        value = @dice.pick([10, 10, 10, 20, 20, 30])
        if s > @next_special
          @next_special = s + @dice.range(400, 700).to_f
          role = @dice.pick([Role::Husband, Role::Backpacker, Role::FreeSpirit, Role::Veteran])
        else
          role = Role::Local
        end
        @hails << Hail.new(s, side, value, role)
        @hails << Hail.new(s + 1.1, side, value, Role::Wife) if role.husband?
        @zones << Zone.new(:pickup, side, s, (s + PICKUP_CURB.begin)..(s + PICKUP_CURB.end + (role.husband? ? 1.1 : 0.0)),
          (s + PICKUP_WALK.begin)..(s + PICKUP_WALK.end))
      end
    end

    # Whether a vehicle may park on `side` spanning s ± half_length.
    def parking_clear?(s : Float64, side : Int32, half_length : Float64) : Bool
      @zones.none? { |z| z.side == side && z.curb.begin < s + half_length && s - half_length < z.curb.end }
    end

    # Whether a stall, prop or walker may stand on the pavement at `s` on `side`.
    def pavement_clear?(s : Float64, side : Int32, reach = 0.0) : Bool
      @zones.none? { |z| z.side == side && z.walk.begin - reach < s && s < z.walk.end + reach }
    end

    def forget(before : Float64) : Nil
      @zones.reject! { |z| z.curb.end < before }
    end

    def reseed(@dice : Dice) : Nil
    end

    # Drops everything planned from `from` on (the road there is about to be
    # laid out again) and plans afresh with `dice` from there.
    def replan(from : Float64, dice : Dice) : Nil
      @dice = dice
      @zones.reject! { |z| z.s >= from }
      kept = @hails.reject { |h| h.s >= from }
      @hails.clear
      kept.each { |h| @hails << h }
      @next_hail = from + 20.0 if @next_hail > from
      @next_door = {-1 => from + 30.0, 1 => from + 30.0}
    end

    # Whether lateral spans (sorted or not) leave a gap of PASS_GAP somewhere
    # across a road of the given half width.
    def self.gap?(half_width : Float64, spans : Array(Tuple(Float64, Float64)), need = PASS_GAP) : Bool
      edge = -half_width
      spans.sort_by(&.[0]).each do |(a, b)|
        return true if a - edge >= need
        edge = {edge, b}.max
      end
      half_width - edge >= need
    end

    # The free lateral position nearest `wanted` inside [-limit, limit] that
    # stays `clearance` away from every span, or nil when there is none.
    def self.free_point(wanted : Float64, limit : Float64, spans : Array(Tuple(Float64, Float64)), clearance : Float64) : Float64?
      blocked = spans.map { |(a, b)| {a - clearance, b + clearance} }.sort_by(&.[0])
      best : Float64? = nil
      edge = -limit
      consider = ->(lo : Float64, hi : Float64) do
        return if hi < lo
        point = wanted.clamp(lo, hi)
        best = point if best.nil? || (point - wanted).abs < (best.not_nil! - wanted).abs
      end
      blocked.each do |(a, b)|
        consider.call(edge, {a, limit}.min)
        edge = {edge, b}.max
      end
      consider.call(edge, limit)
      best
    end
  end
end
