# crystal.tui.test.output

A small terminal application that tests whether
[crystal.tui](https://github.com/ch1c0t/crystal.tui) can implement a view with
the interaction model of `tmux.repl.output`.

This project **does not depend on tmux-repl** and does not launch
`tmux.repl.input` or `tmux.repl.worker`. JSONL fixtures provide the same
event records those producer processes send to an output view. The view can
also consume events from live producers without changing its event handler.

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

Press `q` to quit. The app demonstrates:

- Streaming output followed by the STRIPPED view and a displayed exit status.
- Ctrl+G raw/stripped switching.
- Up/Down and PageUp/PageDown scrolling.
- Ctrl+W wrapping and no-wrap horizontal navigation with Home/End.
- Ctrl+L to show the available-output list; Up/Down and Enter select an output.
- Ctrl+Up/Ctrl+Down to switch between outputs.
- Alt+Z and Alt+Y host callbacks, recorded through `OUTPUT_ZOOM_FILE` and
  `OUTPUT_YANK_FILE`.

## Event streams

The view consumes a merged stream of JSON events. `Output::EventStreams`
provides one `crystal.queue` queue for each producer:

- `input`: `input` and `select` events.
- `worker`: `output` chunks and `complete` events.

Each queue is independent. The fan-in forwards events to the application in
arrival order while preserving the order published by each individual source.
The view and key handling do not depend on whether an event came from a fixture
or a broker.

Fixture replay and a future LavinMQ consumer use the same producer API:

```crystal
streams = Output::EventStreams.new

# In the input-stream consumer:
streams.input.push_json(message_body)

# In the worker-stream consumer:
streams.worker.push_json(message_body)

# The application consumes both queues through one event handler:
Output::Application.new.run(streams)
```

`push_json` decodes the JSON message body and returns `false` after its queue
has been closed. A producer should close its queue when that source ends.
The application closes both queues when the TUI exits. The repository does not
add an AMQP dependency; a LavinMQ adapter only needs to forward each stream
message to the corresponding queue.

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

The wrapper controls replay timing; the nested event is the payload consumed
by the view. The fixture loader validates each producer's event types, then
publishes the records to their respective queues using a shared start time.
The queues are merged by arrival, just as independently consumed live streams
would be.

## What comes from crystal.tui

The output view is composed from the library's `Column`, `Text`,
`Divider`, `Viewport`, `List`, and `StatusBar` widgets and is hosted by
`TUI::Application`. A `TUI::Keymap` connects terminal keys to application
callbacks. The view owns output-specific state (raw/stripped mode, selected
sequence, and available-output list); the TUI library owns layout, rendering,
key decoding, and terminal lifecycle.

Host integrations such as actually resizing a Tmux pane or writing to the
desktop clipboard are injected as callbacks. The demo records those actions
locally, without requiring a Tmux server or an X11 desktop.
