require "./yard"

module JeepneyJam
  # Shared bits for small staged 3D sets.
  module Sets
    def self.ground(world, root, color = 0xc9b48c, size = 80) : Nil
      b = Batch.new
      b.box(JeepneyJam.v(-size, -0.1, -size), JeepneyJam.v(size, 0, size), Paint.toon(color, Finish::Plaster, 2), ink: false)
      world.create(root) << S::Drawables3D.new(b.draws)
    end

    # A mango tree: knobbly trunk and a big lumpy canopy.
    def self.mango_tree(world, root, at : V) : Nil
      p = Parts.new
      bark = Paint.toon(0x6a4a32, Finish::Wood, 4)
      leaf = Paint.toon(0x2f8a3a, Finish::Cloth, 1)
      leaf2 = Paint.toon(0x48a848, Finish::Cloth, 1)
      p.cylinder(JeepneyJam.v(0, 1.6, 0), JeepneyJam.v(0.6, 3.2, 0.6), bark)
      p.rod(JeepneyJam.v(0, 2.8, 0), JeepneyJam.v(1.4, 4.2, 0.4), 0.3, bark)
      p.rod(JeepneyJam.v(0, 2.6, 0), JeepneyJam.v(-1.3, 4.0, -0.3), 0.28, bark)
      [{0, 5.0, 0, 4.4}, {1.8, 4.6, 0.6, 3.2}, {-1.9, 4.5, -0.4, 3.0}, {0.4, 6.2, -0.3, 3.0}, {-0.6, 4.4, 1.6, 2.6}, {0.8, 4.3, -1.6, 2.6}].each_with_index do |(x, y, z, d), i|
        p.sphere(JeepneyJam.v(x, y, z), JeepneyJam.v(d, d * 0.72, d), i.even? ? leaf : leaf2)
      end
      6.times { |i| p.sphere(JeepneyJam.v(::Math.sin(i * 1.7) * 1.8, 3.6 + (i % 2) * 0.3, ::Math.cos(i * 1.7) * 1.8), JeepneyJam.v(0.18, 0.24, 0.16), Paint.toon(0xffc12a, Finish::Plastic, 1)) }
      e = world.create(root)
      e << S::Transform3D.new(position: at)
      e << S::Drawables3D.new(p.draws)
    end

    def self.jeepney(world, root, at : V, yaw : Float32) : Garnet::Entity
      e = world.create(root)
      e << S::Transform3D.new(position: at, orientation: JeepneyJam.yaw(yaw))
      body = world.create(e)
      body << S::Drawables3D.new(JeepneyModel.body.draws)
      wheel = JeepneyModel.wheel.draws
      JeepneyModel.wheel_positions.each do |position|
        w = world.create(e)
        w << S::Transform3D.new(position: position)
        world.create(w) << S::Drawables3D.new(wheel)
      end
      e
    end

    # A row of shopfronts as a backdrop.
    def self.backdrop(world, root, z : Float32, seed : Int32) : Nil
      dice = Dice.new(seed)
      b = Batch.new
      x = -30_f32
      while x < 30
        w = dice.range(4.5, 7.5)
        h = dice.pick([3, 6, 6, 9]).to_f32
        wall = Paint.toon(dice.pick(Street::WALLS), Finish::Plaster, 3)
        b.box(JeepneyJam.v(x, 0, z), JeepneyJam.v(x + w - 0.1, h, z + 6), wall)
        b.box(JeepneyJam.v(x + 0.6, 0.1, z - 0.02), JeepneyJam.v(x + w - 0.7, 2.3, z + 0.3), Street::DARK, ink: false)
        b.box(JeepneyJam.v(x + 0.3, 2.5, z - 0.25), JeepneyJam.v(x + w - 0.4, 3.0, z - 0.05), Paint.toon(dice.pick([0xffe14d, 0xff4d4d, 0x4dc3ff, 0xffffff]), Finish::Paint, 3))
        if h > 3
          (h / 3 - 1).to_i.times do |f|
            b.box(JeepneyJam.v(x + 1, 3.9 + f * 3, z - 0.02), JeepneyJam.v(x + 2.2, 5.1 + f * 3, z + 0.2), Street::DARK, ink: false)
            b.box(JeepneyJam.v(x + w - 2.4, 3.9 + f * 3, z - 0.02), JeepneyJam.v(x + w - 1.2, 5.1 + f * 3, z + 0.2), Street::DARK, ink: false)
          end
        end
        x += w
      end
      world.create(root) << S::Drawables3D.new(b.draws)
    end
  end

  # The title: a real run plays live for a few seconds, the jeepney drifts,
  # everything around it bursts outward, and time freezes mid-air while the
  # camera circles the wreckage. The menu is painted over it. PLAY opens
  # the difficulty picker; picking one hands this very run to the player,
  # and the frozen moment eases back into motion (see App and Intro).
  class TitleScreen
    # Hosts hide QUIT where apps don't quit and word the picker's hint.
    class_property? quit = true
    class_property picker_hint = "< > choose  ·  ENTER go  ·  ESC back"

    # The title's crash always happens at the same spot on the home
    # stretch (Street::CRASH_S, just past the driver's yard): the jeepney
    # comes up to it at speed, drifts toward the busier side and bursts
    # into the crowd there. Only the last couple of seconds are simulated,
    # unseen, when the title opens.
    RUN_UP = 30.0
    DRIFT  = 0.7
    # The title opens on an impact at SLOW times normal speed and eases to a
    # standstill over FREEZE seconds (about 0.45 s of flight in all).
    SLOW   = 0.25
    FREEZE = 5.5

    enum Phase
      Fly
      Frozen
    end

    @run : Run? = nil
    @hud : HUD
    @phase = Phase::Fly
    @clock = 0.0
    @time = 0.0
    @shots = 0
    @hits = [] of Tuple(V, String)
    @drift_side = 1
    getter location = Location::Barangay
    property time_hour = TimePreset::Day.hour

    def initialize(@signs : SignAtlas? = nil)
      @hud = HUD.new
    end

    # Swaps the live 3D title crash scene to a different route location.
    def swap_location(loc : Location, hour : Float64) : Nil
      @time_hour = hour
      return if @location == loc && !@run.nil?
      @location = loc
      release
    end

    def apply_time_lighting(hour : Float64) : Nil
      @time_hour = hour
      @run.try(&.apply_time_lighting(hour))
    end

    # Drops the title's run, for example when a real one starts.
    def release : Nil
      @run.try(&.close)
      @run = nil
      @leaving = nil
    end

    def close : Nil
      release
      @hud.close
    end

    # The run as it leaves the title for play: drawn over (stamps fading
    # out) while the app takes it on.
    @leaving : Run? = nil

    # Gives the title's run away to be played on; the next title starts a
    # fresh one.
    def hand_over : Run
      r = run
      @run = nil
      @leaving = r
      r
    end

    # The speed the frozen moment runs at, as a fraction of real time.
    def time_scale : Float64
      return 0.0 unless @phase.fly?
      SLOW * (1 - @clock / FREEZE) ** 2
    end

    # The menu: PLAY, HOW TO PLAY and (on desktops) QUIT.
    def items : Array(String)
      list = ["PLAY", "HOW TO PLAY", "QUIT"]
      list.pop unless TitleScreen.quit?
      list
    end

    # The picker's panel `i` in inset space: left, top, width, height.
    def self.panel(i : Int32, w : Int32, h : Int32) : Tuple(Float32, Float32, Float32, Float32)
      s = {w / 1280_f32, h / 800_f32}.min
      pw, ph, gap = 330 * s, 290 * s, 34 * s
      left = (w - (pw * 3 + gap * 2)) / 2
      {left + i * (pw + gap), 330 * s, pw, ph}
    end

    private def run : Run
      @run ||= begin
        @shots += 1
        r = Run.new(Random.rand(1_000_000), Difficulty::TwoWay, @hud, @signs, start: Street::CRASH_S - RUN_UP,
          location: @location, time_hour: @time_hour)
        stage_impact(r)
        r
      end
    end

    # The title run's yard, to put up while the title sits frozen.
    def yard : Yard?
      @run.try(&.yard)
    end

    # Takes on a run that has driven up to the crash spot itself (back out
    # of the yard after a finish): the burst happens now, and the title
    # freezes over it.
    def adopt(r : Run, side : Int32) : Nil
      release
      r.hud = @hud
      r.pose = nil
      r.town.manoeuvring = false
      r.stage.release_direction
      @run = r
      @drift_side = side
      burst(r)
    end

    # Pre-places the crash scene at `home_s + Street::CRASH_S` before the
    # jeepney drives up to it, so the road leading into the title crash
    # already holds the obstacles that burst on impact. Returns the side
    # (+1 left, -1 right) the crowd and obstacles are staged on.
    def self.stage_crash(r : Run) : Int32
      crash_s = r.home_s + Street::CRASH_S
      r.town.flush_spawns
      side = r.town.crowd_near(r.road.point(crash_s, 0.0), 16.0)[1]
      r.town.stage_extras(crash_s, side, 0.0)
      side
    end

    # Whether a run driving up to the crash spot should drift into it now.
    def self.drift?(r : Run) : Bool
      r.drive.s >= r.home_s + Street::CRASH_S - DRIFT * r.drive.speed
    end

    # Whether the drifting jeepney has reached the pre-placed crash spot.
    def self.impact?(r : Run, drift_steps : Int32) : Bool
      min_steps = (DRIFT * 0.7 / Run::STEP).round.to_i
      max_steps = (DRIFT * 1.6 / Run::STEP).round.to_i
      drift_steps >= max_steps || (drift_steps >= min_steps && r.drive.s >= r.home_s + Street::CRASH_S)
    end

    # The side of the road with the bigger crowd just ahead.
    def self.crowd_side(r : Run) : Int32
      r.town.crowd_near(r.drive.center + r.drive.forward * 8_f32, 16.0)[1]
    end

    # Pre-places the crash obstacles, drives up to them unseen, drifts toward
    # the staged side, and sets everything flying on impact.
    private def stage_impact(r : Run) : Nil
      r.town.scripted = true
      @drift_side = TitleScreen.stage_crash(r)
      until TitleScreen.drift?(r)
        r.step(*r.autopilot)
      end
      steps = 0
      until TitleScreen.impact?(r, steps)
        steer, _ = r.autopilot
        r.step(steer, -@drift_side.to_f)
        steps += 1
      end
      burst(r)
    end

    private def burst(r : Run) : Nil
      @hits = pick_stamps(r.town.burst(r.drive.center, 20.0), r.drive.center)
      @phase = Phase::Fly
      @clock = 0.0
    end

    def update(dt : Float64) : Nil
      @time += dt
      @leaving = nil
      r = run
      @clock += dt
      return unless @phase.fly?
      if @clock >= FREEZE
        @phase = Phase::Frozen
        return
      end
      # Time runs at SLOW and eases to a stop: one ever-shorter physics step
      # per frame.
      scale = SLOW * (1 - @clock / FREEZE) ** 2 * dt / Run::STEP
      # Below about 1% the motion is invisible, and vanishing steps are
      # numerically unstable: call it frozen.
      if scale < 0.01
        @phase = Phase::Frozen
        return
      end
      r.drift_debris(scale)
    end

    # A handful of stamps, crashes first, spread out and clear of the jeepney.
    private def pick_stamps(hits : Array(Tuple(V, String)), center : V) : Array(Tuple(V, String))
      chosen = [] of Tuple(V, String)
      far = ->(a : V, b : V, d : Float32) { (a.x - b.x) ** 2 + (a.z - b.z) ** 2 > d * d }
      hits.sort_by { |(_, text)| text == "KRASH!" ? 0 : 1 }.each do |(at, text)|
        break if chosen.size >= 5
        next unless far.call(at, center, 4.5_f32)
        next unless chosen.all? { |(other, _)| far.call(at, other, 3.5_f32) }
        chosen << {at, text}
      end
      chosen
    end

    def frame(width : Int32, height : Int32) : G::Frame3D
      r = run
      # Close on the jeepney's front quarter, drifting slowly the whole time.
      t = @clock
      d = r.drive
      road = r.road
      s0 = d.s + 4.1 + ::Math.sin(t * 0.2) * 0.5
      hw = road.half_width(s0)
      lateral = (d.lateral - @drift_side * 2.3 + ::Math.sin(t * 0.15) * 0.7).clamp(-hw + 0.8, hw - 0.8)
      eye = road.point(s0, lateral, 2.1)
      center = d.center + JeepneyJam.v(0, 1.3, 0)
      target = center - road.left(d.s) * (0.9_f32 * @drift_side) - d.forward * 0.8_f32
      r.stage.look(eye, target, 1.16_f32)
      r.stage.frame(width, height)
    end

    # Bottom configuration strip rectangles on the Title screen: {loc, time, auto_steer}
    # each as {x, y, w, h} in inset pixel space.
    def self.bar_rects(w : Int32, h : Int32, s : Float32) : Tuple(Tuple(Float32, Float32, Float32, Float32), Tuple(Float32, Float32, Float32, Float32), Tuple(Float32, Float32, Float32, Float32))
      pad = 24 * s
      gap = 18 * s
      bh = 78 * s
      by = h - bh - 34 * s
      usable = w - pad * 2 - gap * 2
      w_loc = (usable * 0.42_f32).clamp(240 * s, 500 * s)
      w_time = (usable * 0.28_f32).clamp(180 * s, 320 * s)
      w_auto = (usable - w_loc - w_time).clamp(180 * s, 320 * s)
      total = w_loc + w_time + w_auto + gap * 2
      x0 = (w - total) / 2
      { {x0, by, w_loc, bh}, {x0 + w_loc + gap, by, w_time, bh}, {x0 + w_loc + w_time + gap * 2, by, w_auto, bh} }
    end

    # Paints the title over the scene: stamps, the logo, and the menu or the
    # difficulty picker. `leave` runs from 0 to 1 as play begins and
    # everything slides away.
    def draw(canvas, l : Lettering, w : Int32, h : Int32, menu : Int32, picking : Bool, difficulty : Difficulty,
             records : Records, leave : Float64 = 0.0, location : Location = @location,
             time_preset : TimePreset = TimePreset::Day, display_hour : Float64 = @time_hour,
             auto_steer : Bool = true) : Nil
      s = {w / 1280_f32, h / 800_f32}.min
      r = @leaving || run
      gone = leave.clamp(0.0, 1.0)
      fade = (1 - gone).to_f32
      since = @clock
      # The flash of the impact.
      flash = (1 - since / 0.25).clamp(0.0, 1.0).to_f32
      canvas.fill(PathCache.get("screen-#{w}x#{h}") { VP::Path.rect(-w, -h, w * 3, h * 3) }, paint: Color.new(1_f32, 1_f32, 1_f32, flash * 0.8_f32)) if flash > 0
      # Comic stamps on the wreckage, popping in one after another.
      @hits.each_with_index do |(at, text), i|
        appear = since - i * 0.06
        next if appear < 0 || fade <= 0.05
        x, y, visible = r.stage.project(at + JeepneyJam.v(0, 1.6, 0), w, h)
        next unless visible
        pop = (appear < 0.12 ? appear / 0.12 * 1.25 : 1.25 - 0.25 * {(appear - 0.12) / 0.2, 1.0}.min).to_f32
        size = (text == "KRASH!" ? 46 : 34) * s * pop * (0.4_f32 + 0.6_f32 * fade)
        canvas.save do
          canvas.translate(x, y)
          canvas.rotate(((i * 37) % 9 - 4) * 0.04_f32)
          burst = PathCache.get("title-burst") do
            VP::Path.build do |p|
              14.times do |k|
                rr = (k.even? ? 1.0 : 0.62) * 1.25 + (k % 3) * 0.08
                a = k * 2 * ::Math::PI / 14
                k == 0 ? p.move_to(::Math.cos(a) * rr * 1.5, ::Math.sin(a) * rr) : p.line_to(::Math.cos(a) * rr * 1.5, ::Math.sin(a) * rr)
              end
              p.close
            end
          end
          canvas.save do
            canvas.scale(size, size)
            canvas.fill(burst, paint: PathCache.fade(HUD::WHITE, fade))
            canvas.stroke(burst, paint: PathCache.fade(HUD::INK, fade), style: VP::Stroke.new(width: (4 * s / size).to_f64, join: :miter))
          end
          l.draw(canvas, text, 0_f32, size * 0.36_f32, size, PathCache.fade(text == "KRASH!" ? HUD::RED : HUD::YELLOW, fade), align: :center,
            ink: PathCache.fade(HUD::INK, fade))
        end
      end
      # The logo flies up and away as play begins.
      bounce = (::Math.sin(@time * 3) * 4).to_f32 * s
      lift = (gone ** 2 * 520).to_f32 * s
      canvas.save do
        canvas.translate(w * 0.3_f32, 150 * s + bounce - lift)
        canvas.rotate(-0.06_f32 - gone.to_f32 * 0.3_f32)
        l.draw(canvas, "JEEPNEY", 0_f32, 0_f32, 118 * s, HUD::YELLOW, align: :center, face: :heavy, outline: 0.11_f32)
        l.draw(canvas, "JAM!", 40 * s, 112 * s, 132 * s, HUD::RED, align: :center, face: :heavy, outline: 0.11_f32)
      end
      return if gone >= 1
      if picking
        picker(canvas, l, w, h, s, difficulty, records, gone)
      else
        slide = (gone ** 2 * 700).to_f32 * s
        items.each_with_index do |item, i|
          y = TitleScreen.item_y(i, s)
          selected = i == menu
          size = (i == 0 ? 60 : 38) * s
          l.draw(canvas, selected ? "> #{item}" : item, w * 0.12_f32 - slide, y, selected ? size * 1.1_f32 : size, selected ? HUD::YELLOW : HUD::WHITE,
            face: i == 0 ? :heavy : :bold)
        end
        draw_config_strip(canvas, l, w, h, s, location, time_preset, display_hour, auto_steer, records, gone)
      end
    end

    private def draw_config_strip(canvas, l : Lettering, w : Int32, h : Int32, s : Float32,
                                  location : Location, time_preset : TimePreset, display_hour : Float64,
                                  auto_steer : Bool, records : Records, gone : Float64) : Nil
      drop = (gone ** 2 * 280).to_f32 * s
      fade = (1.0 - gone).to_f32
      loc_r, time_r, auto_r = TitleScreen.bar_rects(w, h, s)
      paper = JeepneyJam.rgb(0xfff4d6)
      shadow = Color.new(0.05_f32, 0.02_f32, 0.08_f32, 0.58_f32)

      draw_card = ->(rect : Tuple(Float32, Float32, Float32, Float32), bg : Color) do
        rx, ry, rw, rh = rect
        ry += drop
        path = PathCache.get("bar-#{rw.round}-#{rh.round}") { VP::Path.rect(0, 0, rw, rh) }
        canvas.save do
          canvas.translate(rx + 5 * s, ry + 6 * s)
          canvas.fill(path, paint: shadow)
        end
        canvas.save do
          canvas.translate(rx, ry)
          canvas.fill(path, paint: bg)
          canvas.stroke(path, paint: HUD::INK, style: VP::Stroke.new(width: (4.5 * s).to_f64))
        end
        {rx, ry, rw, rh}
      end

      # 1) Location selector card
      lx, ly, lw, _ = draw_card.call(loc_r, paper)
      lcx = lx + lw / 2
      l.draw(canvas, "<", lx + 20 * s, ly + 44 * s, 26 * s, HUD::RED, align: :center, face: :heavy, outline: 0_f32)
      l.draw(canvas, ">", lx + lw - 20 * s, ly + 44 * s, 26 * s, HUD::RED, align: :center, face: :heavy, outline: 0_f32)
      l.draw(canvas, location.label, lcx, ly + 36 * s, 28 * s, HUD::RED, align: :center, face: :heavy)
      l.draw(canvas, location.blurb, lcx, ly + 62 * s, 15 * s, HUD::INK, align: :center, outline: 0_f32)
      3.times do |i|
        px = lcx + (i - 1) * 18 * s
        py = ly - 12 * s
        rad = (i == location.value ? 6.5 : 4.5) * s
        canvas.save do
          canvas.translate(px, py)
          canvas.scale(rad, rad)
          canvas.fill(PathCache.circle, paint: i == location.value ? HUD::YELLOW : Color.new(1_f32, 1_f32, 1_f32, 0.55_f32))
          canvas.stroke(PathCache.circle, paint: HUD::INK, style: VP::Stroke.new(width: (2.0 * s / rad).to_f64))
        end
      end

      # 2) Time-of-day selector card
      is_night = display_hour < 5.5 || display_hour > 18.8
      tbg = is_night ? Color.new(0.14_f32, 0.18_f32, 0.34_f32, 1_f32) : paper
      tx, ty, tw, _ = draw_card.call(time_r, tbg)
      tcx = tx + tw / 2
      tfg = is_night ? HUD::YELLOW : HUD::CYAN
      tsub = is_night ? HUD::WHITE : HUD::INK
      l.draw(canvas, time_preset.label, tcx, ty + 36 * s, 26 * s, tfg, align: :center, face: :heavy)
      l.draw(canvas, TimeOfDay.format_hour(display_hour), tcx, ty + 62 * s, 17 * s, tsub, align: :center, outline: 0_f32)

      # 3) Auto-Steer toggle card
      ax, ay, aw, ah = draw_card.call(auto_r, paper)
      l.draw(canvas, "AUTO-STEER", ax + 16 * s, ay + 36 * s, 20 * s, HUD::INK, face: :heavy, outline: 0_f32)
      best = records.best_for(location, auto_steer)
      btxt = best ? "BEST #{"%d:%04.1f" % {(best / 60).to_i, best % 60}}" : "NO RECORD"
      l.draw(canvas, btxt, ax + 16 * s, ay + 62 * s, 15 * s, best ? HUD::GREEN : Color.new(0.45_f32, 0.39_f32, 0.48_f32, 1_f32), outline: 0_f32)
      pill_w, pill_h = 78 * s, 34 * s
      pill_x = ax + aw - pill_w - 14 * s
      pill_y = ay + (ah - pill_h) / 2
      pill = PathCache.get("pill-#{pill_w.round}-#{pill_h.round}") { VP::Path.rect(0, 0, pill_w, pill_h) }
      canvas.save do
        canvas.translate(pill_x, pill_y)
        canvas.fill(pill, paint: auto_steer ? HUD::GREEN : Color.new(0.75_f32, 0.25_f32, 0.30_f32, 1_f32))
        canvas.stroke(pill, paint: HUD::INK, style: VP::Stroke.new(width: (3.0 * s).to_f64))
      end
      l.draw(canvas, auto_steer ? "ON" : "OFF", pill_x + pill_w / 2, pill_y + 24 * s, 18 * s, HUD::WHITE, align: :center, face: :heavy)

      # Hint line
      l.draw(canvas, "< > ROUTE  ·  T LIGHTING  ·  G AUTO-STEER", w / 2_f32, h - 10 * s + drop, 17 * s,
        PathCache.fade(HUD::WHITE, fade * 0.9_f32), align: :center)
    end

    # Baseline of menu item `i`, in inset space.
    def self.item_y(i : Int32, s : Float32) : Float32
      i == 0 ? 430 * s : 430 * s + 30 * s + i * 56 * s
    end

    # The difficulty picker: three comic panels, the chosen one lifted and
    # lit. Each names its traffic and shows the best time on it.
    private def picker(canvas, l : Lettering, w : Int32, h : Int32, s : Float32, difficulty : Difficulty, records : Records, gone : Float64) : Nil
      drop = (gone ** 2 * 600).to_f32 * s
      l.draw(canvas, "PICK YOUR ROUTE!", w / 2_f32, 300 * s + drop, 46 * s, HUD::WHITE, align: :center, face: :heavy)
      Difficulty.values.each_with_index do |d, i|
        x, y, pw, ph = TitleScreen.panel(i, w, h)
        chosen = d == difficulty
        lift = chosen ? 14 * s + (::Math.sin(@time * 4) * 3).to_f32 * s : 0_f32
        canvas.save do
          canvas.translate(x + pw / 2, y + ph / 2 - lift + drop * (1 + i * 0.25_f32))
          canvas.rotate((i - 1) * 0.035_f32 + (chosen ? -0.02_f32 : 0_f32))
          scale = chosen ? 1.06_f32 : 0.94_f32
          canvas.scale(scale, scale)
          frame = PathCache.get("pick-#{pw.round}-#{ph.round}") do
            VP::Path.build do |p|
              p.move_to(-pw / 2 - 4 * s, -ph / 2 + 3 * s)
              p.line_to(pw / 2 + 5 * s, -ph / 2 - 6 * s)
              p.line_to(pw / 2 + 2 * s, ph / 2 + 4 * s)
              p.line_to(-pw / 2 + 1 * s, ph / 2 - 2 * s)
              p.close
            end
          end
          canvas.save do
            canvas.translate(7 * s, 9 * s)
            canvas.fill(frame, paint: Color.new(0.05_f32, 0.02_f32, 0.08_f32, 0.55_f32))
          end
          canvas.fill(frame, paint: chosen ? HUD::PANEL_WIN : JeepneyJam.rgb(0xfff4d6))
          dots = PathCache.get("pick-dots-#{pw.round}-#{ph.round}") do
            VP::Path.build do |p|
              (1..7).each do |row|
                (1..9).each do |col|
                  p.circle(-pw / 2 + col * pw / 10 + (row.odd? ? pw / 20 : 0), -ph / 2 + row * ph / 8, (1.2 + row * 0.5) * s)
                end
              end
            end
          end
          canvas.fill(dots, paint: chosen ? HUD::DOTS_WIN : Color.new(0.9_f32, 0.6_f32, 0.3_f32, 0.18_f32))
          canvas.stroke(frame, paint: HUD::INK, style: VP::Stroke.new(width: (chosen ? 7 : 5) * s, join: :miter))
          title = d.label
          size = (title.size > 10 ? 34 : 44) * s
          l.draw(canvas, title, 0_f32, -ph / 2 + 70 * s, size, chosen ? HUD::RED : HUD::CYAN, align: :center, face: :heavy)
          blurb(d).each_with_index do |line, k|
            l.draw(canvas, line, 0_f32, -ph / 2 + 128 * s + k * 30 * s, 23 * s, HUD::INK, align: :center, outline: 0_f32)
          end
          best = records.best(d)
          text = best ? "BEST  #{"%d:%04.1f" % {(best / 60).to_i, best % 60}}" : "NO RECORD YET"
          l.draw(canvas, text, 0_f32, ph / 2 - 62 * s, 24 * s, best ? HUD::GREEN : HUD::WHITE, align: :center)
          l.draw(canvas, "GO!", 0_f32, ph / 2 - 18 * s, 34 * s, HUD::YELLOW, align: :center, face: :heavy) if chosen
        end
      end
      l.draw(canvas, TitleScreen.picker_hint, w / 2_f32, h - 40 * s + drop, 22 * s, HUD::WHITE, align: :center)
    end

    private def blurb(d : Difficulty) : Array(String)
      case d
      in .one_way?   then ["Same-way traffic.", "The jeepney follows", "the road for you."]
      in .no_assist? then ["Same-way traffic.", "No auto-steer: you", "steer every bend."]
      in .two_way?   then ["Oncoming traffic", "on the same road.", "Good luck."]
      end
    end
  end

  # The finish: the driver asleep in a lawn chair in the hot sun with his shirt
  # rolled up, cap over his face, a nearly empty glass and a bottle of Alfonso,
  # and the results. After a run it plays in the run's own world, in the
  # yard the ride home pulled into; on its own it builds a world of its own.
  class FinishScreen
    class_property prompt = "ENTER again  ·  ESC title"
    getter stage : Stage
    getter yard : Yard
    @time = 0.0
    @world : Garnet::World? = nil
    @physics : P::World? = nil

    # A finish screen in a world of its own (tools and tests).
    def initialize(@ledger : Ledger, @difficulty : Difficulty, @best : Float64?, @new_best : Bool)
      world = Garnet::World.new
      physics = P::World.new
      @world, @physics = world, physics
      @stage = Stage.new(world, Stage::Mood::Noon)
      @yard = Yard.new(world, @stage.root, physics, V.new, 0_f32, People.special(Role::Driver, Dice.new(1)), jeepney: true)
      @stage.sun_disc = FinishScreen.sun(@yard)
    end

    # Where the noon sun hangs: high in the top-left corner of the resting
    # shot (as a fraction of the 16:10 frame), over his house's roof.

    # Its bearing comes from the frame (the top-left); its height from the
    # rooftops that way, so it always peeks over the roofline with a third
    # or so of it hidden, whatever the neighbours' houses came out as.
    def self.sun(yard : Yard) : V
      eye, target = shot(0.0)
      forward = (target - eye).normalized
      right = JeepneyJam.v(-forward.z, 0, forward.x).normalized
      half = ::Math.tan(1.02 / 2)
      flat = JeepneyJam.v(forward.x, 0, forward.z).normalized
      # Across the open sky left of the results panel, where the roofline
      # dips lowest (a little in favour of the left, out of his way).
      bearing, roof = (0..13).map do |i|
        x = ((0.07 + i * 0.03) * 2 - 1) * half * 1.6
        b = (flat + right * x.to_f32).normalized
        {b, yard.clear_elevation(eye, b) + i * 0.004}
      end.min_by { |(_, r)| r }
      radius = (Stage::SUN_RADIUS / Stage::SUN_DISTANCE).to_f64
      pitch = ::Math.asin(forward.y.to_f64)
      top = pitch + 1.02 / 2 - radius * 2.2
      elevation = (roof < 0 ? 0.42 : roof + radius * 0.35).clamp(0.12, top)
      local = JeepneyJam.v(bearing.x * ::Math.cos(elevation), ::Math.sin(elevation), bearing.z * ::Math.cos(elevation))
      JeepneyJam.yaw(yard.yaw).rotate(local.normalized)
    end

    # The results over a yard already standing in a run's world.
    def initialize(@ledger : Ledger, @difficulty : Difficulty, @best : Float64?, @new_best : Bool, @stage : Stage, @yard : Yard)
      @stage.sun_disc = FinishScreen.sun(@yard)
    end

    def ready? : Bool
      @time > 1.5
    end

    def close : Nil
      @physics.try(&.close)
    end

    def update(dt : Float64) : Nil
      @time += dt
      @yard.update(dt) if @world
    end

    # The standalone screen's camera: a slow push from the yard toward him,
    # the jeepney large behind. The panel covers the right of the frame, so
    # the scene sits left of centre.
    def frame(width : Int32, height : Int32) : G::Frame3D
      t = {@time / 8, 1.0}.min
      eye, target = FinishScreen.shot(t)
      @stage.look(eye, target, 1.02_f32)
      @stage.frame(width, height)
    end

    # The resting shot in the yard's frame, `t` from 0 to 1 along its slow push.
    def self.shot(t : Float64) : Tuple(V, V)
      {JeepneyJam.v(1.4 - t * 0.3, 1.45 + t * 0.12, 5.6 - t * 0.8), JeepneyJam.v(2.1, 1.55, -3.0)}
    end

    # The noon heat: comic shimmer lines rising off the yard. The sun, its
    # glare and the haze are all the 3D scene's (Stage#sun_disc, Glare and
    # the fog's scattered sunlight). Phases of the shimmer's wave:
    WAVES = 24

    private def heat(canvas, w : Int32, h : Int32, s : Float32) : Nil
      # Wavy shimmer lines rising off the hot concrete.
      6.times do |i|
        k = ((@time * 0.35 + i / 6.0) % 1.0)
        y = h * (0.78 - k * 0.3)
        x0 = w * (0.05 + (i * 0.13) % 0.5)
        alpha = (::Math.sin(k * ::Math::PI) * 0.35).to_f32
        # The wave's shape from a fixed set of phases, so it's built once.
        phase = ((@time * 5 + i) / (2 * ::Math::PI) * WAVES).to_i % WAVES
        line = PathCache.get("shimmer-#{phase}") do
          VP::Path.build do |p|
            8.times do |j|
              yy = ::Math.sin(j * 1.3 + phase * 2 * ::Math::PI / WAVES) * 4
              j == 0 ? p.move_to(j * 14, yy) : p.line_to(j * 14, yy)
            end
          end
        end
        canvas.save do
          canvas.translate(x0.to_f32, y.to_f32)
          canvas.scale(s, s)
          canvas.stroke(line, paint: Color.new(1_f32, 1_f32, 1_f32, alpha), style: VP::Stroke.new(width: 2.5, cap: :round))
        end
      end
    end

    # Sweat drops rolling off his forehead.
    private def sweat(canvas, x : Float32, y : Float32, s : Float32) : Nil
      drop = PathCache.get("drop") do
        VP::Path.build do |p|
          p.move_to(0, -1.6)
          p.quadratic_to(1.1, 0, 0, 1)
          p.quadratic_to(-1.1, 0, 0, -1.6)
          p.close
        end
      end
      3.times do |i|
        k = ((@time * 0.6 + i * 0.37) % 1.0)
        dx = (i - 1) * 26 * s
        dy = (k * 40 - 20) * s
        alpha = (1 - k).to_f32
        canvas.save do
          canvas.translate(x + dx, y + dy)
          canvas.scale(7 * s, 7 * s)
          canvas.fill(drop, paint: Color.new(0.55_f32, 0.85_f32, 1_f32, alpha))
          canvas.stroke(drop, paint: PathCache.fade(HUD::INK, alpha), style: VP::Stroke.new(width: 0.25))
        end
      end
    end

    # `renderer`, when given, draws the results card once and keeps it.
    def draw(canvas, l : Lettering, w : Int32, h : Int32, renderer = nil) : Nil
      s = {w / 1280_f32, h / 800_f32}.min
      heat(canvas, w, h, s)
      head_x, head_y, seen = @stage.project(@yard.driver_head, w, h)
      if seen && @yard.driver
        sweat(canvas, head_x, head_y, s)
        # Drifting "Zzz".
        3.times do |i|
          k = ((@time * 0.5 + i / 3.0) % 1.0)
          fade = (1 - k).to_f32
          l.draw(canvas, "Z", head_x + (k * 60 + i * 10 + 30).to_f32 * s, head_y - (k * 160 + 30).to_f32 * s, (26 + k * 30).to_f32 * s,
            PathCache.fade(HUD::WHITE, fade), align: :center, ink: PathCache.fade(HUD::INK, fade))
        end
      end
      slide = ((@time - 0.6) / 0.5).clamp(0.0, 1.0)
      return if slide <= 0
      x = w - (slide * 520).to_f32 * s
      y = 80 * s
      canvas.save do
        canvas.translate(x, y)
        canvas.rotate(0.03_f32)
        if renderer
          # It never changes, so it's drawn once (at twice the size, to stay
          # sharp turned) and laid down as one image: its lettering is over
          # a thousand small fills.
          texture, margin = panel(renderer, l, s)
          canvas.translate(-margin, -margin)
          canvas.draw_image(G::TextureRegion.new(texture), texture.width / 2_f32, texture.height / 2_f32)
        else
          results(canvas, l, s)
        end
      end
    end

    @panel : Tuple(Float32, G::Texture, Float32)? = nil

    private def panel(renderer, l : Lettering, s : Float32) : Tuple(G::Texture, Float32)
      if (cached = @panel) && cached[0] == s
        return {cached[1], cached[2]}
      end
      margin = 16 * s
      tw = ((480 * s + margin * 2) * 2).ceil.to_i
      th = ((560 * s + margin * 2) * 2).ceil.to_i
      drawing = G::Drawing.record do |c|
        c.scale(2_f32, 2_f32)
        c.translate(margin, margin)
        results(c, l, s)
      end
      texture = renderer.render(drawing, G::RenderTarget.new(tw, th), samples: 2)
      @panel = {s, texture, margin}
      {texture, margin}
    end

    # The results card in its own frame (its top-left corner at the origin).
    private def results(canvas, l : Lettering, s : Float32) : Nil
      panel = PathCache.get("results-#{s.round(3)}") { VP::Path.build { |p| p.move_to(0, 0); p.line_to(480 * s, -10 * s); p.line_to(470 * s, 560 * s); p.line_to(6 * s, 550 * s); p.close } }
      canvas.fill(panel, paint: JeepneyJam.rgb(0xfff4d6))
      canvas.stroke(panel, paint: HUD::INK, style: VP::Stroke.new(width: 7 * s))
      l.draw(canvas, "PASADA DONE!", 240 * s, 62 * s, 52 * s, HUD::RED, align: :center, face: :heavy)
      time = @ledger.elapsed
      l.draw(canvas, "%d:%04.1f" % {(time / 60).to_i, time % 60}, 240 * s, 142 * s, 76 * s, HUD::YELLOW, align: :center, face: :heavy)
      medal = @ledger.medal
      color = {gold: HUD::YELLOW, silver: HUD::WHITE, bronze: JeepneyJam.rgb(0xd08a4a), pasado: HUD::CYAN}[medal]? || HUD::WHITE
      l.draw(canvas, medal.to_s.upcase, 240 * s, 196 * s, 40 * s, color, align: :center)
      lines = [
        "Deliveries  #{@ledger.deliveries}",
        "Perfect throws  #{@ledger.perfects}",
        "Special fares  #{@ledger.specials}   Tips #{l.peso}#{@ledger.tips}",
        "Dives missed  #{@ledger.missed_dives}",
        "Bowled over  #{@ledger.bowled}",
        "Things smashed  #{@ledger.smashed}  (-#{l.peso}#{@ledger.damage})",
        "#{@difficulty.label}  best #{@best ? "%d:%04.1f" % {(@best.not_nil! / 60).to_i, @best.not_nil! % 60} : "-"}",
      ]
      lines.each_with_index { |line, i| l.draw(canvas, line, 40 * s, 252 * s + i * 36 * s, 24 * s, HUD::INK, outline: 0_f32) }
      l.draw(canvas, "NEW BEST!", 360 * s, 500 * s, 34 * s, HUD::GREEN, align: :center) if @new_best
      l.draw(canvas, FinishScreen.prompt, 240 * s, 540 * s, 20 * s, HUD::INK, align: :center, outline: 0_f32)
    end
  end
end
