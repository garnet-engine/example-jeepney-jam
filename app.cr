require "./records"
require "./screens"
require "./flow"
require "./comic"
require "./intro"
require "./tutorial"
require "./outro"
require "./depart"
require "./glare"

module JeepneyJam
  # Title, picker, intro, tutorial, run, pause, ride home and finish, shared
  # by every host. One run plays through it all (see Flow).
  class App
    alias Mode = Flow::Mode

    # A host-specific pause-menu toggle, such as iOS steering options.
    record Setting, label : Proc(String), toggle : Proc(Nil)

    # Safe-area insets in render pixels (left, top, right, bottom). Screen
    # text and menus stay inside them; the 3D view fills the whole target.
    property insets = {0_f32, 0_f32, 0_f32, 0_f32}
    # Host drawing over every screen, inside the insets: touch buttons,
    # sliders. Receives the canvas and the inset width and height.
    property overlay : Proc(G::Recorder, Int32, Int32, Nil)? = nil
    getter settings = [] of Setting

    getter flow = Flow.new
    getter run : Run? = nil
    getter hud = HUD.new
    getter records = Records.new
    getter? quit = false
    property slowmo_enabled = true
    getter title : TitleScreen
    getter finish : FinishScreen? = nil
    getter intro : Intro? = nil
    getter tutorial : Tutorial? = nil
    getter outro : Outro? = nil
    getter departure : Departure? = nil
    @menu = 0
    getter difficulty = Difficulty::OneWay
    getter location = Location::Barangay
    getter time_preset = TimePreset::Day
    getter display_hour = TimePreset::Day.hour
    getter? auto_steer = true
    @accumulator = 0.0
    @pause_menu = 0
    @new_best = false
    getter time = 0.0
    # Seconds since control began, for "LET'S GO!" (negative when none).
    getter lets_go = -1.0
    # Seconds the finish's results have been up.
    @finish_time = 0.0

    getter sound : Soundboard
    @muted = false
    @finish_loops = [] of Int32

    def initialize(@renderer : Renderer, sound = true)
      # Streamed street segments and model variants exceed the default budget;
      # evicting them would re-upload geometry every frame.
      @renderer.resident_cache_budget = 1024_i64 * 1024 * 1024
      @signs = SignAtlas.new(@renderer, @hud.lettering)
      @title = TitleScreen.new(@signs)
      @sound = Soundboard.new(sound)
      @sound.music(:title)
      @flow.tutorial_seen = @records.tutorial_seen?
    end

    def mode : Mode
      @flow.mode
    end

    def pump : Nil
      @sound.pump
    end

    def close : Nil
      @sound.close
      @run.try(&.close)
      @finish.try(&.close)
      @title.close
      @hud.close
    end

    # Whether the player is driving (hosts read tilt and pause on blur).
    def running? : Bool
      mode.running?
    end

    # A fresh run straight into play: restart, AGAIN, autoplay and benches.
    def start(difficulty : Difficulty, seed : Int32 = Random.rand(1_000_000),
              location : Location = @location, time_preset : TimePreset = @time_preset) : Run
      @title.release
      drop_run
      @difficulty = difficulty
      @location = location
      @time_preset = time_preset
      @display_hour = time_preset.hour
      run = Run.new(seed, difficulty, @hud, @signs, location: location, time_hour: @display_hour)
      run.sound = @sound
      @sound.music(:main)
      @sound.music_tempo(1.0)
      @run = run
      @flow.start(difficulty)
      @accumulator = 0.0
      @lets_go = 0.0
      run
    end

    private def drop_run : Nil
      @run.try(&.close)
      @run = nil
      @finish.try(&.close)
      @finish = nil
      @intro = @tutorial = nil
      @outro = nil
      @departure = nil
      stop_finish_loops
      @hud.close
      @hud = HUD.new
    end

    # PLAY: the title's frozen run becomes the player's, and the moment
    # eases back into motion.
    private def go : Nil
      from = @title.time_scale
      drop_run
      @hud.conceal
      run = @title.hand_over
      run.hud = @hud
      run.difficulty = @difficulty
      run.town.calm
      run.town.clear_riders
      run.town.dismiss_hailers
      run.town.scripted = true
      run.sound = @sound
      @run = run
      @flow.pick(@difficulty)
      @flow.go
      @intro = Intro.new(run, from)
      @sound.music(:main)
      @sound.music_tempo(1.0)
      @accumulator = 0.0
    end

    # The player takes over: the clock starts on a clean ledger.
    private def take_control : Nil
      return unless run = @run
      @records.mark_tutorial_seen if @tutorial || @flow.tutorial?
      @flow.control
      @tutorial = nil
      @intro = nil
      run.begin_play
      # A skip in the middle of a pause eases back up to speed.
      run.time_scale = {run.time_scale, 0.05}.max
      @hud.show
      @lets_go = 0.0
      @sound.play(:horn_jeep_tune, 0.8)
    end

    private def stop_finish_loops : Nil
      @finish_loops.each { |h| @sound.stop_loop(h) }
      @finish_loops.clear
    end

    private def toggle_difficulty(step : Int32) : Nil
      count = Difficulty.values.size
      @difficulty = Difficulty.from_value((@difficulty.value + step) % count)
    end

    def cycle_location(step : Int32) : Nil
      count = Location.values.size
      @location = Location.from_value((@location.value + step + count) % count)
      @difficulty = @location.oncoming? ? Difficulty::TwoWay : (@auto_steer ? Difficulty::OneWay : Difficulty::NoAssist)
      @title.swap_location(@location, @display_hour) if mode.title? || mode.picker?
    end

    def cycle_time_preset(step : Int32 = 1) : Nil
      count = TimePreset.values.size
      @time_preset = TimePreset.from_value((@time_preset.value + step + count) % count)
    end

    def toggle_auto_steer : Nil
      @auto_steer = !@auto_steer
      @difficulty = @location.oncoming? ? Difficulty::TwoWay : (@auto_steer ? Difficulty::OneWay : Difficulty::NoAssist)
    end

    private def step_time_lighting(dt : Float64) : Nil
      target = @time_preset.hour
      diff = ((target - @display_hour + 12.0) % 24.0) - 12.0
      if diff.abs > 0.002
        @display_hour = (@display_hour + diff * (1.0 - ::Math.exp(-dt * 4.5))) % 24.0
        @display_hour += 24.0 if @display_hour < 0
      else
        @display_hour = target
      end
      if mode.title? || mode.picker?
        @title.apply_time_lighting(@display_hour)
      elsif (r = @run) && (mode.running? || mode.intro? || mode.tutorial?)
        r.apply_time_lighting(@display_hour)
      end
    end

    def press(action : Symbol) : Nil
      if action == :mute
        @muted = !@muted
        @sound.volume(@muted ? 0.0 : 1.0, 1.0, 1.0)
        return
      end
      if action == :time_next
        cycle_time_preset(1)
        @sound.play(:pop, 0.5)
        return
      end
      if action == :toggle_assist && (mode.title? || mode.picker?)
        toggle_auto_steer
        @sound.play(:pop, 0.5)
        return
      end
      @sound.play(:pop, 0.5) if {:up, :down, :left, :right, :confirm}.includes?(action) && (mode.title? || mode.picker? || mode.paused?)
      case mode
      when .title?
        count = @title.items.size
        case action
        when :up      then @menu = (@menu + count - 1) % count
        when :down    then @menu = (@menu + 1) % count
        when :left    then cycle_location(-1)
        when :right   then cycle_location(1)
        when :confirm then choose_item(@menu)
        when :back    then @quit = true if TitleScreen.quit?
        end
      when .picker?
        case action
        when :left, :up    then toggle_difficulty(-1)
        when :right, :down then toggle_difficulty(1)
        when :confirm      then go
        when :back         then @flow.back
        end
      when .intro?
        @flow.skip if action == :back
      when .tutorial?
        case action
        when :confirm then @tutorial.try(&.next)
        when :back    then take_control
        end
      when .running?
        case action
        when :back    then @flow.pause
        when :restart then start(@difficulty)
        when :honk    then @run.try(&.honk)
        end
      when .paused?
        count = pause_items.size
        case action
        when :up   then @pause_menu = (@pause_menu + count - 1) % count
        when :down then @pause_menu = (@pause_menu + 1) % count
        when :back then @flow.resume
        when :confirm
          case @pause_menu
          when 0 then @flow.resume
          when 1 then start(@difficulty)
          when 2 then @slowmo_enabled = !@slowmo_enabled
          when count - 1 then to_title
          else @settings[@pause_menu - 3].toggle.call
          end
        end
      when .finish?
        if action == :confirm || action == :back
          if (f = @finish) && f.ready?
            leave(to_title: action == :back)
          end
        end
      end
    end

    # From the results, back out of the yard: AGAIN straight into play,
    # TITLE on to the crash just past the yard.
    private def leave(to_title : Bool) : Nil
      return unless (run = @run) && (outro = @outro)
      yard = outro.yard || return
      @departure = Departure.new(run, yard, to_title)
      @flow.leave
      @finish.try(&.close)
      @finish = nil
      stop_finish_loops
      @sound.music(to_title ? :title : :main)
      @sound.music_tempo(1.0)
    end

    # The departure is done: the player takes the wheel (AGAIN), or the
    # title freezes over the crash it drove into (TITLE).
    private def arrive(departure : Departure) : Nil
      run = @run.not_nil!
      @outro = nil
      @departure = nil
      if departure.to_title?
        @run = nil
        @title.adopt(run, departure.drift_side)
        @flow.to_title
        @menu = 0
        @hud.close
        @hud = HUD.new
      else
        @flow.again
        run.stage.release_direction
        run.begin_play
        @hud.show
        @lets_go = 0.0
        @sound.play(:horn_jeep_tune, 0.8)
      end
    end

    private def choose_item(i : Int32) : Nil
      case i
      when 0 then @flow.play
      when 1 then @flow.play(tutorial: true)
      else        @quit = true
      end
    end

    private def pause_items : Array(String)
      ["RESUME", "RESTART", "SLOW-MO: #{@slowmo_enabled ? "ON" : "OFF"}"] + @settings.map(&.label.call) + ["QUIT TO TITLE"]
    end

    # Touch selection for the menus, the picker and the tutorial, in render
    # pixels of a `width` x `height` frame. Returns true when the tap was used.
    def tap(x : Float32, y : Float32, width : Int32, height : Int32) : Bool
      left, top, right, bottom = @insets
      x -= left
      y -= top
      w = width - left - right
      h = height - top - bottom
      s = {w / 1280_f32, h / 800_f32}.min
      case mode
      when .title?
        loc_r, time_r, auto_r = TitleScreen.bar_rects(w.round.to_i, h.round.to_i, s)
        if loc_r[0] <= x <= loc_r[0] + loc_r[2] && loc_r[1] <= y <= loc_r[1] + loc_r[3]
          @sound.play(:pop, 0.5)
          cycle_location(x < loc_r[0] + loc_r[2] / 2 ? -1 : 1)
          return true
        elsif time_r[0] <= x <= time_r[0] + time_r[2] && time_r[1] <= y <= time_r[1] + time_r[3]
          @sound.play(:pop, 0.5)
          cycle_time_preset(1)
          return true
        elsif auto_r[0] <= x <= auto_r[0] + auto_r[2] && auto_r[1] <= y <= auto_r[1] + auto_r[3]
          @sound.play(:pop, 0.5)
          toggle_auto_steer
          return true
        end
        return false unless x < w * 0.62_f32
        @title.items.size.times do |i|
          baseline = TitleScreen.item_y(i, s)
          next unless baseline - 52 * s <= y <= baseline + 14 * s
          @menu = i
          @sound.play(:pop, 0.5)
          choose_item(i)
          return true
        end
      when .picker?
        Difficulty.values.each_with_index do |d, i|
          px, py, pw, ph = TitleScreen.panel(i, w.round.to_i, h.round.to_i)
          next unless px <= x <= px + pw && py - 20 * s <= y <= py + ph + 20 * s
          @sound.play(:pop, 0.5)
          @difficulty = d
          go
          return true
        end
      when .intro?, .tutorial?
        cx, cy, hw, hh = Comic.skip_button(w.round.to_i, h.round.to_i)
        if (x - cx).abs <= hw * 1.3_f32 && (y - cy).abs <= hh * 1.6_f32
          press(:back)
        elsif mode.tutorial?
          press(:confirm)
        end
        return true
      when .paused?
        return false unless (x - w / 2).abs < w * 0.35_f32
        pause_items.size.times do |i|
          baseline = h * 0.45_f32 + i * 58 * s
          next unless baseline - 44 * s <= y <= baseline + 14 * s
          @pause_menu = i
          press(:confirm)
          return true
        end
      end
      false
    end

    def to_title : Nil
      drop_run
      @flow.to_title
      @menu = 0
      @sound.music(:title)
      @sound.music_tempo(1.0)
    end

    @yard_tick = 0
    COLLECT_EVERY = 2.0
    @collect_timer = 0.0

    def update(dt : Float64, steer : Float64, swing : Float64) : Nil
      dt = App.snap(dt)
      @time += dt
      @flow.advance(dt)
      step_time_lighting(dt)
      # Street segments stream in and out constantly. Every couple of seconds,
      # drop the renderer's GPU copies of meshes and textures that are no
      # longer referenced, rather than letting them pile up to the budget.
      @collect_timer += dt
      if @collect_timer >= COLLECT_EVERY
        @collect_timer = 0.0
        @renderer.collect
      end
      case mode
      when .title?, .picker?
        @title.update(dt)
        # Once the title's crash has frozen, build the cast of passers-by a
        # person a frame, so driving never stops to build one, then the
        # driver's yard a piece a frame for the end of the run.
        if @time > 3.0 && People.warm
          @title.yard.try do |y|
            y.build(1.0) unless y.built?
            warm(y, 4)
          end
        end
      when .intro?
        run = @run.not_nil!
        intro = @intro.not_nil!
        intro.update(dt)
        auto = run
        simulate(dt) { auto.autopilot }
        if @flow.intro_done?
          if @flow.tutorial?
            @flow.after_intro
            @intro = nil
            @tutorial = Tutorial.new(run)
          else
            take_control
          end
        end
      when .tutorial?
        tutorial = @tutorial.not_nil!
        tutorial.update(dt)
        script = tutorial
        simulate(dt, tutorial) { script.inputs }
        take_control if tutorial.done?
      when .running?
        run = @run.not_nil!
        run.slowmo_enabled = @slowmo_enabled
        @lets_go += dt if @lets_go >= 0
        @lets_go = -1.0 if @lets_go > 2.0
        run.time_scale = {run.time_scale + dt * 2.5, 1.0}.min if run.time_scale < 1
        simulate(dt) { {steer, swing} }
        # A run that didn't start from the title puts its yard up a piece
        # at a time while it plays, well before it's needed.
        @yard_tick += 1
        run.yard.build(0.0) if @yard_tick % 20 == 0 && !run.yard.built?
        warm(run.yard, 1) if @yard_tick % 4 == 0
        if run.finished?
          @new_best = @records.submit(@difficulty, run.ledger.elapsed)
          @records.submit_for(run.location, run.difficulty.assist?, run.ledger.elapsed)
          @flow.finished
          @lets_go = -1.0
          @outro = Outro.new(run)
          @sound.music_tempo(1.0)
          @sound.music(:finish)
        end
      when .outro?
        run = @run.not_nil!
        outro = @outro.not_nil!
        riding = outro
        # The steps first, so the camera (in update) frames where the
        # jeepney is this frame rather than where it was last frame.
        simulate(dt) { riding.step(Run::STEP); {0.0, 0.0} }
        outro.update(dt)
        # Upload the yard's meshes a few at a time while it goes up, so the
        # first frame it's in view doesn't have to.
        outro.yard.try { |y| warm(y, 6) }
        cues
        if outro.settled?
          @flow.parked
          @finish_time = 0.0
          @finish = FinishScreen.new(run.ledger, @difficulty, @records.best(@difficulty), @new_best, run.stage, outro.yard.not_nil!)
        end
      when .leaving?
        departure = @departure.not_nil!
        leaving = departure
        simulate(dt) { leaving.step(Run::STEP) }
        departure.update(dt)
        arrive(departure) if departure.done?
      when .finish?
        @finish_time += dt
        @finish.try(&.update(dt))
        if home = @outro
          parked = home
          simulate(dt) { parked.step(Run::STEP); {0.0, 0.0} }
          home.update(dt)
          home.hold(@finish_time)
        end
      end
    end

    # Uploads up to `count` of the yard's meshes that haven't been yet, so
    # the first frame that shows it (out of sight until the ride home)
    # doesn't have to.
    private def warm(yard : Yard, count : Int32) : Nil
      meshes = yard.meshes
      stop = {yard.warmed + count, meshes.size}.min
      (yard.warmed...stop).each { |i| @renderer.prepare(meshes[i]) }
      yard.warmed = stop
    end

    # The outro's sound cues.
    private def cues : Nil
      return unless outro = @outro
      outro.cues.each do |cue|
        case cue
        when :shout then @sound.play(:baba, 1.0)
        when :sky
          @finish_loops << @sound.start_loop(:cicadas, 0.6)
          @finish_loops << @sound.start_loop(:snore, 0.7)
        end
      end
      outro.cues.reject! { |c| c == :shout || c == :sky }
    end

    # A frame's measured time, rounded to whole simulation ticks when it's
    # within a couple of milliseconds of one: host clocks read a 60 Hz frame
    # as anything from 15 to 18 ms, and stepping by the raw value runs two
    # ticks on one frame and none on the next, so everything on screen lurches
    # back and forth even at a steady frame rate.
    SNAP = 0.002

    def self.snap(dt : Float64) : Float64
      ticks = (dt / Run::STEP).round
      return dt if ticks < 1 || (dt - ticks * Run::STEP).abs > SNAP
      ticks * Run::STEP
    end

    # Steps the run in fixed ticks with the given inputs.
    private def simulate(dt : Float64, tutorial : Tutorial? = nil, &inputs : -> Tuple(Float64, Float64)) : Nil
      return unless run = @run
      @accumulator += dt
      while @accumulator >= Run::STEP
        steer, swing = inputs.call
        run.step(steer, swing)
        tutorial.try(&.observe(run.events))
        @accumulator -= Run::STEP
      end
    end

    # The 3D view's resolution as a fraction of the output's: hosts lower it
    # while the GPU can't keep up (the 2D overlays stay sharp).
    property world_scale = 1.0

    def render_drawing(width : Int32, height : Int32) : G::Drawing
      ww = {(width * @world_scale).round.to_i, 1}.max
      wh = {(height * @world_scale).round.to_i, 1}.max
      case mode
      when .title?, .picker?
        world = @renderer.render(@title.frame(ww, wh))
        compose_drawing(world, width, height) do |canvas, w, h|
          @title.draw(canvas, @hud.lettering, w, h, @menu, mode.picker?, @difficulty, @records,
            location: @location, time_preset: @time_preset, display_hour: @display_hour, auto_steer: @auto_steer)
        end
      else
        run = @run.not_nil!
        @hud.render_panels(@renderer, run, width, height)
        frame = run.stage.frame(ww, wh)
        world = @renderer.render(frame)
        glare = sun_glare(run, frame, width, height)
        compose_drawing(world, width, height) do |canvas, w, h|
          l = @hud.lettering
          if g = glare
            # Light adds: the quarter-size glare, stretched over the frame
            # with the GPU's own additive blending (a composited blend group
            # would copy the whole frame out and back for it).
            canvas.save do
              canvas.translate(-@insets[0], -@insets[1])
              quad = G::Draw.new(G::Drawing::QUAD, G::Material.new(G::TextureRegion.new(g), G::Sampler.new(G::Filter::Linear)),
                Mat.identity.scale(width.to_f32, height.to_f32, 1_f32), G::DirectBlend::Additive)
              canvas.draw(G::MeshPrimitive.new(quad))
            end
          end
          @hud.draw(canvas, run, w, h) unless mode.finish?
          case mode
          when .intro?
            intro = @intro.not_nil!
            @title.draw(canvas, l, w, h, @menu, true, @difficulty, @records, intro.leave)
            Comic.skip(canvas, l, w, h, Tutorial.skip_label, intro.leave.to_f32) if @flow.tutorial?
          when .tutorial?
            @tutorial.try(&.draw(canvas, l, w, h))
          when .outro?
            @outro.try(&.draw(canvas, l, w, h))
          when .finish?
            @finish.try(&.draw(canvas, l, w, h, @renderer))
          end
          Comic.lets_go(canvas, l, w, h, @lets_go) if @lets_go >= 0 && (mode.running? || mode.paused?)
          if mode.paused?
            canvas.save do
              left, top, _, _ = @insets
              canvas.translate(-left, -top)
              shade(canvas, width, height)
            end
            pause(canvas, w, h)
          end
        end
      end
    end

    def render(width : Int32, height : Int32) : G::Texture
      @renderer.render(render_drawing(width, height), G::RenderTarget.new(width, height), samples: 1)
    end

    # Draws the world full size, then screen text inside the insets.
    # The sun's glare when it's in shot (the finish's noon): a small
    # occlusion pass round the sun, then bloom and shafts drawn at a quarter
    # of the screen's size.
    GLARE_SCALE = 4

    # JEEPNEY_NO_GLARE leaves it out, to measure what it costs.
    GLARE = ENV["JEEPNEY_NO_GLARE"]?.nil?

    private def sun_glare(run : Run, frame : G::Frame3D, width : Int32, height : Int32) : G::Texture?
      return unless GLARE
      gw, gh = {width // GLARE_SCALE, 1}.max, {height // GLARE_SCALE, 1}.max
      mask_frame, left, top, side = run.stage.sun_mask(frame, gw, gh) || return
      mask = @renderer.render(mask_frame)
      s = {gw / 1280_f32, gh / 800_f32}.min
      time = @time
      beams = Glare.beams(@renderer, s)
      drawing = G::Drawing.record { |c| Glare.draw(c, mask, left, top, side, gw, gh, s, time, beams: beams) }
      @renderer.render(drawing, G::RenderTarget.new(gw, gh), samples: 1)
    end

    # JEEPNEY_NO_AA turns it off, to compare.
    ANTIALIAS = ENV["JEEPNEY_NO_AA"]? ? nil : G::Antialias.new

    private def compose_drawing(world : G::Texture, width : Int32, height : Int32, &block : G::Recorder, Int32, Int32 ->) : G::Drawing
      left, top, right, bottom = @insets
      w = {(width - left - right).round.to_i, 1}.max
      h = {(height - top - bottom).round.to_i, 1}.max
      G::Drawing.record do |canvas|
        # The 3D view antialiased as it's laid down (stretched to fill when
        # it renders smaller).
        if aa = ANTIALIAS
          aa.draw(canvas, world, width.to_f32, height.to_f32)
        else
          canvas.draw_image(G::TextureRegion.new(world), width.to_f32, height.to_f32)
        end
        canvas.save do
          canvas.translate(left, top)
          block.call(canvas, w, h)
          @overlay.try(&.call(canvas, w, h))
        end
      end
    end

    private def shade(canvas, w, h) : Nil
      shade = PathCache.get("shade-#{w}x#{h}") { VP::Path.build { |p| p.rect(0, 0, w, h) } }
      canvas.fill(shade, paint: Color.new(0.05_f32, 0.02_f32, 0.08_f32, 0.6_f32))
    end

    private def pause(canvas, w, h) : Nil
      s = {w / 1280_f32, h / 800_f32}.min
      l = @hud.lettering
      l.draw(canvas, "TIGIL MUNA!", w / 2_f32, h * 0.3_f32, 72 * s, HUD::YELLOW, align: :center, face: :heavy)
      l.draw(canvas, "(paused)", w / 2_f32, h * 0.3_f32 + 36 * s, 22 * s, HUD::WHITE, align: :center)
      items = pause_items
      items.each_with_index do |item, i|
        y = h * 0.45_f32 + i * 58 * s
        selected = i == @pause_menu
        l.draw(canvas, selected ? "> #{item} <" : item, w / 2_f32, y, (selected ? 42 : 34) * s, selected ? HUD::YELLOW : HUD::WHITE, align: :center)
      end
    end
  end

  # Drives the real game through its own flow and writes PNG captures: the
  # title, the picker, the intro spin, every tutorial pause, "LET'S GO!",
  # pickups, drop-offs and hits, the ride home and the finish. Benches
  # (JEEPNEY_BENCH) and JEEPNEY_DIRECT=1 start a run straight away instead.
  class Smoke
    W = 1280
    H = 800

    def initialize(@app : App, @renderer : Renderer, @dir : String)
    end

    # Runs the block with pooled frame targets where the renderer pools
    # them (OpenGL and Metal). Vulkan renders into retained images, so
    # there the block runs as is.
    private def frame_targets(&) : Nil
      if (renderer = @renderer).responds_to?(:with_frame_targets)
        renderer.with_frame_targets { yield }
      else
        yield
      end
    end

    @rewind_shot = false

    # JEEPNEY_FINISH_BENCH=frames (600 at least): the results screen
    # rendered and read back every frame, with the time each took.
    private def finish_bench : Nil
      @app.run.try { |r| frame_stats(r, "finish") }
      times = [] of Float64
      ({ENV["JEEPNEY_FINISH_BENCH"]?.try(&.to_i?) || 600, 600}.max).times do
        t0 = Time.instant
        wait(Run::STEP)
        frame_targets { @renderer.readback(@app.render(W, H)) }
        times << (Time.instant - t0).total_milliseconds
      end
      times.each_slice(60).with_index { |slice, i| STDOUT.puts "FINISH_BENCH second #{i}: #{(slice.sum / slice.size).round(2)} ms" }
      sorted = times.sort
      STDOUT.puts "FINISH_BENCH mean=#{(times.sum / times.size).round(2)} p50=#{sorted[sorted.size // 2].round(2)} p95=#{sorted[(sorted.size * 0.95).to_i].round(2)} max=#{sorted[-1].round(2)} ms " \
                  "#{times.count { |t| t > sorted[sorted.size // 2] * 2 }} spikes (over twice the median) in #{times.size} frames"
    end

    private def wait(seconds : Float64, steer = 0.0, swing = 0.0) : Nil
      (seconds / Run::STEP).round.to_i.times { @app.update(Run::STEP, steer, swing) }
    end

    def run : Nil
      Dir.mkdir_p(@dir)
      difficulty = Difficulty.parse(ENV["JEEPNEY_DIFFICULTY"]? || "TwoWay")
      location = Location.parse_env(ENV["JEEPNEY_LOCATION"]?)
      time_preset = TimePreset.parse_env(ENV["JEEPNEY_TIME"]?)
      seed = ENV["JEEPNEY_SEED"]?.try(&.to_i) || 7
      bench = ENV["JEEPNEY_BENCH"]?
      if bench || ENV["JEEPNEY_DIRECT"]?
        run = @app.start(difficulty, seed, location: location, time_preset: time_preset)
      else
        run = through_title(difficulty)
      end
      ENV["JEEPNEY_START_PESOS"]?.try { |amount| run.ledger.grant(amount.to_i) }
      drive(run, bench)
      ride_home(run)
      l = run.ledger
      puts "SMOKE pesos=#{l.pesos} deliveries=#{l.deliveries} perfects=#{l.perfects} smashed=#{l.smashed} " \
           "missed=#{l.missed_dives} failed=#{l.failed_throws} seats=#{run.town.seats_taken} s=#{run.drive.s.round} " \
           "time=#{l.elapsed.round(1)} mode=#{@app.mode}"
    end

    # The title's freeze, the menu, the picker, the intro and the tutorial,
    # all on the title's own run. Returns the run once the player has it.
    private def through_title(difficulty : Difficulty) : Run
      # The title opens on an impact that slows to a freeze: capture each beat.
      {0.3 => "title-impact", 2.0 => "title-flight", 6.0 => "title-menu"}.each do |at, name|
        while @app.time < at
          wait(Run::STEP)
        end
        shot(name)
      end
      @app.press(:confirm)
      wait(0.3)
      shot("picker")
      until @app.mode.picker? && picker_on?(difficulty)
        @app.press(:right)
      end
      wait(0.4)
      shot("picker-#{difficulty.label.downcase.gsub(/[^a-z]+/, "-")}")
      @app.press(:confirm)
      {0.15 => "intro-1", 0.9 => "intro-2", 1.8 => "intro-3", 2.8 => "intro-4"}.each do |at, name|
        while @app.flow.clock < at && @app.mode.intro?
          wait(Run::STEP)
        end
        shot(name)
      end
      skip_at = ENV["JEEPNEY_SKIP_TUTORIAL"]?.try(&.to_f)
      count = 0
      started = @app.time
      while @app.mode.intro? || @app.mode.tutorial?
        wait(Run::STEP)
        if (at = skip_at) && @app.mode.tutorial? && @app.time - started > at
          shot("tutorial-skip")
          @app.press(:back)
        end
        if (t = @app.tutorial) && t.rewinding? && !@rewind_shot
          @rewind_shot = true
          wait(0.4)
          shot("tutorial-rewind-#{t.rewinds}")
        end
        @rewind_shot = false if (t = @app.tutorial) && !t.rewinding?
        next unless (t = @app.tutorial) && t.waiting? && (card = t.card)
        STDOUT.puts "CARD #{card.title} at=#{(@app.time - started).round(2)} beat=#{t.beat}"
        wait(0.45)
        count += 1
        shot("tutorial-#{count.to_s.rjust(2, '0')}-#{card.title.downcase.gsub(/[^a-z0-9]+/, "-").strip('-')}")
        @app.press(:confirm)
        wait(0.35)
        break if @app.time - started > 240
      end
      puts "TUTORIAL pauses=#{count} seconds=#{(@app.time - started).round(1)}"
      wait(0.3)
      shot("lets-go")
      @app.run.not_nil!
    end

    private def picker_on?(difficulty : Difficulty) : Bool
      @app.difficulty == difficulty
    end

    private def drive(run : Run, bench) : Nil
      frames = (ENV["JEEPNEY_FRAMES"]?.try(&.to_i) || 3600)
      taken = Set(Symbol).new
      sim_time = 0.0
      render_time = 0.0
      sim_bytes = render_bytes = 0_u64
      sim_ms_all = [] of Float64
      ren_ms_all = [] of Float64
      tot_ms_all = [] of Float64
      startup_ms = 0.0
      frames.times do |frame|
        # alloc_profile.cr: where frames 300-600 allocate.
        {% if @top_level.has_constant?(:AllocProf) %}
          AllocProf.on = true if frame == 300
          if frame == 600
            AllocProf.on = false
            AllocProf.report(300)
          end
        {% end %}
        steer, swing = run.autopilot
        b0 = GC.stats.total_bytes
        t0 = Time.instant
        @app.update(Run::STEP, steer, swing)
        t1 = Time.instant
        b1 = GC.stats.total_bytes
        sim_bytes += b1 - b0
        s_ms = (t1 - t0).total_milliseconds
        r_ms = 0.0
        if bench && !ENV["JEEPNEY_BENCH_NO_RENDER"]?
          frame_targets do
            if ENV["JEEPNEY_BENCH_SYNC"]? || frame % 30 == 0
              @renderer.readback(@app.render(W, H))
            else
              @app.render(W, H)
            end
          end
          r_ms = (Time.instant - t1).total_milliseconds
          render_time += r_ms
          render_bytes += GC.stats.total_bytes - b1
        end
        sim_time += s_ms
        if bench
          sim_ms_all << s_ms
          ren_ms_all << r_ms
          tot_ms_all << s_ms + r_ms
          frame_stats(run, "bench") if frame == 300 && ENV["JEEPNEY_FRAME_STATS"]?
        end
        if bench && frame % 300 == 299
          GC.collect unless ENV["JEEPNEY_BENCH_NO_GC"]?
          puts "bench frames=#{frame + 1} sim=#{(sim_time / 300).round(2)}ms render=#{(render_time / 300).round(2)}ms " \
               "alloc sim=#{sim_bytes // 300 // 1024}KB render=#{render_bytes // 300 // 1024}KB per frame " \
               "heap=#{GC.stats.heap_size // (1024 * 1024)}MB free=#{GC.stats.free_bytes // (1024 * 1024)}MB resident=#{@renderer.cached_resource_bytes // (1024 * 1024)}MB #{run.census}"
          sim_time = render_time = 0.0
          sim_bytes = render_bytes = 0_u64
        end
        events = run.events.map(&.kind)
        {:board, :crash, :perfect, :delivered, :ouch, :smash}.each do |kind|
          if events.includes?(kind) && !taken.includes?(kind)
            taken << kind
            4.times { @app.update(Run::STEP, steer, swing) }
            shot(kind.to_s)
          end
        end
        # The comic panels a beat after they open: someone getting on, and
        # a fare reaching the fare box.
        { {:board, :board_panel, 66}, {:coins, :coin_panel, 72} }.each do |(kind, beat, frames)|
          next unless events.includes?(kind) && !taken.includes?(beat)
          taken << beat
          frames.times { @app.update(Run::STEP, *run.autopilot) }
          shot(beat.to_s.sub('_', '-'))
        end
        if run.town.dial && !taken.includes?(:dial)
          taken << :dial
          shot("dial")
        end
        shot("drive-#{frame // 600}") if frame % 600 == 300
        break unless @app.mode.running?
      end
      if bench && tot_ms_all.size > 40
        ts = tot_ms_all[30..].sort
        ss = sim_ms_all[30..].sort
        rs = ren_ms_all[30..].sort
        n = ts.size
        p50 = ts[n // 2]
        puts "BENCH_SUMMARY frames=#{n} mean=#{(ts.sum / n).round(2)}ms p50=#{p50.round(2)}ms " \
             "p95=#{ts[(n * 0.95).to_i].round(2)}ms p99=#{ts[(n * 0.99).to_i].round(2)}ms max=#{ts.last.round(2)}ms " \
             "over16=#{ts.count { |v| v > 16.67 }} spikes=#{ts.count { |v| v > p50 * 2.0 }} " \
             "sim_mean=#{(ss.sum / n).round(2)}ms sim_p95=#{ss[(n * 0.95).to_i].round(2)}ms sim_max=#{ss.last.round(2)}ms " \
             "ren_mean=#{(rs.sum / n).round(2)}ms ren_p95=#{rs[(n * 0.95).to_i].round(2)}ms ren_max=#{rs.last.round(2)}ms"
      end
      puts "EVENTS #{taken.to_a.join(",")}"
    end

    # The last fare, everybody out, the yard, the sky and the nap.
    private def ride_home(run : Run) : Nil
      return unless @app.mode.outro?
      frame_stats(run, "drive") if ENV["JEEPNEY_FRAME_STATS"]?
      {0.5 => "outro-1-shout", 1.3 => "outro-2-hop", 2.4 => "outro-3-cab", 2.9 => "outro-3b-turn", 3.4 => "outro-3c-turn", 4.0 => "outro-4-follow"}.each do |at, name|
        while @app.flow.clock < at && @app.mode.outro?
          t0 = Time.instant
          wait(Run::STEP)
          if ENV["JEEPNEY_OUTRO_TRACE"]?
            t1 = Time.instant
            @renderer.readback(@app.render(W, H))
            STDOUT.puts "FRAME t=#{@app.flow.clock.round(3)} update=#{(t1 - t0).total_milliseconds.round(1)}ms render=#{(Time.instant - t1).total_milliseconds.round(1)}ms"
          end
        end
        shot(name)
      end
      outro = @app.outro.not_nil!
      trace = ENV["JEEPNEY_OUTRO_TRACE"]?
      n = 0
      beats = { {Outro::SKY_AT, "outro-5-road"}, {Outro::SKY_AT + Outro::SKY_UP * 0.5, "outro-6-sky-up"} }
      until outro.parked? || !@app.mode.outro? || @app.flow.clock > 30
        before = outro.time
        t0 = Time.instant
        wait(Run::STEP)
        beats.each { |(at, name)| shot(name) if before < at <= outro.time }
        t1 = Time.instant
        @renderer.readback(@app.render(W, H)) if trace
        STDOUT.puts "FRAME t=#{@app.flow.clock.round(3)} update=#{(t1 - t0).total_milliseconds.round(1)}ms render=#{(Time.instant - t1).total_milliseconds.round(1)}ms" if trace
        if trace
          n += 1
          d = run.drive
          puts "TRACE t=#{@app.flow.clock.round(3)} x=#{d.center.x.round(2)} z=#{d.center.z.round(2)} h=#{d.heading.round(4)} v=#{d.speed.round(2)} eye=#{run.stage.shown_eye} look=#{run.stage.shown_target}"
          shot("trace-#{n.to_s.rjust(4, '0')}") if n % 6 == 0
          frame_stats(run, "outro-#{n}") if ENV["JEEPNEY_FRAME_STATS"]? && n % 60 == 0
        end
      end
      # The cut to the sky over the yard, the jeepney parked below.
      shot("outro-7-sky")
      wait(Outro::PAN_DOWN * 0.5)
      shot("outro-8-pan-down")
      until @app.mode.finish? || @app.flow.clock > 40
        wait(Run::STEP)
      end
      shot("outro-9-settled")
      wait(2.0)
      shot("finish")
      finish_bench if ENV["JEEPNEY_FINISH_BENCH"]?
      leave = ENV["JEEPNEY_LEAVE"]? || return
      until @app.finish.try(&.ready?) || !@app.mode.finish?
        wait(Run::STEP)
      end
      @app.press(leave == "title" ? :back : :confirm)
      n = 0
      while @app.mode.leaving? && n < 60
        wait(0.4)
        n += 1
        if d = @app.departure
          r = @app.run.not_nil!
          puts "LEAVE t=#{d.time.round(2)} s=#{r.drive.s.round(1)} lat=#{r.drive.lateral.round(2)} v=#{r.drive.speed.round(1)}"
        end
        shot("leave-#{n.to_s.rjust(2, '0')}")
      end
      puts "LEFT mode=#{@app.mode}"
      wait(0.3)
      shot("left-1")
      wait(2.5)
      shot("left-2")
      return unless @app.mode.title?
      # Round the loop: PLAY from the title the finish drove into.
      wait(3.0)
      @app.press(:confirm)
      wait(0.5)
      @app.press(:confirm)
      wait(1.5)
      shot("loop-intro")
      wait(4.0)
      shot("loop-on")
      puts "LOOP mode=#{@app.mode} s=#{@app.run.try(&.drive.s.round(1))}"
    end

    # JEEPNEY_FRAME_STATS: what the 3D view draws this frame: draws and
    # triangles in view, the share of them that are ink hulls, and the
    # shadow map's casters.
    private def frame_stats(run : Run, label : String) : Nil
      frame = run.stage.frame(W, H)
      vp = frame.view_projection
      seen = frame.draws.select { |d| d.intersects_clip?(vp) }
      tris = ->(ds : Enumerable(G::Draw3D)) { ds.sum { |d| d.mesh.indices.size // 3 } }
      ink = seen.select { |d| d.material == Paint::INK }
      shadow = frame.shadow
      casters = shadow ? shadow.frames.sum { |f| f.draws.size } : 0
      caster_tris = shadow ? shadow.frames.sum { |f| tris.call(f.draws) } : 0
      skinned = seen.select { |d| !d.skin.nil? }
      people = run.town.people.size
      far = run.town.people.count { |q| q.actor.far? }
      eye = run.town.eye
      puts "  FAR #{far}/#{people} eye=#{eye} shown=#{run.stage.shown_eye}"
      puts "STATS #{label} skinned=#{skinned.size}/#{tris.call(skinned)} people=#{people}"
      # The heaviest meshes, by triangles.
      by = Hash(String, Tuple(Int32, Int32)).new({0, 0})
      seen.each do |d|
        kind = d.skin ? (d.material == Paint::INK ? "people-ink" : "people") :
               d.material == Paint::INK ? "ink" : d.material == Paint::UNIFIED ? "unified" : "other"
        n, t = by[kind]
        by[kind] = {n + 1, t + d.mesh.indices.size // 3}
      end
      puts "  KINDS #{by.map { |k, (n, t)| "#{k}=#{n}/#{t}" }.join(" ")}"
      puts "STATS #{label} draws=#{frame.draws.size} seen=#{seen.size} tris=#{tris.call(seen)} ink=#{ink.size}/#{tris.call(ink)} " \
           "shadow_draws=#{casters} shadow_tris=#{caster_tris} edges=#{!frame.edges.nil?}"
    end

    private def shot(name : String) : Nil
      return if ENV["JEEPNEY_NO_SHOTS"]?
      Capture.save(@renderer, @app.render(W, H), File.join(@dir, "#{name}.png"))
    end
  end
end
