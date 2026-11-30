require "spec"
require "../sounds"

REQUIRED_SOUNDS = %i(horn_jeep horn_jeep_tune horn_beep horn_trike horn_tiny bell engine skid crowd cicadas sizzle
  crash_metal crash_wood crash_glass crash_plastic splat thud scrape clang whoosh dive coin kaching toink tick
  perfect fail pop snore para bayad aray puno tahoo balut barker oorah gasp baba)

private def check_samples(samples : Slice(Float32), limit = 0.98_f32)
  samples.size.should be > 0
  samples.size.even?.should be_true
  peak = 0_f32
  samples.each do |sample|
    sample.finite?.should be_true
    peak = {peak, sample.abs}.max
  end
  peak.should be <= limit
  peak.should be > 0.01_f32
end

describe JeepneyJam::Soundboard do
  it "is a silent no-op without a device" do
    board = JeepneyJam::Soundboard.new(enabled: false)
    board.enabled?.should be_false
    board.play(:horn_jeep, 1.0, -0.5, 1.2)
    a = board.start_loop(:engine, 0.5)
    b = board.start_loop(:skid)
    a.should_not eq(b)
    board.adjust(a, 0.3, 1.1)
    board.stop_loop(a)
    board.stop_loop(999)
    board.music(:main)
    board.music_tempo(1.25)
    board.music(nil)
    board.volume(0.8, 0.7, 0.6)
    20.times { board.pump }
    board.close
  end

  it "rejects unknown music tracks" do
    expect_raises(ArgumentError) { JeepneyJam::Soundboard.new(enabled: false).music(:polka) }
  end

  it "defines every sound the game uses" do
    REQUIRED_SOUNDS.each { |name| JeepneyJam::Soundboard.names.should contain(name) }
  end
end

describe JeepneyJam::SoundBank do
  it "renders finite, normalized buffers for every variant" do
    JeepneyJam::SoundBank.names.each do |name|
      JeepneyJam::SoundBank.variants(name).times do |variant|
        check_samples(JeepneyJam::SoundBank.render(name, variant))
      end
    end
  end

  it "renders deterministically" do
    JeepneyJam::SoundBank.render(:crash_glass, 1).should eq(JeepneyJam::SoundBank.render(:crash_glass, 1))
  end

  it "makes loops continuous across the loop point" do
    JeepneyJam::SoundBank.names.select { |name| JeepneyJam::SoundBank.loop?(name) }.each do |name|
      samples = JeepneyJam::SoundBank.render(name)
      (samples[0] - samples[-2]).abs.should be < 0.08_f32
      (samples[1] - samples[-1]).abs.should be < 0.08_f32
    end
  end
end

describe JeepneyJam::SoundMusic do
  it "renders each track as whole bars within range" do
    JeepneyJam::SoundMusic::TRACKS.each do |name|
      music = JeepneyJam::SoundMusic.new(name)
      samples = music.samples
      check_samples(samples, JeepneyJam::SoundMusic::PEAK + 0.001_f32)
      frames = samples.size // 2
      (frames % music.bar_frames).should eq(0)
      (frames // music.bar_frames).should eq(music.bars)
      (samples[0] - samples[-2]).abs.should be < 0.15_f32
    end
  end

  it "renders incrementally within a time budget" do
    music = JeepneyJam::SoundMusic.new(:title)
    steps = 0
    until music.step(2.milliseconds)
      steps += 1
    end
    steps.should be > 1
    music.done?.should be_true
  end
end
