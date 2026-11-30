module JeepneyJam
  # The three Philippine routes: bustling Barangay town, scenic Coastal island
  # highway, and wide two-way Makati/BGC business avenue with signals.
  enum Location
    Barangay
    Coastal
    Makati

    def label : String
      case self
      in .barangay? then "TOWN"
      in .coastal?  then "ISLAND"
      in .makati?   then "CITY"
      end
    end

    def short_label : String
      label
    end

    def key : String
      case self
      in .barangay? then "Barangay"
      in .coastal?  then "Coastal"
      in .makati?   then "Makati"
      end
    end

    def blurb : String
      case self
      in .barangay? then "Bustling town street · Same-way · ₱1 hits"
      in .coastal?  then "Karst cliffs & surf coast · Same-way · ₱1 hits"
      in .makati?   then "Wide skyline ave · Two-way & signals · 2x fares & hits"
      end
    end

    def fare_scale : Int32
      makati? ? 2 : 1
    end

    def oncoming? : Bool
      makati?
    end

    def road_width : Float64
      case self
      in .barangay? then 10.5
      in .coastal?  then 11.2
      in .makati?   then 15.2
      end
    end

    def windiness : Float64
      case self
      in .barangay? then 1.0
      in .coastal?  then 1.28
      in .makati?   then 0.55
      end
    end

    def hit_charge : Int32
      makati? ? 2 : 1
    end

    def impact_scale : Float64
      makati? ? 1.75 : 1.0
    end

    def intersections? : Bool
      makati?
    end

    def road_style : Int32
      case self
      in .barangay? then 0
      in .coastal?  then 1
      in .makati?   then 2
      end
    end

    def road_tint : Int32
      case self
      in .barangay? then 0x5d5a5c
      in .coastal?  then 0x76716a
      in .makati?   then 0x585c66
      end
    end

    def self.parse_env(name : String?) : Location
      case name.try(&.downcase.strip)
      when "coastal", "island", "beach" then Location::Coastal
      when "makati", "city", "bgc"      then Location::Makati
      else                                   Location::Barangay
      end
    end
  end

  # Selectable lighting presets plus live local system clock.
  enum TimePreset
    Dawn
    Day
    Sunset
    Night
    Live

    def label : String
      case self
      in .dawn?   then "DAWN"
      in .day?    then "DAY"
      in .sunset? then "SUNSET"
      in .night?  then "NIGHT"
      in .live?   then "LIVE CLOCK"
      end
    end

    def key : String
      to_s
    end

    def hour : Float64
      case self
      in .dawn?   then 6.2
      in .day?    then 11.2
      in .sunset? then 17.75
      in .night?  then 21.75
      in .live?   then TimeOfDay.system_hour
      end
    end

    def self.parse_env(name : String?) : TimePreset
      case name.try(&.downcase.strip)
      when "dawn", "morning"         then TimePreset::Dawn
      when "sunset", "dusk", "golden" then TimePreset::Sunset
      when "night", "midnight"       then TimePreset::Night
      when "live", "clock", "now"    then TimePreset::Live
      else                                TimePreset::Day
      end
    end
  end

  # Smooth continuous 24-hour lighting model matching the Godot 9-keyframe curve.
  module TimeOfDay
    record Keyframe, hour : Float64, sun : V, moon : V, sun_color : Color, sun_power : Float32,
      ambient : Color, fill_color : Color, fill_power : Float32, sky : Color, zenith : Color,
      haze : Float32, strength : Float32, scatter : Float32, night : Float32, glow : Float32

    record Sample, sun_dir : V, moon_dir : V, light_dir : V, sun_color : Color, sun_power : Float32,
      ambient : Color, fill_color : Color, fill_power : Float32, sky : Color, zenith : Color,
      haze : Float32, strength : Float32, scatter : Float32, night : Float32, glow : Float32

    KEYFRAMES = [
      Keyframe.new(0.0, JeepneyJam.v(-0.35, -0.65, 0.35), JeepneyJam.v(0.32, 0.72, 0.52),
        JeepneyJam.rgb(0x98b8ff), 0.62_f32, JeepneyJam.rgb(0x465282), JeepneyJam.rgb(0x6e8ee0), 0.28_f32,
        JeepneyJam.rgb(0x1b274b), JeepneyJam.rgb(0x090d24), 0.0088_f32, 0.55_f32, 0.008_f32, 1.0_f32, 1.0_f32),
      Keyframe.new(5.0, JeepneyJam.v(-0.78, -0.10, 0.45), JeepneyJam.v(0.55, 0.35, 0.45),
        JeepneyJam.rgb(0xc898b0), 0.46_f32, JeepneyJam.rgb(0x424064), JeepneyJam.rgb(0x8294d8), 0.24_f32,
        JeepneyJam.rgb(0x463d68), JeepneyJam.rgb(0x141a3e), 0.0088_f32, 0.58_f32, 0.012_f32, 0.85_f32, 0.88_f32),
      Keyframe.new(6.2, JeepneyJam.v(-0.76, 0.26, 0.50), JeepneyJam.v(0.65, -0.25, 0.40),
        JeepneyJam.rgb(0xffc38c), 0.92_f32, JeepneyJam.rgb(0x887b9c), JeepneyJam.rgb(0x9ec0ff), 0.22_f32,
        JeepneyJam.rgb(0xf7cbb0), JeepneyJam.rgb(0x5c84cc), 0.0082_f32, 0.66_f32, 0.025_f32, 0.14_f32, 0.28_f32),
      Keyframe.new(9.0, JeepneyJam.v(-0.55, 0.72, 0.40), JeepneyJam.v(0.45, -0.60, 0.35),
        JeepneyJam.rgb(0xfff0d4), 0.96_f32, JeepneyJam.rgb(0x888492), JeepneyJam.rgb(0x9fc8ff), 0.18_f32,
        JeepneyJam.rgb(0xbce2f2), JeepneyJam.rgb(0x3f8fd8), 0.0075_f32, 0.62_f32, 0.012_f32, 0.0_f32, 0.0_f32),
      Keyframe.new(12.0, JeepneyJam.v(-0.40, 0.84, 0.34), JeepneyJam.v(0.35, -0.78, 0.35),
        JeepneyJam.rgb(0xfff3dc), 0.98_f32, JeepneyJam.rgb(0x8c8892), JeepneyJam.rgb(0x9fc8ff), 0.17_f32,
        JeepneyJam.rgb(0xc2e6f4), JeepneyJam.rgb(0x3a8cd8), 0.0075_f32, 0.62_f32, 0.012_f32, 0.0_f32, 0.0_f32),
      Keyframe.new(15.5, JeepneyJam.v(0.38, 0.68, 0.45), JeepneyJam.v(-0.45, -0.58, 0.40),
        JeepneyJam.rgb(0xffe6be), 1.0_f32, JeepneyJam.rgb(0x8a8090), JeepneyJam.rgb(0x98beff), 0.19_f32,
        JeepneyJam.rgb(0xd8e0e4), JeepneyJam.rgb(0x4688cf), 0.0078_f32, 0.64_f32, 0.016_f32, 0.0_f32, 0.0_f32),
      Keyframe.new(17.75, JeepneyJam.v(0.70, 0.24, 0.56), JeepneyJam.v(-0.62, -0.10, 0.45),
        JeepneyJam.rgb(0xff9f58), 1.12_f32, JeepneyJam.rgb(0x765c82), JeepneyJam.rgb(0x8ea4ec), 0.23_f32,
        JeepneyJam.rgb(0xf49d72), JeepneyJam.rgb(0x4e4a96), 0.0095_f32, 0.70_f32, 0.032_f32, 0.22_f32, 0.55_f32),
      Keyframe.new(19.2, JeepneyJam.v(0.75, -0.18, 0.48), JeepneyJam.v(-0.32, 0.42, 0.62),
        JeepneyJam.rgb(0x989ee0), 0.54_f32, JeepneyJam.rgb(0x3a3b64), JeepneyJam.rgb(0x6e88da), 0.25_f32,
        JeepneyJam.rgb(0x282854), JeepneyJam.rgb(0x0d112a), 0.0090_f32, 0.58_f32, 0.010_f32, 0.88_f32, 0.94_f32),
      Keyframe.new(21.75, JeepneyJam.v(0.45, -0.58, 0.40), JeepneyJam.v(0.36, 0.66, 0.56),
        JeepneyJam.rgb(0x9cbcff), 0.65_f32, JeepneyJam.rgb(0x485686), JeepneyJam.rgb(0x7496e8), 0.28_f32,
        JeepneyJam.rgb(0x1e2c52), JeepneyJam.rgb(0x0a1028), 0.0088_f32, 0.56_f32, 0.008_f32, 1.0_f32, 1.0_f32),
    ]

    def self.system_hour : Float64
      now = Time.local
      now.hour.to_f64 + now.minute.to_f64 / 60.0 + now.second.to_f64 / 3600.0
    end

    def self.format_hour(hour : Float64) : String
      h = hour % 24.0
      h += 24.0 if h < 0
      hi = h.floor.to_i
      mi = ((h - hi) * 60.0).floor.to_i
      ampm = hi < 12 ? "AM" : "PM"
      h12 = hi % 12
      h12 = 12 if h12 == 0
      "%d:%02d %s" % {h12, mi, ampm}
    end

    def self.mix(a : Color, b : Color, t : Float32) : Color
      Color.new(a.red + (b.red - a.red) * t, a.green + (b.green - a.green) * t, a.blue + (b.blue - a.blue) * t, 1_f32)
    end

    def self.mix_f(a : Float32, b : Float32, t : Float32) : Float32
      a + (b - a) * t
    end

    def self.sample(hour : Float64) : Sample
      h = hour % 24.0
      h += 24.0 if h < 0
      keys = KEYFRAMES
      a = keys.last
      b = keys.first
      h0 = a.hour
      h1 = b.hour + 24.0
      (0...(keys.size - 1)).each do |i|
        if h >= keys[i].hour && h < keys[i + 1].hour
          a = keys[i]
          b = keys[i + 1]
          h0 = a.hour
          h1 = b.hour
          break
        end
      end
      hh = h < h0 ? h + 24.0 : h
      u = ((hh - h0) / {h1 - h0, 1e-4}.max).clamp(0.0, 1.0)
      t = (u * u * (3.0 - 2.0 * u)).to_f32
      sun_v = (a.sun + (b.sun - a.sun) * t).normalized
      moon_v = (a.moon + (b.moon - a.moon) * t).normalized
      night = mix_f(a.night, b.night, t)
      # Use sun while above horizon, smoothly handing primary key light to the moon at night.
      key_dir = if sun_v.y >= 0.08_f32
                  sun_v
                elsif night > 0.65_f32
                  moon_v
                else
                  k = ((0.08_f32 - sun_v.y) / 0.22_f32).clamp(0_f32, 1_f32)
                  d = sun_v + (moon_v - sun_v) * k
                  d.y < 0.14_f32 ? JeepneyJam.v(d.x, 0.14_f32, d.z).normalized : d.normalized
                end
      Sample.new(
        sun_dir: sun_v,
        moon_dir: moon_v,
        light_dir: key_dir,
        sun_color: mix(a.sun_color, b.sun_color, t),
        sun_power: mix_f(a.sun_power, b.sun_power, t),
        ambient: mix(a.ambient, b.ambient, t),
        fill_color: mix(a.fill_color, b.fill_color, t),
        fill_power: mix_f(a.fill_power, b.fill_power, t),
        sky: mix(a.sky, b.sky, t),
        zenith: mix(a.zenith, b.zenith, t),
        haze: mix_f(a.haze, b.haze, t),
        strength: mix_f(a.strength, b.strength, t),
        scatter: mix_f(a.scatter, b.scatter, t),
        night: night,
        glow: mix_f(a.glow, b.glow, t),
      )
    end
  end
end
