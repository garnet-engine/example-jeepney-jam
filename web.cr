require "garnet-engine"
require "garnet-engine/default_plugins"
require "garnet-platform-glfw"
require "garnet-platform-glfw/input"
require "garnet-renderer-gl"
require "garnet-web"
require "./plugin"

lib LibGC
  fun expand_hp = GC_expand_hp(bytes : LibC::SizeT) : LibC::Int
  fun set_free_space_divisor = GC_set_free_space_divisor(value : LibC::ULong)
end

module JeepneyJam
  # Browser host: Emscripten's GLFW canvas with a WebGL2 context driven by
  # the same pure ECS `Garnet::World` + `JeepneyJam::Plugin` as desktop & iOS.
  module WebHost
    def self.run : NoReturn
      LibGC.expand_hp(LibC::SizeT.new(640 * 1024 * 1024))
      LibGC.set_free_space_divisor(LibC::ULong.new(2))
      ENV["JEEPNEY_RECORDS"] ||= "/records/records.json"

      autoplay = !ENV["JEEPNEY_AUTOPLAY"]?.nil?
      Garnet::Platform::GLFWHost.open(1280, 800, "Jeepney Jam") do |host|
        renderer = Garnet::OpenGL::Renderer.new
        world = Garnet::World.new
        screen = world.add_resource(Garnet::Scene::Screen.new(1280, 800, 1))
        viewport = world.add_resource(Garnet::App::Viewport.new)
        world.add_resource(Garnet::Lifecycle.new)
        world.add_resource(renderer)
        world.add_plugins(Garnet::DefaultPlugins.headless(project_dir: __DIR__, input_tick_mode: :frame))
        rendering = world.add_plugin(Garnet::App::Rendering.new)
        world.add_plugin(JeepneyJam::Plugin.new(
          sound: ENV["JEEPNEY_MUTE"]?.nil?,
          autoplay: autoplay,
          pause_on_suspend: !autoplay,
        ))
        devices = world.resource(Garnet::Input::Devices)
        Garnet::Platform::GLFWInput.attach(host.window, devices)
        host.on_focus do |focused|
          devices.focus(focused)
          world.resource(Garnet::Lifecycle).dispatch(focused ? Garnet::HostEvent::Resume : Garnet::HostEvent::Suspend)
        end

        previous = Time.instant
        Garnet::Web.run do
          host.poll_events
          Garnet::Platform::GLFWInput.poll_gamepads(host, devices)
          now = Time.instant
          dt = (now - previous).total_seconds.clamp(0.0, 0.1).to_f32
          previous = now
          pixels, rows = host.framebuffer_size
          next if pixels < 16 || rows < 16
          viewport.update(pixels.to_f32, rows.to_f32, pixels, rows)
          viewport.apply(screen)
          world.frame(dt)
          if frame = rendering.last_frame
            tex = renderer.render(frame.drawing, Garnet::Graphics::RenderTarget.new(frame.width, frame.height), samples: 1)
            renderer.present(tex, frame.present_width, frame.present_height)
          end
        end
      end
      raise "unreachable"
    end
  end
end

JeepneyJam::WebHost.run
