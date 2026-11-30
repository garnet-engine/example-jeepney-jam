require "json"
require "garnet-engine/ios"
require "./plugin"

lib LibGC
  fun expand_hp = GC_expand_hp(bytes : LibC::SizeT) : LibC::Int
  fun set_free_space_divisor = GC_set_free_space_divisor(value : LibC::ULong)
end

module JeepneyJam
  # Steering choices kept between launches.
  class PhoneSettings
    include JSON::Serializable

    property slider = false
    property sensitivity = 1

    def initialize
    end

    def self.path : String
      File.join(ENV["HOME"]? || Dir.tempdir, "Library", "Application Support", "Jeepney Jam", "ios-settings.json")
    end

    def self.load : self
      from_json(File.read(path))
    rescue
      new
    end

    def save : Nil
      Dir.mkdir_p(File.dirname(PhoneSettings.path))
      File.write(PhoneSettings.path, to_json)
    rescue
    end
  end

  # Pure ECS iOS companion plugin: tilt steering, swipe-and-hold swinging,
  # touch menus, optional steering slider, safe-area insets, dynamic resolution
  # pacing, and synthetic touch scripting on top of `Garnet::DefaultPlugins`
  # (`App::IOS`) and `JeepneyJam::Plugin`.
  class PhoneState
    alias In = Garnet::Input

    SENSITIVITY       = {0.65_f32, 0.45_f32, 0.32_f32}
    TILT_DEADZONE     = 0.08_f32
    SENSITIVITY_NAMES = {"LOW", "MEDIUM", "HIGH"}
    BUTTON_RADIUS     = 24_f32 # points
    SLIDER_WIDTH      = 230_f32
    SLIDER_ZONE       = 110_f32
    MIN_SCALE         = 0.7

    getter gestures = In::TouchGestures.new(threshold: 14_f32, length: 110_f32, min_hold: 0.08, device: 1)
    getter tilt = In::Tilt.new(range: SENSITIVITY[1], deadzone: TILT_DEADZONE, curve: 1_f32)
    getter settings : PhoneSettings
    property? motion = false
    property gravity : Tuple(Float32, Float32, In::ScreenOrientation)? = nil
    property slider = 0_f32
    property slider_touch : UInt64? = nil
    getter claimed = {} of UInt64 => Symbol
    property last_mode : App::Mode? = nil
    property clock = 0.0
    getter started = Time.instant
    property unit = 1_f32
    property origin = {0_f32, 0_f32}
    property view = {1, 1}
    property surface_points = {1_f32, 1_f32}
    property render = {1, 1}
    getter script = [] of Tuple(Float64, UInt64, In::TouchPhase, Float32, Float32)
    property? interrupted = false
    getter recent = Deque(Bool).new
    property scale_hold = 0
    property steady = 0
    property? profile = !ENV["JEEPNEY_PROFILE"]?.nil?
    getter samples = [] of Tuple(Float64, Float64, Float64)
    property gpu_seen = 0.0

    def initialize
      @settings = PhoneSettings.load
      @settings.sensitivity = @settings.sensitivity.clamp(0, 2)
      @tilt.range = SENSITIVITY[@settings.sensitivity]
      case ENV["JEEPNEY_STEERING"]?
      when "slider" then @settings.slider = true
      when "tilt"   then @settings.slider = false
      end
      parse_script(ENV["JEEPNEY_TOUCHES"]? || "")
    end

    def slider? : Bool
      @settings.slider || !@motion
    end

    def release_touches : Nil
      @gestures.cancel
      @claimed.clear
      @slider_touch = nil
      @slider = 0_f32
    end

    def local(x : Float32, y : Float32) : Tuple(Float32, Float32)
      {x * @unit - @origin[0], y * @unit - @origin[1]}
    end

    def scale : Float32
      {@view[0] / 1280_f32, @view[1] / 800_f32}.min
    end

    def pause_center : Tuple(Float32, Float32)
      s = scale
      {250 * s + BUTTON_RADIUS * @unit, 46 * s}
    end

    def slider_center : Tuple(Float32, Float32)
      {28 * @unit + SLIDER_WIDTH * @unit / 2, @view[1] - 44 * @unit}
    end

    def finish_buttons : Array(Tuple(Symbol, Float32, Float32, Float32, Float32))
      half_w, half_h = 86 * @unit, 26 * @unit
      y = @view[1] - 40 * @unit
      [{:again, 30 * @unit + half_w, y, half_w, half_h}, {:title, 30 * @unit + half_w * 3 + 20 * @unit, y, half_w, half_h}]
    end

    def claim(app : App, x : Float32, y : Float32) : Symbol?
      lx, ly = local(x, y)
      r = BUTTON_RADIUS * @unit * 1.4_f32
      case app.mode
      when .running?
        bx, by = pause_center
        return :pause if (lx - bx) ** 2 + (ly - by) ** 2 <= r * r
        if slider?
          sx, sy = slider_center
          zone = SLIDER_ZONE * @unit
          return :slider if (lx - sx).abs <= SLIDER_WIDTH * @unit / 2 + zone * 0.4_f32 && (ly - sy).abs <= zone / 2
        end
      when .finish?
        return nil unless app.finish.try(&.ready?)
        finish_buttons.each do |(name, cx, cy, half_w, half_h)|
          return name if (lx - cx).abs <= half_w && (ly - cy).abs <= half_h * 1.3_f32
        end
      end
      nil
    end

    def slide(x : Float32) : Nil
      lx, _ = local(x, 0_f32)
      sx, _ = slider_center
      @slider = ((lx - sx) / (SLIDER_WIDTH * @unit / 2)).clamp(-1_f32, 1_f32)
    end

    def handle_touch(world : Garnet::World, id : UInt64, phase : In::TouchPhase, x : Float32, y : Float32) : Nil
      app = world.resource?(App) || return
      if phase.begin?
        if target = claim(app, x, y)
          @claimed[id] = target
          @slider_touch = id if target == :slider
        end
      end
      if target = @claimed[id]?
        slide(x) if target == :slider && (phase.begin? || phase.move?)
        if phase.end? || phase.cancel?
          @claimed.delete(id)
          if target == :slider
            @slider_touch = nil
            @slider = 0_f32
          elsif phase.end? && claim(app, x, y) == target
            case target
            when :pause then world.emit(Command.new(:back)) if app.running?
            when :again then world.emit(Command.new(:confirm))
            when :title then world.emit(Command.new(:back))
            end
          end
        end
        return
      end
      @gestures.touch(id, phase, x, y, (Time.instant - @started).total_seconds)
    end

    def parse_script(text : String) : Nil
      id = 9000_u64
      text.split(';').each do |entry|
        parts = entry.strip.split(':')
        next if parts.size < 4
        t, kind = parts[0].to_f, parts[1]
        x, y = parts[2].to_f32, parts[3].to_f32
        id += 1
        @script << {t, id, In::TouchPhase::Begin, x, y}
        if kind == "swipe" && parts.size >= 6
          x2, hold = parts[4].to_f32, parts[5].to_f
          4.times { |i| @script << {t + 0.02 * (i + 1), id, In::TouchPhase::Move, x + (x2 - x) * (i + 1) / 4, y} }
          @script << {t + 0.08 + hold, id, In::TouchPhase::End, x2, y}
        else
          @script << {t + 0.05, id, In::TouchPhase::End, x, y}
        end
      end
      @script.sort_by! { |e| e[0] }
    end

    def draw_overlay(app : App, canvas : G::Recorder) : Nil
      l = app.hud.lettering
      u = @unit
      case app.mode
      when .running?
        bx, by = pause_center
        r = BUTTON_RADIUS * u
        canvas.save do
          canvas.translate(bx, by)
          canvas.scale(r, r)
          canvas.fill(PathCache.circle, paint: Color.new(0.05_f32, 0.03_f32, 0.08_f32, 0.55_f32))
          canvas.stroke(PathCache.circle, paint: HUD::WHITE, style: VP::Stroke.new(width: 0.1))
          bars = PathCache.get("pause-bars") { VP::Path.build { |p| p.rect(-0.38, -0.42, 0.26, 0.84); p.rect(0.12, -0.42, 0.26, 0.84) } }
          canvas.fill(bars, paint: HUD::WHITE)
        end
        if slider?
          sx, sy = slider_center
          track = PathCache.get("slider-#{u.round(2)}") { VP::Path.build { |p| p.round_rect(-SLIDER_WIDTH * u / 2, -7 * u, SLIDER_WIDTH * u, 14 * u, 7 * u) } }
          canvas.save do
            canvas.translate(sx, sy)
            canvas.fill(track, paint: Color.new(0.05_f32, 0.03_f32, 0.08_f32, 0.55_f32))
            canvas.stroke(track, paint: HUD::WHITE, style: VP::Stroke.new(width: 2 * u / 3))
          end
          knob_x = sx + @slider * SLIDER_WIDTH * u / 2
          canvas.save do
            canvas.translate(knob_x, sy)
            canvas.scale(20 * u, 20 * u)
            canvas.fill(PathCache.circle, paint: @slider_touch ? HUD::YELLOW : HUD::WHITE)
            canvas.stroke(PathCache.circle, paint: HUD::INK, style: VP::Stroke.new(width: 0.12))
          end
        end
      when .finish?
        return unless app.finish.try(&.ready?)
        finish_buttons.each do |(name, cx, cy, half_w, half_h)|
          pill = PathCache.get("pill-#{half_w.round}-#{half_h.round}") { VP::Path.build { |p| p.round_rect(-half_w, -half_h, half_w * 2, half_h * 2, half_h) } }
          canvas.save do
            canvas.translate(cx, cy)
            canvas.fill(pill, paint: name == :again ? HUD::YELLOW : Color.new(0.05_f32, 0.03_f32, 0.08_f32, 0.7_f32))
            canvas.stroke(pill, paint: HUD::INK, style: VP::Stroke.new(width: 4 * u / 3))
          end
          l.draw(canvas, name == :again ? "AGAIN" : "TITLE", cx, cy + 10 * u, 28 * u, name == :again ? HUD::INK : HUD::WHITE,
            align: :center, outline: name == :again ? 0_f32 : 0.09_f32)
        end
      end
    end
  end

  class PhonePlugin
    include Garnet::Plugin
    alias In = Garnet::Input

    def build(world : Garnet::World) : Nil
      TitleScreen.quit = false
      TitleScreen.picker_hint = "tap a route to go"
      Tutorial.steer_hint = "Tilt the phone like a steering wheel to steer (or use the slider)."
      Tutorial.swing_hint = "Swipe left or right to swing the open back out. Keep your finger down to hold it."
      Tutorial.hold_hint = "swipe toward the door and keep holding"
      Tutorial.next_hint = "TAP >"
      FinishScreen.prompt = "tap AGAIN or TITLE"

      state = world.resource(PhoneState) { PhoneState.new }
      config = world.resource(DisplayConfig) { DisplayConfig.new }
      config.resident_cache_budget = 512_i64 * 1024 * 1024
      config.settings << App::Setting.new(-> { "STEERING: #{state.slider? ? "SLIDER" : "TILT"}" }, -> do
        state.settings.slider = !state.settings.slider if state.motion?
        state.settings.save
        nil
      end)
      config.settings << App::Setting.new(-> { "TILT SENSITIVITY: #{PhoneState::SENSITIVITY_NAMES[state.settings.sensitivity]}" }, -> do
        state.settings.sensitivity = (state.settings.sensitivity + 1) % 3
        state.tilt.range = PhoneState::SENSITIVITY[state.settings.sensitivity]
        state.settings.save
        nil
      end)
      config.overlay = ->(canvas : G::Recorder, _w : Int32, _h : Int32) do
        world.resource?(App).try { |a| state.draw_overlay(a, canvas) }
        nil
      end

      world.schedule.add(:startup, order: -20, name: "jeepney.ios.startup") do |w, _|
        s = w.resource(PhoneState)
        s.motion = Garnet::IOS.start_motion
        Garnet::IOS.request_audio_activation
        w.resource(Garnet::Lifecycle).subscribe(w) do |event|
          case event
          when .suspend?
            s.release_touches
          when .audio_interrupted?
            s.interrupted = true
          when .audio_restored?
            if s.interrupted?
              s.interrupted = false
              Garnet::IOS.request_audio_activation
            end
          end
        end
      end

      world.schedule.add(:update, order: -10, name: "jeepney.ios.input") do |w, seconds|
        step_phone(w, seconds.to_f64)
      end

      world.schedule.add(:post_update, order: 100, name: "jeepney.ios.pace") do |w, seconds|
        pace_phone(w, seconds.to_f64)
      end
    end

    private def step_phone(world : Garnet::World, _dt : Float64) : Nil
      state = world.resource(PhoneState)
      config = world.resource(DisplayConfig)
      app = world.resource?(App) || return
      screen = world.resource(Garnet::Scene::Screen)

      pixels, rows = {screen.pixel_width, 1}.max, {screen.pixel_height, 1}.max
      display = Garnet::IOS.display_scale
      state.surface_points = {pixels / display, rows / display}
      state.unit = (pixels / state.surface_points[0]).to_f32
      top, left, bottom, right = Garnet::IOS.safe_area
      insets = {left * state.unit, {top, 8_f32}.max * state.unit, right * state.unit, {bottom, 8_f32}.max * state.unit}
      config.insets = insets
      state.origin = {insets[0], insets[1]}
      state.view = {(pixels - insets[0] - insets[2]).round.to_i, (rows - insets[1] - insets[3]).round.to_i}
      state.render = {pixels, rows}

      state.clock = (Time.instant - state.started).total_seconds
      while (event = state.script.first?) && event[0] <= state.clock
        state.script.shift
        state.handle_touch(world, event[1], event[2], event[3] * state.surface_points[0], event[4] * state.surface_points[1])
      end

      world.events(In::TouchEvent) do |touch|
        state.handle_touch(world, touch.id, touch.phase, touch.x, touch.y)
      end
      state.gestures.sample(state.clock)

      if state.motion? && (m = Garnet::IOS.motion)
        orientation = In::ScreenOrientation.from_value?(m.orientation) || In::ScreenOrientation::LandscapeRight
        state.gravity = {m.gravity[0], m.gravity[1], orientation}
      end

      mode = app.mode
      if mode.running? && state.last_mode != App::Mode::Running
        if g = state.gravity
          state.tilt.calibrate(g[0], g[1], g[2])
        end
        state.gestures.cancel
      end
      Garnet::IOS.keep_awake = mode.running? if mode != state.last_mode
      state.last_mode = mode

      controls = world.resource(Controls)
      case mode
      when .running?
        touch_steer = state.slider? ? state.slider.to_f64 : (state.gravity.try { |g| state.tilt.value(g[0], g[1], g[2]).to_f64 } || 0.0)
        controls.steer = (controls.steer + touch_steer).clamp(-1.0, 1.0)
        controls.swing = (controls.swing + state.gestures.swipe.to_f64).clamp(-1.0, 1.0)
        world.emit(Command.new(:honk)) unless state.gestures.taps.empty?
      when .title?, .picker?, .paused?, .intro?, .tutorial?
        state.gestures.taps.each { |tap| world.emit(Tap.new(tap.x * state.unit, tap.y * state.unit)) }
      end
    end

    private def pace_phone(world : Garnet::World, dt : Float64) : Nil
      return if ENV["JEEPNEY_FIXED_SCALE"]?
      state = world.resource(PhoneState)
      config = world.resource(DisplayConfig)
      state.scale_hold -= 1 if state.scale_hold > 0
      state.recent << (dt * 1000.0 > 20.0)
      state.recent.shift if state.recent.size > 30
      return if state.scale_hold > 0 || state.recent.size < 30
      late = state.recent.count(&.itself)
      if late >= 4 && config.world_scale > PhoneState::MIN_SCALE
        config.world_scale = {config.world_scale - 0.1, PhoneState::MIN_SCALE}.max
        state.scale_hold = 30
        state.recent.clear
      elsif late == 0 && config.world_scale < 1.0
        state.steady += 1
        if state.steady >= 120
          config.world_scale = {config.world_scale + 0.05, 1.0}.min
          state.steady = 0
          state.scale_hold = 30
          state.recent.clear
        end
      end
      state.steady = 0 if late > 0
    end
  end
end

LibGC.expand_hp(LibC::SizeT.new(256 * 1024 * 1024))
LibGC.set_free_space_divisor(LibC::ULong.new(3))

autoplay = !ENV["JEEPNEY_AUTOPLAY"]?.nil? || ARGV.includes?("--autoplay")

world = Garnet::World.new
world.add_plugins(
  Garnet::DefaultPlugins.new(
    project_dir: __DIR__,
    motion: true,
    input_tick_mode: :frame,
  )
)
world.add_plugin(JeepneyJam::PhonePlugin.new)
world.add_plugin(JeepneyJam::Plugin.new(
  sound: ENV["JEEPNEY_MUTE"]?.nil?,
  autoplay: autoplay,
  pause_on_suspend: !autoplay,
))
world.run
