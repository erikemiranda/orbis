# frozen_string_literal: true
require 'rbconfig'
require 'fiddle'
module WorkspaceNative
  # Short optional transitions; never delay navigation or data operations.
  module UIMotion
    module_function
    def enabled?
      return false if ENV['ORBIS_REDUCE_MOTION']=='1'||ENV['GTK_ENABLE_ANIMATIONS']=='0'
      return true unless RbConfig::CONFIG['host_os'].match?(/mingw|mswin/)
      begin
        call=Fiddle::Function.new(Fiddle.dlopen('user32.dll')['SystemParametersInfoW'],[Fiddle::TYPE_INT,Fiddle::TYPE_INT,Fiddle::TYPE_VOIDP,Fiddle::TYPE_INT],Fiddle::TYPE_INT)
        data=Fiddle::Pointer.malloc(4);data[0,4]=[1].pack('L')
        call.call(0x1042,0,data,0)!=0 ? data[0,4].unpack1('L')!=0 : false
      rescue StandardError;false
      end
    end
    def alive?(w);w&&!w.being_deleted? rescue false;end
    def blend(a,b,t)
      Wx::Colour.new(*[a.red,a.green,a.blue].zip([b.red,b.green,b.blue]).map{|x,y|(x+(y-x)*t.clamp(0,1)).round})
    end
    def tween(window,duration=0.15,&block)
      return block.call(1.0) unless enabled?&&alive?(window)
      state=window.instance_variable_get(:@ui_motion_transition)
      unless state
        timer=Wx::Timer.new(window);state={timer:timer};window.instance_variable_set(:@ui_motion_transition,state)
        window.evt_timer(timer.get_id) do
          unless alive?(window);timer.stop;next;end
          t=((Process.clock_gettime(Process::CLOCK_MONOTONIC)-state[:start])/state[:duration]).clamp(0.0,1.0)
          state[:callback]&.call(1-(1-t)**3);if t>=1;timer.stop;state[:callback]=nil;end
        end
        window.evt_window_destroy{|e|timer.stop if e.get_event_object==window;e.skip}
      end
      timer=state[:timer];timer.stop;state[:start]=Process.clock_gettime(Process::CLOCK_MONOTONIC);state[:duration]=duration;state[:callback]=block
      block.call(0.0);timer.start(16);timer
    end
    def cancel(window)
      return unless alive?(window)
      state=window.instance_variable_get(:@ui_motion_transition)
      return unless state
      state[:timer]&.stop;state[:callback]=nil
    rescue StandardError
      nil
    end
    def fade_in(window)
      return unless enabled?&&RbConfig::CONFIG['host_os'].match?(/mingw|mswin/)&&alive?(window)&&window.respond_to?(:can_set_transparent)&&window.can_set_transparent&&window.is_shown_on_screen
      tween(window,0.14){|t|window.set_transparent((195+60*t).round)}
    rescue StandardError
      window.set_transparent(255) if alive?(window)&&window.respond_to?(:set_transparent)
    end
    def pulse(window,accent)
      return unless enabled?&&alive?(window)
      base=window.get_background_colour
      tween(window,0.34){|t|window.set_background_colour(blend(base,accent,(1-t)*0.12));window.refresh(true)}
    end
  end
end
