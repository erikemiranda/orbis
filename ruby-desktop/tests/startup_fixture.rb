# Test harness only: actual app.rb code and first-run startup, synthetic API.
require_relative '../src/workspace'
require_relative '../src/private_flavor' if ENV['ORBIS_FLAVOR']=='mirandesk'
require_relative '../src/secret_store'
class << WorkspaceApi
  alias_method :real_new_for_startup_fixture, :new
  def new(**kwargs)
    real_new_for_startup_fixture(**kwargs.merge(base:ENV.fetch('TEST_API'),token:ENV.fetch('TEST_TOKEN'),test_mode:true))
  end
  def connect_orbis(profile)
    new(base:ENV.fetch('TEST_API'),token:ENV.fetch('TEST_TOKEN'),flavor:'orbis',owner_host:false,test_mode:true)
  end
end
module SecretStore
  def self.available?;true;end
  def self.decrypt(_value);ENV.fetch('TEST_TOKEN');end
end
# Local cache contains fictitious test token only; SecretStore calls are stubbed.
if ENV['ORBIS_FLAVOR']=='mirandesk'
  dir=File.join(ENV.fetch('LOCALAPPDATA'),'Mirandesk','RubyUI')
  FileUtils.mkdir_p(dir);File.binwrite(File.join(dir,'session.bin'),'test-placeholder')
end
load File.expand_path('../src/app.rb',__dir__)
