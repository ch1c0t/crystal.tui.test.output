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
      if clean_output = data.as_h["clean_output"]?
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
