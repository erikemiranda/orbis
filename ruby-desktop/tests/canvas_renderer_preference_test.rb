require 'tmpdir'
require 'json'
require 'wx'
require_relative '../src/canvas_renderer'
r=WorkspaceNative::CanvasRenderer
Dir.mktmpdir do |first|
  r.load_preference(first)
  raise 'default must be off' if r.requested?
  raise 'expected persisted on' unless r.save_preference(first,true)
  raise 'not persisted' unless JSON.parse(File.read(File.join(first,'canvas-renderer.json')))['direct2d']==true
  raise 'request unavailable' unless r.requested?
  if Wx::PLATFORM!='WXMSW'
    raise 'must remain native fallback on non-Windows' if r.selected_renderer
  end
  Dir.mktmpdir do |second|
    r.load_preference(second)
    raise 'new profile must default off' if r.requested?
    r.load_preference(first)
    raise 'existing opt-in not recovered' unless r.requested?
    r.save_preference(first,false)
    raise 'must disable on request' if r.requested?
    File.write(File.join(second,'canvas-renderer.json'),'{"direct2d":"true"}')
    r.load_preference(second)
    raise 'non-boolean cannot enable renderer' if r.requested?
  end
  begin
    r.save_preference(first,'yes');raise 'non-boolean accepted'
  rescue ArgumentError
  end
end
puts 'PASS Direct2D local persisted opt-in, default off, opt-out, invalid preference rejected, unsupported platform native fallback'
