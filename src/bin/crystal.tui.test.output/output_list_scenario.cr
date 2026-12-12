class OutputListScenario < TmuxREPL::Testing::Scenario
  step "start tmux.repl and wait for the output pane" do
    executable = ENV["TMUX_REPL_BIN"]? || "./tmux-repl/bin/tmux.repl"
    start_cli(executable, ["start"])
    expect_visible("No inputs yet.")
  end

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
