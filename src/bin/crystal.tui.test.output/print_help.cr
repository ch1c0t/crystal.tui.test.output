HELP_MESSAGE = <<-S
Run the crystal.tui implementation of a tmux.repl.output-style view.

Usage:
  crystal.tui.test.output [--fixture DIRECTORY]
  crystal.tui.test.output --help
S

def print_help : Nil
  puts HELP_MESSAGE
end
