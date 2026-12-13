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



def mitamae_worker_events : Array(JSON::Any)
  path = File.expand_path("../test/fixtures/mitamae/worker-events.jsonl", __DIR__)
  File.read_lines(path).map { |line| JSON.parse(line)["event"] }
end

describe "Mitamae file diff rendering" do
  it "preserves diff markers and applies the logger's red, green, and clear styles" do
    worker_events = mitamae_worker_events
    transcript = worker_events.last["clean_output"].as_s
    app = Output::Application.new

    Output::EventDecoder.publish_input_json(
      app.events,
      %({"type":"input","sequence":1,"command":"mitamae local recipe.rb"})
    ).should be_true
    worker_events.each do |event|
      Output::EventDecoder.publish_worker(app.events, event).should be_true
    end

    (worker_events.size + 1).times { app.events.dispatch_next.should be_true }

    frame = app.render_frame(80, 140)
    rendered_rows = frame.lines
    visible_rows = rendered_rows.map { |row| TUI::ANSI.strip(row).rstrip }
    visible = visible_rows.join("\n")

    visible.should contain("INPUT #1 [STRIPPED; WRAP]")
    visible.should contain(" INFO : --- /tmp/mitamae-example.conf")
    visible.should contain(" INFO : +++ /tmp/mitamae-example.conf.tmp")
    visible.should contain(" INFO : @@ -1,2 +1,2 @@")
    visible.should contain(" INFO : -application_mode=legacy-compatibility-with-an-older-backend")
    visible.should contain(" INFO : +application_mode=modern-compatibility-with-the-current-backend")
    visible.should contain(" INFO :  unchanged_setting=preserved")

    red_header_index = visible_rows.index { |row| row.includes?(" INFO : --- /tmp/mitamae-example.conf") }.not_nil!
    green_header_index = visible_rows.index { |row| row.includes?(" INFO : +++ /tmp/mitamae-example.conf.tmp") }.not_nil!
    hunk_index = visible_rows.index { |row| row.includes?("@@ -1,2 +1,2 @@") }.not_nil!
    red_index = visible_rows.index { |row| row.includes?("-application_mode=") }.not_nil!
    green_index = visible_rows.index { |row| row.includes?("+application_mode=") }.not_nil!
    context_index = visible_rows.index { |row| row.includes?("unchanged_setting=preserved") }.not_nil!

    rendered_rows[red_header_index].should contain("\e[31m")
    rendered_rows[red_header_index].should_not contain("\e[32m")
    rendered_rows[green_header_index].should contain("\e[32m")
    rendered_rows[green_header_index].should_not contain("\e[31m")

    rendered_rows[red_index].should contain("\e[31m-\e[0m")
    rendered_rows[red_index].should_not contain("\e[32m")
    rendered_rows[green_index].should contain("\e[32m+\e[0m")
    rendered_rows[green_index].should_not contain("\e[31m")

    rendered_rows[hunk_index].should_not contain("\e[31m")
    rendered_rows[hunk_index].should_not contain("\e[32m")
    rendered_rows[context_index].should_not contain("\e[31m")
    rendered_rows[context_index].should_not contain("\e[32m")
    transcript.should contain("\e[31m")
    transcript.should contain("\e[32m")
  end

  it "reassembles a split SGR sequence and retains color on wrapped streaming and completed rows" do
    worker_events = mitamae_worker_events
    output_events = worker_events.select { |event| event["type"].as_s == "output" }.first(5)
    complete_event = worker_events.find { |event| event["type"].as_s == "complete" }.not_nil!
    app = Output::Application.new

    Output::EventDecoder.publish_input_json(
      app.events,
      %({"type":"input","sequence":1,"command":"mitamae local recipe.rb"})
    ).should be_true
    output_events.each do |event|
      Output::EventDecoder.publish_worker(app.events, event).should be_true
    end

    (output_events.size + 1).times { app.events.dispatch_next.should be_true }

    streaming_frame = app.render_frame(18, 52)
    streaming_rows = streaming_frame.lines
    streaming_visible = streaming_rows.map { |row| TUI::ANSI.strip(row).rstrip }
    streaming_visible.join.should contain("-application_mode=legacy-compatibility-with-an-older-backend")
    streaming_visible.join.should contain("+application_mode=modern-compatibility-with-the-current-backend")
    streaming_visible.join.should_not contain("\e")

    red_index = streaming_visible.index { |row| row.includes?("-application_mode=") }.not_nil!
    green_index = streaming_visible.index { |row| row.includes?("+application_mode=") }.not_nil!
    (red_index + 1).should be < streaming_rows.size
    (green_index + 1).should be < streaming_rows.size

    [red_index, red_index + 1].each do |index|
      streaming_rows[index].should contain("\e[31m")
      streaming_rows[index].should_not contain("\e[32m")
    end
    [green_index, green_index + 1].each do |index|
      streaming_rows[index].should contain("\e[32m")
      streaming_rows[index].should_not contain("\e[31m")
    end

    Output::EventDecoder.publish_worker(app.events, complete_event).should be_true
    app.events.dispatch_next.should be_true

    20.times { app.handle("PageUp").should be_true }
    completed_frame = app.render_frame(18, 52)
    completed_rows = completed_frame.lines
    completed_visible = completed_rows.map { |row| TUI::ANSI.strip(row).rstrip }
    completed_visible.join.should contain("INPUT #1 [STRIPPED; WRAP]")
    completed_visible.join.should contain("-application_mode=legacy-compatibility-with-an-older-backend")
    completed_visible.join.should contain("+application_mode=modern-compatibility-with-the-current-backend")
  end
end


describe "Mitamae output scrolling" do
  it "scrolls a long completed transcript to its beginning and back to its end" do
    worker_events = mitamae_worker_events
    app = Output::Application.new

    Output::EventDecoder.publish_input_json(
      app.events,
      %({"type":"input","sequence":1,"command":"mitamae local recipe.rb"})
    ).should be_true
    worker_events.each do |event|
      Output::EventDecoder.publish_worker(app.events, event).should be_true
    end
    (worker_events.size + 1).times { app.events.dispatch_next.should be_true }

    tail = TUI::ANSI.strip(app.render_frame(40, 120))
    tail.should contain("package[mitamae-demo-resource-48]")
    tail.should_not contain("--- /tmp/mitamae-example.conf")

    app.handle("PageUp").should be_true
    beginning = TUI::ANSI.strip(app.render_frame(40, 120))
    beginning.should contain(" INFO : --- /tmp/mitamae-example.conf")
    beginning.should contain("package[mitamae-demo-resource-01]")
    beginning.should_not contain("package[mitamae-demo-resource-48]")

    app.handle("PageDown").should be_true
    tail_again = TUI::ANSI.strip(app.render_frame(40, 120))
    tail_again.should contain("package[mitamae-demo-resource-48]")
    tail_again.should_not contain("--- /tmp/mitamae-example.conf")
  end
end
