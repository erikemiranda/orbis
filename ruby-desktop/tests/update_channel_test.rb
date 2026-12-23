require_relative '../src/workspace'
class TestUpdate
  include WorkspaceNative::UpdaterWorkspace
  def initialize(orbis);@api=Struct.new(:orbis?).new(orbis);end
end
m=TestUpdate.new(false);o=TestUpdate.new(true)
base={'channel'=>'ruby','versionCode'=>20007,'versionName'=>'2.0.0-preview.7','file'=>'Mirandesk-Setup.exe','bytes'=>10000,'sha256'=>'a'*64}
raise 'legacy WPF manifest accepted' if m.validate_update(base.reject{|k,_|k=='channel'})
raise 'same version accepted' if m.validate_update(base.merge('versionName'=>'2.0.0-preview.6','versionCode'=>99999999))
raise 'older version accepted' if m.validate_update(base.merge('versionName'=>'2.0.0-preview.2','versionCode'=>99999999))
raise 'wrong channel accepted' if m.validate_update(base.merge('channel'=>'wpf'))
raise 'new Ruby manifest rejected' unless m.validate_update(base)
ob={'channel'=>'ruby','versionCode'=>20007,'versionName'=>'2.0.0-preview.7','windows'=>{'url'=>'https://github.com/erikemiranda/orbis/releases/download/v2.0.0-preview.7/Orbis-Setup.exe','bytes'=>10000,'sha256'=>'b'*64}}
raise 'new Orbis Ruby manifest rejected' unless o.validate_update(ob)
raise 'wrong URL accepted' if o.validate_update(ob.merge('windows'=>ob['windows'].merge('url'=>'https://example.com/Orbis-Setup.exe')))
puts 'PASS Ruby only, newer version only, authenticated URLs'
