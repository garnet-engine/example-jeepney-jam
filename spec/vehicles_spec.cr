require "spec"
require "../kit"
require "../parts"
require "../actors"
require "../designs"
require "../vehicles"

include JeepneyJam

private def each_design(&)
  dice = Dice.new(11)
  3.times do
    Vehicles::MOTORBIKE_VARIANTS.each { |v| yield Vehicles.motorbike(dice, v), v }
    Vehicles::TRICYCLE_VARIANTS.each { |v| yield Vehicles.tricycle(dice, v), v }
    Vehicles::SCOOTER_VARIANTS.each { |v| yield Vehicles.scooter(dice, v), v }
    Vehicles::ETRIKE_VARIANTS.each { |v| yield Vehicles.etrike(dice, v), v }
    Vehicles::PEDICAB_VARIANTS.each { |v| yield Vehicles.pedicab(dice, v), v }
  end
end

describe JeepneyJam::Vehicles do
  it "builds every variant within the piece and part budget" do
    each_design do |design, variant|
      pieces = design.blueprint.pieces
      loose = pieces.count { |p| !p.attach.stuck? }
      parts = pieces.sum(&.parts.items.size)
      loose.should be <= 12
      # Trim parts are mostly small uninked boxes; intact designs still merge to two draws.
      parts.should be <= (design.kind == :tricycle ? 320 : 240)
      pieces[0].parent.should be_nil
      pieces[0].offset.should eq(V.new)
      pieces[1..].each { |p| p.parent.should_not be_nil }
      design.blueprint.compound.should_not be_empty
      design.seats.should_not be_empty
      design.length.should be > design.width
      design.speed.begin.should be < design.speed.end
      {:horn_beep, :horn_trike, :horn_tiny, :bell}.should contain(design.horn)
      design.seats.each { |s| {:straddle, :sit, :pedal, :perch, :stand}.should contain(s.pose) }
    end
  end

  it "hinges wheels on the axle" do
    each_design do |design, _|
      wheels = design.blueprint.pieces.select { |p| p.name.to_s.includes?("wheel") }
      wheels.size.should be >= 2
      wheels.each do |w|
        w.attach.hinge?.should be_true
        w.axis.should eq(JeepneyJam.v(1, 0, 0))
      end
    end
  end

  it "seats the right numbers of riders" do
    dice = Dice.new(5)
    Vehicles.motorbike(dice, :family).seats.size.should eq(4)
    Vehicles.tricycle(dice, :school_run).seats.size.should be >= 8
    Vehicles.tricycle(dice, :roof_riders).seats.count(&.pose.==(:perch)).should be >= 2
    Vehicles.pedicab(dice, :plain).seats.first.pose.should eq(:pedal)
  end

  it "picks a weighted mix of kinds" do
    dice = Dice.new(9)
    kinds = Array.new(400) { Vehicles.random(dice).kind }
    tally = kinds.tally
    {:motorbike, :tricycle, :scooter, :etrike, :pedicab}.each { |k| tally[k]?.should_not be_nil }
    tally[:motorbike].should be > tally[:pedicab]
    tally[:tricycle].should be > tally[:etrike]
  end
end
