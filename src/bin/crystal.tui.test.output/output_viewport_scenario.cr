class OutputViewportScenario < TmuxREPL::Testing::Scenario
  step "start tmux.repl and wait for the output pane" do
    executable = ENV["TMUX_REPL_BIN"]? || "./tmux-repl/bin/tmux.repl"
    start_cli(executable, ["start"])
    expect_visible("No inputs yet.")
  end

  step "scroll through a long output transcript vertically" do
    result = submit(%(for i in $(seq 1 80); do printf 'OUTPUT_SCROLL_LINE_%02d\n' "$i"; done))
    result.expect_output("OUTPUT_SCROLL_LINE_80").expect_status(0)
    expect_visible("OUTPUT_SCROLL_LINE_80")

    12.times { press(:output, "PageUp") }
    expect_visible("OUTPUT_SCROLL_LINE_01")
    expect_output_without("OUTPUT_SCROLL_LINE_80")

    press(:output, "Down")
    scrolled_down = wait_until(5.seconds) do
      !current_output.includes?("OUTPUT_SCROLL_LINE_01")
    end
    raise "Down did not scroll the output viewport by one line." unless scrolled_down

    expect_visible("OUTPUT_SCROLL_LINE_02")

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
