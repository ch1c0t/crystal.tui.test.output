# crystal.tui.test.output

A small terminal application that tests whether
[crystal.tui](https://github.com/ch1c0t/crystal.tui) can implement a view with
the interaction model of `tmux.repl.output`.

This project **does not depend on tmux-repl** and does not launch
`tmux.repl.input` or `tmux.repl.worker`. Instead, JSONL fixtures provide the
same event records those producer processes send to an output view. This
exercises the TUI application, widget composition, event updates, and keyboard
bindings independently from Tmux, AMQP, and the producer executables.

## Build

Requirements: Crystal 1.22, Ruby, and Bundler.

\`\`\`sh
bundle install
shards install
bundle exec rake
\`\`\`

## Run the tests

\`\`\`sh
crystal spec
bundle exec rspec
\`\`\`

The RSpec acceptance test starts the actual application in a pseudo-terminal.
It sends terminal key sequences and checks the rendered screen and host
callbacks, so the test covers \`TUI::Application\`, its key reader, and terminal
rendering rather than calling view methods directly.

## Run the application

From an interactive terminal:

\`\`\`sh
./bin/crystal.tui.test.output --fixture test/fixtures
\`\`\`

Press \`q\` to quit. The app demonstrates:

- Streaming output followed by the STRIPPED view and a displayed exit status.
- Ctrl+G raw/stripped switching.
- Up/Down and PageUp/PageDown scrolling.
- Ctrl+W wrapping and no-wrap horizontal navigation with Home/End.
- Ctrl+L to show the available-output list; Up/Down and Enter select an output.
- Ctrl+Up/Ctrl+Down to switch between outputs.
- Alt+Z and Alt+Y host callbacks, recorded through \`OUTPUT_ZOOM_FILE\` and
  \`OUTPUT_YANK_FILE\`.

## Fixture protocol

The fixture directory has two producer-side files:

- \`input-events.jsonl\` contains \`input\` and \`select\` events that stand in for
  \`tmux.repl.input\`.
- \`worker-events.jsonl\` contains \`output\` chunks and \`complete\` events that
  stand in for \`tmux.repl.worker\`.

Each JSONL record wraps an ordinary event in a fixture-only \`at_ms\` timestamp:

\`\`\`json
{"at_ms": 100, "event": {"type": "output", "sequence": 1, "chunk": "hello\\n"}}
\`\`\`

The wrapper controls replay timing; the nested event is the payload consumed
by the view. The fixture loader validates which event types are allowed in
each producer file, merges both streams by timestamp, and replays them through
the same event handler used by the application.

## What comes from crystal.tui

The output view is composed from the library's \`Column\`, \`Text\`,
\`Divider\`, \`Viewport\`, \`List\`, and \`StatusBar\` widgets and is hosted by
\`TUI::Application\`. A \`TUI::Keymap\` connects terminal keys to application
callbacks. The view owns output-specific state (raw/stripped mode, selected
sequence, and available-output list); the TUI library owns layout, rendering,
key decoding, and terminal lifecycle.

Host integrations such as actually resizing a Tmux pane or writing to the
desktop clipboard are injected as callbacks. The demo records those actions
locally, without requiring a Tmux server or an X11 desktop.
