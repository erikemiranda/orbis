# frozen_string_literal: true
require 'tmpdir'
require 'fileutils'
module WorkspaceNative
  class ImageCache
    def initialize(api,queue)
      @api=api;@queue=queue;@dir=Dir.mktmpdir('workspace-images-');@cache={};@pending={};@closed=false
    end
    def lookup(space,file,&when_ready)
      return unless file&&file['mime'].to_s.start_with?('image/')&&file['bytes'].to_i<=40*1024*1024
      key=[space,file['id'],file['sha256']];return @cache[key] if @cache.key?(key)
      return if @pending[key]||@closed
      @pending[key]=true
      path=File.join(@dir,SecureRandom.hex(12)+File.extname(file['filename'].to_s)[0,8].to_s)
      Thread.new do
        begin
          @api.download(space,file,path)
          @queue<<proc do
            begin
              next if @closed
              img=Wx::Image.new(path)
              @cache[key]=img.is_ok ? img : nil
              when_ready&.call
            ensure
              @pending.delete(key);File.delete(path) if File.file?(path)
            end
          end
        rescue StandardError
          File.delete(path) if File.file?(path)
          @queue<<proc{@pending.delete(key)}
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
