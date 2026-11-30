module JeepneyJam
  # Difficulty levels in order, easiest first. Records are keyed by the
  # member name, so names must never change; new levels slot in by order.
  enum Difficulty
    # Same-direction and parked traffic; the jeepney follows the road itself.
    OneWay
    # One-way traffic with no auto-steer: the jeepney neither follows the
    # road's bends nor eases back to its centre line.
    NoAssist
    # Oncoming traffic too, with the auto-steer.
    TwoWay

    # Whether the jeepney follows the road's centre line by itself.
    def assist? : Bool
      !no_assist?
    end

    # Whether oncoming traffic shares the road.
    def oncoming? : Bool
      two_way?
    end

    def label : String
      case self
      in .one_way?   then "ONE-WAY"
      in .no_assist? then "NO AUTO-STEER"
      in .two_way?   then "TWO-WAY"
      end
    end

    def blurb : String
      case self
      in .one_way?   then "Same-way traffic. The jeepney follows the road."
      in .no_assist? then "Same-way traffic. You steer every bend."
      in .two_way?   then "Oncoming traffic too. Good luck."
      end
    end
  end

  # Unlit marker materials and meshes for gameplay indicators.
  module Markers
    GOLD    = G::Material3D.new(tint: JeepneyJam.rgb(0xffc81e), unlit: true, casts_shadow: false)
    GOLD_DK = G::Material3D.new(tint: JeepneyJam.rgb(0xb07a00), unlit: true, casts_shadow: false)
    RED     = G::Material3D.new(tint: Color.new(0.9_f32, 0.06_f32, 0.05_f32, 0.42_f32), unlit: true, alpha: :blend, casts_shadow: false)
    GREEN   = G::Material3D.new(tint: Color.new(0.1_f32, 0.85_f32, 0.25_f32, 0.38_f32), unlit: true, alpha: :blend, casts_shadow: false)
    GREY    = G::Material3D.new(tint: Color.new(0.4_f32, 0.4_f32, 0.42_f32, 0.35_f32), unlit: true, alpha: :blend, casts_shadow: false)
    EDGE    = G::Material3D.new(tint: Color.new(1_f32, 0.95_f32, 0.6_f32, 0.8_f32), unlit: true, alpha: :blend, casts_shadow: false)
    STRIPE  = G::Material3D.new(tint: Color.new(1_f32, 0.78_f32, 0.12_f32, 0.85_f32), unlit: true, alpha: :blend, casts_shadow: false)
    INKY    = G::Material3D.new(tint: JeepneyJam.rgb(0x1a1416), unlit: true, casts_shadow: false)
    WHITE   = G::Material3D.new(tint: JeepneyJam.rgb(0xffffff), unlit: true, casts_shadow: false)
    PINK    = G::Material3D.new(tint: JeepneyJam.rgb(0xff4f8f), unlit: true, casts_shadow: false)
    TEAL    = G::Material3D.new(tint: JeepneyJam.rgb(0x2fd1a0), unlit: true, casts_shadow: false)
    OLIVE   = G::Material3D.new(tint: JeepneyJam.rgb(0x6b7a3a), unlit: true, casts_shadow: false)
    SIG_RED = G::Material3D.new(tint: Color.new(1.0_f32, 0.14_f32, 0.10_f32, 1_f32), unlit: true, casts_shadow: false)
    SIG_YEL = G::Material3D.new(tint: Color.new(1.0_f32, 0.85_f32, 0.12_f32, 1_f32), unlit: true, casts_shadow: false)
    SIG_GRN = G::Material3D.new(tint: Color.new(0.14_f32, 1.0_f32, 0.34_f32, 1_f32), unlit: true, casts_shadow: false)
    SIG_OFF = G::Material3D.new(tint: Color.new(0.10_f32, 0.09_f32, 0.12_f32, 1_f32), unlit: true, casts_shadow: false)

    # A flat ring in XZ from inner to outer radius.
    def self.ring(inner : Float32, outer : Float32, sides = 40) : G::Mesh3D
      b = MeshBuilder.new
      sides.times do |i|
        a0 = i * 2 * ::Math::PI / sides
        a1 = (i + 1) * 2 * ::Math::PI / sides
        p = {JeepneyJam.v(::Math.cos(a0) * inner, 0, ::Math.sin(a0) * inner), JeepneyJam.v(::Math.cos(a0) * outer, 0, ::Math.sin(a0) * outer),
             JeepneyJam.v(::Math.cos(a1) * outer, 0, ::Math.sin(a1) * outer), JeepneyJam.v(::Math.cos(a1) * inner, 0, ::Math.sin(a1) * inner)}
        s = b.vertex(p[0], UP, 0_f32, 0_f32)
        b.vertex(p[1], UP, 1_f32, 0_f32)
        b.vertex(p[2], UP, 1_f32, 1_f32)
        b.vertex(p[3], UP, 0_f32, 1_f32)
        b.triangle(s, s + 2, s + 1)
        b.triangle(s, s + 3, s + 2)
      end
      b.build
    end

    INNER  = ring(0.05_f32, 1.2_f32)
    BAND   = ring(1.2_f32, 3.2_f32)
    BORDER = ring(3.15_f32, 3.3_f32)

    # Coins facing +Z for billboarded badges.
    def self.coins(count : Int32, role : Role) : Array(G::Draw3D)
      draws = [] of G::Draw3D
      face = Q.axis_angle(JeepneyJam.v(1, 0, 0), ::Math::PI.to_f32 / 2)
      width = (count - 1) * 0.36_f32
      count.times do |i|
        x = -width / 2 + i * 0.36_f32
        draws << G::Draw3D.new(Shapes.mesh(:cylinder), M::Transform3D.new(JeepneyJam.v(x, 0, 0), face, JeepneyJam.v(0.42, 0.06, 0.42)).matrix, material: GOLD)
        draws << G::Draw3D.new(Shapes.mesh(:cylinder), M::Transform3D.new(JeepneyJam.v(x, 0, 0.035), face, JeepneyJam.v(0.28, 0.02, 0.28)).matrix, material: GOLD_DK)
        draws << G::Draw3D.new(Shapes.hull(:cylinder), M::Transform3D.new(JeepneyJam.v(x, 0, 0), face, JeepneyJam.v(0.42, 0.06, 0.42)).matrix, material: Paint::INK)
      end
      icon = case role
             when .husband?, .wife?  then PINK
             when .backpacker?       then TEAL
             when .free_spirit?      then GREEN
             when .veteran?          then OLIVE
             else                         nil
             end
      if material = icon
        x = width / 2 + 0.42_f32
        draws << G::Draw3D.new(Shapes.mesh(:sphere), M::Transform3D.new(JeepneyJam.v(x, 0.02, 0), Q.new, JeepneyJam.v(0.34, 0.34, 0.12)).matrix, material: material)
        draws << G::Draw3D.new(Shapes.hull(:sphere), M::Transform3D.new(JeepneyJam.v(x, 0.02, 0), Q.new, JeepneyJam.v(0.34, 0.34, 0.12)).matrix, material: Paint::INK)
        draws << G::Draw3D.new(Shapes.mesh(:box), M::Transform3D.new(JeepneyJam.v(x, 0.02, 0.07), Q.new, JeepneyJam.v(0.16, 0.05, 0.02)).matrix, material: WHITE)
        draws << G::Draw3D.new(Shapes.mesh(:box), M::Transform3D.new(JeepneyJam.v(x, 0.02, 0.07), Q.new, JeepneyJam.v(0.05, 0.16, 0.02)).matrix, material: WHITE) unless role.free_spirit?
      end
      draws
    end

    # A big bobbing downward chevron over a destination doorway.
    def self.pin : Array(G::Draw3D)
      draws = [] of G::Draw3D
      down = Q.axis_angle(JeepneyJam.v(0, 0, 1), ::Math::PI.to_f32)
      draws << G::Draw3D.new(Shapes.mesh(:wedge), M::Transform3D.new(JeepneyJam.v(0, 0, 0), Q.axis_angle(JeepneyJam.v(1, 0, 0), -::Math::PI.to_f32 / 2), JeepneyJam.v(0.9, 0.3, 0.9)).matrix, material: GOLD)
      draws << G::Draw3D.new(Shapes.hull(:wedge), M::Transform3D.new(JeepneyJam.v(0, 0, 0), Q.axis_angle(JeepneyJam.v(1, 0, 0), -::Math::PI.to_f32 / 2), JeepneyJam.v(0.9, 0.3, 0.9)).matrix, material: Paint::INK)
      draws << G::Draw3D.new(Shapes.mesh(:box), M::Transform3D.new(JeepneyJam.v(0, 0.8, 0), down, JeepneyJam.v(0.35, 1.1, 0.3)).matrix, material: GOLD)
      draws << G::Draw3D.new(Shapes.hull(:box), M::Transform3D.new(JeepneyJam.v(0, 0.8, 0), down, JeepneyJam.v(0.35, 1.1, 0.3)).matrix, material: Paint::INK)
      draws
    end
  end

  # Prebuilt designs shared by every spawn, so baked meshes are reused
  # instead of rebuilt and re-uploaded for each new vehicle, stall or prop.
  module Library
    @@vehicles = [] of VehicleDesign
    @@makati_vehicles = [] of VehicleDesign
    @@coastal_vehicles = [] of VehicleDesign
    @@stalls = [] of StallDesign
    @@props = [] of PropDesign
    @@makati_props = [] of PropDesign
    @@coastal_props = [] of PropDesign
    @@critters = [] of PropDesign

    def self.vehicle(dice : Dice, location : Location = Location::Barangay) : VehicleDesign
      case location
      in .makati?
        @@makati_vehicles = Array.new(24) { |i| LocationModels.makati_vehicle(Dice.new(5000 + i)) } if @@makati_vehicles.empty?
        dice.pick(@@makati_vehicles)
      in .coastal?
        @@coastal_vehicles = Array.new(20) { |i| LocationModels.coastal_vehicle(Dice.new(6000 + i)) } if @@coastal_vehicles.empty?
        dice.pick(@@coastal_vehicles)
      in .barangay?
        @@vehicles = Array.new(28) { |i| Vehicles.random(Dice.new(1000 + i)) } if @@vehicles.empty?
        dice.pick(@@vehicles)
      end
    end

    def self.stall(dice : Dice) : StallDesign
      @@stalls = Array.new(16) { |i| Stalls.random(Dice.new(2000 + i)) } if @@stalls.empty?
      dice.pick(@@stalls)
    end

    def self.prop(dice : Dice, location : Location = Location::Barangay) : PropDesign
      case location
      in .makati?
        @@makati_props = Array.new(12) { |i| LocationModels.bgc_prop(Dice.new(7000 + i)) } if @@makati_props.empty?
        dice.pick(@@makati_props)
      in .coastal?
        @@coastal_props = Array.new(12) { |i| LocationModels.coastal_prop(Dice.new(8000 + i)) } if @@coastal_props.empty?
        dice.pick(@@coastal_props)
      in .barangay?
        @@props = Array.new(24) { |i| Props.random(Dice.new(3000 + i)) } if @@props.empty?
        dice.pick(@@props)
      end
    end

    def self.critter(dice : Dice) : PropDesign
      if @@critters.empty?
        @@critters = Array.new(4) { |i| Critters.chicken(Dice.new(4000 + i)) } + Array.new(3) { |i| Critters.dog(Dice.new(4100 + i)) }
      end
      dice.pick(@@critters)
    end
  end

  # The living street: crowds, hailers, traffic, vendors, passengers and all the
  # ways they collide with a jeepney that never slows down.
  class Town
    SEATS        = 12
    DIVE_NEAR    = 1.2
    DIVE_FAR     = 3.2
    DIVE_COMMIT  = 4.6
    DROP_ZONE    = Planner::DROP_ZONE
    MAX_BODIES   = 340
    PERSON_RANGE = 150.0
    # Handrail catch, rear chrome step, and doorway deck in the jeepney shell's frame.
    BOARD_CATCH  = JeepneyJam.v(0, 0.34, -3.96)
    BOARD_STEP   = JeepneyJam.v(0, 0.58, -3.68)
    BOARD_INSIDE = JeepneyJam.v(0, Cabin::DECK, -2.95)
    BOARD_TIME   = 2.15

    getter people = [] of Person
    getter traffic = [] of Traffic
    getter intersections = [] of Intersection
    getter cross_cars = [] of CrossCar
    getter stalls = [] of StallSite
    getter props = [] of Actor
    getter location : Location
    getter aboard = Array(Person?).new(SEATS, nil)
    getter pending = [] of Fare
    getter happenings = [] of Happening
    getter dial : Dial? = nil
    getter dial_fare : Person? = nil
    getter time_scale = 1.0
    getter panic = 0.0
    # Where everyone aboard sits, updated every step (see `update_seating`).
    getter seating = [] of Tuple(Person, Cabin::Spot)
    # The passenger who got on most recently, and the one who just jumped in.
    getter last_boarded : Person? = nil
    getter last_jumping : Person? = nil
    getter boardings = 0_i64
    @pose_a = People.rest
    @pose_b = People.rest
    @body_owner = {} of P::Body => Tuple(Symbol, UInt64)
    @dice : Dice
    @broken = [] of Tuple(Actor, Person?)
    # Loose debris bodies kept before the oldest are cleared away.
    @max_bodies = MAX_BODIES
    @planner : Planner
    @traffic_ahead = 0.0
    @dial_side = 0
    @marker_entities = {} of UInt64 => Garnet::Entity
    @door_pins = {} of Doorway => Garnet::Entity
    @prop_s = {} of UInt64 => Float64
    @broken_s = {} of UInt64 => Float64
    @chevrons = {} of Doorway => Garnet::Entity

    def initialize(@world : Garnet::World, @root : Garnet::Entity, @physics : P::World, @road : Road, @drive : Drive,
                   @shell : Garnet::Entity, @jeep_body : P::Body, @ledger : Ledger, seed : Int32, @difficulty : Difficulty,
                   @location : Location = Location::Barangay)
      @dice = Dice.new(seed &* 31 &+ 5)
      @planner = Planner.new(Dice.new(seed &* 17 &+ 3))
    end

    getter planner : Planner
    property difficulty : Difficulty
    # Scripted towns (the tutorial, the ride home) spawn hailers only when
    # asked to, with `summon`; planned ones are let go.
    property scripted = false
    # Riders' stops are a short ride away rather than a fare's distance:
    # the tutorial delivers its riders before play starts.
    property short_trips = false

    # Spawns the next planned hailer far enough ahead to see coming, as
    # `role` paying `value`. A couple comes as two. Returns the hailer.
    # With `near`, they stand that far ahead instead, on the planned side.
    def summon(role : Role, value : Int32, ahead : Float64 = 70.0, near : Float64? = nil) : Person?
      while (hail = @planner.hails.first?) && hail.s < @drive.s + (near || ahead)
        @planner.hails.shift
      end
      hail = @planner.hails.shift? || return
      at = near ? @drive.s + near : hail.s
      p = spawn_hailer(at, hail.side, value, role.wife? ? Role::Husband : role)
      if role.husband? || role.wife?
        w = spawn_hailer(at + 1.1, hail.side, value, Role::Wife)
        p.partner = w
        w.partner = p
        drop_badge(w)
        if (next_hail = @planner.hails.first?) && next_hail.role.wife?
          @planner.hails.shift
        end
      end
      p
    end

    # Waiting hailers lower their hands and walk on (the tutorial stages
    # its own).
    def dismiss_hailers : Nil
      @people.each do |p|
        next unless p.state == :hail
        p.state = :walk
        p.home_state = :walk
        p.fare = nil
        p.partner = nil
        drop_badge(p)
      end
    end

    # Puts the frozen title's town back to normal: debris is cleared away again.
    def calm : Nil
      @max_bodies = MAX_BODIES
    end

    # Quietly empties the seats (the tutorial's leftover riders).
    def clear_riders : Nil
      @dial = nil
      @dial_fare = nil
      riders.each do |p|
        @aboard[p.fare.not_nil!.seat] = nil
        p.fare.try(&.destination).try(&.claimed = false)
        release_person(p)
        @people.delete(p)
      end
    end

    # A rider hops out the back, lands on their feet and walks off.
    def hop_out(p : Person) : Nil
      side = @dice.sign.to_f32
      eject(p, -@drive.forward * 0.5_f32 + @drive.left * side, :hop)
    end

    # --- The tutorial's rewinds ---------------------------------------------

    # Forces the next dive's outcome (:short, :bowled or :board) so the
    # tutorial can show each one.
    property forced_dive : Symbol? = nil

    alias TrafficState = Tuple(Traffic, Float64, Float64, Float64, Float64, Float64)

    def traffic_state : Array(TrafficState)
      @traffic.map { |t| {t, t.s, t.lateral, t.target_lateral, t.speed, t.hold} }
    end

    # Puts moving traffic back where it was.
    def restore_traffic(saved : Array(TrafficState)) : Nil
      saved.each do |(t, s, lateral, target, speed, hold)|
        next if t.parked || !t.actor.intact? || !@traffic.includes?(t)
        t.s, t.lateral, t.target_lateral, t.speed, t.hold = s, lateral, target, speed, hold
        t.yielding = false
        heading = @road.at(s).heading + (t.direction > 0 ? 0.0 : ::Math::PI)
        t.actor.teleport(@physics, @road.point(s, lateral), heading.to_f32)
      end
    end

    # A hailer back on their spot, waving again: the same person, fresh.
    def restage_hailer(old : Person, s : Float64, lateral : Float64, yaw : Float32, fare : Fare) : Person
      discard(old)
      actor = person_actor(old.look, old.blueprint, @road.surface(s, lateral), yaw)
      p = Person.new(old.look, old.blueprint, actor, :hail, s, lateral)
      p.yaw = yaw
      p.phase = old.phase
      p.home_state = :hail
      p.fare = Fare.new(fare.value, fare.role)
      register(actor, :person, p.id)
      @people << p
      badge(p)
      p
    end

    def discard(p : Person) : Nil
      release_person(p)
      @people.delete(p)
      @aboard.each_with_index { |q, i| @aboard[i] = nil if q.same?(p) }
      @seating = seat_everyone
    end

    # A rider back in their seat, whatever became of their throw.
    def reseat(p : Person, fare : Fare, seat : Int32) : Nil
      @dial = nil
      @dial_fare = nil
      release_person(p)
      p.fare = fare
      fare.seat = seat
      @aboard[seat] = p
      fare.destination.try(&.claimed = true)
      p.state = :seated
      p.time = 0.0
      p.outcome = :none
      @people << p unless @people.includes?(p)
      @seating = seat_everyone
      spot = @seating.find { |(q, _)| q.same?(p) }.not_nil![1]
      p.actor = Actor.new(p.blueprint, Kind::Person, @world, @shell, @physics, spot.position, spot.yaw, solid: false)
      p.actor.pitch = 0_f32
    end

    # Clears a lot beside the road between `s0` and `s1` on `side` for the
    # yard: stalls, props, standing people and parked vehicles go.
    def clear_lot(s0 : Float64, s1 : Float64, side : Int32) : Nil
      inside = ->(s : Float64, lateral : Float64) { s0 < s < s1 && lateral * side > @road.half_width(s) - 2.5 }
      @spawns.clear
      @people.reject! do |p|
        next false if {:seated, :board, :dive, :fly}.includes?(p.state) || p.vehicle
        gone = inside.call(p.s, p.lateral) || p.crowd_of.try { |site| inside.call(site.s, site.side * 99.0) } || false
        release_person(p) if gone
        gone
      end
      @stalls.reject! do |site|
        gone = inside.call(site.s, site.side * 99.0)
        if gone
          site.actor.release(@physics)
          forget(site.actor)
        end
        gone
      end
      @props.reject! do |a|
        at, lateral = @road.project(a.position.x.to_f64, a.position.z.to_f64, @drive.s)
        gone = inside.call(at, lateral)
        if gone
          a.release(@physics)
          forget(a)
          @prop_s.delete(G.cache_key(a))
        end
        gone
      end
      @traffic.reject! do |t|
        gone = t.parked && inside.call(t.s, t.lateral)
        if gone
          t.riders.each { |r| release_person(r); @people.delete(r) }
          t.actor.release(@physics)
          forget(t.actor)
        end
        gone
      end
    end

    # Rolls the town's dice afresh from `seed` (the run's own, once play
    # leaves the home stretch behind).
    def reseed(seed : Int32) : Nil
      @dice = Dice.new(seed &* 31 &+ 5)
      @planner.reseed(Dice.new(seed &* 17 &+ 3))
    end

    # Lets go of everything placed or planned from `from` on, where the road
    # is about to be laid out again (a home stretch spliced in ahead), and
    # rolls the town's dice afresh from `seed`: the home stretch is peopled
    # the same way every time. Moving traffic drives on.
    def replan(from : Float64, seed : Int32) : Nil
      @dice = Dice.new(seed &* 31 &+ 5)
      @planner.replan(from, Dice.new(seed &* 17 &+ 3))
      @spawns.clear
      @people.reject! do |p|
        gone = p.s >= from && !{:seated, :board, :dive, :fly}.includes?(p.state) && p.vehicle.nil?
        release_person(p) if gone
        gone
      end
      @traffic.reject! do |t|
        gone = t.parked && t.s >= from
        if gone
          t.riders.each { |r| release_person(r); @people.delete(r) }
          t.actor.release(@physics)
          forget(t.actor)
        end
        gone
      end
      @stalls.reject! do |site|
        gone = site.s >= from
        if gone
          site.people.each { |r| release_person(r); @people.delete(r) }
          site.actor.release(@physics)
          forget(site.actor)
        end
        gone
      end
      @props.reject! do |a|
        gone = (@prop_s[G.cache_key(a)]? || distance_s(a.position)) >= from
        if gone
          a.release(@physics)
          forget(a)
          @prop_s.delete(G.cache_key(a))
        end
        gone
      end
    end

    # Counts of everything the town keeps, for leak checks (JEEPNEY_BENCH).
    def census : String
      "people=#{@people.size} traffic=#{@traffic.size} stalls=#{@stalls.size} props=#{@props.size} broken=#{@broken.size} " \
      "owners=#{@body_owner.size} markers=#{@marker_entities.size} pins=#{@door_pins.size} chevrons=#{@chevrons.size} " \
      "spawns=#{@spawns.size} pending=#{@pending.size} targets=#{@targets.size} zones=#{@planner.zones.size} hails=#{@planner.hails.size} " \
      "bodies=#{total_bodies} prop_s=#{@prop_s.size} broken_s=#{@broken_s.size}"
    end

    def seats_taken : Int32
      @aboard.count(&.itself)
    end

    def full? : Bool
      seats_taken >= SEATS
    end

    def riders : Array(Person)
      @aboard.compact
    end

    # --- Streaming -----------------------------------------------------------

    # Spawning is queued and time-sliced across frames: segments are built well
    # ahead of the jeepney, so spreading their population avoids frame spikes.
    @spawns = Deque(Proc(Nil)).new
    SPAWN_BUDGET = 2.0

    # Plans a segment's pickups and drop-offs. Call it for each segment before
    # populating the one behind it.
    def plan(segment : Segment) : Nil
      @planner.plan(segment)
    end

    def populate(segment : Segment) : Nil
      segment.intersections.each do |site|
        next if @intersections.any? { |i| (i.s - site.s).abs < 4.0 }
        entity = @world.create(@root)
        inter = Intersection.new(site, @dice.sign.to_i, @dice.range(0.0, 12.0).to_f64, entity)
        apply_intersection_lights(inter, :main_green)
        @intersections << inter
      end
      segment.spots.each do |spot|
        next if spot.s < 30
        next unless @planner.pavement_clear?(spot.s, spot.side, spot.kind == :vendor ? 2.0 : 0.0)
        @spawns << -> do
          crowded = @people.size > 130
          if spot.kind == :vendor && !@location.makati? && @dice.chance?(crowded ? 0.3 : 0.7)
            spawn_stall(spot)
          elsif !crowded && @dice.chance?(0.5)
            spawn_walker(spot)
          elsif @dice.chance?(0.5)
            spawn_prop(spot)
          end
          nil
        end
      end
      # Parked vehicles nose-to-tail along the curb.
      s = segment.start_s + @dice.range(3, 12)
      while s < segment.start_s + Segment::LENGTH
        side = @dice.sign.to_i
        # Nothing parks along the yard's side of the road on the way up to it
        # either: the jeepney drives along that curb and backs in.
        lot = segment.lot.try { |(a, b, lot_side)| lot_side == side && a - 70 < s < b + 30 } || false
        near_inter = segment.intersections.any? { |site| (site.s - s).abs < 12.0 }
        park_p = @location.makati? ? 0.16 : 0.35
        if s > 40 && @dice.chance?(park_p) && @planner.parking_clear?(s, side, 3.0) && !lot && !near_inter
          at = s
          @spawns << -> { spawn_traffic(at, side * (@road.half_width(at) - (@location.makati? ? 1.15 : 0.7)), 0, parked: true); nil }
        end
        s += @dice.range(6, 14)
      end
      assign_destinations(segment)
    end

    private def run_spawns : Nil
      started = Time.instant
      while proc = @spawns.shift?
        proc.call
        break if (Time.instant - started).total_milliseconds > SPAWN_BUDGET
      end
    end

    # Runs every queued segment spawn at once (used before staging a scripted
    # set piece on a stretch of road so nothing pops in on top of it later).
    def flush_spawns : Nil
      while proc = @spawns.shift?
        proc.call
      end
    end

    # Clears ambient stalls, props and parked vehicles along both sides of
    # `s0..s1` before staging a scripted scene there.
    private def clear_stretch(s0 : Float64, s1 : Float64) : Nil
      @people.reject! do |p|
        next false unless site = p.crowd_of
        gone = s0 < site.s < s1
        release_person(p) if gone
        gone
      end
      @stalls.reject! do |site|
        gone = s0 < site.s < s1
        if gone
          site.actor.release(@physics)
          forget(site.actor)
        end
        gone
      end
      @props.reject! do |a|
        at = @prop_s[G.cache_key(a)]? || distance_s(a.position)
        gone = s0 < at < s1
        if gone
          a.release(@physics)
          forget(a)
          @prop_s.delete(G.cache_key(a))
        end
        gone
      end
      @traffic.reject! do |t|
        gone = t.parked && s0 < t.s < s1
        if gone
          t.riders.each { |r| release_person(r); @people.delete(r) }
          t.actor.release(@physics)
          forget(t.actor)
        end
        gone
      end
    end

    def depopulate(before : Float64) : Nil
      @planner.forget(before)
      @people.reject! do |p|
        gone = p.s < before && !{:seated, :board, :dive, :fly}.includes?(p.state) && p.vehicle.nil?
        release_person(p) if gone
        gone
      end
      @traffic.reject! do |t|
        gone = t.s < before - 20 || t.s > @drive.s + 600
        if gone
          t.riders.each { |r| release_person(r); @people.delete(r) }
          t.actor.release(@physics)
          forget(t.actor)
        end
        gone
      end
      @intersections.reject! do |inter|
        gone = inter.s < before - 20
        inter.entity.kill! if gone
        gone
      end
      @cross_cars.reject! do |cc|
        gone = cc.s < before - 20 || cc.lateral.abs > 38.0
        if gone
          cc.actor.release(@physics)
          forget(cc.actor)
        end
        gone
      end
      @stalls.reject! do |site|
        gone = site.s < before
        if gone
          site.people.each { |r| release_person(r); @people.delete(r) }
          site.actor.release(@physics)
          forget(site.actor)
        end
        gone
      end
      # Props remember where along the road they were placed: projecting a
      # far-behind position from the jeepney's own s is unreliable.
      @props.reject! do |a|
        gone = (@prop_s[G.cache_key(a)]? || distance_s(a.position)) < before
        if gone
          a.release(@physics)
          forget(a)
          @prop_s.delete(G.cache_key(a))
        end
        gone
      end
      @broken.reject! do |(actor, person)|
        gone = person.nil? && (@broken_s[G.cache_key(actor)]? || distance_s(actor.position)) < before
        if gone
          actor.release(@physics) unless actor.intact?
          @broken_s.delete(G.cache_key(actor))
        end
        gone
      end
    end

    private def distance_s(p : V) : Float64
      @road.project(p.x.to_f64, p.z.to_f64, @drive.s).first
    end

    # --- Spawning ------------------------------------------------------------

    private def person_actor(look : Look, bp : Blueprint, position : V, yaw : Float32, container = @root, solid = true) : Actor
      Actor.new(bp, Kind::Person, @world, container, @physics, position, yaw, solid: solid)
    end

    private def new_person(look : Look, state : Symbol, s : Float64, lateral : Float64, yaw : Float32) : Person
      bp = People.blueprint(look)
      position = @road.surface(s, lateral)
      actor = person_actor(look, bp, position, yaw)
      person = Person.new(look, bp, actor, state, s, lateral)
      person.yaw = yaw
      person.phase = @dice.float * 10
      register(actor, :person, person.id)
      @people << person
      person
    end

    private def spawn_walker(spot : Spot) : Nil
      look = People.local(@dice)
      lateral = spot.lateral + spot.side * @dice.range(0, 0.6)
      state = @dice.chance?(0.55) ? :walk : (@dice.chance?(0.5) ? :stand : :chat)
      dir = @dice.sign.to_f
      heading = @road.at(spot.s).heading + (dir > 0 ? 0.0 : ::Math::PI)
      p = new_person(look, state, spot.s, lateral, heading.to_f32)
      p.dir = dir
      p.speed = @dice.range(0.9, 1.6)
      p.home_state = state
      p.yaw = state == :walk ? heading.to_f32 : (@road.at(spot.s).heading + spot.side * ::Math::PI / 2 * -1).to_f32 + @dice.range(-0.6, 0.6)
    end

    private def spawn_stall(spot : Spot, design : StallDesign = Library.stall(@dice)) : Nil
      lateral = spot.side * (@road.half_width(spot.s) + 0.8 + design.footprint.z)
      position = @road.surface(spot.s, lateral)
      # Face the road.
      yaw = (@road.at(spot.s).heading + (spot.side > 0 ? -::Math::PI / 2 : ::Math::PI / 2)).to_f32
      actor = Actor.new(design.blueprint, Kind::Stall, @world, @root, @physics, position, yaw, movable: false)
      site = StallSite.new(design, actor, spot.s, spot.side)
      register(actor, :stall, site.id)
      @stalls << site
      place = ->(seat : Seat, state : Symbol) do
        local = JeepneyJam.yaw(yaw).rotate(seat.position)
        world = position + local
        s, lat = @road.project(world.x.to_f64, world.z.to_f64, spot.s)
        person = new_person(People.local(@dice), state, s, lat, yaw + seat.yaw)
        person.anchor = JeepneyJam.v(world.x, @road.surface_height(s, lat), world.z)
        person.crowd_of = site
        person.home_state = state
        site.people << person
      end
      place.call(design.vendor, :vend)
      design.crowd.each { |seat| place.call(seat, @dice.chance?(0.5) ? :chat : :stand) if @dice.chance?(0.8) }
    end

    private def spawn_prop(spot : Spot, design : PropDesign = (@location.barangay? && @dice.chance?(0.2)) ? Library.critter(@dice) : Library.prop(@dice, @location),
                           lateral : Float64? = nil) : Nil
      lateral ||= spot.side * (@road.half_width(spot.s) + 1.4)
      position = @road.surface(spot.s, lateral)
      yaw = @dice.range(-3.1, 3.1)
      actor = Actor.new(design.blueprint, Kind::Prop, @world, @root, @physics, position, yaw, movable: false)
      @props << actor
      @prop_s[G.cache_key(actor)] = spot.s
      register(actor, :prop, actor.object_id)
    end

    def spawn_traffic(s : Float64, lateral : Float64, direction : Int32, parked = false, design : VehicleDesign? = nil) : Traffic
      design ||= Library.vehicle(@dice, @location)
      heading = @road.at(s).heading + (direction < 0 ? ::Math::PI : 0.0)
      position = @road.point(s, lateral)
      actor = Actor.new(design.blueprint, Kind::Vehicle, @world, @root, @physics, position, heading.to_f32, movable: !parked)
      speed = parked ? 0.0 : @dice.range(design.speed.begin, design.speed.end).to_f
      t = Traffic.new(design, actor, s, lateral, speed, direction)
      t.parked = parked
      register(actor, :traffic, t.id)
      @traffic << t
      design.seats.each_with_index do |seat, i|
        next if parked && (i > 0 || @dice.chance?(0.6))
        next if i > 0 && @dice.chance?(0.3)
        look = People.local(@dice)
        pose = seat.pose
        p = new_person(look, :ride, s, lateral, heading.to_f32 + seat.yaw)
        p.vehicle = t
        p.seat = seat
        p.home_state = pose
        t.riders << p
      end
      t
    end

    private def spawn_hailer(s : Float64, side : Int32, value : Int32, role : Role) : Person
      lateral = side * (@road.half_width(s) + 0.45)
      look = role.local? ? People.local(@dice) : People.special(role, @dice)
      facing = (@road.at(s).heading + (side > 0 ? -::Math::PI / 2 : ::Math::PI / 2)).to_f32
      p = new_person(look, :hail, s, lateral, facing)
      p.fare = Fare.new(value, role, scale: @location.fare_scale)
      p.home_state = :hail
      badge(p)
      p
    end

    # Spawns planned hailers as the jeepney comes within range.
    @husband : Person? = nil

    private def maybe_spawn_hailers : Nil
      while (hail = @planner.hails.first?) && hail.s < @drive.s + 140
        break if @scripted && hail.s > @drive.s + 60
        @planner.hails.shift
        next if hail.s < @drive.s + 60 || @scripted
        p = spawn_hailer(hail.s, hail.side, hail.value, hail.role)
        if hail.role.husband?
          @husband = p
        elsif hail.role.wife? && (h = @husband)
          h.partner = p
          p.partner = h
          drop_badge(p)
          @husband = nil
        end
      end
    end

    # While the jeepney backs into the yard or pulls out of it, the traffic
    # around it stops and waits, and no more comes along.
    property? manoeuvring = false

    # A stretch of pavement (from, to) on one side that walkers keep out of
    # while the jeepney crosses it.
    property keep_off : Tuple(Float64, Float64)? = nil
    property keep_off_side : Int32? = nil

    # Lets oncoming traffic past `from` go (out of sight ahead), so none
    # meets the jeepney in the lane it takes to its yard.
    def clear_oncoming(from : Float64) : Nil
      @traffic.reject! do |t|
        gone = !t.parked && t.direction < 0 && t.s > from
        if gone
          t.riders.each { |r| release_person(r); @people.delete(r) }
          t.actor.release(@physics)
          forget(t.actor)
        end
        gone
      end
    end

    # Whether `t` is coming up on the jeepney close enough to wait for it.
    private def waiting?(t : Traffic) : Bool
      ahead = (t.s - @drive.s) * t.direction
      -45 < ahead < -6 || (t.direction < 0 && -6 <= ahead < 0)
    end

    # Keeps traffic flowing: same-direction vehicles ahead and oncoming ones.
    private def maybe_spawn_traffic : Nil
      return if @manoeuvring
      moving = @traffic.count { |t| !t.parked && t.actor.intact? }
      max_moving = @location.makati? ? 16 : 16
      return if moving > max_moving
      ahead = @drive.s + @dice.range(110, 190)
      hw = @road.half_width(ahead)
      two_way = @location.oncoming? || @difficulty.oncoming?
      if @location.makati?
        dir = @dice.chance?(0.5) ? -1 : 1
        spawn_s = ahead + (dir < 0 ? 60.0 : 0.0)
        lane_sign = dir > 0 ? -1.0 : 1.0
        outer_lat = lane_sign * (hw * 0.72 + @dice.range(-0.35, 0.35)).clamp(4.4, hw - 1.35)
        inner_lat = lane_sign * (hw * 0.28 + @dice.range(-0.25, 0.25)).clamp(1.6, 2.5)
        lat = @dice.chance?(0.25) ? inner_lat : outer_lat
        return if @traffic.any? { |o| o.actor.intact? && (o.s - spawn_s).abs < 16.0 && (o.lateral - lat).abs < 2.2 }
        spawn_traffic(spawn_s, lat, dir)
      elsif two_way && @dice.chance?(0.5)
        spawn_traffic(ahead + 60, @dice.range(0.9, hw - 0.9), -1)
      else
        lane = two_way ? @dice.range(-hw + 0.9, -0.7) : @dice.range(-hw + 0.9, hw - 0.9)
        spawn_traffic(ahead, lane, 1)
      end
    end

    # --- Markers ---------------------------------------------------------------

    private def badge(p : Person) : Nil
      return unless fare = p.fare
      e = @world.create(@root)
      e << S::Billboard3D.new(upright: true)
      e << S::Drawables3D.new(Markers.coins(fare.coins, p.role))
      ring = @world.create(@root)
      @marker_entities[p.id] = e
      @marker_entities[p.id &+ 1_000_000_000_u64] = ring
    end

    private def drop_badge(p : Person) : Nil
      @marker_entities.delete(p.id).try(&.kill!)
      @marker_entities.delete(p.id &+ 1_000_000_000_u64).try(&.kill!)
    end

    private def update_markers(t : Float64) : Nil
      @people.each do |p|
        next unless badge = @marker_entities[p.id]?
        ring = @marker_entities[p.id &+ 1_000_000_000_u64]
        if p.state == :hail
          head = p.actor.position + JeepneyJam.v(0, 2.3 + ::Math.sin(t * 4 + p.phase) * 0.12, 0)
          badge << S::Transform3D.new(position: head, scale: JeepneyJam.v(1.15, 1.15, 1.15))
          d = horizontal(p.actor.position, @drive.rear)
          if d < 60
            full = full?
            ring << S::Transform3D.new(position: JeepneyJam.v(p.actor.position.x, 0.03, p.actor.position.z))
            ring << S::Drawables3D.new([G::Draw3D.new(Markers::INNER, material: full ? Markers::GREY : Markers::RED),
                                        G::Draw3D.new(Markers::BAND, material: full ? Markers::GREY : Markers::GREEN),
                                        G::Draw3D.new(Markers::BORDER, material: Markers::EDGE)])
          else
            ring.delete(S::Drawables3D) if ring[S::Drawables3D]?
          end
        else
          drop_badge(p)
        end
      end
    end

    # Destination pins and drop-zone chevrons for every fare aboard.
    private def update_pins(t : Float64) : Nil
      wanted = riders.compact_map(&.fare.try(&.destination)).uniq
      @door_pins.reject! do |door, e|
        stale = !wanted.includes?(door)
        e.kill! if stale
        stale
      end
      @chevrons.reject! do |door, e|
        stale = !wanted.includes?(door)
        e.kill! if stale
        stale
      end
      wanted.each do |door|
        pin = @door_pins[door] ||= begin
          e = @world.create(@root)
          e << S::Drawables3D.new(Markers.pin)
          e
        end
        pin << S::Transform3D.new(position: door.position + JeepneyJam.v(0, 3.4 + ::Math.sin(t * 5) * 0.25, 0),
          orientation: JeepneyJam.yaw(t * 2.2))
        @chevrons[door] ||= chevrons(door)
      end
    end

    private def chevrons(door : Doorway) : Garnet::Entity
      e = @world.create(@root)
      draws = [] of G::Draw3D
      s = door.s - DROP_ZONE
      while s < door.s + 1
        hw = @road.half_width(s)
        p = @road.point(s, door.side * (hw - 1.0), 0.02)
        heading = @road.at(s).heading.to_f32
        [-1, 1].each do |k|
          q = JeepneyJam.yaw(heading + k * 0.6_f32)
          offset = JeepneyJam.yaw(heading).rotate(JeepneyJam.v(k * 0.32, 0, 0))
          draws << G::Draw3D.new(Shapes.mesh(:box), M::Transform3D.new(p + offset, q, JeepneyJam.v(0.22, 0.01, 0.9)).matrix, material: Markers::STRIPE)
        end
        s += 2.5
      end
      e << S::Drawables3D.new(draws)
      e
    end

    # --- Destinations --------------------------------------------------------

    def assign_destinations(segment : Segment) : Nil
      @pending.reject! do |fare|
        next false unless (fare_target = @targets[fare]?)
        target_s, side = fare_target
        next false unless target_s < segment.start_s + Segment::LENGTH
        open = segment.doorways.select { |d| d.fare && !d.claimed }
        open = segment.doorways.reject(&.claimed) if open.empty?
        door = open.select { |d| d.side == side }.min_by? { |d| (d.s - target_s).abs } ||
               open.min_by? { |d| (d.s - target_s).abs }
        next false unless door
        door.claimed = true
        assign(fare, door)
        @targets.delete(fare)
        true
      end
    end

    @targets = {} of Fare => Tuple(Float64, Int32)
    @segments_ref : Hash(Int64, Segment)? = nil

    def segments=(segments : Hash(Int64, Segment)) : Nil
      @segments_ref = segments
    end

    private def assign(fare : Fare, door : Doorway) : Nil
      fare.destination = door
      if partner = fare.partner
        partner.destination = door unless partner.destination
      end
    end

    private def choose_destination(fare : Fare) : Nil
      if (partner = fare.partner) && (door = partner.destination)
        fare.destination = door
        return
      end
      target = @short_trips ? @drive.s + @dice.range(85, 115) : @drive.s + Fare.distance(fare.base_value, @dice)
      side = @dice.sign.to_i
      @targets[fare] = {target, side}
      @pending << fare
      if segments = @segments_ref
        segments.each_value { |segment| assign_destinations(segment) if segment.start_s + Segment::LENGTH > target }
      end
    end

    # --- Simulation ------------------------------------------------------------

    # A nearby vendor calls out now and then.
    private def vendor_calls : Nil
      return unless @dice.chance?(0.006)
      site = @stalls.find { |q| q.actor.intact? && q.design.call != :none && (q.s - @drive.s).abs < 35 }
      @happenings << Happening.new(:call, site.actor.position, 0, site.design.call.to_s) if site
    end

    PROFILE = !ENV["JEEPNEY_PROFILE"]?.nil?

    def step(dt : Float64, t : Float64) : Nil
      @happenings.clear
      marks = PROFILE ? [Time.instant] : nil
      run_spawns
      marks.try(&.<<(Time.instant))
      vendor_calls
      maybe_spawn_hailers
      maybe_spawn_traffic
      update_panic(dt)
      marks.try(&.<<(Time.instant))
      update_traffic(dt)
      update_intersections(dt)
      marks.try(&.<<(Time.instant))
      update_people(dt, t)
      marks.try(&.<<(Time.instant))
      update_seating(dt)
      update_dial(dt)
      update_broken(dt)
      marks.try(&.<<(Time.instant))
      update_markers(t)
      update_pins(t)
      if m = marks
        m << Time.instant
        if (m.last - m.first).total_milliseconds > 6
          parts = m.each_cons(2).map { |(a, b)| (b - a).total_milliseconds.round(1) }.to_a
          STDERR.puts "town spawns=#{parts[0]} misc=#{parts[1]} traffic=#{parts[2]} people=#{parts[3]} broken=#{parts[4]} markers=#{parts[5]} " \
                      "people=#{@people.size} broken=#{@broken.size} bodies=#{total_bodies} spawns_left=#{@spawns.size}"
        end
      end
    end

    # Runs after the physics step: reacts to contacts and syncs debris.
    def after_physics(dt : Float64) : Nil
      @physics.contacts.each do |contact|
        next unless contact.began?
        a, b = contact.first, contact.second
        next unless @physics.alive?(a) && @physics.alive?(b)
        if a == @jeep_body || b == @jeep_body
          other = a == @jeep_body ? b : a
          if owner = @body_owner[other]?
            jeep_hit(owner, contact)
          end
        else
          chain(a, b)
          chain(b, a)
        end
      end
      @broken.each { |(actor, _)| actor.sync(@physics) }
    end

    HIT_LOG = !ENV["JEEPNEY_HIT_LOG"]?.nil?

    private def jeep_hit(owner : Tuple(Symbol, UInt64), contact : P::Contact) : Nil
      kind, id = owner
      if HIT_LOG
        s, lat = @road.project(contact.point.x.to_f64, contact.point.z.to_f64, @drive.s)
        what = kind == :person ? @people.find { |q| q.id == id }.try(&.state) : (kind == :traffic ? @traffic.find { |q| q.id == id }.try { |t| "#{t.parked ? :parked : (t.direction > 0 ? :same : :oncoming)} #{t.design.kind} at=#{t.lateral.round(2)} target=#{t.target_lateral.round(2)} hold=#{t.hold.round(2)} w=#{t.design.width} speed=#{t.speed.round(1)}" } : nil)
        STDERR.puts "HIT #{kind} #{what} s=#{s.round(1)} lat=#{lat.round(2)} hw=#{@road.half_width(s).round(2)} front=#{@drive.lateral.round(2)} " \
                    "slip=#{@drive.slip.round(2)} swing=#{@drive.swing.round(1)} drift=#{@drive.drifting?} dial=#{!@dial.nil?}"
      end
      velocity = @drive.velocity
      away = @drive.left * (@drive.slip_rate > 0 ? -1_f32 : 1_f32)
      case kind
      when :person
        return unless p = @people.find { |q| q.id == id }
        return if {:dive, :fly, :seated, :board, :ragdoll, :getup}.includes?(p.state)
        if p.state == :hail
          @ledger.miss_dive
        end
        hit_person(p, velocity * 0.9_f32 + JeepneyJam.v(0, 9.5, 0) + side_kick(p.actor.position) * 3_f32, charge: true)
      when :traffic
        imp_tag = @location.impact_scale > 1.2 ? 2 : 1
        return unless t = @traffic.find { |q| q.id == id }
        return unless t.actor.intact?
        charge(t.id, false, t.actor.position)
        t.actor.velocity = t.actor.velocity + velocity * 0.2_f32
        smash(t.actor, velocity * 0.95_f32 + JeepneyJam.v(0, 7.5, 0) + side_kick(t.actor.position) * 4_f32,
          JeepneyJam.v(@dice.range(-6, 6), @dice.range(-8, 8), @dice.range(-6, 6)), nil)
        t.riders.each { |r| hit_person(r, velocity * 1.05_f32 + JeepneyJam.v(0, 11, 0) + side_kick(r.actor.position) * 3_f32, charge: true) }
        t.riders.each { |r| r.vehicle = nil }
        t.riders.clear
        @happenings << Happening.new(:crash, t.actor.position, imp_tag, "KRASH!")
      when :cross_car
        imp_tag = @location.impact_scale > 1.2 ? 2 : 1
        return unless cc = @cross_cars.find { |q| q.id == id }
        return unless cc.actor.intact?
        charge(cc.id, false, cc.actor.position)
        smash(cc.actor, velocity * 0.95_f32 + JeepneyJam.v(0, 8.0, 0) + side_kick(cc.actor.position) * 4.5_f32,
          JeepneyJam.v(@dice.range(-6, 6), @dice.range(-8, 8), @dice.range(-6, 6)), nil)
        @happenings << Happening.new(:crash, cc.actor.position, imp_tag, "KRASH!")
      when :stall
        imp_tag = @location.impact_scale > 1.2 ? 2 : 1
        return unless site = @stalls.find { |q| q.id == id }
        return unless site.actor.intact?
        charge(site.id, false, site.actor.position)
        smash(site.actor, velocity * 0.8_f32 + JeepneyJam.v(0, 8, 0) + side_kick(site.actor.position) * 3_f32,
          JeepneyJam.v(@dice.range(-8, 8), @dice.range(-8, 8), @dice.range(-8, 8)), nil)
        @happenings << Happening.new(:smash, site.actor.position, imp_tag, "BLAG!")
        site.people.each do |r|
          r.crowd_of = nil
          r.state = :walk if r.state == :vend || r.state == :chat || r.state == :stand
          r.home_state = :walk
        end
      when :prop
        imp_tag = @location.impact_scale > 1.2 ? 2 : 1
        return unless actor = @props.find { |q| q.object_id == id }
        return unless actor.intact?
        charge(id, false, actor.position)
        smash(actor, velocity * 0.85_f32 + JeepneyJam.v(0, 6, 0) + side_kick(actor.position) * 3_f32,
          JeepneyJam.v(@dice.range(-9, 9), @dice.range(-9, 9), @dice.range(-9, 9)), nil)
        @happenings << Happening.new(:bonk, actor.position, imp_tag, "BONK!")
      end
      @happenings << Happening.new(:impact, contact.point, 0)
    end

    # Flying debris that slams into intact things knocks them over too, free of charge.
    private def chain(debris : P::Body, other : P::Body) : Nil
      return if @body_owner.has_key?(debris)
      return unless owner = @body_owner[other]?
      speed = @physics.velocity(debris)
      return unless speed.x.abs + speed.y.abs + speed.z.abs > 6
      kind, id = owner
      kick = speed * 0.6_f32 + JeepneyJam.v(0, 4, 0)
      case kind
      when :person
        if p = @people.find { |q| q.id == id }
          hit_person(p, kick, charge: false) unless {:dive, :fly, :seated, :board, :ragdoll, :getup}.includes?(p.state)
        end
      when :traffic
        if (t = @traffic.find { |q| q.id == id }) && t.actor.intact?
          smash(t.actor, kick, JeepneyJam.v(2, 4, 2), nil)
          t.riders.each { |r| hit_person(r, kick + JeepneyJam.v(0, 4, 0), charge: false); r.vehicle = nil }
          t.riders.clear
        end
      when :prop
        if (actor = @props.find { |q| q.object_id == id }) && actor.intact?
          smash(actor, kick, JeepneyJam.v(3, 3, 3), nil)
        end
      end
    end

    private def side_kick(position : V) : V
      d = position - @drive.center
      lateral = d.x * @drive.left.x + d.z * @drive.left.z
      @drive.left * (lateral >= 0 ? 1_f32 : -1_f32)
    end

    private def charge(id : UInt64, person : Bool, position : V) : Nil
      amt = @location.hit_charge
      if @ledger.hit(id, amt)
        riders.each do |r|
          next unless fare = r.fare
          was_peaceful = fare.peaceful
          fare.witness(person)
          @happenings << Happening.new(:gasp, @drive.rear) if was_peaceful && !fare.peaceful
          @happenings << Happening.new(:oorah, @drive.rear) if fare.role.veteran? && fare.carnage % 4 == 1
        end
        @happenings << Happening.new(:charge, position, -amt)
      end
    end

    def hit_person(p : Person, kick : V, *, charge : Bool) : Nil
      p.state = :ragdoll
      p.time = 0.0
      drop_badge(p)
      if charge
        charge(p.id, true, p.actor.position)
        @ledger.bowl if p.fare
      end
      smash(p.actor, kick, JeepneyJam.v(@dice.range(-9, 9), @dice.range(-5, 5), @dice.range(-9, 9)), p)
      @happenings << Happening.new(:ouch, p.actor.position, 0, @dice.pick(["ARAY!", "WAAH!", "OOF!", "ARAY KO!"]))
    end

    private def smash(actor : Actor, kick : V, spin : V, person : Person?) : Nil
      forget(actor)
      actor.shatter(@world, @physics, kick, spin)
      @broken << {actor, person}
      @broken_s[G.cache_key(actor)] = @drive.s
      while total_bodies > @max_bodies
        victim = @broken.find { |(a, p)| p.nil? } || break
        victim[0].release(@physics)
        @broken.delete(victim)
        @broken_s.delete(G.cache_key(victim[0]))
      end
    end

    private def total_bodies : Int32
      @broken.sum { |(a, _)| a.bodies.size }
    end

    private def register(actor : Actor, kind : Symbol, id : UInt64) : Nil
      if body = actor.body
        @body_owner[body] = {kind, id}
      end
    end

    private def forget(actor : Actor) : Nil
      if body = actor.body
        @body_owner.delete(body)
      end
    end

    private def release_person(p : Person) : Nil
      drop_badge(p)
      if fare = p.fare
        @pending.delete(fare)
        @targets.delete(fare)
      end
      if body = p.actor.body
        @body_owner.delete(body)
      end
      @broken.reject! { |(a, _)| a.same?(p.actor) }
      @broken_s.delete(G.cache_key(p.actor))
      p.actor.release(@physics)
    end

    private def horizontal(a : V, b : V) : Float64
      ::Math.sqrt(((a.x - b.x) ** 2 + (a.z - b.z) ** 2).to_f64)
    end

    # Honking startles nearby traffic and cross-street cars so they scoot or brake.
    def on_honk : Nil
      jlat = @drive.lateral
      two_way = @location.oncoming? || @difficulty.oncoming?
      @traffic.each do |t|
        next unless t.actor.intact? && !t.parked
        ahead = t.s - @drive.s
        next unless -6.0 < ahead < 72.0
        hw = @road.half_width(t.s)
        half = t.design.width / 2
        lim = {hw - half - 0.25, 0.5}.max
        flee = if two_way
                 side_sign = t.direction > 0 ? -1.0 : 1.0
                 outer_opt = side_sign * lim
                 inner_opt = side_sign * (half + 0.4)
                 (outer_opt - jlat).abs >= (inner_opt - jlat).abs ? outer_opt : inner_opt
               else
                 flee_side = t.lateral > jlat + 0.35 ? 1.0 : (t.lateral < jlat - 0.35 ? -1.0 : ((lim - jlat) >= (jlat + lim) ? 1.0 : -1.0))
                 flee_side * lim
               end
        t.flee_lateral = flee
        t.target_lateral = flee
        t.startled = 2.6
      end
      @cross_cars.each do |cc|
        next unless cc.actor.intact?
        ahead = cc.s - @drive.s
        next unless -4.0 < ahead < 58.0
        to_jeep = (jlat - cc.lateral) * cc.dir
        if to_jeep > 2.2 && to_jeep < 16.0
          cc.startled = 1.65
          cc.brake = true
        elsif to_jeep <= 2.2 && to_jeep > -5.5
          cc.startled = 1.35
          cc.brake = false
          cc.speed = {cc.speed, 17.5}.max
        end
      end
    end

    # Updates Makati signalized traffic lights and cross-street traffic.
    private def apply_intersection_lights(inter : Intersection, state : Symbol) : Nil
      return if inter.drawn_state == state
      inter.drawn_state = state
      r_mat = state == :cross_green ? Markers::SIG_RED : Markers::SIG_OFF
      y_mat = state == :main_yellow ? Markers::SIG_YEL : Markers::SIG_OFF
      g_mat = state == :main_green ? Markers::SIG_GRN : Markers::SIG_OFF
      draws = [] of G::Draw3D
      inter.site.heads.each do |center|
        { {0.36_f32, r_mat}, {0.0_f32, y_mat}, {-0.36_f32, g_mat} }.each do |(dy, mat)|
          draws << G::Draw3D.new(Shapes.mesh(:sphere),
            M::Transform3D.new(center + JeepneyJam.v(0, dy, 0), Q.new, JeepneyJam.v(0.28, 0.28, 0.28)).matrix,
            material: mat)
        end
      end
      inter.entity << S::Drawables3D.new(draws)
    end

    private def spawn_cross_car(inter : Intersection) : Nil
      design = Library.vehicle(@dice, @location)
      hw = @road.half_width(inter.s)
      start_lat = -inter.dir * (hw + 14.0)
      lane_s = inter.s + (inter.dir > 0 ? -2.2 : 2.2)
      pos = @road.point(lane_s, start_lat)
      yaw = (@road.at(lane_s).heading + (inter.dir > 0 ? ::Math::PI / 2 : -::Math::PI / 2)).to_f32
      actor = Actor.new(design.blueprint, Kind::Vehicle, @world, @root, @physics, pos, yaw, movable: true)
      cc = CrossCar.new(design, actor, lane_s, start_lat, inter.dir, @dice.range(10.5, 14.5).to_f)
      register(actor, :cross_car, cc.id)
      @cross_cars << cc
    end

    private def update_intersections(dt : Float64) : Nil
      return if @intersections.empty? && @cross_cars.empty?
      @intersections.each do |inter|
        inter.cycle_t = (inter.cycle_t + dt) % 12.0
        state = if inter.cycle_t < 4.2
                  :main_green
                elsif inter.cycle_t < 5.4
                  :main_yellow
                else
                  :cross_green
                end
        inter.state = state
        apply_intersection_lights(inter, state)
        inter.spawn_cd = {inter.spawn_cd - dt, 0.0}.max
        ahead = inter.s - @drive.s
        if state == :cross_green && inter.spawn_cd <= 0.0 && !@manoeuvring && 22.0 < ahead < 140.0
          busy = @cross_cars.any? { |cc| cc.actor.intact? && (cc.s - inter.s).abs < 6.0 && cc.lateral.abs < 18.0 }
          unless busy
            spawn_cross_car(inter)
            inter.spawn_cd = @dice.range(2.6, 4.4).to_f
          end
        end
      end
      @cross_cars.each do |cc|
        next unless cc.actor.intact?
        cc.startled = {cc.startled - dt, 0.0}.max
        spd = cc.startled > 0.0 && cc.brake ? 0.0 : cc.speed
        cc.lateral += cc.dir * spd * dt
        pos = @road.point(cc.s, cc.lateral)
        yaw = (@road.at(cc.s).heading + (cc.dir > 0 ? ::Math::PI / 2 : -::Math::PI / 2)).to_f32
        cc.actor.move(@physics, pos, yaw, dt)
      end
    end

    # --- Traffic -----------------------------------------------------------------

    private def update_traffic(dt : Float64) : Nil
      @traffic.each do |t|
        next unless t.actor.intact?
        unless t.parked
          # Slow behind anything ahead in the same lane; oncoming riders play chicken.
          gap = 999.0
          @traffic.each do |o|
            next if o.same?(t) || !o.actor.intact?
            ds = (o.s - t.s) * t.direction
            gap = ds if ds > 0 && (o.lateral - t.lateral).abs < 1.3 && ds < gap
          end
          t.startled = {t.startled - dt, 0.0}.max
          make_way(t, dt)
          swerve(t) unless t.startled > 0.0
          if t.startled > 0.0
            t.target_lateral = t.flee_lateral
          end
          if @location.makati?
            hw = @road.half_width(t.s)
            half = t.design.width.to_f64 / 2.0
            outer_lim = {hw - half - 0.3, 1.8}.max
            inner_lim = half + 0.35
            t.target_lateral = t.direction > 0 ? t.target_lateral.clamp(-outer_lim, -inner_lim) : t.target_lateral.clamp(inner_lim, outer_lim)
          end
          if t.direction < 0
            ahead = (t.s - @drive.s)
            if ahead > 0 && ahead < 22 && (t.lateral - @drive.lateral).abs < 2.2 && !t.honked
              @happenings << Happening.new(:honk, t.actor.position, 0, t.design.horn.to_s)
              t.honked = true
            end
          else
            behind = @drive.s - t.s
            if behind > -18 && behind < 0 && (t.lateral - @drive.lateral).abs < 1.8 && !t.honked && @dice.chance?(0.02)
              @happenings << Happening.new(:honk, t.actor.position, 0, t.design.horn.to_s)
              t.honked = true
            end
          end
          speed = t.design.speed.end.to_f * (gap < 7 ? 0.2 : 1.0)
          speed = {speed, t.speed + 0.1}.min if gap > 7
          speed *= t.hold
          t.s += t.direction * {speed, 0.0}.max * dt
          # Drifting across the road at a limited rate: a jeepney closing fast
          # still catches a vehicle that is trying to get out of the way.
          rate = t.startled > 0.0 ? SWERVE_RATE * 2.8 : SWERVE_RATE
          step = (t.target_lateral - t.lateral) * (1 - ::Math.exp(-dt * (t.startled > 0.0 ? 6.5 : 2.5)))
          t.lateral += step.clamp(-rate * dt, rate * dt)
          wobble = ::Math.sin(t.s * 0.37 + t.id) * 0.15
          heading = @road.at(t.s).heading + (t.direction < 0 ? ::Math::PI : 0.0)
          position = @road.point(t.s, t.lateral + wobble)
          lean = (t.target_lateral - t.lateral) * 0.12
          t.actor.move(@physics, position, (heading - lean * t.direction).to_f32, dt)
        end
        t.riders.each do |r|
          seat = r.seat.not_nil!
          q = JeepneyJam.yaw(t.actor.yaw)
          r.actor.move(@physics, t.actor.position + q.rotate(seat.position) - JeepneyJam.v(0, seat_drop(r, seat.pose), 0), t.actor.yaw + seat.yaw, dt)
          r.s = t.s
        end
      end
    end

    # Where the jeepney will draw level with `t` and how many seconds away
    # that is, or nil when it is not closing on it.
    private def meeting(t : Traffic) : Tuple(Float64, Float64)?
      v = @drive.speed
      ahead = t.s - @drive.s
      moving = t.speed * t.hold
      if t.direction < 0
        return nil unless 0 < ahead < 110
        time = ahead / {v + moving, 1.0}.max
        {@drive.s + v * time, time}
      else
        closing = v - moving
        return nil unless 0 < ahead < 80 && closing > 1
        time = ahead / closing
        {t.s + moving * time, time}
      end
    end

    # Whether `t` at `lateral` would leave the jeepney no way past at `meet`,
    # counting the other traffic there by then and any pickup or drop-off
    # where the rear will be swinging out.
    private def blocks?(t : Traffic, lateral : Float64, meet : Float64, time : Float64) : Bool
      hw = @road.half_width(meet)
      half = t.design.width / 2 + 0.25
      spans = [{lateral - half, lateral + half}]
      @traffic.each do |o|
        next if o.same?(t) || !o.actor.intact?
        os = o.parked ? o.s : o.s + o.direction * o.speed * o.hold * time
        next if (os - meet).abs > o.design.length / 2 + 4.5
        h = o.design.width / 2 + 0.25
        spans << {o.target_lateral - h, o.target_lateral + h}
      end
      return true unless Planner.gap?(hw, spans)
      swing_bands(meet, hw).any? { |(a, b)| lateral + half > a && lateral - half < b }
    end

    # Lateral bands where the jeepney's rear will swing out near `s`: around
    # waiting hailers and the doorways of passengers aboard.
    private def swing_bands(s : Float64, hw : Float64) : Array(Tuple(Float64, Float64))
      bands = [] of Tuple(Float64, Float64)
      band = ->(side : Int32) do
        inner = side * (hw - Planner::SWING_BAND)
        bands << (side > 0 ? {inner, hw + 1} : {-hw - 1, inner})
      end
      @people.each do |p|
        next unless p.state == :hail
        band.call(p.lateral > 0 ? 1 : -1) if p.s + Planner::PICKUP_CURB.begin < s < p.s + Planner::PICKUP_CURB.end
      end
      @aboard.each do |r|
        next unless door = r.try(&.fare).try(&.destination)
        band.call(door.side) if door.s - DROP_ZONE - 2 < s < door.s + Planner::DROP_AFTER
      end
      bands
    end

    SWERVE_RATE = 1.5
    # How far ahead vehicles start keeping clear of the jeepney's line, and
    # inside what distance they no longer cut across in front of it.
    SWERVE_AHEAD = {1 => 80.0, -1 => 90.0}
    CROSS_LIMIT  = 50.0
    # Space kept between a vehicle and the jeepney's sides.
    SWERVE_MARGIN = 1.2

    # The lateral span the jeepney body covers, swung-out rear included.
    private def jeep_span : Tuple(Float64, Float64)
      rear = @drive.rear
      _, rear_lateral = @road.project(rear.x.to_f64, rear.z.to_f64, @drive.s - Drive::TO_REAR)
      low, high = {@drive.lateral, rear_lateral}.minmax
      {low - Drive::WIDTH / 2, high + Drive::WIDTH / 2}
    end

    # Whether moving `t` to `lateral` would cut across in front of the jeepney
    # when it is too close to do that safely.
    private def cuts_across?(t : Traffic, lateral : Float64) : Bool
      ahead = (t.s - @drive.s).abs
      return false if ahead > CROSS_LIMIT
      low, high = jeep_span
      center = (low + high) / 2
      (t.lateral - center) * (lateral - center) < 0
    end

    # Vehicles keep clear of the line the jeepney is holding, starting well
    # ahead, so a jeepney that nobody steers never runs into anything. They
    # stay on their own side of it once close, and give pickups and drop-offs
    # room when they can. Moving sideways at a limited rate, they cannot
    # escape a jeepney that suddenly swerves at them.
    private def swerve(t : Traffic) : Nil
      ahead = t.s - @drive.s
      return unless -Drive::LENGTH < ahead < SWERVE_AHEAD[t.direction]
      hw = @road.half_width(t.s)
      half = t.design.width / 2
      limit = hw - half - 0.3
      low, high = jeep_span
      clearance = half + SWERVE_MARGIN
      bands = swing_bands(t.s, hw)
      spans = [{low, high}]
      if ahead <= CROSS_LIMIT
        # Too close to cross over: wall off the jeepney's far side.
        spans << (t.lateral >= (low + high) / 2 ? {-hw - 5, high} : {low, hw + 5})
      end
      t.target_lateral = Planner.free_point(t.target_lateral, limit, spans + bands, clearance) ||
                         Planner.free_point(t.target_lateral, limit, spans, clearance) ||
                         (t.lateral >= (low + high) / 2 ? limit : -limit)
    end

    # Moving traffic makes way so there is always a route past: it keeps its
    # lane if that leaves room, otherwise pulls in to its curb, and oncoming
    # traffic that still can't leave room stops and waits.
    private def make_way(t : Traffic, dt : Float64) : Nil
      t.yielding = false
      if @manoeuvring && waiting?(t)
        t.yielding = true
        t.hold += (0.0 - t.hold) * (1 - ::Math.exp(-dt * 4.0))
        return
      end
      if meet = meeting(t)
        s, time = meet
        hw = @road.half_width(s)
        curb = (hw - t.design.width / 2 - 0.35) * (t.direction < 0 ? 1 : -1)
        if blocks?(t, t.target_lateral, s, time) && !cuts_across?(t, curb)
          if !blocks?(t, curb, s, time)
            t.target_lateral = curb
          elsif t.direction < 0
            # Oncoming and still no room: pull in and wait.
            t.target_lateral = curb
            t.yielding = true
          end
        end
      end
      rate = t.yielding ? 4.0 : 1.5
      t.hold += ((t.yielding ? 0.0 : 1.0) - t.hold) * (1 - ::Math.exp(-dt * rate))
    end

    private def seat_drop(p : Person, pose : Symbol) : Float32
      hip = 0.86_f32 * p.look.height
      pose == :stand ? 0_f32 : hip - 0.12_f32
    end

    # --- People --------------------------------------------------------------

    private def update_people(dt : Float64, t : Float64) : Nil
      rear = @drive.rear
      @people.each do |p|
        p.time += dt
        case p.state
        when :walk
          if (zone = @keep_off) && (side = @keep_off_side) && p.lateral * side > 0
            a, b = zone
            ahead = p.s + p.dir * 1.5
            # Turn back rather than walk into the jeepney's way, and step out
            # of it the nearer way when already in it.
            if a < p.s < b
              p.dir = p.s - a < b - p.s ? -1.0 : 1.0
            elsif a < ahead < b
              p.dir = -p.dir
            end
          end
          p.s += p.dir * p.speed * dt
          heading = @road.at(p.s).heading + (p.dir > 0 ? 0.0 : ::Math::PI)
          position = @road.surface(p.s, p.lateral)
          dodge(p, position)
          p.actor.move(@physics, @road.surface(p.s, p.lateral), heading.to_f32, dt)
          People.pose(:walk, t + p.phase, 1.0, p.actor.pose)
        when :stand, :chat, :vend
          if site = p.crowd_of
            p.actor.move(@physics, p.anchor, p.yaw, dt)
          else
            p.actor.move(@physics, @road.surface(p.s, p.lateral), p.yaw, dt)
          end
          People.pose(p.state, t + p.phase, p.look.prop == :umbrella ? 1.0 : 0.0, p.actor.pose)
          dodge(p, p.actor.position)
        when :ride
          People.pose(p.home_state, t + p.phase, 1.0, p.actor.pose)
        when :hail
          update_hailer(p, rear, dt, t)
        when :dive
          update_dive(p, dt, t)
        when :board
          update_boarding(p, dt, t)
        when :seated
          update_seated(p, dt, t)
        when :fly
          update_flight(p, dt, t)
        when :getup
          k = (p.time / 0.7).clamp(0.0, 1.0)
          p.actor.pitch = (-1.5 * (1 - k) ** 2).to_f32
          p.actor.move(@physics, p.actor.position, p.yaw, dt)
          People.pose(:stand, t, 0.0, p.actor.pose)
          if p.time > 0.7
            p.state = :fist
            p.time = 0.0
            p.actor.pitch = 0_f32
          end
        when :fist
          yaw_to = ::Math.atan2((@drive.center.x - p.actor.position.x).to_f64, (@drive.center.z - p.actor.position.z).to_f64)
          p.yaw = yaw_to.to_f32
          p.actor.move(@physics, p.actor.position, p.yaw, dt)
          People.pose(:fist, t, 1.0, p.actor.pose)
          if p.time > 1.6
            p.state = p.home_state == :hail || p.home_state == :seated ? :walk : (p.crowd_of ? p.home_state : :walk)
            p.state = :walk if p.state == :ride || p.state == :straddle || p.state == :pedal || p.state == :perch || p.state == :sit
            s, lat = @road.project(p.actor.position.x.to_f64, p.actor.position.z.to_f64, p.s)
            hw = @road.half_width(s)
            p.s = s
            p.lateral = lat.abs < hw + 0.3 ? (lat >= 0 ? hw + 0.8 : -(hw + 0.8)) : lat
            p.dir = @dice.sign.to_f
            p.speed = @dice.range(1.0, 1.7)
          end
        end
        if p.actor.intact?
          # Riders and passengers are in a vehicle's frame, always close.
          p.actor.far = p.state != :seated && p.state != :board && p.vehicle.nil? && horizontal(p.actor.position, @eye) > FAR
          p.actor.apply_pose
        end
      end
    end

    # Beyond this from the camera, people are drawn simplified.
    FAR = 16.0
    # The camera, for `FAR`.
    property eye = V.new

    # Pedestrians hop back from a jeepney about to clip them.
    private def dodge(p : Person, position : V) : Nil
      return unless p.actor.intact?
      d = horizontal(position, @drive.center)
      return unless d < 6 && @dice.chance?(0.04)
      away = position - @drive.center
      away = JeepneyJam.v(away.x, 0, away.z)
      return if away.x.abs + away.z.abs < 0.01
      push = away.normalized * 0.4_f32
      s, lat = @road.project((position.x + push.x).to_f64, (position.z + push.z).to_f64, p.s)
      hw = @road.half_width(s) + Road::SIDEWALK - 0.4
      p.lateral = lat.clamp(-hw, hw)
    end

    private def update_hailer(p : Person, rear : V, dt : Float64, t : Float64) : Nil
      fare = p.fare.not_nil!
      d = horizontal(p.actor.position, rear)
      approach = (1.0 - (d / 40).clamp(0.0, 1.0))
      People.pose(:hail, t + p.phase, approach, p.actor.pose)
      facing = ::Math.atan2((@drive.center.x - p.actor.position.x).to_f64, (@drive.center.z - p.actor.position.z).to_f64)
      p.yaw = facing.to_f32 if d < 30
      p.actor.move(@physics, @road.surface(p.s, p.lateral), p.yaw, dt)
      # Commit to the dive at the closest approach of a swinging rear.
      toward = p.actor.position - rear
      rv = @drive.rear_velocity
      lateral_toward = (toward.x * rv.x + toward.z * rv.z) / {::Math.sqrt((toward.x ** 2 + toward.z ** 2).to_f64), 0.01}.max
      swinging = @drive.swinging? && @drive.slip.abs > 0.2
      previous = p.mood
      p.mood = d
      # At the closest approach: the rear has all but stopped closing in (a
      # step either side of the minimum, which a single step can skip over).
      closest = d >= previous || lateral_toward < 2.5 || d < 2.4
      # A staged take (the tutorial) always gets its dive.
      staged = !@forced_dive.nil? && d < DIVE_COMMIT + 1.5 && d >= previous
      if staged || (d < DIVE_COMMIT && swinging && closest && lateral_toward > -4)
        launch_dive(p, d)
      elsif d < DIVE_NEAR - 0.2
        # Driving straight through them without a swing.
        @ledger.miss_dive
        hit_person(p, @drive.velocity * 0.9_f32 + JeepneyJam.v(0, 9, 0) + side_kick(p.actor.position) * 3_f32, charge: true)
      elsif p.s < @drive.s - 25
        # Missed: give up and wander off.
        p.state = :walk
        p.home_state = :walk
        drop_badge(p)
        p.dir = 1.0
        @people.find { |q| q.same?(p.partner) }.try { |w| w.partner = nil }
      end
    end

    private def launch_dive(p : Person, distance : Float64) : Nil
      forced = @forced_dive
      @forced_dive = nil
      claimed = seats_taken + @people.count { |q| q.state == :dive && q.outcome == :board }
      no_room = claimed >= SEATS
      p.outcome = if forced
                    forced == :board && no_room ? :bounce : forced
                  elsif distance < DIVE_NEAR
                    :bowled
                  elsif distance > DIVE_FAR
                    :short
                  elsif no_room
                    :bounce
                  else
                    :board
                  end
      p.state = :dive
      p.time = 0.0
      # Which side of the rear doorway they are leaping from (+1 left, -1 right).
      offset = p.actor.position - @drive.rear
      lat = offset.x * @drive.left.x + offset.z * @drive.left.z
      p.board_side = lat >= 0 ? 1 : -1
      # The flight path is traced at chest height (the actor stands 0.86 of
      # their height below it), so it starts from where they stand.
      p.flight_from = p.actor.position + JeepneyJam.v(0, 0.86 * p.look.height, 0)
      p.flight_time = 0.38 + distance * 0.04
      drop_badge(p)
      if p.outcome == :board
        @last_jumping = p
        @happenings << Happening.new(:dive, p.actor.position, 1, "board")
      else
        @happenings << Happening.new(:dive, p.actor.position)
      end
      if p.outcome == :bowled
        @ledger.miss_dive
        hit_person(p, @drive.velocity * 0.9_f32 + JeepneyJam.v(0, 10, 0) + side_kick(p.actor.position) * 2_f32, charge: true)
      end
    end

    private def wrap_angle(a : Float64) : Float64
      while a > ::Math::PI
        a -= 2 * ::Math::PI
      end
      while a < -::Math::PI
        a += 2 * ::Math::PI
      end
      a
    end

    private def catch_local(side : Int32) : V
      JeepneyJam.v(side * 0.14_f32, BOARD_CATCH.y, BOARD_CATCH.z)
    end

    private def update_dive(p : Person, dt : Float64, t : Float64) : Nil
      k = (p.time / p.flight_time).clamp(0.0, 1.0)
      door = @drive.rear + JeepneyJam.v(0, 1.0, 0)
      if p.outcome == :board
        local = catch_local(p.board_side)
        catch_world = @drive.center + JeepneyJam.yaw(@drive.heading).rotate(local)
        start_feet = p.flight_from - JeepneyJam.v(0, 0.86 * p.look.height, 0)
        feet = start_feet + (catch_world - start_feet) * k.to_f32 + JeepneyJam.v(0, (::Math.sin(k * ::Math::PI) * 0.72).to_f32, 0)
        jump_yaw = ::Math.atan2((catch_world.x - start_feet.x).to_f64, (catch_world.z - start_feet.z).to_f64)
        end_yaw = @drive.heading - p.board_side * 0.28
        turn = People.smooth(((k - 0.2) / 0.8).clamp(0.0, 1.0))
        yaw = (jump_yaw + wrap_angle(end_yaw - jump_yaw) * turn).to_f32
        p.actor.pitch = (0.42 * ::Math.sin(k * ::Math::PI) + 0.28 * k).to_f32
        p.actor.move(@physics, feet, yaw, dt)
        if k < 0.45
          People.pose(:dive, t, 1.0, p.actor.pose)
        else
          reach = People.smooth((k - 0.45) / 0.55)
          People.pose(:dive, t, 1.0, @pose_a)
          People.pose(:catch, t, 0.0, @pose_b)
          People.blend(@pose_a, @pose_b, reach, p.actor.pose)
        end
        return if k < 1
        board(p, local)
        return
      end
      target = case p.outcome
               when :short
                 # Belly-flopped flat on the road, short of the step.
                 short = p.flight_from + (door - p.flight_from) * 0.55_f32
                 JeepneyJam.v(short.x, 0.1 + 0.86 * p.look.height, short.z)
               else
                 door
               end
      position = p.flight_from + (target - p.flight_from) * k.to_f32 + JeepneyJam.v(0, (::Math.sin(k * ::Math::PI) * 1.4).to_f32, 0)
      yaw = ::Math.atan2((target.x - p.flight_from.x).to_f64, (target.z - p.flight_from.z).to_f64).to_f32
      p.actor.pitch = (1.35 * ::Math.sin(k * ::Math::PI * 0.5)).to_f32
      p.actor.move(@physics, position - JeepneyJam.v(0, 0.86 * p.look.height, 0), yaw, dt)
      People.pose(:dive, t, 1.0, p.actor.pose)
      return if k < 1
      p.actor.pitch = 0_f32
      case p.outcome
      when :bounce
        @happenings << Happening.new(:full, door, 0, "PUNO!")
        hit_person(p, @drive.velocity * 0.4_f32 - @drive.forward * 6_f32 + JeepneyJam.v(0, 6, 0), charge: false)
        @ledger.miss_dive
      else
        @happenings << Happening.new(:splat, p.actor.position, 0, "SPLAT!")
        hit_person(p, @drive.velocity * 0.15_f32 + JeepneyJam.v(0, 2.5, 0), charge: false)
        @ledger.miss_dive
      end
    end

    private def board(p : Person, start : V = catch_local(p.board_side)) : Nil
      seat = free_seat(p) || return
      fare = p.fare.not_nil!
      fare.seat = seat
      @aboard[seat] = p
      @boardings += 1
      p.boarded = @boardings
      p.room = Cabin.room(p.blueprint)
      @last_boarded = p
      forget(p.actor)
      p.actor.release(@physics)
      p.state = :board
      p.board_from = start
      p.board_yaw = (-p.board_side * 0.28).to_f32
      p.board_pitch = 0.28_f32
      @seating = seat_everyone
      spot = @seating.find { |(q, _)| q.same?(p) }.not_nil![1]
      p.crowd = spot.crowd
      p.actor = Actor.new(p.blueprint, Kind::Person, @world, @shell, @physics, p.board_from, p.board_yaw, solid: false)
      p.actor.pitch = p.board_pitch
      People.pose(:catch, 0.0, 0.0, p.actor.pose)
      p.actor.apply_pose
      p.time = 0.0
      if partner = p.partner
        if partner.state == :seated || partner.state == :board
          fare.partner_aboard = true
          partner.fare.try(&.partner_aboard = true)
          partner_fare = partner.fare.not_nil!
          fare.partner = partner_fare
          partner_fare.partner = fare
        end
      end
      choose_destination(fare)
      @happenings << Happening.new(:board, @drive.rear, fare.value, "BAYAD PO!")
    end

    # Climbs from the rear handrails onto the step, ducks under the low roof,
    # walks stooped down the aisle looking for a gap, and turns into their seat.
    private def update_boarding(p : Person, dt : Float64, t : Float64) : Nil
      spot = @seating.find { |(q, _)| q.same?(p) }.try(&.[1])
      unless spot
        p.state = :seated
        p.time = 0.0
        p.actor.pitch = 0_f32
        return
      end
      bt = p.time
      height = p.look.height
      step = BOARD_STEP - JeepneyJam.v(0, 0.14_f32 * height, 0)
      stoop = 0.22_f32 * height
      inside = BOARD_INSIDE - JeepneyJam.v(0, stoop, 0)
      aisle_z = BOARD_INSIDE.z + (spot.position.z - BOARD_INSIDE.z) * 0.72_f32
      if bt < 0.45
        # Catch the rear chrome grab bars and swing a foot up onto the step.
        k = People.smooth(bt / 0.45)
        up = ::Math.sin(k * ::Math::PI / 2).to_f32
        at = p.board_from + (step - p.board_from) * k.to_f32
        at = JeepneyJam.v(at.x, p.board_from.y + (step.y - p.board_from.y) * up, at.z)
        yaw = (p.board_yaw * (1 - k)).to_f32
        p.actor.pitch = (p.board_pitch * (1 - k)).to_f32
        p.actor.move(@physics, at, yaw, dt)
        People.pose(:catch, t, k, p.actor.pose)
      elsif bt < 0.95
        # Haul up onto the cabin deck and duck cleanly under the rear header.
        k = People.smooth((bt - 0.45) / 0.5)
        at = step + (inside - step) * k.to_f32
        # Dip knees early through the doorway so tall riders clear the 2.10 m header bar.
        at = at - JeepneyJam.v(0, ::Math.sin(k * ::Math::PI) * 0.12 * height, 0)
        p.actor.pitch = 0_f32
        p.actor.move(@physics, at, 0_f32, dt)
        if bt < 0.65
          k2 = People.smooth((bt - 0.45) / 0.2)
          People.pose(:catch, t, 1.0, @pose_a)
          People.pose(:climb, t, 0.5, @pose_b)
          People.blend(@pose_a, @pose_b, k2, p.actor.pose)
        else
          k3 = People.smooth((bt - 0.65) / 0.3)
          People.pose(:climb, t, 0.5 + 0.5 * k3, @pose_a)
          People.pose(:stoop, t, 1.0, @pose_b)
          People.blend(@pose_a, @pose_b, k3, p.actor.pose)
        end
      elsif bt < 1.5
        # Duck down the aisle toward their seat while looking left and right.
        k = (bt - 0.95) / 0.55
        ks = People.smooth(k)
        z = BOARD_INSIDE.z + (aisle_z - BOARD_INSIDE.z) * ks.to_f32
        at = JeepneyJam.v(0, Cabin::DECK - stoop, z)
        p.actor.pitch = 0_f32
        p.actor.move(@physics, at, 0_f32, dt)
        People.pose(:stoop, t, 1.0, p.actor.pose)
        stride = (aisle_z - BOARD_INSIDE.z).abs.clamp(0_f32, 1.2_f32) * 0.45 * ::Math.sin(k * ::Math::PI * 3)
        p.actor.pose[People::THIGH_L] = p.actor.pose[People::THIGH_L] * Q.axis_angle(JeepneyJam.v(1, 0, 0), (-stride).to_f32)
        p.actor.pose[People::THIGH_R] = p.actor.pose[People::THIGH_R] * Q.axis_angle(JeepneyJam.v(1, 0, 0), stride.to_f32)
        scan = ::Math.sin(k * ::Math::PI * 1.5) * 0.55 * (1 - k * 0.5) + spot.side * 0.35 * ks
        p.actor.pose[People::HEAD] = p.actor.pose[People::HEAD] * Q.axis_angle(UP, scan.to_f32)
      elsif bt < BOARD_TIME
        # Turn to the open gap on the bench and sit down in it.
        k = People.smooth((bt - 1.5) / (BOARD_TIME - 1.5))
        from = JeepneyJam.v(0, Cabin::DECK - stoop, aisle_z)
        at = from + (spot.position - from) * k.to_f32
        yaw = (spot.yaw * People.smooth(k * 1.5)).to_f32
        p.actor.pitch = 0_f32
        p.actor.move(@physics, at, yaw, dt)
        People.pose(:stoop, t, 1.0, @pose_a)
        People.pose(@panic > 0.15 ? :panic : :sit, t + p.phase, @panic > 0.15 ? @panic : p.crowd.to_f64, @pose_b)
        People.blend(@pose_a, @pose_b, k, p.actor.pose)
        # Let go of the ceiling rail as they begin turning onto the bench.
        arm_k = People.smooth((bt - 1.5) / 0.35).to_f32
        {People::ARM_R, People::FOREARM_R, People::ARM_L, People::FOREARM_L}.each do |bone|
          p.actor.pose[bone] = @pose_a[bone].slerp(@pose_b[bone], arm_k)
        end
      else
        p.actor.pitch = 0_f32
        p.actor.move(@physics, spot.position, spot.yaw, dt)
        People.pose(@panic > 0.15 ? :panic : :sit, t + p.phase, @panic > 0.15 ? @panic : p.crowd.to_f64, p.actor.pose)
        p.state = :seated
        p.time = 0.0
      end
    end

    # A seat on the emptier bench, or beside their partner if there is room:
    # seats 0..5 are the left bench, 6..11 the right.
    private def free_seat(p : Person) : Int32?
      counts = {1 => 0, -1 => 0}
      @aboard.each_with_index { |q, i| counts[Cabin.side(i)] += 1 if q }
      side = counts[1] <= counts[-1] ? 1 : -1
      if (partner = p.partner) && (index = @aboard.index { |q| q.same?(partner) })
        partner_side = Cabin.side(index)
        side = partner_side if counts[partner_side] < Cabin::PER_SIDE
      end
      side = -side if counts[side] >= Cabin::PER_SIDE
      range = side > 0 ? (0...Cabin::PER_SIDE) : (Cabin::PER_SIDE...SEATS)
      range.find { |i| @aboard[i].nil? }
    end

    # Everyone aboard and where they sit: each bench in boarding order from
    # the front, spaced by `Cabin.bench`.
    def seat_everyone : Array(Tuple(Person, Cabin::Spot))
      result = [] of Tuple(Person, Cabin::Spot)
      [1, -1].each do |side|
        bench = [] of Person
        @aboard.each_with_index { |q, i| bench << q if q && Cabin.side(i) == side && (q.state == :seated || q.state == :board) }
        bench.sort_by!(&.boarded)
        zs = Cabin.bench(bench.map(&.room))
        crowd = (bench.size / Cabin::PER_SIDE).to_f32
        bench.each_with_index do |q, i|
          result << {q, Cabin::Spot.new(Cabin.seat(side, zs[i], q.look.height), Cabin.yaw(side), side, crowd)}
        end
      end
      result
    end

    # Riders shuffle along the benches to their places as others get on and
    # off: spread out when there are few, shoulder to shoulder when full.
    private def update_seating(dt : Float64) : Nil
      @seating = seat_everyone
      rate = (1 - ::Math.exp(-dt * 4)).to_f32
      @seating.each do |(p, spot)|
        p.crowd = spot.crowd
        next unless p.state == :seated
        from = p.actor.position
        p.actor.move(@physics, from + (spot.position - from) * rate, spot.yaw, dt)
      end
    end

    private def update_seated(p : Person, dt : Float64, t : Float64) : Nil
      People.pose(@panic > 0.15 ? :panic : :sit, t + p.phase, @panic > 0.15 ? @panic : p.crowd.to_f64, p.actor.pose)
      fare = p.fare.not_nil!
      return unless door = fare.destination
      if @drive.s > door.s + Planner::DROP_AFTER && !@dial_fare.same?(p)
        # Overshot: they bail out the back yelling for the jeepney to stop.
        @happenings << Happening.new(:para, @drive.rear, 0, "PARA!")
        reply(p, Replies::Mood::Missed, door)
        eject(p, -@drive.forward + @drive.left * @dice.range(-0.5, 0.5), :bail)
      end
    end

    # Cabin forces drive the passengers' panic.
    private def update_panic(dt : Float64) : Nil
      force = @drive.slip_rate.abs * 0.25 + @drive.slip.abs * 0.9 + (@drive.steer.abs * 0.25) + (@drive.drifting? ? 0.35 : 0.0)
      force += 1.2 if @drive.events.includes?(Drive::Event::Scrape)
      @panic += (force.clamp(0.0, 1.0) - @panic) * (1 - ::Math.exp(-dt * (force > @panic ? 8 : 1.6)))
    end

    # --- The drop-off dial -----------------------------------------------------

    private def update_dial(dt : Float64) : Nil
      if dial = @dial
        p = @dial_fare.not_nil!
        door = p.fare.not_nil!.destination.not_nil!
        dial.target = target_angle(door)
        expired = dial.advance(dt)
        held = @drive.swing * -@dial_side > 0.2
        if expired || !held
          release_dial(dial, p, door)
        end
        return
      end
      @time_scale += (1.0 - @time_scale) * (1 - ::Math.exp(-dt * 6))
      # Open when swinging toward the doorway side inside a drop zone.
      return unless @drive.swinging?
      candidates = riders.select do |r|
        door = r.fare.try(&.destination)
        door && @drive.s > door.s - DROP_ZONE && @drive.s < door.s + 4 && @drive.swing * -door.side > 0.2
      end
      return if candidates.empty?
      p = candidates.min_by { |r| (r.fare.not_nil!.destination.not_nil!.s - @drive.s).abs }
      door = p.fare.not_nil!.destination.not_nil!
      @dial = Dial.new(p.fare.not_nil!.value, @drive.swing)
      @dial_fare = p
      @dial_side = door.side
      @happenings << Happening.new(:dial, door.position)
    end

    def slowmo? : Bool
      !@dial.nil?
    end

    # Angle from straight out the side toward the doorway, positive toward the front.
    def target_angle(door : Doorway) : Float64
      out = @drive.left * door.side.to_f32
      fwd = @drive.forward
      to = door.position - @drive.rear
      x = to.x * out.x + to.z * out.z
      z = to.x * fwd.x + to.z * fwd.z
      ::Math.atan2(z.to_f64, x.to_f64)
    end

    def dial_side : Int32
      @dial_side
    end

    private def release_dial(dial : Dial, p : Person, door : Doorway) : Nil
      result = dial.result
      @dial = nil
      @dial_fare = nil
      out = @drive.left * door.side.to_f32
      fwd = @drive.forward
      a = dial.arm
      direction = (out * ::Math.cos(a).to_f32 + fwd * ::Math.sin(a).to_f32).normalized
      outcome = result.miss? ? :miss : (result.perfect? ? :perfect : :good)
      launch_group = [p]
      if (partner_fare = p.fare.try(&.partner)) && (partner = riders.find { |r| r.fare.same?(partner_fare) })
        launch_group << partner
      end
      launch_group.each { |r| eject(r, direction, outcome, door) }
      @happenings << Happening.new(:throw, door.position, 0, outcome.to_s)
    end

    # Throws a passenger out of the rear.
    def eject(p : Person, direction : V, outcome : Symbol, door : Doorway? = nil) : Nil
      fare = p.fare.not_nil!
      if fare.seat >= 0
        @aboard[fare.seat] = nil
        fare.seat = -1
      end
      forget(p.actor)
      p.actor.release(@physics)
      start = @drive.rear + JeepneyJam.v(0, 1.3, 0)
      p.actor = Actor.new(p.blueprint, Kind::Person, @world, @root, @physics, start, 0_f32, solid: false)
      p.state = :fly
      p.time = 0.0
      p.outcome = outcome
      p.flight_from = start
      p.throw_dir = JeepneyJam.v(direction.x, 0, direction.z).normalized
      if door && outcome != :miss && outcome != :bail
        p.flight_to = door.position + JeepneyJam.v(0, 0.9, 0) - door.facing * 0.6_f32
        distance = horizontal(start, p.flight_to)
        p.flight_time = (0.35 + distance * 0.045).clamp(0.4, 0.95)
      else
        # Aim along the throw until something solid is in the way.
        hit = @physics.raycast(start, p.throw_dir, 14_f32, mask: Layers::WORLD)
        reach = hit ? {hit.distance - 0.3_f32, 0.8_f32}.max : 9_f32
        reach = 5.5_f32 if outcome == :bail
        reach = 2.6_f32 if outcome == :hop
        p.flight_to = start + p.throw_dir * reach + JeepneyJam.v(0, outcome == :bail ? -1.3 : -0.2, 0)
        # Hopping down, they land on their feet: chest height above the road or sidewalk.
        if outcome == :hop
          hs, hlat = @road.project(p.flight_to.x.to_f64, p.flight_to.z.to_f64, @drive.s)
          p.flight_to = JeepneyJam.v(p.flight_to.x, @road.surface_height(hs, hlat) + 0.86 * p.look.height, p.flight_to.z)
        end
        p.flight_time = (0.3 + reach * 0.05).clamp(0.3, 0.8)
      end
      @happenings << Happening.new(:launch, start, fare.value)
      @happenings << Happening.new(:coins, start, fare.value, outcome == :good || outcome == :perfect ? "win" : "lose") unless outcome == :bail || outcome == :hop
    end

    private def update_flight(p : Person, dt : Float64, t : Float64) : Nil
      k = (p.time / p.flight_time).clamp(0.0, 1.0)
      position = p.flight_from + (p.flight_to - p.flight_from) * k.to_f32 + JeepneyJam.v(0, (::Math.sin(k * ::Math::PI) * 1.6).to_f32, 0)
      yaw = ::Math.atan2(p.throw_dir.x.to_f64, p.throw_dir.z.to_f64).to_f32
      hop = p.outcome == :hop
      p.actor.pitch = hop ? 0_f32 : (k * 6.5).to_f32
      p.actor.move(@physics, position - JeepneyJam.v(0, 0.86 * p.look.height, 0), yaw, dt)
      People.pose(hop ? :cheer : :flail, t, 1.0, p.actor.pose)
      return if k < 1
      fare = p.fare.not_nil!
      case p.outcome
      when :perfect, :good
        perfect = p.outcome == :perfect
        percent = fare.tip_percent
        paid = percent ? @ledger.deliver(fare.value, percent, perfect, fare.special?) : 0
        @happenings << Happening.new(perfect ? :perfect : :delivered, p.flight_to, paid, perfect ? "PERFECT!" : "SALAMAT!")
        fare.destination.try { |d| reply(p, perfect ? Replies::Mood::Delight : Replies::Mood::Thanks, d) }
        fare.destination.try { |d| d.claimed = false }
        p.state = :gone
        release_person(p)
      when :bail
        hit_person(p, -@drive.forward * 3_f32 + JeepneyJam.v(0, 3, 0), charge: false)
      when :hop
        # Lands on their feet and strolls off home.
        land = p.actor.position
        forget(p.actor)
        p.actor.release(@physics)
        p.actor.pitch = 0_f32
        s, lat = @road.project(land.x.to_f64, land.z.to_f64, @drive.s)
        p.s = s
        p.lateral = lat
        p.actor = person_actor(p.look, p.blueprint, @road.surface(s, lat), p.yaw, solid: false)
        p.state = :walk
        p.home_state = :walk
        p.dir = @dice.sign.to_f
        p.speed = @dice.range(1.0, 1.5)
      else
        @ledger.fail_throw
        @happenings << Happening.new(:miss, p.flight_to, 0, "BLAM!")
        fare.destination.try { |d| reply(p, Replies::Mood::Angry, d) }
        hit_person(p, -p.throw_dir * 3_f32 + JeepneyJam.v(0, 1.5, 0), charge: false)
      end
      p.fare = nil if p.state != :gone
    end

    # The rider shouts back from the side of the road their stop is on.
    private def reply(p : Person, mood : Replies::Mood, door : Doorway) : Nil
      @happenings << Happening.new(:reply, door.position, door.side, "#{mood.value}:#{p.role.value}")
    end

    # How many intact things stand within `radius` of `center`, and on which
    # side of the road most of them are (+1 left, -1 right).
    def crowd_near(center : V, radius : Float64) : Tuple(Int32, Int32)
      count, side = 0, 0.0
      tally = ->(at : V, weight : Float64) do
        return unless horizontal(at, center) < radius
        count += 1
        _, lateral = @road.project(at.x.to_f64, at.z.to_f64, @drive.s)
        side += lateral.sign * weight
      end
      @traffic.each { |t| tally.call(t.actor.position, 1.0) if t.actor.intact? }
      @stalls.each { |q| tally.call(q.actor.position, 3.0) if q.actor.intact? }
      @people.each { |q| tally.call(q.actor.position, 1.0) if q.actor.intact? && !{:seated, :board, :dive, :fly}.includes?(q.state) }
      {count, side >= 0 ? 1 : -1}
    end

    # Pre-places the title crash's obstacles around distance `s`: a crowd on
    # the road, stalls and clutter on the `side` pavement, vehicles alongside.
    # Placed before the jeepney drives up so the street leading into the crash
    # matches what bursts on impact.
    def stage_extras(s : Float64, side : Int32, jeep : Float64 = 0.0) : Nil
      flush_spawns
      clear_stretch(s - 16.0, s + 9.0)
      hw = @road.half_width(s)
      heading = @road.at(s).heading
      # Around the jeepney's body at impact (it spans about s - 6 to s + 1),
      # clear of the straight approach lane down `jeep` and never in front of
      # the title camera.
      14.times do
        at = s + @dice.range(-8, 1)
        which = @dice.chance?(0.7) ? side : -side
        lateral = jeep + which * @dice.range(2.2, 4.6)
        lateral = lateral.clamp(-hw - 1.5, hw + 1.5)
        yaw = (heading + @dice.range(-3.1, 3.1)).to_f32
        p = new_person(People.local(@dice), :stand, at, lateral, yaw)
        p.home_state = :stand
        People.pose(:stand, @dice.float * 4, 0.0, p.actor.pose)
        p.actor.apply_pose
      end
      # The title camera sits about 4 m ahead of the front axle looking back,
      # and the drifting body sweeps the crowd's side, so the staged pieces go
      # just ahead of the bumper and along the pavement behind it.
      # One stall of every kind along the crowd's pavement, and the street's
      # clutter between them: everything that breaks apart, flying at once.
      Stalls::KINDS.each_with_index do |kind, i|
        spawn_stall(Spot.new(s + 1.6 - i * 2.6, side, 0.0, :vendor), Stalls.build(kind, @dice))
      end
      kinds = Props::KINDS - [:hoop]
      kinds.each_with_index do |kind, i|
        at = s + 0.4 - i * 1.3
        # Kerbside in front of the stalls, except where the swung-out rear is.
        lateral = (-6.5 < at - s < -1.5) ? side * (hw + 1.7) : side * (hw - 0.5 + (i % 2) * 0.9)
        spawn_prop(Spot.new(at, side, 0.0, :walk), Props.build(kind, @dice), lateral)
      end
      # A couple across the street too.
      [:fruit, :sorbetes].each_with_index do |kind, i|
        spawn_stall(Spot.new(s - 4 - i * 5, -side, 0.0, :vendor), Stalls.build(kind, @dice))
      end
      # A motorbike and an e-trike right in front, caught by the swing.
      # Level with the front axle, which the drift hasn't swung out.
      spawn_traffic(s - 0.4, (jeep + side * 2.7).clamp(-hw + 1.0, hw - 1.0), 1, parked: true, design: Vehicles.motorbike(@dice))
      spawn_traffic(s + 0.6, (jeep + side * 5.0).clamp(-hw + 1.0, hw - 0.9), 1, parked: true, design: Vehicles.etrike(@dice))
      spawn_traffic(s + 7, -side * (hw - 1.6), 1, parked: true)
    end

    # The title's tableau: everything near `center` is smashed and thrown
    # outward and upward, carried along by the jeepney's momentum. Nothing is
    # charged. Returns where things were hit, for comic stamps.
    def burst(center : V, radius : Float64) : Array(Tuple(V, String))
      hits = [] of Tuple(V, String)
      # A frozen title keeps every piece, however many there are.
      @max_bodies = Int32::MAX
      # A little of the jeepney's momentum; mostly up and outward, so things
      # in front of it rise in view rather than flying past the camera.
      carry = @drive.velocity * 0.18_f32
      kick = ->(at : V, power : Float32, outward : Float32) do
        away = at - center
        away = JeepneyJam.v(away.x, 0, away.z)
        away = away.x.abs + away.z.abs > 0.01 ? away.normalized : @drive.left
        carry + away * (power * outward * @dice.range(0.6, 1.1)) + JeepneyJam.v(0, power * @dice.range(1.2, 1.8), 0)
      end
      spin = -> { JeepneyJam.v(@dice.range(-8, 8), @dice.range(-8, 8), @dice.range(-8, 8)) }
      @traffic.each do |t|
        next unless horizontal(t.actor.position, center) < radius
        if t.actor.intact?
          at = t.actor.position
          # Vehicles go mostly straight up, so they stay in shot.
          smash(t.actor, kick.call(at, 5_f32, 0.3_f32), spin.call, nil)
          t.riders.each { |r| hit_person(r, kick.call(r.actor.position, 9_f32, 0.5_f32), charge: false) }
          t.riders.each { |r| r.vehicle = nil }
          t.riders.clear
          hits << {at, "KRASH!"}
        elsif t.actor.broken_time < 0.8
          hits << {t.actor.position, "KRASH!"}
        end
      end
      @stalls.each do |site|
        next unless horizontal(site.actor.position, center) < radius
        if site.actor.intact?
          smash(site.actor, kick.call(site.actor.position, 6_f32, 1_f32), spin.call, nil)
          hits << {site.actor.position, "BLAG!"}
        elsif site.actor.broken_time < 0.8
          hits << {site.actor.position, "BLAG!"}
        end
      end
      @props.each do |a|
        next unless a.intact? && horizontal(a.position, center) < radius
        smash(a, kick.call(a.position, 6_f32, 1_f32), spin.call, nil)
      end
      @people.each do |q|
        next if {:seated, :board, :dive, :fly, :ragdoll, :getup}.includes?(q.state)
        next unless q.actor.intact? && horizontal(q.actor.position, center) < radius
        hit_person(q, kick.call(q.actor.position, 8_f32, 1_f32), charge: false)
        hits << {q.actor.position, @dice.pick(["ARAY!", "WAAH!", "OOF!"])} if @dice.chance?(0.25)
      end
      @happenings.clear
      hits
    end

    # --- Ragdolls and recovery ----------------------------------------------------

    private def update_broken(dt : Float64) : Nil
      @people.reject! { |p| p.state == :gone }
      @broken.each { |(a, _)| a.broken_time += dt }
      @broken.reject!(&.[0].released?)
      @broken.reject! do |(actor, person)|
        next false unless p = person
        next false unless actor.broken_time > 2.6 && (actor.settled?(@physics) || actor.broken_time > 5)
        pelvis = actor.piece_position(@physics, :pelvis) || actor.position
        actor.release(@physics)
        if horizontal(pelvis, @drive.center) > 90
          @people.delete(p)
          next true
        end
        s, lat = @road.project(pelvis.x.to_f64, pelvis.z.to_f64, p.s)
        p.s = s
        p.lateral = lat
        p.yaw = @dice.range(-3, 3)
        p.actor = person_actor(p.look, p.blueprint, @road.surface(s, lat), p.yaw)
        register(p.actor, :person, p.id)
        p.state = :getup
        p.time = 0.0
        p.fare = nil
        true
      end
    end
  end
end
