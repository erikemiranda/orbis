# frozen_string_literal: true
require_relative 'native_i18n'
require 'rbconfig'
module WorkspaceNative
  # This optional subprocess owns a separate browser profile. It receives no
  # workspace session, token, cookies, file paths, or network endpoint.
  module QuickBrowser
    FILES=%w[QuickBrowser.exe Microsoft.Web.WebView2.Core.dll Microsoft.Web.WebView2.WinForms.dll WebView2Loader.dll].freeze
    SAFE_ENV=%w[SystemRoot SYSTEMROOT WINDIR SystemDrive TEMP TMP USERPROFILE LOCALAPPDATA APPDATA ProgramFiles ProgramW6432 ProgramFiles(x86) ProgramData COMSPEC NUMBER_OF_PROCESSORS PROCESSOR_ARCHITECTURE].freeze
    module_function
    def windows?;RbConfig::CONFIG['host_os'].match?(/mingw|mswin/);end
    def directory(root=ENV['ORBIS_APP_ROOT']||File.dirname(__FILE__))
      File.expand_path(File.join(root,'quick-browser'))
    end
    def installed?
      windows? && FILES.all?{|name|File.file?(File.join(directory,name))}
    end
    def child_environment(source=ENV)
      SAFE_ENV.each_with_object({}){|key,out|value=source[key];out[key]=value if value && !value.empty?}
    end
    def launch(brand)
      raise WorkspaceNative::I18n.mark('O navegador interno requer Windows e o pacote WebView2.',"O navegador interno requer Windows e o pacote WebView2.") unless installed?
      raise WorkspaceNative::I18n.mark('Identidade do aplicativo inválida.',"Identidade do aplicativo inválida.") unless %w[Mirandesk Orbis].include?(brand)
      base=directory
      exe=File.join(base,'QuickBrowser.exe')
      # Argument array semantics: no shell interpretation; only brand label.
      pid=Process.spawn(child_environment,exe,brand,unsetenv_others:true,chdir:base,close_others:true)
      Process.detach(pid)
      true
    end
  end
end
