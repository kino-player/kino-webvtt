module Kino::WebVTT
  class Writer
    def initialize(@io : IO, @always_hours : Bool = true)
    end

    def self.write(document : Document, io : IO, always_hours : Bool = true) : Nil
      new(io, always_hours: always_hours).write(document)
    end

    def self.to_s(document : Document, always_hours : Bool = true) : String
      String.build do |io|
        write(document, io, always_hours: always_hours)
      end
    end

    def self.to_s(cues : Enumerable(Cue), header_comment : String? = nil, always_hours : Bool = true) : String
      String.build do |io|
        writer = new(io, always_hours: always_hours)
        writer.write_header(header_comment)
        writer.write_cues(cues)
      end
    end

    def write(document : Document) : Nil
      write_header(document.header_comment)

      document.regions.each do |region|
        write_region(region)
      end

      document.styles.each do |style|
        write_style(style)
      end

      write_cues(document.cues)
    end

    def write_header(comment : String? = nil) : Nil
      @io << "WEBVTT"
      if comment && !comment.empty?
        @io << ' ' << comment
      end
      @io << '\n'
    end

    def write_region(region : Region) : Nil
      @io << "\nREGION\n"
      @io << "id:" << region.id << '\n' unless region.id.empty?
      if width = region.width
        @io << "width:" << width << '\n'
      end
      if lines = region.lines
        @io << "lines:" << lines << '\n'
      end
      if anchor = region.region_anchor
        @io << "regionanchor:" << anchor << '\n'
      end
      if v_anchor = region.viewport_anchor
        @io << "viewportanchor:" << v_anchor << '\n'
      end
      if scroll = region.scroll
        @io << "scroll:" << scroll << '\n'
      end
    end

    def write_style(css : String) : Nil
      @io << "\nSTYLE\n"
      @io << css
      @io << '\n' unless css.ends_with?('\n')
    end

    def write_cues(cues : Enumerable(Cue)) : Nil
      cues.each do |cue|
        write_cue(cue)
      end
    end

    def write_cue(cue : Cue) : Nil
      @io << '\n'
      if id = cue.id
        @io << id << '\n'
      end
      Timestamp.format(cue.start_time, @io, always_hours: @always_hours)
      @io << " --> "
      Timestamp.format(cue.end_time, @io, always_hours: @always_hours)
      unless cue.settings.empty?
        @io << ' '
        cue.settings.to_s(@io)
      end
      @io << '\n'
      @io << cue.text
      @io << '\n' unless cue.text.ends_with?('\n')
    end
  end
end
