# Allocation profiler: samples a backtrace every 32 KB the GC hands out,
# and reports where frames 300-600 of a bench run allocate (garbage made
# every frame is what makes the collector pause the game).
#   ./build tool-metal tools/alloc_profile.cr /tmp/jj-prof
#   JEEPNEY_BENCH=1 JEEPNEY_FRAMES=620 JEEPNEY_CAPTURE=/tmp/jjb /tmp/jj-prof
module AllocProf
  class_property? on = false
  @@busy = false
  @@budget = 0_u64
  STEP = 32_u64 * 1024
  @@hits = {} of String => UInt64
  @@stacks = {} of String => UInt64

  def self.note(size) : Nil
    return unless @@on
    return if @@busy
    @@budget += size
    return if @@budget < STEP
    @@budget -= STEP
    @@busy = true
    frames = caller.reject { |f| f.includes?("GC") || f.includes?("allocprof") || f.includes?("malloc") || f.includes?("src/gc") || f.includes?("primitives") }
    top = frames.first(1).join
    @@hits[top] = (@@hits[top]? || 0_u64) + STEP
    stack = frames.first(14).join("\n")
    @@stacks[stack] = (@@stacks[stack]? || 0_u64) + STEP
    @@busy = false
  end

  def self.report(frames : Int32) : Nil
    STDERR.puts "=== alloc by site (KB/frame) over #{frames} frames"
    @@hits.to_a.sort_by { |(_, b)| -b.to_i64 }.first(40).each { |(k, b)| STDERR.puts "#{(b / frames / 1024).round(1).to_s.rjust(8)}  #{k}" }
    own = {} of String => UInt64
    own3 = {} of String => UInt64
    @@stacks.each do |k, b|
      fs = k.split("\n").reject { |f| f.includes?("/share/crystal/src/") }
      one = fs.first? || "?"
      own[one] = (own[one]? || 0_u64) + b
      three = fs.first(4).join("\n      ")
      own3[three] = (own3[three]? || 0_u64) + b
    end
    STDERR.puts "=== by first non-stdlib frame"
    own.to_a.sort_by { |(_, b)| -b.to_i64 }.first(45).each { |(k, b)| STDERR.puts "#{(b / frames / 1024).round(1).to_s.rjust(8)}  #{k}" }
    STDERR.puts "=== stacks"
    own3.to_a.sort_by { |(_, b)| -b.to_i64 }.first(25).each { |(k, b)| STDERR.puts "#{(b / frames / 1024).round(1).to_s.rjust(8)}  #{k}" }
  end
end

module GC
  def self.malloc(size : LibC::SizeT) : Void*
    AllocProf.note(size)
    previous_def
  end

  def self.malloc_atomic(size : LibC::SizeT) : Void*
    AllocProf.note(size)
    previous_def
  end

  def self.realloc(ptr : Void*, size : LibC::SizeT) : Void*
    AllocProf.note(size)
    previous_def
  end
end

require "../desktop"
