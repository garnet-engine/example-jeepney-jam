require "garnet-engine/desktop"
require "./plugin"

lib LibGC
  fun expand_hp = GC_expand_hp(bytes : LibC::SizeT) : LibC::Int
  fun set_free_space_divisor = GC_set_free_space_divisor(value : LibC::ULong)
end

# Moderate initial heap keeps GC overhead low without reserving excess RSS.
LibGC.expand_hp(LibC::SizeT.new(160 * 1024 * 1024))
LibGC.set_free_space_divisor(LibC::ULong.new(3))

capture = ENV["JEEPNEY_CAPTURE"]?
autoplay = ENV["JEEPNEY_AUTOPLAY"]?.try(&.to_f)
ENV["JEEPNEY_RECORDS"] ||= File.join(capture, "records.json") if capture
ENV["JEEPNEY_RECORDS"] ||= File.join(Dir.tempdir, "jeepney-jam-autoplay-records.json") if autoplay

world = Garnet::World.new
world.add_plugins(
  Garnet::DefaultPlugins.new(
    project_dir: __DIR__,
    title: "Jeepney Jam",
    width: 1280,
    height: 800,
    min_size: {800, 500},
    visible: capture.nil?,
    pause_when_unfocused: capture.nil? && autoplay.nil?,
    capture_from_env: capture.nil?,
    input_tick_mode: :frame,
  )
)
world.add_plugin(JeepneyJam::Plugin.new(
  sound: capture.nil? && ENV["JEEPNEY_MUTE"]?.nil?,
  autoplay_limit: autoplay,
  pause_on_suspend: capture.nil? && autoplay.nil?,
))
world.add_plugin(JeepneyJam::SmokePlugin.new(capture)) if capture
world.run
