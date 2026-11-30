require "./sounds_synth"

module JeepneyJam
  # A tiny cartoon formant voice: a glottal sawtooth and aspiration noise
  # through three parallel formant band-passes, plus a separate fricative band.
  # Phrases are built as a list of segments whose targets glide into each other.
  class SoundSpeech
    include SoundSynth

    record Seg, dur : Float64, f1 : Float64, f2 : Float64, f3 : Float64,
      voiced : Float64, aspirate : Float64, frication : Float64, fric_freq : Float64,
      pitch0 : Float64, pitch1 : Float64, glide : Float64

    VOWELS = {
      'a' => {780.0, 1250.0, 2550.0},
      'e' => {520.0, 1850.0, 2550.0},
      'i' => {310.0, 2250.0, 2950.0},
      'o' => {540.0, 920.0, 2450.0},
      'u' => {340.0, 800.0, 2300.0},
    }

    @segs = [] of Seg
    @f = {500.0, 1500.0, 2500.0}
    @pitch = 180.0

    # *scale* stretches formants (1.0 adult man, ~1.15 woman, ~1.3 cartoon),
    # *rough* adds growl, *drive* adds shout saturation.
    def initialize(@scale = 1.0, @rough = 0.0, @breath = 0.04, @drive = 1.6, @vibrato = 0.0, @seed = 7)
    end

    private def push(dur, f, voiced, aspirate, frication, fric_freq, p0, p1, glide)
      @segs << Seg.new(dur, f[0], f[1], f[2], voiced, aspirate, frication, fric_freq, p0, p1, glide)
      @f = f
      @pitch = p1
    end

    def vowel(v : Char, dur : Float64, p0 : Float64, p1 : Float64 = p0, amp = 1.0, glide = 0.045) : self
      f = VOWELS[v]
      push(dur, {f[0] * @scale, f[1] * @scale, f[2] * @scale}, amp, @breath * amp, 0.0, 3000.0, p0, p1, glide)
      self
    end

    # Glide between two vowels inside one syllable, e.g. "ao" in "Cubao".
    def diphthong(a : Char, b : Char, dur : Float64, p0 : Float64, p1 : Float64, amp = 1.0) : self
      vowel(a, dur * 0.45, p0, (p0 + p1) / 2, amp)
      vowel(b, dur * 0.55, (p0 + p1) / 2, p1, amp, glide: dur * 0.4)
      self
    end

    def pause(dur : Float64) : self
      push(dur, @f, 0.0, 0.0, 0.0, 3000.0, @pitch, @pitch, 0.01)
      self
    end

    # Plosive: closure then burst (and aspiration for voiceless stops).
    def stop(c : Char, next_vowel : Char = 'a') : self
      voiced = "bdg".includes?(c)
      freq = case c
             when 'p', 'b' then 900.0
             when 't', 'd' then 4200.0
             else               2000.0
             end
      push(voiced ? 0.045 : 0.06, @f, voiced ? 0.12 : 0.0, 0.0, 0.0, freq, @pitch, @pitch, 0.012)
      push(0.012, @f, 0.0, 0.0, voiced ? 0.7 : 1.3, freq, @pitch, @pitch, 0.0)
      target = VOWELS[next_vowel]
      unless voiced
        push(0.03, {target[0] * @scale, target[1] * @scale, target[2] * @scale}, 0.0, 0.8, 0.2, freq, @pitch, @pitch, 0.01)
      end
      self
    end

    # Filipino tapped r: a short dip in level with a lowered third formant.
    def tap : self
      push(0.028, {430.0 * @scale, 1450.0 * @scale, 1800.0 * @scale}, 0.3, 0.05, 0.0, 3000.0, @pitch, @pitch, 0.012)
      self
    end

    def consonant(c : Char, dur : Float64 = 0.06) : self
      case c
      when 'y' then push(dur, scaled(310.0, 2300.0, 3000.0), 0.75, 0.02, 0.0, 3000.0, @pitch, @pitch, 0.02)
      when 'w' then push(dur, scaled(320.0, 650.0, 2300.0), 0.7, 0.02, 0.0, 3000.0, @pitch, @pitch, 0.02)
      when 'l' then push(dur, scaled(380.0, 1100.0, 2650.0), 0.65, 0.02, 0.0, 3000.0, @pitch, @pitch, 0.015)
      when 'n' then push(dur, scaled(270.0, 1600.0, 2600.0), 0.42, 0.0, 0.0, 3000.0, @pitch, @pitch, 0.012)
      when 'm' then push(dur, scaled(260.0, 1000.0, 2400.0), 0.42, 0.0, 0.0, 3000.0, @pitch, @pitch, 0.012)
      when 's' then push(dur, @f, 0.0, 0.0, 0.7, 6500.0, @pitch, @pitch, 0.01)
      when 'h' then push(dur, @f, 0.0, 0.75, 0.05, 2500.0, @pitch, @pitch, 0.01)
      else          raise ArgumentError.new("Unknown consonant #{c}")
      end
      self
    end

    # Aspirated h shaped by the following vowel.
    def h(next_vowel : Char, dur = 0.07) : self
      f = VOWELS[next_vowel]
      push(dur, scaled(*f), 0.0, 0.75, 0.05, 2500.0, @pitch, @pitch, 0.01)
      self
    end

    private def scaled(a : Float64, b : Float64, c : Float64)
      {a * @scale, b * @scale, c * @scale}
    end

    def duration : Float64
      @segs.sum(&.dur) + 0.08
    end

    def render(track : Track, start : Int32 = 0, gain = 1.0, pan = 0.0) : Nil
      noise = Noise.new(@seed)
      control = 32
      total = SoundSynth.frames(duration)
      seg_index = 0
      seg_start = 0.0
      prev = @segs.first? || return
      cur = prev
      f1 = SVF.new(500.0, 6.0)
      f2 = SVF.new(1500.0, 10.0)
      f3 = SVF.new(2500.0, 14.0)
      fric = SVF.new(3000.0, 1.6)
      tilt = OnePole.new(1400.0)
      sv = sa = sf = 0.0
      tv = ta = tf = 0.0
      pitch = cur.pitch0
      target_pitch = pitch
      phase = 0.0
      jitter = 0.0
      odd = false
      drive_norm = 1.0 / Math.tanh(@drive)
      track.voice(start, total, gain, pan) do |n|
        t = n * DT
        if n % control == 0
          while seg_index < @segs.size && t >= seg_start + @segs[seg_index].dur
            seg_start += @segs[seg_index].dur
            prev = @segs[seg_index]
            seg_index += 1
          end
          if seg_index < @segs.size
            cur = @segs[seg_index]
            lt = t - seg_start
            w = cur.glide > 0 ? SoundSynth.smooth(lt / cur.glide) : 1.0
            a1 = prev.f1 + (cur.f1 - prev.f1) * w
            a2 = prev.f2 + (cur.f2 - prev.f2) * w
            a3 = prev.f3 + (cur.f3 - prev.f3) * w
            f1.tune(a1, a1 / 70.0)
            f2.tune(a2, a2 / 95.0)
            f3.tune(a3, a3 / 130.0)
            fric.tune(cur.fric_freq, 1.6)
            tv = cur.voiced
            ta = cur.aspirate
            tf = cur.frication
            target_pitch = cur.pitch0 + (cur.pitch1 - cur.pitch0) * (lt / cur.dur).clamp(0.0, 1.0)
          else
            tv = ta = tf = 0.0
          end
          jitter = jitter * 0.7 + noise.white * 0.3
        end
        sv += (tv - sv) * 0.004
        sa += (ta - sa) * 0.006
        sf += (tf - sf) * 0.02
        pitch += (target_pitch - pitch) * 0.002
        vib = 1.0 + @vibrato * Math.sin(TAU * 5.6 * t) * SoundSynth.smooth(t * 3.0) + jitter * (0.012 + @rough * 0.04)
        dt = pitch * vib * DT
        phase += dt
        if phase >= 1.0
          phase -= 1.0
          odd = !odd
        end
        source = tilt.lp(SoundSynth.saw(phase, dt))
        source *= 1.0 - @rough * 0.55 if odd
        white = noise.white
        excite = source * sv * 2.2 + white * sa * 0.5
        f1.process(excite)
        f2.process(excite)
        f3.process(excite)
        fric.process(white)
        v = f1.peak + f2.peak * 0.7 + f3.peak * 0.35 + fric.peak * sf * 0.5
        Math.tanh(v * @drive) * drive_norm
      end
    end
  end
end
