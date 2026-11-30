require "../lineup"
require "../designs"
require "../vehicles"
include JeepneyJam

# Renders every traffic vehicle variant for review, one lineup per kind.
dice = Dice.new(3)
groups = {
  "motorbike" => Vehicles::MOTORBIKE_VARIANTS.map { |v| {"#{v}", Vehicles.motorbike(dice, v).blueprint} },
  "tricycle"  => Vehicles::TRICYCLE_VARIANTS.map { |v| {"#{v}", Vehicles.tricycle(dice, v).blueprint} },
  "small"     => Vehicles::SCOOTER_VARIANTS.map { |v| {"scooter-#{v}", Vehicles.scooter(dice, v).blueprint} } +
                 Vehicles::PEDICAB_VARIANTS.map { |v| {"pedicab-#{v}", Vehicles.pedicab(dice, v).blueprint} },
  "etrike"    => Vehicles::ETRIKE_VARIANTS.map { |v| {"etrike-#{v}", Vehicles.etrike(dice, v).blueprint} } +
                 Array.new(3) { |i| {"random#{i}", Vehicles.random(dice).blueprint} },
}
only = ARGV[0]?
groups.each do |name, models|
  next if only && only != name
  JeepneyJam::Lineup.run("/tmp/jj-vehicles/#{name}", models, spacing: 3.0)
end
