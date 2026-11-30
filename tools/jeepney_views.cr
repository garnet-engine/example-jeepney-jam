require "../lineup"
require "../jeepney_model"
include JeepneyJam

def tris(draws)
  draws.sum { |d| d.mesh.indices.size // 3 }
end
body = JeepneyModel.body
bd = body.draws
wd = JeepneyModel.wheel.draws
puts "body tris: #{tris(bd)}  wheel tris: #{tris(wd)} x4  total: #{tris(bd) + 4 * tris(wd)}  items: #{body.items.size} colliders: #{body.colliders.size}"
if ARGV[0]? == "count"
  base = {:box => 12, :cylinder => 56, :sphere => 192, :wedge => 8}
  stats = Hash(String, Int32).new(0)
  body.items.each { |i| stats["#{i.shape}#{i.ink ? "+ink" : ""}"] += base[i.shape] * (i.ink ? 2 : 1) }
  stats.to_a.sort_by { |(_, t)| -t }.each { |(k, t)| puts "  #{k}: #{t}" }
  exit
end

dir = ARGV[0]? || "/tmp/jj-jeep-views"
Dir.mkdir_p(dir)
Garnet::Platform::GLFWHost.open(1280, 800, "Jeep", visible: false) do |_|
  renderer = Garnet::OpenGL::Renderer.new
  world = Garnet::World.new
  stage = Stage.new(world)
  ground = world.create(stage.root)
  b = Batch.new
  b.box(JeepneyJam.v(-60, -0.1, -40), JeepneyJam.v(60, 0, 40), Paint.toon(0xb8b0a4, Finish::Plaster, 2), ink: false)
  ground << S::Drawables3D.new(b.draws)
  jeep = world.create(stage.root)
  world.create(jeep) << S::Drawables3D.new(bd)
  JeepneyModel.wheel_positions.each do |position|
    w = world.create(jeep)
    w << S::Transform3D.new(position: position)
    world.create(w) << S::Drawables3D.new(wd)
  end
  views = [
    {"front-quarter", JeepneyJam.v(3.2, 2.0, 7.0), JeepneyJam.v(0, 1.3, 1.5)},
    {"front", JeepneyJam.v(0, 1.6, 7.5), JeepneyJam.v(0, 1.2, 2)},
    {"side", JeepneyJam.v(9.0, 1.8, -0.3), JeepneyJam.v(0, 1.3, -0.3)},
    {"rear-quarter", JeepneyJam.v(-3.5, 2.6, -8.0), JeepneyJam.v(0, 1.3, -2)},
    {"chase", JeepneyJam.v(0, 4.8, -9.5), JeepneyJam.v(0, 1.5, 1)},
    {"top", JeepneyJam.v(4, 7.5, 2), JeepneyJam.v(0, 2, -0.5)},
    {"wheel", JeepneyJam.v(3.0, 1.0, 4.2), JeepneyJam.v(0.9, 0.6, 2.7)},
  ]
  views.each do |(name, eye, target)|
    stage.look(eye, target)
    Capture.save(renderer, renderer.render(stage.frame(1280, 800)), File.join(dir, "#{name}.png"))
  end
  renderer.close
end
