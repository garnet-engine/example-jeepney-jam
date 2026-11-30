require "spec"
require "../kit"
require "../road"
require "../drive"

private def run(drive, road, seconds, dt = 1.0 / 60)
  (seconds / dt).round.to_i.times { drive.step(dt, road) }
end

describe JeepneyJam::Drive do
  it "never stops, even scraping along walls without any input" do
    road = JeepneyJam::Road.new(3)
    drive = JeepneyJam::Drive.new(road)
    run(drive, road, 2.0)
    drive.speed.should be_close(JeepneyJam::Drive::TOP_SPEED, 0.01)
    run(drive, road, 10.0)
    drive.s.should be > 120
    drive.speed.should be >= JeepneyJam::Drive::MIN_SPEED
  end

  it "keeps travel direction during the flick window, then drifts away from the swing side" do
    road = JeepneyJam::Road.new(3)
    drive = JeepneyJam::Drive.new(road)
    # The jeepney follows the road's bends by itself, so measure travel
    # against the road's own heading.
    relative = -> { drive.travel - road.at(drive.s).heading }
    start = relative.call
    drive.swing = -1.0
    run(drive, road, 0.3)
    relative.call.should be_close(start, 0.01)
    drive.slip.should be < -0.4
    rear_offset = drive.rear - drive.front
    drive.swing = -1.0
    run(drive, road, 0.4)
    # A rear-left swing turns the nose right, lowering the travel heading.
    relative.call.should be < start - 0.05
    drive.drifting?.should be_true
    drive.swing = 0.0
    run(drive, road, 1.0)
    drive.slip.abs.should be < 0.1
    rear_offset.x.abs.should be > 0
  end

  it "steers immediately and bounces off walls without stopping" do
    road = JeepneyJam::Road.new(3)
    drive = JeepneyJam::Drive.new(road)
    drive.steer = 1.0
    scrapes = 0
    120.times do
      drive.step(1.0 / 60, road)
      scrapes += 1 if drive.events.includes?(JeepneyJam::Drive::Event::Scrape)
    end
    scrapes.should be > 0
    drive.speed.should be >= JeepneyJam::Drive::MIN_SPEED
    drive.lateral.abs.should be < road.half_width(drive.s) + JeepneyJam::Road::SIDEWALK
  end
end
