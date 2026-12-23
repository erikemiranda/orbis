require_relative '../src/workspace'
require 'digest'
include WorkspaceNative
Wx::App.run do
  api=WorkspaceApi.new(base:ENV.fetch('TEST_API'),token:ENV.fetch('TEST_TOKEN'),flavor:'orbis',test_mode:true)
  frame=WorkspaceFrame.new(api,api.request('session'),preferences:ENV.fetch('DOCK_PREF'),debug_file:ENV.fetch('DOCK_DEBUG'))
  body='MZ'+('A'*1_048_574)
  frame.define_singleton_method(:public_get) do |_,&block|
    response=Object.new
    response.define_singleton_method(:read_body){|&receive|body.bytes.each_slice(65_536){|chunk|sleep 0.12;receive.call(chunk.pack('C*'))}}
    block.call(response)
  end
  frame.define_singleton_method(:finish_update_progress) do |state,result|
    File.open(ENV.fetch('MODAL_RESULTS'),'a'){|f|f.puts JSON.generate({'cancelled'=>state.snapshot[:cancelled],'error'=>result[1]&.class&.name,'file'=>result[0]})}
    super(state,result)
    File.delete(result[0]) if result[0]&&File.file?(result[0]) # only synthetic file
  end
  frame.define_singleton_method(:tick_update_progress) do
    super()
    state=@update_download_state;w=@update_progress_widgets
    if state&&w
      r=w[:cancel].get_screen_rect
      output={snapshot:state.snapshot,caption:w[:caption].get_label,cancel:[r.x,r.y,r.width,r.height]}
      path=ENV.fetch('PROGRESS_DEBUG');File.write(path+'.tmp',JSON.generate(output));File.rename(path+'.tmp',path)
    end
  end
  frame.show
  timer=Wx::Timer.new(frame);cmd=ENV.fetch('MODAL_COMMAND');$stdout.sync=true
  frame.evt_timer(timer.get_id) do
    next unless File.exist?(cmd)&&!frame.instance_variable_get(:@update_download_state)&&frame.instance_variable_get(:@modal_depth)==0
    mode=File.read(cmd);File.delete(cmd)
    info={'versionName'=>'9.9.9','bytes'=>body.bytesize,'sha256'=>mode=='bad' ? '0'*64 : Digest::SHA256.hexdigest(body),'url'=>'synthetic'}
    frame.download_desktop_update(info)
  end
  timer.start(100)
end
