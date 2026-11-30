module JeepneyJam
  # PLAY: the title's frozen moment eases back to full speed while the
  # camera spins round from the title's front-quarter shot to the chase
  # camera behind, and the jeepney drives on through the falling wreckage.
  class Intro
    # Seconds for time to come back up to full speed.
    RAMP = 2.6

    getter time = 0.0
    @from_scale : Float64
    @angle : Float64
    @radius : Float64
    @height : Float64
    @aim : V
    @fov : Float32

    def initialize(@run : Run, from_scale : Float64)
      @from_scale = from_scale
      stage = @run.stage
      d = @run.drive
      center = d.center
      offset = stage.shown_eye - center
      f, l = d.forward, d.left
      along = (offset.x * f.x + offset.z * f.z).to_f64
      across = (offset.x * l.x + offset.z * l.z).to_f64
      @angle = ::Math.atan2(across, along)
      @radius = ::Math.sqrt(along * along + across * across)
      @height = offset.y.to_f64
      # The title's aim, kept relative to the jeepney as it moves off.
      aim = stage.shown_target - center
      @aim = JeepneyJam.v(aim.x * f.x + aim.z * f.z, aim.y, aim.x * l.x + aim.z * l.z)
      @fov = 1.16_f32
      @run.time_scale = from_scale
      direct
    end

    def done? : Bool
      @time >= Flow::INTRO
    end

    # 0 to 1 as the title's logo and menu leave.
    def leave : Float64
      Comic.smooth(@time / 0.7)
    end

    def update(dt : Float64) : Nil
      @time += dt
      k = Comic.smooth(@time / RAMP)
      @run.time_scale = @from_scale + (1 - @from_scale) * k * k
      direct
    end

    # The orbit: round the jeepney's side to behind it, rising and pulling
    # back to the chase camera's place, then handing over to it.
    private def direct : Nil
      d = @run.drive
      t = (@time / Flow::INTRO).clamp(0.0, 1.0)
      k = Comic.smooth(t)
      final = @angle >= 0 ? ::Math::PI : -::Math::PI
      angle = @angle + (final - @angle) * k
      radius = @radius + (Stage::EYE_BACK - @radius) * k
      height = @height + (Stage::EYE_UP - @height) * k
      heading = d.travel + d.slip * 0.35
      f = JeepneyJam.v(::Math.sin(heading), 0, ::Math.cos(heading))
      l = JeepneyJam.v(::Math.cos(heading), 0, -::Math.sin(heading))
      center = d.center
      eye = center + f * (::Math.cos(angle) * radius).to_f32 + l * (::Math.sin(angle) * radius).to_f32 + JeepneyJam.v(0, height, 0)
      ahead = JeepneyJam.v(12, Stage::AIM_UP - (Stage::EYE_UP - Stage::AIM_UP) / Stage::EYE_BACK * 12, 0)
      aim = @aim + (ahead - @aim) * k.to_f32
      target = center + f * aim.x + l * aim.z + JeepneyJam.v(0, aim.y, 0)
      fov = @fov + (1.18_f32 - @fov) * k.to_f32
      # The last part blends into the chase camera itself.
      weight = 1 - Comic.smooth((t - 0.7) / 0.3)
      @run.stage.direct(eye, target, fov, weight)
    end
  end
end
