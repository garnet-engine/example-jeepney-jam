# Close-up renders of the finish screen's napping driver and his chair:
#   CRYSTAL_CACHE_DIR=/tmp/jj-chars-cache ./build tool tools/finish_view.cr /tmp/jj-finish-bin && /tmp/jj-finish-bin [out_dir]
require "../game"
require "../app"
require "../capture"
require "garnet-platform-glfw"
require "garnet-renderer-gl"
include JeepneyJam

dir = ARGV[0]? || "/tmp/jj-finish"
Dir.mkdir_p(dir)
Garnet::Platform::GLFWHost.open(1280, 800, "Finish", visible: false) do |_|
  renderer = Garnet::OpenGL::Renderer.new
  finish = FinishScreen.new(Ledger.new, Difficulty::TwoWay, nil, false)
  10.times { finish.update(1.0 / 60) }
  stage = finish.stage
  at = JeepneyJam.v(-1.0, 0.6, 0.4)
  {
    {"side", JeepneyJam.v(0.9, 0.75, 0.45), at},
    {"front", JeepneyJam.v(-1.0, 0.95, 2.4), at},
    {"three-quarter", JeepneyJam.v(0.4, 1.1, 2.0), at},
    {"other-side", JeepneyJam.v(-2.9, 0.75, 0.45), at},
    {"under", JeepneyJam.v(0.2, 0.2, 1.4), JeepneyJam.v(-1.0, 0.45, 0.4)},
  }.to_a.concat([
    {"rest", FinishScreen.shot(0.0)[0], FinishScreen.shot(0.0)[1]},
    {"wide-street", JeepneyJam.v(2.0, 4.0, 14.0), JeepneyJam.v(-1.0, 1.5, -4.0)},
    {"wide-house", JeepneyJam.v(6.0, 3.0, 2.0), JeepneyJam.v(-10.0, 2.5, -8.0)},
    {"wide-back", JeepneyJam.v(-4.0, 2.2, 4.0), JeepneyJam.v(6.0, 2.5, -10.0)},
    {"overview", JeepneyJam.v(4.0, 16.0, 16.0), JeepneyJam.v(-1.0, 0.0, -3.0)},
  ]).each do |(name, eye, target)|
    stage.look(eye, target)
    Capture.save(renderer, renderer.render(stage.frame(1280, 800)), File.join(dir, "#{name}.png"))
  end
  # The rooster mid-strut and pecking.
  12.times do |i|
    8.times { finish.update(1.0 / 60) }
    c = finish.yard.world(JeepneyJam.v(-2.0, 0.3, 1.7))
    stage.look(c + JeepneyJam.v(1.6, 0.6, 1.6), c, 0.6_f32)
    Capture.save(renderer, renderer.render(stage.frame(640, 400)), File.join(dir, "chicken-#{i.to_s.rjust(2, '0')}.png"))
  end
  finish.close
  renderer.close
end
