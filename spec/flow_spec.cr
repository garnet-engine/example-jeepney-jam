require "spec"
require "../game"
require "../flow"
require "../comic"
require "../intro"
require "../tutorial"
require "../records"
require "../outro"
require "../depart"

include JeepneyJam

private def frames(seconds : Float64) : Int32
  (seconds / Run::STEP).round.to_i
end

# Drives a tutorial like the app does: frame updates, then fixed steps
# with the tutorial's inputs, continuing each caption after a moment.
private def play(run : Run, tutorial : Tutorial, seconds : Float64, continue = true, read = 0.0) : Nil
  reading = 0.0
  frames(seconds).times do
    tutorial.update(Run::STEP)
    steer, swing = tutorial.inputs
    run.step(steer, swing)
    tutorial.observe(run.events)
    if continue && tutorial.waiting?
      reading += Run::STEP
      if reading >= read
        tutorial.next
        reading = 0.0
      end
    end
    break if tutorial.done?
  end
end

describe Difficulty do
  it "puts no auto-steer between one-way and two-way traffic" do
    Difficulty.values.should eq([Difficulty::OneWay, Difficulty::NoAssist, Difficulty::TwoWay])
    Difficulty::NoAssist.assist?.should be_false
    Difficulty::OneWay.assist?.should be_true
    Difficulty::TwoWay.assist?.should be_true
    Difficulty::NoAssist.oncoming?.should be_false
    Difficulty::TwoWay.oncoming?.should be_true
    Difficulty.values.map(&.label).should eq(["ONE-WAY", "NO AUTO-STEER", "TWO-WAY"])
    Difficulty.parse("NoAssist").should eq(Difficulty::NoAssist)
  end

  it "keys records by name, so existing records stay valid" do
    Records.key(Difficulty::OneWay).should eq("OneWay-#{Ledger::GOAL}")
    Records.key(Difficulty::TwoWay).should eq("TwoWay-#{Ledger::GOAL}")
    Records.key(Difficulty::NoAssist).should eq("NoAssist-#{Ledger::GOAL}")
    path = File.tempname("jj-records", ".json")
    File.write(path, {"OneWay-#{Ledger::GOAL}" => 140.5, "TwoWay-#{Ledger::GOAL}" => 201.0}.to_json)
    records = Records.new(path)
    records.best(Difficulty::OneWay).should eq(140.5)
    records.best(Difficulty::TwoWay).should eq(201.0)
    records.best(Difficulty::NoAssist).should be_nil
    records.submit(Difficulty::NoAssist, 180.0).should be_true
    Records.new(path).best(Difficulty::NoAssist).should eq(180.0)
    Records.new(path).best(Difficulty::OneWay).should eq(140.5)
  ensure
    path.try { |p| File.delete?(p) }
  end

  it "doesn't remember the tutorial while REMEMBER_TUTORIAL is off" do
    path = File.tempname("jj-records", ".json")
    records = Records.new(path)
    records.mark_tutorial_seen
    Records.new(path).tutorial_seen?.should eq(Records::REMEMBER_TUTORIAL)
  ensure
    path.try { |p| File.delete?(p) }
  end
end

describe Drive do
  it "only follows the road's bends with the auto-steer" do
    offsets = [true, false].map do |assist|
      road = Road.new(5)
      drive = Drive.new(road)
      drive.assist = assist
      worst = 0.0
      frames(25.0).times do
        drive.step(Run::STEP, road)
        worst = {worst, drive.lateral.abs}.max
      end
      worst
    end
    offsets[0].should be < 2.5
    offsets[1].should be > offsets[0] + 1.5
  end
end

