require "../lineup"
require "../designs"
require "../vendors"
include JeepneyJam

# Renders every stall, prop and critter for visual review:
#   ./build tool tools/vendors_lineup.cr /tmp/jj-vendors-bin && /tmp/jj-vendors-bin [stalls|props|critters]
which = ARGV.first? || "all"
dice = Dice.new(5)
if which == "all" || which == "stalls"
  Lineup.run("/tmp/jj-vendors/stalls", [
    {"fishball", Stalls.fishball(dice).blueprint}, {"taho", Stalls.taho(dice).blueprint},
    {"isaw", Stalls.isaw(dice).blueprint}, {"sorbetes", Stalls.sorbetes(dice).blueprint},
    {"fruit", Stalls.fruit(dice).blueprint}, {"halo_halo", Stalls.halo_halo(dice).blueprint},
    {"balut", Stalls.balut(dice).blueprint},
  ], spacing: 3.5)
end
if which == "all" || which == "props"
  Lineup.run("/tmp/jj-vendors/props", Props::KINDS.map { |k| {k.to_s, Props.build(k, dice).blueprint} }, spacing: 2.2)
end
if which == "all" || which == "critters"
  Lineup.run("/tmp/jj-vendors/critters", [
    {"chicken", Critters.chicken(dice).blueprint}, {"chicken2", Critters.chicken(dice).blueprint},
    {"dog", Critters.dog(dice).blueprint}, {"dog2", Critters.dog(dice).blueprint},
  ], spacing: 1.2)
end
