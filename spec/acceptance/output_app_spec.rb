require 'pty'
require 'timeout'
require 'tmpdir'
require 'fileutils'

class OutputTerminal
  KEY_BYTES = {
    ctrl_g: "\x07",
    ctrl_l: "\x0c",
    ctrl_w: "\x17",
    ctrl_up: "\e[1;5A",
    ctrl_down: "\e[1;5B",
    page_up: "\e[5~",
    page_down: "\e[6~",
    up: "\e[A",
    down: "\e[B",
    home: "\e[H",
    ending: "\e[F",
    enter: "\r",
    alt_z: "\ez",
    alt_y: "\ey",
    quit: "q"
  }

  attr_reader :yank_path, :zoom_path

  def initialize(fixture_directory: 'test/fixtures')
    @height = 40
    @width = 120
    @cells = Array.new(@height) { Array.new(@width, ' ') }
    @row = 0
    @column = 0
    @pending = +''
    @temporary_directory = Dir.mktmpdir('crystal-tui-output')
    @yank_path = File.join(@temporary_directory, 'yanked-output.txt')
    @zoom_path = File.join(@temporary_directory, 'zoom-actions.txt')
    @trace_path = File.join(@temporary_directory, 'fixture-trace.log')
    fixture_directory = File.expand_path("../../#{fixture_directory}", __dir__)
    @pty, @pty_write, @pid = PTY.spawn(
      {
        'OUTPUT_YANK_FILE' => @yank_path,
        'OUTPUT_ZOOM_FILE' => @zoom_path,
        'OUTPUT_FIXTURE_TRACE_FILE' => @trace_path,
        'TERM' => 'xterm-256color'
      },
      'sh',
      '-c',
      "stty rows #{@height} cols #{@width}; exec ./bin/crystal.tui.test.output --fixture '#{fixture_directory}'"
    )
    @pty.sync = true
    wait_for('INPUT #1 [STREAMING; WRAP]', timeout: 4)
  end

  def send_key(key)
    bytes = KEY_BYTES.fetch(key)
    if [:alt_z, :alt_y].include?(key)
      # Model a terminal that sends Alt as ESC followed by the key byte.
      @pty_write.write("\e")
      @pty_write.flush
      sleep 0.02
      @pty_write.write(bytes.byteslice(1..))
    else
      @pty_write.write(bytes)
    end
    @pty_write.flush
    read_available(0.08)
  end

  def wait_for(*needles, timeout: 4)
    Timeout.timeout(timeout) do
      loop do
        read_available(0.08)
        current = screen
        return true if needles.all? { |needle| current.include?(needle) }
      end
    end
  rescue Timeout::Error
    trace = File.file?(@trace_path) ? File.read(@trace_path) : "(no fixture trace)"
    raise "Timed out waiting for #{needles.inspect}.\nFixture trace:\n#{trace}\nTerminal screen:\n#{screen}"
  end

  def wait_for_absent(needle, timeout: 4)
    Timeout.timeout(timeout) do
      loop do
        read_available(0.08)
        return true unless screen.include?(needle)
      end
    end
  rescue Timeout::Error
    raise "Timed out waiting for #{needle.inspect} to disappear.\nTerminal screen:\n#{screen}"
  end

  def wait_for_file_content(path, expected, timeout: 2)
    Timeout.timeout(timeout) do
      loop do
        return true if File.file?(path) && File.read(path).include?(expected)
        sleep 0.02
      end
    end
  rescue Timeout::Error
    actual = File.file?(path) ? File.read(path) : '(file not created)'
    raise "Timed out waiting for #{path.inspect} to contain #{expected.inspect}; got #{actual.inspect}"
  end

  def screen
    @cells.map(&:join).join("\n")
  end

  def close
    begin
      begin
        @pty_write.write('q')
      rescue Errno::EIO, Errno::EBADF, IOError
      end

      exited = wait_for_child(3)
      unless exited
        begin
          Process.kill('TERM', @pid)
        rescue Errno::ESRCH
        end
        exited = wait_for_child(1)
      end

      unless exited
        begin
          Process.kill('KILL', @pid)
        rescue Errno::ESRCH
        end
        Process.wait(@pid) rescue nil
      end
    ensure
      @pty.close unless @pty.closed?
      @pty_write.close unless @pty_write.closed?
      FileUtils.remove_entry(@temporary_directory) if File.directory?(@temporary_directory)
    end
  end

  def wait_for_child(timeout)
    Timeout.timeout(timeout) { Process.wait(@pid) }
    true
  rescue Errno::ECHILD
    true
  rescue Timeout::Error
    false
  end

  private

  def read_available(timeout)
    ready = IO.select([@pty], nil, nil, timeout)
    return unless ready

    data = @pty.read_nonblock(16_384, exception: false)
    feed(data) unless data.nil? || data == :wait_readable
  rescue Errno::EIO, EOFError
  end

  # TUI writes cursor-addressed rows. Keep a tiny terminal screen model so
  # assertions inspect the current frame, not stale text from earlier redraws.
  def feed(data)
    @pending << data
    loop do
      break if @pending.empty?

      if @pending.start_with?("\e[")
        match = @pending.match(/\A\e\[([0-9;?]*)([A-Za-z~])/)
        break unless match

        parameters, final = match[1], match[2]
        case final
        when 'H', 'f'
          row, column = parameters.split(';').map(&:to_i)
          @row = [[row - 1, 0].max, @height - 1].min
          @column = [[(column || 1) - 1, 0].max, @width - 1].min
        when 'K'
          @cells[@row][@column...@width] = Array.new(@width - @column, ' ')
        end
        @pending = @pending[match[0].length..] || +''
      elsif @pending.start_with?("\e")
        @pending = @pending[1..] || +''
      else
        character = @pending.slice!(0)
        case character
        when "\r"
          @column = 0
        when "\n"
          @row = [@row + 1, @height - 1].min
          @column = 0
        else
          if @row.between?(0, @height - 1) && @column.between?(0, @width - 1)
            @cells[@row][@column] = character
            @column += 1
          end
        end
      end
    end
  end
end

RSpec.describe 'crystal.tui output application' do
  before do
    @terminal = OutputTerminal.new
  end

  after do
    @terminal.close if @terminal
  end

  it 'renders fixture-driven output and dispatches output-view key bindings' do
    @terminal.wait_for('INPUT #1 [STREAMING; WRAP]', 'OUTPUT_STREAM_BEGIN')
    @terminal.wait_for('INPUT #1 [STRIPPED; WRAP]', 'exit status: 0')

    @terminal.send_key(:ctrl_g)
    @terminal.wait_for('INPUT #1 [RAW; WRAP]', 'START_MARK_1', 'END_MARK_1')

    @terminal.send_key(:ctrl_g)
    @terminal.wait_for('INPUT #1 [STRIPPED; WRAP]', 'OUTPUT_STREAM_BEGIN', 'OUTPUT_STREAM_END')
    @terminal.wait_for_absent('START_MARK_1')

    @terminal.wait_for('INPUT #2 [STRIPPED; WRAP]', 'exit status: 7')
    @terminal.wait_for('INPUT #3 [STRIPPED; WRAP]', 'OUTPUT_SCROLL_LINE_40')

    @terminal.send_key(:page_up)
    @terminal.wait_for('OUTPUT_SCROLL_LINE_01')
    @terminal.send_key(:page_down)
    @terminal.wait_for('OUTPUT_SCROLL_LINE_40')

    @terminal.send_key(:ctrl_w)
    @terminal.wait_for('INPUT #3 [STRIPPED; NO-WRAP]')
    @terminal.send_key(:ending)
    @terminal.wait_for('_OUTPUT_WIDE_END')
    @terminal.send_key(:home)
    @terminal.wait_for('OUTPUT_WIDE_BEGIN_')
    raise 'Home did not return to the beginning of the wide line.' if @terminal.screen.include?('_OUTPUT_WIDE_END')

    @terminal.send_key(:ctrl_w)
    @terminal.wait_for('INPUT #3 [STRIPPED; WRAP]')

    @terminal.send_key(:ctrl_l)
    @terminal.wait_for('AVAILABLE OUTPUTS (3)', 'printf', 'long output')
    @terminal.send_key(:up)
    @terminal.send_key(:enter)
    @terminal.wait_for('INPUT #2 [STRIPPED; WRAP]', 'OUTPUT_NONZERO_STATUS')

    @terminal.send_key(:ctrl_up)
    @terminal.wait_for('INPUT #1 [STRIPPED; WRAP]')
    @terminal.send_key(:ctrl_down)
    @terminal.wait_for('INPUT #2 [STRIPPED; WRAP]')

    @terminal.send_key(:alt_z)
    @terminal.wait_for_file_content(@terminal.zoom_path, 'zoomed')
    @terminal.send_key(:alt_y)
    @terminal.wait_for_file_content(@terminal.yank_path, 'OUTPUT_NONZERO_STATUS')
    @terminal.send_key(:alt_z)
    @terminal.wait_for_file_content(@terminal.zoom_path, 'restored')
    expect(File.readlines(@terminal.zoom_path).map(&:strip)).to eq(%w[zoomed restored])
  end
end


RSpec.describe 'Mitamae output fixture' do
  it 'renders the diff markers and completed command in the interactive application' do
    terminal = OutputTerminal.new(fixture_directory: 'test/fixtures/mitamae')
    begin
      terminal.wait_for('INPUT #1 [STREAMING; WRAP]', ' INFO : --- /tmp/mitamae-example.conf')
      terminal.wait_for(
        'INPUT #1 [STRIPPED; WRAP]',
        'exit status: 0',
        'package[mitamae-demo-resource-48]'
      )
      raise 'The initial view should follow the final resource output.' if terminal.screen.include?('--- /tmp/mitamae-example.conf')

      terminal.send_key(:page_up)
      terminal.wait_for(
        ' INFO : --- /tmp/mitamae-example.conf',
        'package[mitamae-demo-resource-01]'
      )
      raise 'PageUp should leave the final resource off-screen.' if terminal.screen.include?('package[mitamae-demo-resource-48]')

      terminal.send_key(:page_down)
      terminal.wait_for('package[mitamae-demo-resource-48]')
      raise 'PageDown should return to the end of the transcript.' if terminal.screen.include?('--- /tmp/mitamae-example.conf')
    ensure
      terminal.close
    end
  end
end
