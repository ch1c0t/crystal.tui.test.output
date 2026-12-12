  alias FixtureEvent = NamedTuple(at_ms: Int32, event: JSON::Any)

  def initialize(@directory : String)
  end

  def play(&block : JSON::Any ->) : Nil
    started_at = Time.instant
    replay_events = events
    trace("loaded #{replay_events.size} events")
    replay_events.each_with_index do |entry, index|
      target = started_at + entry[:at_ms].milliseconds
      remaining = target - Time.instant
      trace("event #{index} at #{entry[:at_ms]}ms; remaining=#{remaining.total_milliseconds}")
      sleep remaining if remaining > Time::Span.zero
      trace("apply event #{index}: #{entry[:event]["type"].as_s}")
      yield entry[:event]
      trace("applied event #{index}")
    end
    trace("replay finished")
  end

  private def trace(message : String) : Nil
    if path = ENV["OUTPUT_FIXTURE_TRACE_FILE"]?
      File.open(path, "a") { |file| file.puts(message) }
    end
  rescue
    nil
  end

  private def events : Array(FixtureEvent)
    result = [] of FixtureEvent
    {"input-events.jsonl", "worker-events.jsonl"}.each do |filename|
      path = File.join(@directory, filename)
      raise "Missing fixture file: #{path}" unless File.file?(path)

      File.each_line(path) do |line|
        next if line.strip.empty?
        envelope = JSON.parse(line)
        result << {
          at_ms: envelope["at_ms"].as_i.to_i32,
          event: envelope["event"],
        }
      end
    end
    result.sort_by { |entry| entry[:at_ms] }
  end
