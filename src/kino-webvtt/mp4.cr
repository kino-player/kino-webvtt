module Kino::WebVTT
  # Decode an ISO BMFF / MP4 `wvtt` sample into `Array(Cue)`.
  #
  # Parses `vttc` (VTTCueBox) boxes containing `iden` (CueIDBox), `sttg`
  # (CueSettingsBox), and `payl` (CuePayloadBox) sub-boxes, and handles
  # `vtte` (VTTEmptyCueBox) and `vtta` (VTTAdditionalTextBox) boxes.
  def self.decode_mp4_sample(data : Bytes, start_time : Float64, end_time : Float64) : Array(Cue)
    MP4.decode_sample(data, start_time, end_time)
  end

  module MP4
    def self.decode_sample(data : Bytes, start_time : Float64, end_time : Float64) : Array(Cue)
      cues = [] of Cue
      each_box(data) do |box_type, payload|
        case box_type
        when "vttc"
          cues << decode_vttc(payload, start_time, end_time)
        when "vtte", "vtta"
          # vtte: empty cue box (no active cues); vtta: additional comment text
        end
      end
      cues
    end

    private def self.decode_vttc(payload : Bytes, start_time : Float64, end_time : Float64) : Cue
      id : String? = nil
      settings = CueSettings.new
      text = ""

      each_box(payload) do |sub_type, sub_payload|
        case sub_type
        when "iden"
          id = String.new(sub_payload)
        when "sttg"
          settings = CueSettings.parse(String.new(sub_payload))
        when "payl"
          text = String.new(sub_payload)
        end
      end

      Cue.new(
        start_time: start_time,
        end_time: end_time,
        text: text,
        id: id,
        settings: settings,
      )
    end

    private def self.each_box(data : Bytes, & : String, Bytes ->) : Nil
      offset = 0
      total = data.size

      while offset < total
        if total - offset < 8
          raise Error.new("Truncated ISO BMFF box header at offset #{offset}")
        end

        size32 = read_u32_be(data, offset)
        box_type = String.new(data[offset + 4, 4])
        header_size = 8_u64

        box_size : UInt64 = case size32
        when 0_u32
          (total - offset).to_u64
        when 1_u32
          if total - offset < 16
            raise Error.new("Truncated ISO BMFF 64-bit box size for '#{box_type}' at offset #{offset}")
          end
          header_size = 16_u64
          read_u64_be(data, offset + 8)
        else
          size32.to_u64
        end

        if box_size < header_size
          raise Error.new("Invalid ISO BMFF box size #{box_size} for '#{box_type}' at offset #{offset}")
        end

        if box_size > (total - offset).to_u64
          raise Error.new("ISO BMFF box '#{box_type}' exceeds buffer bounds (#{box_size} > #{total - offset})")
        end

        payload_offset = offset + header_size.to_i
        payload_len = (box_size - header_size).to_i
        yield box_type, data[payload_offset, payload_len]

        offset += box_size.to_i
      end
    end

    private def self.read_u32_be(data : Bytes, offset : Int32) : UInt32
      (data[offset].to_u32 << 24) |
        (data[offset + 1].to_u32 << 16) |
        (data[offset + 2].to_u32 << 8) |
        data[offset + 3].to_u32
    end

    private def self.read_u64_be(data : Bytes, offset : Int32) : UInt64
      (read_u32_be(data, offset).to_u64 << 32) | read_u32_be(data, offset + 4).to_u64
    end
  end
end
