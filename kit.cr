require "garnet-ecs"
require "garnet-scene"
require "garnet-graphics"
require "./shaders/*"

# Shared rendering kit: procedural meshes, ink hulls and the game's toon materials.
module JeepneyJam
  alias G = Garnet::Graphics
  alias S = Garnet::Scene::Components
  alias M = Garnet::Math
  alias V = Garnet::Math::Vector3D
  alias Q = Garnet::Math::Quaternion
  alias Mat = Garnet::Math::Mat4
  alias Color = Garnet::Color

  UP = V.new(0_f32, 1_f32, 0_f32)

  def self.v(x, y, z) : V
    V.new(x.to_f32, y.to_f32, z.to_f32)
  end

  # An sRGB hex colour converted to the linear values the renderer shades with.
  def self.rgb(hex : Int32) : Color
    Color.new(linear((hex >> 16) & 255), linear((hex >> 8) & 255), linear(hex & 255), 1_f32)
  end

  def self.linear(byte : Int32) : Float32
    c = byte / 255.0
    (c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4).to_f32
  end

  def self.yaw(angle) : Q
    Q.axis_angle(UP, angle.to_f32)
  end

  # Builds indexed triangle meshes with per-vertex normals and UVs.
  class MeshBuilder
    getter positions = [] of Float32
    getter normals = [] of Float32
    getter uvs = [] of Float32
    getter indices = [] of UInt32
    getter colors = [] of Float32

    def vertex(p : V, n : V, u : Float32, w : Float32) : UInt32
      index = (@positions.size // 3).to_u32
      @positions.push(p.x, p.y, p.z)
      @normals.push(n.x, n.y, n.z)
      @uvs.push(u, w)
      index
    end

    def triangle(a : UInt32, b : UInt32, c : UInt32) : Nil
      @indices.push(a, b, c)
    end

    # Counter-clockwise quad seen from the side its normal faces.
    def quad(a : V, b : V, c : V, d : V, n : V, uv = {0_f32, 0_f32, 1_f32, 1_f32}) : Nil
      u0, v0, u1, v1 = uv
      i = vertex(a, n, u0, v1)
      vertex(b, n, u1, v1)
      vertex(c, n, u1, v0)
      vertex(d, n, u0, v0)
      triangle(i, i + 1, i + 2)
      triangle(i, i + 2, i + 3)
    end

    # Axis-aligned box from min to max corner, optionally under a transform.
    def box(min : V, max : V, transform : Mat? = nil, uv_scale = 0_f32) : Nil
      x0, y0, z0 = min.x, min.y, min.z
      x1, y1, z1 = max.x, max.y, max.z
      c = [{x0, y0, z1}, {x1, y0, z1}, {x1, y1, z1}, {x0, y1, z1}, {x1, y0, z0}, {x0, y0, z0}, {x0, y1, z0}, {x1, y1, z0}]
      faces = { { {0, 1, 2, 3}, {0, 0, 1}, {x1 - x0, y1 - y0} }, { {4, 5, 6, 7}, {0, 0, -1}, {x1 - x0, y1 - y0} },
               { {1, 4, 7, 2}, {1, 0, 0}, {z1 - z0, y1 - y0} }, { {5, 0, 3, 6}, {-1, 0, 0}, {z1 - z0, y1 - y0} },
               { {3, 2, 7, 6}, {0, 1, 0}, {x1 - x0, z1 - z0} }, { {5, 4, 1, 0}, {0, -1, 0}, {x1 - x0, z1 - z0} } }
      faces.each do |(face, n, size)|
        points = face.map { |i| corner = c[i]; point(V.new(corner[0], corner[1], corner[2]), transform) }
        normal = direction(JeepneyJam.v(n[0], n[1], n[2]), transform)
        uv = uv_scale > 0 ? {0_f32, 0_f32, size[0] * uv_scale, size[1] * uv_scale} : {0_f32, 0_f32, 1_f32, 1_f32}
        quad(points[0], points[1], points[2], points[3], normal, uv)
      end
    end

    def empty? : Bool
      @indices.empty?
    end

    def build : G::Mesh3D
      colors = @colors.size == (@positions.size // 3) * 4 && !@colors.empty? ? G::Stream(Float32).new(@colors) : nil
      G::Mesh3D.new(G::Stream(Float32).new(@positions), G::Stream(UInt32).new(@indices),
        uvs: G::Stream(Float32).new(@uvs), normals: G::Stream(Float32).new(@normals), colors: colors)
    end

    # Appends another builder's triangles with one RGBA colour on every vertex.
    def append_colored(other : MeshBuilder, rgba : StaticArray(Float32, 4)) : Nil
      base = (@positions.size // 3).to_u32
      @positions.concat(other.positions)
      @normals.concat(other.normals)
      @uvs.concat(other.uvs)
      (other.positions.size // 3).times { @colors.concat(rgba) }
      other.indices.each { |i| @indices << base + i }
    end

    # The ink shell over this surface: the same positions with reversed winding
    # and normals averaged over coincident vertices, so the shell stays closed
    # across hard edges. Drawn in `Paint::INK`, the renderer pushes it out a
    # constant number of pixels and only its inside shows around the silhouette.
    def hull : G::Mesh3D
      flipped = Array(UInt32).new(@indices.size)
      @indices.each_slice(3) { |t| flipped.push(t[0], t[2], t[1]) }
      G::Mesh3D.new(G::Stream(Float32).new(@positions), G::Stream(UInt32).new(flipped),
        normals: G::Stream(Float32).new(MeshBuilder.welded(@positions, @normals)))
    end

    # Unit normals averaged over vertices that share a position (to 0.5 mm).
    def self.welded(positions : Array(Float32), normals : Array(Float32)) : Array(Float32)
      count = positions.size // 3
      key = ->(i : Int32) { {(positions[i * 3] * 2000).round.to_i, (positions[i * 3 + 1] * 2000).round.to_i, (positions[i * 3 + 2] * 2000).round.to_i} }
      sums = {} of Tuple(Int32, Int32, Int32) => V
      count.times do |i|
        k = key.call(i)
        sums[k] = (sums[k]? || V.new) + V.new(normals[i * 3], normals[i * 3 + 1], normals[i * 3 + 2])
      end
      result = Array(Float32).new(positions.size)
      count.times do |i|
        n = sums[key.call(i)].normalized
        result << n.x << n.y << n.z
      end
      result
    end

    def point(p : V, transform : Mat?) : V
      return p unless t = transform
      x, y, z, _ = t.transform(p.x, p.y, p.z)
      V.new(x, y, z)
    end

    def direction(n : V, transform : Mat?) : V
      return n unless t = transform
      x, y, z, _ = t.transform(n.x, n.y, n.z, 0_f32)
      V.new(x, y, z).normalized
    end
  end

  # Unit primitives shared by every assembly so the renderer can instance them.
  module Shapes
    # Centered unit cube.
    BOX = begin
      b = MeshBuilder.new
      b.box(JeepneyJam.v(-0.5, -0.5, -0.5), JeepneyJam.v(0.5, 0.5, 0.5))
      b
    end

    # Unit-diameter, unit-height cylinder along Y, centered.
    CYLINDER = begin
      b = MeshBuilder.new
      sides = 14
      sides.times do |i|
        a0 = i * 2 * ::Math::PI / sides
        a1 = (i + 1) * 2 * ::Math::PI / sides
        p0 = JeepneyJam.v(0.5 * ::Math.cos(a0), 0, 0.5 * ::Math.sin(a0))
        p1 = JeepneyJam.v(0.5 * ::Math.cos(a1), 0, 0.5 * ::Math.sin(a1))
        n0 = JeepneyJam.v(::Math.cos(a0), 0, ::Math.sin(a0))
        n1 = JeepneyJam.v(::Math.cos(a1), 0, ::Math.sin(a1))
        lo, hi = JeepneyJam.v(0, -0.5, 0), JeepneyJam.v(0, 0.5, 0)
        u0, u1 = i / sides.to_f32, (i + 1) / sides.to_f32
        s = b.vertex(p0 + lo, n0, u0, 1_f32)
        b.vertex(p1 + lo, n1, u1, 1_f32)
        b.vertex(p1 + hi, n1, u1, 0_f32)
        b.vertex(p0 + hi, n0, u0, 0_f32)
        b.triangle(s, s + 2, s + 1)
        b.triangle(s, s + 3, s + 2)
        top = b.vertex(hi, UP, 0.5_f32, 0.5_f32)
        t1 = b.vertex(p0 + hi, UP, 0.5_f32 + 0.5_f32 * ::Math.cos(a0).to_f32, 0.5_f32 + 0.5_f32 * ::Math.sin(a0).to_f32)
        t2 = b.vertex(p1 + hi, UP, 0.5_f32 + 0.5_f32 * ::Math.cos(a1).to_f32, 0.5_f32 + 0.5_f32 * ::Math.sin(a1).to_f32)
        b.triangle(top, t2, t1)
        down = JeepneyJam.v(0, -1, 0)
        bottom = b.vertex(lo, down, 0.5_f32, 0.5_f32)
        d1 = b.vertex(p0 + lo, down, 0_f32, 0_f32)
        d2 = b.vertex(p1 + lo, down, 1_f32, 0_f32)
        b.triangle(bottom, d1, d2)
      end
      b
    end

    # Unit-diameter sphere.
    SPHERE = begin
      b = MeshBuilder.new
      rings, sides = 8, 12
      (rings + 1).times do |r|
        phi = ::Math::PI * r / rings
        (sides + 1).times do |s|
          theta = 2 * ::Math::PI * s / sides
          n = JeepneyJam.v(::Math.sin(phi) * ::Math.cos(theta), ::Math.cos(phi), ::Math.sin(phi) * ::Math.sin(theta))
          b.vertex(n * 0.5_f32, n, s / sides.to_f32, r / rings.to_f32)
        end
      end
      rings.times do |r|
        sides.times do |s|
          a = (r * (sides + 1) + s).to_u32
          c = a + (sides + 1).to_u32
          b.triangle(a, a + 1, c)
          b.triangle(a + 1, c + 1, c)
        end
      end
      b
    end

    # Right-angle wedge: full height at -Z, sloping to zero at +Z.
    WEDGE = begin
      b = MeshBuilder.new
      p = {JeepneyJam.v(-0.5, -0.5, -0.5), JeepneyJam.v(0.5, -0.5, -0.5), JeepneyJam.v(0.5, 0.5, -0.5), JeepneyJam.v(-0.5, 0.5, -0.5),
           JeepneyJam.v(-0.5, -0.5, 0.5), JeepneyJam.v(0.5, -0.5, 0.5)}
      b.quad(p[1], p[0], p[3], p[2], JeepneyJam.v(0, 0, -1))
      b.quad(p[4], p[5], p[1], p[0], JeepneyJam.v(0, -1, 0))
      slope = JeepneyJam.v(0, 1, 1).normalized
      b.quad(p[4], p[5], p[2], p[3], slope)
      s = b.vertex(p[0], JeepneyJam.v(-1, 0, 0), 0_f32, 1_f32)
      b.vertex(p[4], JeepneyJam.v(-1, 0, 0), 1_f32, 1_f32)
      b.vertex(p[3], JeepneyJam.v(-1, 0, 0), 0_f32, 0_f32)
      b.triangle(s, s + 1, s + 2)
      s = b.vertex(p[1], JeepneyJam.v(1, 0, 0), 0_f32, 1_f32)
      b.vertex(p[2], JeepneyJam.v(1, 0, 0), 0_f32, 0_f32)
      b.vertex(p[5], JeepneyJam.v(1, 0, 0), 1_f32, 1_f32)
      b.triangle(s, s + 1, s + 2)
      b
    end

    MESHES = {
      box:      BOX.build,
      cylinder: CYLINDER.build,
      sphere:   SPHERE.build,
      wedge:    WEDGE.build,
    }

    # Ink shells over the unit shapes, drawn with the shape's own transform.
    HULLS = {
      box:      BOX.hull,
      cylinder: CYLINDER.hull,
      sphere:   SPHERE.hull,
      wedge:    WEDGE.hull,
    }

    def self.builder(shape : Symbol) : MeshBuilder
      case shape
      when :cylinder then CYLINDER
      when :sphere   then SPHERE
      when :wedge    then WEDGE
      else                BOX
      end
    end

    def self.mesh(shape : Symbol) : G::Mesh3D
      case shape
      when :cylinder then MESHES[:cylinder]
      when :sphere   then MESHES[:sphere]
      when :wedge    then MESHES[:wedge]
      else                MESHES[:box]
      end
    end

    def self.hull(shape : Symbol) : G::Mesh3D
      case shape
      when :cylinder then HULLS[:cylinder]
      when :sphere   then HULLS[:sphere]
      when :wedge    then HULLS[:wedge]
      else                HULLS[:box]
      end
    end
  end

  # Material styles understood by the toon shader.
  enum Finish
    Paint  # chipped enamel over primer and bare metal
    Metal  # bare or galvanized metal, hard highlight band
    Chrome # mirror bands
    Cloth  # fabric: grime and fading, no chips
    Skin   # no wear, warm rim
    Wood   # scuffed, weathered
    Plaster
    Glass
    Plastic
    Hair # characters only: anisotropic highlight band along the strands
    Glow # night-responsive emissive lamps, windows, neon trim and embers
  end

  # Toon materials and the shared ink line material.
  module Paint
    @@materials = {} of Tuple(Int32, Finish, Int32) => G::Material3D
    @@wear : G::Texture? = nil

    # The ink line width in pixels of an 800-row frame; frames scale it to
    # their height (`Paint.ink`) so it reads the same at any resolution. It
    # holds out to INK_DISTANCE metres, then thins with distance so far-off
    # vehicles and stalls aren't swamped by their lines.
    INK_PIXELS   = 2.2_f32
    INK_DISTANCE =  28_f32
    INK          = G::Material3D.new(tint: Color.new(0.035_f32, 0.025_f32, 0.03_f32, 1_f32), unlit: true, double_sided: false,
      casts_shadow: false, outline_pixels: INK_PIXELS, outline_distance: INK_DISTANCE)

    # Inner lines, lighter than the silhouettes: contours where one surface
    # passes over another (an arm over a body, a jaw over the neck, a stall
    # in front of a wall) and creases where a surface folds sharply (box and
    # roof edges, hems). Widths are pixels of an 800-row frame, like INK_PIXELS.
    EDGES = G::Edges3D.new(INK.tint, contour_pixels: 1.5_f32, crease_pixels: 1.1_f32, crease_angle: 50_f32,
      depth_step: 0.015_f32, distance: 60_f32)

    # JEEPNEY_EDGES=0 turns inner lines off, for profiling their cost.
    EDGES_ON = ENV["JEEPNEY_EDGES"]? != "0"

    # Sets a frame's ink: its outline scale for its height, so lines keep
    # their weight on retina displays, phones and reduced render sizes alike,
    # and its inner lines. A frame shown smaller than the screen, such as a
    # comic panel's, passes the screen's `rows` so its lines match the HUD's.
    def self.ink(frame : G::Frame3D, rows : Number = frame.target.height) : G::Frame3D
      frame.outline_scale = rows / 800_f32
      frame.edges = EDGES if EDGES_ON
      frame
    end

    # The game's own shaders, compiled from Slang in shaders/ (`garnet shaders
    # build shaders`); the cel ramps they share live in shaders/cel.slang.
    TOON   = G::Fragment3D.new(Shaders::Toon::TOON_FRAGMENT, Shaders::Toon::ToonParameters)
    ROAD   = G::Fragment3D.new(Shaders::Road::ROAD_FRAGMENT, Shaders::Road::RoadParameters)
    PERSON = G::Fragment3D.new(Shaders::Person::PERSON_FRAGMENT, Shaders::Person::PersonParameters)
    HAIR   = G::Fragment3D.new(Shaders::Hair::HAIR_FRAGMENT, Shaders::Hair::HairParameters)
    SKY    = G::Fragment3D.new(Shaders::Sky::SKY_FRAGMENT, Shaders::Sky::SkyParameters)

    # TOON parameters: wear 0..1 and finish, or per-vertex paint (rgb albedo,
    # alpha the (finish * 5 + wear level) / 64 code) when *per_vertex*.
    def self.toon_parameters(wear : Float32, finish : Finish, per_vertex : Bool = false) : G::ShaderParameters
      parameters = Shaders::Toon::ToonParameters.new
      parameters.wear = wear
      parameters.finish = finish.value
      parameters.per_vertex = per_vertex
      G::ShaderParameters.new(parameters)
    end

    # SKY parameters: night amount and sun visibility (0..1) and the clock in
    # seconds that drifts the clouds.
    def self.sky_parameters(night : Float32, sun : Float32, clock : Float32) : G::ShaderParameters
      parameters = Shaders::Sky::SkyParameters.new
      parameters.night_amount = night
      parameters.sun_visibility = sun
      parameters.clock = clock
      G::ShaderParameters.new(parameters)
    end

    SAMPLER = G::Sampler3D.new(wrap_u: :repeat, wrap_v: :repeat)

    # A procedural wear atlas: R chips, G rust blooms, B grime, A scratches.
    def self.wear_texture : G::Texture
      @@wear ||= begin
        size = 256
        pixels = Bytes.new(size * size * 4)
        noise = Noise.new(7)
        size.times do |y|
          size.times do |x|
            u, w = x / size.to_f, y / size.to_f
            edge = {u, 1 - u, w, 1 - w}.min
            chips = noise.fbm(u * 9, w * 9, 4) + (0.16 - edge).clamp(0.0, 0.16) * 3.2
            rust = noise.fbm(u * 5 + 17, w * 5 + 3, 3) * (0.6 + 0.8 * w)
            grime = (w ** 3) * 0.8 + noise.fbm(u * 3 + 40, w * 14, 2) * 0.35
            scratch = noise.fbm(u * 40 + 3, w * 2.5, 2)
            i = (y * size + x) * 4
            pixels[i] = (chips.clamp(0.0, 1.0) * 255).to_u8
            pixels[i + 1] = (rust.clamp(0.0, 1.0) * 255).to_u8
            pixels[i + 2] = (grime.clamp(0.0, 1.0) * 255).to_u8
            pixels[i + 3] = (scratch.clamp(0.0, 1.0) * 255).to_u8
          end
        end
        G::Texture.new(G::Image.new(size, size, pixels, color_space: G::ColorSpace::Linear))
      end
    end

    # Cached so equal paints share a material and the renderer can instance them.
    # Wear is quantized to five levels: 0 pristine .. 4 battered.
    @@codes = {} of G::Material3D => StaticArray(Float32, 4)

    # One toon material for meshes that carry colour, finish and wear per
    # vertex: rgb is the linear albedo, alpha encodes (finish * 5 + wear) / 64.
    UNIFIED = G::Material3D.new(texture: wear_texture, sampler: SAMPLER, program: TOON,
      parameters: toon_parameters(0_f32, Finish::Paint, per_vertex: true), double_sided: false)

    # The per-vertex encoding of a toon material, or nil for other materials.
    def self.code(material : G::Material3D) : StaticArray(Float32, 4)?
      @@codes[material]?
    end

    def self.toon(hex : Int32, finish : Finish = Finish::Paint, wear : Int32 = 2) : G::Material3D
      level = wear.clamp(0, 4)
      @@materials[{hex, finish, level}] ||= begin
        c = JeepneyJam.rgb(hex)
        code = StaticArray[c.red, c.green, c.blue, (finish.value * 5 + level + 0.5_f32) / 64_f32]
        material = G::Material3D.new(tint: JeepneyJam.rgb(hex), texture: wear_texture, sampler: SAMPLER, program: TOON,
          parameters: toon_parameters(level / 4_f32, finish), double_sided: false)
        @@codes[material] = code
        material
      end
    end

    # Strength of the atlas height relief on people (1 = the authored millimetres).
    PERSON_BUMP = (ENV["JEEPNEY_PERSON_BUMP"]?.try(&.to_f32?) || 1.5_f32)
    # Trilinear with anisotropy over the mipmapped detail atlases (a texture
    # without mip levels, such as NEUTRAL_DETAIL, samples its only level).
    PERSON_SAMPLER = G::Sampler3D.trilinear(anisotropy: 8)
    @@people = {} of String => G::Material3D

    # A neutral detail atlas texel: flat, open, no redness, no ink.
    NEUTRAL_DETAIL = G::Texture.new(G::Image.new(1, 1, Bytes[128, 255, 0, 0], color_space: G::ColorSpace::Linear))

    # The character material for one model's detail atlas (linear RGBA: height,
    # occlusion, redness, ink); colours come per vertex as with UNIFIED. One per
    # model, so everyone drawn from that model shares it and batches.
    def self.person(model : String, atlas : G::Texture?) : G::Material3D
      @@people[model] ||= begin
        texture = atlas || NEUTRAL_DETAIL
        parameters = Shaders::Person::PersonParameters.new
        parameters.bump_scale = PERSON_BUMP
        parameters.atlas_width = texture.width.to_f32
        G::Material3D.new(texture: texture, sampler: PERSON_SAMPLER, program: PERSON,
          parameters: G::ShaderParameters.new(parameters), double_sided: false)
      end
    end

    @@hair_cards : G::Material3D? = nil

    # The one material for every person's hair cards: alpha-tested strand strips
    # over the shared strand texture (linear RGBA: root-to-tip, brightness,
    # random, coverage). The shadow pass is the engine's own alpha test on
    # texture alpha * vertex alpha, and vertex alpha carries the hair's toon code,
    # so its cutoff is scaled to cut at coverage 0.5 there too.
    def self.hair_cards(strands : G::Texture?) : G::Material3D
      @@hair_cards ||= begin
        texture = strands || placeholder_strands
        code_alpha = (Finish::Hair.value * 5 + 0.5_f32) / 64_f32
        parameters = Shaders::Hair::HairParameters.new
        parameters.strand_height = texture.height.to_f32
        G::Material3D.new(texture: texture, sampler: HAIR_SAMPLER, program: HAIR, alpha: G::Alpha3D::Cutout,
          cutoff: 0.5_f32 * code_alpha, parameters: G::ShaderParameters.new(parameters),
          double_sided: true)
      end
    end

    HAIR_SAMPLER = G::Sampler3D.trilinear(:clamp, :clamp, anisotropy: 8)

    # Stand-in strands for when `hair_strands.png` is missing: four variants of
    # tapered strands across u, root at the top.
    def self.placeholder_strands : G::Texture
      width, height = 128, 256
      pixels = Bytes.new(width * height * 4)
      noise = Noise.new(31)
      height.times do |y|
        v = y / (height - 1).to_f
        width.times do |x|
          strand = x // 2
          random = noise.hash(strand, 3)
          length = 0.6 + 0.4 * noise.hash(strand, 5)
          edge = ((x % (width // 4)) / (width // 4 - 1).to_f - 0.5).abs * 2
          covered = v < length && edge < 1.0 - 0.6 * v && (x % 2 == 0 || random > 0.4)
          i = (y * width + x) * 4
          pixels[i] = (v / length).clamp(0.0, 1.0).*(255).to_u8
          pixels[i + 1] = (noise.hash(strand, 7) * 255).to_u8
          pixels[i + 2] = (random * 255).to_u8
          pixels[i + 3] = covered ? 255_u8 : 0_u8
        end
      end
      G::Texture.new(G::Image.new(width, height, pixels, color_space: G::ColorSpace::Linear), mipmaps: true)
    end

    @@roads = {} of Tuple(Int32, Int32, Int32) => G::Material3D

    def self.road(location : Location = Location::Barangay) : G::Material3D
      style = location.road_style
      hw_cm = (location.road_width * 50).round.to_i
      tint = location.road_tint
      @@roads[{style, hw_cm, tint}] ||= road_material(style, (location.road_width / 2.0).to_f32, tint)
    end

    private def self.road_material(style : Int32, half_width : Float32, tint : Int32) : G::Material3D
      parameters = Shaders::Road::RoadParameters.new
      parameters.style = style
      parameters.half_width = half_width
      G::Material3D.new(
        tint: JeepneyJam.rgb(tint),
        texture: wear_texture,
        sampler: SAMPLER,
        program: ROAD,
        parameters: G::ShaderParameters.new(parameters),
        double_sided: false,
      )
    end
  end

  # Small deterministic value noise for textures and procedural variation.
  class Noise
    def initialize(@seed : Int32)
    end

    def hash(x : Int32, y : Int32) : Float64
      h = (x &* 374761393) &+ (y &* 668265263) &+ (@seed &* 982451653)
      h = (h ^ (h >> 13)) &* 1274126177
      ((h ^ (h >> 16)) & 0xffff) / 65535.0
    end

    def value(x : Float64, y : Float64) : Float64
      xi, yi = x.floor.to_i, y.floor.to_i
      fx, fy = x - xi, y - yi
      sx, sy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
      a = hash(xi, yi) + (hash(xi + 1, yi) - hash(xi, yi)) * sx
      b = hash(xi, yi + 1) + (hash(xi + 1, yi + 1) - hash(xi, yi + 1)) * sx
      a + (b - a) * sy
    end

    def fbm(x : Float64, y : Float64, octaves : Int32) : Float64
      total, amplitude, scale, norm = 0.0, 0.5, 1.0, 0.0
      octaves.times do
        total += value(x * scale, y * scale) * amplitude
        norm += amplitude
        amplitude *= 0.5
        scale *= 2.0
      end
      total / norm
    end
  end

  # A random source the game seeds explicitly, so runs reproduce.
  class Dice
    def initialize(seed : Int)
      @random = Random::PCG32.new(seed.to_u64!)
    end

    def float : Float64
      @random.next_float
    end

    def range(a : Number, b : Number) : Float32
      (a + (b - a) * @random.next_float).to_f32
    end

    def int(n : Int32) : Int32
      @random.rand(n)
    end

    def chance?(p : Number) : Bool
      @random.next_float < p
    end

    def pick(items : Indexable(T)) : T forall T
      items[@random.rand(items.size)]
    end

    def sign : Float32
      @random.next_bool ? 1_f32 : -1_f32
    end
  end
end

require "./location"
