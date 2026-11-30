module JeepneyJam
  # The ride home after the last fare. The driver yells everybody out and
  # they hop out the back; meanwhile a home stretch is spliced into the road
  # ahead (Run#splice_home: the same baked street, yard and all, every
  # time), swapped in while the camera is looking back at the cab. He
  # drives on down the road, and the camera tilts up into the sky as he
  # goes; at the top it cuts to the sky over his yard, where the jeepney is
  # already parked, and comes down on him asleep in his chair while the
  # light turns to the finish's noon glare.
  class Outro
    SHOUT = "BABA NA LAHAT!"
    # The yard is on the left of the road.
    SIDE = Street::YARD_SIDE
    # How far ahead of the last fare the home stretch may start at the
    # soonest: its lead-in (Road::LEAD) has to be out of reach by OPEN.
    AHEAD = 45.0
    # When the home stretch's street goes in (the camera is looking back at
    # the cab by then).
    OPEN = 0.9

    getter time = 0.0
    getter yard : Yard? = nil
    # Cues for the app: :shout, :sky (the light turns, loops start), :done.
    getter cues = [] of Symbol
    @path = [] of V
    @lengths = [] of Float64
    @travelled = 0.0
    @speed : Float64
    @v : Float64
    @riders : Array(Person)
    @parked_at : Float64? = nil
    @follow_eye : V
    @s_yard : Float64
    @home : Float64
    @origin : V
    @yaw : Float32
    @lit = 0.0
    # The app removes :sky from `cues` once it has started the loops, so
    # whether it was sent is kept here.
    @sky_cued = false
    @final_eye = V.new
    @final_target = V.new

    def initialize(@run : Run)
      d = @run.drive
      road = @run.road
      @speed = d.speed
      @v = d.speed
      @riders = @run.town.riders.dup
      @run.town.scripted = true
      @run.town.manoeuvring = true
      @run.hud.hide_all
      @home = ((d.s + AHEAD) / Segment::LENGTH).ceil * Segment::LENGTH
      @run.splice_home(@home)
      @s_yard = @home + Street::YARD_S
      @origin, @yaw = @run.yard_pose(@home)
      @follow_eye = @run.stage.shown_eye
      build_path
    end

    # Whether the jeepney has stopped in the yard.
    def parked? : Bool
      !@parked_at.nil?
    end

    # Whether the camera has come down on him and the results can show.
    def settled? : Bool
      @time > SKY_AT + SKY_UP + PAN_DOWN
    end

    # When the camera starts up into the sky (he's driving down the road by
    # then), how long it takes, and how long it takes to come down on him.
    SKY_AT   = 4.4
    SKY_UP   = 1.3
    PAN_DOWN = 2.0
    # How long the white-out takes to come up to the cut, and to clear.
    FLARE = 0.3

    private def world(local : V) : V
      @origin + JeepneyJam.yaw(@yaw).rotate(local)
    end

    # Straight on down the road in his lane, far enough for however fast
    # he's going; smoothed and resampled evenly so the pose never steps.
    private def build_path : Nil
      road = @run.road
      d = @run.drive
      raw = [] of V
      s = d.s
      while s < d.s + 200
        raw << road.point(s, d.lateral)
        s += 0.5
      end
      @path = resample(raw, 0.25)
      @lengths = [0.0]
      @path.each_cons(2) { |(a, b)| @lengths << @lengths.last + flat(a, b) }
      # Ease the yard's final camera from FinishScreen's resting shot.
      eye, target = FinishScreen.shot(0.0)
      @final_eye, @final_target = world(eye), world(target)
    end

    private def flat(a : V, b : V) : Float64
      ::Math.sqrt(((b.x - a.x) ** 2 + (b.z - a.z) ** 2).to_f64)
    end

    # Evenly spaced points along a polyline.
    private def resample(points : Array(V), step : Float64) : Array(V)
      pts = [points.first]
      carry = 0.0
      points.each_cons(2) do |(a, b)|
        span = flat(a, b)
        next if span < 1e-6
        at = step - carry
        while at <= span
          pts << a + (b - a) * (at / span).to_f32
          at += step
        end
        carry = span - (at - step)
      end
      pts << points.last unless flat(pts.last, points.last) < 1e-3
      pts
    end

    # The path point `distance` along it, carried straight on before its start.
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

    # Front axle position and heading at `distance` along the path: the
    # rear axle trails a wheelbase behind on the same path, as a real
    # car's does, so the body turns smoothly and cuts the corner a little.
    WHEELBASE = 4.2

    private def sample(distance : Float64) : Tuple(V, Float64)
      front = point_at(distance)
      rear = point_at(distance - WHEELBASE)
      {front, ::Math.atan2((front.x - rear.x).to_f64, (front.z - rear.z).to_f64)}
    end

    # The jeepney's pose for the next fixed step: on down the road at the
    # pace he came home at (within reason) until the cut, then parked.
    def step(dt : Float64) : Nil
      if @parked_at
        center = world(Yard::PARK)
        heading = (@yaw + Yard::PARK_YAW).to_f64
        front = center + JeepneyJam.v(::Math.sin(heading), 0, ::Math.cos(heading)) * Drive::TO_CENTER.to_f32
        @run.pose = {front.x.to_f64, front.z.to_f64, heading, 0.0}
        @run.throttle = 0.0
        return
      end
      wanted = @speed.clamp(12.0, 18.0)
      @v += (wanted - @v).clamp(-6.0 * dt, 3.0 * dt)
      @travelled = {@travelled + @v * dt, @lengths.last}.min
      front, heading = sample(@travelled)
      @run.pose = {front.x.to_f64, front.z.to_f64, heading, @v}
      @run.throttle = 0.6 + 0.4 * @v / 20
    end

    def update(dt : Float64) : Nil
      @time += dt
      @cues << :shout if @time >= 0.2 && @time - dt < 0.2
      # Everybody out, one after another, while he shouts.
      if @time > 0.5
        due = ((@time - 0.5) / 0.16).to_i + 1
        while (@riders.size > 0) && (@hopped < due)
          p = @riders.shift
          @run.town.hop_out(p) if p.state == :seated || p.state == :board
          @hopped += 1
        end
      end
      open_yard if @time >= OPEN
      @yard.try(&.update(dt))
      direct(dt)
    end

    @hopped = 0

    # Swaps the home stretch's street in, then finishes putting the yard
    # up a few milliseconds a frame if it isn't already.
    private def open_yard : Nil
      unless @opened
        @opened = true
        @run.open_home
        @yard = @run.yard
        return
      end
      @yard.try { |y| y.build(3.0) unless y.built? }
    end

    @opened = false
    @swing_side : Int32? = nil

    # Keeps a road-phase camera point inside the street envelope (clear of
    # shopfront facades at half_width + 2.6 and cantilevered upper storeys).
    private def inside_street(eye : V, margin = 0.6) : V
      road = @run.road
      es, elat = road.project(eye.x.to_f64, eye.z.to_f64, @run.drive.s)
      limit = road.half_width(es) + margin
      return eye if elat.abs <= limit
      eye - road.left(es) * (elat - elat.clamp(-limit, limit)).to_f32
    end

    # The camera: round to the cab for the shout, a high follow as he turns
    # in, up into the sky once parked and down onto the chair.
    private def direct(dt : Float64) : Nil
      d = @run.drive
      stage = @run.stage
      center = d.center
      f, l = d.forward, d.left
      cab = inside_street(center + f * 8.5_f32 + l * 4.6_f32 + JeepneyJam.v(0, 2.6, 0))
      cab_target = center + f * 1.5_f32 + JeepneyJam.v(0, 1.6, 0)
      # Off to the middle-of-the-road side, so it never ends up in a
      # shopfront: right behind in the middle of the road, easing out to the
      # side as he moves over (crossing the middle on the way to the far
      # lane swings it across smoothly, not in a jump).
      inward = (-d.lateral / 1.6).clamp(-1.0, 1.0).to_f32 * 3.5_f32
      follow = inside_street(center - f * 9.5_f32 + l * inward + JeepneyJam.v(0, 6.5, 0))
      rate = (1 - ::Math.exp(-dt * 3.0)).to_f32
      @follow_eye = inside_street(@time < 2.6 ? follow : @follow_eye + (follow - @follow_eye) * rate)
      follow_target = center + JeepneyJam.v(0, 1.2, 0)
      if @time < 2.6
        # Round the side rather than through the roof rack.
        k = Comic.smooth(@time / 0.7)
        chase = stage.eye
        swing = inside_street(chase + (cab - chase) * k.to_f32 + JeepneyJam.v(0, ::Math.sin(k * ::Math::PI) * 3.5, 0), 0.6 + 0.8 * (1.0 - k))
        aim = stage.look_at + (cab_target - stage.look_at) * k.to_f32
        stage.direct(swing, aim, 1.0_f32, 1.0)
        return
      end
      if @time < 3.6
        # Round the front and along the wider (road-center) side to the follow
        # camera, pulling closer to the jeepney as it passes the side so it
        # never clips into a building wall.
        k = Comic.smooth((@time - 2.6) / 1.0)
        side = @swing_side ||= (d.lateral < -0.5 ? 1 : -1)
        from, to = cab - center, @follow_eye - center
        a0 = ::Math.atan2((from.x * l.x + from.z * l.z).to_f64, (from.x * f.x + from.z * f.z).to_f64)
        a1 = ::Math.atan2((to.x * l.x + to.z * l.z).to_f64, (to.x * f.x + to.z * f.z).to_f64)
        if side < 0
          a1 -= 2 * ::Math::PI if a1 > a0
        else
          a1 += 2 * ::Math::PI if a1 < a0
        end
        r0 = ::Math.sqrt((from.x ** 2 + from.z ** 2).to_f64)
        r1 = ::Math.sqrt((to.x ** 2 + to.z ** 2).to_f64)
        angle = a0 + (a1 - a0) * k
        rx = r0 + (r1 - r0) * k
        # Clearance from the jeepney to the street envelope on the swing side.
        limit = @run.road.half_width(d.s) + 0.6
        room = side > 0 ? (limit - d.lateral) : (limit + d.lateral)
        side_r = {room - 0.5, 3.4}.min.clamp(2.2, 3.4)
        # Flat-topped blend (0 at endpoints, ~1 across the side) into an
        # ellipse that stays close along the side while matching r0 and r1.
        w = 1.0 - (2.0 * k - 1.0) ** 4
        ry = rx + (side_r - rx) * w
        ca, sa = ::Math.cos(angle), ::Math.sin(angle)
        radius = 1.0 / ::Math.sqrt((ca / rx) ** 2 + (sa / ry) ** 2)
        height = from.y + (to.y - from.y) * k.to_f32
        eye = inside_street(center + f * (ca * radius).to_f32 + l * (sa * radius).to_f32 + JeepneyJam.v(0, height, 0))
        stage.direct(eye, cab_target + (follow_target - cab_target) * k.to_f32, 1.0_f32 + 0.05_f32 * k.to_f32, 1.0)
        return
      end
      if @time < SKY_AT
        stage.direct(@follow_eye, follow_target, 1.05_f32, 1.0)
        return
      end
      # While the camera looks up over the yard it rises over the yard's
      # front, so it comes down on him without passing through anything.
      high = @final_eye + JeepneyJam.v(0, 6, 0)
      sky = high + JeepneyJam.v(0, 24, 0) + (@final_target - @final_eye) * 0.6_f32
      if @time < SKY_AT + SKY_UP
        # Up into the sky as he drives on, still following: by the top it
        # looks up as steeply as it starts down over the yard, all sky, so
        # the cut between the two doesn't show.
        k = Comic.smooth((@time - SKY_AT) / SKY_UP).to_f32
        lifted = @follow_eye + JeepneyJam.v(0, 2.5, 0) * k
        up = lifted + JeepneyJam.v(0, 24, 0) + (follow_target - @follow_eye) * 0.6_f32
        stage.direct(lifted, follow_target + (up - follow_target) * k, 1.05_f32, 1.0)
        return
      end
      # The cut: the jeepney is home and parked.
      @parked_at ||= @time
      at = SKY_AT
      unless @sky_cued
        @sky_cued = true
        @cues << :sky
        @yard.try { |y| stage.sun_disc = FinishScreen.sun(y) }
      end
      unless @cues.includes?(:napping)
        @cues << :napping
        @run.hide_driver
        @run.clear_yard
        @yard.try { |y| y.build(Float64::MAX); y.settle_driver }
      end
      # The street's light turns to the noon glare, haze and all, as the
      # camera comes down.
      @lit = Comic.smooth((@time - at - SKY_UP) / PAN_DOWN)
      if @lit < 1 || !@cues.includes?(:lit)
        @run.apply_time_lighting(@run.stage.hour, @lit)
      end
      @cues << :lit if @lit >= 1 && !@cues.includes?(:lit)
      k = Comic.smooth((@time - at - SKY_UP) / PAN_DOWN).to_f32
      # Down from the sky, settling into the yard's resting shot: the aim
      # comes down ahead of the eye's move.
      aim = Comic.smooth((@time - at - SKY_UP) / (PAN_DOWN * 0.75)).to_f32
      eye = high + (@final_eye - high) * k
      target = sky + (@final_target - sky) * aim
      stage.direct(eye, target, 1.05_f32 + (1.02_f32 - 1.05_f32) * k, 1.0)
    end

    # The finish's slow push toward him, `t` seconds into the results.
    def hold(t : Float64) : Nil
      eye, target = FinishScreen.shot({t / 8, 1.0}.min)
      @run.stage.direct(world(eye), world(target), 1.02_f32, 1.0)
    end

    def draw(canvas, l : Lettering, w : Int32, h : Int32) : Nil
      s = {w / 1280_f32, h / 800_f32}.min
      # The camera looks into the noon sun as it cuts from the road to the
      # sky over the yard: a quick warm white-out hides the cut.
      flare = (1 - (@time - SKY_AT - SKY_UP).abs / FLARE).clamp(0.0, 1.0).to_f32
      if flare > 0
        a = Comic.smooth(flare.to_f64).to_f32 * 0.92_f32
        sheet = PathCache.get("flare-#{w}x#{h}") { VP::Path.rect(-w, -h, w * 3, h * 3) }
        canvas.fill(sheet, paint: Color.new(1_f32, 0.96_f32, 0.86_f32, a))
      end
      age = @time - 0.15
      return unless 0 < age < 2.5
      x, y, seen = @run.stage.project(@run.driver_head, w, h)
      return unless seen
      Comic.shout(canvas, l, s, SHOUT, x, y, age, w)
    end
  end
end
