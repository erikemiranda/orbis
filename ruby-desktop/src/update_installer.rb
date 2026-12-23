# frozen_string_literal: true
require 'digest'
require 'rbconfig'
require 'fiddle'
module WorkspaceNative
  module UpdateInstaller
    class ValidationError < StandardError;end
    class LaunchError < StandardError;end
    module_function
    def verify!(file,expected)
      bytes=File.size(file);digest=Digest::SHA256.file(file).hexdigest
      if bytes!=expected.fetch('bytes')||digest!=expected.fetch('sha256')||File.binread(file,2)!='MZ'
        warn "Update verification rejected: bytes=#{bytes} sha256=#{digest}; expected bytes=#{expected['bytes']} sha256=#{expected['sha256']}"
        raise ValidationError,'Instalador não validado. A versão anterior foi mantida.'
      end
      true
    rescue SystemCallError=>e
      warn "Update verification failed: #{e.class}"
      raise ValidationError,'Instalador não validado. A versão anterior foi mantida.'
    end
    def windows?;RbConfig::CONFIG['host_os'].match?(/mingw|mswin/);end
    def wide(value);value.to_s.encode('UTF-16LE').b+"\x00\x00".b;end
    def shell_open(path)
      # ShellExecuteW calls the Windows shell directly, respecting installer
      # manifests and elevation prompts. No command shell, quoting, or parameters.
      shell=Fiddle.dlopen('shell32.dll')
      call=Fiddle::Function.new(shell['ShellExecuteW'],[Fiddle::TYPE_VOIDP]*5+[Fiddle::TYPE_INT],Fiddle::TYPE_INTPTR_T)
      verb=wide('open');target=wide(path);directory=wide(File.directory?(path) ? path : File.dirname(path))
      code=call.call(0,Fiddle::Pointer[verb],Fiddle::Pointer[target],0,Fiddle::Pointer[directory],1)
      raise LaunchError,"Windows ShellExecuteW error #{code}" unless code>32
      true
    rescue Fiddle::DLError,SystemCallError=>e
      raise LaunchError,"Windows ShellExecuteW failed (#{e.class})"
    end
    def launch_verified(file)
      raise LaunchError,'Automatic installer launch is Windows-only' unless windows?
      shell_open(File.expand_path(file))
    end
    def open_folder(file)
      raise LaunchError,'Folder opening is Windows-only' unless windows?
      shell_open(File.dirname(File.expand_path(file)))
    end
  end
end
