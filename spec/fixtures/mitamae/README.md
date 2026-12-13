# Mitamae output fixture

`file-diff.ansi` is a deterministic, source-derived transcript of the format
used by Mitamae's file-resource diff output. It is deliberately **not** labelled
as a byte-for-byte capture from a particular Mitamae binary.

The fixture follows the current implementations of:

- [Mitamae's logger](https://github.com/itamae-kitchen/mitamae/blob/master/mrblib/mitamae/logger.rb):
  INFO messages use a five-character severity field, so the visible prefix is
  ` INFO : `. The logger applies the selected SGR color to the whole formatted
  line and resets it afterwards.
- [The file resource executor](https://github.com/itamae-kitchen/mitamae/blob/master/mrblib/mitamae/resource_executor/file.rb):
  diff lines beginning with `+` are green, lines beginning with `-` are red,
  and hunk/context lines are uncolored.

This intentionally includes the unified-diff markers (`---`, `+++`, `@@`,
`-`, and `+`) as visible text. They are not ANSI control sequences.

The regression specs feed this fixture through the same typed worker events
used by the application, then inspect the actual TUI canvas output. This keeps
the test deterministic and does not add Mitamae as a build-time dependency.
