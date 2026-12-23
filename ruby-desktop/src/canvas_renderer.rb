# frozen_string_literal: true
require 'json'
require 'fileutils'
module WorkspaceNative
  module CanvasRenderer
    class << self
      attr_reader :active_backend
      def windows_available?
        Wx::PLATFORM=='WXMSW'&&Wx::GraphicsRenderer.respond_to?(:get_direct2d_renderer)
      end
      def load_preference(directory)
        path=File.join(directory,'canvas-renderer.json')
        return if @preference_path==path
        @preference_path=path
        item=JSON.parse(File.read(path)) rescue {}
        @experimental=item.is_a?(Hash)&&item['direct2d']==true
      end
      def requested?
        !!@experimental||ENV['ORBIS_EXPERIMENTAL_DIRECT2D']=='1'
      end
      def save_preference(directory,enabled)
        raise ArgumentError,'invalid renderer preference' unless enabled==true||enabled==false
        path=File.join(directory,'canvas-renderer.json')
        FileUtils.mkdir_p(directory);temp=path+'.tmp'
        File.write(temp,JSON.generate({'direct2d'=>enabled}));File.rename(temp,path)
        @preference_path=path;@experimental=enabled;@disabled=false
        @active_backend=nil
        enabled
      ensure
        File.delete(temp) if defined?(temp)&&temp&&File.file?(temp)
      end
      def diagnostics
        {supported:windows_available?,requested:requested?,active:@active_backend,session_fallback:!!@disabled}
      end
      # wxRuby's GCDC.draw_on disowns the GraphicsContext pointer and destroys
      # the C++ context before returning, within the lifetime of the PaintDC.
      # Keep factory wrappers alive as well; the singleton belongs to wx.
      def selected_renderer
        return if @disabled
        if ENV['ORBIS_TEST_GRAPHICS']=='cairo'&&Wx::PLATFORM=='WXGTK'
          @cairo_renderer ||= Wx::GraphicsRenderer.get_cairo_renderer
        elsif requested?&&windows_available?
          @direct2d_renderer ||= Wx::GraphicsRenderer.get_direct2d_renderer
        end
      rescue StandardError
        nil
      end
      def paint(window)
        renderer=selected_renderer
        unless renderer
          @active_backend='buffered-native-DC';window.paint_buffered{|dc|yield dc};return
        end
        window.paint do |dc|
          begin
            gc=renderer.create_context(dc)
            raise 'No graphics context' unless gc
            @active_backend=renderer.get_name
            Wx::GCDC.draw_on(gc) do |graphics_dc|
              begin
                yield graphics_dc
                graphics_dc.get_graphics_context.flush
              rescue StandardError=>e
                @disabled=true
                warn "Canvas renderer fallback: #{e.class}: #{e.message}"
              end
            end
            gc=nil # native scope owns and already destroyed the context
            if @disabled;@active_backend='native-DC fallback';yield dc;end
          rescue StandardError=>e
            @disabled=true;@active_backend='native-DC fallback'
            warn "Canvas renderer fallback: #{e.class}: #{e.message}";yield dc
          end
        end
      end
    end
  end
end
