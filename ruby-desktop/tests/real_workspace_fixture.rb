require_relative '../src/workspace'
Wx::App.run do
  set_appearance(Wx::App::Appearance::Dark) if respond_to?(:set_appearance)
  api=WorkspaceApi.new(base:ENV.fetch('TEST_API'),token:ENV.fetch('TEST_TOKEN'),flavor:ENV.fetch('TEST_FLAVOR','mirandesk'),test_mode:true)
  session=api.request('session')
  frame=WorkspaceNative::WorkspaceFrame.new(api,session,preferences:ENV.fetch('DOCK_PREF'),debug_file:ENV.fetch('DOCK_DEBUG'))
  frame.show
end
