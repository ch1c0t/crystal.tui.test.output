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

Output::Application.new(on_yank).run(fixture_directory)
