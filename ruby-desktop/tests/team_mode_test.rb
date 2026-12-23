require 'tmpdir'
require_relative '../src/api'
S=WorkspaceNative::SessionPreference
class << WorkspaceApi
  attr_accessor :bootstrap_fixture
  alias_method :real_bootstrap_local_for_fixture, :bootstrap_local
  def bootstrap_local(root='http://127.0.0.1:39370/')
    value=bootstrap_fixture.fetch(root)
    raise value if value.is_a?(Exception)
    value
  end
end
Dir.mktmpdir do |profile|
  token='a'*64;team='b'*64;host='http://127.0.0.1:39370/';peer='http://127.0.0.1:49123/'
  File.write(File.join(profile,'identity.json'),JSON.generate({'Token'=>token}))
  WorkspaceApi.bootstrap_fixture={host=>{'token'=>token,'nativeHost'=>true,'version'=>'1.1.2','teamUrl'=>peer},peer=>{'team'=>true,'token'=>team}}
  a=WorkspaceApi.connect_orbis(profile);raise unless a.token==team&&!a.owner_host
  S.set_team_mode(profile,'local');a=WorkspaceApi.connect_orbis(profile);raise unless a.token==token&&a.owner_host
  S.set_team_mode(profile,'team');a=WorkspaceApi.connect_orbis(profile);raise unless a.token==team&&!a.owner_host
  WorkspaceApi.bootstrap_fixture[peer]=WorkspaceApi::Error.new('fixture offline')
  a=WorkspaceApi.connect_orbis(profile);raise unless a.owner_host&&a.startup_notice&&S.team_mode(profile)=='team'
  puts 'PASS team local/remote mode, saved-link isolation and remote-offline local fallback'
  WorkspaceApi.bootstrap_fixture[host]['teamUrl']='https://example.invalid/'
  begin;WorkspaceApi.connect_orbis(profile);raise 'unexpected remote URL allowed';rescue WorkspaceApi::Error=>e;raise unless e.message.include?('inválido');end
  puts 'PASS untrusted non-loopback team address rejected'
end
