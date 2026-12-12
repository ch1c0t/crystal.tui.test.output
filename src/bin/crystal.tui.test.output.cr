require "./crystal.tui.test.output/*"

VERSION = "0.2.0"

case ARGV.size
when 1
  case ARGV[0]
  when "-v", "version", "--version"
    puts VERSION
    exit
  when "-h", "help", "--help"
    print_help
    exit
  end
end

require "tui"

require "../output"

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
