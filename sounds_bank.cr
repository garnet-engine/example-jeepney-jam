require "./sounds_synth"
require "./sounds_instruments"
require "./sounds_speech"

module JeepneyJam
  # Every Jeepney Jam sound effect, synthesized from scratch.
  module SoundBank
    include SoundSynth
    extend self

    # name => {peak level, variants, loops}. Peak sets the loudness balance:
    # horns and crashes loud, UI subtle.
    SPECS = {
      :horn_jeep      => {0.95, 2, false},
      :horn_jeep_tune => {0.92, 1, false},
      :horn_beep      => {0.62, 2, false},
      :horn_trike     => {0.68, 1, false},
      :horn_tiny      => {0.55, 1, false},
      :bell           => {0.42, 1, false},
      :engine         => {0.5, 1, true},
      :skid           => {0.38, 1, true},
      :crowd          => {0.45, 1, true},
      :cicadas        => {0.24, 1, true},
      :sizzle         => {0.26, 1, true},
      :crash_metal    => {0.95, 3, false},
      :crash_wood     => {0.92, 2, false},
      :crash_glass    => {0.88, 2, false},
      :crash_plastic  => {0.78, 2, false},
      :splat          => {0.85, 2, false},
      :thud           => {0.88, 2, false},
      :scrape         => {0.6, 1, false},
      :clang          => {0.72, 1, false},
      :whoosh         => {0.5, 1, false},
      :dive           => {0.5, 1, false},
      :coin           => {0.38, 2, false},
      :kaching        => {0.62, 1, false},
      :toink          => {0.5, 1, false},
      :tick           => {0.22, 1, false},
      :perfect        => {0.68, 1, false},
      :fail           => {0.62, 1, false},
      :pop            => {0.3, 1, false},
      :snore          => {0.75, 1, true},
      :para           => {0.8, 1, false},
      :bayad          => {0.76, 1, false},
      :aray           => {0.72, 1, false},
      :puno           => {0.76, 1, false},
      :tahoo          => {0.62, 1, false},
      :balut          => {0.62, 1, false},
      :barker         => {0.7, 1, false},
      :oorah          => {0.76, 1, false},
      :gasp           => {0.6, 1, false},
      :salamat        => {0.74, 1, false},
      :galing         => {0.76, 1, false},
      :hoy            => {0.78, 1, false},
      :lampas         => {0.76, 1, false},
      :baba           => {0.85, 1, false},
    }

    def names : Array(Symbol)
      SPECS.keys
    end

    def variants(name : Symbol) : Int32
      SPECS[name][1]
    end

    def loop?(name : Symbol) : Bool
      SPECS[name][2]
    end

    # Normalized interleaved stereo samples for one variant of a sound.
    def render(name : Symbol, variant : Int32 = 0) : Slice(Float32)
      seed = name.to_s.chars.sum(&.ord) * 31 + variant * 977
      track = build(name, variant, Noise.new(seed))
      track = track.fade(0.0015, 0.02) unless loop?(name)
      track.to_samples(SPECS[name][0])
    end

    private def build(name : Symbol, v : Int32, rng : Noise) : Track
      case name
      when :horn_jeep      then horn_jeep(v)
      when :horn_jeep_tune then horn_tune
      when :horn_beep      then horn_beep(v)
      when :horn_trike     then horn_trike
      when :horn_tiny      then horn_tiny
      when :bell           then bell(rng)
      when :engine         then engine(rng)
      when :skid           then skid(rng)
      when :crowd          then crowd(rng)
      when :cicadas        then cicadas(rng)
      when :sizzle         then sizzle(rng)
      when :crash_metal    then crash_metal(rng)
      when :crash_wood     then crash_wood(rng)
      when :crash_glass    then crash_glass(rng)
      when :crash_plastic  then crash_plastic(rng)
      when :splat          then splat(rng)
      when :thud           then thud(rng, v)
      when :scrape         then scrape(rng)
      when :clang          then clang(rng)
      when :whoosh         then whoosh(rng)
      when :dive           then dive(rng)
      when :coin           then coin(rng, v)
      when :kaching        then kaching(rng)
      when :toink          then toink(rng)
      when :tick           then tick(rng)
      when :perfect        then perfect
      when :fail           then fail
      when :pop            then pop
      when :snore          then snore(rng)
      when :para           then say(:para)
      when :bayad          then say(:bayad)
      when :aray           then say(:aray)
      when :puno           then say(:puno)
      when :tahoo          then say(:tahoo)
      when :balut          then say(:balut)
      when :barker         then say(:barker)
      when :oorah          then say(:oorah)
      when :gasp           then say(:gasp)
      when :salamat        then say(:salamat)
      when :galing         then say(:galing)
      when :hoy            then say(:hoy)
      when :lampas         then say(:lampas)
      when :baba           then say(:baba)
      else                      raise ArgumentError.new("Unknown sound #{name}")
      end
    end

    # --- Horns -----------------------------------------------------------

    # A reed horn: pulse waves through a horn-bell resonance, overdriven.
    private def horn_tone(track : Track, at : Int32, dur : Float64, freqs : Indexable(Float64), width : Float64,
                          body : Float64, drive : Float64, gain = 1.0, growl = 0.0, bend = 0.08, nasal = 2.0) : Nil
      freqs.each_with_index do |freq, k|
        phase = k * 0.37
        resonance = SVF.new(body * (1.0 + k * 0.12), nasal)
        low = OnePole.new(5200.0)
        track.voice(at, SoundSynth.frames(dur + 0.05), gain / freqs.size) do |n|
          x = n * DT
          f = freq * (1.0 - bend * Math.exp(-x / 0.022)) * (1.0 + 0.004 * Math.sin(TAU * 6.5 * x + k))
          d = f * DT
          phase += d
          phase -= 1.0 if phase >= 1.0
          raw = SoundSynth.pulse(phase, d, width)
          raw *= 1.0 + growl * Math.sin(TAU * 47.0 * x) if growl > 0
          resonance.process(raw)
          env = SoundSynth.adsr(x, 0.008, 0.08, 0.88, dur, 0.045)
          low.lp(Math.tanh((resonance.peak * 1.2 + raw * 0.35) * drive)) * env
        end
      end
    end

    private def horn_jeep(v : Int32) : Track
      track = Track.seconds(0.68)
      freqs = v == 0 ? {349.0, 446.0} : {330.0, 421.0}
      horn_tone(track, 0, 0.6, freqs, 0.3, 1250.0, 3.2)
      track
    end

    # La Cucaracha-style musical horn: three quick toots then two long ones.
    private def horn_tune : Track
      track = Track.seconds(1.35)
      notes = { {0.0, 0.1, 67}, {0.13, 0.1, 67}, {0.26, 0.1, 67}, {0.4, 0.3, 72}, {0.76, 0.5, 76} }
      notes.each do |(start, dur, midi)|
        f = SoundSynth.mtof(midi.to_f)
        horn_tone(track, SoundSynth.frames(start), dur, {f, f * 1.006}, 0.32, 1400.0, 3.0, bend: 0.05)
      end
      track
    end

    private def horn_beep(v : Int32) : Track
      track = Track.seconds(0.4)
      base = v == 0 ? 415.0 : 440.0
      {0.0, 0.17}.each do |start|
        horn_tone(track, SoundSynth.frames(start), 0.11, {base, base * 1.26}, 0.5, 2100.0, 2.4, bend: 0.03, nasal: 3.5)
      end
      track
    end

    private def horn_trike : Track
      track = Track.seconds(0.48)
      horn_tone(track, 0, 0.4, {305.0, 368.0}, 0.18, 950.0, 3.5, growl: 0.45)
      track
    end

    private def horn_tiny : Track
      track = Track.seconds(0.28)
      phase = 0.0
      res = SVF.new(1700.0, 4.0)
      track.voice(0, track.frames) do |n|
        x = n * DT
        f = 470.0 + 110.0 * Math.exp(-x / 0.05)
        d = f * DT
        phase += d
        phase -= 1.0 if phase >= 1.0
        raw = SoundSynth.pulse(phase, d, 0.4)
        res.process(raw)
        env = SoundSynth.adsr(x, 0.01, 0.06, 0.8, 0.19, 0.05)
        Math.tanh((res.peak + raw * 0.2) * 2.5) * env
      end
      track
    end

    private def bell(rng : Noise) : Track
      track = Track.seconds(1.1)
      strikes = { {0.0, 1.0}, {0.045, 0.7}, {0.09, 0.55}, {0.135, 0.4}, {0.34, 0.9}, {0.385, 0.6}, {0.43, 0.45} }
      strikes.each do |(start, amp)|
        at = SoundSynth.frames(start)
        SoundSynth.modes(track, at, 2350.0, {1.0, 1.43, 2.12, 2.75, 3.6}, {1.0, 0.5, 0.35, 0.3, 0.2}, {0.45, 0.32, 0.22, 0.15, 0.1}, amp)
        SoundSynth.noise_burst(track, at, rng, 6000.0, 1.0, 0.0003, 0.002, amp * 0.6)
      end
      track
    end

    # --- Loops -----------------------------------------------------------

    # Diesel bouncing off the rev limiter. Firing events are cycle-aligned with
    # the loop length so the overlap folds cleanly.
    private def engine(rng : Noise) : Track
      period = 343
      fires = 280
      bounce = 20
      overlap_fires = 20
      total = period * (fires + overlap_fires)
      track = Track.new(total)
      exhaust = SVF.new(140.0, 3.0)
      body = SVF.new(480.0, 2.0)
      rattle = SVF.new(1150.0, 2.5)
      knock = SVF.new(3200.0, 1.2)
      floor = OnePole.new(70.0)
      cylinder = {1.0, 0.82, 0.93, 0.78}
      amp = 1.0
      since = 0
      jitter = 0
      fire = 0
      track.voice(0, total) do |n|
        if n % period == 0
          fire = n // period
          beat = fire % bounce
          amp = cylinder[fire % 4] * (0.85 + 0.15 * rng.unit)
          amp *= 0.25 if beat >= 16 && rng.chance(0.8)
          jitter = (rng.unit * 6).to_i
          since = -jitter
        end
        since += 1
        e = since >= 0 ? Math.exp(-since / 190.0) : 0.0
        excite = e * amp * (0.65 + 0.35 * rng.white)
        exhaust.process(excite)
        body.process(excite)
        rattle.process(excite)
        knock.process(rng.white * e * amp)
        mix = exhaust.peak * 0.9 + body.peak * 1.2 + rattle.peak * 0.9 + knock.peak * 0.45 + excite * 0.25
        Math.tanh(floor.hp(mix) * 2.4)
      end
      track.looped(period * overlap_fires, equal_power: false)
    end

    private def skid(rng : Noise) : Track
      overlap = SoundSynth.frames(0.25)
      track = Track.new(SoundSynth.frames(2.0) + overlap)
      wander = 0.0
      wobble = 0.0
      phase = 0.0
      tone = SVF.new(1350.0, 3.0)
      hiss = SVF.new(3000.0, 0.9)
      track.voice(0, track.frames) do |n|
        if n % 16 == 0
          wander += (rng.white * 0.6 - wander) * 0.02
          wobble += (rng.white - wobble) * 0.2
        end
        f = 1350.0 * (1.0 + 0.06 * wander + 0.025 * wobble)
        d = f * DT
        phase += d
        phase -= 1.0 if phase >= 1.0
        raw = SoundSynth.saw(phase, d)
        tone.process(raw)
        hiss.process(rng.white)
        level = 0.85 + 0.15 * wobble
        (tone.peak * 0.9 + Math.sin(TAU * phase) * 0.4 + hiss.peak * 0.25) * level
      end
      track.looped(overlap)
    end

    # Street walla: a handful of babbling formant talkers over a murmur bed.
    private def crowd(rng : Noise) : Track
      length = 6.0
      overlap = 0.6
      track = Track.seconds(length + overlap)
      vowels = "aeiou"
      consonants = {'m', 'n', 'l', 'y', 's', 'h', 'w'}
      9.times do |talker|
        scale = rng.range(0.95, 1.25)
        base = scale > 1.1 ? rng.range(190.0, 250.0) : rng.range(105.0, 150.0)
        speech = SoundSpeech.new(scale, drive: 1.1, seed: talker * 17 + 5)
        speech.pause(rng.range(0.0, 0.6))
        while speech.duration < length + overlap - 0.4
          rng.chance(0.18) ? speech.pause(rng.range(0.15, 0.5)) : nil
          if rng.chance(0.5)
            c = "ptkbd"[(rng.unit * 5).to_i]
            speech.stop(c, 'a')
          else
            speech.consonant(consonants[(rng.unit * consonants.size).to_i], 0.05)
          end
          pitch = base * rng.range(0.9, 1.25)
          speech.vowel(vowels[(rng.unit * 5).to_i], rng.range(0.07, 0.2), pitch, pitch * rng.range(0.85, 1.05), rng.range(0.5, 1.0))
        end
        speech.render(track, 0, rng.range(0.25, 0.5), rng.range(-0.9, 0.9))
      end
      bed = SVF.new(600.0, 0.8)
      sway = 0.0
      track.stereo(0, track.frames, 0.12) do
        sway += (rng.white - sway) * 0.0008
        bed.process(rng.white)
        v = bed.peak * (0.8 + sway * 4.0)
        {v, v}
      end
      soften(track, 3200.0)
      track.looped(SoundSynth.frames(overlap))
    end

    private def soften(track : Track, cutoff : Float64) : Nil
      left = OnePole.new(cutoff)
      right = OnePole.new(cutoff)
      track.frames.times do |i|
        track.left[i] = left.lp(track.left[i])
        track.right[i] = right.lp(track.right[i])
      end
    end

    # Hot afternoon drone: amplitude-buzzed bands of cicadas that swell in
    # cycles dividing the loop length.
    private def cicadas(rng : Noise) : Track
      length = 8.0
      overlap = SoundSynth.frames(0.5)
      track = Track.new(SoundSynth.frames(length) + overlap)
      5.times do |k|
        center = rng.range(4300.0, 6800.0)
        buzz = rng.range(170.0, 260.0)
        swell = (1 + (rng.unit * 3).to_i) / length
        offset = rng.unit
        band = SVF.new(center, 5.0)
        pan = rng.range(-0.8, 0.8)
        phase = 0.0
        track.voice(0, track.frames, rng.range(0.6, 1.0), pan) do |n|
          x = n * DT
          phase += buzz * DT
          phase -= 1.0 if phase >= 1.0
          band.process(rng.white)
          pulse = phase < 0.35 ? Math.sin(Math::PI * phase / 0.35) : 0.0
          level = 0.25 + 0.75 * Math.sin(Math::PI * ((x * swell + offset) % 1.0)) ** 2
          band.peak * pulse * level
        end
      end
      track.looped(overlap)
    end

    private def sizzle(rng : Noise) : Track
      overlap = SoundSynth.frames(0.3)
      track = Track.new(SoundSynth.frames(3.0) + overlap)
      bed = SVF.new(5000.0, 0.7)
      track.voice(0, track.frames, 0.4) do
        bed.process(rng.white)
        bed.peak * (0.6 + 0.4 * rng.unit)
      end
      (track.frames // 900).times do
        at = (rng.unit * (track.frames - 2000)).to_i
        SoundSynth.noise_burst(track, at, rng, rng.range(1800.0, 7000.0), 1.5, 0.0002, rng.range(0.001, 0.004), rng.range(0.3, 1.0), rng.range(-0.6, 0.6))
      end
      track.looped(overlap)
    end

    # --- Impacts ---------------------------------------------------------

    private def thump(track : Track, at : Int32, f0 : Float64, f1 : Float64, decay : Float64, gain = 1.0) : Nil
      phase = 0.0
      track.voice(at, SoundSynth.frames(decay * 6.0), gain) do |n|
        x = n * DT
        phase += (f1 + (f0 - f1) * Math.exp(-x / (decay * 0.5))) * DT
        Math.sin(TAU * phase) * Math.exp(-x / decay) * {x / 0.002, 1.0}.min
      end
    end

    private def crackle(track : Track, rng : Noise, from : Float64, to : Float64, count : Int32,
                        low : Float64, high : Float64, gain : Float64, decay = 0.003) : Nil
      count.times do
        start = rng.range(from, to)
        at = SoundSynth.frames(start)
        amp = gain * rng.range(0.3, 1.0) * Math.exp(-(start - from) / {to - from, 0.01}.max)
        SoundSynth.noise_burst(track, at, rng, rng.range(low, high), 2.0, 0.0002, decay * rng.range(0.6, 1.4), amp, rng.range(-0.5, 0.5))
      end
    end

    private def crash_metal(rng : Noise) : Track
      track = Track.seconds(1.15)
      thump(track, 0, 120.0, 48.0, 0.11, 1.0)
      SoundSynth.noise_burst(track, 0, rng, 2200.0, 0.6, 0.001, 0.12, 1.1)
      SoundSynth.noise_burst(track, 0, rng, 5500.0, 0.8, 0.002, 0.25, 0.5)
      ratios = Array.new(9) { rng.range(1.0, 13.0) }
      decays = Array.new(9) { rng.range(0.12, 0.5) }
      amps = Array.new(9) { rng.range(0.15, 0.45) }
      SoundSynth.modes(track, 0, rng.range(260.0, 340.0), ratios, amps, decays, 0.8)
      crackle(track, rng, 0.0, 0.3, 26, 1500.0, 6000.0, 0.7)
      7.times do
        at = SoundSynth.frames(rng.range(0.12, 0.85))
        SoundSynth.modes(track, at, rng.range(1800.0, 4800.0), {1.0, 2.7, 5.1}, {1.0, 0.5, 0.3}, {0.06, 0.04, 0.02}, rng.range(0.1, 0.3), rng.range(-0.5, 0.5))
      end
      track.saturate(1.4)
    end

    private def crash_wood(rng : Noise) : Track
      track = Track.seconds(0.8)
      thump(track, 0, 140.0, 70.0, 0.07, 1.0)
      SoundSynth.noise_burst(track, 0, rng, 900.0, 0.8, 0.001, 0.05, 1.2)
      SoundSynth.modes(track, 0, rng.range(170.0, 230.0), {1.0, 2.3, 3.6, 5.2}, {1.0, 0.6, 0.4, 0.3}, {0.09, 0.06, 0.04, 0.03}, 0.9)
      crackle(track, rng, 0.0, 0.25, 30, 1500.0, 4500.0, 0.6, 0.004)
      8.times do
        at = SoundSynth.frames(rng.range(0.08, 0.6))
        SoundSynth.modes(track, at, rng.range(300.0, 900.0), {1.0, 2.4}, {1.0, 0.5}, {0.04, 0.025}, rng.range(0.15, 0.4), rng.range(-0.5, 0.5))
      end
      track.saturate(1.3)
    end

    private def crash_glass(rng : Noise) : Track
      track = Track.seconds(1.1)
      thump(track, 0, 160.0, 90.0, 0.04, 0.5)
      SoundSynth.noise_burst(track, 0, rng, 4200.0, 0.7, 0.0003, 0.012, 1.4)
      SoundSynth.noise_burst(track, 0, rng, 7000.0, 0.9, 0.002, 0.12, 0.45)
      45.times do
        start = rng.unit ** 2.2 * 0.85
        at = SoundSynth.frames(start)
        f = rng.range(2400.0, 8500.0)
        SoundSynth.modes(track, at, f, {1.0, rng.range(1.3, 2.9)}, {1.0, 0.5}, {rng.range(0.03, 0.14), 0.03},
          rng.range(0.3, 0.8) * Math.exp(-start * 2.0), rng.range(-0.7, 0.7))
      end
      track
    end

    private def crash_plastic(rng : Noise) : Track
      track = Track.seconds(0.55)
      SoundSynth.modes(track, 0, rng.range(340.0, 440.0), {1.0, 2.4, 3.9}, {1.0, 0.5, 0.3}, {0.06, 0.035, 0.025}, 1.0)
      SoundSynth.noise_burst(track, 0, rng, 1500.0, 1.0, 0.0008, 0.035, 0.9)
      6.times do
        at = SoundSynth.frames(rng.range(0.05, 0.38))
        SoundSynth.modes(track, at, rng.range(800.0, 2400.0), {1.0, 2.2}, {1.0, 0.4}, {0.018, 0.012}, rng.range(0.2, 0.45), rng.range(-0.5, 0.5))
      end
      track.saturate(1.2)
    end

    private def splat(rng : Noise) : Track
      track = Track.seconds(0.6)
      body = SVF.new(3000.0, 0.8)
      squelch = SVF.new(1200.0, 5.0)
      track.voice(0, SoundSynth.frames(0.3)) do |n|
        x = n * DT
        if n % 16 == 0
          body.tune(3000.0 * Math.exp(-x / 0.05) + 350.0, 0.8)
          squelch.tune(1300.0 * Math.exp(-x / 0.07) + 260.0, 5.0)
        end
        w = rng.white
        body.process(w)
        squelch.process(w)
        (body.low * Math.exp(-x / 0.05) + squelch.peak * 0.9 * Math.exp(-x / 0.07)) * {x / 0.001, 1.0}.min
      end
      thump(track, 0, 110.0, 60.0, 0.05, 0.6)
      6.times do
        start = rng.range(0.06, 0.45)
        phase = 0.0
        f0 = rng.range(500.0, 900.0)
        track.voice(SoundSynth.frames(start), SoundSynth.frames(0.06), rng.range(0.15, 0.35) * Math.exp(-start * 3.0), rng.range(-0.6, 0.6)) do |n|
          x = n * DT
          phase += f0 * (1.0 + 2.0 * x / 0.03) * DT
          Math.sin(TAU * phase) * Math.exp(-x / 0.015)
        end
      end
      track.saturate(1.5)
    end

    # Cartoon body bump: a soft thump and a "boyoyoing".
    private def thud(rng : Noise, v : Int32) : Track
      track = Track.seconds(0.75)
      thump(track, 0, 95.0, 52.0, 0.1, 1.0)
      oof = OnePole.new(450.0)
      track.voice(0, SoundSynth.frames(0.1), 0.6) do |n|
        oof.lp(rng.white) * Math.exp(-n * DT / 0.03) * 3.0
      end
      phase = 0.0
      base = v == 0 ? 170.0 : 205.0
      track.voice(SoundSynth.frames(0.02), SoundSynth.frames(0.6), 0.55) do |n|
        x = n * DT
        wobble = 0.28 * Math.sin(TAU * 15.0 * x) * Math.exp(-x / 0.25)
        phase += base * (1.0 + 0.5 * SoundSynth.smooth(x / 0.4)) * (1.0 + wobble) * DT
        Math.sin(TAU * phase) * Math.exp(-x / 0.18) * {x / 0.01, 1.0}.min
      end
      track.saturate(1.2)
    end

    private def scrape(rng : Noise) : Track
      track = Track.seconds(0.95)
      bands = { {720.0, 6.0}, {1550.0, 7.0}, {2900.0, 8.0}, {4400.0, 6.0} }
      filters = bands.map { |(f, q)| SVF.new(f, q) }
      f0 = filters[0]
      f1 = filters[1]
      f2 = filters[2]
      f3 = filters[3]
      grip = 0.0
      track.voice(0, track.frames) do |n|
        x = n * DT
        grip = 1.0 if rng.chance(38.0 / RATE)
        grip *= 0.9993
        w = rng.white * (0.35 + grip)
        f0.process(w)
        f1.process(w)
        f2.process(w)
        f3.process(w)
        env = {x / 0.03, 1.0}.min * (x > 0.75 ? Math.exp(-(x - 0.75) / 0.05) : 1.0)
        (f0.peak + f1.peak * 0.8 + f2.peak * 0.6 + f3.peak * 0.4) * env
      end
      crackle(track, rng, 0.0, 0.8, 20, 4000.0, 8000.0, 0.25, 0.002)
      track
    end

    private def clang(rng : Noise) : Track
      track = Track.seconds(1.5)
      SoundSynth.modes(track, 0, 520.0, {1.0, 2.76, 5.40, 8.93, 1.48}, {1.0, 0.6, 0.4, 0.25, 0.3}, {1.0, 0.6, 0.35, 0.2, 0.5}, 1.0)
      SoundSynth.noise_burst(track, 0, rng, 3500.0, 0.8, 0.0003, 0.008, 1.2)
      track
    end

    # --- Comedy and UI -----------------------------------------------------

    private def whoosh(rng : Noise) : Track
      track = Track.seconds(0.48)
      filter = SVF.new(500.0, 1.4)
      total = track.frames
      track.stereo(0, total) do |n|
        p = n / total
        filter.tune(450.0 + 2300.0 * Math.sin(Math::PI * p ** 0.8), 1.4) if n % 16 == 0
        filter.process(rng.white)
        env = Math.sin(Math::PI * p) ** 2
        v = filter.peak * env
        {v * (1.0 - p * 0.8), v * (0.2 + p * 0.8)}
      end
      track
    end

    private def dive(rng : Noise) : Track
      track = Track.seconds(0.55)
      filter = SVF.new(400.0, 1.6)
      phase = 0.0
      total = track.frames
      track.voice(0, total) do |n|
        p = n / total
        f = 400.0 * 9.0 ** p
        filter.tune(f, 1.6) if n % 16 == 0
        filter.process(rng.white)
        phase += (520.0 * 3.0 ** p) * DT
        env = SoundSynth.smooth(p / 0.6) * (p > 0.8 ? (1.0 - p) / 0.2 : 1.0)
        (filter.peak + Math.sin(TAU * phase) * 0.35) * env
      end
      track
    end

    private def coin(rng : Noise, v : Int32) : Track
      track = Track.seconds(0.4)
      f = v == 0 ? 2750.0 : 3150.0
      SoundSynth.modes(track, 0, f, {1.0, 1.47, 2.38, 3.12}, {1.0, 0.6, 0.35, 0.25}, {0.22, 0.14, 0.08, 0.05})
      SoundSynth.noise_burst(track, 0, rng, 7000.0, 1.0, 0.0002, 0.0015, 0.8)
      track
    end

    private def kaching(rng : Noise) : Track
      track = Track.seconds(1.4)
      5.times do |k|
        SoundSynth.noise_burst(track, SoundSynth.frames(k * 0.022), rng, 2600.0, 1.5, 0.0002, 0.003, 0.7)
      end
      clunk = SoundSynth.frames(0.12)
      thump(track, clunk, 180.0, 110.0, 0.05, 0.7)
      SoundSynth.noise_burst(track, clunk, rng, 700.0, 1.0, 0.0005, 0.03, 0.8)
      SoundSynth.modes(track, clunk + 120, 1850.0, {1.0, 2.01, 2.92, 4.1, 5.6}, {1.0, 0.7, 0.45, 0.3, 0.2}, {0.9, 0.7, 0.45, 0.3, 0.2}, 0.8)
      SoundSynth.modes(track, clunk + 120, 1862.0, {1.0}, {1.0}, {0.9}, 0.35)
      8.times do
        at = SoundSynth.frames(rng.range(0.15, 0.5))
        SoundSynth.modes(track, at, rng.range(2600.0, 4200.0), {1.0, 1.47, 2.4}, {1.0, 0.5, 0.3}, {0.12, 0.08, 0.05}, rng.range(0.1, 0.25), rng.range(-0.6, 0.6))
      end
      track
    end

    # A coin pinging off the rim with an upward "toi-nk", then bouncing away.
    private def toink(rng : Noise) : Track
      track = Track.seconds(0.65)
      { {0.0, 1.0, 900.0}, {0.19, 0.5, 1100.0}, {0.31, 0.25, 1250.0} }.each do |(start, amp, f0)|
        phase = 0.0
        phase2 = 0.0
        track.voice(SoundSynth.frames(start), SoundSynth.frames(0.3), amp, (start * 3.0).clamp(-1.0, 1.0)) do |n|
          x = n * DT
          f = f0 * (1.0 + 0.7 * SoundSynth.smooth(x / 0.05))
          phase += f * DT
          phase2 += f * 2.71 * DT
          (Math.sin(TAU * phase) + 0.35 * Math.sin(TAU * phase2) * Math.exp(-x / 0.04)) * Math.exp(-x / 0.09)
        end
        SoundSynth.noise_burst(track, SoundSynth.frames(start), rng, 6000.0, 1.0, 0.0002, 0.0015, amp * 0.8)
      end
      track
    end

    private def tick(rng : Noise) : Track
      track = Track.seconds(0.045)
      SoundSynth.noise_burst(track, 0, rng, 5000.0, 1.2, 0.0001, 0.0012, 1.0)
      SoundSynth.modes(track, 0, 2400.0, {1.0}, {1.0}, {0.006}, 0.4)
      track
    end

    # "Ta-da-DAAA!" brass stinger.
    private def perfect : Track
      track = Track.seconds(1.25)
      SoundInst.brass(track, 0, 0.08, SoundSynth.mtof(67.0), 0.7, -0.2, attack: 0.008)
      SoundInst.brass(track, SoundSynth.frames(0.11), 0.08, SoundSynth.mtof(72.0), 0.7, 0.2, attack: 0.008)
      chord = { {72, -0.4}, {76, 0.3}, {79, -0.1}, {84, 0.4} }
      chord.each do |(midi, pan)|
        SoundInst.brass(track, SoundSynth.frames(0.22), 0.72, SoundSynth.mtof(midi.to_f), 0.55, pan, bright: 1.1, vibrato: 0.016, release: 0.22)
      end
      track
    end

    # Sad trombone: "wah wah wah waaah".
    private def fail : Track
      track = Track.seconds(2.4)
      notes = { {0.0, 0.3, 62}, {0.38, 0.3, 61}, {0.76, 0.3, 60}, {1.14, 0.95, 59} }
      notes.each_with_index do |(start, dur, midi), index|
        last = index == 3
        SoundInst.brass(track, SoundSynth.frames(start), dur, SoundSynth.mtof(midi.to_f - 12.0), 0.8,
          bright: 0.6, vibrato: last ? 0.03 : 0.004, scoop: 0.06, wah: 1.0, release: last ? 0.2 : 0.06)
      end
      track
    end

    private def pop : Track
      track = Track.seconds(0.09)
      phase = 0.0
      track.voice(0, track.frames) do |n|
        x = n * DT
        phase += (300.0 + 900.0 * Math.exp(-x / 0.012)) * DT
        Math.sin(TAU * phase) * Math.exp(-x / 0.025) * {x / 0.001, 1.0}.min
      end
      track
    end

    # One snore cycle ending in silence, so it can loop or repeat.
    private def snore(rng : Noise) : Track
      track = Track.seconds(3.4)
      f1 = SVF.new(480.0, 4.0)
      f2 = SVF.new(950.0, 5.0)
      phase = 0.0
      inhale = SoundSynth.frames(1.35)
      track.voice(SoundSynth.frames(0.1), inhale) do |n|
        x = n * DT
        p = n / inhale
        flutter = 0.5 + 0.5 * Math.sin(TAU * 27.0 * x)
        flutter = 0.3 + 0.7 * flutter ** 3
        phase += 72.0 * DT
        phase -= 1.0 if phase >= 1.0
        w = rng.white * 0.6 + SoundSynth.saw(phase, 72.0 * DT) * 0.5 * flutter
        f1.process(w)
        f2.process(w)
        (f1.peak + f2.peak * 0.5) * flutter * Math.sin(Math::PI * p) ** 0.8 * 3.0
      end
      exhale = SoundSynth.frames(1.1)
      breath = SVF.new(1300.0, 1.2)
      lips = OnePole.new(2500.0)
      track.voice(SoundSynth.frames(1.75), exhale, 0.3) do |n|
        x = n * DT
        p = n / exhale
        breath.process(rng.white)
        puff = rng.white * Math.exp(-x / 0.025) * 0.5
        lips.lp(breath.peak * 1.6 + puff) * (1.0 - p) ** 1.5 * {x / 0.01, 1.0}.min
      end
      track
    end

    # --- Voices ------------------------------------------------------------

    private def say(word : Symbol) : Track
      speech = case word
               when :para
                 SoundSpeech.new(1.15, drive: 2.6, seed: 11)
                   .stop('p', 'a').vowel('a', 0.12, 235.0, 255.0).tap
                   .vowel('a', 0.46, 300.0, 205.0, glide: 0.03)
               when :bayad
                 SoundSpeech.new(1.12, drive: 2.2, seed: 12)
                   .stop('b').vowel('a', 0.1, 205.0, 215.0).consonant('y', 0.055)
                   .vowel('a', 0.22, 270.0, 250.0).stop('d', 'o').pause(0.02)
                   .stop('p', 'o').vowel('o', 0.3, 245.0, 185.0)
               when :aray
                 SoundSpeech.new(1.22, drive: 2.8, seed: 13)
                   .vowel('a', 0.13, 230.0, 250.0).tap
                   .vowel('a', 0.17, 330.0, 345.0).vowel('e', 0.06, 345.0, 330.0, glide: 0.04)
                   .vowel('i', 0.24, 330.0, 240.0, glide: 0.06)
               when :puno
                 SoundSpeech.new(1.1, drive: 2.5, seed: 14)
                   .stop('p', 'u').vowel('u', 0.12, 225.0, 235.0).consonant('n', 0.06)
                   .vowel('o', 0.22, 280.0, 255.0).consonant('n', 0.05)
                   .vowel('a', 0.34, 265.0, 190.0)
               when :tahoo
                 SoundSpeech.new(1.0, drive: 1.3, vibrato: 0.018, seed: 15)
                   .stop('t', 'a').vowel('a', 0.38, 196.0, 200.0).h('o', 0.08)
                   .vowel('o', 0.2, 246.0, 247.0).vowel('u', 1.15, 247.0, 240.0, glide: 0.25)
               when :balut
                 SoundSpeech.new(0.98, drive: 1.4, vibrato: 0.02, seed: 16)
                   .stop('b').vowel('a', 0.16, 185.0, 196.0).consonant('l', 0.06)
                   .vowel('u', 0.8, 247.0, 244.0, glide: 0.05).stop('t', 'u')
               when :barker
                 barker
               when :salamat
                 # Warm and quick: "sa-la-MAT!"
                 SoundSpeech.new(1.14, drive: 1.8, seed: 21)
                   .consonant('s', 0.09).vowel('a', 0.09, 225.0, 235.0).consonant('l', 0.05)
                   .vowel('a', 0.1, 240.0, 255.0).consonant('m', 0.06)
                   .vowel('a', 0.26, 290.0, 215.0, glide: 0.04).stop('t', 'a')
               when :galing
                 # Delighted, pitch climbing: "ga-LING!"
                 SoundSpeech.new(1.16, drive: 2.0, vibrato: 0.01, seed: 22)
                   .stop('g').vowel('a', 0.12, 240.0, 290.0).consonant('l', 0.05)
                   .vowel('i', 0.3, 330.0, 380.0, glide: 0.05).consonant('n', 0.12)
               when :hoy
                 # A shouted, gravelly "HOY!"
                 SoundSpeech.new(1.05, rough: 0.35, drive: 3.0, seed: 23)
                   .h('o', 0.08).vowel('o', 0.16, 250.0, 300.0)
                   .diphthong('o', 'i', 0.3, 300.0, 200.0)
               when :lampas
                 # Exasperated: "lam-PAS!"
                 SoundSpeech.new(1.12, drive: 2.4, seed: 24)
                   .consonant('l', 0.05).vowel('a', 0.14, 240.0, 255.0).consonant('m', 0.07)
                   .stop('p', 'a').vowel('a', 0.26, 310.0, 215.0, glide: 0.04).consonant('s', 0.15)
               when :baba
                 # The driver at the end of the line: "ba-BA na la-HAT!"
                 SoundSpeech.new(1.0, rough: 0.25, drive: 3.0, seed: 25)
                   .stop('b').vowel('a', 0.1, 190.0, 200.0).stop('b')
                   .vowel('a', 0.2, 250.0, 235.0).consonant('n', 0.05).vowel('a', 0.1, 220.0, 215.0).pause(0.04)
                   .consonant('l', 0.05).vowel('a', 0.1, 225.0, 235.0).h('a', 0.07)
                   .vowel('a', 0.32, 290.0, 205.0, glide: 0.03).stop('t', 'a')
               when :oorah
                 SoundSpeech.new(0.9, rough: 0.6, drive: 3.2, seed: 17)
                   .vowel('u', 0.22, 108.0, 122.0).tap
                   .vowel('a', 0.55, 150.0, 102.0, glide: 0.05).h('a', 0.08)
               else
                 SoundSpeech.new(1.15, breath: 1.0, drive: 1.5, seed: 18)
                   .h('a', 0.05).vowel('a', 0.12, 420.0, 470.0, amp: 0.12, glide: 0.02)
                   .h('e', 0.18)
               end
      track = Track.seconds(speech.duration)
      speech.render(track)
      track
    end

    # Rhythmic barker chant: "Cubao! Cubao! Quiapo! Quiapo! Lawton! Sakay na!"
    private def barker : SoundSpeech
      s = SoundSpeech.new(1.05, drive: 2.4, seed: 19)
      2.times do |k|
        lift = k * 12.0
        s.stop('k', 'u').vowel('u', 0.1, 200.0 + lift, 205.0 + lift).stop('b', 'a')
          .diphthong('a', 'o', 0.3, 260.0 + lift, 215.0 + lift).pause(0.1)
      end
      2.times do |k|
        lift = k * 12.0
        s.stop('k', 'i').vowel('i', 0.08, 205.0 + lift, 210.0 + lift).vowel('a', 0.2, 262.0 + lift, 250.0 + lift)
          .stop('p', 'o').vowel('o', 0.16, 220.0 + lift, 200.0 + lift).pause(0.12)
      end
      s.consonant('l', 0.05).vowel('a', 0.22, 255.0, 250.0).consonant('w', 0.05).stop('t', 'o')
        .vowel('o', 0.12, 215.0, 210.0).consonant('n', 0.08).pause(0.16)
      s.consonant('s', 0.08).vowel('a', 0.1, 210.0, 215.0).stop('k', 'a')
        .diphthong('a', 'i', 0.26, 275.0, 255.0).consonant('n', 0.05).vowel('a', 0.3, 240.0, 190.0)
      s
    end
  end
end
