module JeepneyJam
  # Pesos, fares, damage charges and run statistics.
  class Ledger
    GOAL       = 500
    PERFECT    =    5
    HIT_CHARGE =    1

    getter fare_scale = 1
    getter goal = GOAL
    getter pesos = 0
    getter deliveries = 0
    getter perfects = 0
    getter missed_dives = 0
    getter bowled = 0
    getter smashed = 0
    getter damage = 0
    getter failed_throws = 0
    getter specials = 0
    getter tips = 0
    getter elapsed = 0.0
    @charged = Set(UInt64).new

    def fare_scale=(sc : Int32) : Nil
      @fare_scale = {sc, 1}.max
      @goal = GOAL
    end

    # Back to a fresh run: the tutorial's earnings and clock are dropped.
    def reset : Nil
      @pesos = @deliveries = @perfects = @missed_dives = @bowled = @smashed = @damage = @failed_throws = @specials = @tips = 0
      @elapsed = 0.0
      @charged.clear
    end

    # A copy to come back to (the tutorial's rewinds).
    def snapshot : Ledger
      copy = Ledger.new
      copy.restore(self)
      copy
    end

    def restore(from : Ledger) : Nil
      @fare_scale, @goal = from.fare_scale, from.goal
      @pesos, @deliveries, @perfects, @missed_dives = from.pesos, from.deliveries, from.perfects, from.missed_dives
      @bowled, @smashed, @damage, @failed_throws = from.bowled, from.smashed, from.damage, from.failed_throws
      @specials, @tips, @elapsed = from.specials, from.tips, from.elapsed
      @charged = from.charged.dup
    end

    protected getter charged

    # Test hook: start a run with some pesos already earned.
    def grant(amount : Int32) : Nil
      @pesos += amount
    end

    def finished? : Bool
      @pesos >= @goal
    end

    def debt? : Bool
      @pesos < 0
    end

    def tick(dt : Float64) : Nil
      @elapsed += dt unless finished?
    end

    # Charges once per distinct object. Returns true when a charge was made.
    def hit(object : UInt64, charge : Int32 = HIT_CHARGE) : Bool
      return false if finished? || @charged.includes?(object)
      @charged << object
      amt = {charge, 1}.max
      @pesos -= amt
      @damage += amt
      @smashed += 1
      true
    end

    def bowl : Nil
      @bowled += 1
    end

    def miss_dive : Nil
      @missed_dives += 1
    end

    def fail_throw : Nil
      @failed_throws += 1
    end

    # Pays a delivered fare plus a percentage tip and the perfect bonus.
    # Returns the total paid.
    def deliver(fare : Int32, tip_percent : Int32, perfect : Bool, special : Bool) : Int32
      tip = Ledger.tip(fare, tip_percent) + (perfect ? PERFECT * @fare_scale : 0)
      paid = fare + tip
      @pesos += paid
      @tips += tip
      @deliveries += 1
      @perfects += 1 if perfect
      @specials += 1 if special
      paid
    end

    # Whole pesos, rounded half up.
    def self.tip(fare : Int32, percent : Int32) : Int32
      ((fare * percent + 50) // 100).to_i
    end

    MEDALS = {gold: 150.0, silver: 210.0, bronze: 300.0}

    def medal : Symbol
      MEDALS.each { |name, limit| return name if @elapsed <= limit }
      :pasado
    end
  end
end
