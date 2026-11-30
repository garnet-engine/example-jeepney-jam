module JeepneyJam
  # Sun glare that respects whatever stands in front of the sun, the way a
  # lens or an eye sees it. Glare is light scattered out of the bright
  # pixels that are actually visible (bloom: the image convolved with a
  # point-spread function), so a sun half behind a roof throws half the
  # glow, lopsided toward its open side, and that glow spills a little back
  # over the roof's edge; nothing glows from the part that's hidden. The
  # spread function is sharply peaked, so the orb itself blows out to white
  # with a hot halo that falls off fast into a faint wide haze. The shafts
  # are the same visible light smeared outward from the sun, a screen-space
  # radial blur of the occlusion pass (GPU Gems 3 ch. 13, "Volumetric Light
  # Scattering as a Post-Process"), so roof edges, wires and poles cut dark
  # gaps into them. Light adds: it's all blended additively.
  module Glare
    # The spread function: (blur sigma at 1280x800, intensity), tight and
    # bright to wide and faint.
    BLOOM = [{2_f32, 4_f32}, {6_f32, 3_f32}, {16_f32, 2.2_f32}, {45_f32, 1.2_f32}, {110_f32, 0.5_f32}]
    # Copies stacked for the radial blur, how far out the last one reaches,
    # and the light each adds.
    SHAFT_STEPS  = 32
    SHAFT_REACH  = 3.0
    SHAFT_WEIGHT = 0.3

    # Draws the glare onto a transparent `w` x `h` target, meant to be
    # small (a quarter of the screen) and then added over the frame: the
    # wide blurs are cheap at that size. `mask` is Stage#sun_mask rendered,
    # covering the square (left, top, side) of this target; (sx, sy) is the
    # sun's centre and `s` the target's scale against 1280x800.
    #
    # `beams` is `Glare.beams(renderer, s)`, the sunbeams' fan.
    def self.draw(canvas, mask : G::Texture, left : Float32, top : Float32, side : Float32, w : Int32, h : Int32,
                  s : Float32, time : Float64, strength : Float32 = 1_f32, beams : G::Texture? = nil) : Nil
      return if strength <= 0.01
      region = G::TextureRegion.new(mask)
      sx, sy = left + side / 2, top + side / 2
      canvas.save do
        # Inside the group things stack normally, so the faint wide light
        # goes down first and the hot core last, on top.
        if fan = beams
          # The fan, turning very slowly.
          canvas.save do
            canvas.translate(sx, sy)
            canvas.rotate((time * 0.03).to_f32)
            reach = beam_reach(s)
            canvas.translate(-reach, -reach)
            canvas.scale(reach * 2, reach * 2)
            canvas.draw_mesh(G::Drawing::QUAD, G::Material.new(G::TextureRegion.new(fan), tint: Color.new(strength, strength, strength, strength)))
          end
        end
        canvas.effects(chain(3 * s)) do
          SHAFT_STEPS.times do |i|
            k = i / (SHAFT_STEPS - 1).to_f32
            grow = 1 + k * (SHAFT_REACH - 1)
            canvas.save do
              canvas.translate(sx, sy)
              canvas.scale(grow, grow)
              canvas.translate(-sx, -sy)
              quad(canvas, region, left, top, side, (SHAFT_WEIGHT * (1 - k) ** 2 * strength).to_f32)
            end
          end
        end
        BLOOM.reverse_each do |(sigma, intensity)|
          canvas.effects(chain(sigma * s)) { quad(canvas, region, left, top, side, intensity * strength) }
        end
      end
    end

    # Sunbeams: broad shafts fanning out from the sun across the frame and
    # down over the buildings in front, each fading along its length.
    # Softened, so they read as light rather than shapes. They never change
    # but for turning very slowly, and a blur doesn't care which way they
    # point, so the softened fan is drawn into a texture once per scale and
    # laid down turned (instead of re-filling and re-blurring 196 shapes a
    # frame).
    BEAMS = 14
    BEAM_TEXTURE = 512
    @@beams : Tuple(Float32, G::Texture)? = nil

    # How far the fan reaches from the sun, softening and all, in pixels of
    # a target at scale `s`.
    private def self.beam_reach(s : Float32) : Float32
      (16.0 * 60 * s + 30 * s).to_f32
    end

    def self.beams(renderer, s : Float32) : G::Texture
      if (cached = @@beams) && cached[0] == s
        return cached[1]
      end
      n = BEAM_TEXTURE
      k = n / (beam_reach(s) * 2)
      drawing = G::Drawing.record do |canvas|
        canvas.save do
          canvas.translate(n / 2_f32, n / 2_f32)
          canvas.scale(k, k)
          fan(canvas, s, 10 * s * k)
        end
      end
      texture = renderer.render(drawing, G::RenderTarget.new(n, n), samples: 1)
      @@beams = {s, texture}
      texture
    end

    # The fan round (0, 0) at scale `s`, softened by `blur` output pixels.
    private def self.fan(canvas, s : Float32, blur : Float32) : Nil
      bands = 14
      canvas.effects(chain(blur)) do
        canvas.save do
          canvas.scale(60 * s, 60 * s)
          BEAMS.times do |i|
            a = i * 2 * ::Math::PI / BEAMS + (i.odd? ? 0.11 : 0.0)
            width = i.odd? ? 0.05 : 0.09
            reach = i.odd? ? 9.0 : 16.0
            bands.times do |b|
              r0 = 1.1 + (reach - 1.1) * b / bands
              r1 = 1.1 + (reach - 1.1) * (b + 1) / bands
              path = PathCache.get("beam-#{i}-#{b}") do
                VP::Path.build do |p|
                  p.move_to(::Math.cos(a - width) * r0, ::Math.sin(a - width) * r0)
                  p.line_to(::Math.cos(a - width * 0.55) * r1, ::Math.sin(a - width * 0.55) * r1)
                  p.line_to(::Math.cos(a + width * 0.55) * r1, ::Math.sin(a + width * 0.55) * r1)
                  p.line_to(::Math.cos(a + width) * r0, ::Math.sin(a + width) * r0)
                  p.close
                end
              end
              k = (0.62 * (1 - (b + 0.5) / bands.to_f) ** 1.2 * (i.odd? ? 0.7 : 1.0)).to_f32
              canvas.fill(path, paint: Color.new(k, 0.93_f32 * k, 0.7_f32 * k, k))
            end
          end
        end
      end
    end

    # A Gaussian of `sigma` output pixels (stacked past the effect's limit).
    private def self.chain(sigma : Float32) : G::EffectChain
      blurs = [] of G::ImageEffect
      left = sigma * sigma
      while left > 0.01
        step = {::Math.sqrt(left).to_f32, 30_f32}.min
        blurs << G::GaussianBlur.new(step)
        left -= step * step
      end
      G::EffectChain.new(blurs)
    end

    # The occlusion pass is opaque: its black (the roofs, the sky) becomes
    # transparent, so only the sun's light is laid down.
    CLEAR_BLACK = G::ColorMatrix.new([
      1_f32, 0_f32, 0_f32, 0_f32, 0_f32,
      0_f32, 1_f32, 0_f32, 0_f32, 0_f32,
      0_f32, 0_f32, 1_f32, 0_f32, 0_f32,
      1_f32, 0_f32, 0_f32, 0_f32, 0_f32,
    ])

    # The mask as warm light at `intensity`: past 1 it's drawn several
    # times over (light adds), which also whitens it, as a hot core does.
    private def self.quad(canvas, region : G::TextureRegion, left : Float32, top : Float32, side : Float32, intensity : Float32) : Nil
      return if intensity <= 0.001
      layers = intensity.ceil.to_i
      a = intensity / layers
      layers.times do |i|
        # The first layer is the warm colour; the rest push toward white.
        g, b = i == 0 ? {0.9_f32, 0.66_f32} : {1_f32, 0.95_f32}
        canvas.save do
          canvas.translate(left, top)
          canvas.scale(side, side)
          canvas.draw_mesh(G::Drawing::QUAD, G::Material.new(region, tint: Color.new(a, g * a, b * a, a), effect: CLEAR_BLACK))
        end
      end
    end
  end
end
