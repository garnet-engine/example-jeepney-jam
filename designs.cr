module JeepneyJam
  # Where a person rides on, works at or crowds around something, in that
  # thing's local frame (+Z forward, +X left, +Y up, origin on the ground).
  # `pose` tells the person rig how to hold itself:
  #   :straddle  sitting astride a motorbike or scooter, hands on the bars
  #   :sit       sitting upright on a bench or seat, feet down
  #   :pedal     sitting and pedalling (pedicab driver)
  #   :stand     standing (vendor behind a cart, crowd member, roof rider holding on)
  #   :perch     sitting on a roof or cargo with legs dangling
  record Seat, position : V, yaw : Float32 = 0_f32, pose : Symbol = :sit

  # A traffic vehicle. Riders are separate person actors the game places on `seats`.
  record VehicleDesign, kind : Symbol, blueprint : Blueprint, seats : Array(Seat),
    length : Float32, width : Float32, speed : Range(Float32, Float32), horn : Symbol

  # A street vendor's stall. The vendor and crowd are separate person actors.
  # `footprint` is the half extents of the stall's ground rectangle.
  record StallDesign, kind : Symbol, blueprint : Blueprint, vendor : Seat, crowd : Array(Seat),
    footprint : V, call : Symbol

  # A loose street prop or animal.
  record PropDesign, kind : Symbol, blueprint : Blueprint, footprint : V
end
