require "./kit"
require "./road"
require "./drive"
require "./parts"
require "./actors"
require "./street"
require "./stage"
require "./capture"
require "garnet-platform-glfw"
require "garnet-renderer-gl"

module JeepneyJam
  # Renders blueprints side by side on a plain lot for model review.
  # Usage from a small entry file:
  #   require "./lineup"
  #   JeepneyJam::Lineup.run("/tmp/out", [{"name", blueprint}, ...])
  module Lineup
    # With `faces`, each model also gets a front and a three-quarter close-up of its head.
    def self.run(dir : String, models : Array(Tuple(String, Blueprint)), spacing = 3.5, faces = false) : Nil
      Dir.mkdir_p(dir)
      Garnet::Platform::GLFWHost.open(1280, 800, "Lineup", visible: false) do |_|
        renderer = Garnet::OpenGL::Renderer.new
        world = Garnet::World.new
        stage = Stage.new(world)
        physics = P::World.new
        ground = world.create(stage.root)
        b = Batch.new
        b.box(JeepneyJam.v(-60, -0.1, -20), JeepneyJam.v(60, 0, 20), Paint.toon(0xb8b0a4, Finish::Plaster, 2), ink: false)
        ground << S::Drawables3D.new(b.draws)
        width = (models.size - 1) * spacing
        actors = models.map_with_index do |(name, blueprint), i|
          Actor.new(blueprint, Kind::Prop, world, stage.root, physics, JeepneyJam.v(width / 2 - i * spacing, 0, 0), 0_f32, movable: false)
        end
        views = [
          {"overview", JeepneyJam.v(0, width * 0.35 + 4, width * 0.55 + 7), JeepneyJam.v(0, 0.8, 0)},
          {"rear", JeepneyJam.v(0, width * 0.3 + 3, -(width * 0.5 + 6)), JeepneyJam.v(0, 0.8, 0)},
        ]
        models.each_with_index do |(name, _), i|
          x = width / 2 - i * spacing
          views << {"#{i}-#{name}", JeepneyJam.v(x - 2.6, 2.2, 3.4), JeepneyJam.v(x, 0.8, 0)}
          if faces
            views << {"#{i}-#{name}-face", JeepneyJam.v(x, 1.5, 0.85), JeepneyJam.v(x, 1.47, 0)}
            views << {"#{i}-#{name}-side", JeepneyJam.v(x - 0.75, 1.5, 0.45), JeepneyJam.v(x, 1.45, 0)}
          end
        end
        views.each do |(name, eye, target)|
          stage.look(eye, target)
          Capture.save(renderer, renderer.render(stage.frame(1280, 800)), File.join(dir, "#{name}.png"))
        end
        actors.each(&.release(physics))
        physics.close
        renderer.close
      end
    end
  end
end
