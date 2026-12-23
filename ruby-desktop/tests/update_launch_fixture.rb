require_relative '../src/workspace'
require 'digest'
include WorkspaceNative
module WorkspaceNative
  module UpdateInstaller
    def self.launch_verified(file)
      File.open(ENV.fetch('LAUNCH_RESULTS'),'a'){|f|f.puts "launch #{File.basename(file)}"}
      raise Errno::EINVAL, 'Synthetic spawn failure'
    end
    def self.open_folder(file)
      File.open(ENV.fetch('LAUNCH_RESULTS'),'a'){|f|f.puts "folder #{File.basename(file)}"}
      true
    end
  end
end
Wx::App.run do
  api=WorkspaceApi.new(base:ENV.fetch('TEST_API'),token:ENV.fetch('TEST_TOKEN'),flavor:'orbis',test_mode:true)
  frame=WorkspaceFrame.new(api,api.request('session'),preferences:ENV.fetch('DOCK_PREF'),debug_file:ENV.fetch('DOCK_DEBUG'))
  body='MZ'+('A'*262_142)
  frame.define_singleton_method(:public_get) do |_,&block|
    response=Object.new
    response.define_singleton_method(:read_body){|&receive|body.bytes.each_slice(65_536){|chunk|sleep 0.05;receive.call(chunk.pack('C*'))}}
    block.call(response)
  end
  frame.define_singleton_method(:finish_update_progress) do |state,result|
    if ENV['ORBis_TEST_UNUSED'] # never set; isolated callback below uses marker
      raise 'unexpected setting'
    end
    if File.exist?(ENV.fetch('TAMPER_MARKER'))&&result[0]
      File.delete(ENV.fetch('TAMPER_MARKER'));File.open(result[0],'r+b'){|f|f.seek(5);f.write('X')}
    end
    super(state,result)
  end
  frame.show
  timer=Wx::Timer.new(frame);cmd=ENV.fetch('MODAL_COMMAND')
  frame.evt_timer(timer.get_id) do
    next unless File.exist?(cmd)&&!frame.instance_variable_get(:@update_download_state)&&frame.instance_variable_get(:@modal_depth)==0
    File.delete(cmd)
    frame.download_desktop_update({'versionName'=>'9.9.9','bytes'=>body.bytesize,'sha256'=>Digest::SHA256.hexdigest(body),'url'=>'synthetic'})
  end
  timer.start(100)
end
