require "spec"
require "../src/kino-webvtt"

private def make_mp4_box(box_type : String, payload : Bytes) : Bytes
  size = (8 + payload.size).to_u32
  io = IO::Memory.new
  io.write_bytes(size, IO::ByteFormat::BigEndian)
  io << box_type
  io.write(payload)
  io.to_slice
end

private def make_mp4_box_64(box_type : String, payload : Bytes) : Bytes
  size = (16 + payload.size).to_u64
  io = IO::Memory.new
  io.write_bytes(1_u32, IO::ByteFormat::BigEndian)
  io << box_type
  io.write_bytes(size, IO::ByteFormat::BigEndian)
  io.write(payload)
  io.to_slice
end

describe Kino::WebVTT do
  describe ".detect?" do
    it "detects valid WebVTT strings and bytes" do
      Kino::WebVTT.detect?("WEBVTT").should be_true
      Kino::WebVTT.detect?("WEBVTT\n\n00:00.000 --> 00:01.000\nHi").should be_true
      Kino::WebVTT.detect?("WEBVTT\r\n").should be_true
      Kino::WebVTT.detect?("WEBVTT - My Title\n").should be_true
      Kino::WebVTT.detect?("WEBVTT\tTitle\n").should be_true
      Kino::WebVTT.detect?("\uFEFFWEBVTT\n").should be_true

      bom_bytes = Bytes[0xEF, 0xBB, 0xBF, 'W'.ord, 'E'.ord, 'B'.ord, 'V'.ord, 'T'.ord, 'T'.ord, '\n'.ord]
      Kino::WebVTT.detect?(bom_bytes).should be_true
    end

    it "rejects non-WebVTT content" do
      Kino::WebVTT.detect?("").should be_false
      Kino::WebVTT.detect?("WEBVT").should be_false
      Kino::WebVTT.detect?("WEBVTTX\n").should be_false
      Kino::WebVTT.detect?("1\n00:00:01,000 --> 00:00:02,000\nHello").should be_false
      Kino::WebVTT.detect?(Bytes[0x00, 0x01, 0x02]).should be_false
    end
  end

  describe "Timestamp" do
    it "parses short and long timestamps" do
      Kino::WebVTT::Timestamp.parse("00:00.000").should eq(0.0)
      Kino::WebVTT::Timestamp.parse("01:02.500").should be_close(62.5, 1e-6)
      Kino::WebVTT::Timestamp.parse("00:01:02.500").should be_close(62.5, 1e-6)
      Kino::WebVTT::Timestamp.parse("02:30:45.125").should be_close(9045.125, 1e-6)
      Kino::WebVTT::Timestamp.parse("100:00:00.000").should be_close(360000.0, 1e-6)
    end

    it "rejects invalid timestamps" do
      expect_raises(Kino::WebVTT::Error) { Kino::WebVTT::Timestamp.parse("1:02.500") }
      expect_raises(Kino::WebVTT::Error) { Kino::WebVTT::Timestamp.parse("00:60.000") }
      expect_raises(Kino::WebVTT::Error) { Kino::WebVTT::Timestamp.parse("60:00.000") }
      expect_raises(Kino::WebVTT::Error) { Kino::WebVTT::Timestamp.parse("00:01.50") }
      expect_raises(Kino::WebVTT::Error) { Kino::WebVTT::Timestamp.parse("00:01,500") }
    end

    it "formats timestamps accurately including rounding edge cases" do
      Kino::WebVTT::Timestamp.format(0.0).should eq("00:00:00.000")
      Kino::WebVTT::Timestamp.format(62.5).should eq("00:01:02.500")
      Kino::WebVTT::Timestamp.format(62.5, always_hours: false).should eq("01:02.500")
      Kino::WebVTT::Timestamp.format(3661.005, always_hours: false).should eq("01:01:01.005")
      Kino::WebVTT::Timestamp.format(59.9996).should eq("00:01:00.000")
    end
  end

  describe "Reader" do
    it "parses a full WebVTT document with BOM, header comment, REGION, STYLE, NOTE, and cues" do
      vtt = "\uFEFFWEBVTT - Sample Subtitles\r\n" \
            "\r\n" \
            "NOTE This is a single-line comment\r\n" \
            "\r\n" \
            "REGION\r\n" \
            "id:fred\r\n" \
            "width:40%\r\n" \
            "lines:3\r\n" \
            "regionanchor:0%,100%\r\n" \
            "viewportanchor:10%,90%\r\n" \
            "scroll:up\r\n" \
            "\r\n" \
            "STYLE\r\n" \
            "::cue {\r\n" \
            "  color: white;\r\n" \
            "}\r\n" \
            "\r\n" \
            "NOTE\r\n" \
            "Multi-line comment\r\n" \
            "spanning two lines\r\n" \
            "\r\n" \
            "cue-1\r\n" \
            "00:01.000 --> 00:04.500 vertical:rl line:80% position:50% size:60% align:center region:fred\r\n" \
            "Hello world!\r\n" \
            "Second line.\r\n" \
            "\r\n" \
            "00:01:05.250 --> 00:01:10.000\r\n" \
            "Long timestamp cue\r\n"

      doc = Kino::WebVTT.parse(IO::Memory.new(vtt))

      doc.header_comment.should eq("- Sample Subtitles")
      doc.notes.size.should eq(2)
      doc.notes[0].should eq("This is a single-line comment")
      doc.notes[1].should eq("Multi-line comment\nspanning two lines")

      doc.regions.size.should eq(1)
      region = doc.regions[0]
      region.id.should eq("fred")
      region.width.should eq("40%")
      region.lines.should eq(3)
      region.region_anchor.should eq("0%,100%")
      region.viewport_anchor.should eq("10%,90%")
      region.scroll.should eq("up")

      doc.styles.size.should eq(1)
      doc.styles[0].should eq("::cue {\n  color: white;\n}")

      doc.cues.size.should eq(2)

      cue1 = doc.cues[0]
      cue1.id.should eq("cue-1")
      cue1.start_time.should be_close(1.0, 1e-6)
      cue1.end_time.should be_close(4.5, 1e-6)
      cue1.duration.should be_close(3.5, 1e-6)
      cue1.text.should eq("Hello world!\nSecond line.")
      cue1.plain_text.should eq("Hello world!\nSecond line.")
      cue1.settings.vertical.should eq("rl")
      cue1.settings.line.should eq("80%")
      cue1.settings.position.should eq("50%")
      cue1.settings.size.should eq("60%")
      cue1.settings.align.should eq("center")
      cue1.settings.region.should eq("fred")

      cue2 = doc.cues[1]
      cue2.id.should be_nil
      cue2.start_time.should be_close(65.25, 1e-6)
      cue2.end_time.should be_close(70.0, 1e-6)
      cue2.plain_text.should eq("Long timestamp cue")
      cue2.settings.empty?.should be_true
    end

    it "raises Error on invalid header" do
      expect_raises(Kino::WebVTT::Error) { Kino::WebVTT.parse("NOT_WEBVTT\n\n00:00.000 --> 00:01.000\nHi") }
      expect_raises(Kino::WebVTT::Error) { Kino::WebVTT.parse("WEBVTTX\n") }
      expect_raises(Kino::WebVTT::Error) { Kino::WebVTT.parse("") }
    end

    it "parses inline tags (<b>, <i>, <u>, <v>, <c>, <lang>, karaoke timestamps) and HTML entities" do
      vtt = <<-VTT
      WEBVTT

      00:00:01.000 --> 00:00:05.000
      <v.loud Alice>Hello <b>bold &amp; <i>italic</i></b> <u>under</u> <c.yellow.bg_black>styled</c> <lang fr>bonjour</lang></v>

      00:00:06.000 --> 00:00:10.000
      Karaoke <00:00:07.500>word1 <00:00:08.250>word2

      00:00:11.000 --> 00:00:13.000
      Entities: &lt;tag&gt; &amp; &nbsp;&lrm;&rlm;
      VTT

      doc = Kino::WebVTT.parse(vtt)
      doc.cues.size.should eq(3)

      # Cue 1: nested styling + voice + classes + lang
      c1 = doc.cues[0]
      c1.plain_text.should eq("Hello bold & italic under styled bonjour")

      spans = c1.spans
      spans[0].text.should eq("Hello ")
      spans[0].voice.should eq("Alice")
      spans[0].classes.should eq(["loud"])
      spans[0].bold?.should be_false

      spans[1].text.should eq("bold & ")
      spans[1].voice.should eq("Alice")
      spans[1].bold?.should be_true
      spans[1].italic?.should be_false

      spans[2].text.should eq("italic")
      spans[2].bold?.should be_true
      spans[2].italic?.should be_true

      u_span = spans.find { |s| s.text == "under" }.not_nil!
      u_span.underline?.should be_true
      u_span.bold?.should be_false

      c_span = spans.find { |s| s.text == "styled" }.not_nil!
      c_span.classes.should eq(["loud", "yellow", "bg_black"])

      lang_span = spans.find { |s| s.text == "bonjour" }.not_nil!
      lang_span.lang.should eq("fr")
      lang_span.voice.should eq("Alice")

      # Cue 2: karaoke timestamps
      c2 = doc.cues[1]
      c2.plain_text.should eq("Karaoke word1 word2")
      c2.spans.size.should eq(3)
      c2.spans[0].text.should eq("Karaoke ")
      c2.spans[0].timestamp.should be_nil
      c2.spans[1].text.should eq("word1 ")
      c2.spans[1].timestamp.not_nil!.should be_close(7.5, 1e-6)
      c2.spans[2].text.should eq("word2")
      c2.spans[2].timestamp.not_nil!.should be_close(8.25, 1e-6)

      # Cue 3: HTML entities
      c3 = doc.cues[2]
      c3.plain_text.should eq("Entities: <tag> & \u00A0\u200E\u200F")
    end
  end

  describe "MP4 wvtt sample decoder" do
    it "decodes a vttc box with iden, sttg, and payl sub-boxes" do
      iden = make_mp4_box("iden", "cue-42".to_slice)
      sttg = make_mp4_box("sttg", "align:start line:90%".to_slice)
      payl = make_mp4_box("payl", "<v Bob>Hi &amp; <b>bye</b></v>".to_slice)

      inner = IO::Memory.new
      inner.write(iden)
      inner.write(sttg)
      inner.write(payl)

      sample = make_mp4_box("vttc", inner.to_slice)
      cues = Kino::WebVTT.decode_mp4_sample(sample, 10.0, 14.5)

      cues.size.should eq(1)
      cue = cues[0]
      cue.id.should eq("cue-42")
      cue.start_time.should be_close(10.0, 1e-6)
      cue.end_time.should be_close(14.5, 1e-6)
      cue.settings.align.should eq("start")
      cue.settings.line.should eq("90%")
      cue.text.should eq("<v Bob>Hi &amp; <b>bye</b></v>")
      cue.plain_text.should eq("Hi & bye")
      cue.spans[0].voice.should eq("Bob")
      cue.spans[1].bold?.should be_true
    end

    it "decodes multiple vttc boxes and skips vtta boxes" do
      vttc1 = make_mp4_box("vttc", make_mp4_box("payl", "First".to_slice))
      vtta = make_mp4_box("vtta", "NOTE ignored".to_slice)
      vttc2 = make_mp4_box_64("vttc", make_mp4_box("payl", "Second".to_slice))

      io = IO::Memory.new
      io.write(vttc1)
      io.write(vtta)
      io.write(vttc2)

      cues = Kino::WebVTT.decode_mp4_sample(io.to_slice, 1.0, 2.0)
      cues.size.should eq(2)
      cues[0].plain_text.should eq("First")
      cues[1].plain_text.should eq("Second")
    end

    it "returns empty array for vtte empty cue box" do
      vtte = make_mp4_box("vtte", Bytes.empty)
      cues = Kino::WebVTT.decode_mp4_sample(vtte, 5.0, 6.0)
      cues.should be_empty
    end

    it "raises Error on truncated or malformed MP4 boxes" do
      expect_raises(Kino::WebVTT::Error) { Kino::WebVTT.decode_mp4_sample(Bytes[0, 0, 0, 16, 'v'.ord, 't'.ord, 't'.ord, 'c'.ord], 0.0, 1.0) }
      expect_raises(Kino::WebVTT::Error) { Kino::WebVTT.decode_mp4_sample(Bytes[0, 0, 0], 0.0, 1.0) }
    end
  end

  describe "Writer & round-trip" do
    it "writes and round-trips a complete WebVTT document" do
      doc = Kino::WebVTT::Document.new(
        header_comment: "Round-Trip Test",
        regions: [
          Kino::WebVTT::Region.new(
            id: "r1",
            width: "50%",
            lines: 2,
            region_anchor: "0%,100%",
            viewport_anchor: "10%,90%",
            scroll: "up",
          ),
        ],
        styles: ["::cue(b) {\n  color: yellow;\n}"],
        cues: [
          Kino::WebVTT::Cue.new(
            start_time: 1.5,
            end_time: 4.25,
            text: "<v Narrator>Line 1\n<b>Line 2</b></v>",
            id: "intro",
            settings: Kino::WebVTT::CueSettings.new(line: "85%", align: "center", region: "r1"),
          ),
          Kino::WebVTT::Cue.new(
            start_time: 3661.005,
            end_time: 3665.0,
            text: "Over an hour",
          ),
        ],
      )

      vtt_str = Kino::WebVTT.to_vtt(doc)
      Kino::WebVTT.detect?(vtt_str).should be_true

      parsed = Kino::WebVTT.parse(vtt_str)
      parsed.header_comment.should eq("Round-Trip Test")
      parsed.regions.should eq(doc.regions)
      parsed.styles.should eq(doc.styles)
      parsed.cues.size.should eq(2)

      parsed.cues[0].id.should eq("intro")
      parsed.cues[0].start_time.should be_close(1.5, 1e-6)
      parsed.cues[0].end_time.should be_close(4.25, 1e-6)
      parsed.cues[0].settings.should eq(doc.cues[0].settings)
      parsed.cues[0].text.should eq(doc.cues[0].text)
      parsed.cues[0].plain_text.should eq("Line 1\nLine 2")

      parsed.cues[1].id.should be_nil
      parsed.cues[1].start_time.should be_close(3661.005, 1e-6)
      parsed.cues[1].end_time.should be_close(3665.0, 1e-6)
      parsed.cues[1].plain_text.should eq("Over an hour")
    end

    it "writes cues directly via Writer.to_s(cues)" do
      cues = [
        Kino::WebVTT::Cue.new(start_time: 0.0, end_time: 2.0, text: "Hello"),
      ]
      vtt = Kino::WebVTT::Writer.to_s(cues)
      vtt.should eq("WEBVTT\n\n00:00:00.000 --> 00:00:02.000\nHello\n")
    end
  end
end
