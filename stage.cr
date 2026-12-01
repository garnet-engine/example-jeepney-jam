module JeepneyJam
  # Scene root, lighting, sun shadow and the chase camera.
  class Stage
    SKY = JeepneyJam.rgb(0xbfe4f2)
    SUN = JeepneyJam.v(-0.45, 0.82, 0.36).normalized

    # Lighting for each set: the street during a run, the title's golden hour
    # and the finish's merciless noon.
    enum Mood
      Street
      Golden
      Noon
    end

    getter world : Garnet::World
    getter sky : Color = SKY
    getter root : Garnet::Entity
    getter camera : Garnet::Entity
    @shadow : Garnet::Entity
    # The sky dome, kept centred on the eye, and the colour at its zenith.
    @dome : Garnet::Entity
    @zenith : Color = JeepneyJam.rgb(0x3f8fd8)
    # Seconds of drift for the clouds.
    @clock = 0.0
    # Where the camera is and what it looks at, as last set.
    getter eye = V.new
    getter look_at = V.new
    getter night_amount = 0_f32
    getter night_glow = 0_f32
    getter sun_vis = 1_f32
    getter hour = 11.2
    @fov = 1.08_f32
    @shake = 0_f32
    @shake_phase = 0_f32
    property kick = V.new

    # One mood's light: sun direction, colour and power, ambient, fill,
    # horizon (fog) colour, haze, shadow strength, zenith colour, and how
    # much sunlight the haze scatters toward the eye (it glows round the
    # sun: see G::Fog3D).
    record Lighting, sun : V, sun_color : Color, sun_power : Float32, ambient : Color, fill_power : Float32,
      sky : Color, haze : Float32, strength : Float32, zenith : Color, scatter : Float32

    def self.lighting(mood : Mood) : Lighting
      case mood
      in .street? then Lighting.new(SUN, JeepneyJam.rgb(0xfff1d6), 0.95_f32, JeepneyJam.rgb(0x8a8590), 0.18_f32, SKY, 0.0075_f32, 0.62_f32, JeepneyJam.rgb(0x3f8fd8), 0.012_f32)
      in .golden? then Lighting.new(JeepneyJam.v(-0.7, 0.32, 0.55).normalized, JeepneyJam.rgb(0xffb46a), 1.15_f32, JeepneyJam.rgb(0x7a6a8a), 0.22_f32, JeepneyJam.rgb(0xf6c79a), 0.011_f32, 0.7_f32, JeepneyJam.rgb(0x6a6fbf), 0.03_f32)
      in .noon?   then Lighting.new(JeepneyJam.v(-0.18, 0.95, 0.25).normalized, JeepneyJam.rgb(0xfff8e0), 1.45_f32, JeepneyJam.rgb(0xa8987a), 0.12_f32, JeepneyJam.rgb(0xf3ecd2), 0.009_f32, 0.85_f32, JeepneyJam.rgb(0x58ace6), 0.05_f32)
      end
    end

    # How tightly the haze's scattered light gathers round the sun.
    HAZE_ANISOTROPY = 0.75_f32

    @strength = -1_f32

    def initialize(@world, mood : Mood = Mood::Street)
      @world.require_plugin(Garnet::Scene::Plugin)
      @root = @world.create
      @root << S::GroupedDraws3D.new
      @camera = @world.create(@root)
      @shadow = @world.create(@root)
      @dome = @world.create(@root)
      @camera << S::Camera3D.perspective(@fov, 0.3_f32, 320_f32)
      @shadow << S::Camera3D.orthographic(64_f32, 1_f32, 220_f32)
      light(mood, mood, 0.0)
    end

    # Lights the set part way (`k` from 0 to 1) from one mood to another:
    # the street's light turns to the finish's noon glare on the way home.
    def light(from : Mood, to : Mood, k : Float64) : Nil
      @lit = {from, to, k}
      @time_lit = nil
      @night_amount = 0_f32
      @night_glow = 0_f32
      @sun_vis = 1_f32
      a, b = Stage.lighting(from), Stage.lighting(to)
      t = k.clamp(0.0, 1.0).to_f32
      mix = ->(x : Color, y : Color) { Color.new(x.red + (y.red - x.red) * t, x.green + (y.green - x.green) * t, x.blue + (y.blue - x.blue) * t, 1_f32) }
      @sun = (a.sun + (b.sun - a.sun) * t).normalized
      @sky = mix.call(a.sky, b.sky)
      @zenith = mix.call(a.zenith, b.zenith)
      strength = a.strength + (b.strength - a.strength) * t
      # Re-creating the shadow view is costly: only for visible changes.
      if (strength - @strength).abs > 0.04 || (t >= 1 && strength != @strength) || @strength < 0
        @strength = strength
        @root << S::ShadowView3D.new(@shadow, G::RenderTarget.new(2048, 2048), bias: 0.0016_f32, strength: strength)
      end
      sun = G::Light3D.directional(@sun, mix.call(a.sun_color, b.sun_color), a.sun_power + (b.sun_power - a.sun_power) * t)
      fill = G::Light3D.directional(JeepneyJam.v(0.5, 0.3, -0.6).normalized, JeepneyJam.rgb(0x9fc8ff), a.fill_power + (b.fill_power - a.fill_power) * t)
      # The haze scatters the sun's light from wherever the sun is seen: the
      # placed disc when there is one (the light itself may shine from
      # elsewhere, to keep faces lit), else the light's own direction.
      fog = G::Fog3D.new(@sky, a.haze + (b.haze - a.haze) * t, scatter: a.scatter + (b.scatter - a.scatter) * t,
        anisotropy: HAZE_ANISOTROPY, toward: @sun_disc)
      @root << S::Environment3D.new(G::Environment3D.new(mix.call(a.ambient, b.ambient), [sun, fill], fog, wind_strength: 0_f32))
    end

    @time_lit : Tuple(Float64, Float64)? = nil

    # Continuous 24-hour time-of-day lighting, optionally blended toward the
    # finish yard's bright noon (`noon_blend` 0..1) while keeping sunset/night
    # atmosphere intact when chosen.
    def apply_time_lighting(hour : Float64, noon_blend : Float64 = 0.0) : Nil
      @hour = hour
      @time_lit = {hour, noon_blend}
      @lit = nil
      s = TimeOfDay.sample(hour)
      noon = Stage.lighting(Mood::Noon)
      # Only blend strongly to hot noon when it's already daytime; twilight/night
      # stays atmospheric on the finish screen!
      nb = (noon_blend.clamp(0.0, 1.0) * (1.0 - s.night * 0.82)).to_f32
      mix = ->(x : Color, y : Color) { Color.new(x.red + (y.red - x.red) * nb, x.green + (y.green - x.green) * nb, x.blue + (y.blue - x.blue) * nb, 1_f32) }
      @sun = (s.light_dir + (noon.sun - s.light_dir) * nb).normalized
      @sky = mix.call(s.sky, noon.sky)
      @zenith = mix.call(s.zenith, noon.zenith)
      @night_amount = s.night * (1_f32 - nb)
      @night_glow = s.glow * (1_f32 - nb * 0.7_f32)
      @sun_vis = (1_f32 - @night_amount * 1.15_f32).clamp(0_f32, 1_f32)
      strength = s.strength + (noon.strength - s.strength) * nb
      if (strength - @strength).abs > 0.04 || @strength < 0
        @strength = strength
        @root << S::ShadowView3D.new(@shadow, G::RenderTarget.new(2048, 2048), bias: 0.0016_f32, strength: strength)
      end
      sun_col = mix.call(s.sun_color, noon.sun_color)
      sun_pow = s.sun_power + (noon.sun_power - s.sun_power) * nb
      amb_col = mix.call(s.ambient, noon.ambient)
      fill_pow = s.fill_power + (noon.fill_power - s.fill_power) * nb
      haze = s.haze + (noon.haze - s.haze) * nb
      scatter = s.scatter + (noon.scatter - s.scatter) * nb
      sun = G::Light3D.directional(@sun, sun_col, sun_pow)
      fill = G::Light3D.directional(JeepneyJam.v(0.5, 0.3, -0.6).normalized, s.fill_color, fill_pow)
      fog = G::Fog3D.new(@sky, haze, scatter: scatter, anisotropy: HAZE_ANISOTROPY, toward: @sun_disc)
      @root << S::Environment3D.new(G::Environment3D.new(amb_col, [sun, fill], fog, wind_strength: @night_glow))
    end

    # The dome sits inside the far plane so it never clips; past it the fog
    # has already washed everything to the horizon colour.
    DOME_RADIUS = 300_f32
    DOME        = begin
      b = MeshBuilder.new
      rings, segments = 14, 32
      (rings + 1).times do |r|
        # From a little below the horizon up to the zenith.
        lat = -0.25 + (::Math::PI / 2 + 0.25) * r / rings
        (segments + 1).times do |k|
          lon = 2 * ::Math::PI * k / segments
          n = JeepneyJam.v(::Math.cos(lat) * ::Math.sin(lon), ::Math.sin(lat), ::Math.cos(lat) * ::Math.cos(lon))
          b.vertex(n * DOME_RADIUS, n * -1_f32, (k / segments).to_f32, (r / rings).to_f32)
        end
      end
      rings.times do |r|
        segments.times do |k|
          i = (r * (segments + 1) + k).to_u32
          j = i + segments + 1
          b.triangle(i, i + 1, j + 1)
          b.triangle(i, j + 1, j)
        end
      end
      b.build
    end

    # The sun's disc, when it's in shot (the finish's noon): the world
    # direction it hangs in. It stands just beyond the farthest buildings, so
    # they hide whatever of it is behind them.
    getter sun_disc : V? = nil
    @lit : Tuple(Mood, Mood, Float64)? = nil

    # Places (or takes away) the sun in the sky; the haze's scattered light
    # follows it.
    def sun_disc=(direction : V?) : V?
      @sun_disc = direction
      if tl = @time_lit
        apply_time_lighting(tl[0], tl[1])
      else
        @lit.try { |(from, to, k)| light(from, to, k) }
      end
      direction
    end

    SUN_DISTANCE =  48_f32
    SUN_RADIUS   = 3.0_f32
    DISC         = begin
      b = MeshBuilder.new
      n = JeepneyJam.v(0, 0, 1)
      b.vertex(V.new, n, 0.5_f32, 0.5_f32)
      40.times do |i|
        a = i * 2 * ::Math::PI / 40
        b.vertex(JeepneyJam.v(::Math.cos(a), ::Math.sin(a), 0), n, 0.5_f32, 0.5_f32)
      end
      40.times { |i| b.triangle(0_u32, (i + 1).to_u32, ((i + 1) % 40 + 1).to_u32) }
      b.build
    end
    SUN_CORE  = G::Material3D.new(tint: JeepneyJam.rgb(0xfffbe8), unlit: true, casts_shadow: false, double_sided: true)
    SUN_RIM   = G::Material3D.new(tint: JeepneyJam.rgb(0xfff0b0), unlit: true, casts_shadow: false, double_sided: true)
    MASK_DARK = G::Material3D.new(tint: Color.new(0_f32, 0_f32, 0_f32, 1_f32), unlit: true, casts_shadow: false, double_sided: true)
    MASK_LIT  = G::Material3D.new(tint: Color.new(1_f32, 1_f32, 1_f32, 1_f32), unlit: true, casts_shadow: false, double_sided: true)

    # The sun's occlusion pass for the glare (see Glare): just a small
    # window around the sun, `size` pixels square, through a camera cropped
    # to it, so only what stands near it is drawn. Everything is black but
    # the sun's disc, white where it shows past the roofs. Returns the
    # frame and the window on a `width` x `height` screen (left, top, side).
    def sun_mask(frame : G::Frame3D, width : Int32, height : Int32, size = 64) : Tuple(G::Frame3D, Float32, Float32, Float32)?
      return nil if @sun_vis <= 0.25_f32
      d = @sun_disc || return
      at = @shown_eye + d * SUN_DISTANCE
      sx, sy, seen = project(at, width, height)
      return unless seen
      radius = (SUN_RADIUS / SUN_DISTANCE) / ::Math.tan(@shown_fov / 2) * height / 2
      half = (radius * 1.5).to_f32
      return if sx + half < 0 || sx - half > width || sy + half < 0 || sy - half > height
      # Crop the frame's clip space to the window.
      rx, ry = half / (width / 2_f32), half / (height / 2_f32)
      cx, cy = sx / (width / 2_f32) - 1, 1 - sy / (height / 2_f32)
      crop = Mat.new(StaticArray[1 / rx, 0_f32, 0_f32, 0_f32, 0_f32, 1 / ry, 0_f32, 0_f32,
        0_f32, 0_f32, 1_f32, 0_f32, -cx / rx, -cy / ry, 0_f32, 1_f32])
      view = crop * frame.view_projection
      draws = [] of G::Draw3D
      frame.each do |draw|
        m = draw.material
        next if m.alpha.blend? || m.program == Paint::SKY || m == SUN_CORE || m == SUN_RIM
        next unless draw.intersects_clip?(view)
        draws << G::Draw3D.new(draw.mesh, draw.transform, material: MASK_DARK, skin: draw.skin)
      end
      turn = Parts.align(JeepneyJam.v(0, 0, 1), d * -1_f32).matrix
      r = SUN_RADIUS * 1.08_f32
      draws << G::Draw3D.new(DISC, Mat.identity.translate(at.x, at.y, at.z) * turn * Mat.identity.scale(r, r, 1_f32), material: MASK_LIT)
      mask = G::Frame3D.new(draws, view, G::RenderTarget.new(size, size), Color.new(0_f32, 0_f32, 0_f32, 1_f32))
      {mask, sx - half, sy - half, half * 2}
    end

    # Where the sun's disc is, if it's in shot.
    def sun_point(eye : V = @shown_eye) : V?
      @sun_disc.try { |d| eye + d * SUN_DISTANCE }
    end

    # Re-centres the dome on the eye and advances the cloud drift.
    private def place_dome(eye : V, dt : Float64) : Nil
      @clock = (@clock + dt) % 2000.0
      material = G::Material3D.new(tint: @zenith, texture: Paint.wear_texture, sampler: Paint::SAMPLER, program: Paint::SKY,
        parameters: Paint.sky_parameters(@night_amount, @sun_vis, @clock.to_f32), double_sided: true, casts_shadow: false)
      draws = [G::Draw3D.new(DOME, Mat.identity.translate(eye.x, eye.y, eye.z), material: material)]
      if (d = @sun_disc) && @sun_vis > 0.25_f32
        at = eye + d * SUN_DISTANCE
        turn = Parts.align(JeepneyJam.v(0, 0, 1), d * -1_f32).matrix
        disc = ->(radius : Float32, back : Float32) { Mat.identity.translate(at.x - d.x * back, at.y - d.y * back, at.z - d.z * back) * turn * Mat.identity.scale(radius, radius, 1_f32) }
        # Its rim and core; the glow comes from what's left in view (sun_mask).
        draws << G::Draw3D.new(DISC, disc.call(SUN_RADIUS * 1.08_f32, 0_f32), material: SUN_RIM)
        draws << G::Draw3D.new(DISC, disc.call(SUN_RADIUS, -0.05_f32), material: SUN_CORE)
      end
      @dome << S::Drawables3D.new(draws)
    end

    # Direction toward the sun.
    getter sun : V = SUN

    def shake(amount : Float32) : Nil
      @shake = {@shake + amount, 1.2_f32}.min
    end

    EYE_BACK  = 8.2_f32
    EYE_UP    = 6.0_f32
    AIM_UP    = 3.4_f32
    AIM_AHEAD =  12_f32

    # Chase camera: raised behind the jeepney, looking ahead down the street.
    def follow(drive : Drive, road : Road, dt : Float64, snap = false) : Nil
      heading = drive.travel + drive.slip * 0.35
      back = JeepneyJam.v(::Math.sin(heading), 0, ::Math.cos(heading))
      center = drive.center
      ahead = road.forward(drive.s + 14)
      eye = center - back * EYE_BACK + JeepneyJam.v(0, EYE_UP, 0)
      # Keep the camera inside the street so it never ends up in a building.
      es, elat = road.project(eye.x.to_f64, eye.z.to_f64, drive.s - 8)
      limit = road.half_width(es) + 1.2
      eye = eye - road.left(es) * (elat - elat.clamp(-limit, limit)).to_f32 if elat.abs > limit
      # The screen centre sits just above the roof: aim along the ray from the
      # eye over the roof, carried on ahead and turned toward the coming bend.
      drop = (EYE_UP - AIM_UP) / EYE_BACK
      look = center + (back * 0.55_f32 + ahead * 0.45_f32) * AIM_AHEAD + JeepneyJam.v(0, AIM_UP - drop * AIM_AHEAD, 0)
      rate = snap ? 1_f32 : (1 - ::Math.exp(-dt * 7)).to_f32
      @eye = snap ? eye : @eye + (eye - @eye) * rate
      es2, elat2 = road.project(@eye.x.to_f64, @eye.z.to_f64, drive.s - 8)
      limit2 = road.half_width(es2) + 1.4
      @eye = @eye - road.left(es2) * (elat2 - elat2.clamp(-limit2, limit2)).to_f32 if elat2.abs > limit2
      @look_at = snap ? look : @look_at + (look - @look_at) * (1 - ::Math.exp(-dt * 9)).to_f32
      @shake = {@shake - dt.to_f32 * 2.4_f32, 0_f32}.max
      @shake_phase += dt.to_f32 * 47_f32
      @wobble = JeepneyJam.v(::Math.sin(@shake_phase * 1.3), ::Math.sin(@shake_phase * 1.7 + 1), ::Math.sin(@shake_phase * 0.9 + 2)) * (@shake * 0.35_f32)
      straight = (1 - (drive.slip.abs / 0.7).clamp(0, 1)) * (drive.speed / Drive::TOP_SPEED)
      wanted_fov = 1.08_f32 + 0.14_f32 * straight.to_f32
      @fov += (wanted_fov - @fov) * (1 - ::Math.exp(-dt * 2)).to_f32
      @focus = center + back * 18_f32
      place_camera(dt)
      @kick = @kick * (1 - (1 - ::Math.exp(-dt * 10)).to_f32)
    end

    @wobble = V.new
    @focus = V.new
    # A directed shot (eye, target, fov) and how much of it shows over the
    # chase camera, for cutscenes that tween in and out of play.
    @direction : Tuple(V, V, Float32)? = nil
    @weight = 0_f32
    @shown_fov = 1.08_f32
    getter shown_eye = V.new
    getter shown_target = V.new

    # Blends a directed shot over the chase camera: weight 1 shows only the
    # shot, 0 only the chase camera.
    def direct(eye : V, target : V, fov : Float32, weight : Float64) : Nil
      @direction = {eye, target, fov}
      @weight = weight.clamp(0.0, 1.0).to_f32
      place_camera(0.0)
    end

    def release_direction : Nil
      @direction = nil
      @weight = 0_f32
    end

    private def place_camera(dt : Float64) : Nil
      eye, target, fov, focus = @eye + @wobble + @kick, @look_at + @wobble * 0.5_f32, @fov, @focus
      if (d = @direction) && @weight > 0
        k = @weight
        eye = eye + (d[0] - eye) * k
        target = target + (d[1] - target) * k
        fov = fov + (d[2] - fov) * k
        focus = focus + (d[1] - focus) * k
      end
      @shown_fov = fov
      @shown_eye, @shown_target = eye, target
      @camera << S::Camera3D.perspective(fov, 0.3_f32, 320_f32)
      @camera << S::Transform3D.new(Mat.look_at(eye, target).inverse_affine_3d?.not_nil!)
      place_dome(eye, dt)
      light = Mat.look_at(focus + @sun * 90_f32, focus)
      @shadow << S::Transform3D.new(light.inverse_affine_3d?.not_nil!)
    end

    # Points the camera from `eye` at `target`, for captures and cutscenes.
    def look(eye : V, target : V, fov : Float32 = 0.9_f32) : Nil
      @fov = @shown_fov = fov
      @eye, @look_at = eye, target
      @shown_eye, @shown_target = eye, target
      @camera << S::Camera3D.perspective(@fov, 0.3_f32, 320_f32)
      @camera << S::Transform3D.new(Mat.look_at(eye, target).inverse_affine_3d?.not_nil!)
      place_dome(eye, 1 / 60.0)
      light = Mat.look_at(target + @sun * 90_f32, target)
      @shadow << S::Transform3D.new(light.inverse_affine_3d?.not_nil!)
    end

    def frame(width : Int32, height : Int32) : G::Frame3D
      Paint.ink(scene.extract_3d(@root, @camera, G::RenderTarget.new(width, height), clear: @sky))
    end

    # Extracts another perspective of the same world from `camera` (such as
    # an interior camera mounted inside the driving jeepney), inked as if
    # `rows` tall. Skips the 2048x2048 directional shadow pass by default.
    def frame_from(camera : Garnet::Entity, width : Int32, height : Int32, rows : Float32 = height.to_f32, *,
                   shadows = false) : G::Frame3D
      saved = shadows ? nil : @root[S::ShadowView3D]?
      @root.delete(S::ShadowView3D) if saved
      begin
        Paint.ink(scene.extract_3d(@root, camera, G::RenderTarget.new(width, height), clear: @sky), rows)
      ensure
        @root << saved if saved
      end
    end

    def world_transform(entity : Garnet::Entity) : Mat
      Garnet::Scene::Transforms.cached_3d?(entity) || Garnet::Scene.compose_world_3d(entity)
    end

    def project(point : V, width : Int32, height : Int32) : Tuple(Float32, Float32, Bool)
      view = world_transform(@camera).inverse_affine_3d?.not_nil!
      projection = Mat.perspective(@shown_fov, width / height.to_f32, 0.3_f32, 320_f32)
      x, y, _, w = (projection * view).transform(point.x, point.y, point.z)
      return {0_f32, 0_f32, false} if w <= 0.01
      {(x / w * 0.5_f32 + 0.5_f32) * width, (0.5_f32 - y / w * 0.5_f32) * height, true}
    end

    private def scene : Garnet::Scene
      @world.plugin(Garnet::Scene::Plugin).scene
    end
  end
end
