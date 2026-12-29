# kino-webvtt

Pure-Crystal WebVTT (`.vtt`) subtitle parser, writer, and MP4 `wvtt` sample decoder.

## Features

- Zero shard or C runtime dependencies (Crystal stdlib only)
- Full WebVTT parsing: `WEBVTT` header (with optional UTF-8 BOM & title), `NOTE` comments, `STYLE` blocks, `REGION` blocks, cue identifiers, `MM:SS.mmm` and `HH:MM:SS.mmm` timestamps, and cue settings
- Inline cue markup parsing into styled `Span` runs: `<b>`, `<i>`, `<u>`, `<v Speaker>`, `<c.class1.class2>`, `<lang>`, inline karaoke timestamps `<00:01:02.500>`, and HTML entity decoding
- Valid WebVTT writer to `IO` or `String`
- ISO BMFF / MP4 `wvtt` sample decoder (`vttc` with `iden`, `sttg`, `payl` sub-boxes and `vtte` empty cue boxes)

## Usage

```crystal
require "kino-webvtt"

doc = Kino::WebVTT.parse(<<-VTT)
  WEBVTT - Example

  00:00:01.000 --> 00:00:04.500 align:center
  <v Alice>Hello <b>world</b>!</v>
  VTT

doc.cues.each do |cue|
  puts "#{cue.start_time}..#{cue.end_time}: #{cue.plain_text}"
end

vtt_output = Kino::WebVTT.to_vtt(doc)
```
