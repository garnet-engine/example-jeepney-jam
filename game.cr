require "./kit"
require "./road"
require "./drive"
require "./parts"
require "./jeepney_model"
require "./street"
require "./stage"
require "./designs"
require "./actors"
require "./people"
require "./ledger"
require "./fares"
require "./dial"
require "./town"
require "./planner"
require "./replies"
require "./mayhem"
require "./vehicles"
require "./vendors"
require "./location_models"
require "./hud"
require "./signs"
require "./sounds"
require "./screens"

module JeepneyJam
  # One run down the endless street, from the first fare to the goal (Ledger::GOAL).
  class Run
    STEP   = 1.0 / 60
    PROFILE = !ENV["JEEPNEY_PROFILE"]?.nil?
    AHEAD  = 320.0
    BEHIND = 60.0

    getter world = Garnet::World.new
    getter stage : Stage
    getter physics : P::World
    getter road : Road
    getter drive : Drive
    getter street : Street
    getter segments = {} of Int64 => Segment
    getter clock = 0.0
    getter ledger = Ledger.new
    getter town : Town
    getter difficulty : Difficulty
    getter location : Location
    # The HUD this run reports to; the title's run hands over to the app's.
    property hud : HUD
    getter events = [] of Happening
    property slowmo_enabled = true
    # Cinematic time: the title's freeze easing back to speed and the
    # tutorial's pauses. Below FROZEN the world holds still.
    property time_scale = 1.0
    FROZEN = 0.01
    # A pose for the front axle (x, z, heading, speed) that replaces the
    # handling for one step: cutscenes drive the jeepney off the road.
    property pose : Tuple(Float64, Float64, Float64, Float64)? = nil
    # Engine loudness, eased down as the jeepney parks.
    property throttle = 1.0
    @sound : Soundboard? = nil
    @engine_loop : Int32? = nil
    @skid_loop : Int32? = nil
    @crowd_loop : Int32? = nil
    @barker = 6.0
    @jeep : Garnet::Entity
    getter shell : Garnet::Entity
    @cabin_camera : Garnet::Entity
    @cabin_details : Garnet::Entity
    @cabin_light : Garnet::Entity
    @headlight_l : Garnet::Entity
    @headlight_r : Garnet::Entity
    @headlight_power = -1_f32
    @cabin_details_loaded = false
    @cabin_atlas_id = 0_u64
    @wheels = [] of Garnet::Entity
    @wheel_spin = 0_f32
    @jeep_body : P::Body
    @ground : P::Body
    @ground_center = V.new
    @bounce = 0_f32
    getter driver : Actor
    @bounce_rate = 0_f32

    # A run starts on the home stretch (see Street::HOME_SEED), its front
    # axle `start` metres along it: the title stages its crash from a little
    # before Street::CRASH_S, and fresh runs start just past it.
    def initialize(@seed : Int32, @difficulty : Difficulty, @hud : HUD, signs : SignAtlas? = nil,
                   start : Float64 = Street::CRASH_S, @location : Location = Location::Barangay,
                   time_hour : Float64? = nil)
      @stage = Stage.new(@world)
      @stage.apply_time_lighting(time_hour) if time_hour
      @physics = P::World.new(STEP.to_f32)
      @road = Road.new(@seed, windiness: @location.windiness, home: true, base_width: @location.road_width)
      @street = Street.new(@road, @world, @stage.root, @physics, @seed, signs, location: @location)
      @street.add_home(0.0)
      @drive = Drive.new(@road, start)
      @ground = @physics.box(:fixed, JeepneyJam.v(400, 1, 400), at: JeepneyJam.v(0, -1, 0), category: Layers::GROUND, mask: Layers::ALL)
      @jeep = @world.create(@stage.root)
      @shell = @world.create(@jeep)
      shell_draws = JeepneyModel.body.draws
      if signs
        b = MeshBuilder.new
        route = SignAtlas::ROUTES[@seed.abs % SignAtlas::ROUTES.size]
        signs.quad(b, route, JeepneyJam.v(0, JeepneyModel::BODY_TOP + 0.36, 1.615), JeepneyJam.v(-1, 0, 0), UP, JeepneyJam.v(0, 0, 1), 1.6_f32, 0.26_f32)
        nick = SignAtlas::NAMES[@seed.abs % SignAtlas::NAMES.size]
        signs.quad(b, nick, JeepneyJam.v(0, 2.3, -3.47), JeepneyJam.v(1, 0, 0), UP, JeepneyJam.v(0, 0, -1), 1.1_f32, 0.2_f32)
        shell_draws += [G::Draw3D.new(b.build, material: signs.material)]
      end
      @shell << S::Drawables3D.new(shell_draws)
      @cabin_camera = @world.create(@shell)
      @cabin_details = @world.create(@shell)
      @cabin_details << S::Visibility.new(false)
      @cabin_light = @world.create(@shell)
      @cabin_light << S::Visibility.new(false)
      @cabin_light << S::Light3D.new(G::Light3D.point(JeepneyJam.v(0, 2.22, -2.0), 5.5_f32, JeepneyJam.rgb(0xfff4df), 0.55_f32))
      @headlight_l = @world.create(@shell)
      @headlight_r = @world.create(@shell)
      sync_headlights
      look = @driver_look = People.special(Role::Driver, Dice.new(@seed))
      @driver = Actor.new(People.blueprint(look), Kind::Person, @world, @shell, @physics,
        JeepneyJam.v(0.42, 1.24 - 0.86 * look.height, 0.95), 0_f32, solid: false)
      wheel = JeepneyModel.wheel.draws
      JeepneyModel.wheel_positions.each do |position|
        e = @world.create(@jeep)
        e << S::Transform3D.new(position: position)
        child = @world.create(e)
        child << S::Drawables3D.new(wheel)
        @wheels << child
      end
      parts = JeepneyModel.body.colliders
      @jeep_body = @physics.compound(:kinematic, parts, at: @drive.center, category: Layers::JEEPNEY, mask: Layers::ALL)
      @physics.kinematic_contacts(@jeep_body)
      @drive.assist = @difficulty.assist?
      @ledger.fare_scale = @location.fare_scale
      @town = Town.new(@world, @stage.root, @physics, @road, @drive, @shell, @jeep_body, @ledger, @seed, @difficulty, location: @location)
      @town.segments = @segments
      @town.replan(0.0, Street::HOME_SEED)
      origin, yaw = yard_pose(0.0)
      from, to = Street.home_cleared(@location)
      @yard = Yard.new(@world, @stage.root, @physics, origin, yaw, @driver_look, embedded: true, street: @street,
        left: (from - Street::YARD_S + 0.3).to_f32, right: (to - Street::YARD_S - 0.3).to_f32, staged: true, location: @location)
      stream
      place_jeepney(0.0)
      @stage.follow(@drive, @road, STEP, snap: true)
    end

    # Scales the jeepney's twin forward headlight pools with twilight/night glow.
    def sync_headlights : Nil
      g = @stage.night_glow
      return if (g - @headlight_power).abs < 0.04_f32
      @headlight_power = g
      if g > 0.08_f32
        power = 2.4_f32 * g
        aim = JeepneyJam.v(0.0, -0.22, 1.0).normalized
        @headlight_l << S::Visibility.new(true)
        @headlight_r << S::Visibility.new(true)
        @headlight_l << S::Light3D.new(G::Light3D.spot(JeepneyJam.v(-0.75, 1.15, 2.95), aim, 28.0_f32, inner: 0.25_f32, outer: 0.62_f32, color: JeepneyJam.rgb(0xfff0c2), intensity: power))
        @headlight_r << S::Light3D.new(G::Light3D.spot(JeepneyJam.v(0.75, 1.15, 2.95), aim, 28.0_f32, inner: 0.25_f32, outer: 0.62_f32, color: JeepneyJam.rgb(0xfff0c2), intensity: power))
      else
        @headlight_l << S::Visibility.new(false)
        @headlight_r << S::Visibility.new(false)
      end
    end

    def apply_time_lighting(hour : Float64, noon_blend : Float64 = 0.0) : Nil
      @stage.apply_time_lighting(hour, noon_blend)
      sync_headlights
    end

    def close : Nil
      if sound = @sound
        {@engine_loop, @skid_loop, @crowd_loop}.each { |h| h.try { |handle| sound.stop_loop(handle) } }
      end
      @physics.close
    end

    def sound=(sound : Soundboard) : Nil
      @sound = sound
      @engine_loop = sound.start_loop(:engine, 0.45)
      @skid_loop = sound.start_loop(:skid, 0.0)
      @crowd_loop = sound.start_loop(:crowd, 0.35)
    end

    # Switches difficulty mid-run, when the title's run becomes the player's.
    # Oncoming traffic already on a road that no longer has any drives on
    # out of sight.
    def difficulty=(difficulty : Difficulty) : Nil
      @difficulty = difficulty
      @drive.assist = difficulty.assist?
      @town.difficulty = difficulty
    end

    # Where the driver's head is, for his speech bubble.
    def driver_head : V
      local = @driver.position + JeepneyJam.v(0, 1.55, 0)
      @drive.center + JeepneyJam.yaw(@drive.heading).rotate(local)
    end

    # Renders another perspective of this live run from inside the driving
    # jeepney's cabin (`eye` and `target` in `@shell`'s local frame).
    def cabin_frame(eye : V, target : V, fov : Float32, width : Int32, height : Int32, rows : Float32,
                    atlas : SignAtlas? = nil) : G::Frame3D
      atlas_id = atlas ? atlas.object_id : 0_u64
      if !@cabin_details_loaded || @cabin_atlas_id != atlas_id
        draws = Cabin.details.dup
        atlas.try { |a| draws.concat(Cabin.signs(a)) }
        @cabin_details << S::Drawables3D.adopt(draws)
        @cabin_details_loaded = true
        @cabin_atlas_id = atlas_id
      end
      @cabin_camera << S::Camera3D.perspective(fov, 0.04_f32, 180_f32)
      @cabin_camera << S::Transform3D.new(Mat.look_at(eye, target).inverse_affine_3d?.not_nil!)
      @cabin_details << S::Visibility.new(true)
      @cabin_light << S::Visibility.new(true)
      begin
        @stage.frame_from(@cabin_camera, width, height, rows, shadows: false)
      ensure
        @cabin_details << S::Visibility.new(false)
        @cabin_light << S::Visibility.new(false)
      end
    end

    # The middle of `person`'s face in `@shell`'s local frame, whether they
    # are still leaping outside the rear door or climbing/seated inside.
    def local_head(person : Person) : V?
      return nil if person.actor.released? || person.actor.root.dead?
      shell_inv = @stage.world_transform(@shell).inverse_affine_3d? || return nil
      actor_world = @stage.world_transform(person.actor.root)
      head_frame = shell_inv * actor_world * person.blueprint.frames(person.actor.pose)[People::HEAD]
      x, y, z, _ = head_frame.transform(0_f32, 0.08_f32, 0_f32)
      JeepneyJam.v(x, y, z)
    end

    # The driver climbs out: his seat stands empty from now on.
    def hide_driver : Nil
      @driver.release(@physics)
    end

    # And climbs back in for another run.
    def show_driver : Nil
      @driver.release(@physics)
      @driver = seat_driver
    end

    private def seat_driver : Actor
      look = @driver_look
      Actor.new(People.blueprint(look), Kind::Person, @world, @shell, @physics,
        JeepneyJam.v(0.42, 1.24 - 0.86 * look.height, 0.95), 0_f32, solid: false)
    end

    # The driver's yard, on the latest home stretch. Built a little at a
    # time (Yard#build) whenever there's time to spare.
    getter yard : Yard
    # Where the latest home stretch starts along the road.
    getter home_s = 0.0

    # The yard's origin and heading on the home stretch starting at `home`.
    def yard_pose(home : Float64) : Tuple(V, Float32)
      s = home + Street::YARD_S
      lateral = Street::YARD_SIDE * (@road.home_width / 2 + Road::SIDEWALK + 0.4 + Yard::FRONT)
      {@road.point(s, lateral), (@road.at(s).heading - ::Math::PI / 2).to_f32}
    end

    # Lays a new home stretch into the road from `home` (a segment boundary
    # ahead, past the road it changes). The street already built from a
    # little before it stays up, out of date, until `open_home`.
    def splice_home(home : Float64) : Nil
      @road.splice_home(home)
      @street.add_home(home)
      @home_s = home
    end

    # Lets the out-of-date street go: it streams back in as the home
    # stretch's baked segments, the town there is peopled afresh and the
    # yard moves in. Call it while the camera is looking the other way.
    def open_home : Nil
      first = ((@home_s - Road::LEAD) / Segment::LENGTH).floor.to_i64
      @segments.reject! do |index, segment|
        stale = index >= first
        if stale
          @street.release(segment)
          @populated.delete(index)
        end
        stale
      end
      @town.replan(first * Segment::LENGTH, Street::HOME_SEED)
      @town.clear_oncoming(@drive.s + 12)
      clear_yard
      keep_gate_clear
      origin, yaw = yard_pose(@home_s)
      @yard.relocate(origin, yaw)
      stream
    end

    # Walkers keep off the pavement in front of the yard while the jeepney
    # crosses it, in or out.
    def keep_gate_clear : Nil
      yard_s = @home_s + Street::YARD_S
      @town.keep_off = {yard_s - Street::YARD_LOT - 2, yard_s + Street::YARD_LOT + 6}
      @town.keep_off_side = Street::YARD_SIDE
    end

    # Sends anyone standing in the yard or at its gate on their way.
    def clear_yard : Nil
      yard_s = @home_s + Street::YARD_S
      @town.clear_lot(yard_s - Street::YARD_LOT - 4, yard_s + Street::YARD_LOT + 12, Street::YARD_SIDE)
    end

    getter seed : Int32
    getter driver_look : Look

    def honk : Nil
      @sound.try(&.play(@clock % 7 < 1 ? :horn_jeep_tune : :horn_jeep, 0.9))
      @town.on_honk
      @events << Happening.new(:jeep_honk, @drive.center + @drive.forward * 4_f32)
    end

    # Pan and gain for a world position heard from the jeepney.
    private def spatial(position : V) : Tuple(Float64, Float64)
      d = position - @drive.center
      lateral = d.x * @drive.left.x + d.z * @drive.left.z
      distance = ::Math.sqrt((d.x * d.x + d.z * d.z).to_f64)
      {(1.0 / (1.0 + distance / 14.0)), (-lateral / 10.0).clamp(-0.9, 0.9)}
    end

    private def sfx(name : Symbol, position : V, gain = 1.0) : Nil
      return unless sound = @sound
      g, pan = spatial(position)
      sound.play(name, gain * g, pan)
    end

    private def audio : Nil
      return unless sound = @sound
      ratio = @drive.speed / Drive::TOP_SPEED
      level = @throttle * {@time_scale * 1.5, 1.0}.min
      @engine_loop.try { |h| sound.adjust(h, (0.4 + ratio * 0.15) * level, (0.85 + ratio * 0.25 + @drive.slip.abs * 0.15) * (0.6 + 0.4 * level)) }
      squeal = @drive.drifting? ? 0.55 : (@drive.slip.abs > 0.35 ? 0.3 : 0.0)
      @skid_loop.try { |h| sound.adjust(h, squeal, 0.9 + @drive.slip.abs * 0.3) }
      progress = (@ledger.pesos / Ledger::GOAL.to_f).clamp(0.0, 1.0)
      sound.music_tempo(1.0 + {progress - 0.6, 0.0}.max * 0.5) unless @ledger.finished?
      @barker -= STEP
      if @barker <= 0 && @pose.nil?
        @barker = 9.0 + (@clock % 5)
        sound.play(:barker, 0.55) unless @town.full?
      end
    end

    # A simple driver for smoke tests and the attract mode: follows the road,
    # lines the rear up with hailers, and works the dial at drop-offs.
    # How far sideways the rear step and the rear corner reach from the front
    # axle at full swing.
    REAR_REACH   = Drive::TO_REAR * ::Math.sin(Drive::MAX_SLIP)
    CORNER_REACH = REAR_REACH + Drive::WIDTH / 2 * ::Math.cos(Drive::MAX_SLIP)

    # A demo driver for captures and benchmarks. It drives near the middle so a
    # full swing sweeps the rear across to the curb rather than onto the
    # pavement, and picks its line through gaps in the traffic.
    # JEEPNEY_HANDS_OFF=1 makes the autopilot leave the controls alone, to
    # check that a jeepney nobody steers never hits anything.
    HANDS_OFF = !ENV["JEEPNEY_HANDS_OFF"]?.nil?

    def autopilot : Tuple(Float64, Float64)
      return {0.0, 0.0} if HANDS_OFF
      target = 0.0
      swing = 0.0
      rear_s = @drive.s - Drive::TO_REAR
      hw = @road.half_width(@drive.s)
      if dial = @town.dial
        side = @town.dial_side
        swing = dial.result.perfect? && dial.elapsed > 0.15 ? 0.0 : -side.to_f
        return {steer_to(side * (hw + 0.1 - CORNER_REACH)), swing}
      end
      busy = false
      if hailer = @town.people.find { |p| p.state == :hail && p.s > rear_s - 2 && p.s < @drive.s + 30 && p.fare }
        side = hailer.lateral > 0 ? 1.0 : -1.0
        # Sweep the rear step past at the middle of the dive band.
        target = hailer.lateral - side * ((Town::DIVE_NEAR + Town::DIVE_FAR) / 2 + REAR_REACH + @pickup_offset)
        swing = -side if (hailer.s - rear_s).abs < 7 && !@town.full?
        busy = true
      end
      @town.riders.each do |r|
        next unless door = r.fare.try(&.destination)
        if @drive.s > door.s - Town::DROP_ZONE - 6 && @drive.s < door.s
          # The rear corner just reaches the curb at full swing.
          target = door.side * (hw + 0.1 - CORNER_REACH)
          swing = -door.side.to_f if @drive.s > door.s - Town::DROP_ZONE + 4
          busy = true
        end
      end
      target = target.clamp(-hw + 1.3, hw - 1.3)
      target = dodge_traffic(target, hw) unless busy && swing != 0
      {steer_to(target), swing}
    end

    # The free line nearest `target` past the traffic the jeepney will reach
    # in the next couple of seconds.
    private def dodge_traffic(target : Float64, hw : Float64) : Float64
      spans = [] of Tuple(Float64, Float64)
      @town.traffic.each do |t|
        next unless t.actor.intact?
        ahead = t.s - @drive.s
        next unless -Drive::LENGTH < ahead < 45
        closing = @drive.speed - (t.parked ? 0.0 : t.direction * t.speed * t.hold)
        next if ahead > 0 && (closing < 0.5 || ahead / closing > 2.5)
        # Vehicles may be part-way through swerving: avoid where they are
        # and where they are heading.
        half = t.design.width / 2
        low, high = {t.lateral, t.target_lateral}.minmax
        spans << {low - half, high + half}
      end
      @town.cross_cars.each do |cc|
        next unless cc.actor.intact?
        ahead = cc.s - @drive.s
        next unless -Drive::LENGTH < ahead < 38
        half = cc.design.length / 2 + 0.8
        spans << {cc.lateral - half, cc.lateral + half}
      end
      Planner.free_point(target, hw - 1.3, spans, Drive::WIDTH / 2 + 0.5) || target
    end

    def steer_to(lateral : Float64) : Float64
      sample = @road.at(@drive.s + 6)
      error = lateral - @drive.lateral
      heading = @drive.travel - sample.heading
      # Without the auto-steer, turn into the coming bend as well.
      bend = @drive.assist ? 0.0 : -sample.curvature * @drive.speed / Drive::STEER_RATE
      (-error * 0.3 + heading * 2.2 + bend).clamp(-1.0, 1.0)
    end

    def census : String
      "segments=#{@segments.size} characters=#{Characters.cache_report} populated=#{@populated.size} #{@town.census}"
    end

    # Steps the physics alone at `scale` times normal speed, leaving the
    # jeepney and the town as they are: the title's slow-motion flight.
    def drift_debris(scale : Float64) : Nil
      dt = STEP * scale
      @physics.seconds = dt.to_f32
      @physics.advance
      @town.after_physics(dt)
    end

    def finished? : Bool
      @ledger.finished?
    end

    # Advances one fixed tick. Slow motion while the dial is open scales the
    # simulated time; the dial itself runs in real time.
    # Big impacts freeze the action for a beat before the debris flies.
    @hitstop = 0.0
    FLICK_SCALE  = 0.7
    FLICK_SLOWMO = 0.2
    @flick_scale = 1.0

    def step(steer : Float64, swing : Float64) : Nil
      if @hitstop > 0 || @time_scale < FROZEN
        @hitstop -= STEP if @hitstop > 0
        @events.clear if @time_scale < FROZEN
        @stage.follow(@drive, @road, STEP)
        @hud.step(STEP * {@time_scale, 1.0}.min, @ledger.pesos)
        audio
        return
      end
      @events.clear
      # The start of a swing gets a brief, light slow motion that has eased
      # off again before the drift takes hold.
      flick = @drive.swinging? && @drive.swing_time < FLICK_SLOWMO
      @flick_scale += ((flick ? FLICK_SCALE : 1.0) - @flick_scale) * (1 - ::Math.exp(-STEP * (flick ? 30 : 16)))
      scale = !@slowmo_enabled ? 1.0 : @town.slowmo? ? 0.45 : @flick_scale
      scale *= @time_scale
      dt = STEP * scale
      # The debris slows with the cinematic clock (the title's freeze leaves
      # the physics stepping in slivers of time).
      @physics.seconds = (STEP * @time_scale).to_f32
      @clock += dt
      @ledger.tick(STEP)
      if pose = @pose
        @drive.place(pose[0], pose[1], pose[2], pose[3], @road)
      else
        @drive.steer = steer
        @drive.swing = swing
        @drive.step(dt, @road)
      end
      if @drive.events.includes?(Drive::Event::Scrape)
        @stage.shake(0.35_f32)
        @bounce_rate -= 1.5_f32
        @sound.try(&.play(:scrape, 0.7, @drive.scrape_side > 0 ? -0.6 : 0.6))
      end
      t0 = Time.instant
      stream
      t1 = Time.instant
      center = @drive.center
      @physics.kinematic_target(@jeep_body, center, JeepneyJam.yaw(@drive.heading))
      if (center - @ground_center).x.abs > 100 || (center - @ground_center).z.abs > 100
        @ground_center = JeepneyJam.v(center.x, 0, center.z)
        @physics.teleport(@ground, JeepneyJam.v(center.x, -1, center.z))
      end
      @town.eye = @stage.shown_eye
      @town.step(dt, @clock)
      t2 = Time.instant
      @physics.advance
      t3 = Time.instant
      @town.after_physics(dt)
      t4 = Time.instant
      if PROFILE && (t4 - t0).total_milliseconds > 4
        STDERR.puts "slow step stream=#{(t1 - t0).total_milliseconds.round(1)} town=#{(t2 - t1).total_milliseconds.round(1)} physics=#{(t3 - t2).total_milliseconds.round(1)} after=#{(t4 - t3).total_milliseconds.round(1)}"
      end
      @events.concat(@town.happenings)
      react
      audio
      place_jeepney(dt)
      @stage.follow(@drive, @road, STEP)
      @hud.step(STEP * @time_scale, @ledger.pesos)
    end

    # Starts the clock on the player's own run: the tutorial's pesos, riders
    # and slow motion are cleared away.
    @plays = 0

    def begin_play : Nil
      @keep_from = nil
      # Past the home stretch the town is the run's own, and different on
      # each lap round the loop.
      @plays += 1
      @town.reseed(@seed &* 7 &+ @plays)
      @ledger.reset
      @town.clear_riders
      @town.scripted = false
      @town.manoeuvring = false
      @town.keep_off = nil
      @town.calm
      @time_scale = 1.0
      @pose = nil
      @hud.settle(@ledger.pesos)
    end

    @replies = 0

    # The tutorial's rewinds: the jeepney shown at a recorded pose while the
    # world holds still, then its handling put back as it was.
    def scrub(x : Float64, z : Float64, heading : Float64, speed : Float64) : Nil
      @drive.place(x, z, heading, speed, @road)
      place_jeepney(0.0)
      @stage.follow(@drive, @road, STEP, snap: true)
    end

    def rewind_to(state : Drive::State) : Nil
      @drive.restore(state)
      @physics.teleport(@jeep_body, @drive.center, JeepneyJam.yaw(@drive.heading))
      place_jeepney(0.0)
      @stage.follow(@drive, @road, STEP, snap: true)
    end

    # How much further out than the middle of the dive band the autopilot
    # sweeps the rear past a hailer (the tutorial misses on purpose).
    property pickup_offset = 0.0

    # Turns gameplay happenings into stamps, panels and camera kicks.
    private def react : Nil
      @events.each do |e|
        case e.kind
        when :honk
          horn = {"horn_trike" => :horn_trike, "horn_tiny" => :horn_tiny, "bell" => :bell}[e.text]? || :horn_beep
          sfx(horn, e.position)
        when :call
          sfx(e.text == "tahoo" ? :tahoo : e.text == "bell" ? :bell : :balut, e.position, 0.8)
        when :gasp
          sfx(:gasp, e.position)
        when :oorah
          sfx(:oorah, e.position, 0.9)
        when :dive
          sfx(:dive, e.position)
          if e.value > 0 && (p = @town.last_jumping)
            @hud.board(p, p.board_side, @town.seats_taken + 1)
          end
        when :launch
          sfx(:whoosh, e.position)
        when :dial
          sfx(:tick, @drive.rear)
        when :charge
          @hud.charge(e.value.abs)
        when :crash, :smash, :bonk
          imp = @location.impact_scale
          @hitstop = {@hitstop, (e.kind == :bonk ? 0.02 : 0.045) * imp}.max
          sfx(e.kind == :crash ? :crash_metal : e.kind == :smash ? :crash_wood : :crash_plastic, e.position)
          sfx(:splat, e.position, 0.7) if e.kind == :smash
          @hud.stamp(e.text, e.position, HUD::RED, (40_f32 * (imp > 1.2 ? 1.15_f32 : 1.0_f32)))
          @stage.shake((0.5_f32 * imp).to_f32)
          @bounce_rate -= (2_f32 * imp).to_f32
        when :ouch
          sfx(:thud, e.position)
          sfx(:aray, e.position, 0.8) if @clock % 1.3 < 0.5
          @hud.stamp(e.text, e.position, HUD::YELLOW, 30_f32)
          @stage.shake(0.25_f32)
        when :impact
          @stage.shake(0.2_f32)
        when :board
          sfx(:bayad, e.position)
          @hud.stamp(e.text, e.position, HUD::GREEN, 30_f32, 1.0)
          if (p = @town.last_boarded) && @hud.boardings.none? { |b| b.person.same?(p) } && (spot = @town.seating.find { |(q, _)| q.same?(p) })
            @hud.board(p, spot[1].side, @town.seats_taken)
          end
        when :full
          sfx(:puno, e.position)
          @hud.stamp(e.text, e.position, HUD::RED, 44_f32)
        when :para
          sfx(:para, e.position)
          @hud.stamp(e.text, e.position, HUD::RED, 40_f32)
        when :splat, :miss
          sfx(e.kind == :miss ? :clang : :splat, e.position)
          sfx(:fail, e.position, 0.6) if e.kind == :miss
          @hud.stamp(e.text, e.position, HUD::CYAN, 36_f32)
        when :perfect
          @sound.try(&.play(:perfect, 0.8))
          @hud.stamp("PERFECT!", e.position, HUD::YELLOW, 48_f32, 1.3)
        when :delivered
          @hud.stamp(e.value > 0 ? "+#{@hud.lettering.peso}#{e.value}" : "LIBRE?!", e.position, e.value > 0 ? HUD::GREEN : HUD::RED, 38_f32, 1.1)
        when :reply
          mood_value, role_value = e.text.split(':').map(&.to_i)
          mood, role = Replies::Mood.new(mood_value), Role.new(role_value)
          @replies += 1
          @hud.reply(Replies.line(mood, role, @replies), e.value, mood)
          pitch = case role
                  when .husband?, .veteran?  then 0.86
                  when .wife?, .free_spirit? then 1.14
                  else                            0.9 + (@replies % 4) * 0.07
                  end
          @sound.try(&.play(Replies.voice(mood, role), 0.95, e.value > 0 ? -0.45 : 0.45, pitch))
        when :coins
          won = e.text == "win"
          @hud.coins(won, e.value, e.value // 10)
          @sound.try(&.play(won ? :kaching : :toink, 0.8))
        end
      end
    end

    # Streams street segments ahead and drops those far behind.
    @populated = Set(Int64).new

    # Street from here on is kept even once it's well behind (the tutorial
    # rewinds back to the start of a take).
    property keep_from : Float64? = nil

    private def stream : Nil
      behind = @drive.s - BEHIND
      if keep = @keep_from
        behind = {behind, keep - 30}.min
      end
      first = (behind / Segment::LENGTH).floor.to_i64
      last = ((@drive.s + AHEAD) / Segment::LENGTH).floor.to_i64
      @road.grow(@drive.s + AHEAD + Segment::LENGTH * 2)
      # Build and plan one segment ahead of populating: a segment's pickups and
      # drop-offs reach back into the one behind it, which must know about them.
      (first..last + 1).each do |index|
        next if index < 0 || @segments.has_key?(index)
        a = Time.instant
        segment = @segments[index] = @street.build(index)
        @town.plan(segment)
        STDERR.puts "segment build=#{(Time.instant - a).total_milliseconds.round(1)}" if PROFILE
      end
      (first..last).each do |index|
        next if index < 0 || @populated.includes?(index)
        @populated << index
        @town.populate(@segments[index])
      end
      @town.depopulate(behind)
      @segments.reject! do |index, segment|
        stale = index < first
        if stale
          @street.release(segment)
          @populated.delete(index)
        end
        stale
      end
      @road.trim(@drive.s - BEHIND - Segment::LENGTH * 2)
    end

    private def place_jeepney(dt : Float64) : Nil
      center = @drive.center
      @jeep << S::Transform3D.new(position: center, orientation: JeepneyJam.yaw(@drive.heading))
      # Springy suspension: bounce, body roll and a nose lift under drift.
      @bounce_rate += (-@bounce * 140 - @bounce_rate * 9) * dt.to_f32
      @bounce += @bounce_rate * dt.to_f32
      roll = Q.axis_angle(JeepneyJam.v(0, 0, 1), (-@drive.roll - @drive.slip_rate * 0.012).clamp(-0.2, 0.2).to_f32)
      pitch = Q.axis_angle(JeepneyJam.v(1, 0, 0), (@drive.slip.abs * -0.04).to_f32)
      @shell << S::Transform3D.new(position: JeepneyJam.v(0, @bounce, 0), orientation: roll * pitch)
      People.pose(:drive, @clock, @drive.steer, @driver.pose)
      @driver.apply_pose
      @wheel_spin += (@drive.speed / JeepneyModel::WHEEL_R * dt).to_f32
      @wheels.each { |w| w << S::Transform3D.new(orientation: Q.axis_angle(JeepneyJam.v(1, 0, 0), @wheel_spin)) }
    end
  end
end
