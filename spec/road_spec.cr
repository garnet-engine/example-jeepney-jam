require "spec"
require "../kit"
require "../road"

describe JeepneyJam::Road do
  it "reproduces the same road from the same seed" do
    a = JeepneyJam::Road.new(42)
    b = JeepneyJam::Road.new(42)
    c = JeepneyJam::Road.new(43)
    {a, b, c}.each(&.grow(3000.0))
    a.at(2500.0).should eq(b.at(2500.0))
    a.at(2500.0).x.should_not eq(c.at(2500.0).x)
  end

  it "alternates straight and windy stretches within drivable curvature and width" do
    road = JeepneyJam::Road.new(7)
    road.grow(6000.0)
    road.changes.map(&.[1]).uniq.size.should eq(2)
    road.changes.size.should be > 10
    s = 0.0
    while s < 6000
      sample = road.at(s)
      sample.curvature.abs.should be <= JeepneyJam::Road::MAX_CURVATURE + 1e-9
      sample.width.should be >= 8.9
      sample.width.should be <= 12.1
      sample.heading.abs.should be < 1.4
      s += 5
    end
  end

  it "keeps making forward progress without looping back" do
    road = JeepneyJam::Road.new(99)
    previous = -1.0e9
    (0..40).each do |i|
      z = road.at(i * 200.0).z
      z.should be > previous - 60
      previous = z
    end
    road.at(8000.0).z.should be > 3000
  end

  it "projects world points back onto the road" do
    road = JeepneyJam::Road.new(5)
    p = road.point(812.0, 2.5)
    s, lateral = road.project(p.x.to_f64, p.z.to_f64, 800.0)
    s.should be_close(812.0, 0.2)
    lateral.should be_close(2.5, 0.05)
    road.trim(700.0)
    road.first_s.should be <= 700.0
    road.at(812.0).s.should eq(812.0)
  end

  it "raises surface elevation onto the sidewalk past the curb" do
    road = JeepneyJam::Road.new(7, home: true)
    hw = road.half_width(100.0)
    road.surface_height(100.0, 0.0).should eq(0.0)
    road.surface_height(100.0, hw - 0.1).should eq(0.0)
    road.surface_height(100.0, hw + 0.5).should eq(JeepneyJam::Road::SIDEWALK_HEIGHT)
    road.surface_height(100.0, -(hw + 1.4)).should eq(JeepneyJam::Road::SIDEWALK_HEIGHT)
    road.surface(100.0, hw + 1.4).y.should be_close(JeepneyJam::Road::SIDEWALK_HEIGHT.to_f32, 1e-4_f32)
  end
end
