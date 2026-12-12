require "./output_scenario"

class OutputExitStatusScenario < OutputScenario
  step "display a non-zero command exit status" do
    result = submit(%(printf 'OUTPUT_NONZERO_'; printf 'STATUS\n'; exit 7))
    result.expect_output("OUTPUT_NONZERO_STATUS").expect_status(7)
    expect_visible("[exit status: 7]", "OUTPUT_NONZERO_STATUS")
  end
end
