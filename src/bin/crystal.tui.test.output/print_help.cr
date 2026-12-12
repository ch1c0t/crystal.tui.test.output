HELP_MESSAGE = <<-S
Run the crystal.tui implementation of a tmux.repl.output-style view.

Usage:
  crystal.tui.test.output [--fixture DIRECTORY]
  crystal.tui.test.output --help

The fixture directory contains input-events.jsonl and worker-events.jsonl.
S

def print_help
  puts HELP_MESSAGE
end