describe Run do
  it "splices the fixed home stretch into the road ahead, yard and all" do
    run = Run.new(7, Difficulty::OneWay, HUD.new)
    run.home_s.should eq(0.0)
    run.drive.s.should eq(Street::CRASH_S)
    # The home stretch is straight and of fixed width.
    road = run.road
    {10.0, 200.0, Road::HOME_LENGTH - 1}.each do |s|
      road.at(s).curvature.should eq(0.0)
      road.half_width(s).should eq(Road::HOME_WIDTH / 2)
    end
    600.times { run.step(*run.autopilot) }
    home = ((run.drive.s + 45) / Segment::LENGTH).ceil * Segment::LENGTH
    before = road.at(home - Road::LEAD - 1)
    run.splice_home(home)
    run.open_home
    run.home_s.should eq(home)
    # The road before the lead-in keeps its shape; the home stretch is straight.
    road.at(home - Road::LEAD - 1).x.should be_close(before.x, 1e-6)
    road.at(home).curvature.should eq(0.0)
    road.half_width(home + 100).should eq(Road::HOME_WIDTH / 2)
    # The yard sits beside it, facing the road.
    origin, yaw = run.yard_pose(home)
    run.yard.origin.should eq(origin)
    run.yard.yaw.should eq(yaw)
    # Its segments are the baked ones, moved into place: the same doorways
    # at the same distances along their home stretch.
    index = (home / Segment::LENGTH).to_i64 + 3
    segment = run.segments[index]? || run.street.build(index)
    baked = Street.home(nil)[3]
    segment.doorways.map(&.name).should eq(baked.doorways.map(&.name))
    segment.doorways.map { |d| (d.s - home).round(3) }.should eq(baked.doorways.map { |d| d.s.round(3) })
    run.close
  end
end

# Every pose's body outline (7 m by 2.1 m round its centre, in the yard's
# frame) against the yard's walls and props: the closest any corner or
# edge comes, negative when they overlap.
private def clearance(yard : Yard, poses : Array(Tuple(V, Float64))) : Tuple(Float64, String)
  worst, what = Float64::MAX, ""
  turn = JeepneyJam.yaw(-yard.yaw)
  poses.each_with_index do |(center, heading), n|
    local = turn.rotate(center - yard.origin)
    c = {x: local.x.to_f64, z: local.z.to_f64}
    h = heading - yard.yaw
    f = {::Math.sin(h), ::Math.cos(h)}
    l = {::Math.cos(h), -::Math.sin(h)}
    # Points round the outline, every 0.25 m.
    outline = [] of Tuple(Float64, Float64)
    (-14..14).each do |i|
      a = i * 0.25
      {-1.05, 1.05}.each { |b| outline << {c[:x] + f[0] * a + l[0] * b, c[:z] + f[1] * a + l[1] * b} }
    end
    (-4..4).each do |j|
      b = j * 0.2625
      {-3.5, 3.5}.each { |a| outline << {c[:x] + f[0] * a + l[0] * b, c[:z] + f[1] * a + l[1] * b} }
    end
    inside = ->(x : Float64, z : Float64) do
      dx, dz = x - c[:x], z - c[:z]
      (dx * f[0] + dz * f[1]).abs <= 3.5 && (dx * l[0] + dz * l[1]).abs <= 1.05
    end
    yard.obstacles.each_with_index do |(at, r), k|
      d = outline.min_of { |(x, z)| ::Math.sqrt((x - at.x) ** 2 + (z - at.z) ** 2) } - r
      d = -1.0 if inside.call(at.x.to_f64, at.z.to_f64)
      worst, what = d, "obstacle #{k} at pose #{n}" if d < worst
    end
    yard.walls.each_with_index do |(a, b), k|
      outline.each do |(x, z)|
        ax, az, bx, bz = a.x.to_f64, a.z.to_f64, b.x.to_f64, b.z.to_f64
        t = (((x - ax) * (bx - ax) + (z - az) * (bz - az)) / ((bx - ax) ** 2 + (bz - az) ** 2)).clamp(0.0, 1.0)
        d = ::Math.sqrt((x - ax - t * (bx - ax)) ** 2 + (z - az - t * (bz - az)) ** 2)
        worst, what = d, "wall #{k} at pose #{n}" if d < worst
      end
    end
  end
  {worst, what}
end

