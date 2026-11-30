require "json"

module JeepneyJam
  # Saved best times per difficulty, and whether the tutorial was seen.
  class Records
    # Whether finishing (or skipping) the tutorial is remembered, so later
    # PLAYs go straight from the intro to control. Off while the tutorial
    # is being tuned: it plays on every PLAY. HOW TO PLAY always plays it.
    REMEMBER_TUTORIAL = false
    TUTORIAL_KEY      = "tutorial-seen"

    getter best = {} of String => Float64
    @path : String

    # Capture and test runs pass a scratch path so they never touch real records.
    def initialize(@path = ENV["JEEPNEY_RECORDS"]? || File.join(ENV["HOME"]? || "/tmp", "Library", "Application Support", "Jeepney Jam", "records.json"))
      load
    end

    private def load : Nil
      if File.exists?(@path)
        JSON.parse(File.read(@path)).as_h.each { |k, v| @best[k] = v.as_f }
      end
    rescue
      @best.clear
    end

    # Times are kept per difficulty (by its enum name) and goal, so changing
    # the goal starts fresh records and new difficulties never clash.
    def self.key(difficulty : Difficulty) : String
      "#{difficulty}-#{Ledger::GOAL}"
    end

    def best(difficulty : Difficulty) : Float64?
      @best[Records.key(difficulty)]?
    end

    def tutorial_seen? : Bool
      REMEMBER_TUTORIAL && @best.has_key?(TUTORIAL_KEY)
    end

    def mark_tutorial_seen : Nil
      return unless REMEMBER_TUTORIAL && !@best.has_key?(TUTORIAL_KEY)
      @best[TUTORIAL_KEY] = 1.0
      save
    end

    # Records a time and returns true when it is a new best.
    def submit(difficulty : Difficulty, time : Float64) : Bool
      previous = @best[Records.key(difficulty)]?
      return false if previous && previous <= time
      @best[Records.key(difficulty)] = time
      save
    end

    # Times per (location, auto_steer) pair matching the multi-route picker.
    def self.key_for(location : Location, assist : Bool) : String
      "#{location.key}-#{assist ? "Assist" : "Manual"}-#{Ledger::GOAL}"
    end

    def best_for(location : Location, assist : Bool) : Float64?
      @best[Records.key_for(location, assist)]?
    end

    def submit_for(location : Location, assist : Bool, time : Float64) : Bool
      k = Records.key_for(location, assist)
      previous = @best[k]?
      return false if previous && previous <= time
      @best[k] = time
      save
    end

    private def save : Bool
      Dir.mkdir_p(File.dirname(@path))
      temp = @path + ".tmp"
      File.write(temp, @best.to_json)
      File.rename(temp, @path)
      true
    rescue
      false
    end
  end
end
