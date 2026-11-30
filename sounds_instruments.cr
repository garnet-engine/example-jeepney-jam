require "./sounds_synth"

module JeepneyJam
  # Synth instruments shared by the music and the stingers. Each renders one
  # note into a track at a frame offset.
  module SoundInst
    include SoundSynth
    extend self

    # Three detuned band-limited saws through a low-pass whose cutoff follows
    # the amplitude, with a scoop into pitch and delayed vibrato. *wah* sweeps
    # a plunger-mute band-pass across each note instead.
    def brass(track : Track, at : Int32, dur : Float64, freq : Float64, gain = 1.0, pan = 0.0,
              bright = 1.0, vibrato = 0.010, scoop = 0.035, wah = 0.0, release = 0.08, attack = 0.016) : Nil
      len = SoundSynth.frames(dur + release)
      p0 = 0.0
      p1 = 0.31
      p2 = 0.67
      filter = SVF.new(freq * 2.0, 0.9)
      mute = SVF.new(800.0, 2.5)
      track.voice(at, len, gain, pan) do |n|
        x = n * DT
        env = SoundSynth.adsr(x, attack, 0.14, 0.78, dur, release)
        bend = 1.0 - scoop * Math.exp(-x / 0.028)
        vib = 1.0 + vibrato * Math.sin(TAU * 5.4 * x) * SoundSynth.smooth((x - 0.15) / 0.25)
        f = freq * bend * vib
        if n % 16 == 0
          cutoff = freq * (1.3 + 6.0 * bright * env ** 1.4)
          filter.tune({cutoff, 13000.0}.min, 0.95)
          if wah > 0
            open = Math.sin(Math::PI * {x / {dur, 0.05}.max, 1.0}.min)
            mute.tune(freq * (1.2 + wah * 3.5 * open), 2.5)
          end
        end
        d0 = f * DT
        d1 = d0 * 1.0047
        d2 = d0 * 0.9958
        p0 += d0
        p0 -= 1.0 if p0 >= 1.0
        p1 += d1
        p1 -= 1.0 if p1 >= 1.0
        p2 += d2
        p2 -= 1.0 if p2 >= 1.0
        s = (SoundSynth.saw(p0, d0) + SoundSynth.saw(p1, d1) + SoundSynth.saw(p2, d2)) * 0.33
        filter.process(s)
        y = filter.low
        if wah > 0
          mute.process(y)
          y = mute.peak * 1.4 + y * 0.15
        end
        Math.tanh(y * 1.7) * env
      end
    end

    def kick(track : Track, at : Int32, gain = 1.0, pitch = 1.0) : Nil
      phase = 0.0
      track.voice(at, SoundSynth.frames(0.36), gain) do |n|
        x = n * DT
        f = (54.0 + 120.0 * Math.exp(-x / 0.03)) * pitch
        phase += f * DT
        env = Math.exp(-x / 0.12) * {x / 0.002, 1.0}.min
        click = Math.exp(-x / 0.0015) * 0.35
        Math.tanh(1.6 * Math.sin(TAU * phase) * env) + click * Math.sin(TAU * 3200.0 * x)
      end
    end

    def clap(track : Track, at : Int32, noise : Noise, gain = 1.0, pan = 0.0) : Nil
      filter = SVF.new(1250.0, 1.1)
      track.voice(at, SoundSynth.frames(0.3), gain, pan) do |n|
        x = n * DT
        env = if x < 0.026
                Math.exp(-((x * 1000.0) % 8.7) / 2.2)
              else
                Math.exp(-(x - 0.026) / 0.075)
              end
        filter.process(noise.white)
        filter.peak * env * 1.6
      end
    end

    def snare(track : Track, at : Int32, noise : Noise, gain = 1.0, pan = 0.0) : Nil
      hp = OnePole.new(1500.0)
      phase = 0.0
      track.voice(at, SoundSynth.frames(0.25), gain, pan) do |n|
        x = n * DT
        phase += (190.0 - 30.0 * x) * DT
        body = Math.sin(TAU * phase) * Math.exp(-x / 0.05)
        rattle = hp.hp(noise.white) * Math.exp(-x / 0.07)
        body * 0.6 + rattle * 0.8
      end
    end

    def hat(track : Track, at : Int32, noise : Noise, gain = 1.0, open = false, pan = 0.0) : Nil
      filter = SVF.new(8500.0, 0.8)
      decay = open ? 0.22 : 0.032
      track.voice(at, SoundSynth.frames(decay * 5.0), gain, pan) do |n|
        x = n * DT
        filter.process(noise.white)
        filter.high * Math.exp(-x / decay)
      end
    end

    def shaker(track : Track, at : Int32, noise : Noise, gain = 1.0, pan = 0.0) : Nil
      filter = SVF.new(6500.0, 1.0)
      track.voice(at, SoundSynth.frames(0.12), gain, pan) do |n|
        x = n * DT
        filter.process(noise.white)
        env = x < 0.018 ? (x / 0.018) ** 2 : Math.exp(-(x - 0.018) / 0.03)
        filter.peak * env
      end
    end

    def cowbell(track : Track, at : Int32, gain = 1.0, pan = 0.0) : Nil
      a = 0.0
      b = 0.0
      filter = SVF.new(1100.0, 2.0)
      track.voice(at, SoundSynth.frames(0.4), gain, pan) do |n|
        x = n * DT
        da = 562.0 * DT
        db = 845.0 * DT
        a += da
        a -= 1.0 if a >= 1.0
        b += db
        b -= 1.0 if b >= 1.0
        filter.process(SoundSynth.pulse(a, da) + SoundSynth.pulse(b, db))
        env = Math.exp(-x / 0.012) * 0.6 + Math.exp(-x / 0.09) * 0.4
        filter.peak * env
      end
    end

    def timbale(track : Track, at : Int32, noise : Noise, freq : Float64, gain = 1.0, pan = 0.0) : Nil
      SoundSynth.modes(track, at, freq, {1.0, 1.51, 2.27}, {1.0, 0.45, 0.25}, {0.16, 0.09, 0.05}, gain * 0.7, pan)
      SoundSynth.noise_burst(track, at, noise, 3500.0, 0.9, 0.0005, 0.006, gain * 0.6, pan)
    end

    def crash(track : Track, at : Int32, noise : Noise, gain = 1.0, pan = 0.0) : Nil
      filter = SVF.new(6000.0, 0.7)
      shimmer = SVF.new(9500.0, 3.0)
      track.voice(at, SoundSynth.frames(1.8), gain, pan) do |n|
        x = n * DT
        w = noise.white
        filter.process(w)
        shimmer.process(w)
        (filter.high + shimmer.peak * 0.5) * Math.exp(-x / 0.45) * {x / 0.003, 1.0}.min
      end
    end

    def bass(track : Track, at : Int32, dur : Float64, freq : Float64, gain = 1.0) : Nil
      phase = 0.0
      filter = SVF.new(900.0, 1.3)
      track.voice(at, SoundSynth.frames(dur + 0.04), gain) do |n|
        x = n * DT
        d = freq * DT
        phase += d
        phase -= 1.0 if phase >= 1.0
        if n % 16 == 0
          filter.tune(freq * 1.5 + 1500.0 * Math.exp(-x / 0.06), 1.3)
        end
        filter.process(SoundSynth.saw(phase, d) * 0.6 + SoundSynth.pulse(phase, d, 0.3) * 0.4)
        env = SoundSynth.adsr(x, 0.004, 0.12, 0.7, dur, 0.035)
        sub = Math.sin(TAU * phase)
        Math.tanh((filter.low + sub * 0.7) * 1.3) * env
      end
    end

    # Short drawbar-organ chop for off-beat chords.
    def organ(track : Track, at : Int32, dur : Float64, freq : Float64, gain = 1.0, pan = 0.0) : Nil
      phase = 0.0
      track.voice(at, SoundSynth.frames(dur + 0.03), gain, pan) do |n|
        x = n * DT
        phase += freq * DT
        phase -= 1.0 if phase >= 1.0
        a = TAU * phase
        v = Math.sin(a) + 0.6 * Math.sin(2.0 * a) + 0.35 * Math.sin(3.0 * a) + 0.2 * Math.sin(4.0 * a) + 0.1 * Math.sin(6.0 * a)
        env = SoundSynth.adsr(x, 0.003, 0.05, 0.6, dur, 0.025)
        v * env * 0.45
      end
    end

    def marimba(track : Track, at : Int32, freq : Float64, gain = 1.0, pan = 0.0) : Nil
      decay = 0.5 * (440.0 / freq) ** 0.35
      SoundSynth.modes(track, at, freq, {1.0, 3.93, 9.2}, {1.0, 0.22, 0.05}, {decay, decay * 0.22, 0.03}, gain, pan)
    end

    # Karplus-Strong plucked string with an all-pass fractional delay for tuning.
    def pluck(track : Track, at : Int32, freq : Float64, noise : Noise, gain = 1.0, pan = 0.0,
              decay = 1.4, brightness = 0.5, length = 2.0) : Nil
      period = RATE / freq - 0.5
      size = period.floor.to_i
      frac = period - size
      if frac < 0.1
        size -= 1
        frac += 1.0
      end
      c = (1.0 - frac) / (1.0 + frac)
      buffer = Slice(Float64).new(size, 0.0)
      smoothing = OnePole.new(800.0 + 6000.0 * brightness)
      size.times { |i| buffer[i] = smoothing.lp(noise.white) }
      mean = buffer.sum / size
      size.times { |i| buffer[i] -= mean }
      damp = 10.0 ** (-3.0 * (size + frac + 0.5) / (decay * RATE))
      index = 0
      last = buffer[size - 1]
      ap_x = 0.0
      ap_y = 0.0
      body = SVF.new(420.0, 1.2)
      track.voice(at, SoundSynth.frames(length), gain, pan) do |n|
        current = buffer[index]
        averaged = (current + last) * 0.5 * damp
        last = current
        tuned = c * averaged + ap_x - c * ap_y
        ap_x = averaged
        ap_y = tuned
        buffer[index] = tuned
        index += 1
        index = 0 if index == size
        body.process(current)
        (current + body.peak * 0.25) * (n < 48 ? n / 48.0 : 1.0)
      end
    end

    def upright(track : Track, at : Int32, dur : Float64, freq : Float64, gain = 1.0) : Nil
      phase = 0.0
      track.voice(at, SoundSynth.frames(dur + 0.1), gain) do |n|
        x = n * DT
        phase += freq * DT
        phase -= 1.0 if phase >= 1.0
        a = TAU * phase
        env = SoundSynth.adsr(x, 0.006, 0.35, 0.25, dur, 0.09)
        (Math.sin(a) + 0.35 * Math.sin(2.0 * a) * Math.exp(-x / 0.08) + 0.12 * Math.sin(3.0 * a)) * env
      end
    end

    # Lazy whistled melody: sine with portamento from *from* and slow vibrato.
    def whistle(track : Track, at : Int32, dur : Float64, freq : Float64, from : Float64, noise : Noise,
                gain = 1.0, pan = 0.0) : Nil
      phase = 0.0
      breath = SVF.new(freq * 2.0, 3.0)
      track.voice(at, SoundSynth.frames(dur + 0.08), gain, pan) do |n|
        x = n * DT
        glide = SoundSynth.smooth(x / 0.09)
        f = (from + (freq - from) * glide) * (1.0 + 0.008 * Math.sin(TAU * 4.8 * x) * SoundSynth.smooth((x - 0.2) / 0.3))
        phase += f * DT
        phase -= 1.0 if phase >= 1.0
        env = SoundSynth.adsr(x, 0.04, 0.3, 0.75, dur, 0.07)
        breath.process(noise.white)
        (Math.sin(TAU * phase) + 0.08 * Math.sin(2.0 * TAU * phase) + breath.peak * 0.12) * env
      end
    end

    def brush(track : Track, at : Int32, noise : Noise, gain = 1.0, pan = 0.0, length = 0.12) : Nil
      filter = SVF.new(3500.0, 0.6)
      track.voice(at, SoundSynth.frames(length * 2.0), gain, pan) do |n|
        x = n * DT
        filter.process(noise.white)
        env = x < length * 0.4 ? x / (length * 0.4) : Math.exp(-(x - length * 0.4) / (length * 0.35))
        filter.peak * env
      end
    end
  end
end
