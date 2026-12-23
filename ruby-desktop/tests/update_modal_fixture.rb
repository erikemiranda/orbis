require_relative '../src/workspace'
include WorkspaceNative
require 'stringio'
Wx::App.run do
  api=WorkspaceApi.new(base:ENV.fetch('TEST_API'),token:ENV.fetch('TEST_TOKEN'),flavor:'orbis',test_mode:true)
  frame=WorkspaceFrame.new(api,api.request('session'),preferences:ENV.fetch('DOCK_PREF'),debug_file:ENV.fetch('DOCK_DEBUG'))
  path=ENV.fetch('MODAL_RESULTS')
  frame.define_singleton_method(:public_get) do |_,&block|
    feed={'channel'=>'ruby','versionName'=>'9.9.9','versionCode'=>999999,'windows'=>{'bytes'=>123,'sha256'=>'a'*64,'url'=>'https://github.com/erikemiranda/orbis/releases/download/v9.9.9/Orbis-Setup.exe'}}
    block.call(Struct.new(:body).new(JSON.generate(feed)))
  end
  frame.define_singleton_method(:download_desktop_update) do |_|
    File.open(path,'a'){|f|f.puts 'download accepted (synthetic)'}
    result=confirm(WorkspaceNative::I18n.mark('Instalador íntegro. Fechar o aplicativo e executar a atualização agora?'))
    File.open(path,'a'){|f|f.puts "run accepted=#{result} (synthetic)"}
  end
  frame.show
  timer=Wx::Timer.new(frame);cmd=ENV.fetch('MODAL_COMMAND')
  frame.evt_timer(timer.get_id) do
    next if frame.instance_variable_get(:@busy)||frame.instance_variable_get(:@modal_depth)>0
    if File.exist?(cmd);File.delete(cmd);frame.check_desktop_update(true);end
  end
  timer.start(100)
end
