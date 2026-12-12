class OutputRenderingScenario < TmuxREPL::Testing::Scenario
  def run_steps : Nil
    record_step("render streaming, stripped and raw output") do
      executable = ENV["TMUX_REPL_BIN"]? || "./tmux-repl/bin/tmux.repl"
      start_cli(executable, ["start"])
      expect_visible("No inputs yet.")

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

      press(:output, "C-g")
      expect_visible("[RAW; WRAP]", "START_MARK_1", "END_MARK_1")

      press(:output, "C-g")
      expect_visible("[STRIPPED; WRAP]", "OUTPUT_STREAM_BEGIN", "OUTPUT_STREAM_END")
      expect_output_without("START_MARK_1")
      expect_output_without("END_MARK_1")
    end
  end
end
