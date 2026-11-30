module JeepneyJam
  # What a passenger shouts back as they land at their stop, or miss it.
  module Replies
    enum Mood
      Thanks  # Delivered.
      Delight # Delivered with a perfect throw.
      Angry   # Thrown into the wall.
      Missed  # The jeepney drove past their stop.
    end

    THANKS  = ["SALAMAT PO!", "INGAT, KUYA!", "AYOS!", "SALAMAT, BOSSING!", "SAKTO!", "SALAMAT, DRIVER!"]
    DELIGHT = ["GALING MO!", "ASTIG!", "PANALO!", "LODI!", "SHOOT!", "WOW, SAKTO!"]
    ANGRY   = ["ARAY KO!", "BWISIT!", "ANO BA YAN?!", "HOY! DAHAN-DAHAN!", "SUSMARYOSEP!", "WALANG BAYAD!"]
    MISSED  = ["LAMPAS NA!", "PARA PO! PARA!", "SAYANG!", "DITO NA LANG!", "HOY, LAMPAS!"]

    # A line for `mood` from a rider of `role`; `n` varies the pick.
    def self.line(mood : Mood, role : Role, n : Int32) : String
      happy = mood.thanks? || mood.delight?
      case role
      when .veteran?    then return "OORAH! SALAMAT!" if happy && n.even?
      when .backpacker? then return "SALAMAT! THANKS!" if happy && n % 3 == 0
      when .free_spirit?
        return "GOOD VIBES!" if mood.delight? && n.even?
        return "NOT COOL, MAN!" if mood.angry? && n.even?
      when .husband?, .wife?
        return "SALAMAT PO, KUYA!" if happy && n % 3 == 0
      else
      end
      list = case mood
             in .thanks?  then THANKS
             in .delight? then DELIGHT
             in .angry?   then ANGRY
             in .missed?  then MISSED
             end
      list[n % list.size]
    end

    # The synthesized voice for a reply.
    def self.voice(mood : Mood, role : Role) : Symbol
      case mood
      in .thanks?  then role.veteran? ? :oorah : :salamat
      in .delight? then :galing
      in .angry?   then :hoy
      in .missed?  then :lampas
      end
    end
  end
end