describe Outro do
  it "parks clear of the yard and drives back out without touching anything" do
    run = Run.new(7, Difficulty::OneWay, HUD.new)
    300.times { run.step(*run.autopilot) }
    Outro.new(run)
    run.open_home
    yard = run.yard
    yard.build(Float64::MAX)
    gap, what = clearance(yard, [{yard.world(Yard::PARK), yard.heading(Yard::PARK_YAW.to_f64)}])
    gap.should be > 0.15, "parked within #{gap.round(2)} m of #{what}"
    out, what = clearance(yard, Departure.new(run, yard, to_title: false).poses)
    out.should be > 0.15, "the way out comes within #{out.round(2)} m of #{what}"
    run.close
  end

  it "drives on down the road until the camera is in the sky, then is parked" do
    run = Run.new(7, Difficulty::OneWay, HUD.new)
    300.times { run.step(*run.autopilot) }
    outro = Outro.new(run)
    start = run.drive.s
    until outro.time >= Outro::SKY_AT + Outro::SKY_UP - 0.05
      outro.step(Run::STEP)
      run.step(0.0, 0.0)
      outro.update(Run::STEP)
      outro.parked?.should be_false
    end
    (run.drive.s - start).should be > 40
    10.times do
      outro.step(Run::STEP)
      run.step(0.0, 0.0)
      outro.update(Run::STEP)
    end
    outro.parked?.should be_true
    outro.step(Run::STEP)
    run.step(0.0, 0.0)
    parked = run.yard.world(Yard::PARK)
    (run.drive.center - parked).length.should be < 0.1
    run.close
  end

  it "cues the sky once, though the app takes the cue away" do
    run = Run.new(7, Difficulty::OneWay, HUD.new)
    300.times { run.step(*run.autopilot) }
    outro = Outro.new(run)
    skies = 0
    until outro.time >= Outro::SKY_AT + Outro::SKY_UP + 1.0
      outro.step(Run::STEP)
      run.step(0.0, 0.0)
      outro.update(Run::STEP)
      # As App#cues does after starting the finish loops.
      skies += outro.cues.count(:sky)
      outro.cues.reject! { |c| c == :sky }
    end
    skies.should eq(1)
    run.close
  end

  it "keeps the swinging camera inside the street and clear of building walls from any lane" do
    [-3.5, 0.0, 3.5].each do |lane|
      # Start on the generated (windy/curved) road beyond the home stretch.
      run = Run.new(7, Difficulty::OneWay, HUD.new, start: Road::HOME_LENGTH + 160.0)
      s0 = run.drive.s
      hw0 = run.road.half_width(s0)
      clamped = lane.clamp(-hw0 + 1.2, hw0 - 1.2)
      pt = run.road.point(s0, clamped)
      run.drive.place(pt.x.to_f64, pt.z.to_f64, run.road.at(s0).heading, 16.0, run.road)
      run.stage.follow(run.drive, run.road, Run::STEP, snap: true)

      outro = Outro.new(run)
      prev_eye : V? = nil
      while outro.time < Outro::SKY_AT + Outro::SKY_UP - 0.05
        outro.step(Run::STEP)
        run.step(0.0, 0.0)
        outro.update(Run::STEP)
        eye = run.stage.shown_eye
        es, elat = run.road.project(eye.x.to_f64, eye.z.to_f64, run.drive.s)
        hw = run.road.half_width(es)
        # Building facades sit at hw + 2.6 (with cantilevers/awnings down to ~hw + 1.4).
        if outro.time >= 2.6 && outro.time < 3.6
          elat.abs.should be <= hw + 0.65, "lane=#{lane} t=#{outro.time.round(2)} elat=#{elat.round(2)} hw=#{hw.round(2)}"
        else
          elat.abs.should be <= hw + 1.45, "lane=#{lane} t=#{outro.time.round(2)} elat=#{elat.round(2)} hw=#{hw.round(2)}"
        end
        # Never clip into the jeepney body or jump discontinuously.
        (eye - (run.drive.center + JeepneyJam.v(0, 1.3, 0))).length.should be > 2.2
        if prev = prev_eye
          (eye - prev).length.should be < 2.2, "camera jumped at lane=#{lane} t=#{outro.time.round(2)}"
        end
        prev_eye = eye
      end
      run.close
    end
  end
