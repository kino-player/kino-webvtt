module Kino::WebVTT
  module Markup
    private struct TagFrame
      getter name : String
      getter classes : Array(String)
      getter voice : String?
      getter lang : String?

      def initialize(@name : String, @classes : Array(String) = [] of String, @voice : String? = nil, @lang : String? = nil)
      end
    end

    # Decode WebVTT / HTML character entities in cue text.
    def self.decode_entities(text : String) : String
      return text unless text.includes?('&')

      String.build(text.bytesize) do |io|
        i = 0
        len = text.size
        while i < len
          ch = text[i]
          if ch == '&'
            semi = text.index(';', i + 1)
            if semi && (semi - i) <= 12
              entity = text[(i + 1)...semi]
              if decoded = resolve_entity(entity)
                io << decoded
                i = semi + 1
                next
              end
            end
          end
          io << ch
          i += 1
        end
      end
    end

    # Parse WebVTT cue payload text into styled `Span` runs and plain text.
    def self.parse(text : String) : {Array(Span), String}
      spans = [] of Span
      plain = String::Builder.new
      stack = [] of TagFrame
      current_timestamp : Float64? = nil

      i = 0
      len = text.size

      while i < len
        lt = text.index('<', i)
        if lt.nil?
          emit_text(text[i..], stack, current_timestamp, spans, plain)
          break
        end

        if lt > i
          emit_text(text[i...lt], stack, current_timestamp, spans, plain)
        end

        gt = text.index('>', lt + 1)
        if gt.nil?
          # Unclosed '<': treat remainder as literal text
          emit_text(text[lt..], stack, current_timestamp, spans, plain)
          break
        end

        tag_content = text[(lt + 1)...gt]
        if tag_content.empty?
          emit_text("<>", stack, current_timestamp, spans, plain)
          i = gt + 1
          next
        end

        if tag_content.starts_with?('/')
          close_name = tag_content[1..].strip.downcase
          pop_tag(stack, close_name)
        elsif ts = Timestamp.parse?(tag_content)
          current_timestamp = ts
        elsif frame = parse_open_tag(tag_content)
          stack << frame
        else
          # Not a recognized WebVTT tag; treat literally
          emit_text(text[lt..gt], stack, current_timestamp, spans, plain)
        end

        i = gt + 1
      end

      {spans, plain.to_s}
    end

    private def self.emit_text(
      raw : String,
      stack : Array(TagFrame),
      timestamp : Float64?,
      spans : Array(Span),
      plain : String::Builder,
    ) : Nil
      decoded = decode_entities(raw)
      return if decoded.empty?

      plain << decoded

      bold = false
      italic = false
      underline = false
      voice : String? = nil
      lang : String? = nil
      classes = [] of String

      stack.each do |frame|
        case frame.name
        when "b" then bold = true
        when "i" then italic = true
        when "u" then underline = true
        end
        voice = frame.voice if frame.voice
        lang = frame.lang if frame.lang
        frame.classes.each { |c| classes << c }
      end

      spans << Span.new(
        text: decoded,
        bold: bold,
        italic: italic,
        underline: underline,
        voice: voice,
        classes: classes,
        lang: lang,
        timestamp: timestamp,
      )
    end

    private def self.parse_open_tag(content : String) : TagFrame?
      # Split into head (tagname[.class1.class2]) and optional annotation (after first space/tab)
      ws_idx = content.index(/[ \t]/)
      if ws_idx
        head = content[0...ws_idx]
        tag_annotation = decode_entities(content[(ws_idx + 1)..].strip)
      else
        head = content
        tag_annotation = nil
      end

      parts = head.split('.')
      name = parts[0].downcase
      return nil unless name.in?("b", "i", "u", "c", "v", "lang", "ruby", "rt")

      classes = parts.size > 1 ? parts[1..].reject(&.empty?) : [] of String
      voice = (name == "v" && tag_annotation && !tag_annotation.empty?) ? tag_annotation : nil
      lang = (name == "lang" && tag_annotation && !tag_annotation.empty?) ? tag_annotation : nil

      TagFrame.new(name: name, classes: classes, voice: voice, lang: lang)
    end

    private def self.pop_tag(stack : Array(TagFrame), name : String) : Nil
      idx = stack.rindex { |f| f.name == name }
      return unless idx
      stack.delete_at(idx)
    end

    private def self.resolve_entity(entity : String) : String?
      case entity
      when "amp"  then "&"
      when "lt"   then "<"
      when "gt"   then ">"
      when "nbsp" then "\u00A0"
      when "lrm"  then "\u200E"
      when "rlm"  then "\u200F"
      when "quot" then "\""
      when "apos" then "'"
      else
        if entity.starts_with?('#')
          num_str = entity[1..]
          codepoint = if num_str.starts_with?('x') || num_str.starts_with?('X')
                        num_str[1..].to_i?(16)
                      else
                        num_str.to_i?(10)
                      end
          if codepoint && codepoint >= 0 && codepoint <= 0x10FFFF && !(codepoint >= 0xD800 && codepoint <= 0xDFFF)
            codepoint.chr.to_s
          end
        end
      end
    end
  end
end
