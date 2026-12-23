# frozen_string_literal: true
module WorkspaceNative
  class ScaledBitmapCache
    MAX_PIXELS=12_000_000
    MAX_ITEMS=24
    attr_reader :hits,:misses
    def initialize
      @entries={};@pixels=0;@hits=0;@misses=0
    end
    def fetch(image,width,height)
      key=[image.object_id,width,height]
      if (entry=@entries.delete(key))
        @hits+=1;@entries[key]=entry;return entry[0]
      end
      @misses+=1;pixels=width*height
      bitmap=Wx::Bitmap.new(image.scale(width,height))
      if pixels<=MAX_PIXELS
        while @entries.size>=MAX_ITEMS||@pixels+pixels>MAX_PIXELS
          _,old=@entries.shift;@pixels-=old[1]
        end
        @entries[key]=[bitmap,pixels,image];@pixels+=pixels
      end
      bitmap
    end
    def clear;@entries.clear;@pixels=0;end
    def size;@entries.size;end
    def pixels;@pixels;end
  end
end
