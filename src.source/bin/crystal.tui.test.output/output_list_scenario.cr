class OutputListScenario < TmuxREPL::Testing::Scenario
  def run_steps : Nil
    record_step("open and close the available-outputs list") do
      executable = ENV["TMUX_REPL_BIN"]? || "./tmux-repl/bin/tmux.repl"
      start_cli(executable, ["start"])
      expect_visible("No inputs yet.")

      submit(%(printf 'OUTPUT_LIST_FIRST\n')).expect_output("OUTPUT_LIST_FIRST").expect_status(0)
      submit(%(printf 'OUTPUT_LIST_SECOND\n')).expect_output("OUTPUT_LIST_SECOND").expect_status(0)

      press(:output, "C-l")
      expect_visible("AVAILABLE OUTPUTS (2)", "#1", "#2")

      press(:output, "C-l")
      expect_selected_input(2)
      expect_visible("OUTPUT_LIST_SECOND")
    end
  end
end
