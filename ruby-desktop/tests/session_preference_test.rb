require 'tmpdir'
require_relative '../src/session_preference'
S=WorkspaceNative::SessionPreference
Dir.mktmpdir do |dir|
  FileUtils.mkdir_p(File.join(dir,'NativeUI'));old=File.join(dir,'NativeUI','session.bin');File.write(old,'legacy encrypted')
  raise unless S.remembered_paths(dir).include?(old)
  S.remember(dir,'encrypted fixture')
  raise unless File.read(S.remembered_paths(dir).first)=='encrypted fixture'
  S.sign_out(dir)
  raise unless S.remembered_paths(dir).empty?&&File.file?(old)&&!File.exist?(File.join(dir,'RubyUI','session.bin'))
  S.remember(dir,'new encrypted fixture')
  raise unless File.read(S.remembered_paths(dir).first)=='new encrypted fixture'
  puts 'PASS explicit signout disables legacy import without deleting legacy data; renewed login remembered'
end
