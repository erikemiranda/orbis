# frozen_string_literal: true
require 'thread'
module WorkspaceNative
  # A single bounded snapshot, guarded by a mutex. The HTTP thread never
  # accesses native widgets or queues one event per network chunk.
  class UpdateDownloadState
    class Cancelled < StandardError;end
    attr_reader :total
    def initialize(total)
      @total=total.to_i;@mutex=Mutex.new;@bytes=0;@phase=:download;@cancelled=false
    end
    def add(bytes)
      @mutex.synchronize do
        raise Cancelled if @cancelled
        @bytes+=bytes;@bytes
      end
    end
    def check!;@mutex.synchronize{raise Cancelled if @cancelled};end
    def phase=(value);@mutex.synchronize{@phase=value};end
    def cancel;@mutex.synchronize{@cancelled=true};end
    def snapshot;@mutex.synchronize{{bytes:@bytes,total:@total,phase:@phase,cancelled:@cancelled}};end
    def commit
      @mutex.synchronize do
        raise Cancelled if @cancelled
        yield
        @phase=:complete
      end
    end
  end
end
