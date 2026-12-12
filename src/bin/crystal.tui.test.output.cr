require "../output"

VERSION = "0.2.0"
HELP_MESSAGE = <<-S
Run the crystal.tui implementation of a tmux.repl.output-style view.

Usage:
  crystal.tui.test.output [--fixture DIRECTORY]
  crystal.tui.test.output --help
S

def print_help : Nil
  puts HELP_MESSAGE
end

if ARGV.size == 1 && (ARGV[0] == "-h" || ARGV[0] == "--help" || ARGV[0] == "help")
  print_help
  exit
elsif ARGV.size == 1 && (ARGV[0] == "-v" || ARGV[0] == "--version" || ARGV[0] == "version")
  puts VERSION
  exit
end

fixture_directory = if ARGV.size == 2 && ARGV[0] == "--fixture"
  ARGV[1]
elsif ARGV.empty?
  "test/fixtures"
else
  print_help
  exit 2
end

on_yank = ->(text : String) do
  if path = ENV["OUTPUT_YANK_FILE"]?
    File.write(path, text)
  end
  nil
end

on_zoom = ->(zoomed : Bool) do
  if path = ENV["OUTPUT_ZOOM_FILE"]?
    File.open(path, "a") do |file|
      file.puts(zoomed ? "zoomed" : "restored")
    end
  end
  nil
end

Output::Application.new(on_yank, on_zoom).run(fixture_directory)