end

describe TitleScreen do
  it "pre-places the crash obstacles ahead of time so nothing pops in on impact" do
    run = Run.new(7, Difficulty::TwoWay, HUD.new)
    300.times { run.step(*run.autopilot) }
    outro = Outro.new(run)
    until outro.settled?
      outro.step(Run::STEP)
      run.step(0.0, 0.0)
      outro.update(Run::STEP)
    end
    yard = outro.yard.not_nil!
    departure = Departure.new(run, yard, to_title: true)
    crash_s = run.home_s + Street::CRASH_S

    # Advance past the sky swap while the jeepney is still back at the yard.
    until departure.time >= Departure::SKY_UP + 0.2
      steer, swing = departure.step(Run::STEP)
      run.step(steer, swing)
      departure.update(Run::STEP)
    end
    run.drive.s.should be < crash_s - 40.0

    # All crash stalls, props and vehicles must already sit on the road ahead.
    near_stalls = run.town.stalls.count { |site| (site.s - crash_s).abs < 18.0 }
    near_traffic = run.town.traffic.count { |t| t.parked && (t.s - crash_s).abs < 10.0 }
    near_stalls.should be >= Stalls::KINDS.size + 2
    near_traffic.should be >= 3

    # Drive up to the pre-placed crash until Departure hands off to TitleScreen.
    frames(20.0).times do
      break if departure.done?
      steer, swing = departure.step(Run::STEP)
      run.step(steer, swing)
      departure.update(Run::STEP)
    end
    departure.done?.should be_true
    (run.drive.s - crash_s).abs.should be < 3.0

    stalls_before = run.town.stalls.size
    props_before = run.town.props.size
    traffic_before = run.town.traffic.size
    people_before = run.town.people.size

    title = TitleScreen.new
    title.adopt(run, departure.drift_side)

    # Zero new obstacles should pop into existence on the collision frame.
    run.town.stalls.size.should eq(stalls_before)
    run.town.props.size.should eq(props_before)
    run.town.traffic.size.should eq(traffic_before)
    run.town.people.size.should eq(people_before)
    # And the pre-placed obstacles near the crash spot were actually smashed.
    run.town.stalls.count { |site| !site.actor.intact? && (site.s - crash_s).abs < 20.0 }.should be >= 5
    run.town.traffic.count { |t| !t.actor.intact? && (t.s - crash_s).abs < 15.0 }.should be >= 2
    title.close
  end
end

describe Flow do
  it "goes from the title through the picker, intro and tutorial into play, then home" do
    flow = Flow.new
    flow.mode.title?.should be_true
    flow.play
    flow.mode.picker?.should be_true
    flow.back
    flow.mode.title?.should be_true
    flow.play
    flow.pick(Difficulty::NoAssist)
    flow.go
    flow.mode.intro?.should be_true
    flow.difficulty.should eq(Difficulty::NoAssist)
    flow.tutorial?.should be_true
    flow.intro_done?.should be_false
    flow.advance(Flow::INTRO)
    flow.intro_done?.should be_true
    flow.after_intro
    flow.mode.tutorial?.should be_true
    flow.control?.should be_false
    flow.control
    flow.mode.running?.should be_true
    flow.control?.should be_true
    flow.tutorial_seen?.should be_true
    flow.pause
    flow.mode.paused?.should be_true
    flow.resume
    flow.finished
    flow.mode.outro?.should be_true
    flow.driving?.should be_true
    flow.parked
    flow.mode.finish?.should be_true
    flow.again
    flow.mode.finish?.should be_true
    flow.leave
    flow.mode.leaving?.should be_true
    flow.driving?.should be_true
    flow.again
    flow.mode.running?.should be_true
    flow.finished
    flow.parked
    flow.leave
    flow.to_title
    flow.mode.title?.should be_true
  end

  it "skips the tutorial from the intro or the tutorial itself" do
    flow = Flow.new
    flow.play
    flow.go
    flow.skip
    flow.tutorial?.should be_false
    flow.advance(Flow::INTRO)
    flow.after_intro
    flow.mode.running?.should be_true

    flow = Flow.new
    flow.play
    flow.go
    flow.advance(Flow::INTRO)
    flow.after_intro
    flow.mode.tutorial?.should be_true
    flow.skip
    flow.mode.running?.should be_true
  end

  it "plays the tutorial once seen only when asked, and never on a direct start" do
    flow = Flow.new
    flow.tutorial_seen = true
    flow.play
    flow.go
    flow.tutorial?.should be_false
    flow.to_title
    flow.play(tutorial: true)
    flow.go
    flow.tutorial?.should be_true
    flow.to_title
    flow.start(Difficulty::TwoWay)
    flow.mode.running?.should be_true
    flow.tutorial?.should be_false
  end
