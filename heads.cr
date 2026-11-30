require "json"

module JeepneyJam
  module Characters
    # Morph-target building blocks shared by the morphing people (morphs.cr):
    # sparse targets, the sampling spec of `people.json` (and the prototype
    # `heads.json` and `bodies.json`), a look's stable seed, and a merged
    # morphing head as `GLB.load_head` reads one.
    module Heads
      # Targets lighter than this are skipped when blending.
      MIN_WEIGHT = 0.01_f32

      # One morph target, stored sparsely: the vertices it moves and their
      # position and normal deltas (three floats each per listed vertex).
      class Target
        getter name : String
        getter vertices : Array(Int32)
        getter positions : Array(Float32)
        getter normals : Array(Float32)

        def initialize(@name, @vertices, @positions, @normals)
        end

        # Keeps only the vertices a dense pair of delta arrays actually moves.
        # Non-finite deltas (an exporter slip) are dropped as zero.
        def self.sparse(name : String, positions : Array(Float32), normals : Array(Float32)) : Target
          positions.map! { |x| x.finite? ? x : 0_f32 }
          normals.map! { |x| x.finite? ? x : 0_f32 }
          vertices = [] of Int32
          dp = [] of Float32
          dn = [] of Float32
          (positions.size // 3).times do |v|
            o = v * 3
            next if positions[o] == 0 && positions[o + 1] == 0 && positions[o + 2] == 0 &&
                    normals[o] == 0 && normals[o + 1] == 0 && normals[o + 2] == 0
            vertices << v
            3.times { |c| dp << positions[o + c]; dn << normals[o + c] }
          end
          new(name, vertices, dp, dn)
        end

        # Adds this target's deltas, scaled by `weight`, to the vertices of
        # `positions` and `normals` from vertex `start` on. Weights under
        # MIN_WEIGHT are skipped; returns whether anything was added.
        def add(positions : Array(Float32), normals : Array(Float32), start : Int32, weight : Float32) : Bool
          return false if weight.abs < MIN_WEIGHT || @vertices.empty?
          pp = positions.to_unsafe
          np = normals.to_unsafe
          vs = @vertices.to_unsafe
          dp = @positions.to_unsafe
          dn = @normals.to_unsafe
          w = weight
          @vertices.size.times do |k|
            o = (start + vs[k]) * 3
            d = k * 3
            pp[o] += w * dp[d]
            pp[o + 1] += w * dp[d + 1]
            pp[o + 2] += w * dp[d + 2]
            np[o] += w * dn[d]
            np[o + 1] += w * dn[d + 1]
            np[o + 2] += w * dn[d + 2]
          end
          true
        end
      end

      # A slider's population distribution.
      record Field, mean : Float32, sd : Float32, lo : Float32, hi : Float32

      # How a target follows its field: weight = (value - from) / (to - from),
      # clamped to 0..1. `kind` is "face" or "body" where the file says.
      record Rule, field : String, from : Float32, to : Float32, kind : String = "face"

      # One sex's entry in `heads.json`, `bodies.json` or `people.json`:
      # target rules, the population distribution of each field (face
      # fields under `fields`, body sliders under `sliders`) and the elder
      # and heavy overrides.
      class Spec
        getter rules : Hash(String, Rule)
        getter fields : Hash(String, Field)
        getter elder : Hash(String, Float32)
        getter heavy : Hash(String, Float32)

        def initialize(@rules = {} of String => Rule, @fields = {} of String => Field,
                       @elder = {} of String => Float32, @heavy = {} of String => Float32)
        end

        def self.parse(json : JSON::Any) : Spec
          rules = {} of String => Rule
          json["targets"]?.try(&.as_h?).try &.each do |name, t|
            field = t["field"]?.try(&.as_s?) || t["slider"]?.try(&.as_s?)
            next unless field && (from = Spec.num(t["from"]?)) && (to = Spec.num(t["to"]?))
            kind = t["kind"]?.try(&.as_s?) || (t["slider"]? ? "body" : "face")
            rules[name] = Rule.new(field, from, to, kind)
          end
          fields = {} of String => Field
          {"fields", "sliders"}.each do |key|
            json[key]?.try(&.as_h?).try &.each do |name, f|
              next unless mean = Spec.num(f["mean"]?)
              sd = Spec.num(f["sd"]?) || 0_f32
              fields[name] = Field.new(mean, sd, Spec.num(f["lo"]?) || -Float32::INFINITY, Spec.num(f["hi"]?) || Float32::INFINITY)
            end
          end
          new(rules, fields, Spec.numbers(json["elder"]?), Spec.numbers(json["heavy"]?))
        end

        # Both specs in one; `other` wins where they share a name.
        def merge(other : Spec) : Spec
          Spec.new(@rules.merge(other.rules), @fields.merge(other.fields), @elder.merge(other.elder), @heavy.merge(other.heavy))
        end

        # This spec with every target name and every field name prefixed by
        # `prefix` (for joining two specs whose names clash).
        def prefixed(prefix : String) : Spec
          rules = {} of String => Rule
          @rules.each { |name, r| rules[prefix + name] = r.copy_with(field: prefix + r.field) }
          fields = {} of String => Field
          @fields.each { |name, f| fields[prefix + name] = f }
          elder = {} of String => Float32
          @elder.each { |name, v| elder[prefix + name] = v }
          heavy = {} of String => Float32
          @heavy.each { |name, v| heavy[prefix + name] = v }
          Spec.new(rules, fields, elder, heavy)
        end

        protected def self.num(any : JSON::Any?) : Float32?
          return nil unless any
          (any.as_f? || any.as_i64?.try(&.to_f64)).try(&.to_f32)
        end

        protected def self.numbers(any : JSON::Any?) : Hash(String, Float32)
          result = {} of String => Float32
          any.try(&.as_h?).try &.each { |k, v| (n = num(v)) && (result[k] = n) }
          result
        end

        # The value a field rests at when nothing moves it: the mean of its
        # distribution, else the `from` its targets share.
        def neutral(field : String) : Float32
          @fields[field]?.try(&.mean) || @rules.each_value.find { |r| r.field == field }.try(&.from) || 0_f32
        end

        # Face field values for one person: every field drawn from its
        # distribution (seeded, so the same person gets the same face), then
        # the elder overrides and the heavy ones scaled by `heavy` (0..1)
        # added, then `fixed` values (from the body, such as the neck) pinned.
        def sample(seed : UInt64, elder : Bool, heavy : Float32, fixed = {} of String => Float32) : Hash(String, Float32)
          rng = Random::PCG32.new(seed)
          values = {} of String => Float32
          @fields.keys.sort.each do |name|
            f = @fields[name]
            # Box-Muller; both uniforms are drawn so the stream stays aligned.
            u1 = {rng.rand, 1e-12}.max
            u2 = rng.rand
            z = ::Math.sqrt(-2 * ::Math.log(u1)) * ::Math.cos(2 * ::Math::PI * u2)
            values[name] = (f.mean + f.sd * z).to_f32.clamp(f.lo, f.hi)
          end
          @elder.each { |name, add| values[name] = clamp(name, (values[name]? || neutral(name)) + add) } if elder
          if heavy > 0
            @heavy.each { |name, add| values[name] = clamp(name, (values[name]? || neutral(name)) + add * heavy) }
          end
          fixed.each { |name, value| values[name] = value }
          values
        end

        private def clamp(name : String, value : Float32) : Float32
          (f = @fields[name]?) ? value.clamp(f.lo, f.hi) : value
        end

        # Blend weights, in `names` order, for a set of field values. Fields
        # without a value sit at rest and leave their targets at zero.
        def weights(names : Array(String), values : Hash(String, Float32)) : Array(Float32)
          names.map do |name|
            next 0_f32 unless (rule = @rules[name]?) && (value = values[rule.field]?)
            span = rule.to - rule.from
            span == 0 ? 0_f32 : ((value - rule.from) / span).clamp(0_f32, 1_f32)
          end
        end
      end

      # A base head: every primitive merged into one vertex list, with the
      # region (material) of each vertex and the morph targets over that list.
      class Base
        getter name : String
        getter regions : Array(String)
        getter region_of : Array(UInt8)
        getter positions : Array(Float32)
        getter normals : Array(Float32)
        getter uvs : Array(Float32)
        getter indices : Array(UInt32)
        getter targets : Array(Target)
        # The `skin` primitive's vertex range.
        getter skin_start : Int32
        getter skin_count : Int32

        def initialize(@name, @regions, @region_of, @positions, @normals, @uvs, @indices, @targets, @skin_start, @skin_count)
        end

        def vertex_count : Int32
          @positions.size // 3
        end

        def target_names : Array(String)
          @targets.map(&.name)
        end

        # Base positions and normals plus every target's deltas scaled by its
        # weight (in `targets` order); weights under MIN_WEIGHT are skipped.
        # Normals come back renormalised.
        def blend(weights : Array(Float32)) : Tuple(Array(Float32), Array(Float32))
          positions = @positions.dup
          normals = @normals.dup
          @targets.each_with_index do |target, t|
            target.add(positions, normals, 0, weights[t]? || 0_f32)
          end
          Heads.normalize(normals, 0, vertex_count)
          {positions, normals}
        end
      end

      # Renormalises `count` normals from vertex `start` in place.
      def self.normalize(normals : Array(Float32), start : Int32, count : Int32) : Nil
        np = normals.to_unsafe
        count.times do |i|
          o = (start + i) * 3
          x, y, z = np[o], np[o + 1], np[o + 2]
          length = ::Math.sqrt(x * x + y * y + z * z)
          next if length < 1e-12
          np[o] = x / length
          np[o + 1] = y / length
          np[o + 2] = z / length
        end
      end

      # A deterministic 64-bit seed for a look's face (Crystal's own hashes
      # are seeded per process).
      def self.seed(look : Look) : UInt64
        h = 0xcbf29ce484222325_u64
        {look.skin, look.hair, look.shirt, look.pants, look.shoes, look.accent,
         (look.height * 100_000).to_i, (look.girth * 100_000).to_i,
         look.hair_style.to_s.each_char.sum(&.ord), look.shirt_style.to_s.each_char.sum(&.ord), look.pants_style.to_s.each_char.sum(&.ord),
         look.prop.to_s.each_char.sum(&.ord), look.hat.to_s.each_char.sum(&.ord)}.each do |v|
          h = (h ^ v.to_u64!) &* 0x100000001b3_u64
          h ^= h >> 29
        end
        h
      end

      # How heavy a look is: 0 up to girth 1.1, 1 from girth 1.35 (the heaviest locals).
      def self.heaviness(girth : Float32) : Float32
        ((girth - 1.1_f32) / 0.25_f32).clamp(0_f32, 1_f32)
      end
    end
  end
end
