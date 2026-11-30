module JeepneyJam
  # An endless seeded road centreline, sampled every metre. Heading 0 runs
  # toward +Z; positive lateral offsets are on the driver's left (+X at heading 0).
  class Road
    record Sample, s : Float64, x : Float64, z : Float64, heading : Float64, width : Float64, curvature : Float64

    enum Mood
      Straight
      Windy
    end

    STEP = 1.0
    # Tightest curvature the generator ever uses: a 24 m radius, which the
    # jeepney can hold at top speed while drifting.
    MAX_CURVATURE   = 1.0 / 24.0
    SIDEWALK        = 2.2
    SIDEWALK_HEIGHT = 0.165

    getter mood = Mood::Straight
    @samples = [] of Sample
    @first = 0_i64
    @dice : Dice
    @mood_left = 120.0
    @curvature = 0.0
    @target = 0.0
    @target_left = 0.0
    @width_target = 10.5

    # Distance markers of each straight-to-windy change, for tests and tuning.
    getter changes = [] of Tuple(Float64, Mood)

    # The home stretch: a straight of fixed width the driver's yard, the
    # title's crash and the tutorial are laid out on (see Street::HOME). A
    # run starts on one, and the ride home splices another in ahead.
    HOME_WIDTH  = 10.5
    HOME_LENGTH = 560.0
    # The bend and width ease out over this much road before a spliced home.
    LEAD = 20.0
    @home_left = 0.0
    @lead_left = 0.0
    @lead_curvature = 0.0
    @lead_width = 0.0
    # Where the generated road last began, for its slow build-up in bends.
    @base = 0.0

    getter base_width : Float64 = HOME_WIDTH

    def initialize(seed : Int, @windiness = 1.0, home = false, base_width : Float64 = HOME_WIDTH)
      @base_width = base_width
      @width_target = base_width
      @dice = Dice.new(seed)
      @samples << Sample.new(0.0, 0.0, 0.0, 0.0, @base_width, 0.0)
      if home
        @home_left = HOME_LENGTH
        @base = HOME_LENGTH
      end
    end

    def home_width : Float64
      @base_width
    end

    # Replaces the road from `at - LEAD` on: it eases straight and to the
    # home width by `at`, runs a home stretch from there and then carries on
    # generating. Distances before `at - LEAD` keep their shape.
    def splice_home(at : Float64) : Nil
      keep = ((at - LEAD - first_s) / STEP).round.to_i
      raise ArgumentError.new("home splice at #{at} is behind the road (#{first_s})") if keep < 1
      grow(at)
      @samples.pop(@samples.size - keep - 1) if @samples.size > keep + 1
      last = @samples.last
      @curvature = last.curvature
      steps = (LEAD / STEP).round
      @lead_left = LEAD
      @lead_curvature = @curvature / steps
      @lead_width = (last.width - @base_width) / steps
      @home_left = HOME_LENGTH
      @base = at + HOME_LENGTH
      @changes.reject! { |(s, _)| s > last.s }
    end

    def first_s : Float64
      @first * STEP
    end

    def last_s : Float64
      (@first + @samples.size - 1) * STEP
    end

    # Extends the road at least to distance `s`.
    def grow(s : Float64) : Nil
      while last_s < s
        advance
      end
    end

    # Forgets samples before `s`.
    def trim(s : Float64) : Nil
      drop = ((s - first_s) / STEP).floor.to_i64.clamp(0_i64, (@samples.size - 2).to_i64)
      return if drop <= 0
      @samples.shift(drop.to_i)
      @first += drop
    end

    def at(s : Float64) : Sample
      grow(s + 1)
      f = ((s - first_s) / STEP).clamp(0.0, @samples.size - 1.001)
      i = f.floor.to_i
      t = f - i
      a, b = @samples[i], @samples[i + 1]
      Sample.new(s, a.x + (b.x - a.x) * t, a.z + (b.z - a.z) * t, a.heading + (b.heading - a.heading) * t,
        a.width + (b.width - a.width) * t, a.curvature + (b.curvature - a.curvature) * t)
    end

    def point(s : Float64, lateral : Float64 = 0.0, height : Float64 = 0.0) : V
      sample = at(s)
      JeepneyJam.v(sample.x + ::Math.cos(sample.heading) * lateral, height, sample.z - ::Math.sin(sample.heading) * lateral)
    end

    # Ground elevation at `(s, lateral)`: 0 on the asphalt, raised onto the
    # sidewalk slab past the curb edge so feet, bikes and stalls rest on top.
    def surface_height(s : Float64, lateral : Float64) : Float64
      d = lateral.abs - half_width(s)
      return 0.0 if d <= 0.0
      return SIDEWALK_HEIGHT if d >= 0.12
      SIDEWALK_HEIGHT * (d / 0.12)
    end

    # World point resting on the street surface (asphalt or raised sidewalk).
    def surface(s : Float64, lateral : Float64, height : Float64 = 0.0) : V
      point(s, lateral, surface_height(s, lateral) + height)
    end

    def forward(s : Float64) : V
      h = at(s).heading
      JeepneyJam.v(::Math.sin(h), 0, ::Math.cos(h))
    end

    def left(s : Float64) : V
      h = at(s).heading
      JeepneyJam.v(::Math.cos(h), 0, -::Math.sin(h))
    end

    def half_width(s : Float64) : Float64
      at(s).width / 2
    end

    # Closest distance along the road and signed lateral offset of a world point,
    # searching near a previous distance.
    def project(x : Float64, z : Float64, near : Float64) : Tuple(Float64, Float64)
      best_s, best_d = near, Float64::MAX
      start = (near - 40).clamp(first_s, last_s)
      stop = (near + 40).clamp(first_s, last_s)
      grow(stop + 1)
      s = start
      while s <= stop
        sample = at(s)
        d = (sample.x - x) ** 2 + (sample.z - z) ** 2
        if d < best_d
          best_d, best_s = d, s
        end
        s += STEP
      end
      # Refine within the best metre.
      sample = at(best_s)
      h = sample.heading
      fx, fz = ::Math.sin(h), ::Math.cos(h)
      dx, dz = x - sample.x, z - sample.z
      along = (dx * fx + dz * fz).clamp(-STEP, STEP)
      s = (best_s + along).clamp(first_s, last_s)
      sample = at(s)
      h = sample.heading
      lateral = (x - sample.x) * ::Math.cos(h) - (z - sample.z) * ::Math.sin(h)
      {s, lateral}
    end

    private def advance : Nil
      last = @samples.last
      s = last.s + STEP
      if @lead_left > 0 || @home_left > 0
        width = @base_width
        if @lead_left > 0
          @lead_left -= STEP
          @curvature = @lead_left <= 0 ? 0.0 : @curvature - @lead_curvature
          width = @lead_left <= 0 ? @base_width : last.width - @lead_width
        else
          @home_left -= STEP
          @curvature = 0.0
          finish_home if @home_left <= 0
        end
        heading = last.heading + @curvature * STEP
        mid = (last.heading + heading) / 2
        @samples << Sample.new(s, last.x + ::Math.sin(mid) * STEP, last.z + ::Math.cos(mid) * STEP, heading, width, @curvature)
        return
      end
      progress = ((s - @base) / 2500.0).clamp(0.0, 1.0)
      @mood_left -= STEP
      if @mood_left <= 0
        @mood = @mood.straight? ? Mood::Windy : Mood::Straight
        @mood_left = @mood.straight? ? @dice.range(80, 250).to_f : @dice.range(60, 160 + 60 * progress).to_f
        dw = @base_width - HOME_WIDTH
        @width_target = @mood.straight? ? @dice.range(9.0 + dw, 11.6 + dw).to_f : @dice.range(10.2 + dw, 12.0 + dw).to_f
        @target_left = 0.0
        @changes << {s, @mood}
      end
      @target_left -= STEP
      if @target_left <= 0
        if @mood.windy?
          limit = MAX_CURVATURE * (0.55 + 0.45 * progress) * @windiness
          sign = @target == 0 ? @dice.sign.to_f : (@target > 0 ? -1.0 : 1.0)
          sign = -sign if @dice.chance?(0.25)
          @target = sign * @dice.range(0.35, 1.0) * limit
          @target_left = @dice.range(14, 36).to_f
        else
          @target = @dice.range(-0.004, 0.004).to_f
          @target_left = @dice.range(30, 70).to_f
        end
      end
      # Keep the overall course heading roughly along +Z so the road never loops back.
      restore = -last.heading * (@mood.windy? ? 0.004 : 0.012)
      wanted = (@target + restore).clamp(-MAX_CURVATURE, MAX_CURVATURE)
      @curvature += (wanted - @curvature).clamp(-0.004, 0.004)
      if last.heading.abs > 1.1 && @curvature * last.heading > 0
        @curvature *= 0.5
      end
      heading = last.heading + @curvature * STEP
      width = last.width + (@width_target - last.width).clamp(-0.03, 0.03)
      mid = (last.heading + heading) / 2
      @samples << Sample.new(s, last.x + ::Math.sin(mid) * STEP, last.z + ::Math.cos(mid) * STEP, heading, width, @curvature)
    end

    # Past a home stretch the generator starts afresh on a straight.
    private def finish_home : Nil
      @mood = Mood::Straight
      @mood_left = @dice.range(60, 120).to_f
      @width_target = @base_width
      @target = 0.0
      @target_left = 0.0
      @curvature = 0.0
    end
  end
end
