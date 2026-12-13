  alias FixtureEvent = NamedTuple(at_ms: Int32, event: JSON::Any)

  def initialize(@directory : String)
  end

  # Replay the input and worker fixtures concurrently into the application's
  # shared queue. Live LavinMQ producers publish through EventDecoder as well.
  def play(events : TUI::EventQueue) : Nil
    input_events = events_from("input-events.jsonl", ["input", "select"])
    worker_events = events_from("worker-events.jsonl", ["output", "complete"])
    started_at = Time.instant
    trace("loaded input=#{input_events.size} worker=#{worker_events.size} events")

    completed = Channel(Exception?).new(2)
    replay_stream("input", input_events, started_at, events, completed)
    replay_stream("worker", worker_events, started_at, events, completed)

    failure = nil
    2.times do
      stream_failure = completed.receive
      failure ||= stream_failure
    end
    raise failure if failure

    trace("replay finished")
  end

  private def replay_stream(source, entries, started_at, events, completed) : Nil
    spawn do
      failure = nil
      begin
        entries.each_with_index do |entry, index|
          target = started_at + entry[:at_ms].milliseconds
          remaining = target - Time.instant
          trace("#{source} event #{index} at #{entry[:at_ms]}ms; remaining=#{remaining.total_milliseconds}")
          sleep remaining if remaining > Time::Span.zero

          published = if source == "input"
            EventDecoder.publish_input(events, entry[:event])
          else
            EventDecoder.publish_worker(events, entry[:event])
          end
          break unless published
          trace("#{source} applied event #{index}: #{entry[:event]["type"].as_s}")
        end
      rescue ex
        failure = ex
      ensure
        completed.send(failure)
      end
    end
  end

  private def trace(message : String) : Nil
    if path = ENV["OUTPUT_FIXTURE_TRACE_FILE"]?
      File.open(path, "a") { |file| file.puts(message) }
    end
  rescue
    nil
  end

  private def events_from(filename : String, allowed_types : Array(String)) : Array(FixtureEvent)
    result = [] of FixtureEvent
    path = File.join(@directory, filename)
    raise "Missing fixture file: #{path}" unless File.file?(path)

    File.each_line(path) do |line|
      next if line.strip.empty?
      envelope = JSON.parse(line)
      event = envelope["event"]
      event_type = event["type"].as_s
      unless allowed_types.includes?(event_type)
        raise ArgumentError.new(
          "#{filename} contains #{event_type.inspect}; expected #{allowed_types.join(" or ")} events."
        )
      end

      at_ms = envelope["at_ms"].as_i.to_i32
      raise ArgumentError.new("#{filename} has a negative at_ms value.") if at_ms < 0

      result << {
        at_ms: at_ms,
        event: event,
      }
    end

    result.sort_by { |entry| entry[:at_ms] }
  end
