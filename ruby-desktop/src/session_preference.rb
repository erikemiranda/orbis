# frozen_string_literal: true
require 'fileutils'
module WorkspaceNative
  # Local session preferences, separate from the user's workspace records.
  # Explicit sign-out prevents automatically importing a previous legacy
  # client's remembered token without deleting that other installation's data.
  module SessionPreference
    module_function
    def directory(profile);File.join(profile,'RubyUI');end
    def marker(profile);File.join(directory(profile),'signed-out');end
    def remembered_paths(profile)
      return [] if File.file?(marker(profile))
      [File.join(directory(profile),'session.bin'),File.join(profile,'NativeUI','session.bin')]
    end
    def sign_out(profile)
      dir=directory(profile);FileUtils.mkdir_p(dir)
      temp=marker(profile)+'.tmp';File.write(temp,'1');File.rename(temp,marker(profile))
      cache=File.join(dir,'session.bin');File.delete(cache) if File.file?(cache)
      true
    end
    def team_mode(profile)
      mode=File.read(File.join(directory(profile),'team-mode')).strip rescue ''
      %w[local team].include?(mode) ? mode : 'auto'
    end
    def set_team_mode(profile,mode)
      raise ArgumentError,'Modo de equipe inválido' unless %w[local team].include?(mode)
      dir=directory(profile);FileUtils.mkdir_p(dir);target=File.join(dir,'team-mode');temp=target+'.tmp';File.write(temp,mode);File.rename(temp,target)
    end
    def remember(profile,encrypted)
      dir=directory(profile);FileUtils.mkdir_p(dir)
      temp=File.join(dir,'session.bin.tmp');File.binwrite(temp,encrypted);File.rename(temp,File.join(dir,'session.bin'))
      File.delete(marker(profile)) if File.file?(marker(profile))
    end
  end
end
