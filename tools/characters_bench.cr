# Times and sizes morphed crowd locals (morphs.cr). Build it optimised for real numbers:
#   ./build tool-release tools/characters_bench.cr /tmp/jj-chars-bench && /tmp/jj-chars-bench
require "../kit"
require "../parts"
require "../actors"
require "../people"
include JeepneyJam

t = Time.instant
m = Characters::Morphs.base(false).not_nil!
f = Characters::Morphs.base(true).not_nil!
puts "bases loaded in #{(Time.instant - t).total_milliseconds.round(1)} ms (#{m.names.size} targets, people=#{m.people?})"
dice = Dice.new(7)
looks = Array(Look).new(300) { People.local(dice) }
# Warm the stand-in crowd models and materials.
looks.first(20).each { |l| Characters.model(l) }
Characters.forget_characters
stages = Hash(String, Float64).new(0.0)
verts = [] of Int32
seen = Set(UInt64).new
misses = 0
bytes = [] of Int64
layout_bytes = [] of Int64
GC.collect
heap = GC.stats.heap_size
looks.each do |look|
  outfit = Characters.outfit(look)
  base = Characters::Morphs.base(Characters::FEMALE_HAIR.includes?(look.hair_style)).not_nil!
  t0 = Time.instant
  values = Characters::Morphs.values(base, look)
  weights = base.spec.weights(base.names, values)
  pivots = base.pivots(weights)
  t1 = Time.instant
  layout = base.layout(outfit)
  t2 = Time.instant
  misses += 1 if seen.add?(layout.object_id)
  codes = layout.regions.map { |r| Paint.code(Characters.material(r, look, outfit.shirt2)).not_nil! }
  c = layout.build(weights, pivots, 1_f32, codes)
  t3 = Time.instant
  c.blueprint
  t4 = Time.instant
  stages["sample"] += (t1 - t0).total_milliseconds
  stages["layout"] += (t2 - t1).total_milliseconds
  stages["build"] += (t3 - t2).total_milliseconds
  stages["blueprint"] += (t4 - t3).total_milliseconds
  verts << layout.count
  per = c.layers.sum { |l| l.mesh.positions.size + (l.mesh.normals.try(&.size) || 0) + (l.mesh.colors.try(&.size) || 0) }.to_i64 * 4
  shared = layout.parts.sum { |p| p.uvs.size + p.indices.size + p.binding.joints.size * 2 + (p.hull.try(&.size) || 0) }.to_i64 * 4
  layout_bytes << shared
  bytes << per
end
n = looks.size
stages.each { |k, v| puts "#{k}: #{(v / n).round(3)} ms/person" }
puts "total: #{(stages.values.sum / n).round(3)} ms/person"
puts "layout misses: #{misses}/#{n}"
puts "vertices: min #{verts.min} avg #{verts.sum // n} max #{verts.max}"
puts "per-person streams: avg #{bytes.sum // n // 1024} KiB; shared layout streams avg #{layout_bytes.sum // n // 1024} KiB"
# Full path through the cache, cold.
Characters.forget_characters
dice = Dice.new(99)
more = Array(Look).new(200) { People.local(dice) }
t = Time.instant
more.each { |l| Characters.model(l) }
puts "Characters.model (cold, layouts mostly new): #{((Time.instant - t).total_milliseconds / more.size).round(3)} ms/person"
GC.collect
GC.collect
live = GC.stats.heap_size
Characters.forget_characters
GC.collect
puts "heap with 48 cached characters: #{live // 1048576} MiB, after forgetting them: #{GC.stats.heap_size // 1048576} MiB (free #{GC.stats.free_bytes // 1048576} MiB)"
puts "heap #{heap // 1048576} MiB -> #{GC.stats.heap_size // 1048576} MiB, #{Characters.cache_report}"
