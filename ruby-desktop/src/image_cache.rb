# frozen_string_literal: true
require 'tmpdir'
require 'fileutils'
module WorkspaceNative
  class ImageCache
    def initialize(api,queue)
      @api=api;@queue=queue;@dir=Dir.mktmpdir('workspace-images-');@cache={};@pending={};@closed=false
    end
    def lookup(space,file,thumbnail_size:nil,&when_ready)
      return unless file&&file['mime'].to_s.start_with?('image/')&&file['bytes'].to_i<=40*1024*1024
      # Grid previews must not occupy the full-resolution cache used by
      # chat/boards. Bound image bytes, dimensions and concurrent downloads.
      thumbnail_size=thumbnail_size.to_i.clamp(32,256) if thumbnail_size
      return if thumbnail_size&&file['bytes'].to_i>12*1024*1024
      key=[space,file['id'],file['sha256'],thumbnail_size];return @cache[key] if @cache.key?(key)
      return if @pending[key]||@closed
      return if thumbnail_size&&@pending.keys.count{|k|k[3]}>=4
      @pending[key]=true
      path=File.join(@dir,SecureRandom.hex(12)+File.extname(file['filename'].to_s)[0,8].to_s)
      Thread.new do
        begin
          @api.download(space,file,path)
          @queue<<proc do
            begin
              next if @closed
              img=Wx::Image.new(path)
              if img.is_ok&&thumbnail_size
                iw=img.get_width;ih=img.get_height
                scale=[thumbnail_size.to_f/iw,thumbnail_size.to_f/ih,1.0].min
                img=img.scale([(iw*scale).round,1].max,[(ih*scale).round,1].max)
              end
              @cache[key]=img.is_ok ? img : nil
              when_ready&.call
            ensure
              @pending.delete(key);File.delete(path) if File.file?(path)
            end
          end
        rescue StandardError
          File.delete(path) if File.file?(path)
          @queue<<proc do
            @pending.delete(key)
            # Failed thumbnail falls back to its type icon; release the slot
            # and let the next visible previews proceed.
            if thumbnail_size&&!@closed;@cache[key]=nil;when_ready&.call;end
          end
        end
      end
      nil
    end
    def dispose
      @closed=true;@cache.clear;FileUtils.remove_entry_secure(@dir) if File.directory?(@dir)
    rescue SystemCallError
    end
  end
end
