require "spec"
require "json"
require "file_utils"
require "../src/output"

describe Output::Application do
  it "renders typed input and worker events with the TUI widgets" do
    app = Output::Application.new
    app.apply_event(JSON.parse(%({"type":"input","sequence":1,"command":"printf hello"})))
    app.apply_event(JSON.parse(%({"type":"output","sequence":1,"chunk":"START_MARK_1\\nhello\\nEND_MARK_1\\n"})))
    app.apply_event(JSON.parse(%({"type":"complete","sequence":1,"status":0,"clean_output":"hello\\n"})))

    frame = TUI::ANSI.strip(app.render_frame(12, 60))
    frame.should contain("INPUT #1 [STRIPPED; WRAP]")
    frame.should contain("hello")
    frame.should_not contain("START_MARK_1")

    app.handle("Ctrl+G").should be_true
    raw_frame = TUI::ANSI.strip(app.render_frame(12, 60))
    raw_frame.should contain("INPUT #1 [RAW; WRAP]")
    raw_frame.should contain("START_MARK_1")
    raw_frame.should contain("END_MARK_1")
  end

  it "composes the available-output list and supports horizontal viewport navigation" do
    app = Output::Application.new
    app.apply_event(JSON.parse(%({"type":"input","sequence":1,"command":"first"})))
    app.apply_event(JSON.parse(%({"type":"output","sequence":1,"chunk":"OUTPUT_WIDE_BEGIN_XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX_OUTPUT_WIDE_END"})))
    app.apply_event(JSON.parse(%({"type":"complete","sequence":1,"status":0,"clean_output":"OUTPUT_WIDE_BEGIN_XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX_OUTPUT_WIDE_END"})))

    app.handle("Ctrl+W").should be_true
    app.render_frame(10, 30)
    app.handle("End").should be_true
    frame = TUI::ANSI.strip(app.render_frame(10, 30))
    frame.should contain("_OUTPUT_WIDE_END")

    app.handle("Home").should be_true
    frame = TUI::ANSI.strip(app.render_frame(10, 30))
    frame.should contain("OUTPUT_WIDE_BEGIN_")
    frame.should_not contain("_OUTPUT_WIDE_END")

    app.apply_event(JSON.parse(%({"type":"input","sequence":2,"command":"second"})))
    app.apply_event(JSON.parse(%({"type":"complete","sequence":2,"status":7,"clean_output":"second output"})))
    app.handle("Ctrl+L").should be_true
    list_frame = TUI::ANSI.strip(app.render_frame(10, 50))
    list_frame.should contain("AVAILABLE OUTPUTS (2)")
    list_frame.should contain("first")
    list_frame.should contain("second")
  end

  it "routes zoom and yank actions to host callbacks" do
    app_yanked = ""
    zoom_states = [] of Bool
    on_yank = ->(text : String) do
      app_yanked = text
      nil
    end
    on_zoom = ->(zoomed : Bool) do
      zoom_states << zoomed
      nil
    end

    app = Output::Application.new(on_yank, on_zoom)
    app.apply_event(JSON.parse(%({"type":"input","sequence":1,"command":"show"})))
    app.apply_event(JSON.parse(%({"type":"output","sequence":1,"chunk":"fixture output"})))
    app.apply_event(JSON.parse(%({"type":"complete","sequence":1,"status":0,"clean_output":"fixture output"})))

    app.handle("Alt+Z").should be_true
    app.handle("Alt+Y").should be_true
    zoom_states.should eq([true])
    app_yanked.should eq("fixture output")

    frame = TUI::ANSI.strip(app.render_frame(10, 60))
    frame.should contain("ZOOMED")
    frame.should contain("YANKED")
  end

  it "rejects worker events in the input-side fixture" do
    directory = File.join(".tmp", "fixture-protocol-#{Process.pid}")
    FileUtils.mkdir_p(directory)
    File.write(
      File.join(directory, "input-events.jsonl"),
      %({"at_ms":0,"event":{"type":"output","sequence":1,"chunk":"wrong source"}}) + "\n"
    )
    File.write(
      File.join(directory, "worker-events.jsonl"),
      %({"at_ms":0,"event":{"type":"complete","sequence":1,"status":0}}) + "\n"
    )

    events = TUI::EventQueue.new
    begin
      error = expect_raises(ArgumentError) do
        Output::FixtureReplay.new(directory).play(events)
      end
      error.message.to_s.should contain("input-events.jsonl")
    ensure
      events.close
      FileUtils.rm_rf(directory)
    end
  end
end

describe Output::EventDecoder do
  it "publishes broker message bodies through the same typed event handlers" do
    app = Output::Application.new

    Output::EventDecoder.publish_input_json(
      app.events,
      %({"type":"input","sequence":9,"command":"printf broker"})
    ).should be_true
    Output::EventDecoder.publish_worker_json(
      app.events,
      %({"type":"output","sequence":9,"chunk":"broker output"})
    ).should be_true
    Output::EventDecoder.publish_worker_json(
      app.events,
      %({"type":"complete","sequence":9,"status":0,"clean_output":"broker output"})
    ).should be_true

    app.events.dispatch_next.should be_true
    app.events.dispatch_next.should be_true
    app.events.dispatch_next.should be_true

    frame = TUI::ANSI.strip(app.render_frame(12, 60))
    frame.should contain("INPUT #9 [STRIPPED; WRAP]")
    frame.should contain("broker output")
  end

  it "rejects event types that do not belong to a producer stream" do
    events = TUI::EventQueue.new
    expect_raises(ArgumentError) do
      Output::EventDecoder.publish_input_json(
        events,
        %({"type":"output","sequence":1,"chunk":"wrong stream"})
      )
    end
    events.close
  end
end
