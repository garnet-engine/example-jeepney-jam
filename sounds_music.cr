require "./sounds_synth"
require "./sounds_instruments"

module JeepneyJam
  # Light stereo room (Schroeder: four combs and two all-passes per side),
  # processed in chunks so music can finish rendering across frames.
  class SoundRoom
    COMBS     = {1557, 1617, 1491, 1422}
    ALLPASSES = {556, 225}
    SPREAD    = 23

    @combs : Array(Slice(Float64))
    @comb_pos : Array(Int32)
    @comb_state : Array(Float64)
    @passes : Array(Slice(Float64))
    @pass_pos : Array(Int32)

    def initialize(@wet : Float64, @feedback = 0.8, @damp = 0.3)
      @combs = [] of Slice(Float64)
      @passes = [] of Slice(Float64)
      2.times do |side|
        COMBS.each { |length| @combs << Slice(Float64).new(length + side * SPREAD, 0.0) }
        ALLPASSES.each { |length| @passes << Slice(Float64).new(length + side * SPREAD, 0.0) }
      end
      @comb_pos = Array.new(@combs.size, 0)
      @comb_state = Array.new(@combs.size, 0.0)
      @pass_pos = Array.new(@passes.size, 0)
    end

    # Processes frames [from, to) in place unless *dry_run*, which only warms
    # the tail state (used to wrap the loop's end into its start).
    def process(track : SoundSynth::Track, from : Int32, to : Int32, dry_run = false) : Nil
      (from...to).each do |i|
        input = (track.left[i] + track.right[i]) * 0.5 * 0.12
        l = side(0, input)
        r = side(1, input)
        next if dry_run
        track.left[i] += l * @wet
        track.right[i] += r * @wet
      end
    end

    private def side(s : Int32, input : Float64) : Float64
      out = 0.0
      4.times do |k|
        index = s * 4 + k
        buffer = @combs[index]
        pos = @comb_pos[index]
        y = buffer[pos]
        @comb_state[index] = y * (1.0 - @damp) + @comb_state[index] * @damp
        buffer[pos] = input + @comb_state[index] * @feedback
        pos += 1
        @comb_pos[index] = pos == buffer.size ? 0 : pos
        out += y
      end
      2.times do |k|
        index = s * 2 + k
        buffer = @passes[index]
        pos = @pass_pos[index]
        delayed = buffer[pos]
        buffer[pos] = out + delayed * 0.5
        out = delayed - out * 0.5
        pos += 1
        @pass_pos[index] = pos == buffer.size ? 0 : pos
      end
      out
    end
  end

  # One original music loop rendered note by note. `step` renders within a
  # time budget so the game can spread generation over frames; `samples`
  # finishes synchronously.
  class SoundMusic
    include SoundSynth

    TRACKS   = {:title, :main, :finish}
    PEAK     =    0.8
    LOUDNESS =    0.2
    CHUNK    = 24_000

    getter name : Symbol
    getter bpm : Float64
    getter bars : Int32
    getter track : Track
    getter beat_frames : Int32
    @jobs = [] of {Int32, Proc(Int32, Nil)}
    @next = 0
    @room : SoundRoom
    @room_pos = -1
    @measure_pos = 0
    @energy = 0.0
    @out_pos = 0
    @out : Slice(Float32)?
    @floor_l = OnePole.new(32.0)
    @floor_r = OnePole.new(32.0)
    @samples : Slice(Float32)?
    @noise : Noise

    def initialize(@name : Symbol)
      @bpm, @bars, wet = case name
                         when :main   then {125.0, 16, 0.22}
                         when :title  then {125.0, 8, 0.3}
                         when :finish then {80.0, 8, 0.38}
                         else              raise ArgumentError.new("Unknown music track #{name}")
                         end
      @beat_frames = (RATE * 60.0 / @bpm).round.to_i
      @track = Track.new(@beat_frames * 4 * @bars, wrap: true)
      @room = SoundRoom.new(wet)
      @noise = Noise.new(name.to_s.chars.sum(&.ord))
      case name
      when :main  then compose_main
      when :title then compose_title
      else             compose_finish
      end
      @jobs.sort_by! { |job| job[0] }
    end

    def bar_frames : Int32
      @beat_frames * 4
    end

    def done? : Bool
      !@samples.nil?
    end

    # Renders until *budget* elapses; true once the loop is complete.
    def step(budget : Time::Span) : Bool
      deadline = Time.instant + budget
      until done?
        advance
        break if Time.instant >= deadline
      end
      done?
    end

    def samples : Slice(Float32)
      until done?
        advance
      end
      @samples.not_nil!
    end

    # Work after the notes, each step bounded to a chunk of frames: warm the
    # filters on the loop's tail, then high-pass and reverb, measure loudness
    # and convert with a soft knee.
    private def advance : Nil
      if @next < @jobs.size
        at, job = @jobs[@next]
        job.call(at)
        @next += 1
      elsif @room_pos < 0
        warm = {SoundSynth.frames(1.5), @track.frames}.min
        (@track.frames - warm...@track.frames).each do |i|
          @floor_l.hp(@track.left[i])
          @floor_r.hp(@track.right[i])
        end
        @room.process(@track, @track.frames - warm, @track.frames, dry_run: true)
        @room_pos = 0
      elsif @room_pos < @track.frames
        to = {@room_pos + CHUNK, @track.frames}.min
        (@room_pos...to).each do |i|
          @track.left[i] = @floor_l.hp(@track.left[i])
          @track.right[i] = @floor_r.hp(@track.right[i])
        end
        @room.process(@track, @room_pos, to)
        @room_pos = to
      elsif @measure_pos < @track.frames
        to = {@measure_pos + CHUNK * 4, @track.frames}.min
        (@measure_pos...to).each { |i| @energy += @track.left[i] ** 2 + @track.right[i] ** 2 }
        @measure_pos = to
      else
        out = @out ||= Slice(Float32).new(@track.frames * 2)
        rms = Math.sqrt(@energy / (2 * @track.frames))
        scale = rms > 1e-9 ? LOUDNESS / rms : 0.0
        knee = PEAK * 0.7
        room = PEAK - knee
        to = {@out_pos + CHUNK * 2, @track.frames}.min
        (@out_pos...to).each do |i|
          out[i * 2] = limit(@track.left[i] * scale, knee, room)
          out[i * 2 + 1] = limit(@track.right[i] * scale, knee, room)
        end
        @out_pos = to
        @samples = out if to == @track.frames
      end
    end

    private def limit(x : Float64, knee : Float64, room : Float64) : Float32
      a = x.abs
      return x.to_f32 if a <= knee
      ((x < 0 ? -1.0 : 1.0) * (knee + room * Math.tanh((a - knee) / room))).to_f32
    end

    private def note(bar : Int32, beat : Float64, &block : Int32 -> Nil) : Nil
      frame = ((bar * 4 + beat) * @beat_frames).round.to_i
      @jobs << {frame, block}
    end

    private def hz(midi : Int32 | Float64) : Float64
      SoundSynth.mtof(midi.to_f)
    end

    # --- Main: brassy fiesta / budots-adjacent dance loop, F major, 125 BPM ---

    F_MAJ = {53, 57, 60}
    B_FLT = {58, 62, 65}
    C_MAJ = {55, 60, 64}
    D_MIN = {57, 62, 65}
    C_SEV = {55, 58, 60, 64}
    ROOTS = {F_MAJ => 41, B_FLT => 46, C_MAJ => 36, D_MIN => 38, C_SEV => 36}

    MAIN_CHORDS = [F_MAJ, B_FLT, C_MAJ, F_MAJ, F_MAJ, B_FLT, C_MAJ, C_SEV,
                   D_MIN, B_FLT, F_MAJ, C_MAJ, D_MIN, B_FLT, C_MAJ, C_SEV]

    HOOK = [
      [{0.0, 0.42, 72}, {0.5, 0.2, 72}, {0.75, 0.6, 69}, {1.5, 0.42, 72}, {2.0, 0.7, 77}, {3.0, 0.2, 76}, {3.5, 0.42, 74}],
      [{0.0, 0.42, 74}, {0.5, 0.2, 74}, {0.75, 0.6, 70}, {1.5, 0.42, 74}, {2.0, 1.4, 77}],
      [{0.0, 0.42, 76}, {0.5, 0.2, 76}, {0.75, 0.6, 72}, {1.5, 0.42, 76}, {2.0, 0.7, 79}, {2.75, 0.2, 77}, {3.0, 0.42, 76}, {3.5, 0.42, 74}],
      [{0.0, 1.3, 72}],
    ]
    HOOK_TURN = [{0.0, 0.42, 76}, {0.5, 0.42, 79}, {1.0, 0.42, 82}, {1.5, 0.42, 81}, {2.0, 0.9, 79}]
    CALLS     = [
      [{0.0, 0.42, 69}, {0.5, 0.42, 74}, {1.0, 0.7, 77}, {1.75, 0.2, 76}],
      [{0.0, 0.42, 74}, {0.5, 0.42, 77}, {1.0, 0.7, 82}, {1.75, 0.2, 81}],
      [{0.0, 0.42, 72}, {0.5, 0.42, 77}, {1.0, 0.7, 81}, {1.75, 0.2, 79}],
      [{0.0, 0.42, 79}, {0.5, 0.42, 76}, {1.0, 0.9, 72}],
    ]
    BASS_PATTERN = [{0.0, 0, 0.45}, {0.75, 0, 0.4}, {1.5, 7, 0.4}, {2.0, 12, 0.3}, {2.75, 0, 0.4}, {3.5, 7, 0.35}]

    private def compose_main : Nil
      n = @noise
      @bars.times do |bar|
        chord = MAIN_CHORDS[bar]
        root = ROOTS[chord]
        fill = bar == 7 || bar == 15
        4.times { |beat| note(bar, beat.to_f) { |at| SoundInst.kick(@track, at, 0.85) } }
        {1.0, 3.0}.each do |beat|
          note(bar, beat) { |at| SoundInst.clap(@track, at, n, 0.4, 0.1) }
          note(bar, beat) { |at| SoundInst.snare(@track, at, n, 0.22, -0.1) }
        end
        8.times do |k|
          beat = k * 0.5
          open = k == 7 && bar.odd?
          note(bar, beat + 0.5) { |at| SoundInst.hat(@track, at, n, open ? 0.12 : 0.13, open, 0.35) } unless k == 7 && fill
          note(bar, beat + 0.25) { |at| SoundInst.hat(@track, at, n, 0.045, false, -0.3) }
        end
        if bar % 8 == 0
          note(bar, 0.0) { |at| SoundInst.crash(@track, at, n, 0.22, 0.3) }
        end
        unless fill
          (bar.even? ? {0.0, 1.5, 3.0} : {1.0, 2.0}).each do |beat|
            note(bar, beat) { |at| SoundInst.cowbell(@track, at, 0.16, -0.45) }
          end
        else
          8.times do |k|
            note(bar, 2.0 + k * 0.25) { |at| SoundInst.timbale(@track, at, n, 330.0 + k * 28.0, 0.32 + k * 0.03, k.even? ? -0.4 : 0.4) }
          end
        end
        BASS_PATTERN.each do |(beat, interval, dur)|
          interval = 10 if chord == C_SEV && interval == 7 && beat > 3
          note(bar, beat) { |at| SoundInst.bass(@track, at, dur * 60.0 / @bpm, hz(root + interval), 0.38) }
        end
        {0.5, 1.5, 2.5, 3.5}.each_with_index do |beat, k|
          chord.each do |midi|
            note(bar, beat) { |at| SoundInst.organ(@track, at, 0.09, hz(midi + 12), 0.11, k.even? ? -0.35 : 0.35) }
          end
        end
        main_lead(bar)
      end
    end

    private def main_lead(bar : Int32) : Nil
      phrase = bar % 4
      line = if bar < 8
               bar == 7 ? HOOK_TURN : HOOK[phrase]
             elsif bar == 15
               [] of {Float64, Float64, Int32}
             else
               CALLS[phrase]
             end
      line.each do |(beat, dur, midi)|
        note(bar, beat) { |at| lead(at, dur, midi) }
      end
      if bar == 3
        { {2.5, 0.14}, {3.0, 0.32} }.each { |(beat, dur)| stab(bar, beat, dur, {69, 72, 77}) }
      end
      if bar >= 8 && bar != 15
        voicing = case MAIN_CHORDS[bar]
                  when D_MIN then {65, 69, 74}
                  when B_FLT then {65, 70, 74}
                  when F_MAJ then {65, 69, 72}
                  else            {64, 67, 72}
                  end
        { {2.5, 0.14}, {3.25, 0.3} }.each { |(beat, dur)| stab(bar, beat, dur, voicing) }
      end
      if bar == 15
        { {0.0, 0.18}, {0.75, 0.18}, {1.5, 0.3} }.each { |(beat, dur)| stab(bar, beat, dur, {64, 67, 70, 72}) }
      end
    end

    private def lead(at : Int32, dur : Float64, midi : Int32) : Nil
      seconds = dur * 60.0 / @bpm
      SoundInst.brass(@track, at, seconds, hz(midi), 0.62, 0.0, bright: 1.15, vibrato: seconds > 0.4 ? 0.012 : 0.0)
      SoundInst.brass(@track, at, seconds, hz(midi - 12), 0.18, 0.25, bright: 0.7, vibrato: 0.0, scoop: 0.02)
    end

    private def stab(bar : Int32, beat : Float64, dur : Float64, voicing) : Nil
      voicing.each_with_index do |midi, k|
        pan = (k - (voicing.size - 1) / 2.0) * 0.4
        note(bar, beat) { |at| SoundInst.brass(@track, at, dur * 60.0 / @bpm, hz(midi), 0.26, pan, bright: 1.2, vibrato: 0.0, scoop: 0.05, attack: 0.01) }
      end
    end

    # --- Title: the hook on marimba over shaker and upright, same key ---

    TITLE_CHORDS = [F_MAJ, B_FLT, C_MAJ, F_MAJ, D_MIN, B_FLT, C_MAJ, C_SEV]

    private def compose_title : Nil
      n = @noise
      @bars.times do |bar|
        chord = TITLE_CHORDS[bar]
        root = ROOTS[chord]
        {0.0, 2.0}.each { |beat| note(bar, beat) { |at| SoundInst.kick(@track, at, 0.5, 0.9) } }
        note(bar, 3.5) { |at| SoundInst.kick(@track, at, 0.25, 0.9) } if bar.odd?
        8.times do |k|
          note(bar, k * 0.5) { |at| SoundInst.shaker(@track, at, n, k.odd? ? 0.34 : 0.17, 0.3) }
        end
        {1.0, 3.0}.each { |beat| note(bar, beat) { |at| SoundInst.brush(@track, at, n, 0.16, -0.2, 0.08) } }
        (bar.even? ? {0.0, 1.5, 3.0} : {1.0, 2.0}).each do |beat|
          note(bar, beat) { |at| SoundInst.timbale(@track, at, n, 760.0, 0.1, -0.5) }
        end
        { {0.0, 0, 0.9}, {1.5, 7, 0.4}, {2.0, 12, 0.9}, {3.5, 7, 0.4} }.each do |(beat, interval, dur)|
          note(bar, beat) { |at| SoundInst.upright(@track, at, dur * 60.0 / @bpm, hz(root + interval), 0.55) }
        end
        {0.5, 1.5, 2.5, 3.5}.each do |beat|
          chord.each { |midi| note(bar, beat) { |at| SoundInst.organ(@track, at, 0.07, hz(midi + 12), 0.05, 0.3) } }
        end
        line = case bar
               when 0..2 then HOOK[bar]
               when 3    then [{0.0, 1.3, 72}, {3.0, 0.3, 69}, {3.5, 0.3, 70}]
               when 4..6 then CALLS[bar - 4].map { |(beat, dur, midi)| {beat, dur, midi - 12} }
               else           [{0.0, 0.4, 67}, {0.5, 0.4, 70}, {1.0, 0.4, 72}, {1.5, 0.4, 76}, {2.0, 1.0, 79}]
               end
        line.each do |(beat, dur, midi)|
          note(bar, beat) do |at|
            SoundInst.marimba(@track, at, hz(midi), 0.55, -0.15)
            SoundInst.marimba(@track, at + 2400, hz(midi + 12), 0.12, 0.4) if dur > 0.6
          end
        end
      end
    end

    # --- Finish: lazy sunny afternoon, ukulele and whistling, C major, 80 BPM ---

    UKE = {
      :c   => {67, 60, 64, 72},
      :am  => {69, 60, 64, 69},
      :f   => {69, 60, 65, 69},
      :g7  => {67, 62, 65, 71},
      :dm7 => {69, 62, 65, 72},
    }
    FINISH_BARS = [
      { {0.0, :c, 36} },
      { {0.0, :am, 45} },
      { {0.0, :f, 41} },
      { {0.0, :g7, 43} },
      { {0.0, :c, 36} },
      { {0.0, :am, 45} },
      { {0.0, :dm7, 38}, {2.0, :g7, 43} },
      { {0.0, :c, 36} },
    ]
    STRUMS  = { {0.0, true, 0.85}, {1.0, true, 0.6}, {1.66, false, 0.4}, {2.66, false, 0.5}, {3.0, true, 0.55}, {3.66, false, 0.35} }
    WHISTLE = [
      [{1.0, 1.0, 76}, {2.0, 0.6, 79}, {2.66, 1.2, 76}],
      [{0.0, 1.5, 72}, {2.0, 0.6, 69}, {2.66, 1.0, 72}],
      [{0.0, 0.9, 69}, {1.0, 0.6, 72}, {1.66, 1.2, 77}, {3.0, 0.9, 76}],
      [{0.0, 2.5, 74}],
      [{1.0, 1.0, 76}, {2.0, 0.6, 79}, {2.66, 1.2, 81}],
      [{0.0, 0.9, 79}, {1.0, 0.6, 76}, {1.66, 1.6, 72}],
      [{0.0, 0.9, 74}, {1.0, 0.6, 77}, {1.66, 0.9, 76}, {2.66, 1.0, 74}],
      [{0.0, 2.8, 72}],
    ]

    private def compose_finish : Nil
      n = @noise
      previous = hz(72 + 12)
      @bars.times do |bar|
        changes = FINISH_BARS[bar]
        STRUMS.each do |(beat, down, amp)|
          shape = changes.reverse.find { |change| change[0] <= beat }.not_nil![1]
          strings = UKE[shape]
          4.times do |k|
            string = down ? k : 3 - k
            midi = strings[string]
            note(bar, beat) do |at|
              SoundInst.pluck(@track, at + k * 720, hz(midi), n, amp * 0.9, (string - 1.5) * 0.25,
                decay: 1.1, brightness: down ? 0.45 : 0.3, length: 1.4)
            end
          end
        end
        changes.each do |(beat, _shape, root)|
          span = changes.size > 1 ? 2.0 : 4.0
          note(bar, beat) { |at| SoundInst.upright(@track, at, 0.9 * 60.0 / @bpm, hz(root), 0.17) }
          note(bar, beat + span / 2) { |at| SoundInst.upright(@track, at, 0.8 * 60.0 / @bpm, hz(root + 7), 0.13) }
        end
        {1.0, 3.0}.each { |beat| note(bar, beat) { |at| SoundInst.brush(@track, at, n, 0.13, 0.25, 0.14) } }
        {0.66, 1.66, 2.66, 3.66}.each { |beat| note(bar, beat) { |at| SoundInst.shaker(@track, at, n, 0.06, -0.3) } }
        WHISTLE[bar].each do |(beat, dur, midi)|
          from = previous
          target = hz(midi + 12)
          note(bar, beat) { |at| SoundInst.whistle(@track, at, dur * 60.0 / @bpm, target, from, n, 0.1, 0.1) }
          previous = target
        end
      end
    end
  end
end
