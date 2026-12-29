module Kino::WebVTT
  struct CueSettings
    property vertical : String?
    property line : String?
    property position : String?
    property size : String?
    property align : String?
    property region : String?

    def initialize(
      @vertical : String? = nil,
      @line : String? = nil,
      @position : String? = nil,
      @size : String? = nil,
      @align : String? = nil,
      @region : String? = nil,
    )
    end

    def empty? : Bool
      @vertical.nil? && @line.nil? && @position.nil? && @size.nil? && @align.nil? && @region.nil?
    end

    def self.parse(raw : String) : CueSettings
      settings = CueSettings.new
      raw.split do |token|
        colon = token.index(':')
        next unless colon && colon > 0 && colon < token.size - 1
        key = token[0...colon]
        val = token[(colon + 1)..]
        case key
        when "vertical" then settings.vertical = val
        when "line"     then settings.line = val
        when "position" then settings.position = val
        when "size"     then settings.size = val
        when "align"    then settings.align = val
        when "region"   then settings.region = val
        end
      end
      settings
    end

    def to_s(io : IO) : Nil
      first = true
      emit = ->(key : String, val : String?) do
        return unless val
        io << ' ' unless first
        first = false
        io << key << ':' << val
      end

      emit.call("vertical", @vertical)
      emit.call("line", @line)
      emit.call("position", @position)
      emit.call("size", @size)
      emit.call("align", @align)
      emit.call("region", @region)
    end
  end

  struct Span
    getter text : String
    getter? bold : Bool
    getter? italic : Bool
    getter? underline : Bool
    getter voice : String?
    getter classes : Array(String)
    getter lang : String?
    getter timestamp : Float64?

    def initialize(
      @text : String,
      @bold : Bool = false,
      @italic : Bool = false,
      @underline : Bool = false,
      @voice : String? = nil,
      @classes : Array(String) = [] of String,
      @lang : String? = nil,
      @timestamp : Float64? = nil,
    )
    end
  end

  struct Cue
    getter id : String?
    getter start_time : Float64
    getter end_time : Float64
    getter text : String
    getter plain_text : String
    getter spans : Array(Span)
    getter settings : CueSettings

    def initialize(
      @start_time : Float64,
      @end_time : Float64,
      @text : String,
      @id : String? = nil,
      @settings : CueSettings = CueSettings.new,
      spans : Array(Span)? = nil,
      plain_text : String? = nil,
    )
      if spans && plain_text
        @spans = spans
        @plain_text = plain_text
      else
        parsed_spans, parsed_plain = Markup.parse(@text)
        @spans = spans || parsed_spans
        @plain_text = plain_text || parsed_plain
      end
    end

    def duration : Float64
      @end_time - @start_time
    end
  end

  struct Region
    property id : String
    property width : String?
    property lines : Int32?
    property region_anchor : String?
    property viewport_anchor : String?
    property scroll : String?

    def initialize(
      @id : String = "",
      @width : String? = nil,
      @lines : Int32? = nil,
      @region_anchor : String? = nil,
      @viewport_anchor : String? = nil,
      @scroll : String? = nil,
    )
    end
  end

  class Document
    property header_comment : String?
    property styles : Array(String)
    property regions : Array(Region)
    property cues : Array(Cue)
    property notes : Array(String)

    def initialize(
      @header_comment : String? = nil,
      @styles : Array(String) = [] of String,
      @regions : Array(Region) = [] of Region,
      @cues : Array(Cue) = [] of Cue,
      @notes : Array(String) = [] of String,
    )
    end

    def to_vtt : String
      Writer.to_s(self)
    end

    def to_s(io : IO) : Nil
      Writer.new(io).write(self)
    end
  end
end
