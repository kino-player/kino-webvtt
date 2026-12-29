module Kino::WebVTT
  class Reader
    def initialize(@content : String)
    end

    def initialize(io : IO)
      @content = io.gets_to_end
    end

    def self.parse(input : String | IO) : Document
      new(input).read
    end

    def parse : Document
      read
    end

    def read : Document
      lines = split_lines(@content)
      raise Error.new("Empty WebVTT document") if lines.empty?

      first_line = lines[0]
      # Strip optional UTF-8 BOM
      first_line = first_line[1..] if first_line.starts_with?('\uFEFF')

      header_comment = parse_header(first_line)
      doc = Document.new(header_comment: header_comment)

      idx = 1
      # Skip any header metadata lines until the first blank line (if any non-blank header lines exist)
      # Per WebVTT spec, header ends at the first blank line; blocks follow.
      while idx < lines.size && !lines[idx].empty?
        idx += 1
      end

      while idx < lines.size
        # Skip blank lines
        while idx < lines.size && lines[idx].empty?
          idx += 1
        end
        break if idx >= lines.size

        # Collect block lines until next blank line or EOF
        block = [] of String
        while idx < lines.size && !lines[idx].empty?
          block << lines[idx]
          idx += 1
        end

        process_block(block, doc)
      end

      doc
    end

    private def parse_header(line : String) : String?
      unless line.starts_with?("WEBVTT")
        raise Error.new("Invalid WebVTT header: expected 'WEBVTT', got #{line.inspect}")
      end

      if line.size > 6
        sep = line[6]
        unless sep == ' ' || sep == '\t'
          raise Error.new("Invalid WebVTT header: unexpected character after 'WEBVTT' in #{line.inspect}")
        end
        rest = line[7..].strip
        rest.empty? ? nil : rest
      else
        nil
      end
    end

    private def process_block(block : Array(String), doc : Document) : Nil
      return if block.empty?
      first = block[0]

      # NOTE block
      if first == "NOTE" || first.starts_with?("NOTE ") || first.starts_with?("NOTE\t")
        note_lines = [] of String
        inline_note = first.size > 4 ? first[4..].strip : ""
        note_lines << inline_note unless inline_note.empty?
        block[1..].each { |l| note_lines << l }
        doc.notes << note_lines.join("\n")
        return
      end

      # STYLE block
      if first.rstrip == "STYLE"
        css = block[1..].join("\n")
        doc.styles << css unless css.empty?
        return
      end

      # REGION block
      if first.rstrip == "REGION"
        doc.regions << parse_region(block[1..])
        return
      end

      # Cue block
      if first.includes?("-->")
        cue = parse_cue(nil, first, block[1..])
        doc.cues << cue
      elsif block.size >= 2 && block[1].includes?("-->")
        cue = parse_cue(first, block[1], block[2..])
        doc.cues << cue
      end
    end

    private def parse_region(lines : Array(String)) : Region
      region = Region.new
      lines.each do |line|
        line.split do |token|
          colon = token.index(':')
          next unless colon && colon > 0 && colon < token.size - 1
          key = token[0...colon]
          val = token[(colon + 1)..]
          case key
          when "id"             then region.id = val
          when "width"          then region.width = val
          when "lines"          then region.lines = val.to_i?
          when "regionanchor"   then region.region_anchor = val
          when "viewportanchor" then region.viewport_anchor = val
          when "scroll"         then region.scroll = val
          end
        end
      end
      region
    end

    private def parse_cue(id : String?, timing_line : String, payload_lines : Array(String)) : Cue
      arrow_idx = timing_line.index("-->")
      raise Error.new("Invalid cue timing line: #{timing_line.inspect}") unless arrow_idx

      start_str = timing_line[0...arrow_idx].strip
      rest = timing_line[(arrow_idx + 3)..].lstrip

      ws_idx = rest.index(/[ \t]/)
      if ws_idx
        end_str = rest[0...ws_idx]
        settings_str = rest[(ws_idx + 1)..].strip
      else
        end_str = rest.strip
        settings_str = ""
      end

      start_time = Timestamp.parse(start_str)
      end_time = Timestamp.parse(end_str)
      settings = settings_str.empty? ? CueSettings.new : CueSettings.parse(settings_str)
      text = payload_lines.join("\n")

      Cue.new(
        start_time: start_time,
        end_time: end_time,
        text: text,
        id: id,
        settings: settings,
      )
    end

    private def split_lines(content : String) : Array(String)
      # Normalize \r\n and \r to \n
      normalized = content.gsub("\r\n", "\n").gsub('\r', '\n')
      normalized.split('\n')
    end
  end
end
