require "spec"
require "../kit"
require "../road"
require "../parts"
require "../actors"
require "../street"
require "../people"
require "../planner"

include JeepneyJam

private def segment_with_doors(world, index, doors)
  segment = Segment.new(index.to_i64, world.create)
  doors.each do |(s, side)|
    segment.doorways << Doorway.new(s, side, JeepneyJam.v(0, 0, 0), JeepneyJam.v(1, 0, 0), 1.2_f32, "SHOP")
  end
  segment
end

describe Planner do
  it "finds a gap wide enough for the jeepney" do
    Planner.gap?(5.0, [{-5.0, -3.0}, {2.0, 5.0}]).should be_true
    Planner.gap?(5.0, [{-5.0, -1.0}, {1.5, 5.0}]).should be_false
    Planner.gap?(5.0, [{-1.0, 1.0}]).should be_true
    Planner.gap?(4.5, [{-3.2, -1.2}, {0.4, 2.4}]).should be_false
  end

  it "picks the free line nearest the wanted one" do
    Planner.free_point(-1.6, 4.0, [{-2.5, -0.5}], 1.5).not_nil!.should eq(-4.0)
    Planner.free_point(0.0, 4.0, [{-0.5, 0.5}], 1.5).not_nil!.abs.should eq(2.0)
    Planner.free_point(0.0, 4.0, [{-4.0, -1.0}, {1.0, 4.0}], 1.5).should be_nil
    Planner.free_point(1.0, 4.0, [] of Tuple(Float64, Float64), 1.5).should eq(1.0)
  end

  it "keeps the curb clear before drop-off doorways and around hailers" do
    world = Garnet::World.new
    planner = Planner.new(Dice.new(3))
    segments = (0..12).map { |i| segment_with_doors(world, i, [{i * 40.0 + 12, 1}, {i * 40.0 + 30, -1}]) }
    segments.each { |segment| planner.plan(segment) }
    fares = segments.flat_map(&.doorways).select(&.fare)
    fares.size.should be > 4
    fares.each do |door|
      (door.s - Planner::DROP_ZONE..door.s + 4).step(1.0).each do |s|
        planner.parking_clear?(s, door.side, 2.5).should be_false
      end
      planner.pavement_clear?(door.s, door.side).should be_false
    end
    planner.hails.size.should be > 5
    planner.hails.each do |hail|
      planner.parking_clear?(hail.s, hail.side, 2.5).should be_false
      planner.pavement_clear?(hail.s, hail.side).should be_false
    end
    # Plenty of curb is still free for parked vehicles.
    free = (60..500).count { |s| planner.parking_clear?(s.to_f, 1, 2.5) }
    free.should be > 120
  end
end
