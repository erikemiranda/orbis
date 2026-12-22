# frozen_string_literal: true
require_relative 'workspace'
require 'rbconfig'
require 'fileutils'
require 'fiddle'
require_relative 'secret_store'
if RbConfig::CONFIG['host_os'] =~ /mingw|mswin/
  begin
    root=ENV['ORBIS_APP_ROOT']||File.dirname(__FILE__)
    font=File.join(root,'assets','JetBrainsMono-Regular.ttf')
    if File.file?(font)
      path=font.encode('UTF-16LE').b+"\0\0";gdi=Fiddle.dlopen('gdi32.dll')
      Fiddle::Function.new(gdi['AddFontResourceExW'],[Fiddle::TYPE_VOIDP,Fiddle::TYPE_INT,Fiddle::TYPE_VOIDP],Fiddle::TYPE_INT).call(Fiddle::Pointer[path],0x10,0)
    end
  rescue StandardError
  end
end
flavor=ENV.fetch('ORBIS_FLAVOR','mirandesk')
brand=flavor=='orbis' ? 'Orbis' : 'Mirandesk'
root=ENV['ORBIS_APP_ROOT']||File.dirname(__FILE__)
logo=File.join(root,'assets',flavor+'-logo.png');ENV['WORKSPACE_LOGO']=logo if File.file?(logo)
profile=File.join(ENV['LOCALAPPDATA'] || File.join(Dir.home,'.local','share'),brand)
pref=File.join(profile,'RubyUI','layout.json')
Wx::App.run do
  set_appearance(Wx::App::Appearance::Dark) if respond_to?(:set_appearance)
  begin
    if flavor=='orbis'
      api=WorkspaceApi.connect_orbis(profile)
      session=api.request('session')
    else
      require_relative 'private_flavor'
      code=nil
      if SecretStore.available?
        [File.join(profile,'RubyUI','session.bin'),File.join(profile,'NativeUI','session.bin')].each do |path|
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
        dlg=Wx::PasswordEntryDialog.new(nil,'Use o código de acesso do workspace privado.','Mirandesk')
        if dlg.show_modal!=Wx::ID_OK
          dlg.destroy;exit
        end
        code=dlg.get_value.strip;dlg.destroy
        api=WorkspaceApi.new(base:MIRANDESK_ENDPOINT,token:code,flavor:'mirandesk')
        session=api.request('session')
        if SecretStore.available?&&Wx.message_box('Lembrar acesso neste Windows de forma criptografada?','Mirandesk',Wx::YES_NO|Wx::ICON_QUESTION)==Wx::YES
          FileUtils.mkdir_p(File.join(profile,'RubyUI'))
          File.binwrite(File.join(profile,'RubyUI','session.bin'),SecretStore.encrypt(code))
        end
      end
    end
    frame=WorkspaceNative::WorkspaceFrame.new(api,session,preferences:pref);frame.show
  rescue StandardError=>e
    Wx.message_box(e.message,brand,Wx::OK|Wx::ICON_ERROR);exit 1
  end
end
