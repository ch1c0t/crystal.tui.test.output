require "tmux_repl"

abstract class OutputScenario < TmuxREPL::Testing::Scenario
  protected def start_output_app : Nil
    executable = ENV["TMUX_REPL_BIN"]? || "./tmux-repl/bin/tmux.repl"
    start_cli(executable, ["start"])
    expect_visible("No inputs yet.")
  end
end
