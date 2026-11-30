# Prints triangle counts per special and over a sample of locals.
require "../kit"
require "../parts"
require "../actors"
require "../people"
include JeepneyJam
dice = Dice.new(3)
Role.values.reject(&.local?).each do |role|
  look = People.special(role, dice)
  c = Characters.model(look)
  hull = c.layers.select(&.material.==(Paint::INK)).sum(&.mesh.indices.size.//(3))
  puts "#{role}: #{c.triangles} tris (+#{hull} ink), #{c.blueprint.skin.not_nil!.call(c.blueprint.frames(nil)).size} draws"
end
counts = (0...300).map { Characters.model(People.local(dice)).triangles }
puts "locals: min #{counts.min} avg #{counts.sum // counts.size} max #{counts.max}"
if ARGV[0]? == "pieces"
  [Role::Husband, Role::Backpacker, Role::FreeSpirit, Role::Veteran].each do |role|
    o = Characters.outfit(People.special(role, dice))
    m = Characters.load(o.model)
    puts role, m.resolve(o.pieces).map { |n| "#{n}=#{m.pieces[n].sum { |p| p.indices.size // 3 }}" }.join(" ")
  end
  4.times do
    o = Characters.outfit(People.local(dice))
    m = Characters.load(o.model)
    puts o.model, m.resolve(o.pieces).map { |n| "#{n}=#{m.pieces[n].sum { |p| p.indices.size // 3 }}" }.join(" ")
  end
end
