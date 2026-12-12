require "tmux_repl"

abstract class OutputScenario < TmuxREPL::Testing::Scenario
  step "start tmux.repl and wait for the output pane" do
    executable = ENV["TMUX_REPL_BIN"]? || "./tmux-repl/bin/tmux.repl"
    start_cli(executable, ["start"])
    expect_visible("No inputs yet.")
  end
end
