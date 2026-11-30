require "spec"
require "../kit"
require "../parts"
require "../actors"
require "../designs"
require "../vendors"

include JeepneyJam

private def free_pieces(bp : Blueprint) : Int32
  bp.pieces.count { |piece| !piece.attach.stuck? }
end

private def part_count(bp : Blueprint) : Int32
  bp.pieces.sum(&.parts.items.size)
end

private def check_tree(bp : Blueprint) : Nil
  bp.pieces.first.parent.should be_nil
  bp.pieces.each_with_index { |piece, i| piece.parent.should_not be_nil if i > 0 }
  bp.compound.should_not be_empty
  bp.pieces.each { |piece| piece.parts.items.should_not be_empty }
end

describe JeepneyJam::Stalls do
  it "builds every stall within budget with a vendor and a crowd" do
    50.times do |seed|
      Stalls::KINDS.each do |kind|
        stall = Stalls.build(kind, Dice.new(seed))
        stall.kind.should eq(kind)
        check_tree(stall.blueprint)
        free_pieces(stall.blueprint).should be <= 14
        part_count(stall.blueprint).should be <= 220
        stall.crowd.size.should be >= 3
        stall.crowd.size.should be <= 8
        stall.crowd.each do |seat|
          seat.pose.should eq(:stand)
          seat.position.z.should be > stall.vendor.position.z
        end
        stall.vendor.pose.should eq(:stand)
        {stall.footprint.x, stall.footprint.z}.each(&.should(be > 0))
        {:tahoo, :bell, :balut, :none}.should contain(stall.call)
      end
    end
  end

  it "gives the right calls" do
    dice = Dice.new(3)
    Stalls.taho(dice).call.should eq(:tahoo)
    Stalls.sorbetes(dice).call.should eq(:bell)
    Stalls.balut(dice).call.should eq(:balut)
  end

  it "hinges cart wheels about X" do
    bp = Stalls.fishball(Dice.new(1)).blueprint
    wheels = bp.pieces.select { |piece| piece.name == :wheel }
    wheels.size.should eq(2)
    wheels.each do |wheel|
      wheel.attach.hinge?.should be_true
      wheel.axis.x.should eq(1_f32)
    end
  end

  it "picks random stalls deterministically" do
    Stalls.random(Dice.new(9)).kind.should eq(Stalls.random(Dice.new(9)).kind)
  end
end

describe JeepneyJam::Props do
  it "builds every prop within budget" do
    20.times do |seed|
      Props::KINDS.each do |kind|
        prop = Props.build(kind, Dice.new(seed))
        prop.kind.should eq(kind)
        check_tree(prop.blueprint)
        free_pieces(prop.blueprint).should be <= 5
        {prop.footprint.x, prop.footprint.z}.each(&.should(be > 0))
      end
      Props.random(Dice.new(seed)).blueprint.compound.should_not be_empty
    end
  end
end

describe JeepneyJam::Critters do
  it "builds jointed chickens and dogs" do
    10.times do |seed|
      [Critters.chicken(Dice.new(seed)), Critters.dog(Dice.new(seed)), Critters.random(Dice.new(seed))].each do |critter|
        check_tree(critter.blueprint)
        free_pieces(critter.blueprint).should be <= 5
        bp = critter.blueprint
        bp.pieces[bp.index(:head)].attach.ball?.should be_true
        bp.pieces[bp.index(:tail)].attach.ball?.should be_true
      end
    end
  end
end
