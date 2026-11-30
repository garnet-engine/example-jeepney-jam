module JeepneyJam
  # Comic overlays for the cinematics: caption boxes with arrows, the skip
  # button, speech bubbles and the big "LET'S GO!" burst. Sizes are in the
  # 1280x800 design space, scaled by `s`.
  module Comic
    CAPTION = JeepneyJam.rgb(0xfff4d6)

    def self.smooth(t : Float64) : Float64
      k = t.clamp(0.0, 1.0)
      k * k * (3 - 2 * k)
    end

    # Splits text into lines no wider than `width`.
    def self.wrap(l : Lettering, text : String, size : Float32, width : Float32) : Array(String)
      lines = [] of String
      line = ""
      text.split(' ').each do |word|
        attempt = line.empty? ? word : "#{line} #{word}"
        if !line.empty? && l.width(attempt, size) > width
          lines << line
          line = word
        else
          line = attempt
        end
      end
      lines << line unless line.empty?
      lines
    end

    # A caption box: a title in red, body text, and a prompt in the corner.
    # With a `target` (screen point) the box sits clear of it and a fat
    # arrow points at it. `age` pops the box in.
    def self.caption(canvas, l : Lettering, w : Int32, h : Int32, s : Float32, title : String, body : Array(String),
                     target : Tuple(Float32, Float32)?, prompt : String, age : Float64, time : Float64,
                     clear : Tuple(Float32, Float32, Float32)? = nil) : Nil
      size = 25 * s
      width = 560 * s
      lines = body.flat_map { |para| wrap(l, para, size, width - 44 * s) }
      bw = {width, l.width(title, 40 * s, :heavy) + 60 * s}.max
      bh = 78 * s + lines.size * 33 * s + 40 * s
      # Clear of the target and of the jeepney (low in the middle): beside
      # a target high in the frame, above one low in it.
      x, y = (w - bw) / 2, 120 * s
      anchor = nil.as(Tuple(Float32, Float32)?)
      if t = target
        tx, ty = t
        if ty < h * 0.62_f32 && (tx - w / 2).abs > w * 0.08_f32
          x = tx >= w / 2 ? tx - bw - 110 * s : tx + 110 * s
          x = x.clamp(30 * s, w - bw - 30 * s)
          y = (ty - bh / 2).clamp(110 * s, h * 0.62_f32 - bh)
          y = {y, 110 * s}.max
          anchor = {tx >= w / 2 ? x + bw : x, y + bh / 2}
        else
          x = (tx - bw / 2).clamp(30 * s, w - bw - 30 * s)
          y = ty > h * 0.5 ? {ty - bh - 110 * s, 110 * s}.max : {ty + 110 * s, h - bh - 60 * s}.min
          anchor = {x + bw / 2, ty > y + bh / 2 ? y + bh : y}
        end
      end
      # Kept clear of a circle (x, y, radius), such as the drop-off dial:
      # beside it if there's room, else below or above it.
      if c = clear
        cx, cy, r = c
        gap = 24 * s
        top, bottom = 110 * s, h - 60 * s
        y_mid = (cy - bh / 2).clamp(top, bottom - bh)
        spots = [
          {cx + r + gap, y_mid}, {cx - r - gap - bw, y_mid},
          {(cx - bw / 2).clamp(30 * s, w - bw - 30 * s), cy + r + gap},
          {(cx - bw / 2).clamp(30 * s, w - bw - 30 * s), cy - r - gap - bh},
        ]
        if spot = spots.find { |(sx, sy)| sx >= 30 * s && sx + bw <= w - 30 * s && sy >= top && sy + bh <= bottom }
          x, y = spot
        else
          x, y = (cx > w / 2 ? 30 * s : w - bw - 30 * s), top
        end
        anchor = nil
      end
      pop = age < 0.12 ? 0.6 + age / 0.12 * 0.5 : age < 0.24 ? 1.1 - (age - 0.12) / 0.12 * 0.1 : 1.0
      if (t = target) && (a = anchor)
        arrow(canvas, s, a, t, age)
      end
      canvas.save do
        canvas.translate(x + bw / 2, y + bh / 2)
        canvas.rotate(-0.015_f32)
        canvas.scale(pop.to_f32, pop.to_f32)
        box = PathCache.get("caption-#{bw.round}-#{bh.round}") do
          VP::Path.build do |p|
            p.move_to(-bw / 2 - 3 * s, -bh / 2 + 4 * s)
            p.line_to(bw / 2 + 4 * s, -bh / 2 - 3 * s)
            p.line_to(bw / 2, bh / 2 + 3 * s)
            p.line_to(-bw / 2 + 2 * s, bh / 2 - 1 * s)
            p.close
          end
        end
        canvas.save do
          canvas.translate(8 * s, 10 * s)
          canvas.fill(box, paint: Color.new(0.05_f32, 0.02_f32, 0.08_f32, 0.5_f32))
        end
        canvas.fill(box, paint: CAPTION)
        canvas.stroke(box, paint: HUD::INK, style: VP::Stroke.new(width: 6 * s, join: :miter))
        left = -bw / 2 + 24 * s
        top = -bh / 2
        l.draw(canvas, title, left, top + 50 * s, 40 * s, HUD::RED, face: :heavy)
        lines.each_with_index do |line, i|
          l.draw(canvas, line, left, top + 90 * s + i * 33 * s, size, HUD::INK, outline: 0_f32)
        end
        blink = (::Math.sin(time * 5) * 0.5 + 0.5).to_f32
        l.draw(canvas, prompt, bw / 2 - 20 * s, bh / 2 - 14 * s, 22 * s, PathCache.fade(HUD::WHITE, 0.55_f32 + 0.45_f32 * blink),
          align: :right, ink: PathCache.fade(HUD::INK, 0.55_f32 + 0.45_f32 * blink))
      end
    end

    # A fat comic arrow from `from` to just short of `to`, bobbing.
    def self.arrow(canvas, s : Float32, from : Tuple(Float32, Float32), to : Tuple(Float32, Float32), age : Float64) : Nil
      fx, fy = from
      tx, ty = to
      dx, dy = tx - fx, ty - fy
      length = ::Math.sqrt(dx * dx + dy * dy).to_f32
      return if length < 40 * s
      grow = smooth(age / 0.25).to_f32
      bob = (::Math.sin(age * 7) * 6).to_f32 * s
      reach = (length - 34 * s + bob) * grow
      return if reach < 20 * s
      angle = ::Math.atan2(dy, dx).to_f32
      canvas.save do
        canvas.translate(fx, fy)
        canvas.rotate(angle)
        head = 34 * s
        body = 11 * s
        shape = VP::Path.build do |p|
          p.move_to(0, -body * 0.7)
          p.line_to(reach - head, -body)
          p.line_to(reach - head, -head * 0.75)
          p.line_to(reach, 0)
          p.line_to(reach - head, head * 0.75)
          p.line_to(reach - head, body)
          p.line_to(0, body * 0.7)
          p.close
        end
        canvas.fill(shape, paint: HUD::YELLOW)
        canvas.stroke(shape, paint: HUD::INK, style: VP::Stroke.new(width: 5 * s, join: :miter))
      end
    end

    # The skip button, top right: its centre and half size in inset space.
    def self.skip_button(w : Int32, h : Int32) : Tuple(Float32, Float32, Float32, Float32)
      s = {w / 1280_f32, h / 800_f32}.min
      {w - 110 * s, 52 * s, 86 * s, 28 * s}
    end

    def self.skip(canvas, l : Lettering, w : Int32, h : Int32, label : String, alpha : Float32) : Nil
      return if alpha <= 0.02
      s = {w / 1280_f32, h / 800_f32}.min
      cx, cy, hw, hh = skip_button(w, h)
      pill = PathCache.get("skip-#{hw.round}-#{hh.round}") { VP::Path.build { |p| p.round_rect(-hw, -hh, hw * 2, hh * 2, hh) } }
      canvas.save do
        canvas.translate(cx, cy)
        canvas.fill(pill, paint: PathCache.fade(Color.new(0.05_f32, 0.03_f32, 0.08_f32, 0.72_f32), alpha))
        canvas.stroke(pill, paint: PathCache.fade(HUD::WHITE, alpha), style: VP::Stroke.new(width: 3 * s))
      end
      l.draw(canvas, label, cx, cy + 9 * s, 26 * s, PathCache.fade(HUD::WHITE, alpha), align: :center, ink: PathCache.fade(HUD::INK, alpha))
    end

    # A shouted speech bubble with its tail pointing at (x, y).
    def self.shout(canvas, l : Lettering, s : Float32, text : String, x : Float32, y : Float32, age : Float64, w : Int32) : Nil
      size = 44 * s
      half_w = ((l.width(text, size, :heavy) + 60 * s) / 2).round.to_f32
      half_h = (size * 1.05_f32).round.to_f32
      pop = age < 0.1 ? 0.5 + age / 0.1 * 0.7 : age < 0.22 ? 1.2 - (age - 0.1) / 0.12 * 0.2 : 1.0
      shake = (::Math.sin(age * 60) * 5 * {1 - age * 1.5, 0.0}.max).to_f32 * s
      cx = (x + 40 * s).clamp(half_w + 20 * s, w - half_w - 20 * s)
      cy = {y - half_h - 90 * s, half_h + 30 * s}.max
      bubble = PathCache.get("shout-#{half_w}-#{half_h}") do
        VP::Path.build do |p|
          points = 24
          points.times do |i|
            a = i * 2 * ::Math::PI / points
            k = i.even? ? 1.2 : 0.97
            px = ::Math.cos(a) * (half_w + 10 * s) * k
            py = ::Math.sin(a) * half_h * 1.35 * k
            i == 0 ? p.move_to(px, py) : p.line_to(px, py)
          end
          p.close
        end
      end
      canvas.save do
        canvas.translate(cx + shake, cy)
        canvas.rotate(-0.04_f32)
        canvas.scale(pop.to_f32, pop.to_f32)
        # The tail, from under the bubble down to the speaker.
        tail = VP::Path.build do |p|
          p.move_to(-30 * s, half_h * 0.9_f32)
          p.line_to(x - cx - shake, y - cy - 10 * s)
          p.line_to(18 * s, half_h * 0.9_f32)
          p.close
        end
        canvas.fill(tail, paint: HUD::WHITE)
        canvas.stroke(tail, paint: HUD::INK, style: VP::Stroke.new(width: (5 * s).to_f64, join: :miter))
        canvas.fill(bubble, paint: HUD::WHITE)
        canvas.stroke(bubble, paint: HUD::INK, style: VP::Stroke.new(width: (5 * s).to_f64, join: :miter))
        l.draw(canvas, text, 0_f32, size * 0.36_f32, size, HUD::RED, align: :center, face: :heavy)
      end
    end

    # The big "LET'S GO!" as control begins: it slams in, holds and flies off.
    def self.lets_go(canvas, l : Lettering, w : Int32, h : Int32, age : Float64) : Nil
      return if age < 0 || age > 1.6
      s = {w / 1280_f32, h / 800_f32}.min
      pop = age < 0.14 ? 0.3 + age / 0.14 * 1.0 : age < 0.3 ? 1.3 - (age - 0.14) / 0.16 * 0.3 : 1.0
      out = smooth((age - 1.15) / 0.45)
      alpha = (1 - out).to_f32
      canvas.save do
        canvas.translate(w / 2_f32, h * 0.42_f32 - (out * 260).to_f32 * s)
        canvas.rotate(-0.07_f32)
        canvas.scale((pop * (1 + out * 0.4)).to_f32, (pop * (1 + out * 0.4)).to_f32)
        burst = PathCache.get("letsgo-burst-#{s.round(3)}") do
          VP::Path.build do |p|
            points = 22
            points.times do |i|
              r = (i.even? ? 1.0 : 0.72) + (i % 3) * 0.05
              a = i * 2 * ::Math::PI / points
              px, py = ::Math.cos(a) * r * 330 * s, ::Math.sin(a) * r * 150 * s
              i == 0 ? p.move_to(px, py) : p.line_to(px, py)
            end
            p.close
          end
        end
        canvas.fill(burst, paint: PathCache.fade(HUD::YELLOW, alpha))
        canvas.stroke(burst, paint: PathCache.fade(HUD::INK, alpha), style: VP::Stroke.new(width: 8 * s, join: :miter))
        l.draw(canvas, "LET'S GO!", 0_f32, 40 * s, 112 * s, PathCache.fade(HUD::RED, alpha), align: :center, face: :heavy,
          outline: 0.1_f32, ink: PathCache.fade(HUD::INK, alpha))
      end
    end
  end
end
