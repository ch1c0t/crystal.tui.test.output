class OutputRenderingScenario < TmuxREPL::Testing::Scenario
  step "start tmux.repl and wait for the output pane" do
    executable = ENV["TMUX_REPL_BIN"]? || "./tmux-repl/bin/tmux.repl"
    start_cli(executable, ["start"])
    expect_visible("No inputs yet.")
  end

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
