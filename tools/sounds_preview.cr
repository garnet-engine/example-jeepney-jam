# Renders every Jeepney Jam sound and music loop to WAV and prints level,
# brightness and loop-seam statistics.
#   CRYSTAL_CACHE_DIR=/tmp/jj-sounds-cache ./build tool tools/sounds_preview.cr /tmp/jj-sounds-bin && /tmp/jj-sounds-bin [dir]
require "../sounds"

module JeepneyJam::SoundsPreview
  extend self

  def write_wav(path : String, samples : Slice(Float32)) : Nil
    File.open(path, "w") do |io|
      bytes = samples.size * 2
      io << "RIFF"
      io.write_bytes((36 + bytes).to_u32, IO::ByteFormat::LittleEndian)
      io << "WAVEfmt "
      io.write_bytes(16_u32, IO::ByteFormat::LittleEndian)
      io.write_bytes(1_u16, IO::ByteFormat::LittleEndian)
      io.write_bytes(2_u16, IO::ByteFormat::LittleEndian)
      io.write_bytes(SoundSynth::RATE.to_u32, IO::ByteFormat::LittleEndian)
      io.write_bytes((SoundSynth::RATE * 4).to_u32, IO::ByteFormat::LittleEndian)
      io.write_bytes(4_u16, IO::ByteFormat::LittleEndian)
      io.write_bytes(16_u16, IO::ByteFormat::LittleEndian)
      io << "data"
      io.write_bytes(bytes.to_u32, IO::ByteFormat::LittleEndian)
      samples.each { |s| io.write_bytes((s.clamp(-1_f32, 1_f32) * 32767).round.to_i16, IO::ByteFormat::LittleEndian) }
    end
  end

  record Stats, seconds : Float64, peak : Float64, rms_db : Float64, bad : Int32, bright : Float64, seam : Float64

  def stats(samples : Slice(Float32)) : Stats
    frames = samples.size // 2
    peak = 0.0
    sum = 0.0
    diff = 0.0
    steps = Array(Float64).new(frames)
    bad = 0
    frames.times do |i|
      l = samples[i * 2].to_f
      r = samples[i * 2 + 1].to_f
      bad += 1 unless l.finite? && r.finite?
      peak = {peak, l.abs, r.abs}.max
      m = (l + r) * 0.5
      sum += m * m
      if i > 0
        prev = (samples[i * 2 - 2] + samples[i * 2 - 1]).to_f * 0.5
        diff += (m - prev) ** 2
        steps << (m - prev).abs
      end
    end
    rms = Math.sqrt(sum / frames)
    bright = rms > 1e-9 ? SoundSynth::RATE / Math::TAU * Math.sqrt(diff / frames) / rms : 0.0
    # Jump across the loop point relative to the 99.9th percentile
    # sample-to-sample step inside the sound: above 1 means a likely click.
    first = (samples[0] + samples[1]).to_f * 0.5
    last = (samples[-2] + samples[-1]).to_f * 0.5
    steps.sort!
    typical = steps.empty? ? 0.0 : steps[(steps.size * 0.999).to_i.clamp(0, steps.size - 1)]
    seam = typical > 1e-9 ? (first - last).abs / typical : 0.0
    Stats.new(frames / SoundSynth::RATE, peak, 20 * Math.log10({rms, 1e-9}.max), bad, bright, seam)
  end

  def run(dir : String) : Nil
    Dir.mkdir_p(dir)
    puts "%-16s %6s %6s %7s %7s %6s %s" % {"sound", "sec", "peak", "rms dB", "bright", "seam", "ms"}
    total = Time::Span.zero
    issues = [] of String
    SoundBank.names.each do |name|
      SoundBank.variants(name).times do |v|
        started = Time.instant
        samples = SoundBank.render(name, v)
        Garnet::Audio::Sound.new(samples)
        elapsed = Time.instant - started
        total += elapsed
        s = stats(samples)
        label = v == 0 ? name.to_s : "#{name}~#{v}"
        loops = SoundBank.loop?(name)
        puts "%-16s %6.2f %6.3f %7.1f %7.0f %6s %.1f" % {label, s.seconds, s.peak, s.rms_db, s.bright, loops ? "%.2f" % s.seam : "-", elapsed.total_milliseconds}
        issues << "#{label}: clipping" if s.peak > 0.98
        issues << "#{label}: #{s.bad} non-finite samples" if s.bad > 0
        issues << "#{label}: loop seam jump #{s.seam.round(2)}x typical step" if loops && s.seam > 1.0
        write_wav(File.join(dir, "#{label}.wav"), samples)
      end
    end
    puts "effects total: #{total.total_milliseconds.round(1)} ms"
    music_total = Time::Span.zero
    SoundMusic::TRACKS.each do |name|
      started = Time.instant
      music = SoundMusic.new(name)
      composed = Time.instant - started
      samples = music.samples
      Garnet::Audio::Sound.new(samples)
      elapsed = Time.instant - started
      music_total += elapsed
      s = stats(samples)
      frames = samples.size // 2
      bars = frames / music.bar_frames
      puts "%-16s %6.2f %6.3f %7.1f %7.0f %6.2f %.1f (compose %.1f) %d BPM, %.2f bars of %d frames" % {
        "music_#{name}", s.seconds, s.peak, s.rms_db, s.bright, s.seam, elapsed.total_milliseconds,
        composed.total_milliseconds, music.bpm, bars, music.bar_frames,
      }
      issues << "music #{name}: clipping" if s.peak > 0.98
      issues << "music #{name}: #{s.bad} non-finite samples" if s.bad > 0
      issues << "music #{name}: length is not whole bars" unless frames % music.bar_frames == 0
      issues << "music #{name}: loop seam jump #{s.seam.round(2)}x" if s.seam > 1.0
      bar_levels = (0...music.bars).map do |bar|
        sum = 0.0
        music.bar_frames.times do |i|
          j = (bar * music.bar_frames + i) * 2
          sum += samples[j].to_f ** 2
        end
        (20 * Math.log10(Math.sqrt(sum / music.bar_frames))).round(1)
      end
      puts "  bar rms dB: #{bar_levels.join(" ")}"
      write_wav(File.join(dir, "music_#{name}.wav"), samples)
    end
    puts "music total: #{music_total.total_milliseconds.round(1)} ms"
    puts "wrote #{dir}"
    if issues.empty?
      puts "no issues"
    else
      puts "ISSUES:"
      issues.each { |issue| puts "  #{issue}" }
    end
  end
