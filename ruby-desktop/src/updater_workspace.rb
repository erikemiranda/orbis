# frozen_string_literal: true
require_relative 'native_i18n'
require 'tmpdir'
require 'digest'
require_relative 'update_download_state'
require_relative 'update_installer'
module WorkspaceNative
  module UpdaterWorkspace
    RUBY_VERSION_NAME='2.0.5'
    RUBY_VERSION_CODE=20017
    MIRANDESK_VERSION_NAME='2.0.0-preview.10'
    MIRANDESK_VERSION_CODE=20010
    def ruby_version_name;@api.orbis? ? RUBY_VERSION_NAME : MIRANDESK_VERSION_NAME;end
    def ruby_version_code;@api.orbis? ? RUBY_VERSION_CODE : MIRANDESK_VERSION_CODE;end
    ORBIS_FEED='https://raw.githubusercontent.com/erikemiranda/orbis/main/releases/ruby-latest.json'
    def initialize(*args,**kwargs)
      super
      set_title("#{@brand} · #{ruby_version_name}")
      top=@topbar.get_sizer;if @api.orbis?;version=small_label(@topbar,ruby_version_name,points:8);top.add(version,0,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,7);end;refresh_btn=button(@topbar,'↻',{tab_style: :unselected}){refresh_state(true)};refresh_btn.set_min_size([28,28]);top.add(refresh_btn,0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,22);@topbar.layout
      evt_window_destroy{|e|if e.get_event_object.equal?(self);@update_download_state&.cancel;@update_progress_timer&.stop;end;e.skip}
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
      return if @update_checking||@update_download_state||@update_launching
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
    UPDATE_PROGRESS_TEXT={
      'pt'=>['Baixando atualização','Verificando instalador…','Cancelando…','Cancelar','Download cancelado.'],
      'en'=>['Downloading update','Verifying installer…','Cancelling…','Cancel','Download cancelled.'],
      'fr'=>['Téléchargement de la mise à jour','Vérification du programme…','Annulation…','Annuler','Téléchargement annulé.'],
      'es'=>['Descargando actualización','Verificando instalador…','Cancelando…','Cancelar','Descarga cancelada.']
    }.freeze
    def update_progress_text;UPDATE_PROGRESS_TEXT.fetch(@api.orbis? ? I18n.locale : 'pt',UPDATE_PROGRESS_TEXT['en']);end
    def show_update_progress(state)
      panel=Wx::Panel.new(@outer,Wx::ID_ANY,style:Wx::BORDER_SIMPLE)
      panel.set_background_colour(@surface);panel.set_foreground_colour(@fg)
      s=Wx::BoxSizer.new(Wx::VERTICAL)
      title=colored_label(panel,update_progress_text[0]);s.add(title,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::TOP,8)
      gauge=Wx::Gauge.new(panel,Wx::ID_ANY,100);gauge.set_min_size([-1,8]);s.add(gauge,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::TOP,8)
      row=Wx::BoxSizer.new(Wx::HORIZONTAL);caption=small_label(panel,'0% · 0 kbps',@fg);row.add(caption,1,Wx::ALIGN_CENTER_VERTICAL)
      cancel=Wx::Button.new(panel,Wx::ID_ANY,update_progress_text[3]);cancel.set_min_size([80,26]);cancel.evt_button(cancel.get_id){state.cancel;cancel.disable}
      row.add(cancel,0,Wx::LEFT|Wx::ALIGN_CENTER_VERTICAL,4);s.add(row,0,Wx::EXPAND|Wx::ALL,8)
      panel.set_sizer(s);@update_progress_panel=panel;@update_progress_widgets={title:title,gauge:gauge,caption:caption,cancel:cancel}
      @update_progress_sample=[Process.clock_gettime(Process::CLOCK_MONOTONIC),0,0.0]
      unless @update_progress_timer
        @update_progress_timer=Wx::Timer.new(self)
        evt_timer(@update_progress_timer.get_id){tick_update_progress}
      end
      tick_update_progress;panel.show;panel.raise_window;@update_progress_timer.start(200)
    end
    def tick_update_progress
      state=@update_download_state;return unless state&&native_window_alive?(@update_progress_panel)
      state.cancel if @session_revoked
      snap=state.snapshot;w=@update_progress_widgets;now=Process.clock_gettime(Process::CLOCK_MONOTONIC)
      last,prev,rate=@update_progress_sample;elapsed=now-last
      if elapsed>=0.15
        actual=(snap[:bytes]-prev)*8.0/1000/[elapsed,0.001].max
        rate=rate.zero? ? actual : rate*0.65+actual*0.35
        rate=0.0 if rate<0.5;@update_progress_sample=[now,snap[:bytes],rate]
      end
      percent=(100.0*snap[:bytes]/[snap[:total],1].max).floor.clamp(0,100)
      w[:gauge].set_value(percent)
      text=update_progress_text
      w[:title].set_label(snap[:cancelled] ? text[2] : (snap[:phase]==:verify||snap[:phase]==:complete ? text[1] : text[0]))
      w[:caption].set_label(format('%d%% · %d kbps',percent,rate.round));w[:cancel].enable(!snap[:cancelled]&&snap[:phase]!=:complete)
      panel=@update_progress_panel;sz=@outer.get_client_size;pw=[300,[sz.width-12,100].max].min;ph=105
      wanted=[[sz.width-pw-10,0].max,[sz.height-ph-10,0].max,pw,ph]
      rect=panel.get_rect
      panel.set_size(*wanted) unless [rect.x,rect.y,rect.width,rect.height]==wanted
      panel.layout;panel.raise_window
      return unless @update_download_result&&@modal_depth.to_i==0&&!@drag&&!@canvas_drag&&!@voice&&!@busy
      result=@update_download_result;@update_download_result=nil
      finish_update_progress(state,result)
    end
    def finish_update_progress(state,result)
      @update_progress_timer&.stop
      if native_window_alive?(@update_progress_panel);@update_progress_panel.hide;@update_progress_panel.destroy;end
      @update_progress_panel=nil;@update_progress_widgets=nil;@update_download_state=nil
      file,error,verified_manifest=result
      if @session_revoked
        File.delete(file) if file&&File.file?(file) rescue nil
        return
      end
      if state.snapshot[:cancelled]||error.is_a?(UpdateDownloadState::Cancelled)
        File.delete(file) if file&&File.file?(file)
        set_status_text(update_progress_text[4]);return
      elsif error
        set_status_text(I18n.known(error.message));Wx.message_box(I18n.known(error.message),@brand,Wx::OK|Wx::ICON_WARNING,self);return
      end
      if confirm(WorkspaceNative::I18n.mark('Instalador íntegro. Fechar o aplicativo e executar a atualização agora?',"Instalador íntegro. Fechar o aplicativo e executar a atualização agora?"))&&allowed_to_change?
        verify_installer_for_launch(file,verified_manifest)
      else;set_status_text(WorkspaceNative::I18n.mark("Instalador salvo: #{file}","Instalador salvo: {0}"));end
    end
    def verify_installer_for_launch(file,manifest)
      return if @update_launching
      @update_launching=true
      set_status_text(update_progress_text[1])
      Thread.new do
        error=nil
        begin
          UpdateInstaller.verify!(file,manifest)
        rescue StandardError=>e
          error=e
        end
        @queue<<proc do
          @update_launching=false
          unless @session_revoked
            if error
              warn "Verified installer re-check failed: #{error.class}"
              set_status_text(I18n.known(error.message));Wx.message_box(I18n.known(error.message),@brand,Wx::OK|Wx::ICON_WARNING,self)
            else
              launch_checked_installer(file)
            end
          end
        end
      end
    end
    def installer_launch_notice(file,error)
      warn "Installer launch failed: #{error.class}: #{error.message}"
      strings={
        'pt'=>["O Windows não conseguiu abrir o instalador. O Orbis continua aberto e o instalador verificado foi preservado. Abrir a pasta para instalação manual?","Instalador salvo"],
        'en'=>["Windows could not open the installer. Orbis remains open and the verified installer was preserved. Open its folder for manual installation?","Installer saved"],
        'fr'=>["Windows n’a pas pu ouvrir le programme d’installation. Orbis reste ouvert et le programme vérifié est conservé. Ouvrir son dossier pour l’installer manuellement ?","Programme enregistré"],
        'es'=>["Windows no pudo abrir el instalador. Orbis permanece abierto y el instalador verificado se ha conservado. ¿Abrir su carpeta para instalarlo manualmente?","Instalador guardado"]
      }.fetch(@api.orbis? ? I18n.locale : 'pt')
      set_status_text("#{strings[1]}: #{file}")
      if confirm("#{strings[0]}

#{file}")
        begin;UpdateInstaller.open_folder(file);rescue StandardError=>e;warn "Could not open installer folder: #{e.class}: #{e.message}";end
      end
    end
    def launch_checked_installer(file)
      # A ShellExecuteW failure must never escape a Wx callback and kill Ruby.
      # Refuse automatic install while an operation/gesture/modal is active.
      if @busy||@voice||@drag||@canvas_drag||@modal_depth.to_i>0||!allowed_to_change?
        set_status_text(WorkspaceNative::I18n.mark("Instalador salvo: #{file}","Instalador salvo: {0}"));return
      end
      begin
        UpdateInstaller.launch_verified(file)
      rescue StandardError=>e
        installer_launch_notice(file,e);return
      end
      begin
        close
      rescue StandardError=>e
        # Installer launch already succeeded; do not retry it automatically.
        warn "Workspace close after installer launch failed: #{e.class}: #{e.message}"
        set_status_text(WorkspaceNative::I18n.mark("Instalador salvo: #{file}","Instalador salvo: {0}"))
      end
    end
    def download_desktop_update(info)
      return if @update_download_state||@session_revoked
      path=File.join(Dir.tmpdir,"#{@brand}-#{info['versionName']}-#{uid[0,8]}-Setup.exe")
      partial=path+'.part';state=UpdateDownloadState.new(info['bytes']);@update_download_state=state
      show_update_progress(state)
      Thread.new do
        result=nil
        begin
          sha=Digest::SHA256.new;size=0
          File.open(partial,File::WRONLY|File::CREAT|File::EXCL,0o600) do |out|
            receive=->(r){r.read_body{|part|state.check!;size+=part.bytesize;raise WorkspaceNative::I18n.mark('Tamanho inválido.',"Tamanho inválido.") if size>info['bytes'];out.write(part);sha.update(part);state.add(part.bytesize)}}
            @api.orbis? ? public_get(info['url'],&receive) : @api.request('ruby_desktop_exe',stream:true,&receive)
          end
          state.check!;state.phase=:verify
          digest=sha.hexdigest
          unless size==info['bytes']&&digest==info['sha256']&&File.binread(partial,2)=='MZ'
            warn "Update verification rejected: bytes=#{size} sha256=#{digest}; expected bytes=#{info['bytes']} sha256=#{info['sha256']}"
            raise WorkspaceNative::I18n.mark('Instalador não validado. A versão anterior foi mantida.',"Instalador não validado. A versão anterior foi mantida.")
          end
          state.commit{File.rename(partial,path)};result=[path,nil,{'bytes'=>info['bytes'],'sha256'=>info['sha256']}]
        rescue StandardError=>e
          result=[nil,e]
        ensure
          File.delete(partial) if File.file?(partial) rescue nil
        end
        @queue<<proc{@update_download_result=result if @update_download_state.equal?(state)}
      end
    rescue StandardError
      state&.cancel;@update_download_state=nil;@update_progress_timer&.stop
      @update_progress_panel&.destroy if native_window_alive?(@update_progress_panel)
      raise
    end

  end
end
WorkspaceNative::WorkspaceFrame.prepend(WorkspaceNative::UpdaterWorkspace)
