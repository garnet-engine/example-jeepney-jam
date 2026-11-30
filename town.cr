module JeepneyJam
  # A person in the street, on a vehicle, in the jeepney or in flight.
  class Person
    @@next_id = 0_u64
    getter id : UInt64
    getter look : Look
    getter blueprint : Blueprint
    property actor : Actor
    property state : Symbol
    property s : Float64
    property lateral : Float64
    property dir = 1.0
    property speed = 1.2
    property yaw = 0_f32
    property time = 0.0
    property phase = 0.0
    property fare : Fare? = nil
    property partner : Person? = nil
    property anchor : V = V.new
    property flight_from : V = V.new
    property flight_to : V = V.new
    property flight_time = 0.5
    property outcome : Symbol = :none
    property throw_dir : V = V.new
    property mood = 0.0
    property home_state : Symbol = :walk
    property vehicle : Traffic? = nil
    property seat : Seat? = nil
    property crowd_of : StallSite? = nil
    # Aboard the jeepney: the order they got on (benches fill front to back
    # in boarding order), the bench length they take and how crowded their
    # bench is.
    property boarded = 0_i64
    property room = Cabin::ROOM
    property crowd = 0_f32
    # Climbing into the jeepney (state == :board), in the jeepney shell's frame.
    property board_from : V = V.new
    property board_yaw = 0_f32
    property board_pitch = 0_f32
    property board_side = 1

    def initialize(@look, @blueprint, @actor, @state, @s, @lateral)
      @@next_id += 1
      @id = @@next_id
    end

    def role : Role
      @look.role
    end
  end

  # A vehicle driving along a lane, carrying riders.
  class Traffic
    @@next_id = 0_u64
    getter id : UInt64
    getter design : VehicleDesign
    getter actor : Actor
    property s : Float64
    property lateral : Float64
    property target_lateral : Float64
    property speed : Float64
    property direction : Int32
    property riders = [] of Person
    property parked = false
    property honked = false
    # Fraction of cruising speed; eases to zero while yielding to the jeepney.
    property hold = 1.0
    property yielding = false
    property startled = 0.0
    property flee_lateral = 0.0

    def initialize(@design, @actor, @s, @lateral, @speed, @direction)
      @@next_id += 1
      @id = 1_000_000_u64 + @@next_id
      @target_lateral = @lateral
    end
  end

  # A Makati signalized intersection with live red/yellow/green overhead bulbs.
  class Intersection
    getter site : IntersectionSite
    getter dir : Int32
    property cycle_t : Float64
    property spawn_cd = 0.0
    property state : Symbol = :main_green
    property drawn_state : Symbol = :none
    getter entity : Garnet::Entity

    def initialize(@site, @dir, @cycle_t, @entity)
    end

    def s : Float64
      @site.s
    end
  end

  # A cross-street vehicle traversing a Makati intersection on a cross-green phase.
  class CrossCar
    @@next_id = 0_u64
    getter id : UInt64
    getter design : VehicleDesign
    getter actor : Actor
    getter s : Float64
    property lateral : Float64
    getter dir : Int32
    property speed : Float64
    property startled = 0.0
    property brake = false

    def initialize(@design, @actor, @s, @lateral, @dir, @speed)
      @@next_id += 1
      @id = 3_000_000_u64 + @@next_id
    end
  end

  # A vendor stall with its vendor and crowd.
  class StallSite
    getter design : StallDesign
    getter actor : Actor
    getter s : Float64
    getter side : Int32
    getter people = [] of Person
    getter id : UInt64
    @@next_id = 0_u64

    def initialize(@design, @actor, @s, @side)
      @@next_id += 1
      @id = 2_000_000_u64 + @@next_id
    end
  end

  # Something the gameplay layer reports for the HUD and audio.
  record Happening, kind : Symbol, position : V, value : Int32 = 0, text : String = ""
end
