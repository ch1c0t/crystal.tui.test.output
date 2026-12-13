# crystal.tui.test.output

A small terminal application that tests whether
[crystal.tui](https://github.com/ch1c0t/crystal.tui) can implement a view with
the interaction model of `tmux.repl.output`.

This project **does not depend on tmux-repl** and does not launch
`tmux.repl.input` or `tmux.repl.worker`. JSONL fixtures provide the same
event records those producer processes send to an output view. Fixture replay
and live LavinMQ consumers publish typed events through the same
`TUI::EventQueue` used by keyboard input.

## Build

Requirements: Crystal 1.22, Ruby, and Bundler.

```sh
bundle install
shards install
bundle exec rake
```

## Run the tests

```sh
crystal spec
bundle exec rspec
```

The RSpec acceptance test starts the actual application in a pseudo-terminal.
It sends terminal key sequences and checks the rendered screen and host
callbacks, so the test covers `TUI::Application`, its key reader, and terminal
rendering rather than calling view methods directly.

## Run the application

From an interactive terminal:

```sh
./bin/crystal.tui.test.output --fixture test/fixtures
```

To observe Mitamae-style colored output, run the dedicated scenario:

```sh
./bin/crystal.tui.test.output --fixture test/fixtures/mitamae
```

That scenario replays a file-resource diff followed by 48 green resource-change
messages. Its 54-line transcript exceeds the default viewport, so PageUp and
PageDown let you inspect the beginning and end of the output. Deleted lines
are red, added lines and resource-attribute changes are green, and diff markers
and context remain visible. It uses the ordinary input/worker JSONL event
pipeline and does not require Mitamae to be installed.
The transcript is a deterministic, source-derived example, not a byte-for-byte
capture from a pinned Mitamae binary. See
[`test/fixtures/mitamae/README.md`](test/fixtures/mitamae/README.md) for details.

Press `q` to quit. The app demonstrates:

- Streaming output followed by the STRIPPED view and a displayed exit status.
- Ctrl+G raw/stripped switching.
- Up/Down and PageUp/PageDown scrolling.
- Ctrl+W wrapping and no-wrap horizontal navigation with Home/End.
- Ctrl+L to show the available-output list; Up/Down and Enter select an output.
- Ctrl+Up/Ctrl+Down to switch between outputs.
- Alt+Z and Alt+Y host callbacks, recorded through `OUTPUT_ZOOM_FILE` and
  `OUTPUT_YANK_FILE`.

## Typed event streams

The output view registers handlers for `InputEvent`, `SelectEvent`,
`OutputChunkEvent`, and `CompleteEvent` using `TUI::Application#on_event`.
The TUI application also publishes decoded keyboard events to the same
`TUI::EventQueue`, so view state is updated by one sequential dispatcher.

Producer JSON is decoded at the boundary. Fixture replay and live LavinMQ
consumers use the same adapters:

```crystal
application = Output::Application.new
events = application.events

# Input stream consumer:
Output::EventDecoder.publish_input_json(events, message_body)

# Worker stream consumer:
Output::EventDecoder.publish_worker_json(events, message_body)

application.run
```

The input adapter accepts `input` and `select` events; the worker adapter
accepts `output` and `complete` events. Each publishes a typed event to the
shared queue. Message order from each producer is preserved, while the queue
establishes the actual enqueue order between independent producers and
keyboard input.

No AMQP dependency is included. A LavinMQ adapter only needs to forward each
message body to the appropriate `EventDecoder` method. The view does not know
whether an event originated from JSONL or a broker.

## Fixture protocol

The fixture directory has two producer-side files:

- `input-events.jsonl` contains `input` and `select` events that stand in for
  `tmux.repl.input`.
- `worker-events.jsonl` contains `output` chunks and `complete` events that
  stand in for `tmux.repl.worker`.

Each JSONL record wraps an ordinary event in a fixture-only `at_ms` timestamp:

```json
{"at_ms": 100, "event": {"type": "output", "sequence": 1, "chunk": "hello\\n"}}
```

The wrapper controls replay timing. The nested event is decoded into the same
typed event object that a LavinMQ consumer would publish.

## What comes from crystal.tui

The output view is composed from the library's `Column`, `Text`,
`Divider`, `Viewport`, `List`, and `StatusBar` widgets and is hosted by
`TUI::Application`. A `TUI::Keymap` connects terminal keys to application
callbacks. The view owns output-specific state (raw/stripped mode, selected
sequence, and available-output list); the TUI library owns layout, rendering,
key decoding, event dispatch, and terminal lifecycle.

Host integrations such as actually resizing a Tmux pane or writing to the
desktop clipboard are injected as callbacks. The demo records those actions
locally, without requiring a Tmux server or an X11 desktop.
