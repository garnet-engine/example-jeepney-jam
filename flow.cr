module JeepneyJam
  # The app's flow, as one continuous scene from the title to the finish.
  # The title's own frozen run becomes the player's run: PLAY opens the
  # difficulty picker, picking eases the freeze back to full speed while the
  # camera spins round (Intro), the tutorial plays out on that same street
  # (Tutorial), control passes to the player (Running), and the last fare
  # turns into the ride home and the nap in the yard (Outro, Finish).
  # Restarts and autoplay start a fresh run straight into Running.
  #
  # This class only keeps the mode and decides the transitions; App runs
  # the scenes, so the rules here can be checked without a renderer.
  class Flow
    enum Mode
      # The menu over the frozen title moment.
      Title
      # The difficulty picker, over the same moment.
      Picker
      # The frozen moment eases back to full speed as the camera spins round.
      Intro
      # The cinematic tutorial: scripted driving with pauses to explain.
      Tutorial
      # The player drives.
      Running
      Paused
      # Everybody out, the drive home and the parking.
      Outro
      # The results over the napping driver.
      Finish
      # Back out of the yard onto the road: into play again, or on to the
      # title's crash just past the yard.
      Leaving
    end

    # Seconds the intro takes to spin round and come up to speed.
    INTRO = 3.4

    getter mode = Mode::Title
    # Seconds spent in the current mode.
    getter clock = 0.0
    getter difficulty = Difficulty::OneWay
    # Whether the tutorial has ever been seen (kept with the records).
    property? tutorial_seen = false
    # Whether this run plays the tutorial after the intro.
    getter? tutorial = false
    @wants_tutorial = false

    # Whether a run is on screen and its world steps.
    def driving? : Bool
      @mode.intro? || @mode.tutorial? || @mode.running? || @mode.outro? || @mode.finish? || @mode.leaving?
    end

    # Whether the player has the controls.
    def control? : Bool
      @mode.running?
    end

    def advance(dt : Float64) : Nil
      @clock += dt
    end

    # PLAY (or HOW TO PLAY, with `tutorial`) on the title opens the picker.
    def play(tutorial = false) : Nil
      return unless @mode.title?
      @wants_tutorial = tutorial
      enter(Mode::Picker)
    end

    def pick(difficulty : Difficulty) : Nil
      @difficulty = difficulty
    end

    # Back from the picker to the menu.
    def back : Nil
      enter(Mode::Title) if @mode.picker?
    end

    # Starts the chosen difficulty from the picker: the intro plays, then the
    # tutorial when asked for or never seen.
    def go : Nil
      return unless @mode.picker?
      @tutorial = @wants_tutorial || !@tutorial_seen
      enter(Mode::Intro)
    end

    # Whether the intro has spun round and should hand on.
    def intro_done? : Bool
      @mode.intro? && @clock >= INTRO
    end

    # From the intro to the tutorial or straight to control.
    def after_intro : Nil
      return unless @mode.intro?
      @tutorial ? enter(Mode::Tutorial) : control
    end

    # Skipping the tutorial, during the intro or the tutorial itself.
    def skip : Nil
      case @mode
      when .intro?
        @tutorial = false
        @tutorial_seen = true
      when .tutorial?
        control
      end
    end

    # The player takes over (the tutorial is over, done or skipped).
    def control : Nil
      return unless @mode.intro? || @mode.tutorial?
      @tutorial_seen = true if @mode.tutorial? || @tutorial
      @tutorial = false
      enter(Mode::Running)
    end

    # A fresh run straight into play: restarts, AGAIN and autoplay.
    def start(difficulty : Difficulty) : Nil
      @difficulty = difficulty
      @tutorial = false
      enter(Mode::Running)
    end

    def pause : Nil
      enter(Mode::Paused, keep_clock: true) if @mode.running?
    end

    def resume : Nil
      enter(Mode::Running, keep_clock: true) if @mode.paused?
    end

    # The goal is reached: the ride home begins.
    def finished : Nil
      enter(Mode::Outro) if @mode.running?
    end

    # The jeepney is parked and he is asleep: the results come up.
    def parked : Nil
      enter(Mode::Finish) if @mode.outro?
    end

    # AGAIN or TITLE from the results: he drives back out of the yard.
    def leave : Nil
      enter(Mode::Leaving) if @mode.finish?
    end

    # Out on the road again after AGAIN: the player has the controls.
    def again : Nil
      return unless @mode.leaving?
      @tutorial = false
      enter(Mode::Running)
    end

    def to_title : Nil
      @tutorial = false
      enter(Mode::Title)
    end

    private def enter(mode : Mode, keep_clock = false) : Nil
      @mode = mode
      @clock = 0.0 unless keep_clock
    end
  end
end
