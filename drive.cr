module JeepneyJam
  # The jeepney's arcade handling. The front axle tracks the road; swinging
  # pivots the body about it so the open rear sweeps sideways. For the first
  # FLICK seconds of a swing the travel direction stays put; after that the
  # held slip bends the travel direction into a drift turn.
  class Drive
    TOP_SPEED   =   20.0
    DRIFT_SPEED =   17.0
    MIN_SPEED   =   11.0
    STEER_RATE  =    1.9
    DRIFT_RATE  =    2.3
    MAX_SLIP    =   0.72
    FLICK       =   0.35
    LENGTH      =    7.0
    WIDTH       =    2.1
    # Front axle to the body centre and to the open rear step.
    TO_CENTER = 2.7
    TO_REAR   = 6.1
    # How far past the curb the body may reach before it hits the frontage.
    CURB_LIMIT = 1.45
    # Steering past this much is fully manual; below it the centring assist
    # fades in.
    ASSIST_RANGE = 0.25

    enum Event
      Scrape
      DriftStart
    end

    getter x : Float64, z : Float64
    getter travel : Float64
    getter slip = 0.0
    getter slip_rate = 0.0
    getter speed = TOP_SPEED
    getter swing_time = 0.0
    getter roll = 0.0
    getter s = 0.0
    getter lateral = 0.0
    getter events = [] of Event
    getter scrape_side = 0.0
    property steer = 0.0
    # Whether the jeepney follows the road's bends and eases back to its
    # centre line by itself (every difficulty but NoAssist).
    property assist = true
    # -1 swings the rear left, +1 right.
    property swing = 0.0
    @turn_rate = 0.0
    @drifting = false

    def initialize(road : Road, @s = 12.0)
      @lateral = -1.8
      p = road.point(@s, @lateral)
      @x, @z = p.x.to_f64, p.z.to_f64
      @travel = road.at(@s).heading
    end

    def heading : Float64
      @travel + @slip
    end

    def swinging? : Bool
      @swing.abs > 0.2
    end

    def drifting? : Bool
      @drifting
    end

    def forward : V
      JeepneyJam.v(::Math.sin(heading), 0, ::Math.cos(heading))
    end

    def left : V
      JeepneyJam.v(::Math.cos(heading), 0, -::Math.sin(heading))
    end

    def front : V
      JeepneyJam.v(@x, 0, @z)
    end

    def center : V
      front - forward * TO_CENTER.to_f32
    end

    # The open rear entrance where passengers dive in and out.
    def rear : V
      front - forward * TO_REAR.to_f32
    end

    # World velocity of the rear step, including the swing.
    def rear_velocity : V
      along = JeepneyJam.v(::Math.sin(@travel), 0, ::Math.cos(@travel)) * @speed.to_f32
      along + left * (@slip_rate * TO_REAR).to_f32 * -1_f32 + left * (@turn_rate * TO_REAR).to_f32 * -1_f32
    end

    def velocity : V
      JeepneyJam.v(::Math.sin(@travel), 0, ::Math.cos(@travel)) * @speed.to_f32
    end

    def step(dt : Float64, road : Road) : Nil
      @events.clear
      if swinging?
        @swing_time += dt
      else
        @swing_time = 0.0
      end
      # Rear left means the nose swings right, which lowers the heading.
      target = @swing.clamp(-1.0, 1.0) * MAX_SLIP + @steer * 0.07
      engaging = swinging?
      stiffness = engaging ? 210.0 : 120.0
      damping = 2 * ::Math.sqrt(stiffness) * (engaging ? 0.85 : 0.42)
      accel = stiffness * (target - @slip) - damping * @slip_rate
      @slip_rate += accel * dt
      @slip += @slip_rate * dt

      # The jeepney follows the road's bends by itself, and with no steering
      # or swing it eases back to the middle of the road: a guide line that
      # always carries it the right way, which traffic keeps clear. Steering
      # moves it off that line to dodge and to line up swings.
      sample = road.at(@s)
      turn = -@steer.clamp(-1.0, 1.0) * STEER_RATE + (@assist ? sample.curvature * @speed : 0.0)
      assist = swinging? || !@assist ? 0.0 : (1 - @steer.abs / ASSIST_RANGE).clamp(0.0, 1.0)
      wanted = sample.heading + (-@lateral * 0.1).clamp(-0.16, 0.16)
      turn += (wanted - @travel) * 3.2 * assist
      drift = swinging? && @swing_time > FLICK
      if drift && !@drifting
        @events << Event::DriftStart
      end
      @drifting = drift
      turn += @slip * DRIFT_RATE if drift
      @turn_rate = turn
      @travel += turn * dt

      wanted = drift ? DRIFT_SPEED : TOP_SPEED
      rate = @speed < wanted ? 7.0 : 3.0
      @speed += (wanted - @speed).clamp(-rate * dt, rate * dt)
      @x += ::Math.sin(@travel) * @speed * dt
      @z += ::Math.cos(@travel) * @speed * dt
      @roll += ((turn * @speed * 0.012).clamp(-0.26, 0.26) - @roll) * (1 - ::Math.exp(-dt * 6))

      @s, @lateral = road.project(@x, @z, @s)
      keep_on_road(road)
    end

    # Everything the handling carries from one step to the next, for the
    # tutorial's rewinds.
    record State, x : Float64, z : Float64, travel : Float64, slip : Float64, slip_rate : Float64,
      speed : Float64, swing_time : Float64, roll : Float64, s : Float64, lateral : Float64,
      steer : Float64, swing : Float64, turn_rate : Float64, drifting : Bool

    def state : State
      State.new(@x, @z, @travel, @slip, @slip_rate, @speed, @swing_time, @roll, @s, @lateral, @steer, @swing, @turn_rate, @drifting)
    end

    def restore(st : State) : Nil
      @x, @z, @travel, @slip, @slip_rate, @speed = st.x, st.z, st.travel, st.slip, st.slip_rate, st.speed
      @swing_time, @roll, @s, @lateral, @steer, @swing = st.swing_time, st.roll, st.s, st.lateral, st.steer, st.swing
      @turn_rate, @drifting = st.turn_rate, st.drifting
      @events.clear
    end

    # Puts the front axle at (x, z) heading along `heading` at `speed`, with
    # the body straight behind it: cutscenes drive the jeepney along their
    # own paths, off the road too.
    def place(x : Float64, z : Float64, heading : Float64, speed : Float64, road : Road) : Nil
      @events.clear
      @x, @z = x, z
      @travel = heading
      @speed = speed
      @slip += (0.0 - @slip) * 0.2
      @slip_rate = 0.0
      @swing = 0.0
      @steer = 0.0
      @drifting = false
      @roll *= 0.9
      @s, @lateral = road.project(@x, @z, @s)
    end

    # Walls stand at the back of each sidewalk. Any corner past them pushes the
    # jeepney back, turns it along the road and scrubs some speed.
    private def keep_on_road(road : Road) : Nil
      @scrape_side = 0.0
      limit = road.half_width(@s) + CURB_LIMIT
      f, l = forward, left
      corners = {front + l * (WIDTH / 2).to_f32, front - l * (WIDTH / 2).to_f32,
                 rear + l * (WIDTH / 2).to_f32, rear - l * (WIDTH / 2).to_f32}
      worst = 0.0
      corners.each do |corner|
        _, lateral = road.project(corner.x.to_f64, corner.z.to_f64, @s)
        over = lateral.abs - limit
        if over > worst.abs
          worst = lateral >= 0 ? over : -over
        end
      end
      _ = f
      if worst != 0.0
        side = worst > 0 ? 1.0 : -1.0
        normal = road.left(@s) * side.to_f32
        @x -= normal.x * (worst.abs + 0.05)
        @z -= normal.z * (worst.abs + 0.05)
        road_heading = road.at(@s).heading
        @travel += (road_heading - @travel) * 0.55
        @slip_rate += -side * 2.5
        @speed = {@speed * 0.82, MIN_SPEED}.max
        @scrape_side = side
        @events << Event::Scrape
        @s, @lateral = road.project(@x, @z, @s)
      end
      # Never let the travel direction swing too far from the road.
      road_heading = road.at(@s).heading
      offset = @travel - road_heading
      @travel = road_heading + offset.clamp(-1.15, 1.15)
    end
  end
end
