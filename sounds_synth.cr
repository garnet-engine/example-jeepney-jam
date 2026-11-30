# Small procedural synthesis kit shared by the Jeepney Jam sound bank and music.
# Everything renders into Float64 stereo tracks at 48 kHz and is converted to
# normalized Float32 once at the end.
module JeepneyJam
  module SoundSynth
    RATE = 48_000
    DT   = 1.0 / RATE
    TAU  = Math::TAU

    def self.mtof(midi : Float64) : Float64
      440.0 * 2.0 ** ((midi - 69.0) / 12.0)
    end

    def self.frames(seconds : Float64) : Int32
      (seconds * RATE).round.to_i
    end

    def self.smooth(x : Float64) : Float64
      x = x.clamp(0.0, 1.0)
      x * x * (3.0 - 2.0 * x)
    end

    # Xorshift noise: fast, deterministic per seed.
    class Noise
      def initialize(seed : Int32)
        @state = (seed.to_u32! &* 2654435761_u32) | 1_u32
      end

      def next_u : UInt32
        s = @state
        s ^= s << 13
        s ^= s >> 17
        s ^= s << 5
        @state = s
      end

      # Uniform in [0, 1).
      def unit : Float64
        next_u.to_f64 / 4294967296.0
      end

      # Uniform in [-1, 1).
      def white : Float64
        unit * 2.0 - 1.0
      end

      def range(a : Float64, b : Float64) : Float64
        a + (b - a) * unit
      end

      def chance(p : Float64) : Bool
        unit < p
      end
    end

    # Topology-preserving state-variable filter (Simper). Use as a local variable.
    struct SVF
      getter low = 0.0, band = 0.0, high = 0.0
      @g = 0.0
      @k = 1.0
      @a1 = 0.0
      @a2 = 0.0
      @a3 = 0.0
      @ic1 = 0.0
      @ic2 = 0.0

      def initialize(freq : Float64, q : Float64 = 0.707)
        tune(freq, q)
      end

      def tune(freq : Float64, q : Float64 = 0.707) : Nil
        f = freq.clamp(10.0, RATE * 0.45)
        @g = Math.tan(Math::PI * f / RATE)
        @k = 1.0 / q
        @a1 = 1.0 / (1.0 + @g * (@g + @k))
        @a2 = @g * @a1
        @a3 = @g * @a2
      end

      def process(x : Float64) : Nil
        v3 = x - @ic2
        v1 = @a1 * @ic1 + @a2 * v3
        v2 = @ic2 + @a2 * @ic1 + @a3 * v3
        @ic1 = 2.0 * v1 - @ic1
        @ic2 = 2.0 * v2 - @ic2
        @low = v2
        @band = v1
        @high = x - @k * v1 - v2
      end

      # Band output normalized to unity gain at the centre frequency.
      def peak : Float64
        @band * @k
      end
    end

    struct OnePole
      @a = 0.0
      getter y = 0.0

      def initialize(freq : Float64)
        tune(freq)
      end

      def tune(freq : Float64) : Nil
        @a = 1.0 - Math.exp(-TAU * freq.clamp(1.0, RATE * 0.45) / RATE)
      end

      def lp(x : Float64) : Float64
        @y += @a * (x - @y)
      end

      def hp(x : Float64) : Float64
        x - lp(x)
      end
    end

    @[AlwaysInline]
    def self.blep(t : Float64, dt : Float64) : Float64
      if t < dt
        t /= dt
        t + t - t * t - 1.0
      elsif t > 1.0 - dt
        t = (t - 1.0) / dt
        t * t + t + t + 1.0
      else
        0.0
      end
    end

    # Band-limited sawtooth for a phase in [0, 1) advancing by dt per sample.
    @[AlwaysInline]
    def self.saw(phase : Float64, dt : Float64) : Float64
      2.0 * phase - 1.0 - blep(phase, dt)
    end

    @[AlwaysInline]
    def self.pulse(phase : Float64, dt : Float64, width : Float64 = 0.5) : Float64
      v = phase < width ? 1.0 : -1.0
      p2 = phase - width
      p2 += 1.0 if p2 < 0.0
      v + blep(phase, dt) - blep(p2, dt) - (2.0 * width - 1.0)
    end

    @[AlwaysInline]
    def self.tri(phase : Float64) : Float64
      phase < 0.5 ? 4.0 * phase - 1.0 : 3.0 - 4.0 * phase
    end

    # Attack / decay-to-sustain / release envelope; *hold* is the note length.
    @[AlwaysInline]
    def self.adsr(t : Float64, a : Float64, d : Float64, s : Float64, hold : Float64, r : Float64) : Float64
      level = if t < a
                t / a
              else
                s + (1.0 - s) * Math.exp(-(t - a) / d)
              end
      if t > hold
        at_hold = hold < a ? hold / a : s + (1.0 - s) * Math.exp(-(hold - a) / d)
        level = at_hold * {1.0 - (t - hold) / r, 0.0}.max
      end
      level
    end

    # Stereo accumulation buffer. In wrap mode writes past the end land at the
    # start, which makes rendered loops seamless by construction.
    class Track
      getter left : Slice(Float64)
      getter right : Slice(Float64)
      getter frames : Int32
      getter wrap : Bool

      def initialize(@frames : Int32, @wrap = false)
        @left = Slice(Float64).new(@frames, 0.0)
        @right = Slice(Float64).new(@frames, 0.0)
      end

      def self.seconds(seconds : Float64, wrap = false) : Track
        new(SoundSynth.frames(seconds), wrap)
      end

      # Renders a mono voice of *length* frames starting at *start*: the block
      # receives the local frame index and returns a sample.
      def voice(start : Int32, length : Int32, gain : Float64 = 1.0, pan : Float64 = 0.0, &) : Nil
        angle = (pan.clamp(-1.0, 1.0) + 1.0) * Math::PI / 4.0
        gl = gain * Math.cos(angle) * Math.sqrt(2.0)
        gr = gain * Math.sin(angle) * Math.sqrt(2.0)
        length = {length, @frames - start}.min unless @wrap
        i = start % @frames
        length.times do |n|
          v = yield n
          @left[i] += v * gl
          @right[i] += v * gr
          i += 1
          i = 0 if i == @frames
        end
      end

      # Stereo voice: the block returns {left, right}.
      def stereo(start : Int32, length : Int32, gain : Float64 = 1.0, &) : Nil
        length = {length, @frames - start}.min unless @wrap
        i = start % @frames
        length.times do |n|
          l, r = yield n
          @left[i] += l * gain
          @right[i] += r * gain
          i += 1
          i = 0 if i == @frames
        end
      end

      def peak : Float64
        m = 0.0
        @frames.times do |i|
          a = @left[i].abs
          b = @right[i].abs
          m = a if a > m
          m = b if b > m
        end
        m
      end

      def fade(in_seconds : Float64, out_seconds : Float64) : self
        fi = SoundSynth.frames(in_seconds).clamp(0, @frames)
        fo = SoundSynth.frames(out_seconds).clamp(0, @frames)
        fi.times do |i|
          w = i / fi
          @left[i] *= w
          @right[i] *= w
        end
        fo.times do |i|
          w = i / fo
          j = @frames - 1 - i
          @left[j] *= w
          @right[j] *= w
        end
        self
      end

      # Folds the last *overlap* frames over the start so the result loops
      # seamlessly. Equal-power suits uncorrelated noise; linear suits
      # cycle-aligned material.
      def looped(overlap : Int32, equal_power = true) : Track
        n = @frames - overlap
        out = Track.new(n)
        n.times do |i|
          out.left[i] = @left[i]
          out.right[i] = @right[i]
        end
        overlap.times do |i|
          w = (i + 0.5) / overlap
          win, wout = equal_power ? {Math.sin(w * Math::PI / 2), Math.cos(w * Math::PI / 2)} : {w, 1.0 - w}
          out.left[i] = @left[i] * win + @left[n + i] * wout
          out.right[i] = @right[i] * win + @right[n + i] * wout
        end
        out
      end

      # Gentle saturation that keeps transients but tames rare peaks.
      def saturate(drive : Float64) : self
        norm = 1.0 / Math.tanh(drive)
        @frames.times do |i|
          @left[i] = Math.tanh(@left[i] * drive) * norm
          @right[i] = Math.tanh(@right[i] * drive) * norm
        end
        self
      end

      # Normalized interleaved Float32 samples with the given peak.
      def to_samples(peak : Float64) : Slice(Float32)
        m = self.peak
        scale = m > 1e-9 ? peak / m : 0.0
        out = Slice(Float32).new(@frames * 2)
        @frames.times do |i|
          out[i * 2] = (@left[i] * scale).to_f32
          out[i * 2 + 1] = (@right[i] * scale).to_f32
        end
        out
      end
    end

    # Sum of exponentially decaying sinusoids (modal synthesis), using a
    # rotating phasor instead of per-sample sin calls.
    def self.modes(track : Track, start : Int32, freq : Float64, ratios : Indexable(Float64),
                   amps : Indexable(Float64), decays : Indexable(Float64), gain = 1.0, pan = 0.0) : Nil
      ratios.each_with_index do |ratio, index|
        f = freq * ratio
        next if f >= RATE * 0.45
        decay = decays[index]? || decays.last
        amp = amps[index]? || amps.last
        r = Math.exp(-DT / decay)
        c = Math.cos(TAU * f * DT) * r
        s = Math.sin(TAU * f * DT) * r
        re = amp
        im = 0.0
        length = {frames(decay * 7.0), frames(6.0)}.min
        track.voice(start, length, gain, pan) do
          nre = re * c - im * s
          im = re * s + im * c
          re = nre
          im
        end
      end
    end

    # Noise burst through a band-pass with exponential decay.
    def self.noise_burst(track : Track, start : Int32, noise : Noise, freq : Float64, q : Float64,
                         attack : Float64, decay : Float64, gain = 1.0, pan = 0.0, sweep : Float64 = 1.0) : Nil
      length = frames(attack + decay * 6.0)
      filter = SVF.new(freq, q)
      track.voice(start, length, gain, pan) do |n|
        t = n * DT
        filter.tune(freq * sweep ** (t / (attack + decay * 3.0)), q) if sweep != 1.0 && n % 32 == 0
        filter.process(noise.white)
        env = t < attack ? t / attack : Math.exp(-(t - attack) / decay)
        filter.peak * env
      end
    end
  end
end
