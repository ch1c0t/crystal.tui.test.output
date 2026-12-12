  # The output protocol has two independent producers. Each has its own
  # crystal.queue queue; each forwards into one merged queue for the view.
  class EventStreams
    getter input : EventStream
    getter worker : EventStream

    def initialize
      @input = EventStream.new
      @worker = EventStream.new
    end

    def each(&block : JSON::Any ->) : Nil
      merged = Queue(JSON::Any).new
      streams = [@input, @worker]
      remaining = streams.size
      mutex = Sync::Mutex.new

      streams.each do |stream|
        spawn do
          begin
            loop { merged.push(stream.pop) }
          rescue Queue::ClosedError
            mutex.synchronize do
              remaining -= 1
              merged.close if remaining == 0
            end
          end
        end
      end

      begin
        loop { yield merged.pop }
      rescue Queue::ClosedError
        nil
      end
    end

    def close : Nil
      @input.close
      @worker.close
    end
  end
