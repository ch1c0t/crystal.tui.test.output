require "./crystal.tui.test.output/*"

VERSION = "0.1.0"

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

require "file_utils"
require "tmux_repl"

def read_tmux_global_environment(name : String) : String?
  output = IO::Memory.new
  status = Process.run(
    "tmux",
    ["show-environment", "-g", name],
    output: output,
    error: Process::Redirect::Close
  )
  return nil unless status.success?

  line = output.to_s.strip
  prefix = "#{name}="
  return nil unless line.starts_with?(prefix)

  line.byte_slice(prefix.bytesize, line.bytesize - prefix.bytesize)
end

def write_tmux_global_environment(name : String, value : String?) : Nil
  arguments = if value
    ["set-environment", "-g", name, value]
  else
    ["set-environment", "-gu", name]
  end

  status = Process.run(
    "tmux",
    arguments,
    output: Process::Redirect::Close,
    error: Process::Redirect::Close
  )
  raise "Could not update Tmux global environment variable #{name.inspect}." unless status.success?
end

def run_acceptance_scenarios : Int32
  clipboard_directory = File.expand_path(".tmp/output-clipboard-#{Process.pid}")
  FileUtils.rm_rf(clipboard_directory)
  FileUtils.mkdir_p(clipboard_directory)
  ENV["TMUX_REPL_TEST_CLIPBOARD_DIR"] = clipboard_directory

  environment = {
    "TMUX_REPL_XCLIP" => File.expand_path("test/fixtures/fake-xclip"),
    "TMUX_REPL_NOTIFY_SEND" => File.expand_path("test/fixtures/fake-notify-send"),
    "TMUX_REPL_TEST_CLIPBOARD_DIR" => clipboard_directory,
  }

  previous_environment = {} of String => String?
  environment.each_key do |name|
    previous_environment[name] = read_tmux_global_environment(name)
  end

  begin
    environment.each do |name, value|
      write_tmux_global_environment(name, value)
    end

    suite = TmuxREPL::Testing::Suite.new("tmux.repl.output")
    suite.add(
      OutputRenderingScenario,
      name: "streaming and raw/stripped rendering",
      cleanup: :always,
      step_delay: 0.seconds,
      timeout: 12.seconds,
      start_timeout: 12.seconds
    )
    suite.add(
      OutputExitStatusScenario,
      name: "command exit status",
      cleanup: :always,
      step_delay: 0.seconds,
      timeout: 12.seconds,
      start_timeout: 12.seconds
    )
    suite.add(
      OutputViewportScenario,
      name: "vertical and horizontal viewport navigation",
      cleanup: :always,
      step_delay: 0.seconds,
      timeout: 15.seconds,
      start_timeout: 12.seconds
    )
    suite.add(
      OutputListScenario,
      name: "available-outputs list",
      cleanup: :always,
      step_delay: 0.seconds,
      timeout: 12.seconds,
      start_timeout: 12.seconds
    )
    suite.add(
      OutputZoomClipboardScenario,
      name: "zoom and clipboard",
      cleanup: :always,
      step_delay: 0.seconds,
      timeout: 12.seconds,
      start_timeout: 12.seconds
    )

    suite.run.exit_code
  ensure
    previous_environment.each do |name, value|
      begin
        write_tmux_global_environment(name, value)
      rescue ex
        STDERR.puts "Could not restore Tmux environment variable #{name}: #{ex.message}"
      end
    end
    FileUtils.rm_rf(clipboard_directory)
  end
end

exit run_acceptance_scenarios
