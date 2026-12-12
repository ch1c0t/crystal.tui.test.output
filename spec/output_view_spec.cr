require "spec"
require "json"
require "file_utils"
require "../src/output"

describe Output::Application do
  it "renders input and worker events with the TUI widgets" do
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
    app.render_frame(10, 30) # Let the viewport measure its no-wrap width before End.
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

    streams = Output::EventStreams.new
    begin
      error = expect_raises(ArgumentError) do
        Output::FixtureReplay.new(directory).play(streams)
      end
      error.message.to_s.should contain("input-events.jsonl")
    ensure
      streams.close
      FileUtils.rm_rf(directory)
    end
  end
end

describe Output::EventStreams do
  it "merges the two producer queues and preserves order within each source" do
    streams = Output::EventStreams.new

    streams.input.push_json(%({"source":"input","sequence":1})).should be_true
    streams.worker.push_json(%({"source":"worker","sequence":1})).should be_true
    streams.input.push_json(%({"source":"input","sequence":2})).should be_true
    streams.worker.push_json(%({"source":"worker","sequence":2})).should be_true

    streams.input.close
    streams.worker.close
    streams.input.push_json(%({"source":"input","sequence":3})).should be_false

    received = [] of JSON::Any
    streams.each { |event| received << event }

    input_sequences = received
      .select { |event| event["source"].as_s == "input" }
      .map { |event| event["sequence"].as_i }
    worker_sequences = received
      .select { |event| event["source"].as_s == "worker" }
      .map { |event| event["sequence"].as_i }

    input_sequences.should eq([1_i64, 2_i64])
    worker_sequences.should eq([1_i64, 2_i64])
  end
end
