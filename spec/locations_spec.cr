require "spec"
require "../game"
require "../records"

include JeepneyJam

describe Location do
  it "defines Barangay, Coastal, and Makati route rules" do
    Location.values.should eq([Location::Barangay, Location::Coastal, Location::Makati])
    Location::Barangay.label.should eq("TOWN")
    Location::Coastal.label.should eq("ISLAND")
    Location::Makati.label.should eq("CITY")

    Location::Barangay.road_width.should eq(10.5)
    Location::Coastal.road_width.should eq(11.2)
    Location::Makati.road_width.should eq(15.2)

    Location::Makati.fare_scale.should eq(2)
    Location::Makati.hit_charge.should eq(2)
    Location::Makati.impact_scale.should eq(1.75)
    Location::Makati.intersections?.should be_true
    Location::Makati.oncoming?.should be_true

    Location::Coastal.fare_scale.should eq(1)
    Location::Coastal.hit_charge.should eq(1)
    Location::Coastal.intersections?.should be_false
  end
end

describe TimeOfDay do
  it "samples continuous 24h lighting across dawn, day, sunset, and night" do
    day = TimeOfDay.sample(TimePreset::Day.hour)
    night = TimeOfDay.sample(TimePreset::Night.hour)
    sunset = TimeOfDay.sample(TimePreset::Sunset.hour)
    dawn = TimeOfDay.sample(TimePreset::Dawn.hour)

    day.night.should eq(0_f32)
    day.glow.should eq(0_f32)
    night.night.should be > 0.9_f32
    night.glow.should be > 0.9_f32
    sunset.glow.should be > 0.4_f32
    dawn.glow.should be > 0.1_f32

    # Wrap-around continuity at midnight
    a = TimeOfDay.sample(23.99)
    b = TimeOfDay.sample(0.01)
    (a.night - b.night).abs.should be < 0.05_f32

    TimeOfDay.format_hour(6.2).should eq("6:12 AM")
    TimeOfDay.format_hour(17.75).should eq("5:45 PM")
    TimeOfDay.format_hour(0.0).should eq("12:00 AM")
  end
end

describe Records do
  it "tracks best times per location and auto-steer mode" do
    path = File.tempname("jj-loc-records", ".json")
    records = Records.new(path)
    records.best_for(Location::Makati, true).should be_nil
    records.submit_for(Location::Makati, true, 165.4).should be_true
    records.submit_for(Location::Makati, true, 170.0).should be_false
    records.submit_for(Location::Makati, false, 190.2).should be_true
    reloaded = Records.new(path)
    reloaded.best_for(Location::Makati, true).should eq(165.4)
    reloaded.best_for(Location::Makati, false).should eq(190.2)
    reloaded.best_for(Location::Coastal, true).should be_nil
  ensure
    path.try { |p| File.delete?(p) }
  end
end

describe "Location runs, road seams, and themed yards" do
  it "splices home stretches cleanly with each location's base width" do
    Location.values.each do |loc|
      road = Road.new(7, windiness: loc.windiness, home: true, base_width: loc.road_width)
      road.grow(1100.0)
      home = 960.0
      before = road.at(home - Road::LEAD - 1.0)
      road.splice_home(home)
      road.grow(home + 160.0)
      road.at(home - Road::LEAD - 1.0).x.should be_close(before.x, 1e-6)
      road.at(home).curvature.should eq(0.0)
      road.at(home + 50.0).width.should be_close(loc.road_width, 1e-6)
    end
  end

  it "runs Coastal at Sunset and Makati at Night with 2x fares, intersections, and themed yards" do
    coastal = Run.new(7, Difficulty::OneWay, HUD.new, location: Location::Coastal, time_hour: TimePreset::Sunset.hour)
    coastal.stage.night_glow.should be > 0.4_f32
    coastal.road.home_width.should eq(Location::Coastal.road_width)
    30.times { coastal.step(*coastal.autopilot) }
    coastal.yard.build(Float64::MAX).should be_true
    coastal.close

    makati = Run.new(7, Difficulty::TwoWay, HUD.new, location: Location::Makati, time_hour: TimePreset::Night.hour)
    makati.stage.night_glow.should be > 0.9_f32
    makati.road.home_width.should eq(Location::Makati.road_width)
    makati.ledger.fare_scale.should eq(2)
    makati.ledger.hit(999_u64, Location::Makati.hit_charge).should be_true
    makati.ledger.pesos.should eq(-2)
    makati.town.intersections.size.should be > 0
    60.times { makati.step(*makati.autopilot) }
    makati.yard.build(Float64::MAX).should be_true
    makati.close
  end
end
