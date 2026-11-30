# Close-ups of the jeepney cabin with 2, 6 and 12 riders seated, and frames
# of the boarding and coin panels at several moments, rendered large:
#   ./build tool tools/cabin_views.cr /tmp/jj-cabin-bin && /tmp/jj-cabin-bin [out_dir]
require "../game"
require "../capture"
require "garnet-platform-glfw"
require "garnet-renderer-gl"
include JeepneyJam

dir = ARGV[0]? || "/tmp/jj-cabin"
only_bench = ARGV[1]? == "bench"
Dir.mkdir_p(dir)
dice = Dice.new(11)
specials = [Role::Husband, Role::Wife, Role::Backpacker, Role::FreeSpirit, Role::Veteran].map { |r| People.special(r, dice) }
looks = specials + Array.new(10) { People.local(dice) }
blueprints = looks.map { |l| People.blueprint(l) }

# Seats looks in boarding order, alternating benches, as the Town does.
seat_order = ->(order : Array(Int32)) do
  riders = [] of Rider
  [1, -1].each do |side|
    picks = order.select { |i| (order.index(i).not_nil!.even? ? 1 : -1) == side }
    zs = Cabin.bench(picks.map { |i| Cabin.room(blueprints[i]) })
    crowd = picks.size / Cabin::PER_SIDE.to_f
    picks.each_with_index do |i, k|
      riders << Rider.new(blueprints[i], looks[i], Cabin.seat(side, zs[k], looks[i].height), Cabin.yaw(side), side,
        People.pose(:sit, 0.4 + i * 0.37, crowd), i * 0.37)
    end
  end
  riders
end
seat = ->(count : Int32) { seat_order.call((0...count).to_a) }

driver_look = People.special(Role::Driver, dice)
driver_bp = People.blueprint(driver_look)
driver = Rider.new(driver_bp, driver_look, JeepneyJam.v(0.42, 1.24 - 0.86 * driver_look.height, 0.95), 0_f32, 1,
  People.pose(:drive, 0.3, 0.0), 0.0)

