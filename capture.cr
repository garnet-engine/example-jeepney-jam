require "garnet-engine"

module JeepneyJam
  # Writes renderer output to PNG using Garnet's pure-Crystal screenshot encoder.
  module Capture
    def self.save(renderer, texture, path : String) : Nil
      Garnet::App::Screenshot.write(renderer.readback(texture), path)
    end
  end
end
