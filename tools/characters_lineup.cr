# Renders the sculpted cast side by side for review:
#   CRYSTAL_CACHE_DIR=/tmp/jj-chars-cache ./build tool tools/characters_lineup.cr /tmp/jj-chars-bin && /tmp/jj-chars-bin [out_dir]
require "../lineup"
require "../people"
include JeepneyJam

dice = Dice.new(9)
models = [] of Tuple(String, Blueprint)
[Role::Husband, Role::Wife, Role::Backpacker, Role::FreeSpirit, Role::Veteran, Role::Driver].each do |role|
  models << {role.to_s.downcase, People.blueprint(People.special(role, dice))}
end
10.times { |i| models << {"local#{i}", People.blueprint(People.local(dice))} }
JeepneyJam::Lineup.run(ARGV[0]? || "/tmp/jj-chars", models, spacing: 1.1, faces: true)
