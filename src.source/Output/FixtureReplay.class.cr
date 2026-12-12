class FixtureReplay
  alias FixtureEvent = NamedTuple(at_ms: Int32, event: JSON::Any)

  def initialize(@directory : String)
  end

  def play(&block : JSON::Any ->) : Nil
    started_at = Time.instant
    events.each do |entry|
      target = started_at + entry[:at_ms].milliseconds
      remaining = target - Time.instant
      sleep remaining if remaining > Time::Span.zero
      yield entry[:event]
    end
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
end
