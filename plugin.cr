require "garnet-engine"
require "./game"
require "./capture"
require "./app"

module JeepneyJam
  {% if flag?(:garnet_metal) || flag?(:garnet_backend_metal) || flag?(:jeepney_metal) || flag?(:ios) %}
    alias Renderer = Garnet::Metal::Renderer
  {% elsif flag?(:garnet_vulkan) || flag?(:garnet_backend_vulkan) %}
    alias Renderer = Garnet::Vulkan::Renderer
  {% else %}
    alias Renderer = Garnet::OpenGL::Renderer
  {% end %}

  # Discrete menu/game command emitted by keyboard, gamepad, touch, or scripts.
  record Command, action : Symbol

  # Screen-space tap in render pixels, emitted by touch or mouse input.
  record Tap, x : Float32, y : Float32

  # Continuous per-frame steering & swing inputs plus optional autoplay tracking.
  class Controls
    property steer = 0.0
    property swing = 0.0
    property autoplay_limit : Float64? = nil
    property? autoplay = false
    property autoplay_started : Time::Instant? = nil
    getter frame_times = [] of Float64
  end

  # Host-configurable presentation overrides (iOS dynamic scale, safe-area insets,
  # touch overlay, and pause-menu settings).
  class DisplayConfig
    property world_scale = 1.0
    property insets = {0_f32, 0_f32, 0_f32, 0_f32}
    property overlay : Proc(G::Recorder, Int32, Int32, Nil)? = nil
    getter settings = [] of App::Setting
    property resident_cache_budget : Int64 = 1024_i64 * 1024 * 1024
  end

  # Pure ECS plugin driving Jeepney Jam inside a `Garnet::World` hosted by
  # `Garnet::DefaultPlugins` (Desktop GL/Metal, iOS, Web, or headless).
  #
  # Systems:
  # - `jeepney.startup` (`:startup`): binds `Input::ActionMap`, subscribes to
  #   `Garnet::Lifecycle`, initializes the `App` resource against the host's GPU
  #   renderer, and starts optional autoplay.
  # - `jeepney.input` (`:update`, order -20): polls `Input::Actions` and
  #   gamepads into `Controls` and `Command` events.
  # - `jeepney.step` (`:update`, order 0): dispatches `Command`/`Tap` events,
  #   advances `App#update`, and requests `world.exit` on quit.
  # - `jeepney.audio` (`:audio`, order 0): pumps `App#pump`.
  # - `jeepney.render` (`:prepare_render`, order 0): renders the multi-pass 3D
  #   world, sun glare, and 2D comic HUD into `Scene::RenderQueue` for
  #   `App::Rendering` and `App::Presenter`.
  class Plugin
    include Garnet::Plugin
    alias In = Garnet::Input

    def initialize(@sound : Bool = true, @autoplay : Bool = false,
                   @autoplay_limit : Float64? = nil, @pause_on_suspend : Bool = true,
                   @poll_actions : Bool = true)
    end

    def self.bind(map : In::ActionMap) : Nil
      map.button(:confirm, [In::Key::Enter.control, In::Key::Space.control, In.button(:a)])
      map.button(:back, [In::Key::Escape.control, In.button(:start), In.button(:b)])
      map.button(:up, [In::Key::Up.control, In::Key::W.control, In.button(:dpad_up)])
      map.button(:down, [In::Key::Down.control, In::Key::S.control, In.button(:dpad_down)])
      map.button(:left, [In::Key::Left.control, In::Key::A.control, In.button(:dpad_left)])
      map.button(:right, [In::Key::Right.control, In::Key::D.control, In.button(:dpad_right)])
      map.button(:mute, [In::Key::M.control])
      map.button(:restart, [In::Key::R.control])
      map.button(:honk, [In::Key::H.control, In::Key::Tab.control, In.button(:y), In.button(:x)])
      map.button(:time_next, [In::Key::T.control])
      map.button(:toggle_assist, [In::Key::G.control])
      map.axis(:steer,
        negative: [In::Key::A.control, In::Key::Left.control],
        positive: [In::Key::D.control, In::Key::Right.control],
        analog: [In::ActionMap::Source.new(In.axis(:move_x))])
      map.axis(:swing,
        negative: [In::Key::Q.control, In::Key::J.control, In.button(:left_bumper)],
        positive: [In::Key::E.control, In::Key::L.control, In.button(:right_bumper)])
    end

    def build(world : Garnet::World) : Nil
      input = world.require_plugin(In::Plugin)
      Plugin.bind(input.map)
      world.require_plugin(Garnet::Scene::Plugin)

      controls = world.resource(Controls) { Controls.new }
      controls.autoplay = @autoplay || !@autoplay_limit.nil?
      controls.autoplay_limit = @autoplay_limit
      world.resource(DisplayConfig) { DisplayConfig.new }

      sound = @sound
      pause_on_suspend = @pause_on_suspend
      poll_actions = @poll_actions

      world.schedule.add(:startup, order: -10, name: "jeepney.startup") do |w, _|
        app = ensure_app(w, sound)
        if w.resource?(Garnet::Lifecycle)
          w.resource(Garnet::Lifecycle).subscribe(w) do |event|
            if event.suspend? && pause_on_suspend
              ctrl = w.resource(Controls)
              w.emit(Command.new(:back)) if app.running? && !ctrl.autoplay?
            end
          end
        end
        ctrl = w.resource(Controls)
        if ctrl.autoplay?
          until People.warm
          end
          run = app.start(
            Difficulty.parse(ENV["JEEPNEY_DIFFICULTY"]? || "TwoWay"),
            ENV["JEEPNEY_SEED"]?.try(&.to_i) || 7,
            location: Location.parse_env(ENV["JEEPNEY_LOCATION"]?),
            time_preset: TimePreset.parse_env(ENV["JEEPNEY_TIME"]?),
          )
          ENV["JEEPNEY_START_PESOS"]?.try { |amount| run.ledger.grant(amount.to_i) }
          ctrl.autoplay_started = Time.instant
        end
      end

      if poll_actions
        world.schedule.add(:update, order: -20, name: "jeepney.input") do |w, _|
          read_input(w)
        end
      end

      world.schedule.add(:update, order: 0, name: "jeepney.step") do |w, seconds|
        step_game(w, seconds.to_f64, sound)
      end

      world.schedule.add(:audio, order: 0, name: "jeepney.audio") do |w, _|
        w.resource?(App).try(&.pump)
      end

      world.schedule.add(:prepare_render, order: 0, name: "jeepney.render") do |w, _|
        submit_frame(w)
      end
    end

    def close(world : Garnet::World) : Nil
      world.resource?(App).try(&.close)
    end

    private def ensure_app(world : Garnet::World, sound : Bool) : App
      if existing = world.resource?(App)
        return existing
      end
      renderer = world.resource(Renderer)
      config = world.resource(DisplayConfig)
      app = App.new(renderer, sound: sound)
      renderer.resident_cache_budget = config.resident_cache_budget
      app.world_scale = config.world_scale
      app.insets = config.insets
      app.overlay = config.overlay
      config.settings.each { |s| app.settings << s }
      world.add_resource(app)
      app
    end

    private def read_input(world : Garnet::World) : Nil
      actions = world.resource(In::Actions)
      {:back, :confirm, :up, :down, :left, :right, :mute, :restart, :honk, :time_next, :toggle_assist}.each do |name|
        world.emit(Command.new(name)) if actions.pressed?(name)
      end
      steer = actions.axis(:steer).to_f64
      swing = actions.axis(:swing).to_f64
      world.resource(In::Devices).gamepads.each do |_, pad|
        next unless pad.connected?
        swing += pad.triggers[1] - pad.triggers[0]
      end
      controls = world.resource(Controls)
      controls.steer = steer.clamp(-1.0, 1.0)
      controls.swing = swing.clamp(-1.0, 1.0)
    end

    private def step_game(world : Garnet::World, dt : Float64, sound : Bool) : Nil
      return if world.exiting?
      app = world.resource?(App) || ensure_app(world, sound)
      config = world.resource(DisplayConfig)
      app.world_scale = config.world_scale
      app.insets = config.insets
      app.overlay = config.overlay

      world.events(Command) { |cmd| app.press(cmd.action) }

      screen = world.resource(Garnet::Scene::Screen)
      pixels, rows = {screen.pixel_width, 1}.max, {screen.pixel_height, 1}.max
      world.events(Tap) { |tap| app.tap(tap.x, tap.y, pixels, rows) }

      controls = world.resource(Controls)
      steer, swing = controls.steer, controls.swing
      if controls.autoplay? && (run = app.run) && app.running?
        steer, swing = run.autopilot
      end

      app.update(dt.clamp(0.0, 0.1), steer.clamp(-1.0, 1.0), swing.clamp(-1.0, 1.0))

      if (limit = controls.autoplay_limit) && (started = controls.autoplay_started)
        controls.frame_times << dt * 1000.0
        if (Time.instant - started).total_seconds > limit
          sorted = controls.frame_times.skip(30).sort
          unless sorted.empty?
            puts "AUTOPLAY frames=#{controls.frame_times.size} framebuffer={#{pixels}, #{rows}} " \
                 "mean=#{(sorted.sum / sorted.size).round(2)}ms " \
                 "p50=#{sorted[sorted.size // 2].round(2)} p95=#{sorted[(sorted.size * 0.95).to_i].round(2)} " \
                 "max=#{sorted.last.round(2)}"
          end
          world.exit
        end
      end

      world.exit if app.quit?
    end

    private def submit_frame(world : Garnet::World) : Nil
      return if world.exiting?
      app = world.resource?(App) || return
      screen = world.resource(Garnet::Scene::Screen)
      pixels, rows = screen.pixel_width, screen.pixel_height
      return if pixels < 16 || rows < 16

      drawing = app.render_drawing(pixels, rows)
      scale = screen.scale
      submitted = if (scale - 1_f32).abs > 0.0001_f32
                    G::Drawing.record do |canvas|
                      canvas.scale(1_f32 / scale, 1_f32 / scale)
                      canvas.draw(drawing)
                    end
                  else
                    drawing
                  end
      world.resource(Garnet::Scene::RenderQueue).submit(submitted, Garnet::Scene::RenderQueue::WORLD)
    end
  end

  # ECS plugin for `JEEPNEY_CAPTURE`: runs the deterministic `Smoke` capture
  # and benchmark driver on `:startup` once `App::Desktop` installs the hidden
  # GPU renderer resource, then exits the world cleanly.
  class SmokePlugin
    include Garnet::Plugin

    def initialize(@dir : String)
    end

    def build(world : Garnet::World) : Nil
      dir = @dir
      world.schedule.add(:startup, order: 10, name: "jeepney.smoke") do |w, _|
        app = w.resource(App)
        renderer = w.resource(Renderer)
        Smoke.new(app, renderer, dir).run
        w.exit
      end
    end
  end
end
