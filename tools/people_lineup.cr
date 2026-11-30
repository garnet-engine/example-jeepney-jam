require "../lineup"
require "../people"
include JeepneyJam
dice = Dice.new(9)
models = [] of Tuple(String, Blueprint)
6.times { |i| models << {"local#{i}", People.blueprint(People.local(dice))} }
[Role::Husband, Role::Wife, Role::Backpacker, Role::FreeSpirit, Role::Veteran, Role::Driver].each do |role|
  models << {role.to_s.downcase, People.blueprint(People.special(role, dice))}
end
JeepneyJam::Lineup.run("/tmp/jj-people", models, spacing: 1.2)
