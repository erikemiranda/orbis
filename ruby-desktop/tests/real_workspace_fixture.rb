require_relative '../src/workspace'
Wx::App.run do
  set_appearance(Wx::App::Appearance::Dark) if respond_to?(:set_appearance)
  api=WorkspaceApi.new(base:ENV.fetch('TEST_API'),token:ENV.fetch('TEST_TOKEN'),flavor:ENV.fetch('TEST_FLAVOR','mirandesk'),owner_host:ENV['TEST_OWNER_HOST']=='1',test_mode:true)
  session=api.request('session')
  frame=WorkspaceNative::WorkspaceFrame.new(api,session,preferences:ENV.fetch('DOCK_PREF'),debug_file:ENV.fetch('DOCK_DEBUG'))
  frame.show
  frame.restore_detached_windows
  # Test-only lifecycle driver: call the same vetoable EVT_CLOSE as the OS.
  if ENV['DOCK_LIFECYCLE']
    timer=Wx::Timer.new(frame)
    frame.evt_timer(timer.get_id) do
      if File.file?(ENV['DOCK_LIFECYCLE'])
        cmd=File.read(ENV['DOCK_LIFECYCLE']);File.delete(ENV['DOCK_LIFECYCLE'])
        target=(cmd=='root'||cmd.start_with?('appearance:')) ? frame : WorkspaceNative::DockFrame.instances.find{|f| f.instance_variable_get(:@detached)}
        warn "LIFECYCLE requested #{cmd} target=#{!!target}" if ENV["DOCK_TRACE"]
        if cmd.start_with?('appearance:')&&target&&api.orbis?
          target.apply_orbis_appearance(target.instance_variable_get(:@orbis_appearance).merge('theme'=>cmd.split(':',2)[1]),true)
        else;target&.close;end
      end
    end
    timer.start(100)
    frame.instance_variable_set(:@lifecycle_test_timer,timer)
  end
  true
end
