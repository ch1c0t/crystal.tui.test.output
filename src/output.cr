require "json"
require "queue"
require "tui"

module Output

  class Application
      getter view : View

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
        bind_actions
      end

      def apply_event(event : JSON::Any) : Nil
        @view.apply(event)
        if path = ENV["OUTPUT_FIXTURE_TRACE_FILE"]?
          data = event.as_h
          File.open(path, "a") do |file|
            file.puts(
              "view event #{data["type"].as_s} seq=#{data["sequence"].as_i} " +
              "lines=#{@view.viewport.line_count} output=#{@view.current_output.inspect}"
            )
          end
        end

        # Worker events arrive independently of terminal input. The TUI key reader
        # can be waiting for input, so redraw the frame after invalidating it.
        @tui.invalidate
        @tui.render if @tui.running
      end

      def handle(key_name : String) : Bool
        @tui.handle(TUI::Key.new(key_name))
      end

      def render_frame(height : Int32, width : Int32) : String
        canvas = TUI::Canvas.new(TUI.max(width, 1), TUI.max(height, 1))
        @view.render(canvas, TUI::Rect.new(0, 0, canvas.width, canvas.height))
        canvas.to_s
      end

      # Convenience entry point used by the standalone fixture application.
      def run(fixture_directory : String) : Nil
        streams = EventStreams.new
        spawn do
          begin
            FixtureReplay.new(fixture_directory).play(streams)
          rescue ex
            STDERR.puts "Output fixture replay failed: #{ex.message}"
            trace_error("replay", ex)
          ensure
            streams.close
          end
        end
        run(streams)
      end

      # Run against producer queues. Fixture replay and LavinMQ consumers publish
      # through this same interface; the view only sees the merged event stream.
      def run(streams) : Nil
        spawn do
          begin
            streams.each { |event| apply_event(event) }
          rescue ex
            STDERR.puts "Output event stream failed: #{ex.message}"
            trace_error("event stream", ex)
          end
        end

        @tui.run
      ensure
        streams.close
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

  end

  class EventStream
      # A producer-facing queue. Multiple producers can publish independently of
      # the consumer; close drains pending events before pop reports closure.
      class EventStream
        def initialize
          @queue = Queue(JSON::Any).new
          @mutex = Sync::Mutex.new
          @closed = false
        end

        def push(event : JSON::Any) : Bool
          @mutex.synchronize do
            if @closed
              false
            else
              @queue.push(event)
              true
            end
          end
        end

        # Convenience for message brokers whose stream payload is JSON text.
        def push_json(body : String) : Bool
          push(JSON.parse(body))
        end

        def pop : JSON::Any
          @queue.pop
        end

        def close : Nil
          @mutex.synchronize do
            unless @closed
              @closed = true
              @queue.close
            end
          end
        end
      end

  end

  class EventStreams
      # The output protocol has two independent producers. Each has its own
      # crystal.queue queue; each forwards into one merged queue for the view.
      class EventStreams
        getter input : EventStream
        getter worker : EventStream

        def initialize
          @input = EventStream.new
          @worker = EventStream.new
        end

        def each(&block : JSON::Any ->) : Nil
          merged = Queue(JSON::Any).new
          streams = [@input, @worker]
          remaining = streams.size
          mutex = Sync::Mutex.new

          streams.each do |stream|
            spawn do
              begin
                loop { merged.push(stream.pop) }
              rescue Queue::ClosedError
                mutex.synchronize do
                  remaining -= 1
                  merged.close if remaining == 0
                end
              end
            end
          end

          begin
            loop { yield merged.pop }
          rescue Queue::ClosedError
            nil
          end
        end

        def close : Nil
          @input.close
          @worker.close
        end
      end

  end

  class FixtureReplay
      alias FixtureEvent = NamedTuple(at_ms: Int32, event: JSON::Any)

      def initialize(@directory : String)
      end

      # Publish each fixture file to its own stream. Both producers share one
      # monotonic start time, but run independently like separate broker streams.
      def play(streams) : Nil
        input_events = events("input-events.jsonl", ["input", "select"])
        worker_events = events("worker-events.jsonl", ["output", "complete"])
        started_at = Time.instant
        trace("loaded input=#{input_events.size} worker=#{worker_events.size} events")

        completed = Channel(Exception?).new(2)
        replay_stream("input", input_events, started_at, streams.input, completed)
        replay_stream("worker", worker_events, started_at, streams.worker, completed)

        failure = nil
        2.times do
          stream_failure = completed.receive
          failure ||= stream_failure
        end
        raise failure if failure

        trace("replay finished")
      end

      private def replay_stream(source, entries, started_at, stream, completed) : Nil
        spawn do
          failure = nil
          begin
            entries.each_with_index do |entry, index|
              target = started_at + entry[:at_ms].milliseconds
              remaining = target - Time.instant
              trace("#{source} event #{index} at #{entry[:at_ms]}ms; remaining=#{remaining.total_milliseconds}")
              sleep remaining if remaining > Time::Span.zero
              break unless stream.push(entry[:event])
              trace("#{source} applied event #{index}: #{entry[:event]["type"].as_s}")
            end
          rescue ex
            failure = ex
          ensure
            stream.close
            completed.send(failure)
          end
        end
      end

      private def trace(message : String) : Nil
        if path = ENV["OUTPUT_FIXTURE_TRACE_FILE"]?
          File.open(path, "a") { |file| file.puts(message) }
        end
      rescue
        nil
      end

      private def events(filename : String, allowed_types : Array(String)) : Array(FixtureEvent)
        result = [] of FixtureEvent
        path = File.join(@directory, filename)
        raise "Missing fixture file: #{path}" unless File.file?(path)

        File.each_line(path) do |line|
          next if line.strip.empty?
          envelope = JSON.parse(line)
          event = envelope["event"]
          event_type = event["type"].as_s
          unless allowed_types.includes?(event_type)
            raise ArgumentError.new(
              "#{filename} contains #{event_type.inspect}; expected #{allowed_types.join(" or ")} events."
            )
          end

          at_ms = envelope["at_ms"].as_i.to_i32
          raise ArgumentError.new("#{filename} has a negative at_ms value.") if at_ms < 0

          result << {
            at_ms: at_ms,
            event: event,
          }
        end

        result.sort_by { |entry| entry[:at_ms] }
      end

  end

  class View < TUI::Widget
      getter selected_sequence : UInt64?
      getter raw_view : Bool
      getter list_mode : Bool
      getter zoomed : Bool
      getter viewport : TUI::Viewport

      @sequence_order = [] of UInt64
      @inputs = {} of UInt64 => String
      @outputs = {} of UInt64 => String
      @clean_outputs = {} of UInt64 => String
      @statuses = {} of UInt64 => Int32
      @list : TUI::List
      @header : TUI::Text
      @command : TUI::Text
      @footer : TUI::Text
      @status : TUI::StatusBar
      @layout : TUI::Column
      @last_height = 24
      @yanked = false

      def initialize
        @selected_sequence = nil
        @raw_view = false
        @list_mode = false
        @zoomed = false
        @viewport = TUI::Viewport.new
        @list = TUI::List.new
        @header = TUI::Text.new("No inputs yet.", wrap: false)
        @command = TUI::Text.new("", wrap: false)
        @footer = TUI::Text.new("")
        @status = TUI::StatusBar.new
        @layout = TUI::Column.new
        refresh
      end

      def render(canvas : TUI::Canvas, bounds : TUI::Rect) : Nil
        @last_height = bounds.height
        @layout.render(canvas, bounds)
      end

      def preferred_width(height : Int32) : Int32
        @layout.preferred_width(height)
      end

      def preferred_height(width : Int32) : Int32
        @layout.preferred_height(width)
      end

      # Consume the event objects published by the input and worker sides.
      def apply(event : JSON::Any) : Nil
        data = event.as_h
        sequence = data["sequence"].as_i.to_u64

        case data["type"].as_s
        when "input"
          unless @inputs.has_key?(sequence)
            @sequence_order << sequence
          end
          @inputs[sequence] = data["command"].as_s
          @outputs[sequence] = @outputs[sequence]? || ""
          @selected_sequence = sequence
          sync_viewport
        when "select"
          select_sequence(sequence) if @inputs.has_key?(sequence)
        when "output"
          chunk = data["chunk"].as_s
          @outputs[sequence] = (@outputs[sequence]? || "") + chunk
          if @selected_sequence == sequence && (!@statuses.has_key?(sequence) || @raw_view)
            @viewport.append(chunk)
          end
        when "complete"
          @statuses[sequence] = data["status"].as_i.to_i32
          if clean_output = data["clean_output"]?
            @clean_outputs[sequence] = clean_output.as_s
          end
          sync_viewport if @selected_sequence == sequence
        else
          raise ArgumentError.new("Unknown output event type: #{data["type"].as_s}")
        end

        refresh
      end

      def current_output : String?
        sequence = @selected_sequence || return nil
        if @statuses.has_key?(sequence) && !@raw_view
          @clean_outputs[sequence]? || @outputs[sequence]?
        else
          @outputs[sequence]?
        end
      end

      def toggle_raw : Nil
        @raw_view = !@raw_view
        sync_viewport
        refresh
      end

      def toggle_wrap : Nil
        @viewport.toggle_wrap
        refresh
      end

      def toggle_list : Nil
        @list_mode = !@list_mode
        if @list_mode
          @list.replace(@sequence_order.map { |sequence| "##{sequence}  #{@inputs[sequence]}" })
          if sequence = @selected_sequence
            if index = @sequence_order.index(sequence)
              @list.select_index(index)
            end
          end
        end
        refresh
      end

      def move_up : Nil
        if @list_mode
          @list.move_selection(-1)
        else
          @viewport.scroll_up
        end
        refresh
      end

      def move_down : Nil
        if @list_mode
          @list.move_selection(1)
        else
          @viewport.scroll_down
        end
        refresh
      end

      def page_up : Nil
        @viewport.page_up(TUI.max(@last_height - 7, 1))
      end

      def page_down : Nil
        @viewport.page_down(TUI.max(@last_height - 7, 1))
      end

      def scroll_left : Nil
        @viewport.scroll_left
      end

      def scroll_right : Nil
        @viewport.scroll_right
      end

      def scroll_to_start : Nil
        @viewport.scroll_to_start
      end

      def scroll_to_end : Nil
        @viewport.scroll_to_end
      end

      def select_previous : Nil
        return if @sequence_order.empty?
        sequence = @selected_sequence || return
        index = @sequence_order.index(sequence) || return
        select_sequence(@sequence_order[index - 1]) if index > 0
        refresh
      end

      def select_next : Nil
        return if @sequence_order.empty?
        sequence = @selected_sequence || return
        index = @sequence_order.index(sequence) || return
        select_sequence(@sequence_order[index + 1]) if index + 1 < @sequence_order.size
        refresh
      end

      def select_from_list : Nil
        return unless @list_mode
        if sequence = @sequence_order[@list.selected_index]?
          @list_mode = false
          select_sequence(sequence)
          refresh
        end
      end

      def toggle_zoom : Bool
        @zoomed = !@zoomed
        refresh
        @zoomed
      end

      def mark_yanked : Nil
        @yanked = true
        refresh
      end

      def raw? : Bool
        @raw_view
      end

      def wrap? : Bool
        @viewport.wrap
      end

      private def select_sequence(sequence : UInt64) : Nil
        return if @selected_sequence == sequence
        @selected_sequence = sequence
        sync_viewport
      end

      private def sync_viewport : Nil
        if sequence = @selected_sequence
          output = if @statuses.has_key?(sequence) && !@raw_view
            @clean_outputs[sequence]? || (@outputs[sequence]? || "")
          else
            @outputs[sequence]? || ""
          end
          @viewport.set_content(output)
        else
          @viewport.set_content("")
        end
      end

      private def refresh : Nil
        if @list_mode
          @header.value = "AVAILABLE OUTPUTS (#{@sequence_order.size})"
          @command.value = ""
        elsif sequence = @selected_sequence
          status = @statuses[sequence]?
          mode = status ? (@raw_view ? "RAW" : "STRIPPED") : "STREAMING"
          wrap = @viewport.wrap ? "WRAP" : "NO-WRAP"
          @header.value = "INPUT ##{sequence} [#{mode}; #{wrap}]"
          @command.value = @inputs[sequence]? || ""
        else
          @header.value = "No inputs yet."
          @command.value = ""
        end

        @footer.value = if @list_mode
          "[Up/Down: select · Enter: open · Ctrl+L: close]"
        elsif @viewport.wrap
          "[Up/Down: scroll · PageUp/PageDown: page · Ctrl+W: no-wrap · Ctrl+L: list]"
        else
          "[Left/Right: horizontal · Home/End: edges · Ctrl+W: wrap · Ctrl+L: list]"
        end

        @status.left = "#{@viewport.line_count} output lines"
        right = [] of String
        if sequence = @selected_sequence
          if status = @statuses[sequence]?
            right << "exit status: #{status}"
          end
        end
        right << "ZOOMED" if @zoomed
        right << "YANKED" if @yanked
        @status.right = right.join(" · ")

        layout = TUI::Column.new
        layout.add(@header)
        layout.add(@command)
        layout.add(TUI::Divider.new)
        if @list_mode
          layout.add(@list, flex: 1)
        else
          layout.add(@viewport, flex: 1)
        end
        layout.add(TUI::Divider.new)
        layout.add(@footer)
        layout.add(@status)
        @layout = layout
        nil
      end

  end
end
