# frozen_string_literal: true
require 'json'
module WorkspaceNative
  # Use the supported wxWidgets application appearance API rather than
  # replacing native scrolling controls. Native scrollbars keep OS pointer,
  # keyboard, wheel, accessibility and sizing behavior.
  module NativeAppearance
    module_function
    def light_colour?(hex)
      raw=hex.to_s.delete_prefix('#')
      return false unless raw.match?(/\A[0-9a-fA-F]{6}\z/)
      values=raw.scan(/../).map{|v|v.to_i(16)/255.0}.map{|v|v<=0.04045 ? v/12.92 : ((v+0.055)/1.055)**2.4}
      lum=values.zip([0.2126,0.7152,0.0722]).sum{|v,w|v*w}
      (lum+0.05)/0.05>1.05/(lum+0.05)
    end
    def effective_palette(preferences,themes)
      dir=File.dirname(preferences)
      manual=JSON.parse(File.read(File.join(dir,'appearance.json'))) rescue {}
      manual={} unless manual.is_a?(Hash)
      schedule=JSON.parse(File.read(File.join(dir,'auto-theme.json'))) rescue {}
      key=AutoTheme.active(AutoTheme.normalize(schedule,themes.keys))||manual['theme']||'Claro'
      themes.fetch(key,themes.fetch('Claro'))[0]
    end
    def apply(light)
      wanted=light ? :light : :dark
      return @last_result if @mode==wanted
      app=Wx.get_app
      return nil unless app&&app.respond_to?(:set_appearance)
      appearance=light ? Wx::App::Appearance::Light : Wx::App::Appearance::Dark
      result=app.set_appearance(appearance)
      @requested=wanted;@last_result=result.to_s
      if result==Wx::App::AppearanceResult::Ok
        @mode=wanted
      elsif Wx::PLATFORM=='WXMSW'&&app.respond_to?(:msw_enable_dark_mode)
        # wx 3.3.4+ also exposes an explicit native MSW light/dark API.
        # If the preferred API refuses a change, use that native fallback.
        flag=light ? :DarkMode_Never : :DarkMode_Always
        if Wx::App.const_defined?(flag)&&app.msw_enable_dark_mode(Wx::App.const_get(flag))
          @mode=wanted;@last_result='MSW native appearance fallback'
        end
      end
      @last_result
    rescue StandardError=>e
      @last_result=e.class.name
      nil
    end
    def diagnostics
      {'requested'=>@requested.to_s,'applied'=>@mode.to_s,'result'=>@last_result}
    end
  end
end