Garnet::Platform::GLFWHost.open(1280, 800, "Cabin", visible: false) do |_|
  renderer = Garnet::OpenGL::Renderer.new
  lettering = Lettering.new
  atlas = SignAtlas.new(renderer, lettering, Cabin.labels)
  shoot = ->(name : String, draws : Array(G::Draw3D), eye : V, target : V, fov : Float32) do
    frame = CabinScene.frame(draws, eye, target, fov, 1280, 800, 800_f32)
    Capture.save(renderer, renderer.render(frame), File.join(dir, "#{name}.png"))
  end
  unless only_bench
  {2, 6, 12}.each do |count|
    riders = seat.call(count)
    draws = [] of G::Draw3D
    CabinScene.set(draws, 0.0, atlas)
    riders.each { |r| CabinScene.person(draws, r.blueprint, r.pose, r.position, r.yaw) }
    CabinScene.person(draws, driver.blueprint, driver.pose, driver.position, driver.yaw)
    shoot.call("cabin-#{count}-forward", draws.dup, JeepneyJam.v(0.0, 1.75, -3.2), JeepneyJam.v(0.05, 1.4, 0.9), 1.1_f32)
    shoot.call("cabin-#{count}-back", draws.dup, JeepneyJam.v(0.0, 1.75, 0.45), JeepneyJam.v(0, 1.3, -3.4), 1.1_f32)
    shoot.call("cabin-#{count}-bench", draws.dup, JeepneyJam.v(-0.42, 1.75, -1.35), JeepneyJam.v(0.7, 1.35, -1.35), 1.55_f32)
  end
  # Everyone passing a fare at full reach, and the hands they pass it with.
  draws = [] of G::Draw3D
  CabinScene.set(draws, 0.0, atlas)
  seat.call(6).each do |r|
    pose = People.pose(:pass, 0.3, r.side > 0 ? 1.0 : -1.0)
    CabinScene.person(draws, r.blueprint, pose, r.position, r.yaw)
    hand = CabinScene.hand(r.blueprint, pose, r.position, r.yaw, r.side > 0)
    Cabin.coin.each { |d| draws << G::Draw3D.new(d.mesh, M::Transform3D.new(hand).matrix * d.transform, material: d.material) }
  end
  shoot.call("cabin-pass", draws.dup, JeepneyJam.v(0.0, 2.1, -3.0), JeepneyJam.v(0.05, 1.3, 0.3), 1.1_f32)
  shoot.call("cabin-pass-side", draws.dup, JeepneyJam.v(-0.4, 1.7, -1.2), JeepneyJam.v(0.6, 1.4, -1.2), 1.5_f32)
  draws = [] of G::Draw3D
  CabinScene.set(draws, 0.0, atlas)
  CabinScene.person(draws, driver.blueprint, driver.pose, driver.position, driver.yaw)
  shoot.call("driver-area", draws.dup, JeepneyJam.v(-0.2, 1.85, -0.3), JeepneyJam.v(0.2, 1.6, 1.4), 1.0_f32)
  shoot.call("fare-box", draws.dup, JeepneyJam.v(-0.1, 2.02, 0.02), JeepneyJam.v(Cabin::TRAY.x, Cabin::TRAY.y + 0.03, Cabin::TRAY.z - 0.02), 0.85_f32)
  shoot.call("outside-rear", draws.dup, JeepneyJam.v(-1.6, 1.9, -6.5), JeepneyJam.v(0, 1.4, -2.5), 0.9_f32)

  # Panels at several ages, rendered at 3x panel size.
  scale = 3_f32
  riders = seat.call(8)
  view = CabinView.new(riders, driver, 1.0, 9.0)
  save_panel = ->(panel : CoinPanel, name : String, ages : Array(Float64)) do
    ages.each do |age|
      while panel.age < age
        panel.step(1 / 60.0)
        panel.render(renderer, view, 1_f32, atlas) if panel.age < 0.05
      end
      panel.render(renderer, view, scale, atlas)
      Capture.save(renderer, panel.texture.not_nil!, File.join(dir, "#{name}-#{(age * 10).round.to_i}.png"))
      # The panel as the HUD frames it.
      drawing = G::Drawing.record { |c| panel.draw(c, lettering, 450_f32, 330_f32, scale * 0.95_f32) }
      Capture.save(renderer, renderer.render(drawing, G::RenderTarget.new(900, 660), samples: 1), File.join(dir, "#{name}-#{(age * 10).round.to_i}-framed.png"))
    end
  end
  [{"coin-win", true}, {"coin-lose", false}].each do |(name, win)|
    save_panel.call(CoinPanel.new(win, 30, 3, -0.04_f32), name, [0.3, 0.6, 0.9, 1.3, 1.8])
  end
  # Live boarding panel from inside a real driving jeepney.
  hud = HUD.new
  live_run = Run.new(7, Difficulty::OneWay, hud)
  begin
    live_run.town.scripted = true
    live_run.town.summon(Role::Backpacker, 20, near: 22.0)
    captured = 0
    240.times do
      live_run.step(*live_run.autopilot)
      if (panel = hud.boardings.first?) && {0.15, 0.45, 0.8, 1.3, 1.8, 2.3}.any? { |t| (panel.age - t).abs < Run::STEP / 2 }
        panel.render(renderer, live_run, scale, atlas)
        Capture.save(renderer, panel.texture.not_nil!, File.join(dir, "board-live-#{(panel.age * 10).round.to_i}.png"))
        drawing = G::Drawing.record { |c| panel.draw(c, lettering, 450_f32, 330_f32, scale * 0.95_f32) }
        Capture.save(renderer, renderer.render(drawing, G::RenderTarget.new(900, 660), samples: 1), File.join(dir, "board-live-#{(panel.age * 10).round.to_i}-framed.png"))
        captured += 1
      end
      break if captured >= 6
    end
  ensure
    live_run.close
  end
  end
  # Cost of one panel frame at phone scale: draws, triangles and GPU time.
  bench = CoinPanel.new(true, 30, 3, 0_f32)
  full = CabinView.new(seat.call(12), driver, 1.0, 9.0)
  bench.step(0.5)
  draws = [] of G::Draw3D
  CabinScene.set(draws, 0.0, atlas)
  bench.compose(draws, full)
  triangles = draws.sum { |d| d.mesh.indices.size // 3 }
  tally = ->(list : Array(G::Draw3D)) { list.sum { |d| d.mesh.indices.size // 3 } }
  puts "body=#{tally.call(JeepneyModel.body.draws)} details=#{tally.call(Cabin.details)} street=#{tally.call(Cabin.street) * 3} " \
       "people=#{draws.select(&.skin).sum { |d| d.mesh.indices.size // 3 }} skinned draws=#{draws.count(&.skin)}"
  renderer.readback(bench.texture || renderer.render(CabinScene.frame(draws.dup, V.new(0, 2, -2), V.new(0, 1.5, 0), 1_f32, 320, 225, 860_f32)))
  times = [] of Float64
  40.times do |i|
    bench.step(1 / 60.0)
    t = Time.instant
    bench.render(renderer, full, 1.07_f32, atlas)
    renderer.readback(bench.texture.not_nil!)
    times << (Time.instant - t).total_milliseconds
  end
  times.sort!
  empty = CoinPanel.new(true, 30, 3, 0_f32)
  empty.step(0.5)
  bare = [] of Float64
  40.times do
    empty.step(1 / 60.0)
    t = Time.instant
    empty.render(renderer, CabinView.new, 1.07_f32, atlas)
    renderer.readback(empty.texture.not_nil!)
    bare << (Time.instant - t).total_milliseconds
  end
  bare.sort!
  t = Time.instant
  20.times { renderer.readback(empty.texture.not_nil!) }
  puts "empty cabin median=#{bare[bare.size // 2].round(2)}ms readback alone=#{((Time.instant - t).total_milliseconds / 20).round(2)}ms"
  puts "panel draws=#{draws.size} triangles=#{triangles} median=#{times[times.size // 2].round(2)}ms (render + readback, 12 riders)"
  renderer.close
end
