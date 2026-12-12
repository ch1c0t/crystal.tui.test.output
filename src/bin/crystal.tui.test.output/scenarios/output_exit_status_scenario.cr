require "./output_scenario"

class OutputExitStatusScenario < OutputScenario
  step "start tmux.repl and wait for the output pane" do
    start_output_app
  end

  step "display a non-zero command exit status" do
    result = submit(%(printf 'OUTPUT_NONZERO_'; printf 'STATUS\n'; exit 7))
    result.expect_output("OUTPUT_NONZERO_STATUS").expect_status(7)
    expect_visible("[exit status: 7]", "OUTPUT_NONZERO_STATUS")
  end
end
