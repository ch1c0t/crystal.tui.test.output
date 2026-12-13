  # Decode producer payloads at the transport boundary. The resulting
  # application queue contains typed event objects, never JSON::Any.

  def self.publish_input_json(events : TUI::EventQueue, body : String) : Bool
    publish_input(events, JSON.parse(body))
  end

  def self.publish_worker_json(events : TUI::EventQueue, body : String) : Bool
    publish_worker(events, JSON.parse(body))
  end

  def self.publish_input(events : TUI::EventQueue, event : JSON::Any) : Bool
    type = event["type"].as_s
    unless ["input", "select"].includes?(type)
      raise ArgumentError.new("Input stream contains #{type.inspect}; expected input or select.")
    end
    publish(events, event)
  end

  def self.publish_worker(events : TUI::EventQueue, event : JSON::Any) : Bool
    type = event["type"].as_s
    unless ["output", "complete"].includes?(type)
      raise ArgumentError.new("Worker stream contains #{type.inspect}; expected output or complete.")
    end
    publish(events, event)
  end

  # Synchronous adapter retained for focused view specs and diagnostics.
  def self.dispatch(application : TUI::Application, event : JSON::Any) : Bool
    data = event.as_h
    sequence = data["sequence"].as_i.to_u64

    case data["type"].as_s
    when "input"
      application.dispatch_event(InputEvent.new(sequence, data["command"].as_s))
    when "select"
      application.dispatch_event(SelectEvent.new(sequence))
    when "output"
      application.dispatch_event(OutputChunkEvent.new(sequence, data["chunk"].as_s))
    when "complete"
      clean_output = data["clean_output"]?.try(&.as_s)
      application.dispatch_event(CompleteEvent.new(sequence, data["status"].as_i.to_i32, clean_output))
    else
      raise ArgumentError.new("Unknown output event type: #{data["type"].as_s}")
    end
  end

  private def self.publish(events : TUI::EventQueue, event : JSON::Any) : Bool
    data = event.as_h
    sequence = data["sequence"].as_i.to_u64

    case data["type"].as_s
    when "input"
      events.push(InputEvent.new(sequence, data["command"].as_s))
    when "select"
      events.push(SelectEvent.new(sequence))
    when "output"
      events.push(OutputChunkEvent.new(sequence, data["chunk"].as_s))
    when "complete"
      clean_output = data["clean_output"]?.try(&.as_s)
      events.push(CompleteEvent.new(sequence, data["status"].as_i.to_i32, clean_output))
    else
      raise ArgumentError.new("Unknown output event type: #{data["type"].as_s}")
    end
  end
