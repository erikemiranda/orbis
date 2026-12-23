require_relative '../src/dock_frame'
Wx::App.run do
  set_appearance(Wx::App::Appearance::Dark) if respond_to?(:set_appearance)
  frame=WorkspaceNative::DockFrame.new(debug_file: ENV.fetch('DOCK_DEBUG'),pref_file: ENV.fetch('DOCK_PREF'))
  frame.show
end