end

describe Tutorial do
  it "freezes on captions, and a skip hands over a clean run" do
    run = Run.new(7, Difficulty::OneWay, HUD.new)
    run.ledger.grant(40)
    tutorial = Tutorial.new(run)
    run.town.scripted.should be_true
    play(run, tutorial, 3.0, continue: false)
    tutorial.waiting?.should be_true
    tutorial.card.not_nil!.title.should eq("STEER")
    run.time_scale.should be < Run::FROZEN
    s = run.drive.s
    10.times { run.step(0.0, 0.0) }
    run.drive.s.should eq(s)
    # Skip: what the app does when ESC or SKIP is pressed.
    run.begin_play
    run.time_scale.should eq(1.0)
    run.ledger.pesos.should eq(0)
    run.ledger.elapsed.should eq(0.0)
    run.town.riders.should be_empty
    run.town.scripted.should be_false
    run.step(0.0, 0.0)
    run.drive.s.should be > s
    run.close
  end

  it "plays through every beat on the real street" do
    run = Run.new(7, Difficulty::OneWay, HUD.new)
    tutorial = Tutorial.new(run)
    play(run, tutorial, 150.0)
    tutorial.done?.should be_true
    shown = tutorial.shown
    ["STEER", "SOMEONE'S HAILING!", "SWING THE BACK", "DROP OFF", "LET GO ON THE GREEN!",
     "EVERY HIT COSTS", "SPECIAL RIDERS"].each { |title| shown.should contain(title) }
    # One pickup and one drop-off, rewound to show every outcome, success last.
    pickups = shown.select { |t| {"TOO FAR!", "TOO CLOSE!", "BAYAD PO!"}.includes?(t) }
    pickups.should eq(["TOO FAR!", "TOO CLOSE!", "BAYAD PO!"])
    throws = shown.select { |t| {"KA-CHING!", "BLAM!", "PERFECT!"}.includes?(t) }
    throws.should eq(["KA-CHING!", "BLAM!", "PERFECT!"])
    shown.count("SOMEONE'S HAILING!").should eq(1)
    shown.count("LET GO ON THE GREEN!").should eq(1)
    tutorial.rewinds.should eq(4)
    shown.last.should start_with("REACH")
    run.close
  end

  it "only rewinds after a take has played, however long the captions are read" do
    run = Run.new(7, Difficulty::OneWay, HUD.new)
    tutorial = Tutorial.new(run)
    play(run, tutorial, 600.0, read: 15.0)
    tutorial.done?.should be_true
    shown = tutorial.shown
    shown.select { |t| {"TOO FAR!", "TOO CLOSE!", "BAYAD PO!"}.includes?(t) }.should eq(["TOO FAR!", "TOO CLOSE!", "BAYAD PO!"])
    shown.select { |t| {"KA-CHING!", "BLAM!", "PERFECT!"}.includes?(t) }.should eq(["KA-CHING!", "BLAM!", "PERFECT!"])
    tutorial.rewinds.should eq(4)
    shown.join(" ").downcase.should_not contain("rewind")
    run.close
  end
end
