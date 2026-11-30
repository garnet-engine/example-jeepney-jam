require "spec"
require "../game"

include JeepneyJam

# Stands in for the GPU: counts renders and hands back a blank texture.
private class FakeRenderer
  getter frames = [] of G::Frame3D

  def render(frame : G::Frame3D) : G::Texture
    @frames << frame
    G::Texture.new(G::Image.new(1, 1, Bytes[0, 0, 0, 255]))
  end
end

private def riders(count : Int32) : Array(Tuple(Look, Blueprint))
  dice = Dice.new(5)
  looks = [Role::Husband, Role::Wife, Role::Backpacker, Role::FreeSpirit, Role::Veteran].map { |r| People.special(r, dice) }
  looks += Array.new(12) { People.local(dice) }
  looks.first(count).map { |l| {l, People.blueprint(l)} }
end

# Centres and widths on each bench for `count` riders boarding alternately.
private def benches(count : Int32) : Array(Array(Tuple(Float32, Float32)))
  people = riders(count)
  [0, 1].map do |side|
    widths = people.each_with_index.select { |(_, i)| i % 2 == side }.map { |((_, bp), _)| Cabin.room(bp) }.to_a
    Cabin.bench(widths).zip(widths)
  end
end

private def view(count : Int32) : CabinView
  people = riders(count)
  list = people.map_with_index do |(look, bp), i|
    side = i.even? ? 1 : -1
    Rider.new(bp, look, Cabin.seat(side, -2.8_f32 + (i // 2) * 0.62_f32, look.height), Cabin.yaw(side), side, People.pose(:sit, 0.0, 0.5), 0.0)
  end
  CabinView.new(list)
end

describe Cabin do
  it "spreads a few riders out and closes the gaps as more get on" do
    spacings = (2..6).map do |n|
      zs = Cabin.bench(Array.new(n) { Cabin::ROOM })
      (zs[0] - zs[1]).to_f
    end
    spacings.each_cons_pair { |a, b| b.should be < a }
    Cabin.bench([Cabin::ROOM]).first.should be_close((Cabin::BENCH_FRONT + Cabin::BENCH_BACK) / 2, 0.001)
  end

  it "packs a full jeepney shoulder to shoulder without anyone overlapping" do
    benches(12).each do |bench|
      bench.size.should eq(Cabin::PER_SIDE)
      bench.each_cons_pair do |(z0, w0), (z1, w1)|
        gap = (z0 - z1) - (w0 + w1) / 2
        gap.should be >= -0.001
        gap.should be < 0.12
      end
      bench.each do |(z, w)|
        (z + w / 2).should be <= Cabin::BENCH_FRONT + 0.001
        (z - w / 2).should be >= Cabin::BENCH_BACK - 0.001
      end
    end
  end

  it "gives the big husband more room than his wife" do
    dice = Dice.new(1)
    husband = Cabin.room(People.blueprint(People.special(Role::Husband, dice)))
    wife = Cabin.room(People.blueprint(People.special(Role::Wife, dice)))
    husband.should be > wife
    {husband, wife}.each { |w| w.should be_close(0.55, 0.12) }
  end

  it "squeezes everyone in proportionally when they need more than the bench" do
    zs = Cabin.bench(Array.new(8) { 0.6_f32 })
    (zs.first + 0.3 * Cabin::BENCH / 4.8).should be_close(Cabin::BENCH_FRONT, 0.001)
    (zs[0] - zs[1]).should be_close(Cabin::BENCH / 8, 0.001)
  end

  it "letters every cabin sign" do
    Cabin.labels.should contain("GOD BLESS OUR TRIP")
    Cabin.labels.should contain("BAYAD PO")
    Cabin.labels.should contain("FARE MATRIX")
  end
end

describe CoinPanel do
  it "passes the fare back to front along the benches" do
    chain = CoinPanel.chain(view(8).riders)
    chain.size.should be >= 3
    chain.each_cons_pair { |a, b| b.position.z.should be > a.position.z }
    CoinPanel.chain([] of Rider).should be_empty
  end

  it "renders while showing, only when it has moved on, then finishes" do
    renderer = FakeRenderer.new
    panel = CoinPanel.new(true, 30, 3, 0_f32)
    v = view(6)
    panel.step(1 / 60.0)
    panel.render(renderer, v, 1_f32, nil)
    panel.render(renderer, v, 1_f32, nil)
    renderer.frames.size.should eq(1)
    frame = renderer.frames.first
    frame.target.width.should eq(300)
    frame.target.height.should eq(210)
    # Inked at the screen's line weight, not the small target's.
    frame.outline_scale.should be_close(1.0, 0.001)
    panel.arrive.should be > 0.3
    panel.arrived?.should be_false
    steps = 0
    until panel.done?
      panel.step(1 / 60.0)
      panel.render(renderer, v, 1_f32, nil)
      steps += 1
      raise "panel never finished" if steps > 400
    end
    panel.arrived?.should be_true
    panel.life.should be <= 3.0
    renderer.frames.size.should eq(steps + 1)
  end

  it "throws the coins from the back when nobody is aboard to pass them" do
    renderer = FakeRenderer.new
    panel = CoinPanel.new(false, 20, 2, 0_f32)
    panel.step(0.01)
    panel.render(renderer, CabinView.new, 1_f32, nil)
    panel.passers.should be_empty
    panel.times.size.should eq(2)
  end
end

describe HUD do
  it "stacks at most two coin panels and two boarding panels and clears them when done" do
    hud = HUD.new
    3.times { |i| hud.coins(true, 10 * (i + 1), i + 1) }
    hud.panels.size.should eq(HUD::MAX_COIN_PANELS)
    hud.panels.first.amount.should eq(20)
    physics = P::World.new
    world = Garnet::World.new
    begin
      3.times do |i|
        look = People.local(Dice.new(i))
        bp = People.blueprint(look)
        actor = Actor.new(bp, Kind::Person, world, world.create, physics, V.new, 0_f32, solid: false)
        person = Person.new(look, bp, actor, :seated, 0.0, 0.0)
        hud.board(person, 1, i + 1)
      end
      hud.boardings.size.should eq(HUD::MAX_BOARD_PANELS)
      300.times { hud.step(1 / 60.0, 0) }
      hud.panels.should be_empty
      hud.boardings.should be_empty
    ensure
      physics.close
    end
  end

  it "names special riders as they get on" do
    BoardPanel.caption(Role::Backpacker, 3, 1)[0].should eq("BACKPACKER!")
    BoardPanel.caption(Role::Wife, 3, 1)[0].should eq("THE COUPLE!")
    BoardPanel.caption(Role::Local, 10, 1)[0].should eq("USOG PO!")
  end
end

describe BoardPanel do
  it "has riders leap to catch the rear handrails, climb in under the roof, and sit down" do
    hud = HUD.new
    run = Run.new(7, Difficulty::OneWay, hud)
    begin
      run.town.scripted = true
      rider = run.town.summon(Role::Husband, 20, near: 22.0).not_nil!
      seen_states = Set(Symbol).new
      caught_hands = nil.as(Tuple(V, V)?)
      max_doorway_head_y = -Float32::MAX
      opened_during_dive = false

      300.times do
        run.step(*run.autopilot)
        seen_states << rider.state
        opened_during_dive = true if rider.state == :dive && !hud.boardings.empty?
        if rider.state == :board && caught_hands.nil?
          left = CabinScene.hand(rider.blueprint, rider.actor.pose, rider.actor.position, rider.actor.yaw, true)
          right = CabinScene.hand(rider.blueprint, rider.actor.pose, rider.actor.position, rider.actor.yaw, false)
          caught_hands = {left, right}
        end
        if rider.state == :board
          if head = run.local_head(rider)
            max_doorway_head_y = {max_doorway_head_y, head.y}.max if -3.55_f32 < head.z < -3.15_f32
          end
        end
        break if rider.state == :seated && seen_states.includes?(:board)
      end

      seen_states.should contain(:dive)
      seen_states.should contain(:board)
      seen_states.should contain(:seated)
      opened_during_dive.should be_true
      # Hands reach the rear chrome grab bars (x = ±0.56, y = 0.9..2.2, z = -3.52).
      left, right = caught_hands.not_nil!
      left.x.should be_close(0.56, 0.35)
      right.x.should be_close(-0.56, 0.35)
      left.z.should be_close(-3.52, 0.35)
      right.z.should be_close(-3.52, 0.35)
      (0.9_f32..2.2_f32).should contain(left.y)
      (0.9_f32..2.2_f32).should contain(right.y)
      # Even the tall Husband ducks under the 2.10 m rear header bar.
      max_doorway_head_y.should be < 2.0_f32
    ensure
      run.close
    end
  end

  it "renders from an interior camera inside the live driving jeepney" do
    hud = HUD.new
    run = Run.new(7, Difficulty::OneWay, hud)
    renderer = FakeRenderer.new
    begin
      run.town.scripted = true
      rider = run.town.summon(Role::Backpacker, 20, near: 22.0).not_nil!
      panel = nil.as(BoardPanel?)
      200.times do
        run.step(*run.autopilot)
        if p = hud.boardings.first?
          panel = p
          break if rider.state == :board
        end
      end
      panel = panel.not_nil!
      panel.person.should be(rider)

      panel.render(renderer, run, 1_f32, nil)
      panel.render(renderer, run, 1_f32, nil)
      renderer.frames.size.should eq(1)
      frame1 = renderer.frames.first
      frame1.target.width.should eq(300)
      frame1.target.height.should eq(210)
      frame1.outline_scale.should be_close(1.0, 0.001)
      frame1.shadow.should be_nil
      # Camera sits inside the actual driving jeepney in world space.
      shell_inv = run.stage.world_transform(run.shell).inverse_affine_3d?.not_nil!
      lx, ly, lz, _ = shell_inv.transform(frame1.eye.x, frame1.eye.y, frame1.eye.z)
      lx.abs.should be < 0.4_f32
      (1.6_f32..2.3_f32).should contain(ly)
      (-3.0_f32..0.6_f32).should contain(lz)

      # As the jeepney drives further down the road, the panel camera moves with it.
      pos1 = run.drive.center
      20.times { run.step(*run.autopilot) }
      panel.render(renderer, run, 1_f32, nil)
      renderer.frames.size.should eq(2)
      frame2 = renderer.frames.last
      (run.drive.center - pos1).length.should be > 3.0_f32
      (frame2.eye - frame1.eye).length.should be > 2.5_f32
      # Main exterior scene still retains its shadow map after panel extraction.
      run.stage.frame(320, 200).shadow.should_not be_nil
    ensure
      run.close
    end
  end
end
