module JeepneyJam
  # The drop-off timing dial: an arm sweeps back and forth across +/-60 degrees
  # and the player releases it when it lines up with the doorway's wedge.
  class Dial
    RANGE     = 1.05
    REAL_TIME =  1.2

    enum Result
      Perfect
      Good
      Miss
    end

    getter arm : Float64 = -RANGE
    getter target = 0.0
    getter wedge : Float64
    getter elapsed = 0.0
    @direction = 1.0
    @speed : Float64

    def initialize(fare_value : Int32, swing_depth : Float64)
      @wedge = case fare_value
               when 10 then 0.36
               when 20 then 0.28
               else         0.21
               end
      @speed = 3.0 + (fare_value - 10) * 0.05 + swing_depth.abs * 0.6
    end

    def target=(angle : Float64) : Nil
      @target = angle.clamp(-RANGE, RANGE)
    end

    # Advances by real (unscaled) seconds. Returns true when time runs out.
    def advance(dt : Float64) : Bool
      @elapsed += dt
      @arm += @direction * @speed * dt
      if @arm > RANGE
        @arm = RANGE - (@arm - RANGE)
        @direction = -1.0
      elsif @arm < -RANGE
        @arm = -RANGE + (-RANGE - @arm)
        @direction = 1.0
      end
      @elapsed >= REAL_TIME
    end

    # Sweeps the arm without using up any of the time to let go (the
    # tutorial shows it moving while it explains).
    def idle(dt : Float64) : Nil
      elapsed = @elapsed
      advance(dt)
      @elapsed = elapsed
    end

    # The result whatever the arm says (the tutorial's takes each show one).
    property forced : Result? = nil

    def result : Result
      @forced || arm_result
    end

    # Where the arm actually is.
    def arm_result : Result
      error = (@arm - @target).abs
      return Result::Perfect if error <= @wedge * 0.3
      return Result::Good if error <= @wedge
      Result::Miss
    end
  end
end
