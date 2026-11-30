module JeepneyJam
  # Hand-painted lettering for signboards, rendered once into a texture atlas
  # at startup and mapped onto sign quads through UVs.
  class SignAtlas
    WIDTH    = 1024
    ROW      =   64
    ROUTES   = ["BACLARAN - DIVISORIA", "QUIAPO - CUBAO", "LAWTON - PASAY", "KALAW - MABINI"]
    NAMES    = ["SIR JEEPS", "DADDY'S GIRL", "BAYAD MUNA", "GOD BLESS OUR TRIP"]
    INK      = Color.new(0.07_f32, 0.05_f32, 0.08_f32, 1_f32)

    getter texture : G::Texture
    getter material : G::Material3D
    @rects = {} of String => Tuple(Float32, Float32, Float32, Float32)
    @height : Int32

    def self.labels : Array(String)
      Street::SHOPS + Street::ADS + LocationModels::BGC_SHOPS + LocationModels::COAST_SHOPS + ROUTES + NAMES
    end

    # An atlas of the street's labels, or of `labels` (such as the cabin's).
    def initialize(renderer, lettering, labels : Array(String) = SignAtlas.labels)
      height = ROW * labels.size
      height = @height = 1 << (::Math.log2(height).ceil.to_i)
      drawing = G::Drawing.record do |canvas|
        labels.each_with_index do |label, i|
          size = 46_f32
          width = lettering.width(label, size)
          size *= {(WIDTH - 24) / width, 1_f32}.min
          lettering.draw(canvas, label, WIDTH / 2_f32, i * ROW + ROW * 0.72_f32, size, INK, align: :center, outline: 0_f32)
          used = {lettering.width(label, size) + 16, WIDTH.to_f32}.min
          @rects[label] = {((WIDTH - used) / 2) / WIDTH, (i * ROW).to_f32 / height, ((WIDTH + used) / 2) / WIDTH, ((i + 1) * ROW).to_f32 / height}
        end
      end
      @texture = renderer.render(drawing, G::RenderTarget.new(WIDTH, height))
      @material = G::Material3D.new(texture: @texture, alpha: :cutout, cutoff: 0.35_f32, double_sided: false)
    end

    # Fraction of the label's width to height, for fitting it on a board.
    def aspect(label : String) : Float32
      u0, v0, u1, v1 = @rects[label]
      ((u1 - u0) * WIDTH) / ((v1 - v0) * @height)
    end

    # Adds a quad facing `normal` with the label fitted inside width x height.
    def quad(b : MeshBuilder, label : String, center : V, right : V, up : V, normal : V, width : Float32, height : Float32) : Nil
      return unless rect = @rects[label]?
      u0, v0, u1, v1 = rect
      fit = {width, height * aspect(label)}.min
      half_w = fit / 2
      half_h = fit / aspect(label) / 2
      a = center - right * half_w - up * half_h
      c = center + right * half_w + up * half_h
      i = b.vertex(a, normal, u0, v1)
      b.vertex(center + right * half_w - up * half_h, normal, u1, v1)
      b.vertex(c, normal, u1, v0)
      b.vertex(center - right * half_w + up * half_h, normal, u0, v0)
      b.triangle(i, i + 1, i + 2)
      b.triangle(i, i + 2, i + 3)
    end
  end
end