end

module JeepneyJam::SoundsPreview
  # Drives a real Soundboard through a busy scene (silent unless *audible*)
  # and reports start-up and per-frame costs.
  def live(audible : Bool) : Nil
    started = Time.instant
    board = Soundboard.new
    puts "soundboard start-up: #{(Time.instant - started).total_milliseconds.round(1)} ms, enabled=#{board.enabled?}"
    return unless board.enabled?
    board.volume(audible ? 0.6 : 0.0, 1.0, 0.8)
    board.music(:title)
    engine = board.start_loop(:engine, 0.4)
    crowd = board.start_loop(:crowd, 0.5)
    worst = Time::Span.zero
    frames = 0
    title_at = nil
    main_at = nil
    hits = %i(crash_metal crash_wood crash_glass crash_plastic splat thud aray horn_beep horn_jeep coin)
    360.times do |frame|
      board.music(:main) if frame == 120
      board.music_tempo(1.0 + 0.25 * {frame - 200, 0}.max / 160.0)
      board.adjust(engine, 0.4, 1.0 + 0.1 * Math.sin(frame * 0.1))
      if frame >= 150 && frame < 300
        40.times { |k| board.play(hits[(frame + k) % hits.size], 0.8, Math.sin(k).clamp(-1.0, 1.0), 1.0) }
      end
      board.music(:finish) if frame == 300
      t0 = Time.instant
      board.pump
      spent = Time.instant - t0
      worst = spent if spent > worst && frame > 0
      puts "  slow pump at frame #{frame}: #{spent.total_milliseconds.round(2)} ms" if spent > 6.milliseconds
      title_at ||= frame if board.music_ready?(:title)
      main_at ||= frame if board.music_ready?(:main)
      puts "frame #{frame}: #{board.voices} voices" if frame % 60 == 0 || frame == 299
      sleep 16.milliseconds
      frames += 1
    end
    board.stop_loop(engine)
    board.stop_loop(crowd)
    board.music(nil)
    30.times { board.pump; sleep 16.milliseconds }
    puts "title ready at frame #{title_at}, main ready at frame #{main_at}, worst pump #{worst.total_milliseconds.round(2)} ms"
    board.close
  end
end

if ARGV.includes?("--live")
  JeepneyJam::SoundsPreview.live(ARGV.includes?("--audible"))
else
  JeepneyJam::SoundsPreview.run(ARGV[0]? || "/tmp/jj-sounds")
end
