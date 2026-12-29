module Kino::WebVTT
  module Timestamp
    # Parse a WebVTT timestamp (`MM:SS.mmm` or `HH:MM:SS.mmm`) into seconds.
    # Raises `Kino::WebVTT::Error` if invalid.
    def self.parse(str : String) : Float64
      parse?(str) || raise Error.new("Invalid WebVTT timestamp: #{str.inspect}")
    end

    # Parse a WebVTT timestamp (`MM:SS.mmm` or `HH:MM:SS.mmm`) into seconds,
    # returning `nil` if the format is invalid.
    def self.parse?(str : String) : Float64?
      s = str.strip
      return nil if s.empty?

      dot_idx = s.rindex('.')
      return nil unless dot_idx

      ms_part = s[(dot_idx + 1)..]
      return nil unless ms_part.size == 3 && all_digits?(ms_part)
      ms = ms_part.to_i

      time_part = s[0...dot_idx]
      parts = time_part.split(':')

      case parts.size
      when 2
        mm_str, ss_str = parts[0], parts[1]
        return nil unless mm_str.size == 2 && ss_str.size == 2
        return nil unless all_digits?(mm_str) && all_digits?(ss_str)
        hours = 0
        minutes = mm_str.to_i
        seconds = ss_str.to_i
      when 3
        hh_str, mm_str, ss_str = parts[0], parts[1], parts[2]
        return nil unless hh_str.size >= 2 && mm_str.size == 2 && ss_str.size == 2
        return nil unless all_digits?(hh_str) && all_digits?(mm_str) && all_digits?(ss_str)
        hours = hh_str.to_i
        minutes = mm_str.to_i
        seconds = ss_str.to_i
      else
        return nil
      end

      return nil if minutes >= 60 || seconds >= 60

      hours * 3600.0 + minutes * 60.0 + seconds + (ms / 1000.0)
    end

    # Format seconds into a WebVTT timestamp (`HH:MM:SS.mmm` or `MM:SS.mmm`).
    def self.format(seconds : Float64, io : IO, always_hours : Bool = true) : Nil
      clamped = seconds < 0.0 ? 0.0 : seconds
      total_ms = (clamped * 1000.0).round.to_i64
      ms = total_ms % 1000
      total_s = total_ms // 1000
      s = total_s % 60
      total_m = total_s // 60
      m = total_m % 60
      h = total_m // 60

      if always_hours || h > 0
        io.printf("%02d:%02d:%02d.%03d", h, m, s, ms)
      else
        io.printf("%02d:%02d.%03d", m, s, ms)
      end
    end

    def self.format(seconds : Float64, always_hours : Bool = true) : String
      String.build do |io|
        format(seconds, io, always_hours: always_hours)
      end
    end

    private def self.all_digits?(str : String) : Bool
      return false if str.empty?
      str.each_byte do |b|
        return false unless b >= '0'.ord.to_u8 && b <= '9'.ord.to_u8
      end
      true
    end
  end
end
