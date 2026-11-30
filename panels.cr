require "./cabin"

module JeepneyJam
  # Someone in the cabin as the panel cameras see them: their rig, look,
  # where they sit (actor root in the jeepney frame), which bench, their
  # current pose and their animation phase.
  record Rider, blueprint : Blueprint, look : Look, position : V, yaw : Float32, side : Int32, pose : Array(Q), phase : Float64 do
    def self.of(person : Person, side : Int32) : Rider
      Rider.new(person.blueprint, person.look, person.actor.position, person.actor.yaw, side, person.actor.pose.dup, person.phase)
    end
  end

  # The cabin at one moment, for drawing the panels: everyone seated, the
  # driver, the clock and how fast the street goes by.
  class CabinView
    getter riders : Array(Rider)
    getter driver : Rider?
    getter time : Float64
    getter speed : Float64
    getter steer : Float64

    def initialize(@riders = [] of Rider, @driver = nil, @time = 0.0, @speed = 9.0, @steer = 0.0)
    end

    DRIVER = People.special(Role::Driver, Dice.new(0))

    # The cabin of a run (`Run`) as it is now.
    def self.of(run) : CabinView
      # Seated calmly: the cutaways are a quiet moment inside, whatever the
      # swing that picked them up is doing to everyone out on the street.
      riders = run.town.seating.map do |(p, spot)|
        Rider.of(p, spot.side).copy_with(pose: People.pose(:sit, run.clock + p.phase, spot.crowd.to_f64))
      end
      d = run.driver
      driver = Rider.new(d.blueprint, DRIVER, d.position, d.yaw, 1, d.pose.dup, 0.0)
      new(riders, driver, run.clock, run.drive.speed, run.drive.steer)
    end
  end

  # Builds the panel cameras' frames: the jeepney shell and cabin, the street
  # going by outside, and the people, drawn with the game's cel shading.
  module CabinScene
    SKY = Stage::SKY
    # Daylight through the windows: a warm key from the front left, a cool
    # fill from behind, sun bouncing up off the floor onto the ceiling, and a
    # bright ambient for the shaded cabin.
    ENVIRONMENT = G::Environment3D.new(JeepneyJam.rgb(0x958c9a), [
      G::Light3D.directional(JeepneyJam.v(0.45, 0.75, 0.5).normalized, JeepneyJam.rgb(0xfff0d8), 0.9_f32),
      G::Light3D.directional(JeepneyJam.v(-0.6, 0.35, -0.7).normalized, JeepneyJam.rgb(0x9fc8ff), 0.3_f32),
      G::Light3D.directional(JeepneyJam.v(0.1, -1, 0.2).normalized, JeepneyJam.rgb(0xffe6c8), 0.45_f32),
    ])

    @@body : Array(G::Draw3D)? = nil

    # The static set: street tiles scrolled by `travel` metres, the shell,
    # the cabin details and the sign lettering.
    def self.set(draws : Array(G::Draw3D), travel : Float64, atlas : SignAtlas?) : Nil
      length = Cabin::STREET_LENGTH
      offset = -(travel % length).to_f32
      street = Cabin.street
      {-length, 0_f32, length}.each do |tile|
        origin = Mat.identity.translate(0_f32, 0_f32, offset + tile - length / 2)
        street.each { |d| draws << G::Draw3D.new(d.mesh, origin * d.transform, material: d.material) }
      end
      draws.concat(@@body ||= JeepneyModel.body.draws)
      draws.concat(Cabin.details)
      atlas.try { |a| draws.concat(Cabin.signs(a)) }
    end

    # The actor-root transform for someone at `position` facing `yaw`.
    def self.origin(position : V, yaw : Float32) : Mat
      M::Transform3D.new(position, JeepneyJam.yaw(yaw)).matrix
    end

    # A rider's skinned draws in `pose`, placed at `position` facing `yaw`,
    # reusing the skinned meshes their game actor already has.
    def self.person(draws : Array(G::Draw3D), blueprint : Blueprint, pose : Array(Q), position : V, yaw : Float32) : Nil
      return unless skin = blueprint.skin
      origin = origin(position, yaw)
      skin.call(blueprint.frames(pose)).each do |d|
        draws << G::Draw3D.new(d.mesh, origin * d.transform, material: d.material, skin: d.skin)
      end
    end

    # The middle of a person's face in `pose`, in the jeepney frame.
    def self.head(blueprint : Blueprint, pose : Array(Q), position : V, yaw : Float32) : V
      frame = origin(position, yaw) * blueprint.frames(pose)[People::HEAD]
      x, y, z, _ = frame.transform(0_f32, 0.08_f32, 0_f32)
      JeepneyJam.v(x, y, z)
    end

    # The middle of a person's hand in `pose`, in the jeepney frame.
    def self.hand(blueprint : Blueprint, pose : Array(Q), position : V, yaw : Float32, left : Bool) : V
      i = left ? People::FOREARM_L : People::FOREARM_R
      frame = origin(position, yaw) * blueprint.frames(pose)[i]
      local = if c = blueprint.pieces[i].colliders.first?
                JeepneyJam.v(c.offset.x, c.offset.y - c.dimensions.y * 0.75_f32, c.offset.z)
              else
                JeepneyJam.v(0, -0.25, 0)
              end
      x, y, z, _ = frame.transform(local.x, local.y, local.z)
      JeepneyJam.v(x, y, z)
    end

    # A frame of `draws` from `eye` toward `target`, `width` x `height`
    # pixels, inked as if `rows` tall so its lines match the HUD's around it.
    def self.frame(draws : Array(G::Draw3D), eye : V, target : V, fov : Float32, width : Int32, height : Int32, rows : Float32) : G::Frame3D
      view_projection = Mat.perspective(fov, width / height.to_f32, 0.04_f32, 90_f32) * Mat.look_at(eye, target)
      # Only what the camera sees: the close-ups leave most riders out of shot.
      draws.select! { |d| d.intersects_clip?(view_projection) }
      frame = G::Frame3D.adopt(draws, view_projection, G::RenderTarget.new(width, height), SKY, environment: ENVIRONMENT, eye: eye)
      Paint.ink(frame, rows)
    end

    def self.blend(a : Array(Q), b : Array(Q), k : Float64) : Array(Q)
      a.map_with_index { |q, i| q.slerp(b[i], k.clamp(0.0, 1.0).to_f32) }
    end

    def self.smooth(k : Float64) : Float64
      k = k.clamp(0.0, 1.0)
      k * k * (3 - 2 * k)
    end
  end

  # A comic panel with its own camera in the jeepney: a 3D scene rendered to
  # a texture at panel resolution while it shows, framed in ink with a tilt,
  # popping in and sliding off the side of the screen.
  abstract class ComicPanel
    WIDTH  = 300_f32
    HEIGHT = 210_f32
    APPEAR = 0.18
    LEAVE  = 0.3

    getter age = 0.0
    getter tilt : Float32
    getter texture : G::Texture? = nil
    getter renders = 0
    @rendered = -1.0

    def initialize(@tilt)
    end

    abstract def life : Float64

    def done? : Bool
      @age > life
    end

    def step(dt : Float64) : Nil
      @age += dt
    end

    def close : Nil
      @texture = nil
    end

    protected def render_if_needed(scale : Float32, & : Int32, Int32 -> G::Texture) : Nil
      return if @texture && @rendered == @age
      width = {(WIDTH * scale).round.to_i, 16}.max
      height = {(HEIGHT * scale).round.to_i, 16}.max
      @texture = yield width, height
      @rendered = @age
      @renders += 1
    end

    # The panel's background while it has no render (and under it).
    abstract def paper : Color

    # Captions over the picture, in panel units.
    abstract def captions(canvas, lettering : Lettering) : Nil

    # Draws the panel centred at x, y. It slides off toward `away` (+1 right,
    # -1 left) as it leaves.
    def draw(canvas, lettering : Lettering, x : Float32, y : Float32, scale : Float32, away : Int32 = 1) : Nil
      appear = (@age / APPEAR).clamp(0.0, 1.0)
      leave = ((@age - (life - LEAVE)) / LEAVE).clamp(0.0, 1.0)
      size = scale * (0.6_f32 + 0.4_f32 * appear.to_f32)
      canvas.save do
        canvas.translate(x + (away * leave * 420 * scale).to_f32, y)
        canvas.scale(size, size)
        canvas.rotate(@tilt)
        canvas.translate(-WIDTH / 2, -HEIGHT / 2)
        frame = PathCache.get("panel-frame") do
          VP::Path.build { |p| p.move_to(-6, 4); p.line_to(WIDTH + 8, -8); p.line_to(WIDTH + 2, HEIGHT + 6); p.line_to(2, HEIGHT - 2); p.close }
        end
        canvas.fill(frame, paint: HUD::INK)
        inner = PathCache.get("panel-inner") do
          VP::Path.build { |p| p.move_to(4, 12); p.line_to(WIDTH - 2, 2); p.line_to(WIDTH - 6, HEIGHT - 4); p.line_to(10, HEIGHT - 10); p.close }
        end
        if texture = @texture
          picture = G::ImagePattern.new(G::TextureRegion.new(texture), WIDTH, HEIGHT,
            extend_x: G::PatternExtend::Pad, extend_y: G::PatternExtend::Pad)
          canvas.fill(inner, paint: picture)
        else
          canvas.fill(inner, paint: paper)
        end
        canvas.stroke(inner, paint: HUD::INK, style: VP::Stroke.new(width: 5.0, join: :miter))
        captions(canvas, lettering)
      end
    end

    # A comic caption box: lettering on a slightly skewed card.
    protected def caption(canvas, lettering : Lettering, text : String, x : Float32, y : Float32, size : Float32, fill : Color,
                          ink : Color, angle : Float32 = -0.04_f32) : Nil
      width = lettering.width(text, size) + size * 0.7_f32
      height = size * 1.25_f32
      box = PathCache.get("caption-#{width.round}-#{height.round}") do
        VP::Path.build { |p| p.move_to(0, 2); p.line_to(width, 0); p.line_to(width - 2, height); p.line_to(2, height + 1); p.close }
      end
      canvas.save do
        canvas.translate(x, y)
        canvas.rotate(angle)
        canvas.fill(box, paint: fill)
        canvas.stroke(box, paint: HUD::INK, style: VP::Stroke.new(width: 3.0, join: :miter))
        lettering.draw(canvas, text, size * 0.35_f32, height * 0.8_f32, size, ink, outline: 0.06_f32)
      end
    end

    # A starburst behind a sound effect.
    protected def burst(canvas, x : Float32, y : Float32, size : Float32, fill : Color, spin : Float32) : Nil
      shape = PathCache.get("burst") do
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
        canvas.translate(x, y)
        canvas.rotate(spin)
        canvas.scale(size, size)
        canvas.fill(shape, paint: fill)
        canvas.stroke(shape, paint: HUD::INK, style: VP::Stroke.new(width: (3.0 / size).to_f64, join: :miter))
      end
    end
  end

  # The fare reaching the driver: from inside the back, looking forward,
  # the coins go hand to hand along the benches ("bayad po!") and drop into
  # the fare box by the driver. Paid: they clink into the ₱10 bin. Not paid:
  # the lid slams and they bounce off and scatter down the aisle.
  class CoinPanel < ComicPanel
    # Coins travel between hands at this speed (m/s), at least HOP_MIN apart.
    SPEED   = 4.2
    HOP_MIN = 0.13
    START   = 0.12
    STAGGER = 0.08
    AFTER   = 1.25
    GRAVITY = 9.8_f32
    # Up to this many passers in the chain.
    CHAIN = 4

    getter win : Bool
    getter amount : Int32
    getter count : Int32
    # Riders passing the fare, back to front, with the arm they reach with.
    getter passers = [] of Tuple(Blueprint, Bool)
    # When the first coin reaches each point of the path.
    getter times = [] of Float64
    @planned = false
    @coins : Array(Coin)
    @dice : Dice

    # A coin after it reaches the box: position, velocity, spin and whether
    # it has settled.
    class Coin
      property position = V.new
      property velocity = V.new
      property axis = JeepneyJam.v(1, 0, 0)
      property angle = 0_f32
      property spin = 0_f32
      property started = false
      property rest = false
      property floor = 0_f32
    end

    def initialize(@win, @amount, coin_count : Int32, tilt : Float32)
      super(tilt)
      @count = coin_count.clamp(1, 6)
      @coins = Array(Coin).new(@count) { Coin.new }
      @dice = Dice.new(@amount &* 7 &+ @count)
    end

    def life : Float64
      @planned ? {arrive + AFTER, 3.0}.min : 2.6
    end

    def paper : Color
      @win ? HUD::PANEL_WIN : HUD::PANEL_LOSE
    end

    # When the first coin drops into the box.
    def arrive : Float64
      @times.last? || 1.0
    end

    def arrived? : Bool
      @planned && @age > arrive
    end

    # Picks who passes the fare: riders spread from the back of the cabin to
    # the front, alternating benches where there's a choice.
    def self.chain(riders : Array(Rider)) : Array(Rider)
      chosen = [] of Rider
      [-2.5, -1.5, -0.6, 0.3].each_with_index do |target, i|
        preferred = i.even? ? 1 : -1
        candidates = riders.reject { |r| chosen.any? { |c| c.blueprint.same?(r.blueprint) } }
        candidates = candidates.select { |r| (r.position.z - target).abs < 0.75 && (chosen.empty? || r.position.z > chosen.last.position.z) }
        next if candidates.empty?
        chosen << candidates.min_by { |r| (r.position.z - target).abs + (r.side == preferred ? 0 : 0.3) }
        break if chosen.size >= CHAIN
      end
      chosen
    end

    # The drop point over the ₱10 bin, and the spot coins come in from (the
    # rider who just got off flicks them in from the back).
    DROP  = JeepneyJam.v(Cabin::TRAY.x + Cabin::BINS[Cabin::TEN_BIN], Cabin::TRAY.y + 0.22, Cabin::TRAY.z)
    ENTRY = JeepneyJam.v(0, 1.55, -3.3)

    private def plan(view : CabinView) : Nil
      @planned = true
      chain = CoinPanel.chain(view.riders)
      @passers = chain.map { |r| {r.blueprint, r.side > 0} }
      points = [ENTRY] + chain.map { |r| CabinScene.hand(r.blueprint, pass_pose(r, 1.0), r.position, r.yaw, r.side > 0) } + [DROP]
      t = START
      @times = [t]
      points.each_cons_pair do |a, b|
        d = b - a
        t += {::Math.sqrt((d.x * d.x + d.y * d.y + d.z * d.z).to_f64) / SPEED, HOP_MIN}.max
        @times << t
      end
    end

    private def pass_pose(r : Rider, reach : Float64) : Array(Q)
      People.pose(:pass, r.phase, r.side > 0 ? reach : -reach)
    end

    # How far passer `k` reaches out: up as the first coin comes, held while
    # the coins go through and back down after the last.
    private def reach(k : Int32) : Float64
      at = @times[k + 1]
      first = (@age - (at - 0.4)) / 0.35
      last = 1 - (@age - (at + (@count - 1) * STAGGER + 0.1)) / 0.4
      CabinScene.smooth({first, last}.min)
    end

    def step(dt : Float64) : Nil
      super
      return unless @planned
      @coins.each_with_index do |coin, i|
        landing = arrive + i * STAGGER
        next if @age < landing
        unless coin.started
          coin.started = true
          start(coin, i)
        end
        settle(coin, dt.to_f32)
      end
    end

    # A coin reaching the box: into the bin when paid, off the shut lid when not.
    private def start(coin : Coin, i : Int32) : Nil
      coin.axis = JeepneyJam.v(@dice.range(-1, 1), 0, 1).normalized
      if @win
        coin.position = DROP + JeepneyJam.v(@dice.range(-0.01, 0.01), 0, @dice.range(-0.02, 0.02))
        coin.velocity = JeepneyJam.v(0, -1.2, 0)
        coin.angle = @dice.range(0.6, 1.2)
        coin.spin = @dice.range(-8, 8)
        coin.floor = Cabin::TRAY.y + 0.016_f32 + Cabin::COIN_T * (2.5_f32 + i)
      else
        coin.position = JeepneyJam.v(DROP.x + @dice.range(-0.05, 0.05), Cabin.hinge.y + 0.025, DROP.z + @dice.range(-0.04, 0.04))
        coin.velocity = JeepneyJam.v(@dice.range(-0.5, 0.5), @dice.range(1.3, 2.0), @dice.range(-1.2, -0.45))
        coin.angle = @dice.range(0, 3)
        coin.spin = @dice.range(14, 24) * @dice.sign
        coin.floor = Cabin::DECK + Cabin::COIN_T / 2
      end
    end

    private def settle(coin : Coin, dt : Float32) : Nil
      return if coin.rest
      coin.velocity = coin.velocity - JeepneyJam.v(0, GRAVITY * dt, 0)
      coin.position = coin.position + coin.velocity * dt
      coin.angle += coin.spin * dt
      if coin.position.y < coin.floor
        coin.position = JeepneyJam.v(coin.position.x, coin.floor, coin.position.z)
        bounce = @win ? 0.25_f32 : 0.45_f32
        coin.velocity = JeepneyJam.v(coin.velocity.x * 0.6_f32, -coin.velocity.y * bounce, coin.velocity.z * 0.6_f32)
        coin.spin *= 0.5_f32
        # Flat again, face up or down, and still once it stops bouncing.
        coin.angle = (coin.angle / ::Math::PI.to_f32).round * ::Math::PI.to_f32
        coin.rest = true if coin.velocity.y < 0.35
      end
    end

    def render(renderer, view : CabinView, scale : Float32, atlas : SignAtlas?) : Nil
      render_if_needed(scale) do |width, height|
        draws = [] of G::Draw3D
        CabinScene.set(draws, view.time * view.speed, atlas)
        eye, target, fov = compose(draws, view)
        renderer.render(CabinScene.frame(draws, eye, target, fov, width, height, scale * 800_f32))
      end
    end

    def compose(draws : Array(G::Draw3D), view : CabinView) : Tuple(V, V, Float32)
      plan(view) unless @planned
      chain = @passers.compact_map { |(bp, _)| view.riders.find { |r| r.blueprint.same?(bp) } }
      reaching = {} of Blueprint => Float64
      @passers.each_with_index { |(bp, _), k| reaching[bp] = reach(k) }
      view.riders.each do |r|
        k = reaching[r.blueprint]?
        pose = k && k > 0.01 ? pass_pose(r, k) : r.pose
        CabinScene.person(draws, r.blueprint, pose, r.position, r.yaw)
      end
      if d = view.driver
        pose = d.pose.dup
        # The driver glances back at the box as the coins land.
        look = CabinScene.smooth((@age - (arrive - 0.3)) / 0.3) * (1 - CabinScene.smooth((@age - (arrive + 0.7)) / 0.3))
        pose[People::HEAD] = pose[People::HEAD] * Q.axis_angle(UP, (-0.9 * look).to_f32)
        CabinScene.person(draws, d.blueprint, pose, d.position, d.yaw)
      end
      # The path through the hands as they are now.
      points = [ENTRY] + chain.map_with_index do |r, k|
        CabinScene.hand(r.blueprint, pass_pose(r, {reach(k), 0.6}.max), r.position, r.yaw, r.side > 0)
      end + [DROP]
      # Someone in the chain got off (the ride home empties the jeepney while
      # a panel can still be up): the coins fly straight from the step to the
      # box instead, over as many legs as they were timed for.
      if points.size != @times.size
        n = @times.size
        points = Array.new(n) { |j| ENTRY + (DROP - ENTRY) * (n > 1 ? j / (n - 1).to_f32 : 1_f32) }
      end
      coin = Cabin.coin
      @count.times do |i|
        state = @coins[i]
        transform = if state.started
                      # Scattered coins stay comic-big so they read on the floor.
                      big = @win ? 1_f32 : 1.5_f32
                      M::Transform3D.new(state.position, Q.axis_angle(state.axis, state.angle), JeepneyJam.v(big, big, big)).matrix
                    else
                      t = @age - i * STAGGER
                      next if t < @times.first
                      k = (1...@times.size).find { |j| t < @times[j] } || @times.size - 1
                      f = ((t - @times[k - 1]) / (@times[k] - @times[k - 1])).clamp(0.0, 1.0)
                      a, b = points[k - 1], points[k]
                      arc = ::Math.sin(f * ::Math::PI) * (k == @times.size - 1 ? 0.14 : 0.07)
                      at = a + (b - a) * f.to_f32 + JeepneyJam.v(0, arc, 0)
                      # Comic-big in flight, shrinking to size as it drops in.
                      big = (k == @times.size - 1 ? 1.6 - 0.6 * f : 1.6).to_f32
                      M::Transform3D.new(at, Q.axis_angle(JeepneyJam.v(1, 0, 0.3).normalized, (t * 13 + i).to_f32), JeepneyJam.v(big, big, big)).matrix
                    end
        coin.each { |d| draws << G::Draw3D.new(d.mesh, transform * d.transform, material: d.material) }
      end
      # The lid stands open, or slams shut just before an unpaid fare lands.
      shut = @win ? 0.0 : CabinScene.smooth((@age - (arrive - 0.2)) / 0.12)
      lid = Mat.identity.translate(Cabin.hinge.x, Cabin.hinge.y, Cabin.hinge.z) * M::Transform3D.new(V.new, JeepneyModel.pitch(2.5 * (1 - shut))).matrix
      Cabin.lid.each { |d| draws << G::Draw3D.new(d.mesh, lid * d.transform, material: d.material) }
      camera
    end

    # From high at the back of the aisle, over the riders' heads, the camera
    # follows the coins forward and ends looking down into the fare box as
    # they arrive, with a jolt when they hit.
    private def camera : Tuple(V, V, Float32)
      k = (@age - 0.1) / {arrive - 0.1, 0.3}.max
      k = CabinScene.smooth(k * k)
      e0, t0 = JeepneyJam.v(0.0, 2.12, -2.6), JeepneyJam.v(0.05, 1.35, 0.4)
      e1, t1 = JeepneyJam.v(-0.04, 2.2, 0.16), JeepneyJam.v(Cabin::TRAY.x, Cabin::TRAY.y + 0.02, Cabin::TRAY.z - 0.02)
      unless @win
        # Pull back to watch the coins scatter.
        back = CabinScene.smooth((@age - arrive - 0.1) / 0.5)
        e1 = e1 + (JeepneyJam.v(-0.02, 2.2, 0.45) - e1) * back.to_f32
        t1 = t1 + (JeepneyJam.v(0.05, 1.0, -0.4) - t1) * back.to_f32
      end
      eye = e0 + (e1 - e0) * k.to_f32
      target = t0 + (t1 - t0) * k.to_f32
      jolt = @age > arrive ? ::Math.exp(-(@age - arrive) * 9) * ::Math.sin((@age - arrive) * 60) * 0.012 : 0.0
      {eye + JeepneyJam.v(0, jolt, 0), target, (0.95 - 0.12 * k).to_f32}
    end

    def captions(canvas, lettering : Lettering) : Nil
      if arrived?
        word = @win ? "KA-CHING!" : "TOINK!"
        pop = ((@age - arrive) / 0.12).clamp(0.0, 1.0).to_f32
        size = 36_f32 * (0.6_f32 + 0.4_f32 * pop)
        burst(canvas, 92, 42, 26_f32 * pop, @win ? HUD::WHITE : HUD::PANEL_LOSE, -0.1_f32)
        lettering.draw(canvas, word, 92_f32, 54_f32, size, @win ? HUD::YELLOW : HUD::RED, align: :center)
        amount = @win ? "+#{lettering.peso}#{@amount}" : "#{lettering.peso}0"
        lettering.draw(canvas, amount, WIDTH - 16, HEIGHT - 18, 32_f32 * (0.7_f32 + 0.3_f32 * pop), @win ? HUD::GREEN : HUD::WHITE, align: :right)
      else
        caption(canvas, lettering, "BAYAD PO!", 14, 16, 24_f32, HUD::WHITE, HUD::GREEN)
      end
    end
  end

  # A new passenger getting on: another viewpoint inside the actual driving
  # jeepney, looking back through the open rear doorway at the live rider as
  # they leap from the street, catch the rear handrails, step up, duck in
  # under the low roof, scan the benches and sit down.
  class BoardPanel < ComicPanel
    LIFE = 3.1

    getter person : Person
    getter text : String
    getter colour : Color
    getter fare : Int32
    @last_head = JeepneyJam.v(0, 1.48, -3.5)

    def initialize(@person, @fare, @text, @colour, tilt : Float32)
      super(tilt)
    end

    def life : Float64
      LIFE
    end

    def paper : Color
      HUD::PANEL_WIN
    end

    # The caption for someone getting on: who they are when they're a
    # special fare, otherwise a shout.
    def self.caption(role : Role, aboard : Int32, count : Int32) : Tuple(String, Color)
      case role
      when .husband?, .wife? then {"THE COUPLE!", HUD::PINK}
      when .backpacker?      then {"BACKPACKER!", HUD::CYAN}
      when .free_spirit?     then {"FREE SPIRIT!", HUD::GREEN}
      when .veteran?         then {"THE VETERAN!", HUD::YELLOW}
      else
        aboard >= 9 ? {"USOG PO!", HUD::RED} : {count.even? ? "SAKAY NA!" : "PARA! SAKAY!", HUD::RED}
      end
    end

    # Renders directly from an interior camera mounted inside the live
    # driving jeepney (`run.shell`) in the same 3D world as the main view.
    def render(renderer, run : Run, scale : Float32, atlas : SignAtlas?) : Nil
      render_if_needed(scale) do |width, height|
        eye, target, fov = camera(run)
        renderer.render(run.cabin_frame(eye, target, fov, width, height, scale * 800_f32, atlas))
      end
    end

    # Interior camera in the jeepney shell's local frame, looking back at
    # the open rear doorway and smoothly tracking the live boarding rider.
    def camera(run : Run) : Tuple(V, V, Float32)
      if live = run.local_head(@person)
        @last_head = live
      end
      head = @last_head
      door = JeepneyJam.v(0, 1.48, -3.5)
      if @person.state == :dive
        # Frame the doorway closely so the open back shows a wide view of the
        # street while tracking the rider leaping in toward the handrails.
        clamped = JeepneyJam.v(head.x.clamp(-0.75_f32, 0.75_f32), head.y.clamp(1.05_f32, 2.05_f32), head.z.clamp(-6.5_f32, -3.2_f32))
        target = door + (clamped - door) * 0.55_f32
        eye = target + JeepneyJam.v(0.06, 0.14, 1).normalized * 2.15_f32
        eye = JeepneyJam.v(eye.x.clamp(-0.26_f32, 0.26_f32), eye.y.clamp(1.78_f32, 2.14_f32), {eye.z, 0.45_f32}.min)
        return {eye, target, 1.04_f32}
      end
      bt = @person.state == :board ? @person.time : Town::BOARD_TIME + @person.time
      follow = CabinScene.smooth(bt / 0.45).to_f32
      target = door + (head - door) * (0.55_f32 + 0.35_f32 * follow)
      near = CabinScene.smooth((bt - 0.35) / 0.45) * (1 - CabinScene.smooth((bt - 1.5) / 0.55))
      ease_back = CabinScene.smooth(bt / 0.35)
      distance = (2.15 + 0.25 * ease_back - 0.78 * near).to_f32
      seat_side = @person.fare.try { |f| f.seat >= 0 ? Cabin.side(f.seat) : 0 } || 0
      sit_k = CabinScene.smooth((bt - 1.35) / 0.5).to_f32
      side_shift = 0.06_f32 * (1 - sit_k) - seat_side * 0.22_f32 * sit_k
      eye = target + JeepneyJam.v(side_shift, 0.14_f32 + 0.02_f32 * ease_back.to_f32, 1_f32).normalized * distance
      min_z = {target.z + 0.85_f32, 0.48_f32}.min
      eye = JeepneyJam.v(eye.x.clamp(-0.26_f32, 0.26_f32), eye.y.clamp(1.78_f32, 2.14_f32), eye.z.clamp(min_z, 0.48_f32))
      {eye, target, (1.04 - 0.06 * ease_back - 0.05 * near).to_f32}
    end

    def captions(canvas, lettering : Lettering) : Nil
      caption(canvas, lettering, @text, 14, 16, 26_f32, HUD::WHITE, @colour)
      return if @fare <= 0
      text = "#{lettering.peso}#{@fare}"
      lettering.draw(canvas, text, WIDTH - 16, HEIGHT - 18, 28_f32, HUD::YELLOW, align: :right)
    end
  end
end
