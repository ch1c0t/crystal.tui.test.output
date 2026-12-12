# crystal.tui.test.output

End-to-end acceptance scenarios for the real \`tmux.repl.output\` pane. The
suite starts \`tmux.repl\`, sends commands through its Input pane, and verifies
what the separately running Output process renders and how it responds to keys.

## Requirements

- Crystal 1.22 or newer.
- Ruby and Bundler.
- Tmux.
- A running LavinMQ instance reachable through \`LAVINMQ_AMQP_UNIXSOCKET\`.
- A built checkout of [tmux-repl](https://github.com/ch1c0t/tmux-repl).

The test executable uses \`TmuxREPL::Testing::Suite\` from the tmux-repl shard
to manage isolated REPL sessions. Every scenario cleans up its session and
restores the original Tmux client.

## Build

Build \`tmux-repl\` first:

\`\`\`sh
git clone https://github.com/ch1c0t/tmux-repl.git
cd tmux-repl
bundle install
shards install
bundle exec rake
\`\`\`

Then build this project:

\`\`\`sh
bundle install
shards install
bundle exec rake
\`\`\`

## Run the scenarios

Run the suite from an attached Tmux pane with LavinMQ available:

\`\`\`sh
export LAVINMQ_AMQP_UNIXSOCKET=/path/to/lavinmq/amqp.sock
export TMUX_REPL_BIN="$PWD/tmux-repl/bin/tmux.repl"
./bin/crystal.tui.test.output
\`\`\`

Alternatively, use the Rake task:

\`\`\`sh
TMUX_REPL_BIN="$PWD/tmux-repl/bin/tmux.repl" bundle exec rake acceptance
\`\`\`

The test runner temporarily sets Tmux's **global environment** to point the
Output process at local fake \`xclip\` and \`notify-send\` helpers. It restores
the previous values afterward and removes its temporary clipboard directory.
The fake \`xclip\` records the data passed to both CLIPBOARD and PRIMARY, so the
Alt+Y scenario verifies the actual selected output without requiring an X11
desktop or changing the user's clipboard.

## Scenarios

- Streaming output and the transition from STREAMING to STRIPPED.
- Ctrl+G switching between stripped output and the raw PTY transcript.
- Successful and non-zero command exit statuses.
- Up/Down and PageUp/PageDown vertical scrolling.
- Ctrl+W wrapped/unwrapped display and Home/End horizontal navigation.
- Ctrl+L opening and closing the available-outputs list.
- Alt+Z zooming Output from either pane and restoring the requesting pane.
- Alt+Y copying the complete selected output to both X11 selections.

Run with a visible, slower progression by setting
\`TMUX_REPL_TEST_DELAY=0.8\`. The suite writes machine-readable reports under
\`~/.local/state/tmux.repl/smoke-tests\` (or the configured XDG state directory).
