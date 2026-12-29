module Kino::WebVTT
  class Error < Exception
  end

  # Parse a WebVTT document from a `String` or `IO`.
  def self.parse(input : String | IO) : Document
    Reader.new(input).read
  end

  # Detect whether `data` starts with a valid `WEBVTT` signature (allowing an optional UTF-8 BOM).
  def self.detect?(data : Bytes | String) : Bool
    bytes = data.is_a?(String) ? data.to_slice : data
    offset = 0

    # Optional UTF-8 BOM (EF BB BF)
    if bytes.size >= 3 && bytes[0] == 0xEF_u8 && bytes[1] == 0xBB_u8 && bytes[2] == 0xBF_u8
      offset = 3
    end

    # Must have at least "WEBVTT" (6 bytes)
    return false if bytes.size - offset < 6

    return false unless bytes[offset] == 'W'.ord.to_u8 &&
                        bytes[offset + 1] == 'E'.ord.to_u8 &&
                        bytes[offset + 2] == 'B'.ord.to_u8 &&
                        bytes[offset + 3] == 'V'.ord.to_u8 &&
                        bytes[offset + 4] == 'T'.ord.to_u8 &&
                        bytes[offset + 5] == 'T'.ord.to_u8

    after = offset + 6
    return true if after == bytes.size

    next_byte = bytes[after]
    next_byte == ' '.ord.to_u8 ||
      next_byte == '\t'.ord.to_u8 ||
      next_byte == '\n'.ord.to_u8 ||
      next_byte == '\r'.ord.to_u8
  end

  # Write a WebVTT `Document` to an `IO`.
  def self.write(document : Document, io : IO) : Nil
    Writer.new(io).write(document)
  end

  # Serialize a WebVTT `Document` to a `String`.
  def self.to_vtt(document : Document) : String
    Writer.to_s(document)
  end
end

require "./kino-webvtt/timestamp"
require "./kino-webvtt/types"
require "./kino-webvtt/markup"
require "./kino-webvtt/reader"
require "./kino-webvtt/writer"
require "./kino-webvtt/mp4"
