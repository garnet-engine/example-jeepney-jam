require "spec"
require "../kit"
require "../road"
require "../parts"
require "../actors"
require "../street"
require "../people"
require "../ledger"
require "../fares"
require "../dial"
require "../replies"

include JeepneyJam

describe Ledger do
  it "charges each object once, allows debt and finishes at the goal" do
    ledger = Ledger.new
    ledger.hit(1_u64).should be_true
    ledger.hit(1_u64).should be_false
    ledger.hit(2_u64)
    ledger.pesos.should eq(-2)
    ledger.debt?.should be_true
    ledger.deliver(30, 100, true, true).should eq(65)
    ledger.pesos.should eq(63)
    34.times { ledger.deliver(30, 0, false, false) }
    ledger.finished?.should be_true
    ledger.hit(3_u64).should be_false
  end

  it "rounds percentage tips half up" do
    Ledger.tip(10, 25).should eq(3)
    Ledger.tip(30, 5).should eq(2)
    Ledger.tip(20, 50).should eq(10)
    Ledger.tip(10, 15).should eq(2)
  end
end

describe Fare do
  it "applies the special fare rules" do
    husband = Fare.new(20, Role::Husband)
    husband.pays?.should be_false
    husband.partner_aboard = true
    husband.tip_percent.should eq(50)
    Fare.new(10, Role::Backpacker).tip_percent.should eq(25)
    spirit = Fare.new(30, Role::FreeSpirit)
    spirit.witness(person: false)
    spirit.tip_percent.should eq(100)
    spirit.witness(person: true)
    spirit.tip_percent.should eq(0)
    vet = Fare.new(30, Role::Veteran)
    7.times { vet.witness(person: false) }
    vet.tip_percent.should eq(35)
    Ledger.tip(30, vet.tip_percent.not_nil!).should eq(11)
    Fare.new(10, Role::Local).tip_percent.should eq(0)
  end
end

describe Dial do
  it "sweeps, bounces at the ends and grades releases against the wedge" do
    dial = Dial.new(10, 1.0)
    dial.target = 0.2
    hits = [] of Dial::Result
    60.times do
      dial.advance(0.01)
      hits << dial.result
    end
    hits.should contain(Dial::Result::Perfect)
    hits.should contain(Dial::Result::Miss)
    dial.arm.abs.should be <= Dial::RANGE
    long = Dial.new(30, 1.0)
    long.wedge.should be < dial.wedge
    expired = false
    200.times { expired ||= long.advance(0.01) }
    expired.should be_true
  end
end

describe Replies do
  it "has a line and a voice for every outcome" do
    Replies::Mood.values.each do |mood|
      Role.values.each do |role|
        6.times { |n| Replies.line(mood, role, n).should_not be_empty }
        Replies.voice(mood, role).should be_a(Symbol)
      end
    end
    Replies.line(Replies::Mood::Angry, Role::Local, 0).should eq(Replies::ANGRY[0])
    Replies.line(Replies::Mood::Thanks, Role::Veteran, 0).should eq("OORAH! SALAMAT!")
  end
end
