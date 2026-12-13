  getter view : View
  getter events : TUI::EventQueue

  @tui : TUI::Application
  @on_yank : Proc(String, Nil)?
  @on_zoom : Proc(Bool, Nil)?

  def initialize(
    @on_yank : Proc(String, Nil)? = nil,
    @on_zoom : Proc(Bool, Nil)? = nil
  )
    @view = View.new
    keymap = TUI::Keymap.new
    keymap.bind("Up", :up, description: "Scroll up or move through the list")
    keymap.bind("Down", :down, description: "Scroll down or move through the list")
    keymap.bind("PageUp", :page_up, description: "Scroll one page up")
    keymap.bind("PageDown", :page_down, description: "Scroll one page down")
    keymap.bind("Left", :left, description: "Scroll horizontally left")
    keymap.bind("Right", :right, description: "Scroll horizontally right")
    keymap.bind("Home", :home, description: "Jump to the start of the line")
    keymap.bind("End", :end, description: "Jump to the end of the line")
    keymap.bind("Ctrl+Up", :previous, description: "Select the previous output")
    keymap.bind("Ctrl+Down", :next, description: "Select the next output")
    keymap.bind("Alt+K", :previous, description: "Select the previous output")
    keymap.bind("Alt+J", :next, description: "Select the next output")
    keymap.bind("Ctrl+G", :raw, description: "Toggle raw/stripped output")
    keymap.bind("Ctrl+L", :list, description: "Toggle available outputs")
    keymap.bind("Ctrl+W", :wrap, description: "Toggle wrap/no-wrap")
    keymap.bind("Alt+Z", :zoom, description: "Toggle host-provided pane zoom")
    keymap.bind("Alt+Y", :yank, description: "Copy output through a host callback")
    keymap.bind("Enter", :select, description: "Open the selected output")
    keymap.bind("q", :quit, description: "Quit")

    @tui = TUI::Application.new(@view, keymap: keymap)
    @events = @tui.events
    bind_events
    bind_actions
  end

  # Synchronous dispatch is useful for view specs and diagnostics. Production
  # producers should publish to @events so keyboard and stream events share FIFO.
  def apply_event(event : JSON::Any) : Nil
    EventDecoder.dispatch(@tui, event)
  end

  def handle(key_name : String) : Bool
    @tui.handle(TUI::Key.new(key_name))
  end

  def render_frame(height : Int32, width : Int32) : String
    canvas = TUI::Canvas.new(TUI.max(width, 1), TUI.max(height, 1))
    @view.render(canvas, TUI::Rect.new(0, 0, canvas.width, canvas.height))
    canvas.to_s
  end

  def run : Nil
    @tui.run
  end

  # Convenience entry point for deterministic fixture replay.
  def run(fixture_directory : String) : Nil
    spawn do
      begin
        FixtureReplay.new(fixture_directory).play(@events)
      rescue ex
        STDERR.puts "Output fixture replay failed: #{ex.message}"
        trace_error("replay", ex)
      end
    end
    run
  end

  private def bind_events : Nil
    @tui.on_event(InputEvent) do |event|
      @view.apply(event)
      trace_view_event("input", event.sequence)
    end
    @tui.on_event(SelectEvent) do |event|
      @view.apply(event)
      trace_view_event("select", event.sequence)
    end
    @tui.on_event(OutputChunkEvent) do |event|
      @view.apply(event)
      trace_view_event("output", event.sequence)
    end
    @tui.on_event(CompleteEvent) do |event|
      @view.apply(event)
      trace_view_event("complete", event.sequence)
    end
  end

  private def trace_view_event(type : String, sequence : UInt64) : Nil
    if path = ENV["OUTPUT_FIXTURE_TRACE_FILE"]?
      File.open(path, "a") do |file|
        file.puts(
          "view event #{type} seq=#{sequence} " +
          "lines=#{@view.viewport.line_count} output=#{@view.current_output.inspect}"
        )
      end
    end
  rescue
    nil
  end

  private def trace_error(source : String, ex : Exception) : Nil
    if path = ENV["OUTPUT_FIXTURE_TRACE_FILE"]?
      File.open(path, "a") do |file|
        file.puts("#{source} error: #{ex.class}: #{ex.message}")
      end
    end
  rescue
    nil
  end

  private def bind_actions : Nil
    @tui.on(:up) { @view.move_up }
    @tui.on(:down) { @view.move_down }
    @tui.on(:page_up) { @view.page_up }
    @tui.on(:page_down) { @view.page_down }
    @tui.on(:left) { @view.scroll_left }
    @tui.on(:right) { @view.scroll_right }
    @tui.on(:home) { @view.scroll_to_start }
    @tui.on(:end) { @view.scroll_to_end }
    @tui.on(:previous) { @view.select_previous }
    @tui.on(:next) { @view.select_next }
    @tui.on(:raw) { @view.toggle_raw }
    @tui.on(:list) { @view.toggle_list }
    @tui.on(:wrap) { @view.toggle_wrap }
    @tui.on(:zoom) do
      zoomed = @view.toggle_zoom
      @on_zoom.try &.call(zoomed)
    end
    @tui.on(:yank) do
      if output = @view.current_output
        @view.mark_yanked
        @on_yank.try &.call(output)
      end
    end
    @tui.on(:select) { @view.select_from_list }
    @tui.on(:quit) { @tui.stop }
  end
