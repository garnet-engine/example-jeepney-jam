require "garnet-audio"
require "./sounds_bank"
require "./sounds_music"

module JeepneyJam
  # All game audio: procedural effects, loops and music on one mixer.
  # Call every method from the main thread and `pump` once per frame.
  # Without an output device (or with enabled = false) every call is a no-op.
  class Soundboard
    alias A = Garnet::Audio

    MAX_SHOTS    =   28
    MAX_SAME     =    4
    RETRIGGER    = 0.03
    MUSIC_FADE   =  0.7
    MUSIC_LEVEL  = 0.85
    MUSIC_BUDGET = 4.milliseconds
    MUSIC_HURRY  = 6.milliseconds
    JITTER       = {:crash_metal, :crash_wood, :crash_glass, :crash_plastic, :splat, :thud, :clang, :coin, :toink, :scrape}
    TRACK_ORDER  = {:title, :main, :finish}

    record Shot, voice : A::Voice, name : Symbol, started : UInt64
    record Fade, voice : A::Voice, from : Float64, start : UInt64

    getter? enabled : Bool = false
    @mixer : A::Mixer?
    @device : A::Device?
    @effects_bus : A::Bus?
    @music_bus : A::Bus?
    @sounds = {} of Symbol => Array(A::Sound)
    @shots = [] of Shot
    @loops = {} of Int32 => A::Voice
    @next_handle = 0
    @random = Random.new(2024)
    @warned = Set(Symbol).new
    @builders = {} of Symbol => SoundMusic
    @tracks = {} of Symbol => {A::Sound, Int32}
    @wanted : Symbol?
    @playing : Symbol?
    @music_voice : A::Voice?
    @music_start = 0_u64
    @music_fade_in = false
    @fades = [] of Fade
    @tempo = 1.0
    @tempo_target = 1.0
    @music_pos = 0.0
    @last_clock = 0_u64

    def self.names : Array(Symbol)
      SoundBank.names
    end

    def initialize(enabled = true)
      return unless enabled
      mixer = A::Mixer.new(max_voices: 96)
      device = begin
        A::Device.new
      rescue ex
        STDERR.puts "Audio output unavailable: #{ex.message}"
        return
      end
      @mixer = mixer
      @effects_bus = mixer.bus
      @music_bus = mixer.bus
      SoundBank.names.each do |name|
        @sounds[name] = Array.new(SoundBank.variants(name)) { |v| A::Sound.new(SoundBank.render(name, v)) }
      end
      device.pump(mixer)
      device.start
      @device = device
      @enabled = true
    rescue ex
      STDERR.puts "Audio disabled: #{ex.message}"
      @device.try(&.close)
      @device = nil
      @mixer = nil
      @enabled = false
    end

    # One-shot effect. Bursts are thinned: a sound retriggered within 30 ms
    # is dropped, at most four copies of a sound play (the oldest is cut) and
    # at most 28 one-shots play overall.
    def play(name : Symbol, gain = 1.0, pan = 0.0, pitch = 1.0) : Nil
      mixer = @mixer || return
      variants = sound(name) || return
      clock = mixer.sample_clock
      window = (RETRIGGER * A::SAMPLE_RATE).to_u64
      same = @shots.select { |shot| shot.name == name }
      return if same.any? { |shot| clock - shot.started < window }
      steal(same.first) if same.size >= MAX_SAME
      steal(@shots.first) if @shots.size >= MAX_SHOTS
      return unless mixer.voice_available?
      pitch *= 1.0 + (@random.rand - 0.5) * 0.1 if JITTER.includes?(name)
      voice = mixer.play(variants.sample(@random), bus: @effects_bus.not_nil!, gain: level(gain),
        pan: pan.to_f32.clamp(-1_f32, 1_f32), pitch: rate(pitch))
      @shots << Shot.new(voice, name, clock)
    end

    # Starts a looping sound (any effect name; :engine, :skid, :crowd,
    # :cicadas, :sizzle and :snore loop seamlessly). Returns a handle.
    def start_loop(name : Symbol, gain = 1.0) : Int32
      @next_handle += 1
      handle = @next_handle
      mixer = @mixer || return handle
      variants = sound(name) || return handle
      return handle unless mixer.voice_available?
      sound = variants.first
      @loops[handle] = mixer.play(sound, bus: @effects_bus.not_nil!, gain: level(gain), loop_frames: {0, sound.frames})
      handle
    end

    def adjust(handle : Int32, gain : Float64, pitch : Float64 = 1.0) : Nil
      mixer = @mixer || return
      voice = @loops[handle]? || return
      return unless mixer.active?(voice)
      mixer.gain(voice, level(gain))
      mixer.pitch(voice, rate(pitch))
    end

    def stop_loop(handle : Int32) : Nil
      mixer = @mixer || return
      voice = @loops.delete(handle) || return
      mixer.stop(voice, notify: false) if mixer.active?(voice)
    end

    # Switches music with a short crossfade. Tracks render in the background
    # during `pump`; a requested track starts as soon as it is ready.
    def music(track : Symbol?) : Nil
      raise ArgumentError.new("Unknown music track #{track}") if track && !SoundMusic::TRACKS.includes?(track)
      @wanted = track
      return unless @mixer
      return if track == @playing
      if track.nil?
        fade_out_current
        @playing = nil
      elsif @tracks.has_key?(track)
        start_music(track)
      end
    end

    # Music speed. Changes snap to whole semitones on the next bar line, so a
    # faster tempo is also a cheerful key change up.
    def music_tempo(rate : Float64) : Nil
      semitones = (12.0 * Math.log2(rate.clamp(0.5, 2.0))).round
      @tempo_target = 2.0 ** (semitones / 12.0)
      @tempo = @tempo_target if @music_voice.nil?
    end

    def volume(master : Float64, effects : Float64, music : Float64) : Nil
      mixer = @mixer || return
      mixer.gain(mixer.master, level(master))
      mixer.gain(@effects_bus.not_nil!, level(effects))
      mixer.gain(@music_bus.not_nil!, level(music))
    end

    def pump : Nil
      mixer = @mixer || return
      device = @device || return
      generate_music
      if (wanted = @wanted) && wanted != @playing && @tracks.has_key?(wanted)
        start_music(wanted)
      end
      update_music(mixer)
      device.pump(mixer)
      finished = mixer.drain_events.map(&.voice).to_set
      @shots.reject! { |shot| finished.includes?(shot.voice) } unless finished.empty?
    end

    # Mixer voices in use (one-shots, loops and music), for debugging.
    def voices : Int32
      @mixer.try(&.voice_count) || 0
    end

    def music_ready?(track : Symbol) : Bool
      @tracks.has_key?(track)
    end

    def close : Nil
      @device.try(&.close)
      @mixer.try(&.close)
      @device = nil
      @mixer = nil
      @enabled = false
    end

    # Renders a music track now instead of across frames.
    def prepare(track : Symbol) : Nil
      return unless @mixer
      return if @tracks.has_key?(track)
      builder = @builders[track]? || SoundMusic.new(track)
      finish_track(track, builder.samples, builder.bar_frames)
    end

    private def sound(name : Symbol) : Array(A::Sound)?
      found = @sounds[name]?
      if found.nil? && !@warned.includes?(name)
        @warned << name
        STDERR.puts "Unknown sound #{name}"
      end
      found
    end

    private def level(gain : Float64) : Float32
      gain.finite? ? gain.to_f32.clamp(0_f32, 1_f32) : 0_f32
    end

    private def rate(pitch : Float64) : Float32
      pitch.finite? ? pitch.to_f32.clamp(0.05_f32, 8_f32) : 1_f32
    end

    private def steal(shot : Shot) : Nil
      mixer = @mixer.not_nil!
      mixer.stop(shot.voice, notify: false) if mixer.active?(shot.voice)
      @shots.delete(shot)
    end

    private def generate_music : Nil
      pending = TRACK_ORDER.reject { |name| @tracks.has_key?(name) }
      return if pending.empty?
      wanted = @wanted
      name = wanted && pending.includes?(wanted) ? wanted : pending.first
      builder = @builders[name] ||= SoundMusic.new(name)
      if builder.step(name == wanted ? MUSIC_HURRY : MUSIC_BUDGET)
        finish_track(name, builder.samples, builder.bar_frames)
      end
    end

    private def finish_track(name : Symbol, samples : Slice(Float32), bar_frames : Int32) : Nil
      @tracks[name] = {A::Sound.new(samples), bar_frames}
      @builders.delete(name)
    end

    private def start_music(name : Symbol) : Nil
      mixer = @mixer.not_nil!
      sound, _bar = @tracks[name]
      fading_in = !@music_voice.nil?
      fade_out_current
      @tempo = @tempo_target
      @music_pos = 0.0
      @last_clock = mixer.sample_clock
      @music_voice = mixer.play(sound, bus: @music_bus.not_nil!, gain: fading_in ? 0_f32 : MUSIC_LEVEL.to_f32,
        pitch: @tempo.to_f32, loop_frames: {0, sound.frames})
      @music_start = mixer.sample_clock
      @music_fade_in = fading_in
      @playing = name
    end

    private def fade_out_current : Nil
      mixer = @mixer.not_nil!
      if voice = @music_voice
        @fades << Fade.new(voice, current_music_gain(mixer), mixer.sample_clock) if mixer.active?(voice)
      end
      @music_voice = nil
    end

    private def current_music_gain(mixer : A::Mixer) : Float64
      return MUSIC_LEVEL unless @music_fade_in
      progress = (mixer.sample_clock - @music_start).to_f / (MUSIC_FADE * A::SAMPLE_RATE)
      MUSIC_LEVEL * progress.clamp(0.0, 1.0)
    end

    private def update_music(mixer : A::Mixer) : Nil
      clock = mixer.sample_clock
      fade_frames = MUSIC_FADE * A::SAMPLE_RATE
      @fades.reject! do |fade|
        progress = (clock - fade.start).to_f / fade_frames
        if progress >= 1.0 || !mixer.active?(fade.voice)
          mixer.stop(fade.voice, notify: false) if mixer.active?(fade.voice)
          true
        else
          mixer.gain(fade.voice, (fade.from * (1.0 - progress)).to_f32)
          false
        end
      end
      voice = @music_voice || return
      return unless mixer.active?(voice)
      if @music_fade_in
        gain = current_music_gain(mixer)
        mixer.gain(voice, gain.to_f32)
        @music_fade_in = false if gain >= MUSIC_LEVEL
      end
      playing = @playing || return
      bar = @tracks[playing][1].to_f
      before = @music_pos
      @music_pos += (clock - @last_clock).to_f * @tempo
      @last_clock = clock
      if @tempo != @tempo_target && (@music_pos / bar).floor != (before / bar).floor
        @tempo = @tempo_target
        mixer.pitch(voice, @tempo.to_f32)
      end
    end
  end
end
