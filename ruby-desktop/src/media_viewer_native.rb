# frozen_string_literal: true
require_relative 'native_i18n'
require 'tmpdir'
require 'fileutils'
require_relative 'avatar_photo'
require_relative 'viewer_zoom'
module WorkspaceNative
  module NativeVisualMedia
    IMAGE_MIME=%w[image/png image/jpeg image/gif image/bmp image/x-ms-bmp image/webp].freeze
    IMAGE_EXT=%w[.png .jpg .jpeg .gif .bmp .webp].freeze
    VIDEO_MIME=%w[video/mp4 video/quicktime video/webm video/x-matroska video/x-msvideo video/mpeg video/x-ms-wmv].freeze
    VIDEO_EXT=%w[.mp4 .m4v .mov .webm .mkv .avi .mpeg .mpg .wmv].freeze
    MAX_IMAGE=40*1024*1024
    MAX_VIDEO=512*1024*1024
    def image_file?(file);IMAGE_MIME.include?(file['mime'].to_s.downcase)||IMAGE_EXT.include?(File.extname(file['filename'].to_s).downcase);end
    def video_file?(file);mime=file['mime'].to_s.downcase;return false if mime.start_with?('audio/');VIDEO_MIME.include?(mime)||((mime.empty?||mime=='application/octet-stream')&&VIDEO_EXT.include?(File.extname(file['filename'].to_s).downcase));end
    def media_open_label(file)
      return WorkspaceNative::I18n.mark('Abrir PDF',"Abrir PDF") if pdf_file?(file)
      return WorkspaceNative::I18n.mark('Abrir imagem',"Abrir imagem") if image_file?(file)
      return WorkspaceNative::I18n.mark('Ouvir áudio',"Ouvir áudio") if respond_to?(:audio_file?,true)&&audio_file?(file)
      return WorkspaceNative::I18n.mark('Ver vídeo',"Ver vídeo") if video_file?(file)
      nil
    end
    def media_open_action?(label);[WorkspaceNative::I18n.mark('Abrir PDF',"Abrir PDF"),WorkspaceNative::I18n.mark('Abrir imagem',"Abrir imagem"),WorkspaceNative::I18n.mark('Ver vídeo',"Ver vídeo"),WorkspaceNative::I18n.mark('Ouvir áudio',"Ouvir áudio"),WorkspaceNative::I18n.mark('Detalhes',"Detalhes")].include?(label);end
    def viewer_expand_button(dlg)
      original=nil;control=nil
      control=button(dlg,WorkspaceNative::I18n.mark('Ampliar',"Ampliar"),{primary:false}) do
        if original
          dlg.set_size(original);original=nil;control.set_label(WorkspaceNative::I18n.mark('Ampliar',"Ampliar"))
        else
          original=dlg.get_screen_rect;center=Wx::Point.new(original.x+original.width/2,original.y+original.height/2);monitor=Wx::Display.get_from_point(center);monitor=0 if monitor<0
          area=Wx::Display.new(monitor).get_client_area;dlg.set_size(area.x+6,area.y+6,[area.width-12,1].max,[area.height-12,1].max);control.set_label(WorkspaceNative::I18n.mark('Reduzir',"Reduzir"))
        end
        dlg.layout;dlg.refresh
      end
      control.set_tool_tip(WorkspaceNative::I18n.mark('Ampliar ou reduzir a janela do leitor',"Ampliar ou reduzir a janela do leitor"));control
    end
    def open_original_file(file)
      case media_open_label(file)
      when WorkspaceNative::I18n.mark('Abrir PDF',"Abrir PDF");open_pdf_reader(file)
      when WorkspaceNative::I18n.mark('Abrir imagem',"Abrir imagem");open_image_viewer(file)
      when WorkspaceNative::I18n.mark('Ver vídeo',"Ver vídeo");open_video_player(file)
      when WorkspaceNative::I18n.mark('Ouvir áudio',"Ouvir áudio");open_audio_player(file)
      else;Wx.message_box(WorkspaceNative::I18n.mark('Não há um visualizador interno para este formato. Use Baixar original se precisar exportá-lo.',"Não há um visualizador interno para este formato. Use Baixar original se precisar exportá-lo."),@brand,Wx::OK|Wx::ICON_INFORMATION,self)
      end
    end
    def media_entry(file,predicate,limit)
      return nil if @session_revoked
      entry=item('files',file['id'])
      return nil unless entry&&entry['deletedAt'].to_s.empty?&&send(predicate,entry)
      unless entry['bytes'].to_i.between?(1,limit)
        Wx.message_box(WorkspaceNative::I18n.mark("Arquivo acima de #{limit/(1024*1024)} MiB. Baixe o original para abrir no leitor do sistema.","Arquivo acima de {0} MiB. Baixe o original para abrir no leitor do sistema."),@brand,Wx::OK|Wx::ICON_INFORMATION,self);return nil
      end
      entry
    end
    def media_still_authorized?(space,entry)
      state=@api.request('state',space:space)
      Array(state['files']).any?{|f|f['id']==entry['id']&&f['deletedAt'].to_s.empty?&&f['sha256']==entry['sha256']}
    rescue StandardError
      false
    end
    def media_cleanup(dir,worker)
      return unless dir
      # Native Windows codecs can retain the local handle until Destroy's
      # pending event is processed. Retry cleanup after the handle is closed.
      Thread.new do
        worker&.join
        12.times do
          begin
            FileUtils.remove_entry_secure(dir) if File.directory?(dir)
            break
          rescue SystemCallError
            sleep(0.5)
          end
        end
      end
    end
    # Bounded local raster dimensions before any codec is asked to decode.
    def native_image_dimensions(path)
      data=File.binread(path,MAX_IMAGE+1)
      raise WorkspaceNative::I18n.mark('Imagem acima do limite.',"Imagem acima do limite.") if data.bytesize>MAX_IMAGE
      parsed=AvatarPhoto.dimensions(data);return parsed if parsed
      if data.start_with?('GIF87a','GIF89a')&&data.bytesize>=10
        return [:gif,*data.byteslice(6,4).unpack('vv')]
      end
      if data.start_with?('BM')&&data.bytesize>=26
        dib=data.byteslice(14,4).unpack1('V')
        return [:bmp,*data.byteslice(18,4).unpack('vv')] if dib==12
        return [:bmp,*data.byteslice(18,8).unpack('l<l<').map(&:abs)] if dib>=40
      end
      if data.start_with?('RIFF')&&data.byteslice(8,4)=='WEBP'&&data.bytesize>=30
        chunk=data.byteslice(12,4)
        case chunk
        when 'VP8X'
          w=data.byteslice(24,3).bytes.each_with_index.sum{|v,i|v<<(8*i)}+1;h=data.byteslice(27,3).bytes.each_with_index.sum{|v,i|v<<(8*i)}+1
          return [:webp,w,h]
        when WorkspaceNative::I18n.mark('VP8 ',"VP8 ")
          return [:webp,*data.byteslice(26,4).unpack('vv').map{|v|v&0x3fff}] if data.byteslice(23,3)=="\x9d\x01\x2a".b
        when 'VP8L'
          if data.getbyte(20)==0x2f
            bits=data.byteslice(21,4).unpack1('V');return [:webp,(bits&0x3fff)+1,((bits>>14)&0x3fff)+1]
          end
        end
      end
      nil
    end
    def verified_video_container?(path)
      sample=File.binread(path,64);return false unless sample
      (sample.bytesize>=12&&%w[ftyp moov mdat wide free].include?(sample.byteslice(4,4)))||
        (sample.start_with?('RIFF')&&sample.byteslice(8,4)==WorkspaceNative::I18n.mark('AVI ',"AVI "))||
        sample.start_with?(WorkspaceNative::I18n.mark("\x1a\x45\xdf\xa3","\\x1a\\x45\\xdf\\xa3").b,WorkspaceNative::I18n.mark("\x00\x00\x01\xba","\\x00\\x00\\x01\\xba").b,WorkspaceNative::I18n.mark("\x00\x00\x01\xb3","\\x00\\x00\\x01\\xb3").b,WorkspaceNative::I18n.mark("\x30\x26\xb2\x75\x8e\x66\xcf\x11","\\x30\\x26\\xb2\\x75\\x8e\\x66\\xcf\\x11").b)
    end
    def open_image_viewer(file)
      entry=media_entry(file,:image_file?,MAX_IMAGE);return unless entry
      space=@space;dir=Dir.mktmpdir('workspace-raster-');entries=rows('files').select{|f|image_file?(f)&&f['bytes'].to_i.between?(1,MAX_IMAGE)&&f['folderId'].to_s==entry['folderId'].to_s&&f['channelId'].to_s==entry['channelId'].to_s}.sort_by{|f|f['filename'].to_s.downcase}
      entries=[entry] unless entries.any?{|f|f['id']==entry['id']};index=entries.index{|f|f['id']==entry['id']}||0
      work=Queue.new;auth=Queue.new;worker=nil;auth_worker=nil;next_auth=Time.now+5;picture=nil;displayed=nil;bitmap=nil;drag=nil;zoom_steps=[0,25,50,75,100,150,200,300,400];zoom_idx=0;closed=false
      @modal_depth+=1
      dlg=Wx::Dialog.new(self,Wx::ID_ANY,WorkspaceNative::I18n.mark('Visualizador de imagens',"Visualizador de imagens"),size:[980,810],style:Wx::DEFAULT_DIALOG_STYLE|Wx::RESIZE_BORDER);dlg.set_background_colour(@bg);outer=Wx::BoxSizer.new(Wx::VERTICAL);dlg.set_sizer(outer)
      title=colored_label(dlg,entry['filename'].to_s,large:true);outer.add(title,0,Wx::EXPAND|Wx::ALL,12)
      controls=wrap_sizer;previous=following=zoom=download=nil
      status=small_label(dlg,WorkspaceNative::I18n.mark('Baixando imagem verificada…',"Baixando imagem verificada…"),@fg,points:9)
      sc=Wx::ScrolledWindow.new(dlg,Wx::ID_ANY,style:Wx::HSCROLL|Wx::VSCROLL|Wx::BORDER_SIMPLE);sc.set_background_colour(Wx::Colour.new('#111111'));sc.set_scroll_rate(12,12);canvas=Wx::BoxSizer.new(Wx::VERTICAL);sc.set_sizer(canvas)
      bind_pan=->(widget) do
        widget.evt_left_down do |e|
          if zoom_idx>0
            point=widget.client_to_screen(e.get_position);view=sc.get_view_start;vx,vy=view.respond_to?(:x) ? [view.x,view.y] : view;drag=[point.x,point.y,vx,vy]
          else;e.skip;end
        end
        widget.evt_motion do |e|
          if drag&&e.left_is_down
            point=widget.client_to_screen(e.get_position);sc.scroll([drag[2]+((drag[0]-point.x)/12.0).round,0].max,[drag[3]+((drag[1]-point.y)/12.0).round,0].max)
            if @debug_file&&@debug_image_viewer;v=sc.get_view_start;@debug_image_viewer['scroll']=v.respond_to?(:x) ? [v.x,v.y] : v;write_debug;end
          else;drag=nil;e.skip;end
        end
        widget.evt_left_up{|e|drag=nil;e.skip}
      end
      draw=-> do
        next unless picture&&native_window_alive?(sc)
        w,h=picture.get_width,picture.get_height
        ratio=zoom_idx==0 ? [[(sc.get_client_size.width-24).to_f/w,(sc.get_client_size.height-24).to_f/h].min,0.01].max : zoom_steps[zoom_idx]/100.0
        ratio=[ratio,4096.0/[w,h].max,Math.sqrt(14_000_000.0/(w*h))].min
        dw,dh=[(w*ratio).round,1].max,[(h*ratio).round,1].max
        next if displayed==[dw,dh]&&native_window_alive?(bitmap)
        old_view=sc.get_view_start;vx,vy=old_view.respond_to?(:x) ? [old_view.x,old_view.y] : old_view;displayed=[dw,dh]
        canvas.clear(true);preview=dw==w&&dh==h ? picture : picture.scale(dw,dh);bitmap=Wx::StaticBitmap.new(sc,Wx::ID_ANY,Wx::Bitmap.new(preview));canvas.add(bitmap,0,Wx::ALIGN_CENTER_HORIZONTAL|Wx::ALL,10);bind_pan.call(bitmap)
        sc.layout;sc.fit_inside;sc.scroll(zoom_idx==0 ? 0 : vx,zoom_idx==0 ? 0 : vy)
        status.set_label(WorkspaceNative::I18n.mark("#{index+1}/#{entries.length} · #{w}×#{h} px · #{(ratio*100).round}%","{0}/{1} · {2}×{3} px · {4}%"))
        @debug_image_viewer={'index'=>index,'total'=>entries.length,'width'=>w,'height'=>h,'shownWidth'=>dw,'shownHeight'=>dh,'zoom'=>zoom_steps[zoom_idx],'filename'=>entry['filename'],'viewport'=>[sc.get_client_size.width,sc.get_client_size.height],'scroll'=>[0,0]} if @debug_file
        write_debug if @debug_file
      end
      bind_pan.call(sc)
      sc.evt_size{|e|e.skip;call_after{draw.call if zoom_idx==0&&native_window_alive?(sc)}}
      load_image=->(target) do
        next if worker&.alive?||closed||target<0||target>=entries.length
        index=target;entry=entries[index];picture=nil;displayed=nil;zoom_idx=0;zoom.set_selection(0)
        canvas.clear(true);sc.layout;sc.fit_inside;sc.scroll(0,0)
        title.set_label(entry['filename'].to_s);status.set_label(WorkspaceNative::I18n.mark('Baixando imagem verificada…',"Baixando imagem verificada…"));[previous,following,zoom,download].each{|b|b.enable(false)}
        captured=entry;target_path=File.join(dir,'image-raster')
        worker=Thread.new do
          begin
            File.delete(target_path) if File.file?(target_path)
            @api.download(space,captured,target_path)
            type,w,h=native_image_dimensions(target_path)
            raise WorkspaceNative::I18n.mark('Formato de imagem não suportado ou dimensões acima do limite (24 MP).',"Formato de imagem não suportado ou dimensões acima do limite (24 MP).") unless type&&w.between?(1,12000)&&h.between?(1,12000)&&w*h<=24_000_000
            work<<[:ok,target_path,type,w,h]
          rescue StandardError=>e;work<<[:error,e];end
        end
      end
      previous=button(dlg,WorkspaceNative::I18n.mark('‹ Anterior',"‹ Anterior"),enabled:false){load_image.call(index-1)};controls.add(previous,0,Wx::RIGHT|Wx::BOTTOM,6)
      following=button(dlg,WorkspaceNative::I18n.mark('Próxima ›',"Próxima ›"),enabled:false){load_image.call(index+1)};controls.add(following,0,Wx::RIGHT|Wx::BOTTOM,6)
      zoom=choice_control(dlg,Wx::ID_ANY,choices:[WorkspaceNative::I18n.mark('Ajustar à janela',"Ajustar à janela")]+zoom_steps.drop(1).map{|z|"#{z}%"});zoom.set_selection(0);zoom.set_min_size([155,34]);zoom.enable(false);controls.add(zoom,0,Wx::RIGHT|Wx::BOTTOM,6)
      zoom.evt_choice(zoom.get_id){zoom_idx=zoom.get_selection;draw.call}
      zoom.set_tool_tip(WorkspaceNative::I18n.mark('Ctrl + / Ctrl - · Ctrl 0 ajusta à janela',"Ctrl + / Ctrl - · Ctrl 0 ajusta à janela"))
      dlg.evt_char_hook do |event|
        command=ViewerZoom.command(event)
        if command&&picture&&zoom.is_enabled
          if command==:reset
            zoom_idx=0
          else
            current=zoom_idx==0 ? displayed[0].to_f/picture.get_width*100 : zoom_steps[zoom_idx]
            target=ViewerZoom.adjacent(zoom_steps.drop(1),current,command)
            zoom_idx=zoom_steps.index(target) if target
          end
          zoom.set_selection(zoom_idx);draw.call
        else;event.skip;end
      end
      download=button(dlg,WorkspaceNative::I18n.mark('↓ Baixar original',"↓ Baixar original"),enabled:false){save_file(entry)};controls.add(download,0,Wx::RIGHT|Wx::BOTTOM,6)
      controls.add(viewer_expand_button(dlg),0,Wx::RIGHT|Wx::BOTTOM,6);controls.add(button(dlg,WorkspaceNative::I18n.mark('Fechar',"Fechar")){dlg.end_modal(Wx::ID_CANCEL)},0,Wx::BOTTOM,6);outer.add(controls,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,12);outer.add(status,0,Wx::EXPAND|Wx::ALL,12);outer.add(sc,1,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,12)
      @debug_image_controls={'zoom'=>zoom,'viewport'=>sc} if @debug_file
      timer=Wx::Timer.new(dlg);dlg.evt_timer(timer.get_id) do
        Thread.pass
        if @session_revoked||@space!=space;dlg.end_modal(Wx::ID_CANCEL);next;end
        if Time.now>=next_auth&&!auth_worker&.alive?
          next_auth=Time.now+5;captured=entry
          auth_worker=Thread.new{auth<<[captured['id'],media_still_authorized?(space,captured)]}
        end
        begin
          id,ok=auth.pop(true);if id==entry['id']&&!ok;dlg.end_modal(Wx::ID_CANCEL);next;end
        rescue ThreadError;end
        begin;kind,*res=work.pop(true);rescue ThreadError;next;end
        if kind==:ok
          path,type,w,h=res
          bmp_type={png:Wx::BITMAP_TYPE_PNG,jpeg:Wx::BITMAP_TYPE_JPEG,gif:Wx::BITMAP_TYPE_GIF,bmp:Wx::BITMAP_TYPE_BMP}[type]
          picture=bmp_type ? Wx::Image.new(path,bmp_type) : Wx::Image.new(path)
          if picture.is_ok&&picture.get_width==w&&picture.get_height==h
            draw.call;zoom.enable(true)
          else
            picture=nil;status.set_label(WorkspaceNative::I18n.mark('Não foi possível decodificar esta imagem.',"Não foi possível decodificar esta imagem."))
          end
        else
          e=res.first
          if e.is_a?(WorkspaceApi::Error)&&[401,403].include?(e.status);dlg.end_modal(Wx::ID_CANCEL);next;end
          status.set_label(e.message.to_s[0,180])
        end
        previous.enable(index>0);following.enable(index<entries.length-1);download.enable(true);dlg.layout;write_debug if @debug_file
      end
      timer.start(100);load_image.call(index);dlg.center_on_parent;show_workspace_modal(dlg)
    ensure
      closed=true;timer&.stop
      @debug_image_viewer=nil if @debug_file;@debug_image_controls=nil if @debug_file
      if dlg;dlg.destroy if native_window_alive?(dlg);@modal_depth=[@modal_depth-1,0].max;end
      media_cleanup(dir,worker)
    end
    def media_clock(milliseconds)
      seconds=[milliseconds.to_i/1000,0].max
      format('%02d:%02d:%02d',seconds/3600,seconds/60%60,seconds%60)
    end
    def open_video_player(file)
      entry=media_entry(file,:video_file?,MAX_VIDEO);return unless entry
      unless defined?(Wx::MediaCtrl)
        Wx.message_box(WorkspaceNative::I18n.mark('Leitor multimídia indisponível no sistema. Baixe o vídeo original.',"Leitor multimídia indisponível no sistema. Baixe o vídeo original."),@brand,Wx::OK|Wx::ICON_INFORMATION,self);return
      end
      space=@space;dir=Dir.mktmpdir('workspace-video-');work=Queue.new;auth=Queue.new;auth_worker=nil;next_auth=Time.now+5;ready=false;load_deadline=nil;media=nil;worker=nil;notice=nil
      @modal_depth+=1
      dlg=Wx::Dialog.new(self,Wx::ID_ANY,WorkspaceNative::I18n.mark('Player de vídeo',"Player de vídeo"),size:[950,690],style:Wx::DEFAULT_DIALOG_STYLE|Wx::RESIZE_BORDER);dlg.set_background_colour(@bg);outer=Wx::BoxSizer.new(Wx::VERTICAL);dlg.set_sizer(outer)
      outer.add(colored_label(dlg,entry['filename'].to_s,large:true),0,Wx::EXPAND|Wx::ALL,12)
      viewport=Wx::ScrolledWindow.new(dlg,Wx::ID_ANY,style:Wx::HSCROLL|Wx::VSCROLL|Wx::BORDER_SIMPLE)
      viewport.set_background_colour(Wx::Colour.new('#000000'));viewport.set_min_size([240,160]);viewport.set_scroll_rate(12,12)
      outer.add(viewport,1,Wx::EXPAND|Wx::ALL,12)
      media=Wx::MediaCtrl.new;created=media.create(viewport,Wx::ID_ANY,'',Wx::DEFAULT_POSITION,[320,180],Wx::MC_NO_AUTORESIZE)
      unless created
        Wx.message_box(WorkspaceNative::I18n.mark('Codec ou leitor multimídia indisponível. Baixe o original.',"Codec ou leitor multimídia indisponível. Baixe o original."),@brand,Wx::OK|Wx::ICON_INFORMATION,self);return
      end
      media.set_background_colour(Wx::Colour.new('#000000'))
      # 100% is fit-to-window, not native-pixel size; zooming from there
      # always enlarges even for low-resolution source videos.
      video_zooms=[50,75,100,125,150,200,300,400];video_zoom=100;source_size=[16,9];video_size=nil;drag=nil;zoom=nil
      resize_video=-> do
        next unless native_window_alive?(viewport)&&native_window_alive?(media)
        v=viewport.get_client_size;vw,vh=[v.width,1].max,[v.height,1].max
        sw,sh=source_size;fit=[vw.to_f/sw,vh.to_f/sh].min;ratio=fit*video_zoom/100.0
        dw,dh=[(sw*ratio).floor,1].max,[(sh*ratio).floor,1].max
        # Account for native scrollbars without recursively growing the client.
        old=viewport.get_view_start;ox,oy=old.respond_to?(:x) ? [old.x,old.y] : old
        virtual_w,virtual_h=[dw,vw].max,[dh,vh].max
        target=[dw,dh,virtual_w,virtual_h]
        next if video_size==target
        video_size=target
        viewport.set_virtual_size([virtual_w,virtual_h]);viewport.scroll(video_zoom<=100 ? 0 : ox,video_zoom<=100 ? 0 : oy)
        p=viewport.get_view_start;px,py=p.respond_to?(:x) ? [p.x,p.y] : p
        media.set_size([dw,dh]);media.move([(virtual_w-dw)/2-px*12,(virtual_h-dh)/2-py*12])
      end
      bind_video_pan=->(widget) do
        widget.evt_left_down do |e|
          if ready&&video_zoom>100
            p=widget.client_to_screen(e.get_position);v=viewport.get_view_start;vx,vy=v.respond_to?(:x) ? [v.x,v.y] : v;drag=[p.x,p.y,vx,vy]
            widget.capture_mouse unless widget.has_capture?
          else;e.skip;end
        end
        widget.evt_motion do |e|
          if drag&&e.left_is_down
            p=widget.client_to_screen(e.get_position);viewport.scroll([drag[2]+((drag[0]-p.x)/12.0).round,0].max,[drag[3]+((drag[1]-p.y)/12.0).round,0].max)
          else;drag=nil;e.skip;end
        end
        widget.evt_left_up{|e|drag=nil;widget.release_mouse if widget.has_capture?;e.skip}
        widget.evt_mouse_capture_lost{|e|drag=nil;e.skip} if widget.respond_to?(:evt_mouse_capture_lost)
      end
      bind_video_pan.call(viewport);bind_video_pan.call(media)
      viewport.evt_size{|e|e.skip;call_after{resize_video.call if native_window_alive?(viewport)}}

      status=small_label(dlg,WorkspaceNative::I18n.mark('Baixando vídeo verificado…',"Baixando vídeo verificado…"),@fg,points:9);outer.add(status,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,12)
      slider=Wx::Slider.new(dlg,Wx::ID_ANY,0,0,1000);slider.enable(false);outer.add(slider,0,Wx::EXPAND|Wx::ALL,12)
      controls=wrap_sizer
      play=button(dlg,WorkspaceNative::I18n.mark('▶ Reproduzir',"▶ Reproduzir"),enabled:false){notice=media.play ? nil : WorkspaceNative::I18n.mark('O codec não conseguiu iniciar a reprodução.',"O codec não conseguiu iniciar a reprodução.")};controls.add(play,0,Wx::RIGHT|Wx::BOTTOM,6)
      pause=button(dlg,WorkspaceNative::I18n.mark('Pausar',"Pausar"),enabled:false){notice=media.pause ? nil : WorkspaceNative::I18n.mark('Não foi possível pausar o vídeo.',"Não foi possível pausar o vídeo.")};controls.add(pause,0,Wx::RIGHT|Wx::BOTTOM,6)
      stop=button(dlg,WorkspaceNative::I18n.mark('Parar',"Parar"),enabled:false){notice=media.stop ? nil : WorkspaceNative::I18n.mark('Não foi possível parar o vídeo.',"Não foi possível parar o vídeo.")};controls.add(stop,0,Wx::RIGHT|Wx::BOTTOM,6)
      zoom=choice_control(dlg,Wx::ID_ANY,choices:video_zooms.map{|z|z==100 ? WorkspaceNative::I18n.mark('Ajustar à janela',"Ajustar à janela") : WorkspaceNative::I18n.mark("#{z}% da janela","{0}% da janela")});zoom.set_selection(video_zooms.index(100));zoom.enable(false);zoom.set_min_size([146,34]);zoom.set_tool_tip(WorkspaceNative::I18n.mark('Ctrl + / Ctrl - · Ctrl 0 ajusta à janela',"Ctrl + / Ctrl - · Ctrl 0 ajusta à janela"));controls.add(zoom,0,Wx::RIGHT|Wx::BOTTOM,6)
      zoom.evt_choice(zoom.get_id){video_zoom=video_zooms[zoom.get_selection];resize_video.call}
      dlg.evt_char_hook do |event|
        command=ViewerZoom.command(event)
        if command&&ready
          target=command==:reset ? 100 : ViewerZoom.adjacent(video_zooms,video_zoom,command)
          if target;video_zoom=target;zoom.set_selection(video_zooms.index(target));resize_video.call;end
        else;event.skip;end
      end
      controls.add(small_label(dlg,WorkspaceNative::I18n.mark('Volume',"Volume")),0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,6)
      volume=Wx::Slider.new(dlg,Wx::ID_ANY,70,0,100);volume.set_min_size([110,30]);volume.enable(false);controls.add(volume,0,Wx::RIGHT|Wx::BOTTOM,6)
      controls.add(button(dlg,WorkspaceNative::I18n.mark('↓ Baixar original',"↓ Baixar original")){save_file(entry)},0,Wx::RIGHT|Wx::BOTTOM,6);controls.add(viewer_expand_button(dlg),0,Wx::RIGHT|Wx::BOTTOM,6);controls.add(button(dlg,WorkspaceNative::I18n.mark('Fechar',"Fechar")){dlg.end_modal(Wx::ID_CANCEL)},0,Wx::BOTTOM,6);outer.add(controls,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,12)
      slider.evt_slider(slider.get_id){notice=media.seek((media.length*slider.get_value/1000.0).round)>=0 ? nil : WorkspaceNative::I18n.mark('O formato não permite buscar posições.',"O formato não permite buscar posições.") if ready&&media.length>0}
      volume.evt_slider(volume.get_id){notice=media.set_volume(volume.get_value/100.0) ? nil : WorkspaceNative::I18n.mark('O codec não permite controlar o volume.',"O codec não permite controlar o volume.") if ready}
      dlg.evt_media_loaded(media.get_id) do
        ready=true;load_deadline=nil
        original=media.get_best_size;source_size=[original.width,original.height] if original.width>0&&original.height>0
        media.set_volume(volume.get_value/100.0);[slider,play,pause,stop,volume,zoom].each{|b|b.enable(true)}
        status.set_label(WorkspaceNative::I18n.mark('Pronto. Pressione Reproduzir.',"Pronto. Pressione Reproduzir."));dlg.layout;resize_video.call
      end
      @debug_video_controls={'seek'=>slider,'volume'=>volume,'media'=>media,'zoom'=>zoom,'viewport'=>viewport} if @debug_file
      timer=Wx::Timer.new(dlg);dlg.evt_timer(timer.get_id) do
        Thread.pass
        if @session_revoked||@space!=space;media.stop;dlg.end_modal(Wx::ID_CANCEL);next;end
        if Time.now>=next_auth&&!auth_worker&.alive?
          next_auth=Time.now+5;auth_worker=Thread.new{auth<<media_still_authorized?(space,entry)}
        end
        begin
          unless auth.pop(true);media.stop;dlg.end_modal(Wx::ID_CANCEL);next;end
        rescue ThreadError;end
        begin
          kind,result=work.pop(true)
          if kind==:ok
            status.set_label(WorkspaceNative::I18n.mark('Abrindo vídeo local…',"Abrindo vídeo local…"));load_deadline=Time.now+20
            unless media.load(result);load_deadline=nil;status.set_label(WorkspaceNative::I18n.mark('Formato ou codec indisponível. Baixe o original.',"Formato ou codec indisponível. Baixe o original."));end
          else
            if result.is_a?(WorkspaceApi::Error)&&[401,403].include?(result.status);dlg.end_modal(Wx::ID_CANCEL);next;end
            status.set_label(result.message.to_s[0,180])
          end
        rescue ThreadError;end
        if load_deadline&&Time.now>load_deadline
          load_deadline=nil;status.set_label(WorkspaceNative::I18n.mark('O leitor nativo não conseguiu abrir este codec. Baixe o original.',"O leitor nativo não conseguiu abrir este codec. Baixe o original."))
        end
        if ready
          length=[media.length,0].max;position=[media.tell,0].max
          slider.set_value((position*1000.0/length).round.clamp(0,1000)) if length>0&&!slider.has_capture
          state=media.get_state;status.set_label(notice||"#{media_clock(position)} / #{media_clock(length)}")
          @debug_video_player={'ready'=>true,'duration'=>length,'position'=>position,'state'=>state.to_s,'volume'=>media.get_volume,'filename'=>entry['filename'],'zoom'=>video_zoom,'sourceSize'=>source_size,'shownSize'=>video_size&&video_size.first(2),'viewport'=>[viewport.get_client_size.width,viewport.get_client_size.height],'scroll'=>begin;v=viewport.get_view_start;v.respond_to?(:x) ? [v.x,v.y] : v;end} if @debug_file
          write_debug if @debug_file
        end
      end
      suffix=File.extname(entry['filename'].to_s).downcase;suffix='.mp4' unless VIDEO_EXT.include?(suffix);local=File.join(dir,WorkspaceNative::I18n.mark("video#{suffix}","video{0}"))
      worker=Thread.new do
        begin
          @api.download(space,entry,local);raise WorkspaceNative::I18n.mark('Contêiner de vídeo não reconhecido.',"Contêiner de vídeo não reconhecido.") unless verified_video_container?(local)
          work<<[:ok,local]
        rescue StandardError=>e;work<<[:error,e];end
      end
      timer.start(150);dlg.center_on_parent;show_workspace_modal(dlg)
    ensure
      timer&.stop
      [media,viewport].each{|w|w.release_mouse if native_window_alive?(w)&&w.has_capture?}
      media.stop if created&&native_window_alive?(media)
      @debug_video_player=nil if @debug_file;@debug_video_controls=nil if @debug_file
      if dlg;dlg.destroy if native_window_alive?(dlg);@modal_depth=[@modal_depth-1,0].max;end
      media_cleanup(dir,worker)
    end
  end
end
