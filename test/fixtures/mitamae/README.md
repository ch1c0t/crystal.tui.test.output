# Mitamae file-resource output demo

Run from the repository root after building:

```sh
./bin/crystal.tui.test.output --fixture test/fixtures/mitamae
```

The application shows a `mitamae local recipe.rb` input and replays a
file-resource diff followed by 48 resource-change messages through the normal
worker-event pipeline. The unified-diff markers remain visible; removed lines
are red, added lines and resource-attribute changes are green, and hunk/context
lines are uncolored. The completed view keeps the ANSI-preserving transcript.

The output is longer than the default terminal viewport. Use **PageUp** to
scroll to the diff at the beginning, then **PageDown** to return to the final
resource message. Up/Down scroll by one row.

This is a deterministic, source-derived example of Mitamae's output format,
not a byte-for-byte capture from a pinned Mitamae binary. It does not require
Mitamae to be installed. The formatting follows
[Mitamae's logger](https://github.com/itamae-kitchen/mitamae/blob/master/mrblib/mitamae/logger.rb)
and
[the file resource executor](https://github.com/itamae-kitchen/mitamae/blob/master/mrblib/mitamae/resource_executor/file.rb).

One SGR sequence is intentionally split across two worker events. This lets
the interactive demo show that the application correctly reassembles ANSI
control sequences split across streamed output chunks.
