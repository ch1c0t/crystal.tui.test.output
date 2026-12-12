class OutputExitStatusScenario < TmuxREPL::Testing::Scenario
  step "start tmux.repl and wait for the output pane" do
    executable = ENV["TMUX_REPL_BIN"]? || "./tmux-repl/bin/tmux.repl"
    start_cli(executable, ["start"])
    expect_visible("No inputs yet.")
  end

  step "display a non-zero command exit status" do
    result = submit(%(printf 'OUTPUT_NONZERO_'; printf 'STATUS\n'; exit 7))
    result.expect_output("OUTPUT_NONZERO_STATUS").expect_status(7)
    expect_visible("[exit status: 7]", "OUTPUT_NONZERO_STATUS")
  end
end
