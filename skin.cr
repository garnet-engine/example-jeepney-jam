module JeepneyJam
  module Characters
    # Skin colour as two person values beside the body sliders and face
    # fields: `skin_tone` (0 lightest .. 1 deepest) and `skin_undertone`
    # (-1 pink, 0 warm, +1 olive), mapped to an sRGB albedo. Sampled locals
    # draw both from their look's seed; profiles fix them.
    module Skin
      TONE      = "skin_tone"
      UNDERTONE = "skin_undertone"

      # sRGB albedo along the tone ramp, interpolated in linear light: fair,
      # light tan, medium brown, brown, deep brown.
      RAMP = [0xf2d3be, 0xdcab88, 0xbf8660, 0x8f5c3e, 0x5a3725]
      # Linear-light multipliers at each end of the undertone axis.
      PINK  = {1.04_f32, 0.92_f32, 0.96_f32}
      OLIVE = {0.95_f32, 1.0_f32, 0.84_f32}

      # Filipino locals: mostly medium brown (morena), from light to deep,
      # warm to olive with a few pinker.
      LOCAL_TONE      = {0.55_f32, 0.11_f32, 0.3_f32, 0.85_f32}
      LOCAL_UNDERTONE = {0.25_f32, 0.3_f32, -0.6_f32, 1_f32}

      # The 0xRRGGBB albedo for a tone and undertone.
      def self.hex(tone : Float32, undertone : Float32) : Int32
        t = tone.clamp(0_f32, 1_f32) * (RAMP.size - 1)
        i = {t.floor.to_i, RAMP.size - 2}.min
        f = t - i
        a = JeepneyJam.rgb(RAMP[i])
        b = JeepneyJam.rgb(RAMP[i + 1])
        rgb = {a.red + (b.red - a.red) * f, a.green + (b.green - a.green) * f, a.blue + (b.blue - a.blue) * f}
        u = undertone.clamp(-1_f32, 1_f32)
        shift = u < 0 ? PINK : OLIVE
        k = u.abs
        channels = (0..2).map do |c|
          linear = (rgb[c] * (1 + (shift[c] - 1) * k)).clamp(0_f32, 1_f32)
          s = linear <= 0.0031308 ? linear * 12.92 : 1.055 * linear ** (1 / 2.4) - 0.055
          (s * 255).round.to_i.clamp(0, 255)
        end
        (channels[0] << 16) | (channels[1] << 8) | channels[2]
      end

      # Lips for a skin albedo: the same skin, darker and redder, so they
      # read as rosy on fair skin and deep red-brown on deep skin (a fixed
      # lip colour turns pale and chalky on deep skin).
      def self.lips(skin : Int32) : Int32
        k = {0.86, 0.6, 0.62}
        channels = {16, 8, 0}.map_with_index { |shift, c| (((skin >> shift) & 0xff) * k[c]).round.to_i }
        (channels[0] << 16) | (channels[1] << 8) | channels[2]
      end

      # The albedo for a person's values, or nil when they have no skin values.
      def self.hex(values : Hash(String, Float32)) : Int32?
        return nil unless tone = values[TONE]?
        hex(tone, values[UNDERTONE]? || 0_f32)
      end

      # A local's tone and undertone from their seed (its own stream, so the
      # body and face draws stay as they were).
      def self.sample(seed : UInt64) : Hash(String, Float32)
        rng = Random::PCG32.new(seed ^ 0x5d1c0f7e_u64)
        values = {} of String => Float32
        {TONE => LOCAL_TONE, UNDERTONE => LOCAL_UNDERTONE}.each do |name, (mean, sd, lo, hi)|
          u1 = {rng.rand, 1e-12}.max
          u2 = rng.rand
          z = ::Math.sqrt(-2 * ::Math.log(u1)) * ::Math.cos(2 * ::Math::PI * u2)
          values[name] = (mean + sd * z).to_f32.clamp(lo, hi)
        end
        values
      end
    end
  end
end
