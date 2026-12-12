class OutputZoomClipboardScenario < TmuxREPL::Testing::Scenario
  step "start tmux.repl and wait for the output pane" do
    executable = ENV["TMUX_REPL_BIN"]? || "./tmux-repl/bin/tmux.repl"
    start_cli(executable, ["start"])
    expect_visible("No inputs yet.")
  end

  step "copy the complete selected output to both X11 selections" do
    result = submit(%(printf 'OUTPUT_CLIPBOARD_MARKER\n'))
    result.expect_output("OUTPUT_CLIPBOARD_MARKER").expect_status(0)

    press(:output, "M-y")

    directory = ENV["TMUX_REPL_TEST_CLIPBOARD_DIR"]? ||
      raise "TMUX_REPL_TEST_CLIPBOARD_DIR was not configured."

    clipboard_path = File.join(directory, "clipboard")
    primary_path = File.join(directory, "primary")
    copied = wait_until(5.seconds) do
      File.exists?(clipboard_path) && File.exists?(primary_path)
    end
    raise "Alt+Y did not invoke the clipboard helper for both selections." unless copied

    {"clipboard" => clipboard_path, "primary" => primary_path}.each do |selection, path|
      contents = File.read(path)
      unless contents.includes?("OUTPUT_CLIPBOARD_MARKER")
        raise "The #{selection} selection did not receive the selected output: #{contents.inspect}"
      end
      raise "The #{selection} selection contains raw transcript markers." if contents.includes?("START_MARK_")
    end
  end

  step "zoom Output from Input and restore the original focus" do
    select_pane(:input)
    press(:input, "M-z")
    expect_zoomed(true)
    expect_active_pane(:output)

    press(:output, "M-z")
    expect_zoomed(false)
    expect_active_pane(:input)
  end

  step "zoom and restore Output when Output initiated the action" do
    select_pane(:output)
    press(:output, "M-z")
    expect_zoomed(true)
    expect_active_pane(:output)

    press(:output, "M-z")
    expect_zoomed(false)
    expect_active_pane(:output)
  end
end
