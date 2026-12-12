require "tmux_repl"

abstract class OutputScenario < TmuxREPL::Testing::Scenario
  step "start tmux.repl and wait for the output pane" do
    executable = ENV["TMUX_REPL_BIN"]? || "./tmux-repl/bin/tmux.repl"
    start_cli(executable, ["start"])
    expect_visible("No inputs yet.")
  end
end

class OutputRenderingScenario < OutputScenario
  step "show streamed output before the command completes" do
    result = submit(%(printf 'OUTPUT_STREAM_'; printf 'BEGIN\n'; sleep 1; printf 'OUTPUT_STREAM_'; printf 'END\n'))

    expect_visible(
      "[STREAMING; WRAP]",
      "OUTPUT_STREAM_BEGIN",
      timeout: 5.seconds
    )

    result.expect_output("OUTPUT_STREAM_END").expect_status(0)
    expect_visible(
      "[STRIPPED; WRAP]",
      "[exit status: 0]",
      "OUTPUT_STREAM_BEGIN",
      "OUTPUT_STREAM_END"
    )
  end

  step "toggle from stripped output to the raw PTY transcript" do
    press(:output, "C-g")
    expect_visible("[RAW; WRAP]", "START_MARK_1", "END_MARK_1")
  end

  step "toggle back to stripped output" do
    press(:output, "C-g")
    expect_visible("[STRIPPED; WRAP]", "OUTPUT_STREAM_BEGIN", "OUTPUT_STREAM_END")
    expect_output_without("START_MARK_1")
    expect_output_without("END_MARK_1")
  end
end

class OutputExitStatusScenario < OutputScenario
  step "display a non-zero command exit status" do
    result = submit(%(printf 'OUTPUT_NONZERO_'; printf 'STATUS\n'; exit 7))
    result.expect_output("OUTPUT_NONZERO_STATUS").expect_status(7)
    expect_visible("[exit status: 7]", "OUTPUT_NONZERO_STATUS")
  end
end

class OutputViewportScenario < OutputScenario
  step "scroll through a long output transcript vertically" do
    result = submit(%(for i in $(seq 1 80); do printf 'OUTPUT_SCROLL_LINE_%02d\n' "$i"; done))
    result.expect_output("OUTPUT_SCROLL_LINE_80").expect_status(0)
    expect_visible("OUTPUT_SCROLL_LINE_80")

    12.times { press(:output, "PageUp") }
    expect_visible("OUTPUT_SCROLL_LINE_01")
    expect_output_without("OUTPUT_SCROLL_LINE_80")

    press(:output, "Down")
    expect_visible("OUTPUT_SCROLL_LINE_02")
    expect_output_without("OUTPUT_SCROLL_LINE_01")

    press(:output, "Up")
    expect_visible("OUTPUT_SCROLL_LINE_01")

    12.times { press(:output, "PageDown") }
    expect_visible("OUTPUT_SCROLL_LINE_80")
  end

  step "switch between wrapped and horizontally scrolled output" do
    result = submit(%(printf 'OUTPUT_WIDE_'; printf 'BEGIN_'; printf 'X%.0s' $(seq 1 100); printf '_OUTPUT_'; printf 'WIDE_END\n'))
    result.expect_output("OUTPUT_WIDE_BEGIN_", "_OUTPUT_WIDE_END").expect_status(0)
    expect_visible("[WRAP;", "OUTPUT_WIDE_BEGIN_", "_OUTPUT_WIDE_END")

    press(:output, "C-w")
    expect_visible("[NO-WRAP;", "OUTPUT_WIDE_BEGIN_")
    expect_output_without("_OUTPUT_WIDE_END")

    press(:output, "End")
    expect_visible("_OUTPUT_WIDE_END")
    expect_output_without("OUTPUT_WIDE_BEGIN_")

    press(:output, "Home")
    expect_visible("OUTPUT_WIDE_BEGIN_")
    expect_output_without("_OUTPUT_WIDE_END")

    press(:output, "C-w")
    expect_visible("[WRAP;", "OUTPUT_WIDE_BEGIN_", "_OUTPUT_WIDE_END")
  end
end

class OutputListScenario < OutputScenario
  step "submit two commands for the available-outputs list" do
    submit(%(printf 'OUTPUT_LIST_FIRST\n')).expect_output("OUTPUT_LIST_FIRST").expect_status(0)
    submit(%(printf 'OUTPUT_LIST_SECOND\n')).expect_output("OUTPUT_LIST_SECOND").expect_status(0)
  end

  step "open the available-outputs list" do
    press(:output, "C-l")
    expect_visible("AVAILABLE OUTPUTS (2)", "#1", "#2")
  end

  step "close the list and restore the selected output" do
    press(:output, "C-l")
    expect_selected_input(2)
    expect_visible("OUTPUT_LIST_SECOND")
  end
end

class OutputZoomClipboardScenario < OutputScenario
  step "copy the complete selected output to both X11 selections" do
    result = submit(%(printf 'OUTPUT_CLIPBOARD_MARKER\n'))
    result.expect_output("OUTPUT_CLIPBOARD_MARKER").expect_status(0)

    press(:output, "M-y")

    directory = ENV["TMUX_REPL_TEST_CLIPBOARD_DIR"]? ||
      raise "TMUX_REPL_TEST_CLIPBOARD_DIR was not configured."

    clipboard_path = File.join(directory, "clipboard")
    primary_path = File.join(directory, "primary")
    copied = wait_until(5.seconds) do
      File.exists?(clipboard_path) && File.exists?(primary_path)
    end
    raise "Alt+Y did not invoke the clipboard helper for both selections." unless copied

    {"clipboard" => clipboard_path, "primary" => primary_path}.each do |selection, path|
      contents = File.read(path)
      unless contents.includes?("OUTPUT_CLIPBOARD_MARKER")
        raise "The #{selection} selection did not receive the selected output: #{contents.inspect}"
      end
      raise "The #{selection} selection contains raw transcript markers." if contents.includes?("START_MARK_")
    end
  end

  step "zoom Output from Input and restore the original focus" do
    select_pane(:input)
    press(:input, "M-z")
    expect_zoomed(true)
    expect_active_pane(:output)

    press(:output, "M-z")
    expect_zoomed(false)
    expect_active_pane(:input)
  end

  step "zoom and restore Output when Output initiated the action" do
    select_pane(:output)
    press(:output, "M-z")
    expect_zoomed(true)
    expect_active_pane(:output)

    press(:output, "M-z")
    expect_zoomed(false)
    expect_active_pane(:output)
  end
end
