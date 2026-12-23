# frozen_string_literal: true
require_relative 'native_i18n'
require 'rbconfig'
require 'fileutils'
require 'fiddle'
require_relative 'windows_taskbar'
WorkspaceNative::WindowsTaskbar.process_identity(ENV.fetch('ORBIS_FLAVOR','mirandesk')=='orbis' ? 'Orbis' : 'Mirandesk')
# Set DPI awareness before wx initializes any native HWND. The thread fallback
# covers hosts with an existing process-awareness manifest. No-op on Linux.
if RbConfig::CONFIG['host_os'] =~ /mingw|mswin/
  begin
    user32=Fiddle.dlopen('user32.dll');pmv2=-4 # DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2
    ok=Fiddle::Function.new(user32['SetProcessDpiAwarenessContext'],[Fiddle::TYPE_INTPTR_T],Fiddle::TYPE_INT).call(pmv2)
    if ok==0
      Fiddle::Function.new(user32['SetThreadDpiAwarenessContext'],[Fiddle::TYPE_INTPTR_T],Fiddle::TYPE_INTPTR_T).call(pmv2)
    end
  rescue StandardError
    # Legacy Windows versions retain their existing awareness mode.
  end
end
require_relative 'workspace'
require_relative 'native_appearance'
require_relative 'secret_store'
require_relative 'session_preference'
if RbConfig::CONFIG['host_os'] =~ /mingw|mswin/
  begin
    root=ENV['ORBIS_APP_ROOT']||File.dirname(__FILE__)
    fonts=[File.join(root,'assets','JetBrainsMono-Regular.ttf')]
    font_dir=File.join(root,'assets','fonts')
    fonts.concat(Dir.children(font_dir).grep(/\A[A-Za-z0-9-]+\.ttf\z/).sort.map{|f|File.join(font_dir,f)}) if File.directory?(font_dir)
    gdi=Fiddle.dlopen('gdi32.dll');register=Fiddle::Function.new(gdi['AddFontResourceExW'],[Fiddle::TYPE_VOIDP,Fiddle::TYPE_INT,Fiddle::TYPE_VOIDP],Fiddle::TYPE_INT)
    fonts.each do |font|
      next unless File.file?(font)
      path=font.encode(WorkspaceNative::I18n.mark('UTF-16LE',"UTF-16LE")).b+"\0\0";register.call(Fiddle::Pointer[path],0x10,0)
    end
  rescue StandardError
  end
end
flavor=ENV.fetch('ORBIS_FLAVOR','mirandesk')
brand=flavor=='orbis' ? WorkspaceNative::I18n.mark('Orbis',"Orbis") : WorkspaceNative::I18n.mark('Mirandesk',"Mirandesk")
root=ENV['ORBIS_APP_ROOT']||File.dirname(__FILE__)
logo=File.join(root,'assets',flavor+'-logo.png');ENV['WORKSPACE_LOGO']=logo if File.file?(logo)
profile=File.join(ENV['LOCALAPPDATA'] || File.join(Dir.home,'.local','share'),brand)
pref=File.join(profile,'RubyUI','layout.json')
WorkspaceNative::I18n.setup(flavor=='orbis',pref)
Wx::App.run do
  # Our workspace controls are explicitly refreshed by input, state, and
  # bounded timers; no app control subscribes to idle/UpdateUI events.
  # Avoid wx's per-window idle fan-out on large native multi-pane layouts.
  # Keep normal native input, paint, menu, focus, and internal-idle processing.
  begin
    unless ENV['ORBIS_LEGACY_IDLE']=='1'
      Wx::IdleEvent.set_mode(Wx::IdleMode::IDLE_PROCESS_SPECIFIED)
      Wx::UpdateUIEvent.set_mode(Wx::UpdateUIMode::UPDATE_UI_PROCESS_SPECIFIED)
      Wx::UpdateUIEvent.set_update_interval(250)
    end
  rescue StandardError=>e
    warn "Native idle optimization unavailable: #{e.class}"
  end
  if flavor=='orbis'
    palette=WorkspaceNative::NativeAppearance.effective_palette(pref,WorkspaceNative::OrbisFeatures::THEMES)
    WorkspaceNative::NativeAppearance.apply(WorkspaceNative::NativeAppearance.light_colour?(palette))
  else
    set_appearance(Wx::App::Appearance::Dark) if respond_to?(:set_appearance)
  end
  set_exit_on_frame_delete(false)
  begin
    if flavor=='orbis'
      api=WorkspaceApi.connect_orbis(profile)
      session=api.request('session')
    else
      require_relative 'private_flavor'
      code=nil
      if SecretStore.available?
        WorkspaceNative::SessionPreference.remembered_paths(profile).each do |path|
          next unless File.file?(path)
          begin
            code=SecretStore.decrypt(File.binread(path))
            api=WorkspaceApi.new(base:MIRANDESK_ENDPOINT,token:code,flavor:'mirandesk');session=api.request('session');break
          rescue StandardError
            code=nil;api=nil;session=nil
          end
        end
      end
      unless api&&session
        dlg=Wx::PasswordEntryDialog.new(nil,WorkspaceNative::I18n.mark('Use o código de acesso do workspace privado.',"Use o código de acesso do workspace privado."),WorkspaceNative::I18n.mark('Mirandesk',"Mirandesk"))
        WorkspaceNative::DockFrame.apply_mirandesk_icon(dlg)
        if dlg.show_modal!=Wx::ID_OK
          dlg.destroy;exit
        end
        code=dlg.get_value.strip;dlg.destroy
        api=WorkspaceApi.new(base:MIRANDESK_ENDPOINT,token:code,flavor:'mirandesk')
        session=api.request('session')
        if SecretStore.available?&&Wx.message_box(WorkspaceNative::I18n.mark('Lembrar acesso neste Windows de forma criptografada?',"Lembrar acesso neste Windows de forma criptografada?"),WorkspaceNative::I18n.mark('Mirandesk',"Mirandesk"),Wx::YES_NO|Wx::ICON_QUESTION)==Wx::YES
          WorkspaceNative::SessionPreference.remember(profile,SecretStore.encrypt(code))
        end
      end
    end
    # Hold the actual top-level window for the lifetime of the native app.
    @workspace_frame=WorkspaceNative::WorkspaceFrame.new(api,session,preferences:pref)
    frame=@workspace_frame
    set_top_window(frame)
    restored_maximized=frame.restore_main_window_geometry
    frame.center_on_screen if restored_maximized.nil?
    frame.show(true)
    frame.iconize(false)
    frame.maximize(true) if restored_maximized.nil?||restored_maximized
    frame.raise_window
    frame.layout
    frame.refresh
    frame.restore_detached_windows
    frame.set_status_text(WorkspaceNative::I18n.known(api.startup_notice)) if api.respond_to?(:startup_notice)&&api.startup_notice
    set_exit_on_frame_delete(true)
    frame.call_after do
      unless frame.being_deleted?
        frame.show(true)
        frame.raise_window
        frame.layout
        frame.refresh
      end
    end
    true # wxWidgets OnInit must return true to enter its main loop.
  rescue StandardError=>e
    warn WorkspaceNative::I18n.mark("Startup: #{e.class} at #{Array(e.backtrace).first}","Startup: {0} at {1}")
    Wx.message_box(WorkspaceNative::I18n.known(e.message),brand,Wx::OK|Wx::ICON_ERROR);exit 1
  end
end
