module JeepneyJam
  # A fare riding in the jeepney (or about to). Base fare values are 10, 20 or
  # 30 pesos; Makati scales fares 2x (20, 40, 60) while keeping 1..3 coins.
  class Fare
    getter base_value : Int32
    getter scale : Int32
    getter value : Int32
    getter role : Role
    getter destination : Doorway?
    property seat = -1
    # Free Spirit: still entitled to her tip while no people have been hit.
    property peaceful = true
    # Veteran: distinct things hit while he rides.
    property carnage = 0
    # The Couple: whether this rider's partner also made it aboard.
    property partner_aboard = false
    property partner : Fare? = nil

    def initialize(base_value : Int32, @role, @destination = nil, scale : Int32 = 1)
      @base_value = base_value
      @scale = {scale, 1}.max
      @value = @base_value * @scale
    end

    def destination=(door : Doorway) : Nil
      @destination = door
    end

    def special? : Bool
      !@role.local? && !@role.driver?
    end

    # What this fare will pay on a successful delivery, as a percent tip on top
    # of the fare, or nil when they pay nothing at all.
    def tip_percent : Int32?
      case @role
      when .husband?, .wife?
        @partner_aboard ? 50 : nil
      when .backpacker?
        25
      when .free_spirit?
        @peaceful ? 100 : 0
      when .veteran?
        5 * @carnage
      else
        0
      end
    end

    def pays? : Bool
      !tip_percent.nil?
    end

    # Called for every distinct object the jeepney hits while this fare rides.
    def witness(person : Bool) : Nil
      @peaceful = false if person && @role.free_spirit?
      @carnage += 1 if @role.veteran?
    end

    # The fare shown on the badge: 1 to 3 coins.
    def coins : Int32
      @base_value // 10
    end

    # Distance ahead for each fare size, as in the design.
    def self.distance(value : Int32, dice : Dice) : Float64
      case value
      when 10 then dice.range(250, 400).to_f
      when 20 then dice.range(500, 750).to_f
      else         dice.range(900, 1300).to_f
      end
    end
  end
end
