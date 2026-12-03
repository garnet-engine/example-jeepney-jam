require "garnet-vector"
require "garnet-text"
{% if flag?(:ios) %}
  require "./ios_font"
{% else %}
  require "garnet-text-harfbuzz"
  require "harfbuzz/testing"
{% end %}
require "./panels"

module JeepneyJam
  alias VP = Garnet::Vector

  # Retained vector paths. Paths are immutable and the engine caches their
  # tessellation, so the HUD reuses them every frame and positions them with
  # transforms instead of rebuilding geometry.
  module PathCache
    @@paths = {} of String => VP::Path

    def self.get(key : String, & : -> VP::Path) : VP::Path
      @@paths[key] ||= begin
        @@paths.clear if @@paths.size > 3000
        yield
      end
    end

    # Colour faded to a quantized alpha, so fades reuse cached glyph draws
    # instead of rendering through an offscreen layer.
    def self.fade(color : Color, alpha : Float32) : Color
      a = ((alpha.clamp(0_f32, 1_f32) * 8).round / 8).to_f32
      Color.new(color.red, color.green, color.blue, color.alpha * a)
    end

    def self.circle : VP::Path
      get("circle") { VP::Path.build { |p| p.circle(0, 0, 1) } }
    end
  end

  # Fonts and cached glyph runs for comic lettering. Glyphs a face lacks,
  # such as the peso sign in Impact, fall back to a bold face that has them.
  # macOS and Windows shape system font files with HarfBuzz; iOS uses Core Text faces
  # by PostScript name (see ios_font.cr).
  class Lettering
    {% if flag?(:ios) %}
      FACES = {
        bold:     ["HelveticaNeue-CondensedBlack", "Futura-CondensedExtraBold"],
        heavy:    [".system-black"],
        fallback: [".system-black"],
      }
    {% elsif flag?(:wasm32) %}
      # The web build preloads these OFL faces from web/fonts: Anton stands
      # in for Impact and Archivo Black for Arial Black. Anton has the peso sign.
      FACES = {
        bold:     ["/fonts/Anton-Regular.ttf", "/fonts/ArchivoBlack-Regular.ttf"],
        heavy:    ["/fonts/ArchivoBlack-Regular.ttf", "/fonts/Anton-Regular.ttf"],
        fallback: ["/fonts/Anton-Regular.ttf"],
      }
    {% elsif flag?(:win32) %}
      # The same faces from the Windows Fonts folder: Impact, Arial Black
      # and Arial Bold.
      WINDOWS_FONTS = Path.windows(ENV["WINDIR"]? || ENV["SystemRoot"]? || "C:\\Windows").join("Fonts")
      FACES         = {
        bold:     [(WINDOWS_FONTS / "impact.ttf").to_s, (WINDOWS_FONTS / "ariblk.ttf").to_s],
        heavy:    [(WINDOWS_FONTS / "ariblk.ttf").to_s, (WINDOWS_FONTS / "impact.ttf").to_s],
        fallback: [(WINDOWS_FONTS / "arialbd.ttf").to_s],
      }
    {% else %}
      FACES = {
        bold:     ["/System/Library/Fonts/Supplemental/Impact.ttf", "/System/Library/Fonts/Supplemental/Arial Black.ttf"],
        heavy:    ["/System/Library/Fonts/Supplemental/Arial Black.ttf", "/System/Library/Fonts/Supplemental/Impact.ttf"],
        fallback: ["/Library/Fonts/SF-Pro-Rounded-Black.otf", "/System/Library/Fonts/Supplemental/Arial Bold.ttf"],
      }
    {% end %}
    @fonts = {} of Symbol => Garnet::Text::Font
    @runs = {} of Tuple(Symbol, String, Int32) => Garnet::Text::GlyphRun

    def initialize
      FACES.each do |name, faces|
        {% if flag?(:ios) %}
          @fonts[name] = CoreTextFont.new(faces)
        {% else %}
          path = faces.find { |candidate| File.exists?(candidate) }
          source = Garnet::Content::FileSource.new(path || HarfBuzz::Testing::SANS)
          @fonts[name] = Garnet::Text::HarfBuzzFont.new(source)
        {% end %}
      end
    end

    def peso : String
      "₱"
    end

    # Text is shaped at one of a ladder of sizes (eight a doubling, so
    # never more than about 4% off) and drawn scaled to the size asked for:
    # glyphs are outlines, so it stays crisp, and text that grows or pops
    # (stamps, "LET'S GO!", the drifting Zzz) reuses a handful of shapings
    # and meshes instead of making new ones every frame.
    STEPS = 8

    # The glyphs for `text` at the nearest ladder size, and the scale from
    # that size to `size`.
    private def run(text : String, size : Float32, face = :bold) : Tuple(Garnet::Text::GlyphRun, Float32)
      rung = (::Math.log2({size, 0.5_f32}.max) * STEPS).round.to_i
      base = (2.0 ** (rung / STEPS.to_f)).to_f32
      @runs.clear if @runs.size > 800
      {@runs[{face, text, rung}] ||= @fonts[face].shape(text, base), size / base}
    end

    private def advance(text : String, size : Float32, face) : Float32
      glyphs, scale = run(text, size, face)
      glyphs.advance_x.to_f32 * scale
    end

    # Splits text into runs of characters the face supports and fallback runs.
    private def segments(text : String, face : Symbol) : Array(Tuple(Symbol, String))
      font = @fonts[face]
      result = [] of Tuple(Symbol, String)
      current = face
      buffer = String::Builder.new
      text.each_char do |char|
        wanted = char == ' ' || font.supports?(char) ? face : :fallback
        if wanted != current && buffer.bytesize > 0
          result << {current, buffer.to_s}
          buffer = String::Builder.new
        end
        current = wanted
        buffer << char
      end
      result << {current, buffer.to_s} if buffer.bytesize > 0
      result
    end

    def width(text : String, size : Float32, face = :bold) : Float32
      segments(text, face).sum { |(f, t)| advance(t, size, f) }
    end

    # Comic lettering: a thick ink outline under a solid fill. `align` is
    # :left, :center or :right relative to x; y is the baseline.
    def draw(canvas, text : String, x : Float32, y : Float32, size : Float32, color : Color, *,
             face = :bold, align = :left, outline : Float32 = 0.09_f32, ink : Color = HUD::INK) : Nil
      parts = segments(text, face)
      total = parts.sum { |(f, t)| advance(t, size, f) }
      left = case align
             when :center then x - total / 2
             when :right  then x - total
             else              x
             end
      o = size * outline
      if o > 0
        cursor = left
        parts.each do |(f, t)|
          glyphs, scale = run(t, size, f)
          ink_drawing = glyphs.drawing(ink)
          8.times do |i|
            a = i * ::Math::PI / 4
            canvas.save do
              canvas.translate(cursor + (::Math.cos(a) * o).to_f32, y + (::Math.sin(a) * o).to_f32)
              canvas.scale(scale, scale)
              canvas.draw(ink_drawing)
            end
          end
          cursor += glyphs.advance_x.to_f32 * scale
        end
      end
      cursor = left
      parts.each do |(f, t)|
        glyphs, scale = run(t, size, f)
        canvas.save do
          canvas.translate(cursor, y)
          canvas.scale(scale, scale)
          canvas.draw(glyphs.drawing(color))
        end
        cursor += glyphs.advance_x.to_f32 * scale
      end
    end
  end

  # A comic burst at a world position: "KRASH!", "ARAY!", "-P1"...
  class Stamp
    getter text : String
    getter position : V
    getter color : Color
    getter size : Float32
    property age = 0.0
    getter life : Float64
    getter spin : Float32
    getter burst : Bool

    def initialize(@text, @position, @color, @size = 34_f32, @life = 0.9, @spin = 0_f32, @burst = true)
    end
  end

  # A passenger's shouted reply in a speech bubble, on the side of the screen
  # matching the side of the street their stop is on.
  class Reply
    LIFE = 2.0

    getter text : String
    # +1 for the left side of the road, -1 for the right.
    getter side : Int32
    getter mood : Replies::Mood
    property age = 0.0

    def initialize(@text, @side, @mood)
    end
  end

  # Heads-up display: pesos, clock, seats, destinations, dial, stamps, and
  # the comic panels: fares reaching the fare box (right) and passengers
  # getting on (left).
  class HUD
    INK        = JeepneyJam.rgb(0x16101a)
    WHITE      = JeepneyJam.rgb(0xffffff)
    YELLOW     = JeepneyJam.rgb(0xffd23f)
    GOLD       = JeepneyJam.rgb(0xffc81e)
    GOLD_DARK  = JeepneyJam.rgb(0xa86a00)
    RED        = JeepneyJam.rgb(0xff3348)
    GREEN      = JeepneyJam.rgb(0x3ee06a)
    PINK       = JeepneyJam.rgb(0xff4fa3)
    CYAN       = JeepneyJam.rgb(0x3ec1ff)
    DOTS_WIN   = Color.new(1_f32, 0.55_f32, 0.1_f32, 0.35_f32)
    DOTS_LOSE  = Color.new(0.15_f32, 0.2_f32, 0.6_f32, 0.3_f32)
    PANEL_WIN  = JeepneyJam.rgb(0xffe066)
    PANEL_LOSE = JeepneyJam.rgb(0x8fb3ff)
    SHADE      = Color.new(0.05_f32, 0.03_f32, 0.06_f32, 0.55_f32)

    getter lettering = Lettering.new
    getter stamps = [] of Stamp
    getter panels = [] of CoinPanel
    getter boardings = [] of BoardPanel
    # Lettering for the cabin's signs, made on the first panel render.
    @cabin_signs : SignAtlas? = nil
    getter replies = [] of Reply
    @shown_pesos = 0.0
    @flash = 0.0
    @charges = [] of Tuple(Float64, Int32)
    @time = 0.0
    # How far each part of the HUD's chrome has faded in (0 hidden, 1 shown).
    # The tutorial reveals them one at a time as it explains them; play
    # fades in whatever is left. Stamps, replies, the dial and coin panels
    # are part of the action and always show.
    getter reveal = {:seats => 1.0, :destinations => 1.0, :pesos => 1.0, :clock => 1.0}
    @reveal_to = {:seats => 1.0, :destinations => 1.0, :pesos => 1.0, :clock => 1.0}

    # Hides the chrome at once (the title's run before play).
    def conceal : Nil
      @reveal.each_key { |k| @reveal[k] = 0.0; @reveal_to[k] = 0.0 }
    end

    # Fades one part (or all, with nil) in.
    def show(part : Symbol? = nil) : Nil
      @reveal_to.each_key { |k| @reveal_to[k] = 1.0 if part.nil? || part == k }
    end

    def hide_all : Nil
      @reveal_to.each_key { |k| @reveal_to[k] = 0.0 }
    end

    # Jumps the peso counter to `pesos` without counting.
    def settle(pesos : Int32) : Nil
      @shown_pesos = pesos.to_f
      @flash = 0.0
      @charges.clear
    end

    def close : Nil
      @panels.each(&.close)
      @boardings.each(&.close)
    end

    def stamp(text : String, position : V, color : Color, size = 34_f32, life = 0.9, burst = true) : Nil
      # Keep the chaos legible: one fresh stamp per spot at a time.
      crowded = @stamps.any? do |other|
        d = other.position - position
        other.age < 0.4 && d.x * d.x + d.z * d.z < 9
      end
      return if crowded && size < 44
      @stamps.shift if @stamps.size > 8
      @stamps << Stamp.new(text, position, color, size, life, (::Math.sin(@time * 13 + position.x) * 0.25).to_f32, burst)
    end

    # Shows a rider's reply, replacing any still showing on that side.
    def reply(text : String, side : Int32, mood : Replies::Mood) : Nil
      @replies.reject! { |r| r.side == side }
      @replies << Reply.new(text, side, mood)
    end

    # At most this many coin and boarding panels show at once.
    MAX_COIN_PANELS  = 2
    MAX_BOARD_PANELS = 2

    def coins(win : Bool, amount : Int32, count : Int32) : Nil
      @panels.shift.close if @panels.size >= MAX_COIN_PANELS
      @panels << CoinPanel.new(win, amount, count, (-0.06 + (@panels.size * 0.05)).to_f32)
    end

    # Shows a passenger getting on; `aboard` counts everyone now aboard.
    def board(person : Person, side : Int32, aboard : Int32) : Nil
      @boardings.shift.close if @boardings.size >= MAX_BOARD_PANELS
      count = person.boarded > 0 ? person.boarded.to_i : aboard
      text, colour = BoardPanel.caption(person.role, aboard, count)
      fare = person.fare.try(&.value) || 0
      @boardings << BoardPanel.new(person, fare, text, colour, (0.06 - @boardings.size * 0.05).to_f32)
    end

    # Renders the 3D scene of every panel showing, before the HUD is drawn
    # over a `width` x `height` frame. `run` is the running `Run`.
    def render_panels(renderer, run, width : Int32, height : Int32) : Nil
      return if @panels.empty? && @boardings.empty?
      s = {width / 1280_f32, height / 800_f32}.min
      atlas = @cabin_signs ||= SignAtlas.new(renderer, @lettering, Cabin.labels)
      unless @panels.empty?
        view = CabinView.of(run)
        @panels.each(&.render(renderer, view, s, atlas))
      end
      @boardings.each(&.render(renderer, run, s, atlas))
    end

    def charge(amount : Int32 = 1) : Nil
      @charges << {0.0, -{amount.abs, 1}.max}
      @charges.shift if @charges.size > 12
    end

    def step(dt : Float64, pesos : Int32) : Nil
      @time += dt
      fade(1.0 / 60)
      @stamps.each { |s| s.age += dt }
      @stamps.reject! { |s| s.age > s.life }
      @replies.each { |r| r.age += dt }
      @replies.reject! { |r| r.age > Reply::LIFE }
      @panels.each(&.step(dt))
      @panels.reject! { |p| (p.done? && (p.close || true)) }
      @boardings.each(&.step(dt))
      @boardings.reject! { |p| (p.done? && (p.close || true)) }
      @charges.map! { |(age, v)| {age + dt, v} }
      @charges.reject! { |(age, _)| age > 0.8 }
      before = @shown_pesos
      @shown_pesos += (pesos - @shown_pesos) * (1 - ::Math.exp(-dt * 9))
      @shown_pesos = pesos.to_f if (pesos - @shown_pesos).abs < 0.5
      @flash = 0.35 if pesos > before + 2
      @flash = {@flash - dt, 0.0}.max
    end

    # Eases the chrome toward its reveal targets; also runs while the run is
    # frozen, so a paused tutorial still fades parts in.
    def fade(dt : Float64) : Nil
      @reveal_to.each { |k, to| @reveal[k] += (to - @reveal[k]).clamp(-dt * 2.5, dt * 2.5) }
    end

    # Draws one part of the chrome at its reveal level.
    private def chrome(canvas, part : Symbol, &) : Nil
      a = @reveal[part]
      return if a <= 0.01
      if a >= 0.99
        yield
      else
        canvas.layer(opacity: a.to_f32) { yield }
      end
    end

    def draw(canvas, game : Run, w : Int32, h : Int32) : Nil
      s = {w / 1280_f32, h / 800_f32}.min
      speed_lines(canvas, game, w, h) if (game.drive.drifting? || game.town.slowmo?) && game.time_scale > 0.5
      stamps(canvas, game, w, h, s)
      replies(canvas, w, h, s)
      chrome(canvas, :pesos) { pesos(canvas, game, w, s) }
      chrome(canvas, :clock) { clock(canvas, game, w, s) }
      chrome(canvas, :seats) { seats(canvas, game, s) }
      chrome(canvas, :destinations) { destinations(canvas, game, w, h, s) }
      dial(canvas, game, w, h, s)
      y = h - 130 * s
      @panels.each_with_index do |panel, i|
        panel.draw(canvas, @lettering, w - 190 * s - i * 26 * s, y - i * 18 * s, s)
      end
      # Boardings show at the bottom left, mirroring the coin panels.
      @boardings.each_with_index do |panel, i|
        panel.draw(canvas, @lettering, 190 * s + i * 26 * s, y - i * 18 * s, s, -1)
      end
    end

    private def pesos(canvas, game, w, s) : Nil
      value = @shown_pesos.round.to_i
      debt = value < 0
      text = debt ? "-#{@lettering.peso}#{value.abs}" : "#{@lettering.peso}#{value}"
      size = (62 + @flash * 40).to_f32 * s
      @lettering.draw(canvas, text, w / 2_f32, 74 * s, size, debt ? RED : (@flash > 0 ? GREEN : YELLOW), align: :center, face: :heavy)
      @lettering.draw(canvas, debt ? "UTANG!" : "/ #{@lettering.peso}#{Ledger::GOAL}", w / 2_f32, 104 * s, 20 * s, debt ? RED : WHITE, align: :center)
      @charges.each_with_index do |(age, amt), i|
        alpha = (1 - age / 0.8).to_f32
        @lettering.draw(canvas, "-#{@lettering.peso}#{amt.abs}", w / 2_f32 + 130 * s + (i % 4) * 14 * s, (40 + (i % 4) * 16 - age * 60).to_f32 * s, (amt.abs >= 2 ? 28 : 24) * s,
          PathCache.fade(RED, alpha), align: :left, ink: PathCache.fade(INK, alpha))
      end
    end

    private def clock(canvas, game, w, s) : Nil
      t = game.ledger.elapsed
      text = "%d:%04.1f" % {(t / 60).to_i, t % 60}
      @lettering.draw(canvas, text, w - 30 * s, 58 * s, 40 * s, WHITE, align: :right, face: :heavy)
      badge = "#{game.location.short_label} · #{game.difficulty.assist? ? "AUTO" : "MANUAL"}"
      @lettering.draw(canvas, badge, w - 30 * s, 84 * s, 18 * s, CYAN, align: :right)
    end

    private def seats(canvas, game, s) : Nil
      taken = game.town.seats_taken
      x0, y0 = 28 * s, 34 * s
      @lettering.draw(canvas, taken >= Town::SEATS ? "PUNO NA!" : "SEATS #{taken}/#{Town::SEATS}", x0, y0, 22 * s, taken >= Town::SEATS ? RED : WHITE)
      12.times do |i|
        cx = x0 + 12 * s + (i % 6) * 26 * s
        cy = y0 + 22 * s + (i // 6) * 26 * s
        canvas.save do
          canvas.translate(cx, cy)
          canvas.scale(10 * s, 10 * s)
          canvas.fill(PathCache.circle, paint: i < taken ? YELLOW : Color.new(0.2_f32, 0.2_f32, 0.25_f32, 0.6_f32))
          canvas.stroke(PathCache.circle, paint: INK, style: VP::Stroke.new(width: 0.3))
        end
      end
    end

    private def destinations(canvas, game, w, h, s) : Nil
      y = 132 * s
      shown = game.town.riders.sort_by { |r| r.fare.try(&.destination).try(&.s) || 1e9 }.first(6)
      shown.each do |r|
        fare = r.fare.not_nil!
        door = fare.destination
        distance = door ? (door.s - game.drive.s) : nil
        panel = PathCache.get("dest-#{s.round(3)}") { VP::Path.build { |p| p.round_rect(0, 0, 250 * s, 34 * s, 8 * s) } }
        canvas.save do
          canvas.translate(20 * s, y - 24 * s)
          canvas.fill(panel, paint: SHADE)
        end
        fare.coins.times do |i|
          canvas.save do
            canvas.translate(38 * s + i * 16 * s, y - 7 * s)
            canvas.scale(8 * s, 8 * s)
            canvas.fill(PathCache.circle, paint: GOLD)
            canvas.stroke(PathCache.circle, paint: INK, style: VP::Stroke.new(width: 0.25))
          end
        end
        x = 38 * s + fare.coins * 16 * s + 4 * s
        tag = special_tag(fare)
        if tag
          @lettering.draw(canvas, tag[0], x, y + 1 * s, 16 * s, tag[1])
          x += @lettering.width(tag[0], 16 * s) + 8 * s
        end
        label = if distance.nil?
                  "..."
                elsif distance < -3
                  "PARA!"
                elsif distance < Town::DROP_ZONE
                  "NOW! #{door.not_nil!.side > 0 ? "<" : ">"}"
                else
                  "#{distance.round.to_i}m #{door.not_nil!.side > 0 ? "<" : ">"}"
                end
        @lettering.draw(canvas, label, 262 * s, y + 1 * s, 20 * s, distance && distance < Town::DROP_ZONE ? GREEN : WHITE, align: :right)
        y += 40 * s
      end
    end

    private def special_tag(fare : Fare) : Tuple(String, Color)?
      case fare.role
      when .husband?, .wife?
        fare.partner_aboard ? {"COUPLE +50%", PINK} : {"COUPLE ₱0", RED}
      when .backpacker? then {"+25%", CYAN}
      when .free_spirit?
        fare.peaceful ? {"PEACE +100%", GREEN} : {"PEACE LOST", RED}
      when .veteran? then {"VET +#{fare.carnage * 5}%", YELLOW}
      else                nil
      end
    end

    private def dial(canvas, game, w, h, s) : Nil
      return unless dial = game.town.dial
      x, y, visible = game.stage.project(game.drive.rear + JeepneyJam.v(0, 2.6, 0), w, h)
      x, y = w / 2_f32, h * 0.42_f32 unless visible
      side = game.town.dial_side
      radius = 120 * s
      # The dial is drawn as if looking down: right of centre is forward.
      base = side > 0 ? ::Math::PI : 0.0
      flip = side > 0 ? 1.0 : -1.0
      angle = ->(a : Float64) { base - a * flip }
      canvas.save do
        canvas.translate(x, y)
        back = PathCache.get("dial-back-#{side}-#{s.round(3)}") do VP::Path.build do |p|
          p.move_to(0, 0)
          p.arc(0, 0, radius + 10 * s, angle.call(-Dial::RANGE - 0.15) - ::Math::PI / 2, angle.call(Dial::RANGE + 0.15) - ::Math::PI / 2, counterclockwise: side > 0)
          p.close
        end end
        canvas.fill(back, paint: Color.new(1_f32, 0.97_f32, 0.85_f32, 0.92_f32))
        canvas.stroke(back, paint: INK, style: VP::Stroke.new(width: 5 * s))
        # Wedges are built once per width around angle zero and rotated into place.
        canvas.save do
          canvas.rotate((angle.call(dial.target) - angle.call(0.0)).to_f32)
          wedge = PathCache.get("dial-wedge-#{side}-#{dial.wedge}-#{s.round(3)}") do
            VP::Path.build do |p|
              p.move_to(0, 0)
              p.arc(0, 0, radius, angle.call(-dial.wedge) - ::Math::PI / 2, angle.call(dial.wedge) - ::Math::PI / 2, counterclockwise: side > 0)
              p.close
            end
          end
          canvas.fill(wedge, paint: GREEN)
          sweet = PathCache.get("dial-sweet-#{side}-#{dial.wedge}-#{s.round(3)}") do
            VP::Path.build do |p|
              p.move_to(0, 0)
              p.arc(0, 0, radius, angle.call(-dial.wedge * 0.3) - ::Math::PI / 2, angle.call(dial.wedge * 0.3) - ::Math::PI / 2, counterclockwise: side > 0)
              p.close
            end
          end
          canvas.fill(sweet, paint: YELLOW)
        end
        a = angle.call(dial.arm) - ::Math::PI / 2
        arm = PathCache.get("dial-arm-#{s.round(3)}") { VP::Path.build { |p| p.move_to(0, 0); p.line_to(radius * 1.08, 0) } }
        canvas.save do
          canvas.rotate(a.to_f32)
          canvas.stroke(arm, paint: INK, style: VP::Stroke.new(width: 9 * s, cap: :round))
          canvas.stroke(arm, paint: RED, style: VP::Stroke.new(width: 5 * s, cap: :round))
        end
        canvas.save do
          canvas.scale(10 * s, 10 * s)
          canvas.fill(PathCache.circle, paint: INK)
        end
      end
      @lettering.draw(canvas, "LET GO!", x, y + 46 * s, 28 * s, YELLOW, align: :center)
    end

    private def stamps(canvas, game, w, h, s) : Nil
      @stamps.each do |stamp|
        x, y, visible = game.stage.project(stamp.position + JeepneyJam.v(0, 1.2 + stamp.age * 1.4, 0), w, h)
        next unless visible
        k = (stamp.age / stamp.life)
        pop = stamp.age < 0.12 ? stamp.age / 0.12 * 1.3 : 1.3 - 0.3 * {(stamp.age - 0.12) / 0.2, 1.0}.min
        alpha = (1 - ((k - 0.7) / 0.3).clamp(0.0, 1.0)).to_f32
        size = stamp.size * s * pop.to_f32
        begin
          canvas.save do
            canvas.translate(x, y)
            canvas.rotate(stamp.spin)
            if stamp.burst
              burst = PathCache.get("burst") do
                VP::Path.build do |p|
                  points = 14
                  points.times do |i|
                    r = (i.even? ? 1.0 : 0.62) * 1.25 + (i % 3) * 0.08
                    a = i * 2 * ::Math::PI / points
                    i == 0 ? p.move_to(::Math.cos(a) * r * 1.5, ::Math.sin(a) * r) : p.line_to(::Math.cos(a) * r * 1.5, ::Math.sin(a) * r)
                  end
                  p.close
                end
              end
              canvas.save do
                canvas.scale(size, size)
                canvas.fill(burst, paint: PathCache.fade(WHITE, alpha))
                canvas.stroke(burst, paint: PathCache.fade(INK, alpha), style: VP::Stroke.new(width: (4 * s / size).to_f64, join: :miter))
              end
            end
            @lettering.draw(canvas, stamp.text, 0_f32, size * 0.36_f32, size, PathCache.fade(stamp.color, alpha), align: :center,
              ink: PathCache.fade(INK, alpha))
          end
        end
      end
    end

    BUBBLE_FILL = {Replies::Mood::Thanks => WHITE, Replies::Mood::Delight => PANEL_WIN,
                   Replies::Mood::Angry => WHITE, Replies::Mood::Missed => WHITE}
    BUBBLE_TEXT = {Replies::Mood::Thanks => GREEN, Replies::Mood::Delight => PINK,
                   Replies::Mood::Angry => RED, Replies::Mood::Missed => CYAN}

    private def replies(canvas, w, h, s) : Nil
      @replies.each do |r|
        size = 32_f32 * s
        half_w = ((@lettering.width(r.text, size) + 44 * s) / 2).round.to_f32
        half_h = (size * 0.95_f32).round.to_f32
        outward = r.side > 0 ? -1 : 1
        age = r.age
        pop = age < 0.1 ? 0.5 + age / 0.1 * 0.65 : age < 0.22 ? 1.15 - (age - 0.1) / 0.12 * 0.15 : 1.0
        alpha = (1 - ((age - (Reply::LIFE - 0.35)) / 0.35).clamp(0.0, 1.0)).to_f32
        shake = r.mood.angry? ? ::Math.sin(age * 70) * 4 * s * {1 - age * 2, 0.0}.max : 0.0
        x = w / 2_f32 + outward * w * 0.17_f32 + shake.to_f32
        y = h * 0.22_f32 - (age * 5 * s).to_f32
        bubble = PathCache.get("reply-#{r.mood.angry?}-#{half_w}-#{half_h}-#{outward}-#{s.round(2)}") do
          r.mood.angry? ? jagged_bubble(half_w, half_h, outward, s) : speech_bubble(half_w, half_h, outward, s)
        end
        canvas.save do
          canvas.translate(x, y)
          canvas.rotate(outward * -0.04_f32)
          canvas.scale(pop.to_f32, pop.to_f32)
          canvas.fill(bubble, paint: PathCache.fade(BUBBLE_FILL[r.mood], alpha))
          canvas.stroke(bubble, paint: PathCache.fade(INK, alpha), style: VP::Stroke.new(width: (4 * s).to_f64, join: :round))
          @lettering.draw(canvas, r.text, 0_f32, size * 0.36_f32, size, PathCache.fade(BUBBLE_TEXT[r.mood], alpha),
            align: :center, ink: PathCache.fade(INK, alpha))
        end
      end
    end

    # A rounded speech bubble with its tail pointing down toward the street on
    # side `outward` (-1 left, +1 right of the screen).
    private def speech_bubble(hw : Float32, hh : Float32, outward : Int32, s : Float32) : VP::Path
      r = hh
      VP::Path.build do |p|
        p.move_to(-hw + r, -hh)
        p.line_to(hw - r, -hh)
        p.quadratic_to(hw, -hh, hw, 0)
        p.quadratic_to(hw, hh, hw - r, hh)
        tail = [{outward * hw * 0.55_f32, hh}, {outward * (hw * 0.62_f32 + 34 * s), hh + 30 * s}, {outward * hw * 0.25_f32, hh}]
        tail = tail.reverse if outward < 0
        tail.each { |(tx, ty)| p.line_to(tx, ty) }
        p.line_to(-hw + r, hh)
        p.quadratic_to(-hw, hh, -hw, 0)
        p.quadratic_to(-hw, -hh, -hw + r, -hh)
        p.close
      end
    end

    # A spiky shout bubble with a jagged tail, for angry replies.
    private def jagged_bubble(hw : Float32, hh : Float32, outward : Int32, s : Float32) : VP::Path
      VP::Path.build do |p|
        points = 22
        points.times do |i|
          a = i * 2 * ::Math::PI / points
          k = i.even? ? 1.22 : 0.98
          px = ::Math.cos(a) * (hw + 10 * s) * k
          py = ::Math.sin(a) * hh * 1.35 * k
          # Stretch one lower spike outward into a tail toward the street.
          if i == (outward > 0 ? 3 : points // 2 - 3)
            px += outward * 26 * s
            py += 22 * s
          end
          i == 0 ? p.move_to(px, py) : p.line_to(px, py)
        end
        p.close
      end
    end

    private def speed_lines(canvas, game, w, h) : Nil
      variant = (@time * 24).to_i % 6
      lines = PathCache.get("speed-#{variant}-#{w}x#{h}") do
        VP::Path.build do |p|
          24.times do |i|
            a = i * 2 * ::Math::PI / 24 + ::Math.sin(variant * 31 + i) * 0.05
            r0 = {w, h}.max * (0.42 + 0.06 * ::Math.sin(variant * 47 + i * 3))
            r1 = {w, h}.max * 0.8
            p.move_to(w / 2 + ::Math.cos(a) * r0, h / 2 + ::Math.sin(a) * r0 * 0.7)
            p.line_to(w / 2 + ::Math.cos(a) * r1, h / 2 + ::Math.sin(a) * r1 * 0.7)
          end
        end
      end
      canvas.stroke(lines, paint: Color.new(1_f32, 1_f32, 1_f32, 0.32_f32), style: VP::Stroke.new(width: 3.0, cap: :round))
    end
  end
end
