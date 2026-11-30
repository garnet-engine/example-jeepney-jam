# Posed shots and face close-ups of the sculpted cast:
#   CRYSTAL_CACHE_DIR=/tmp/jj-chars-cache ./build tool tools/characters_poses.cr /tmp/jj-poses-bin && /tmp/jj-poses-bin [out_dir]
require "../lineup"
require "../people"
include JeepneyJam

dir = ARGV[0]? || "/tmp/jj-poses"
Dir.mkdir_p(dir)
dice = Dice.new(4)
looks = [People.special(Role::Wife, dice), People.special(Role::Husband, dice), People.special(Role::Backpacker, dice),
         People.special(Role::FreeSpirit, dice), People.special(Role::Veteran, dice), People.special(Role::Driver, dice)]
6.times { looks << People.local(dice) }
poses = [{:stand, 0.0}, {:walk, 0.1}, {:hail, 0.8}, {:sit, 0.0}, {:panic, 1.0}, {:straddle, 0.0}, {:dive, 0.0},
         {:flail, 0.0}, {:fist, 0.0}, {:lounge, 0.0}, {:cheer, 0.0}]
Garnet::Platform::GLFWHost.open(1280, 800, "Poses", visible: false) do |_|
  renderer = Garnet::OpenGL::Renderer.new
  world = Garnet::World.new
  stage = Stage.new(world)
  physics = P::World.new
  ground = world.create(stage.root)
  b = Batch.new
  b.box(JeepneyJam.v(-60, -0.1, -20), JeepneyJam.v(60, 0, 20), Paint.toon(0xb8b0a4, Finish::Plaster, 2), ink: false)
  ground << S::Drawables3D.new(b.draws)
  # One row per pose with several people each.
  actors = [] of Tuple(Actor, Symbol, Float64)
  poses.each_with_index do |(pose, amount), row|
    4.times do |col|
      look = looks[(row * 4 + col) % looks.size]
      bp = People.blueprint(look)
      a = Actor.new(bp, Kind::Prop, world, stage.root, physics, JeepneyJam.v(col * 1.3 - 2, 0, -row * 12.0), 0_f32, movable: false, solid: false)
      a.pose = People.pose(pose, 0.37 + col * 0.21, amount)
      a.apply_pose
      actors << {a, pose, amount}
    end
    stage.look(JeepneyJam.v(2.2, 1.9, 4.2 - row * 12.0), JeepneyJam.v(0, 0.85, -row * 12.0))
    Capture.save(renderer, renderer.render(stage.frame(1280, 800)), File.join(dir, "pose-#{pose}.png"))
    stage.look(JeepneyJam.v(-2.6, 1.6, -2.6 - row * 12.0), JeepneyJam.v(0, 0.85, -row * 12.0))
    Capture.save(renderer, renderer.render(stage.frame(1280, 800)), File.join(dir, "pose-#{pose}-back.png"))
  end
  # Face close-ups in a separate row far away.
  looks.each_with_index do |look, i|
    a = Actor.new(People.blueprint(look), Kind::Prop, world, stage.root, physics, JeepneyJam.v(i * 4.0, 0, 30), 0_f32, movable: false, solid: false)
    frames = a.blueprint.frames(nil)
    hx, hy, hz, _ = frames[People::HEAD].transform(0_f32, 0.17_f32, 0_f32)
    target = JeepneyJam.v(i * 4.0 + hx, hy, 30 + hz)
    stage.look(target + JeepneyJam.v(0.35, 0.08, 0.75), target, 0.6_f32)
    Capture.save(renderer, renderer.render(stage.frame(1280, 800)), File.join(dir, "face-#{i}.png"))
    stage.look(target + JeepneyJam.v(0.9, 0.0, 2.6) + JeepneyJam.v(0, -0.7, 0), target + JeepneyJam.v(0, -0.7, 0), 0.75_f32)
    Capture.save(renderer, renderer.render(stage.frame(1280, 800)), File.join(dir, "full-#{i}.png"))
  end
  # The finish screen: the driver asleep in his lawn chair, cap over his face.
  napper = People.special(Role::Driver, dice).copy_with(hat: :face_cap)
  a = Actor.new(People.blueprint(napper), Kind::Prop, world, stage.root, physics, JeepneyJam.v(9, 0.42, 9), 0_f32, movable: false, solid: false)
  a.pose = People.pose(:lounge, 1.0)
  a.apply_pose
  stage.look(JeepneyJam.v(10.4, 1.7, 11.4), JeepneyJam.v(9, 0.95, 8.9), 0.7_f32)
  Capture.save(renderer, renderer.render(stage.frame(1280, 800)), File.join(dir, "finish-driver.png"))
  physics.close
  renderer.close
end
