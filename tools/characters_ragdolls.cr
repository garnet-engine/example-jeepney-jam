# Knocks crowd locals over and captures their ragdolls standing, mid-fall and at rest:
#   CRYSTAL_CACHE_DIR=/tmp/jj-chars-cache ./build tool tools/characters_ragdolls.cr /tmp/jj-ragdolls-bin && /tmp/jj-ragdolls-bin [out_dir]
require "../lineup"
require "../people"
include JeepneyJam

dir = ARGV[0]? || "/tmp/jj-ragdolls"
Dir.mkdir_p(dir)
dice = Dice.new(31)
looks = Array(Look).new(6) { People.local(dice) }
looks[0] = looks[0].copy_with(girth: 1.35_f32, height: 1.06_f32)
looks[1] = looks[1].copy_with(girth: 0.85_f32, height: 0.88_f32)
Garnet::Platform::GLFWHost.open(1280, 800, "Ragdolls", visible: false) do |_|
  renderer = Garnet::OpenGL::Renderer.new
  world = Garnet::World.new
  stage = Stage.new(world)
  physics = P::World.new
  physics.box(:fixed, JeepneyJam.v(60, 1, 60), at: JeepneyJam.v(0, -1, 0), category: Layers::GROUND, mask: Layers::ALL)
  ground = world.create(stage.root)
  b = Batch.new
  b.box(JeepneyJam.v(-60, -0.1, -20), JeepneyJam.v(60, 0, 20), Paint.toon(0xb8b0a4, Finish::Plaster, 2), ink: false)
  ground << S::Drawables3D.new(b.draws)
  actors = looks.map_with_index do |look, i|
    Actor.new(People.blueprint(look), Kind::Person, world, stage.root, physics, JeepneyJam.v(i * 1.6 - 4, 0, 0), 0_f32)
  end
  stage.look(JeepneyJam.v(0, 2.2, 6.5), JeepneyJam.v(0, 0.6, 0))
  Capture.save(renderer, renderer.render(stage.frame(1280, 800)), File.join(dir, "ragdoll-0-standing.png"))
  actors.each_with_index { |a, i| a.shatter(world, physics, JeepneyJam.v(0.5 * (i % 2 == 0 ? 1 : -1), 2.5, -3.5), JeepneyJam.v(0, 0, 1.5)) }
  {12, 30, 240}.each_with_index do |steps, shot|
    steps.times { physics.step }
    actors.each(&.sync(physics))
    stage.look(JeepneyJam.v(0, 3.2, 6.0), JeepneyJam.v(0, 0.3, -1.5))
    Capture.save(renderer, renderer.render(stage.frame(1280, 800)), File.join(dir, "ragdoll-#{shot + 1}.png"))
  end
  stage.look(JeepneyJam.v(-5.5, 2.4, 2.5), JeepneyJam.v(-1, 0.2, -1.5))
  Capture.save(renderer, renderer.render(stage.frame(1280, 800)), File.join(dir, "ragdoll-side.png"))
  actors.each(&.release(physics))
  physics.close
  renderer.close
end
