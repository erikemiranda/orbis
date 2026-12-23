# frozen_string_literal: true
require_relative 'native_i18n'
require 'json'
require 'open3'
require 'tmpdir'
require 'fileutils'
require 'rbconfig'
module WorkspaceNative
  # One shared process and one verified local attachment across detached frames.
  module AudioEngine
    class << self
      attr_reader :key,:state,:owner
      def lock;@lock||=Mutex.new;end
      def directory;File.join(ENV['ORBIS_APP_ROOT']||File.dirname(__FILE__),'quick-browser');end
      def available?;RbConfig::CONFIG['host_os'].match?(/mingw|mswin/)&&File.file?(File.join(directory,'AudioEngine.exe'));end
      def extension(file)
        ext=File.extname(file['filename'].to_s).downcase[1..]
        return ext if %w[wav mp3 m4a webm ogg opus aac flac].include?(ext)
        {'audio/wav'=>'wav','audio/mpeg'=>'mp3','audio/mp4'=>'m4a','audio/webm'=>'webm','audio/ogg'=>'ogg','audio/opus'=>'opus','audio/aac'=>'aac','audio/flac'=>'flac'}[file['mime'].to_s.split(';').first]
      end
      def snapshot(key)
        return @state||{} if @key==key
        {}
      end
      def start(owner,key,api,space,file)
        stop
        ext=extension(file)
        @owner=owner;@key=key;@state={loading:true};@started=Process.clock_gettime(Process::CLOCK_MONOTONIC)
        unless ext && file['bytes'].to_i.between?(1,32*1024*1024)
          @state={error:'Formato não suportado ou áudio acima de 32 MB.'};return
        end
        generation=Object.new;lock.synchronize{@generation=generation}
        queue=(@events||=Queue.new)
        Thread.new do
          dir=Dir.mktmpdir('workspace-audio-');path=File.join(dir,WorkspaceNative::I18n.mark("audio.#{ext}","audio.{0}"))
          begin
            api.download(space,file,path)
            retained=lock.synchronize do
              if @generation.equal?(generation);queue<<[generation,:file,dir,path];true;else;false;end
            end
            FileUtils.remove_entry_secure(dir) unless retained
          rescue StandardError
            FileUtils.remove_entry_secure(dir) rescue nil
            queue<<[generation,:error,WorkspaceNative::I18n.mark('Não foi possível baixar e verificar o áudio.',"Não foi possível baixar e verificar o áudio.")]
          end
        end
      end
      def launch(dir,path,generation)
        @dir=dir
        env=%w[SystemRoot SYSTEMROOT WINDIR TEMP TMP USERPROFILE LOCALAPPDATA APPDATA ProgramFiles ProgramW6432 ProgramFiles(x86) ProgramData COMSPEC NUMBER_OF_PROCESSORS PROCESSOR_ARCHITECTURE].each_with_object({}){|k,h|h[k]=ENV[k] if ENV[k]}
        @in,out,err,@wait=Open3.popen3(env,File.join(directory,'AudioEngine.exe'),path,unsetenv_others:true,chdir:directory,close_others:true)
        queue=@events
        Thread.new do
          begin
            out.each_line do |line|
              next if line.bytesize>8192
              data=JSON.parse(line) rescue nil
              queue<<[generation,:status,data] if data.is_a?(Hash)
            end
          rescue IOError
          ensure
            out.close rescue nil
            queue<<[generation,:ended]
          end
        end
        Thread.new{begin;while err.read(4096);end;rescue IOError;ensure;err.close rescue nil;end}
      rescue StandardError
        fail_player(WorkspaceNative::I18n.mark('Não foi possível abrir o decodificador de áudio.',"Não foi possível abrir o decodificador de áudio."))
      end
      def poll
        return unless @events
        until @events.empty?
          gen,kind,*args=@events.pop(true) rescue [nil]
          if !gen.equal?(@generation)
            FileUtils.remove_entry_secure(args[0]) rescue nil if kind==:file
            next
          end
          case kind
          when :file
            if @previous_wait && @previous_wait.alive?
              @events<<[gen,kind,*args];break
            end
            launch(args[0],args[1],gen)
          when :error;fail_player(args[0])
          when :ended;fail_player(WorkspaceNative::I18n.mark('Decodificador encerrado.',"Decodificador encerrado.")) unless @state[:error]
          when :status
            row=args[0]
            if row['error'];fail_player(row['error'].to_s[0,160]);next;end
            if row['ready'] && row['duration'].is_a?(Numeric) && row['duration'].positive?
              @state={duration:row['duration'],position:0,wave:Array(row['wave']).first(64).map{|v|v.to_f.clamp(0,1)},playing:false}
            end
            if @state[:duration] && row['position'].is_a?(Numeric)
              @state[:position]=row['position'].to_f.clamp(0,@state[:duration]);@state[:playing]=row['playing']==true
            end
          end
        end
        if @state && @state[:loading] && Process.clock_gettime(Process::CLOCK_MONOTONIC)-@started>75
          fail_player(WorkspaceNative::I18n.mark('Tempo limite ao preparar o áudio.',"Tempo limite ao preparar o áudio."))
        end
      end
      def command(str)
        return unless @in && !@in.closed?
        @in.write(str+"\n");@in.flush
      rescue StandardError
        fail_player(WorkspaceNative::I18n.mark('Decodificador indisponível.',"Decodificador indisponível."))
      end
      def toggle
        command(@state[:playing] ? 'pause' : 'play') if @state && @state[:duration]
      end
      def seek(fraction)
        return unless @state && @state[:duration]
        command(format(WorkspaceNative::I18n.mark('seek:%.4f',"seek:%.4f"),fraction.to_f.clamp(0,1)*@state[:duration]))
      end
      def fail_player(message)
        k,o=@key,@owner
        stop
        @key,@owner,@state=k,o,{error:message}
      end
      def stop(owner=nil)
        return if owner && !owner.equal?(@owner)
        lock.synchronize do
          @generation=nil
          while @events && !@events.empty?
            event=@events.pop(true) rescue nil
            FileUtils.remove_entry_secure(event[2]) rescue nil if event&&event[1]==:file
          end
        end
        @key=nil;@state={};@owner=nil
        i,w,d=@in,@wait,@dir;@in=@wait=@dir=nil
        if i
          begin;i.write(WorkspaceNative::I18n.mark("pause\nclose\n","pause\nclose\n"));i.flush;i.close;rescue StandardError;end
        end
        @previous_wait=w if w
        if w || d
          Thread.new do
            if w && !w.join(2)
              Process.kill('KILL',w.pid) rescue nil;w.join(2)
            end
            12.times do
              break unless d && File.exist?(d)
              begin;FileUtils.remove_entry_secure(d);break;rescue StandardError;sleep 0.25;end
            end
          end
        end
      end
    end
  end
  module InlineAudio
    def audio_file?(f)
      mime=f['mime'].to_s.downcase;ext=File.extname(f['filename'].to_s).downcase.delete_prefix('.')
      mime.start_with?('audio/') || ((mime.empty?||mime=='application/octet-stream') && %w[wav mp3 m4a webm ogg opus aac flac amr aif aiff caf wma mka].include?(ext))
    end
    def audio_key(f,room=@channel)
      [@space,room,f['id'],f['sha256']]
    end
    def audio_time(value)
      n=value.to_f.floor;"%d:%02d"%[n/60,n%60]
    end
    def audio_player_row(parent,sizer,f,room=@channel,expandable:true)
      key=audio_key(f,room)
      outer=Wx::Panel.new(parent);outer.set_background_colour(parent.get_background_colour)
      line=Wx::BoxSizer.new(Wx::HORIZONTAL)
      play=button(outer,'▶',{primary:false}) do
        next if @session_revoked||key[0]!=@space
        if AudioEngine.key==key && AudioEngine.state[:duration]
          AudioEngine.toggle
        elsif AudioEngine.key!=key || !AudioEngine.state[:loading]
          AudioEngine.start(self,key,@api,@space,f)
        end
        update_inline_audio
      end
      play.set_min_size([33,32]);play.set_tool_tip(WorkspaceNative::I18n.mark('Reproduzir ou pausar áudio',"Reproduzir ou pausar áudio"))
      line.add(play,0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,6)
      body=Wx::BoxSizer.new(Wx::VERTICAL)
      wave=Wx::Panel.new(outer);wave.set_min_size([92,29]);wave.set_background_colour(parent.get_background_colour);wave.set_tool_tip(WorkspaceNative::I18n.mark('Clique para avançar ou voltar no áudio',"Clique para avançar ou voltar no áudio"))
      wave.evt_paint do
        state=AudioEngine.snapshot(key)
        wave.paint do |dc|
          w,h=wave.get_client_size.width,wave.get_client_size.height
          dc.set_background(Wx::Brush.new(wave.get_background_colour));dc.clear
          progress=state[:duration] ? state[:position].to_f/state[:duration] : 0
          bars=state[:wave]||Array.new(32,0.13)
          stride=[w.to_f/[bars.size,1].max,1].max
          bars.each_with_index do |amp,i|
            x=(stride*i+stride/2).round;break if x>=w
            size=[(amp.to_f.clamp(0,1)*(h-6)).round,3].max
            dc.set_pen(Wx::Pen.new(i.to_f/bars.size<progress ? @accent : @line,[stride.to_i-1,1].max))
            dc.draw_line(x,(h-size)/2,x,(h+size)/2)
          end
        end
      end
      wave.evt_left_up do |event|
        next unless AudioEngine.key==key && AudioEngine.state[:duration]
        AudioEngine.seek(event.get_x.to_f/[wave.get_client_size.width-1,1].max)
      end
      time=small_label(outer,WorkspaceNative::I18n.mark('Áudio · clique para ouvir',"Áudio · clique para ouvir"),points:8)
      body.add(wave,0,Wx::EXPAND);body.add(time,0,Wx::EXPAND);line.add(body,1,Wx::EXPAND)
      if expandable
        expand=button(outer,'⛶',{primary:false,subtle:true}){open_audio_player(f,room,keep_playback:true)};expand.set_min_size([30,32]);expand.set_tool_tip(WorkspaceNative::I18n.mark('Ampliar áudio',"Ampliar áudio"));line.add(expand,0,Wx::ALIGN_CENTER_VERTICAL|Wx::LEFT,4)
      end
      outer.set_sizer(line)
      cap=respond_to?(:tool_width) ? [tool_width('chat')-120,245].min : 245
      outer.set_min_size([[cap,150].max,50]);sizer.add(outer,0,Wx::EXPAND|Wx::ALL,6)
      (@inline_audio_controls||=[])<<[key,play,wave,time]
      update_inline_audio
      outer
    end
    def update_inline_audio
      AudioEngine.poll
      (@inline_audio_controls||=[]).select! do |key,play,wave,time|
        next false unless native_window_alive?(play)&&native_window_alive?(wave)&&native_window_alive?(time)
        s=AudioEngine.snapshot(key)
        label=s[:loading] ? '…' : s[:playing] ? 'Ⅱ' : '▶'
        play.set_label(label) unless play.get_label==label
        caption=if s[:loading];WorkspaceNative::I18n.mark('Preparando áudio…',"Preparando áudio…");elsif s[:error];WorkspaceNative::I18n.mark('Falha · tente novamente',"Falha · tente novamente");elsif s[:duration];"#{audio_time(s[:position])} / #{audio_time(s[:duration])}";else;WorkspaceNative::I18n.mark('Áudio · clique para ouvir',"Áudio · clique para ouvir");end
        time.set_label(caption) unless time.get_label==caption
        time.set_tool_tip(s[:error]||caption)
        wave.refresh
        true
      end
    end
    def open_audio_player(f,room='files',keep_playback:false)
      return unless AudioEngine.available? && audio_file?(f)
      key=audio_key(f,room)
      if @audio_popup&&native_window_alive?(@audio_popup);@audio_popup.raise_window;return if @audio_popup_key==key;@audio_popup.close;end
      d=Wx::Dialog.new(self,Wx::ID_ANY,keep_playback ? WorkspaceNative::I18n.mark('Áudio',"Áudio") : f['filename'].to_s,size:[520,210],style:Wx::DEFAULT_DIALOG_STYLE|Wx::RESIZE_BORDER);d.set_background_colour(@bg)
      s=Wx::BoxSizer.new(Wx::VERTICAL);audio_player_row(d,s,f,room,expandable:false)
      actions=Wx::BoxSizer.new(Wx::HORIZONTAL);actions.add_stretch_spacer;actions.add(viewer_expand_button(d),0,Wx::RIGHT,6);actions.add(button(d,WorkspaceNative::I18n.mark('Fechar',"Fechar")){d.close},0);s.add(actions,0,Wx::EXPAND|Wx::ALL,12);d.set_sizer(s)
      @audio_popup=d;@audio_popup_key=key
      d.evt_close{|e|AudioEngine.stop(self) if !keep_playback&&AudioEngine.key==key;@audio_popup=nil;@audio_popup_key=nil;d.destroy}
      d.center_on_parent;d.show
    end
  end
end
