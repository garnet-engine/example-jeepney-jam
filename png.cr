require "compress/zlib"

module JeepneyJam
  # A small PNG reader for the characters' detail atlases: 8- or 16-bit grey,
  # grey + alpha, RGB or RGBA, not interlaced. Returns top-down RGBA8 rows (16-bit
  # samples keep their high byte; missing alpha is opaque).
  module PNG
    SIGNATURE = Bytes[137, 80, 78, 71, 13, 10, 26, 10]

    def self.read(path : String) : Tuple(Int32, Int32, Bytes)
      decode(File.open(path, "rb", &.getb_to_end), path)
    end

    def self.decode(bytes : Bytes, name = "PNG") : Tuple(Int32, Int32, Bytes)
      raise "#{name}: not a PNG" unless bytes.size > 33 && bytes[0, 8] == SIGNATURE
      width = height = depth = color = 0
      compressed = IO::Memory.new
      at = 8
      while at + 8 <= bytes.size
        length = IO::ByteFormat::BigEndian.decode(UInt32, bytes[at, 4]).to_i
        type = String.new(bytes[at + 4, 4])
        data = bytes[at + 8, length]
        case type
        when "IHDR"
          width = IO::ByteFormat::BigEndian.decode(UInt32, data[0, 4]).to_i
          height = IO::ByteFormat::BigEndian.decode(UInt32, data[4, 4]).to_i
          depth, color = data[8].to_i, data[9].to_i
          raise "#{name}: interlaced PNGs are not supported" unless data[12] == 0
        when "IDAT" then compressed.write(data)
        when "IEND" then break
        end
        at += 12 + length
      end
      channels = {0 => 1, 2 => 3, 4 => 2, 6 => 4}[color]? || raise "#{name}: unsupported PNG colour type #{color}"
      raise "#{name}: unsupported PNG bit depth #{depth}" unless depth == 8 || depth == 16
      raise "#{name}: bad PNG size" unless width > 0 && height > 0
      sample = depth // 8
      pixel = channels * sample
      stride = width * pixel
      compressed.rewind
      raw = Bytes.new((stride + 1) * height)
      Compress::Zlib::Reader.open(compressed) { |z| z.read_fully(raw) }
      rows = Bytes.new(stride * height)
      previous = Bytes.new(stride)
      height.times do |y|
        filter = raw[y * (stride + 1)]
        line = raw[y * (stride + 1) + 1, stride]
        row = rows[y * stride, stride]
        stride.times do |i|
          a = i >= pixel ? row[i - pixel].to_i : 0
          b = previous[i].to_i
          c = i >= pixel ? previous[i - pixel].to_i : 0
          predicted = case filter
                      when 0 then 0
                      when 1 then a
                      when 2 then b
                      when 3 then (a + b) // 2
                      when 4
                        p = a + b - c
                        pa, pb, pc = (p - a).abs, (p - b).abs, (p - c).abs
                        pa <= pb && pa <= pc ? a : (pb <= pc ? b : c)
                      else raise "#{name}: bad PNG filter #{filter}"
                      end
          row[i] = (line[i].to_i + predicted).to_u8!
        end
        previous = row
      end
      rgba = Bytes.new(width * height * 4)
      (width * height).times do |p|
        s = p * pixel
        o = p * 4
        if channels >= 3
          3.times { |k| rgba[o + k] = rows[s + k * sample] }
        else
          3.times { |k| rgba[o + k] = rows[s] }
        end
        rgba[o + 3] = channels == 4 ? rows[s + 3 * sample] : (channels == 2 ? rows[s + sample] : 255_u8)
      end
      {width, height, rgba}
    end
  end
end
