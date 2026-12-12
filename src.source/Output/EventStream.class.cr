  # A producer-facing queue. Multiple producers can publish independently of
  # the consumer; close drains pending events before pop reports closure.
  class EventStream
    def initialize
      @queue = Queue(JSON::Any).new
      @mutex = Sync::Mutex.new
      @closed = false
    end

    def push(event : JSON::Any) : Bool
      @mutex.synchronize do
        if @closed
          false
        else
          @queue.push(event)
          true
        end
      end
    end

    # Convenience for message brokers whose stream payload is JSON text.
    def push_json(body : String) : Bool
      push(JSON.parse(body))
    end

    def pop : JSON::Any
      @queue.pop
    end

    def close : Nil
      @mutex.synchronize do
        unless @closed
          @closed = true
          @queue.close
        end
      end
    end
  end
