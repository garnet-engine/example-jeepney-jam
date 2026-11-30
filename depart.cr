module JeepneyJam
  # Back out onto the road after the finish, the loop that joins the end of
  # a run to the start of the next. The camera tilts up off the napping
  # driver into the noon sky, and while it's up there the light turns back
  # to the street's, he climbs back into his cab and the jeepney is lined
  # up at the gate. The camera comes down across the road as it pulls out
  # of the yard, turns along the road and picks up speed, and the chase
  # camera takes over. AGAIN hands it to the player from there; TITLE drives
  # on to the crash just past the yard (Street::CRASH_S), where the title
  # freezes over the burst (TitleScreen#adopt).
  class Departure
    SKY_UP   = 1.2
    PAN_DOWN = 1.8
    # When the jeepney moves off, after the camera has come down.
    MOVE = SKY_UP + PAN_DOWN * 0.55
    # The pull-out in the yard's frame: the front axle starts inside the
    # gate heading a little right of the street, turns right along the road
    # into the lane nearest the yard and carries on down it.
    START_X   = 2.6_f32
    START_YAW = 0.35
    LEAD_IN   = 2.5
    RADIUS    = 6.5
    EASE      = 3.0
    ALONG     = 40.0
    # Turning speed, and the speed it comes up to on the road.
    CRAWL  = 5.5
    CRUISE = 18.0
    ACCEL  = 3.2

    getter time = 0.0
    # Whether the drive ends in the title's crash (or AGAIN's play).
    getter? to_title : Bool
    # Set once the run is the player's (AGAIN) or has hit the crowd (TITLE).
    getter? done = false
    # The side of the road the title's drift goes toward.
    getter drift_side = 1

    @path = [] of V
    @lengths = [0.0]
    @turned = 0.0
    @travelled = 0.0
    @v = 0.0
    @swapped = false
    @released = false
    @drift_steps = -1
    @from_eye : V
    @from_target : V
    @gate_eye : V
    @look : V

    def initialize(@run : Run, @yard : Yard, @to_title : Bool)
      stage = @run.stage
      @from_eye, @from_target = stage.shown_eye, stage.shown_target
      @gate_eye = @yard.world(JeepneyJam.v(13.5, 3.4, 21.5))
      @look = @from_target
      build_path
    end

    # The lane nearest the yard, as a yard z (the yard faces the road along +Z).
    private def lane_z : Float64
      hw = Road::HOME_WIDTH / 2
      Yard::FRONT.to_f64 + hw + Road::SIDEWALK + 0.4 - (hw - 2.2)
    end

    private def build_path : Nil
      turn = pieces(0.0)
      dz = turn.last.z
      phi = START_YAW
      start = JeepneyJam.v(START_X, 0, lane_z - dz - LEAD_IN * ::Math.cos(phi))
      local = pieces(LEAD_IN).map { |p| start + p }
      @turned = arc_length(local)
      last = local.last
      # And on down the lane.
      (1..(ALONG / 0.25).to_i).each { |i| local << last + JeepneyJam.v(i * 0.25, 0, 0) }
      @path = local.map { |p| @yard.world(p) }
      @path.each_cons(2) { |(a, b)| @lengths << @lengths.last + flat(a, b) }
    end

    # The way out from the origin: `lead` straight at START_YAW, then an
    # eased right turn round to +X, as points every 0.25 m.
    private def pieces(lead : Float64) : Array(V)
      k = 1.0 / RADIUS
      total = ::Math::PI / 2 - START_YAW
      hold = {total / k - EASE, 0.0}.max
      ease = ->(t : Float64) { t * t * (3 - 2 * t) }
      parts = [
        {lead, ->(_s : Float64) { 0.0 }},
        {EASE, ->(s : Float64) { k * ease.call(s / EASE) }},
        {hold, ->(_s : Float64) { k }},
        {EASE, ->(s : Float64) { k * (1 - ease.call(s / EASE)) }},
      ]
      # Heading measured from +Z toward +X, as the road's is.
      phi = START_YAW
      x, z = 0.0, 0.0
      points = [JeepneyJam.v(0, 0, 0)]
      step = 0.05
      parts.each do |(length, curve)|
        n = {(length / step).ceil.to_i, 1}.max
        ds = length / n
        n.times do |i|
          phi += curve.call((i + 0.5) * ds) * ds
          x += ::Math.sin(phi) * ds
          z += ::Math.cos(phi) * ds
          points << JeepneyJam.v(x, 0, z) if i % 5 == 4
        end
      end
      points
    end

    private def flat(a : V, b : V) : Float64
      ::Math.sqrt(((b.x - a.x) ** 2 + (b.z - a.z) ** 2).to_f64)
    end

    private def arc_length(points : Array(V)) : Float64
      total = 0.0
      points.each_cons(2) { |(a, b)| total += flat(a, b) }
      total
    end

    private def point_at(distance : Float64) : V
      if distance <= 0
        dir = @path[1] - @path[0]
        dir = JeepneyJam.v(dir.x, 0, dir.z).normalized
        return @path[0] + dir * distance.to_f32
      end
      i = (@lengths.bsearch_index { |l| l >= distance } || @lengths.size - 1).clamp(1, @lengths.size - 1)
      a, b = @path[i - 1], @path[i]
      span = {@lengths[i] - @lengths[i - 1], 1e-6}.max
      a + (b - a) * ((distance - @lengths[i - 1]) / span).clamp(0.0, 1.0).to_f32
    end

    # Front axle and heading, the rear axle trailing on the same path.
    private def sample(distance : Float64) : Tuple(V, Float64)
      front = point_at(distance)
      rear = point_at(distance - Outro::WHEELBASE)
      {front, ::Math.atan2((front.x - rear.x).to_f64, (front.z - rear.z).to_f64)}
    end

    # Body centre and heading every `step` metres along the way out, for
    # checking it keeps clear of the yard.
    def poses(step = 0.25) : Array(Tuple(V, Float64))
      result = [] of Tuple(V, Float64)
      d = 0.0
      while d <= @turned + 4
        front, heading = sample(d)
        result << {front - JeepneyJam.v(::Math.sin(heading), 0, ::Math.cos(heading)) * Drive::TO_CENTER.to_f32, heading}
        d += step
      end
      result
    end

    # The inputs for the next fixed step. While the path lasts the jeepney
    # is posed along it; then it drives itself (the autopilot), drifting into
    # the crowd at the crash spot when bound for the title.
    def step(dt : Float64) : Tuple(Float64, Float64)
      # Parked as he left it until the swap.
      return {0.0, 0.0} unless @swapped
      unless @released
        if @time >= MOVE
          wanted = @travelled < @turned ? CRAWL : CRUISE
          rate = wanted < @v ? 4.0 : ACCEL
          @v += (wanted - @v).clamp(-rate * dt, rate * dt)
          @travelled += @v * dt
        end
        if @travelled >= @lengths.last
          @released = true
          @run.pose = nil
          @run.throttle = 1.0
          @run.town.manoeuvring = false unless @to_title
          @run.town.keep_off = nil
          @done = true unless @to_title
        else
          front, heading = sample(@travelled)
          @run.pose = {front.x.to_f64, front.z.to_f64, heading, @v}
          @run.throttle = 0.45 + 0.55 * @v / CRUISE
          return {0.0, 0.0}
        end
      end
      steer, swing = @run.autopilot
      if @drift_steps < 0 && TitleScreen.drift?(@run)
        @drift_steps = 0
      end
      if @drift_steps >= 0
        @drift_steps += 1
        @done = true if TitleScreen.impact?(@run, @drift_steps)
        return {steer, -@drift_side.to_f}
      end
      {steer, swing}
    end

    def update(dt : Float64) : Nil
      @time += dt
      @yard.update(dt)
      direct(dt)
    end

    # Up into the sky, the swap at the top, down across the road to watch
    # him pull out, then the chase camera.
    private def direct(dt : Float64) : Nil
      stage = @run.stage
      high = @from_eye + JeepneyJam.v(0, 6, 0)
      sky = high + JeepneyJam.v(0, 24, 0) + (@from_target - @from_eye) * 0.6_f32
      if @time < SKY_UP
        k = Comic.smooth(@time / SKY_UP).to_f32
        rise = Comic.smooth((@time - SKY_UP * 0.3) / (SKY_UP * 0.7)).to_f32
        stage.direct(@from_eye + (high - @from_eye) * rise, @from_target + (sky - @from_target) * k, 1.02_f32 + 0.03_f32 * k, 1.0)
        # The noon glare goes as we look away from it.
        stage.light(Stage::Mood::Noon, Stage::Mood::Street, Comic.smooth((@time - SKY_UP * 0.3) / (SKY_UP * 0.7)))
        return
      end
      swap unless @swapped
      center = @run.drive.center + JeepneyJam.v(0, 1.2, 0)
      rate = (1 - ::Math.exp(-dt * 4.0)).to_f32
      @look = @look + (center - @look) * rate
      if @time < SKY_UP + PAN_DOWN
        k = Comic.smooth((@time - SKY_UP) / PAN_DOWN).to_f32
        aim = Comic.smooth((@time - SKY_UP) / (PAN_DOWN * 0.75)).to_f32
        @look = center
        stage.direct(high + (@gate_eye - high) * k, sky + (center - sky) * aim, 1.05_f32, 1.0)
        return
      end
      # Once he's out on the road, the chase camera takes over.
      gone = @travelled - @turned
      weight = 1.0 - Comic.smooth(gone / 22.0)
      if weight <= 0.001
        stage.release_direction
      else
        stage.direct(@gate_eye, @look, 1.05_f32, weight)
      end
    end

    # At the top of the sky shot: the light is the street's again, the sun
    # goes, he's back behind the wheel and the jeepney waits at the gate.
    private def swap : Nil
      @swapped = true
      stage = @run.stage
      stage.light(Stage::Mood::Noon, Stage::Mood::Street, 1.0)
      stage.sun_disc = nil
      @yard.wake
      @run.show_driver
      @run.clear_yard
      @run.keep_gate_clear
      @run.town.manoeuvring = true
      @drift_side = TitleScreen.stage_crash(@run) if @to_title
      front, heading = sample(0.0)
      @run.pose = {front.x.to_f64, front.z.to_f64, heading, 0.0}
      @run.throttle = 0.45
    end
  end
end
