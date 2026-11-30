require "garnet-text"

# Implemented in ios_font.m.
lib JeepneyCoreText
  alias Outline = Void*, Int32, Float32, Float32, Float32, Float32, Float32, Float32 -> Void

  fun open = jeepney_font_open(name : UInt8*) : Void*
  fun metrics = jeepney_font_metrics(font : Void*, ascent : Float32*, descent : Float32*, leading : Float32*)
  fun glyph = jeepney_font_glyph(font : Void*, codepoint : UInt32, advance : Float32*) : UInt16
  fun outline = jeepney_font_outline(font : Void*, glyph : UInt16, context : Void*, callback : Outline)
end

module JeepneyJam
  # A Core Text face on iOS, where the desktop's HarfBuzz and Impact are not
  # available. Each name is a PostScript font name; ".system-black" and
  # ".system-heavy" select the system font at that weight. The first name
  # that resolves is used. Shaping maps characters to glyphs one by one with
  # their advances, which is all the HUD's Latin lettering needs.
  class CoreTextFont < Garnet::Text::Font
    alias T = Garnet::Text

    @font : Void*
    @metrics : T::Metrics
    @paths = {} of UInt32 => Garnet::Vector::Path
    @glyphs = {} of Char => Tuple(UInt16, Float32)

    def initialize(names : Enumerable(String))
      font = Pointer(Void).null
      names.each do |name|
        font = JeepneyCoreText.open(name)
        break unless font.null?
      end
      font = JeepneyCoreText.open(".system-black") if font.null?
      raise "No Core Text font for #{names.join(", ")}" if font.null?
      @font = font
      ascent = descent = leading = 0_f32
      JeepneyCoreText.metrics(font, pointerof(ascent), pointerof(descent), pointerof(leading))
      @metrics = T::Metrics.new(ascent, descent, leading)
    end

    def metrics : T::Metrics
      @metrics
    end

    private def lookup(char : Char) : Tuple(UInt16, Float32)
      @glyphs[char] ||= begin
        advance = 0_f32
        id = JeepneyCoreText.glyph(@font, char.ord.to_u32, pointerof(advance))
        {id, advance}
      end
    end

    def supports?(char : Char) : Bool
      lookup(char)[0] != 0
    end

    def glyph_path(id : UInt32) : Garnet::Vector::Path
      @paths[id] ||= Garnet::Vector::Path.build do |path|
        JeepneyCoreText.outline(@font, id.to_u16, Box.box(path), ->(context : Void*, kind : Int32, a : Float32, b : Float32, c : Float32, d : Float32, e : Float32, f : Float32) do
          pen = Box(typeof(path)).unbox(context)
          case kind
          when 0 then pen.move_to(a, b)
          when 1 then pen.line_to(a, b)
          when 2 then pen.quadratic_to(a, b, c, d)
          when 3 then pen.curve_to(a, b, c, d, e, f)
          when 4 then pen.close
          end
        end)
      end
    end

    def shape(text : String, size : Float32, direction : T::Direction = T::Direction::LTR,
              script : String? = nil, language : String = "und", features : Enumerable(String) = [] of String) : T::GlyphRun
      offset = 0
      x = 0_f32
      glyphs = text.chars.map do |char|
        id, advance_em = lookup(char)
        advance = advance_em * size
        last = offset + char.bytesize
        glyph = T::Glyph.new(id.to_u32, offset, last, x, 0_f32, advance, 0_f32)
        x += advance
        offset = last
        glyph
      end
      T::GlyphRun.new(self, text, size, glyphs, direction)
    end
  end
end
