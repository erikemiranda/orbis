# frozen_string_literal: true
require_relative 'native_i18n'
require 'tmpdir'
require 'digest'
module WorkspaceNative
  module UpdaterWorkspace
    RUBY_VERSION_NAME='2.0.1'
    RUBY_VERSION_CODE=20013
    MIRANDESK_VERSION_NAME='2.0.0-preview.10'
    MIRANDESK_VERSION_CODE=20010
    def ruby_version_name;@api.orbis? ? RUBY_VERSION_NAME : MIRANDESK_VERSION_NAME;end
    def ruby_version_code;@api.orbis? ? RUBY_VERSION_CODE : MIRANDESK_VERSION_CODE;end
    ORBIS_FEED='https://raw.githubusercontent.com/erikemiranda/orbis/main/releases/ruby-latest.json'
    def initialize(*args,**kwargs)
      super
      set_title("#{@brand} · #{ruby_version_name}")
      top=@topbar.get_sizer;if @api.orbis?;version=small_label(@topbar,ruby_version_name,points:8);top.add(version,0,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,7);end;refresh_btn=button(@topbar,'↻',{tab_style: :unselected}){refresh_state(true)};refresh_btn.set_min_size([28,28]);top.add(refresh_btn,0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,22);@topbar.layout
      return if @debug_file
      @update_timer=Wx::Timer.new(self);evt_timer(@update_timer.get_id){@update_timer.stop;check_desktop_update};@update_timer.start(850,true)
    end
    def public_get(url,depth=0,&block)
      raise WorkspaceNative::I18n.mark('Redirecionamento de atualização recusado.',"Redirecionamento de atualização recusado.") if depth>3
      uri=URI(url);hosts=%w[raw.githubusercontent.com github.com release-assets.githubusercontent.com objects.githubusercontent.com]
      raise WorkspaceNative::I18n.mark('Destino de atualização inválido.',"Destino de atualização inválido.") unless uri.scheme=='https'&&hosts.include?(uri.host)&&uri.userinfo.nil?&&uri.fragment.nil?
      WorkspaceApi.http(uri).start do |h|
        h.request(Net::HTTP::Get.new(uri.request_uri,{WorkspaceNative::I18n.mark('User-Agent',"User-Agent")=>WorkspaceNative::I18n.mark('Orbis-Ruby-Updater',"Orbis-Ruby-Updater"),WorkspaceNative::I18n.mark('Cache-Control',"Cache-Control")=>'no-store'})) do |r|
          if r.is_a?(Net::HTTPRedirection);return public_get(URI.join(uri.to_s,r['location']).to_s,depth+1,&block)
          elsif r.is_a?(Net::HTTPSuccess);return block.call(r)
          elsif r.code=='404';return nil
          else;raise WorkspaceNative::I18n.mark("Servidor de atualização HTTP #{r.code}","Servidor de atualização HTTP {0}");end
        end
      end
    end
    def check_desktop_update(interactive=false)
      return if @update_checking
      @update_checking=true
      Thread.new do
        begin
          data=if @api.orbis?
            public_get(ORBIS_FEED){|r|JSON.parse(r.body)}
          else
            begin;@api.request('ruby_desktop_update');rescue WorkspaceApi::Error=>e;raise unless e.status==404;nil;end
          end
          info=validate_update(data)
          @queue<<proc do
            @update_checking=false;@update_info=info
            if info
              set_status_text(WorkspaceNative::I18n.mark("Atualização disponível: #{info['versionName']}","Atualização disponível: {0}"))
              # Background checks must not block opening the workspace.
              download_desktop_update(info) if interactive&&confirm(WorkspaceNative::I18n.mark("#{@brand} #{info['versionName']} disponível. Baixar o instalador verificado?","{0} {1} disponível. Baixar o instalador verificado?"))
            elsif interactive;Wx.message_box(WorkspaceNative::I18n.mark("Você está na versão #{ruby_version_name}.","Você está na versão {0}."),WorkspaceNative::I18n.mark('Atualizações',"Atualizações"),Wx::OK,self);end
          end
        rescue StandardError=>e
          @queue<<proc{@update_checking=false;set_status_text(WorkspaceNative::I18n.mark('Não foi possível verificar atualização.',"Não foi possível verificar atualização."));Wx.message_box(WorkspaceNative::I18n.known(e.message),WorkspaceNative::I18n.mark('Atualizações',"Atualizações"),Wx::OK,self) if interactive}
        end
      end
    end
    def version_order(version)
      core,preview=version.split('-preview.',2)
      core.split('.').map(&:to_i)+[preview ? 0 : 1,preview.to_i]
    end
    def validate_update(data)
      return unless data.is_a?(Hash)&&data['channel']=='ruby'&&data['versionCode'].is_a?(Integer)&&data['versionCode']>ruby_version_code
      version=data['versionName'].to_s;return unless /\A\d+\.\d+\.\d+(?:-preview\.\d+)?\z/.match?(version)
      return unless (version_order(version)<=>version_order(ruby_version_name))==1
      asset=@api.orbis? ? data['windows'] : data
      return unless asset.is_a?(Hash)&&asset['bytes'].is_a?(Integer)&&asset['bytes'].between?(1,314572800)&&/\A[a-f0-9]{64}\z/.match?(asset['sha256'].to_s)
      if @api.orbis?
        return unless asset['url'].to_s=="https://github.com/erikemiranda/orbis/releases/download/v#{version}/Orbis-Setup.exe"
      else
        return unless asset['file']=='Mirandesk-Setup.exe'
      end
      asset.merge('versionName'=>version)
    end
    def download_desktop_update(info)
      return if @busy
      path=File.join(Dir.tmpdir,WorkspaceNative::I18n.mark("#{@brand}-#{info['versionName']}-#{uid[0,8]}-Setup.exe","{0}-{1}-{2}-Setup.exe"))
      async(WorkspaceNative::I18n.mark('Baixando instalador…',"Baixando instalador…"),-> {
        sha=Digest::SHA256.new;size=0
        File.open(path,'wb',0o600) do |out|
          receive=->(r){r.read_body{|part|size+=part.bytesize;raise WorkspaceNative::I18n.mark('Tamanho inválido.',"Tamanho inválido.") if size>info['bytes'];sha.update(part);out.write(part)}}
          @api.orbis? ? public_get(info['url'],&receive) : @api.request('ruby_desktop_exe',stream:true,&receive)
        end
        raise WorkspaceNative::I18n.mark('Instalador não validado. A versão anterior foi mantida.',"Instalador não validado. A versão anterior foi mantida.") unless size==info['bytes']&&sha.hexdigest==info['sha256']&&File.binread(path,2)=='MZ'
        path
      }) do |file|
        if confirm(WorkspaceNative::I18n.mark('Instalador íntegro. Fechar o aplicativo e executar a atualização agora?',"Instalador íntegro. Fechar o aplicativo e executar a atualização agora?"))&&allowed_to_change?
          Process.spawn(file,close_others:true);close
        else;set_status_text(WorkspaceNative::I18n.mark("Instalador salvo: #{file}","Instalador salvo: {0}"));end
      end
    end

  end
end
WorkspaceNative::WorkspaceFrame.prepend(WorkspaceNative::UpdaterWorkspace)
