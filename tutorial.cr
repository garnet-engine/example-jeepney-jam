module JeepneyJam
  # The intro tutorial: the real game on the street the title froze, driven
  # by the autopilot with a staged hailer (Town#summon) on a short trip. At
  # each beat time slows to a freeze and a caption explains what is on
  # screen, with an arrow at it; ENTER or a tap carries on. Skippable at
  # any time. When it ends the same run is handed to the player.
  #
  # One pickup and one drop-off show every outcome: after each take the
  # tape rewinds (the jeepney backs up along its own track while the world
  # holds still), something is changed, and it plays again: too far, too
  # close, then aboard; a good throw, a miss, then a perfect one.
  class Tutorial
    # Hosts word the controls (see ios.cr).
    class_property steer_hint = "A / D or the arrow keys steer."
    class_property swing_hint = "Q / E (or J / L) swing the open back out, left or right."
    class_property hold_hint = "hold the swing toward the door"
    class_property next_hint = "ENTER >"
    class_property skip_label = "SKIP >>"

    enum Beat
      Steer
      Weave
      Hail
      Pickup
      Pin
      Dial
      Fare
      Hits
      Special
      SpecialRide
      Goal
      Done
    end

    # A caption: title, body paragraphs, what its arrow points at (a world
    # point, a HUD element, or nothing) and what it must keep clear of.
    record Card, title : String, body : Array(String), at : Proc(V?)? = nil, hud : Symbol? = nil, clear : Symbol? = nil

    # Where a take starts from, to rewind to.
    record Mark, drive : Drive::State, ledger : Ledger, traffic : Array(Town::TrafficState)

    # The pickup's takes in order, and the drop-off's.
    PICKUPS = [:short, :bowled, :board]
    THROWS  = [:good, :miss, :perfect]
    # How far beyond the middle of the dive band each pickup take sweeps.
    OFFSETS = {short: 1.0, bowled: -1.4, board: 0.0}
    MAX_TAKES = 5
    REWIND    = 1.3
    # Seconds the "TAKE n" slate shows after a rewind.
    SLATE = 1.4

    getter beat = Beat::Steer
    # Seconds in the current beat (real time).
    getter time = 0.0
    getter cards = [] of Card
    # Captions shown so far, for captures and tests.
    getter shown = [] of String
    # Rewinds so far, for captures and tests.
    getter rewinds = 0
    @card_age = 0.0
    @clock = 0.0
    @scale_to = 1.0
    @hailer : Person? = nil
    @rider : Person? = nil
    @tries = 0
    @seen = Set(Symbol).new
    @focus : Proc(V?)? = nil

    # The take being played: what it is meant to show and what it did.
    @want = :short
    @outcome : Symbol? = nil
    @outcome_at = 0.0
    @takes = 0
    @done_takes = [] of Symbol
    @mark : Mark? = nil
    # The jeepney's front axle pose each step since the mark.
    @track = [] of Tuple(Float64, Float64, Float64, Float64)
    @rewinding : Float64? = nil
    @slate = -1.0
    # The hailer's spot and fare, and the rider's seat, to put them back.
    @spot : Tuple(Float64, Float64, Float32, Fare)? = nil
    @seat : Tuple(Fare, Int32)? = nil
    @explained = Set(Beat).new
    # A side-on shot of the dive while a pickup take plays out: where it
    # looks and how much of it shows over the chase camera.
    @shot : Tuple(V, V)? = nil
    @shot_weight = 0.0
    @shot_on = false
    @passes = 0

    def initialize(@run : Run)
      @run.town.scripted = true
      @run.town.short_trips = true
      @run.hud.conceal
    end

    def done? : Bool
      @beat.done?
    end

    # Whether a caption is up, waiting for ENTER or a tap.
    def waiting? : Bool
      !@cards.empty?
    end

    def rewinding? : Bool
      !@rewinding.nil?
    end

    def card : Card?
      @cards.first?
    end

    # ENTER or a tap: the next caption, or back into motion.
    def next : Nil
      return if @cards.empty? || @card_age < 0.3
      @cards.shift
      @card_age = 0.0
      return unless @cards.empty?
      @scale_to = 1.0
      advance
    end

    # The inputs for one fixed step: the autopilot, except while weaving
    # and when the tutorial lets go of the dial on purpose.
    def inputs : Tuple(Float64, Float64)
      return {0.0, 0.0} if rewinding?
      if @beat.weave?
        return {@run.steer_to(::Math.sin(@time * 2.6) * 1.7), 0.0}
      end
      steer, swing = @run.autopilot
      if dial = @run.town.dial
        side = @run.town.dial_side
        dial.forced = case @want
                      when :perfect then Dial::Result::Perfect
                      when :good    then Dial::Result::Good
                      when :miss    then Dial::Result::Miss
                      end
        error = (dial.arm - dial.target).abs
        release = !waiting? && case @want
                  when :perfect then dial.arm_result.perfect?
                  when :good    then dial.arm_result.good? && error > dial.wedge * 0.55
                  else               dial.elapsed > 0.3 && error > dial.wedge * 1.8
                  end
        swing = release ? 0.0 : -side.to_f
      end
      {steer, swing}
    end

    # Called after each fixed step with what happened in it.
    def observe(events : Array(Happening)) : Nil
      events.each { |e| @seen << e.kind }
      return unless @mark && !rewinding? && @run.time_scale >= Run::FROZEN
      d = @run.drive
      @track << {d.x, d.z, d.heading, d.speed}
    end

    def update(dt : Float64) : Nil
      @clock += dt
      # Beat clocks only run while the world does: reading a caption takes
      # as long as it takes.
      @time += dt if @cards.empty?
      @card_age += dt
      @slate -= dt if @slate > 0
      film(dt)
      if (at = @rewinding)
        rewind(at + dt)
        return
      end
      ease(dt)
      # The dial keeps sweeping while it's explained.
      if waiting? && card.try(&.clear) == :dial
        @run.town.dial.try(&.idle(dt))
      end
      return unless @cards.empty?
      case @beat
      when .steer?
        pause(card_steer) if @time > 0.6
      when .weave?
        # The hailer is already waiting up ahead while it weaves, so their
        # captions follow straight on.
        summon_hailer if @hailer.nil?
        near = @hailer.try { |p| distance(p.actor.position, @run.drive.rear) < 40 }
        enter(Beat::Hail) if (@time > 1.2 && near) || @time > 2.4
      when .hail?
        hail
      when .pickup?
        pickup
      when .pin?
        pin
      when .dial?
        dial
      when .fare?
        fare
      when .hits?
        hits
      when .special?
        special
      when .special_ride?
        ride
      when .goal?
        @run.hud.show(:clock)
        @run.hud.show(:pesos)
        pause(Card.new("REACH #{@run.hud.lettering.peso}#{Ledger::GOAL}!", ["As fast as you can: the clock starts when you go.",
          "Every second counts. Under 2:30 is GOLD."], hud: :clock))
      end
    end

    # Eases the run's clock toward the beat's speed: a quick slide into a
    # freeze, a gentler return.
    private def ease(dt : Float64) : Nil
      ts = @run.time_scale
      rate = @scale_to < ts ? 7.0 : 3.5
      ts += (@scale_to - ts) * (1 - ::Math.exp(-dt * rate))
      ts = 0.0 if @scale_to == 0 && ts < Run::FROZEN * 1.5
      ts = 1.0 if @scale_to == 1 && ts > 0.995
      @run.time_scale = ts
    end

    # Freezes on a run of captions.
    private def pause(*cards : Card) : Nil
      pause_all(cards.to_a)
    end

    private def pause_all(cards : Array(Card)) : Nil
      cards.each do |c|
        @cards << c
        @shown << c.title
      end
      @card_age = 0.0
      @scale_to = 0.0
    end

    private def enter(beat : Beat) : Nil
      @beat = beat
      @time = 0.0
      @seen.clear
    end

    # What happens once the captions of the current beat are read.
    private def advance : Nil
      case @beat
      when .steer?  then enter(Beat::Weave)
      when .pickup? then after_pickup if @outcome
      when .fare?   then after_throw if @outcome
      when .hits?   then enter(Beat::Special)
      when .goal?   then enter(Beat::Done)
      end
    end

    private def card_steer : Card
      lines = [Tutorial.steer_hint]
      if @run.difficulty.assist?
        lines << "The jeepney follows the road by itself and drifts back to the middle, where traffic keeps clear. Hands off, you hit nothing... and earn nothing."
      else
        lines << "NO AUTO-STEER: the jeepney won't follow the road. Steer it round every bend yourself."
      end
      Card.new("STEER", lines, at: jeep)
    end

    private def jeep : Proc(V?)
      run = @run
      -> { (run.drive.center + JeepneyJam.v(0, 2.8, 0)).as(V?) }
    end

    private def rear : Proc(V?)
      run = @run
      -> { (run.drive.rear + JeepneyJam.v(0, 1.8, 0)).as(V?) }
    end

    # --- Takes and rewinds ------------------------------------------------------

    # Starts recording a take from here.
    private def mark : Nil
      @mark = Mark.new(@run.drive.state, @run.ledger.snapshot, @run.town.traffic_state)
      @run.keep_from = @run.drive.s
      @track.clear
    end

    # What the next take shows: the first of `order` not yet seen, the
    # success last.
    private def next_want(order : Array(Symbol)) : Symbol
      order.find { |o| !@done_takes.includes?(o) } || order.last
    end

    private def start_rewind : Nil
      @shot_on = false
      @rewinding = 0.0
      @rewinds += 1
      @cards.clear
      @scale_to = 0.0
      @run.time_scale = 0.0
      # Whoever the take was about is back where they started, waiting.
      if @beat.pickup? || @beat.hail?
        if (p = @hailer) && (spot = @spot)
          s, lateral, yaw, fare = spot
          @hailer = @run.town.restage_hailer(p, s, lateral, yaw, fare)
        end
      elsif (r = @rider) && (seat = @seat)
        @run.town.reseat(r, seat[0], seat[1])
      end
    end

    # The jeepney backs along its own track, fast, then the take restarts.
    private def rewind(at : Float64) : Nil
      @rewinding = at
      duration = (@track.size * Run::STEP / 4).clamp(0.7, REWIND)
      k = Comic.smooth(at / duration)
      unless @track.empty?
        i = ((@track.size - 1) * (1 - k)).round.to_i.clamp(0, @track.size - 1)
        x, z, heading, speed = @track[i]
        @run.scrub(x, z, heading, speed * 0.0)
      end
      return if at < duration + 0.15
      mark = @mark.not_nil!
      @run.rewind_to(mark.drive)
      @run.ledger.restore(mark.ledger)
      @run.town.restore_traffic(mark.traffic)
      @track.clear
      @rewinding = nil
      @slate = SLATE
      @outcome = nil
      @seen.clear
      @time = 0.0
      @scale_to = 1.0
      @run.time_scale = 0.25
      if @beat.pickup? || @beat.hail?
        @run.pickup_offset = OFFSETS[@want] * 0.5 ** @passes
        @beat = Beat::Pickup
      else
        @beat = Beat::Dial
      end
    end

    # --- Pick up --------------------------------------------------------------

    private def summon_hailer : Nil
      @tries += 1
      @want = next_want(PICKUPS)
      @run.pickup_offset = OFFSETS[@want]
      @hailer = @run.town.summon(Role::Local, 20, near: 52.0)
    end

    private def hail : Nil
      summon_hailer if @hailer.nil?
      return enter(Beat::Hits) unless @hailer
      p = @hailer.not_nil!
      return enter(Beat::Hits) unless p.state == :hail
      d = distance(p.actor.position, @run.drive.rear)
      # The take starts before the autopilot lines up for the swing.
      if @mark.nil? && d < 36
        @spot = {p.s, p.lateral, p.yaw, p.fare.not_nil!}
        mark
      end
      # Close enough to read the badge.
      return unless d < 15
      at_badge = -> { (p.actor.position + JeepneyJam.v(0, 2.3, 0)).as(V?) }
      at_feet = -> { (p.actor.position + JeepneyJam.v(0, 0.2, 0)).as(V?) }
      enter(Beat::Pickup)
      @takes = 1
      pause(Card.new("SOMEONE'S HAILING!", ["A raised hand and a floating badge: they want a ride. Each coin on the badge is #{@run.hud.lettering.peso}10 of fare."], at: at_badge),
        Card.new("SWING THE BACK", [Tutorial.swing_hint, "Sweep the open back past them while they're in the GREEN ring, and they dive in."], at: at_feet))
    end

    private def pickup : Nil
      @run.town.forced_dive = @want if (p = @hailer) && p.state == :hail
      # Slow right down from the dive to watch how it goes, from the side.
      if (p = @hailer) && p.state == :dive
        @scale_to = 0.25
        side_shot(p) unless @shot_on || @want == :board
      end
      if @outcome.nil?
        @outcome = pickup_outcome
        @outcome_at = @time
        if @outcome && @outcome != :passed
          @scale_to = 0.25
          @hailer.try { |q| side_shot(q) } unless @shot_on || @outcome == :board
        end
        return
      end
      outcome = @outcome.not_nil!
      return if @time - @outcome_at < 0.3
      peso = @run.hud.lettering.peso
      case outcome
      when :board
        @run.hud.show(:seats)
        pause(Card.new("BAYAD PO!", ["Aboard! There are twelve seats. When they're full, nobody else fits."], at: rear))
      when :short
        pause(Card.new("TOO FAR!", ["Swing past from too far out and they belly-flop short of the door. Get a little closer."], at: hailer_at))
      when :bowled
        pause(Card.new("TOO CLOSE!", ["Right on top of them, in the RED, and you bowl them over. That costs #{peso}1. Aim between the two."], at: hailer_at))
      else
        # Passed without a dive: just run it again.
        after_pickup
      end
    end

    private def hailer_at : Proc(V?)
      p = @hailer
      -> { p.try { |q| (q.actor.position + JeepneyJam.v(0, 1.2, 0)).as(V?) } }
    end

    # How the take went, once it has: nil while it's still going.
    private def pickup_outcome : Symbol?
      p = @hailer || return :passed
      case p.state
      when :seated, :board then :board
      when :hail           then @time > 12 ? :passed : nil
      when :dive           then nil
      when :ragdoll, :getup, :fist
        p.outcome == :short ? :short : :bowled
      else :passed
      end
    end

    # Looks across the road at the hailer, from a little behind and above,
    # so the dive and where it lands are in shot.
    private def side_shot(p : Person) : Nil
      road = @run.road
      out = road.left(p.s) * (p.lateral > 0 ? 1_f32 : -1_f32)
      fwd = road.forward(p.s)
      target = p.actor.position + fwd * 1.5_f32 + JeepneyJam.v(0, 0.9, 0) - out * 1.5_f32
      eye = target - out * 10_f32 - fwd * 5_f32 + JeepneyJam.v(0, 4.2, 0)
      @shot = {eye, target}
      @shot_on = true
    end

    # Eases the side shot in and out over the chase camera.
    private def film(dt : Float64) : Nil
      return unless shot = @shot
      goal = @shot_on ? 1.0 : 0.0
      @shot_weight += (goal - @shot_weight).clamp(-dt / 0.45, dt / 0.35)
      if @shot_weight <= 0 && !@shot_on
        @shot = nil
        @run.stage.release_direction
        return
      end
      @run.stage.direct(shot[0], shot[1], 1.0_f32, Comic.smooth(@shot_weight))
    end

    private def after_pickup : Nil
      @shot_on = false
      outcome = @outcome
      @outcome = nil
      if outcome == :board
        @rider = @hailer
        @hailer = nil
        @mark = nil
        @run.keep_from = nil
        @track.clear
        @run.pickup_offset = 0.0
        @run.town.forced_dive = nil
        @done_takes.clear
        @takes = 0
        enter(Beat::Pin)
        return
      end
      @done_takes << outcome if outcome && outcome != :passed
      # A take that never got a dive goes again, closer to the middle.
      @passes = outcome == :passed ? @passes + 1 : 0
      if @takes >= MAX_TAKES || @mark.nil?
        @run.pickup_offset = 0.0
        @run.town.forced_dive = nil
        @hailer = nil
        @mark = nil
        @run.keep_from = nil
        return enter(Beat::Hits)
      end
      @takes += 1
      @want = next_want(PICKUPS)
      start_rewind
    end

    # --- Drop off -------------------------------------------------------------

    private def door : Doorway?
      @rider.try(&.fare).try(&.destination)
    end

    private def pin : Nil
      @run.hud.show(:destinations)
      r = @rider
      return enter(Beat::Hits) if r.nil? || (r.state != :seated && r.state != :board)
      if @time > 8 && door.nil?
        enter(Beat::Hits)
        return
      end
      return unless d = door
      ahead = d.s - @run.drive.s
      if @mark.nil? && ahead < Town::DROP_ZONE + 34
        fare = r.fare.not_nil!
        @seat = {fare, fare.seat}
        @want = next_want(THROWS)
        @takes = 1
        mark
      end
      return unless ahead < Town::DROP_ZONE + 22
      road = @run.road
      zone = -> { road.point(d.s - Town::DROP_ZONE * 0.55, d.side * (road.half_width(d.s) - 1.0), 0.1).as(V?) }
      enter(Beat::Dial)
      pause(Card.new("DROP OFF", ["Their stop has a bobbing GOLD PIN over the door. The list at the top left counts down the metres."],
        at: -> { (d.position + JeepneyJam.v(0, 3.4, 0)).as(V?) }),
        Card.new("THE DROP ZONE", ["Yellow chevrons on the road lead up to the door. Inside them, #{Tutorial.hold_hint}: time slows and the dial opens."], at: zone))
    end

    private def dial : Nil
      if (dial = @run.town.dial) && dial.elapsed > 0.12 && !@explained.includes?(Beat::Dial)
        @explained << Beat::Dial
        return pause(Card.new("LET GO ON THE GREEN!", ["The red arm swings back and forth across the dial. Let go while it's over the GREEN and they fly through their door.",
          "The YELLOW middle is a PERFECT throw."], clear: :dial))
      end
      if outcome = throw_outcome
        @outcome = outcome
        @outcome_at = @time
        enter(Beat::Fare)
        return
      end
      if @time > 10
        @outcome = :passed
        enter(Beat::Fare)
      end
    end

    # How the throw went, once it has landed.
    private def throw_outcome : Symbol?
      return :perfect if @seen.includes?(:perfect)
      return :good if @seen.includes?(:delivered)
      return :miss if @seen.includes?(:miss)
      return :passed if @seen.includes?(:para)
      nil
    end

    private def fare : Nil
      outcome = @outcome || :passed
      return after_throw if outcome == :passed
      @scale_to = 0.35 unless outcome == :miss
      return if @time < 0.7
      peso = @run.hud.lettering.peso
      case outcome
      when :good
        @run.hud.show(:pesos)
        pause(Card.new("KA-CHING!", ["Through the door, and the fare goes in the box. Fares are only paid at their door: drive past it and they jump out without paying."], hud: :coins))
      when :miss
        pause(Card.new("BLAM!", ["Off the green they hit the wall, and pay nothing. Best of all is the YELLOW..."]))
      when :perfect
        @run.hud.show(:pesos)
        pause(Card.new("PERFECT!", ["Dead centre: they tip you a little extra on top of the fare."], hud: :pesos))
      end
    end

    private def after_throw : Nil
      outcome = @outcome
      @outcome = nil
      @done_takes << outcome if outcome && outcome != :passed
      if outcome == :perfect || @takes >= MAX_TAKES || @mark.nil? || @seat.nil?
        @mark = nil
        @run.keep_from = nil
        @track.clear
        @rider = nil
        @seat = nil
        return enter(Beat::Hits)
      end
      @takes += 1
      @want = next_want(THROWS)
      start_rewind
    end

    # --- Hits -----------------------------------------------------------------

    private def hits : Nil
      return if @time < 0.8
      d = @run.drive
      vehicle = @run.town.traffic.find do |t|
        t.actor.intact? && !t.parked && 16 < t.s - d.s < 45
      end
      vehicle ||= @run.town.traffic.find { |t| t.actor.intact? && 12 < t.s - d.s < 45 } if @time > 3
      return unless vehicle || @time > 5
      at = vehicle.try { |v| -> { (v.actor.position + JeepneyJam.v(0, 1.6, 0)).as(V?) } }
      pause(Card.new("EVERY HIT COSTS", ["Every car, cart, stall or person you hit costs #{@run.hud.lettering.peso}1. You'll hit plenty on the way: just keep it to as few as you can.",
        "Traffic edges out of your way, so give it room."], at: at))
    end

    # --- Specials -------------------------------------------------------------

    private def special : Nil
      if @hailer.nil?
        @hailer = @run.town.summon(Role::Backpacker, 10, near: 60.0)
        return enter(Beat::Goal) unless @hailer
      end
      p = @hailer.not_nil!
      return enter(Beat::SpecialRide) unless p.state == :hail
      return unless distance(p.actor.position, @run.drive.rear) < 15
      at_badge = -> { (p.actor.position + JeepneyJam.v(0, 2.3, 0)).as(V?) }
      enter(Beat::SpecialRide)
      pause(Card.new("SPECIAL RIDERS", ["A coloured badge marks someone special. Some riders tip better than others: keep an eye out for them."], at: at_badge))
    end

    # A moment to watch the special rider hop aboard, then on to the goal
    # (whoever's aboard is cleared away when play starts).
    private def ride : Nil
      p = @hailer
      settled = p.nil? || p.state != :hail && p.state != :dive
      enter(Beat::Goal) if (@time > 1.2 && settled) || @time > 2.5
    end

    private def distance(a : V, b : V) : Float64
      ::Math.sqrt(((a.x - b.x) ** 2 + (a.z - b.z) ** 2).to_f64)
    end

    # --- Drawing --------------------------------------------------------------

    def draw(canvas, l : Lettering, w : Int32, h : Int32, skip_alpha : Float32 = 1_f32) : Nil
      s = {w / 1280_f32, h / 800_f32}.min
      if at = @rewinding
        tape(canvas, l, w, h, s, at)
      elsif @slate > 0
        slate(canvas, l, w, h, s)
      end
      if c = card
        target = target_of(c, w, h, s)
        Comic.caption(canvas, l, w, h, s, c.title, c.body, target, Tutorial.next_hint, @card_age, @clock, clear_of(c, w, h, s))
      end
      Comic.skip(canvas, l, w, h, Tutorial.skip_label, skip_alpha)
    end

    # The rewinding tape: a cool tint, rolling scan lines and a blinking
    # double arrow.
    private def tape(canvas, l : Lettering, w : Int32, h : Int32, s : Float32, at : Float64) : Nil
      # Screen text sits inside the safe-area insets; the tape's layers bleed
      # past every edge so they reach under the notch too.
      tint = PathCache.get("tape-#{w}x#{h}") { VP::Path.build { |p| p.rect(-w, -h, w * 3, h * 3) } }
      canvas.fill(tint, paint: Color.new(0.1_f32, 0.2_f32, 0.45_f32, 0.22_f32))
      band = (8 * s).round.clamp(4, 40).to_f32
      lines = PathCache.get("tape-lines-#{w}x#{h}-#{band}") do
        VP::Path.build do |p|
          y = -(h / band).ceil * band
          while y < h * 2 + band
            p.rect(-w, y, w * 3, band * 0.35_f32)
            y += band
          end
        end
      end
      canvas.save do
        canvas.translate(0, -((at * 90 * s) % band).to_f32)
        canvas.fill(lines, paint: Color.new(1_f32, 1_f32, 1_f32, 0.07_f32))
      end
      # A bright glitch band rolling up the screen.
      gy = (h - ((at * 0.9) % 1.0) * (h + 80 * s)).to_f32
      glitch = PathCache.get("tape-glitch-#{w}-#{s.round(3)}") { VP::Path.build { |p| p.rect(-w, 0, w * 3, 26 * s) } }
      canvas.save do
        canvas.translate(0, gy)
        canvas.fill(glitch, paint: Color.new(1_f32, 1_f32, 1_f32, 0.12_f32))
      end
      return if (at * 2.5).to_i.odd? && at > 0.4
      x, y = 60 * s, 120 * s
      arrows = PathCache.get("tape-rewind-#{s.round(3)}") do
        VP::Path.build do |p|
          2.times do |i|
            ox = i * 30 * s
            p.move_to(ox + 30 * s, -20 * s)
            p.line_to(ox, 0)
            p.line_to(ox + 30 * s, 20 * s)
            p.close
          end
        end
      end
      canvas.save do
        canvas.translate(x, y)
        canvas.fill(arrows, paint: HUD::WHITE)
        canvas.stroke(arrows, paint: HUD::INK, style: VP::Stroke.new(width: 4 * s, join: :miter))
      end
      l.draw(canvas, "REWIND", x + 76 * s, y + 15 * s, 44 * s, HUD::WHITE, face: :heavy)
    end

    # "TAKE 2" after a rewind, with a play arrow.
    private def slate(canvas, l : Lettering, w : Int32, h : Int32, s : Float32) : Nil
      alpha = {@slate / 0.3, 1.0}.min.to_f32
      x, y = 60 * s, 120 * s
      play = PathCache.get("tape-play-#{s.round(3)}") do
        VP::Path.build do |p|
          p.move_to(0, -20 * s)
          p.line_to(32 * s, 0)
          p.line_to(0, 20 * s)
          p.close
        end
      end
      canvas.save do
        canvas.translate(x, y)
        canvas.fill(play, paint: PathCache.fade(HUD::YELLOW, alpha))
        canvas.stroke(play, paint: PathCache.fade(HUD::INK, alpha), style: VP::Stroke.new(width: 4 * s, join: :miter))
      end
      l.draw(canvas, "TAKE #{@takes}", x + 48 * s, y + 15 * s, 44 * s, PathCache.fade(HUD::YELLOW, alpha),
        face: :heavy, ink: PathCache.fade(HUD::INK, alpha))
    end

    # The circle a caption must stay off (the dial, drawn by the HUD).
    private def clear_of(c : Card, w : Int32, h : Int32, s : Float32) : Tuple(Float32, Float32, Float32)?
      return unless c.clear == :dial
      x, y, seen = @run.stage.project(@run.drive.rear + JeepneyJam.v(0, 2.6, 0), w, h)
      x, y = w / 2_f32, h * 0.42_f32 unless seen
      {x, y, 145 * s}
    end

    private def target_of(c : Card, w : Int32, h : Int32, s : Float32) : Tuple(Float32, Float32)?
      if at = c.at
        point = at.call || return
        x, y, seen = @run.stage.project(point, w, h)
        return seen && -50 < x < w + 50 && -50 < y < h + 50 ? {x, y} : nil
      end
      case c.hud
      when :pesos then {w / 2_f32 + 70 * s, 70 * s}
      when :clock then {w - 120 * s, 70 * s}
      when :coins then {w - 190 * s, h - 150 * s}
      else             nil
      end
    end
  end
end
