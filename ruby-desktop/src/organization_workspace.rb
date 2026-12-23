# frozen_string_literal: true
require_relative 'native_i18n'
require_relative 'pdf_reader_native'
require_relative 'media_viewer_native'
module WorkspaceNative
  module OrganizationWorkspace
    include NativePdfReader
    include NativeVisualMedia
    def timeline(p,s)
      @timeline_scale||=31;compact=@layout_model.leaves.size>1;label_width=compact ? 160 : 200;grid_start=200
      toolbar(p,s,[[WorkspaceNative::I18n.mark('+ Tarefa',"+ Tarefa"),@write,-> {edit_task}]])
      scale=choice_control(p,Wx::ID_ANY,choices:%w[Compacto Normal Detalhado]);scale.set_selection([21,31,54].index(@timeline_scale)||1);@debug_timeline_scale=scale if @debug_file;scale.evt_choice(scale.get_id){|_|@timeline_scale=[21,31,54][scale.get_selection];@tool_refreshers['timeline'].call};margin=@layout_model.leaves.size==1 ? 26 : (@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 17 : 16);scale.set_min_size([126,@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 44 : 42]);if @brand==WorkspaceNative::I18n.mark('Orbis',"Orbis");scale.set_background_colour(orbis_tone('#1e292f'));scale.instance_variable_set(:@corner_radius,8);end;s.add_spacer(@layout_model.leaves.size==1 ? 12 : 4);s.add(small_label(p,WorkspaceNative::I18n.mark('Escala',"Escala"),points:@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 10 : 9),0,Wx::LEFT,margin);s.add_spacer(6);s.add(scale,0,Wx::LEFT,margin);s.add_spacer(@layout_model.leaves.size==1 ? 21 : 9)
      all=rows('tasks');dated=all.select{|t|[t['startDate'],t['dueDate']].any?{|d|d.to_s.match?(/\A\d{4}-\d{2}-\d{2}\z/)}}
      begin_date=->(t){Date.parse(t['startDate'].to_s.empty? ? t['dueDate'] : t['startDate']) rescue Date.today}
      end_date=->(t){Date.parse(t['dueDate'].to_s.empty? ? t['startDate'] : t['dueDate']) rescue begin_date.call(t)}
      earliest=([Date.today]+dated.map(&begin_date)).min;latest=([Date.today]+dated.map(&end_date)).max;days=[[(latest-earliest).to_i+1,14].max,366].min
      if dated.empty?
        s.add(small_label(p,WorkspaceNative::I18n.mark('Sem datas programadas.',"Sem datas programadas.")),0,Wx::ALL,margin);s.add(small_label(p,WorkspaceNative::I18n.mark('Defina início e prazo nas tarefas para visualizar o cronograma.',"Defina início e prazo nas tarefas para visualizar o cronograma.")),0,Wx::LEFT|Wx::RIGHT,margin)
        s.add(button(p,WorkspaceNative::I18n.mark('Criar tarefa',"Criar tarefa"),enabled:@write){edit_task},0,Wx::ALL,margin)
        unless all.empty?;s.add(small_label(p,WorkspaceNative::I18n.mark('Sem data',"Sem data")),0,Wx::ALL,8);sc,v=scroll_rows(p,s);queue_task_rows(sc,v,all){write_debug if @debug_file&&native_window_alive?(sc)};sc.fit_inside;end
        return
      end
      panel=Wx::ScrolledWindow.new(p,Wx::ID_ANY,style:Wx::HSCROLL|Wx::VSCROLL|Wx::BORDER_NONE);panel.set_background_colour(@bg);panel.set_scroll_rate(10,10);@debug_timeline_panel=panel if @debug_file;width=grid_start+days*@timeline_scale;panel.set_virtual_size([width,[46+dated.size*46,120].max]);panel.set_min_size([-1,[46+dated.size*46+2,350].min])
      grid_ink=@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? orbis_tone('#34434a') : Wx::Colour.new('#222222')
      cell_ink=@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? orbis_tone('#b6c4c9') : Wx::Colour.new(WorkspaceNative::I18n.mark('#aaaaaa',"#aaaaaa"))
      label_fill=@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? orbis_tone('#20282f') : Wx::Colour.new('#080808')
      label_font=Wx::Font.new(@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 11 : 10,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face)
      label_font.set_fractional_point_size(@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 11.25*(@orbis_font_size||10)/10.0 : 10.5) if label_font.respond_to?(:set_fractional_point_size)
      cell_font=Wx::Font.new(8,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face)
      cell_font.set_fractional_point_size(7.5*(@api.orbis? ? (@orbis_font_size||10)/10.0 : 1)) if cell_font.respond_to?(:set_fractional_point_size)
      bars=dated.map do |t|
        a=[(begin_date.call(t)-earliest).to_i,0].max;b=[(end_date.call(t)-earliest).to_i,days-1].min
        a<days&&b>=a ? [grid_start+a*@timeline_scale+4,(b-a+1)*@timeline_scale-8] : nil
      end
      if @debug_file;@debug_timeline_bars=dated.each_with_index.filter_map{|t,i|bars[i] ? {'title'=>t['title'],'rect'=>[bars[i][0],46+i*46+10,bars[i][1],25]} : nil};@debug_timeline_range=[earliest.to_s,days,grid_start,label_width];end
      panel.evt_paint do
        panel.paint do |dc|
          panel.prepare_dc(dc);dc.set_background(Wx::Brush.new(@bg));dc.clear;dc.set_font(get_font);dc.set_pen(Wx::Pen.new(@line));dc.set_text_foreground(@fg)
          height=46+dated.size*46
          (0..days).each do |i|
            x=grid_start+i*@timeline_scale;dc.set_pen(Wx::Pen.new(grid_ink));dc.draw_line(x,0,x,height) if i>0;next if i==days
            d=earliest+i;dc.set_font(cell_font);dc.set_text_foreground(cell_ink);label="#{d.day}/#{d.month}";tw,th=dc.get_text_extent(label);dc.draw_text(label,x+(@timeline_scale-tw)/2,(46-th)/2)
          end
          dc.set_pen(Wx::Pen.new(@line));dc.set_font(label_font);dc.draw_line(0,46,width,46);dc.draw_line(0,0,width,0)
          dated.each_with_index do |t,i|
            y=46+i*46;dc.set_pen(Wx::Pen.new(@line));dc.draw_line(0,y+46,width,y+46);dc.set_text_foreground(@fg)
            next unless bars[i]
            x=bars[i][0]-4;w=bars[i][1]
            fill=t['status']=='done' ? (@api.orbis? ? orbis_tone('#475a61') : Wx::Colour.new('#373737')) : (@api.orbis? ? (@accent_base||@accent) : Wx::Colour.new(WorkspaceNative::I18n.mark('#dadada',"#dadada")));dc.set_brush(Wx::Brush.new(fill));dc.set_pen(Wx::TRANSPARENT_PEN);dc.draw_rounded_rectangle(x+4,y+10,[w,1].max,25,2);dc.set_text_foreground(t['status']=='done' ? cell_ink : (@api.orbis? ? (@accent_ink||@bg) : Wx::Colour.new('#111111')))
            dc.set_font(cell_font);dc.set_clipping_region(x+5,y+10,[w-2,1].max,25);text=t['title'].to_s;label=text.dup;label=label[0...-1] while label.length>1&&dc.get_text_extent(label)[0]>[w-15,1].max;label+='…' if label!=text&&w>24;tw,th=dc.get_text_extent(label);dc.draw_text(label,x+12,y+(46-th)/2);dc.set_font(label_font);dc.destroy_clipping_region
          end
          origin=panel.get_view_start;ox=(origin.respond_to?(:x) ? origin.x : origin[0])*10
          dc.set_pen(Wx::TRANSPARENT_PEN);dc.set_brush(Wx::Brush.new(label_fill));dc.draw_rectangle(ox,0,label_width,height)
          dc.set_pen(Wx::Pen.new(@line));dc.draw_line(ox+label_width-1,0,ox+label_width-1,height);dc.draw_line(ox,46,ox+label_width,46)
          dc.set_text_foreground(@fg);dc.set_font(label_font);_,th=dc.get_text_extent(WorkspaceNative::I18n.mark('Tarefa / dia',"Tarefa / dia"));dc.draw_text(WorkspaceNative::I18n.mark('Tarefa / dia',"Tarefa / dia"),ox+12,(46-th)/2)
          dated.each_with_index do |t,i|
            y=46+i*46;dc.draw_line(ox,y+46,ox+label_width,y+46);dc.set_clipping_region(ox+8,y,label_width-10,46);_,th=dc.get_text_extent(t['title'].to_s);dc.draw_text(t['title'].to_s,ox+12,y+(46-th)/2);dc.destroy_clipping_region
          end
          dc.set_pen(Wx::Pen.new(@line));dc.set_brush(Wx::TRANSPARENT_BRUSH);dc.draw_rectangle(ox,0,[panel.get_client_size.width, width-ox].min,height)
          call_after{write_debug if native_window_alive?(panel)} if @debug_file
        end
      end
      drag=nil
      panel.evt_left_down do |e|
        drag={x:e.x,y:e.y,start:panel.get_view_start,moved:false}
        @canvas_drag=true;panel.capture_mouse unless panel.has_capture?
      end
      panel.evt_motion do |e|
        if drag&&e.left_is_down
          delta=e.x-drag[:x];drag[:moved]||=delta.abs>5
          if drag[:moved]
            origin=drag[:start];ox=origin.respond_to?(:x) ? origin.x : origin[0];oy=origin.respond_to?(:y) ? origin.y : origin[1]
            panel.scroll([ox-delta/10,0].max,oy)
          end
        end
        e.skip
      end
      panel.evt_left_up do |e|
        start=drag;drag=nil;@canvas_drag=false;panel.release_mouse if panel.has_capture?
        if start&&!start[:moved]
          xy=panel.calc_unscrolled_position(e.x,e.y);xv=xy.respond_to?(:x) ? xy.x : xy[0];y=xy.respond_to?(:y) ? xy.y : xy[1];idx=(y-46)/46
          if idx>=0&&dated[idx]
            region=bars[idx];in_bar=region&&xv.between?(region[0],region[0]+region[1])&&y.between?(46+idx*46+10,46+idx*46+35)
            (@write ? edit_task(dated[idx]) : task_readonly(dated[idx])) if e.x<label_width||in_bar
          end
        end
      end
      panel.evt_mouse_capture_lost{|_|drag=nil;@canvas_drag=false} if panel.respond_to?(:evt_mouse_capture_lost)
      panel.evt_right_down{|e|xy=panel.calc_unscrolled_position(e.x,e.y);y=xy.respond_to?(:y) ? xy.y : xy[1];idx=(y-46)/46;show_context(panel,task_commands(dated[idx])) if idx>=0&&dated[idx]}
      margin=@layout_model.leaves.size==1 ? 26 : (@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 17 : 16)
      s.add(panel,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,margin);s.add(small_label(p,days==366 ? WorkspaceNative::I18n.mark('Janela de até 366 dias; altere as datas para visualizar períodos posteriores.',"Janela de até 366 dias; altere as datas para visualizar períodos posteriores.") : WorkspaceNative::I18n.mark('Arraste horizontalmente para navegar pelo período.',"Arraste horizontalmente para navegar pelo período.")),0,Wx::LEFT|Wx::BOTTOM,margin)
      undated=all-dated
      unless undated.empty?
        s.add(small_label(p,WorkspaceNative::I18n.mark('Sem data',"Sem data")),0,Wx::ALL,8);sc,v=scroll_rows(p,s);queue_task_rows(sc,v,undated){write_debug if @debug_file&&native_window_alive?(sc)};sc.fit_inside
      end
    end
    def fmt_bytes(n)
      return '—' if n.nil?
      n=n.to_f;u=%w[B KiB MiB GiB TiB];i=0
      while n>=1024&&i<4;n/=1024;i+=1;end
      "#{format(i.zero?||n>=100 ? '%.0f' : '%.1f',n).tr('.',',')} #{u[i]}"
    end
    def format_pt_date(value)
      date=(value.to_s.length==10 ? Date.iso8601(value.to_s) : Time.parse(value.to_s).getlocal.to_date) rescue nil
      return '—' unless date
      if @api.orbis?&&I18n.locale!='pt'
        months={'en'=>%w[Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec],'fr'=>%w[janv. févr. mars avr. mai juin juil. août sept. oct. nov. déc.],'es'=>%w[ene. feb. mar. abr. may. jun. jul. ago. sept. oct. nov. dic.]}
        month=months.fetch(I18n.locale)[date.month-1];return I18n.locale=='en' ? "#{month} #{date.day}, #{date.year}" : "#{date.day} #{month} #{date.year}"
      end
      "#{format('%02d',date.day)} de #{%w[jan. fev. mar. abr. mai. jun. jul. ago. set. out. nov. dez.][date.month-1]} de #{date.year}"
    end
    def file_view_mode
      return @file_view_mode if %w[list grid].include?(@file_view_mode)
      mode=JSON.parse(File.read(File.join(File.dirname(@pref_file),'files-view.json')))['mode'] rescue nil
      @file_view_mode=%w[list grid].include?(mode) ? mode : 'list'
    end
    def set_file_view_mode(mode)
      return unless %w[list grid].include?(mode)
      @file_view_mode=mode;@file_grid_page=0
      if @pref_file
        path=File.join(File.dirname(@pref_file),'files-view.json');temp=path+'.'+uid+'.tmp'
        begin
          FileUtils.mkdir_p(File.dirname(path));File.write(temp,JSON.generate({'mode'=>mode}));File.rename(temp,path)
        rescue SystemCallError
        ensure
          File.delete(temp) if File.file?(temp)
        end
      end
      @tool_refreshers['files'].call
    end
    def file_type_icon(file)
      mime=file['mime'].to_s.downcase;ext=File.extname(file['filename'].to_s).delete_prefix('.').upcase
      return 'IMG' if mime.start_with?('image/')||%w[PNG JPG JPEG GIF WEBP BMP SVG TIFF HEIC].include?(ext)
      return 'PDF' if mime=='application/pdf'||ext=='PDF'
      return WorkspaceNative::I18n.mark('VÍDEO',"VÍDEO") if mime.start_with?('video/')||%w[MP4 MOV WEBM MKV AVI].include?(ext)
      return WorkspaceNative::I18n.mark('ÁUDIO',"ÁUDIO") if mime.start_with?('audio/')||%w[MP3 WAV OGG M4A FLAC].include?(ext)
      return 'ZIP' if %w[ZIP RAR 7Z TAR GZ].include?(ext)
      return 'XLS' if %w[XLS XLSX CSV ODS].include?(ext)
      return 'DOC' if mime.start_with?('text/')||%w[DOC DOCX TXT RTF ODT MD].include?(ext)
      return 'PPT' if %w[PPT PPTX ODP].include?(ext)
      return 'PSD' if %w[PSD PSB AI SVG EPS].include?(ext)
      ext.empty? ? 'ARQ' : ext[0,6]
    end
    def file_uploader_name(file)
      name=file['uploadedByName']
      name.is_a?(String)&&!name.strip.empty? ? name.strip : WorkspaceNative::I18n.mark('Envio não identificado',"Envio não identificado")
    end
    def file_uploader_label(file)
      name=file_uploader_name(file)
      name==WorkspaceNative::I18n.mark('Envio não identificado',"Envio não identificado") ? name : WorkspaceNative::I18n.mark("Enviado por #{name}","Enviado por {0}")
    end
    def file_details(file)
      return unless @api.orbis?
      name=file_uploader_name(file);avatar=file['uploadedByAvatar']
      d=Wx::Dialog.new(self,Wx::ID_ANY,WorkspaceNative::I18n.mark('Detalhes do arquivo',"Detalhes do arquivo"),size:[450,300],style:Wx::DEFAULT_DIALOG_STYLE|Wx::RESIZE_BORDER);d.set_background_colour(@bg)
      v=Wx::BoxSizer.new(Wx::VERTICAL);d.set_sizer(v)
      title=colored_label(d,file['filename'].to_s,large:true);title.wrap(400);v.add(title,0,Wx::EXPAND|Wx::ALL,14)
      line=Wx::BoxSizer.new(Wx::HORIZONTAL)
      if name!=WorkspaceNative::I18n.mark('Envio não identificado',"Envio não identificado")&&((avatar.is_a?(String)&&!avatar.empty?)||AvatarPhoto.valid_encoded?(file['uploadedByAvatarImage']))
        line.add(native_avatar(d,{'name'=>name,'avatar'=>avatar,'avatarImage'=>file['uploadedByAvatarImage']},30),0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,7)
      end
      l=small_label(d,file_uploader_label(file),@fg,points:10);l.wrap(360);line.add(l,1,Wx::ALIGN_CENTER_VERTICAL);v.add(line,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,14)
      v.add(small_label(d,WorkspaceNative::I18n.mark("Data de envio: #{format_pt_date(file['createdAt'])}","Data de envio: {0}")),0,Wx::ALL,14)
      v.add(small_label(d,WorkspaceNative::I18n.mark("Tamanho: #{fmt_bytes(file['bytes'])} · #{file_type_icon(file)}","Tamanho: {0} · {1}")),0,Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,14)
      v.add_stretch_spacer;v.add(button(d,WorkspaceNative::I18n.mark('Fechar',"Fechar")){d.end_modal(Wx::ID_CANCEL)},0,Wx::ALIGN_RIGHT|Wx::ALL,14)
      d.center_on_parent;d.show_modal
    ensure;d&.destroy
    end
    def file_grid_tile(sc,grid,entry,kind,width,folder_bytes,commands)
      id=entry['id'];sp=@space
      card=bordered_card(sc);card.set_min_size([width,184]);cs=Wx::BoxSizer.new(Wx::VERTICAL);card.set_sizer(cs)
      media=Wx::Panel.new(card);media.set_background_colour(@brand==WorkspaceNative::I18n.mark('Mirandesk',"Mirandesk") ? Wx::Colour.new('#161616') : orbis_tone('#28373e'));media.set_min_size([-1,100])
      image=kind==:file&&!@trash ? @images.lookup(sp,entry,thumbnail_size:160){schedule_image_refresh('files',sp)} : nil
      icon=kind==:folder ? 'PASTA' : file_type_icon(entry)
      media.evt_paint do
        media.paint do |dc|
          cw,ch=media.get_client_size.width,media.get_client_size.height
          dc.set_background(Wx::Brush.new(media.get_background_colour));dc.clear
          if image
            iw,ih=image.get_width,image.get_height;scale=[(cw-8).to_f/iw,(ch-8).to_f/ih,1.0].min
            tw,th=[(iw*scale).round,1].max,[(ih*scale).round,1].max
            bitmap=Wx::Bitmap.new(image.scale(tw,th));dc.draw_bitmap(bitmap,(cw-tw)/2,(ch-th)/2,true)
          else
            dc.set_pen(Wx::Pen.new(@line));dc.set_brush(Wx::TRANSPARENT_BRUSH)
            if kind==:folder
              dc.draw_rounded_rectangle(cw/2-35,ch/2-22,70,48,4);dc.draw_rounded_rectangle(cw/2-35,ch/2-29,29,10,3);dc.draw_line(cw/2-35,ch/2-15,cw/2+35,ch/2-15)
            else
              dc.draw_rounded_rectangle(cw/2-30,ch/2-33,60,66,4);dc.draw_line(cw/2+10,ch/2-33,cw/2+30,ch/2-13);dc.draw_line(cw/2+10,ch/2-33,cw/2+10,ch/2-13);dc.draw_line(cw/2+10,ch/2-13,cw/2+30,ch/2-13)
            end
            font=Wx::Font.new(11,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_BOLD,false,@font_face);dc.set_font(font);dc.set_text_foreground(@accent);tw,th=dc.get_text_extent(icon);dc.draw_text(icon,(cw-tw)/2,(ch-th)/2+4)
          end
        end
      end
      cs.add(media,0,Wx::EXPAND|Wx::ALL,5)
      name=kind==:folder ? entry['name'].to_s : entry['filename'].to_s
      # wx wraps on spaces only; an extended unbroken filename must not expand
      # the card beyond its grid column. Keep the full name in the tooltip.
      display=name.length>24 ? name[0,21]+'…' : name
      title=small_label(card,display,@fg,points:10);title.set_tool_tip(name);title.set_min_size([-1,20]);cs.add(title,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,9)
      bytes=kind==:folder ? folder_bytes.call(entry) : entry['bytes'];detail=small_label(card,fmt_bytes(bytes),points:8);cs.add(detail,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,9)
      if @api.orbis?&&kind==:file
        who=file_uploader_label(entry);short=who.length>22 ? who[0,19]+'…' : who
        provenance=small_label(card,short,points:8);provenance.set_tool_tip(who);cs.add(provenance,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,9)
        date=small_label(card,format_pt_date(entry['createdAt']),points:8);cs.add(date,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,9)
      end
      @debug_file_rows[id]={'name'=>title,'thumbnail'=>media} if @debug_file
      (@debug_file_tiles||={})[id]={'kind'=>kind.to_s,'icon'=>icon,'preview'=>!!image,'uploader'=>(@api.orbis?&&kind==:file ? file_uploader_label(entry) : nil)} if @debug_file
      allowed=commands.select{|label,_|@write||label==WorkspaceNative::I18n.mark('Baixar original',"Baixar original")||media_open_action?(label)}
      controls=Wx::BoxSizer.new(Wx::HORIZONTAL)
      allowed.each do |label,callback|
        next if media_open_action?(label)
        glyph={WorkspaceNative::I18n.mark('Restaurar',"Restaurar")=>'↶',WorkspaceNative::I18n.mark('Renomear',"Renomear")=>'✎',WorkspaceNative::I18n.mark('Excluir definitivamente',"Excluir definitivamente")=>'×',WorkspaceNative::I18n.mark('Mover à lixeira',"Mover à lixeira")=>'×',WorkspaceNative::I18n.mark('Mover',"Mover")=>'↝',WorkspaceNative::I18n.mark('Baixar original',"Baixar original")=>'↓',WorkspaceNative::I18n.mark('Abrir PDF',"Abrir PDF")=>'▤',WorkspaceNative::I18n.mark('Abrir imagem',"Abrir imagem")=>'▧',WorkspaceNative::I18n.mark('Ver vídeo',"Ver vídeo")=>'▶',WorkspaceNative::I18n.mark('Ouvir áudio',"Ouvir áudio")=>'♪',WorkspaceNative::I18n.mark('Detalhes',"Detalhes")=>'ⓘ'}[label]
        b=button(card,glyph,{subtle:true,primary:false,points:11.25},&callback);b.set_min_size([27,27]);b.set_tool_tip(label);@debug_file_rows[id][label]=b if @debug_file;controls.add(b,0,Wx::RIGHT,3)
      end
      cs.add(controls,0,Wx::LEFT|Wx::TOP|Wx::BOTTOM,5)
      [card,media,title,detail].each do |control|
        control.evt_right_down{|_|show_context(card,allowed)}
        if kind==:folder&&!@trash
          control.set_cursor(Wx::Cursor.new(Wx::CURSOR_HAND));control.evt_left_up{|_|call_after{@folder=id;@file_query='';@file_grid_page=0;@tool_refreshers['files'].call}}
        elsif kind==:file&&!@trash
          control.set_cursor(Wx::Cursor.new(Wx::CURSOR_HAND));control.evt_left_up{|_|open_original_file(entry)}
        end
      end
      grid.add(card,0,Wx::RIGHT|Wx::BOTTOM,8)
    end
    def file_commands(f)
      commands=if @trash
        {WorkspaceNative::I18n.mark('Restaurar',"Restaurar")=>-> {action('file_restore',{'id'=>f['id']})},WorkspaceNative::I18n.mark('Excluir definitivamente',"Excluir definitivamente")=>-> {action('file_purge',{'id'=>f['id'],'confirm'=>true}) if confirm(WorkspaceNative::I18n.mark("Excluir definitivamente #{f['filename']}?","Excluir definitivamente {0}?"))}}
      else
        {WorkspaceNative::I18n.mark('Baixar original',"Baixar original")=>-> {save_file(f)},WorkspaceNative::I18n.mark('Mover',"Mover")=>-> {move_file(f)},WorkspaceNative::I18n.mark('Mover à lixeira',"Mover à lixeira")=>-> {action('file_trash',{'id'=>f['id']}) if confirm(WorkspaceNative::I18n.mark('Mover à lixeira?',"Mover à lixeira?"))}}
      end
      label=media_open_label(f)
      commands={label=>-> {open_original_file(f)}}.merge(commands) if !@trash&&label
      commands[WorkspaceNative::I18n.mark('Detalhes',"Detalhes")]=-> {file_details(f)} if @api.orbis?
      commands
    end
    def folder_commands(fd,all_folders,all_files)
      if @trash
        {WorkspaceNative::I18n.mark('Restaurar',"Restaurar")=>-> {mutate('folder',{'id'=>fd['id']},'restore')}}
      else
        {WorkspaceNative::I18n.mark('Renomear',"Renomear")=>-> {f=form(WorkspaceNative::I18n.mark('Renomear pasta',"Renomear pasta"),[['name',WorkspaceNative::I18n.mark('Nome',"Nome"),fd['name'],'']]);mutate('folder',fd.merge(f)) if f},WorkspaceNative::I18n.mark('Mover à lixeira',"Mover à lixeira")=>-> {
          if all_folders.any?{|r|r['parentId']==fd['id']}||all_files.any?{|r|r['folderId']==fd['id']}
            Wx.message_box(WorkspaceNative::I18n.mark('Esvazie ou mova o conteúdo desta pasta antes de excluí-la.',"Esvazie ou mova o conteúdo desta pasta antes de excluí-la."),@brand,Wx::OK|Wx::ICON_INFORMATION,self)
          elsif confirm(WorkspaceNative::I18n.mark('Mover pasta vazia à lixeira?',"Mover pasta vazia à lixeira?"));mutate('folder',{'id'=>fd['id']},'delete');end
        }}
      end
    end
    def render_files_empty(parent,sizer)
      title=@trash ? I18n.mark('Lixeira vazia.') : I18n.mark('Nenhum arquivo nesta pasta.')
      unless @api.orbis?
        sizer.add(small_label(parent,title),0,Wx::ALL,18);return
      end
      card=bordered_card(parent,@surface);card.set_min_size([-1,165]);box=Wx::BoxSizer.new(Wx::VERTICAL);card.set_sizer(box)
      box.add_stretch_spacer
      h=colored_label(card,title);f=h.get_font;f.set_weight(Wx::FONTWEIGHT_SEMIBOLD);h.set_font(f);box.add(h,0,Wx::ALIGN_CENTER_HORIZONTAL|Wx::ALL,4)
      hint=@trash ? I18n.mark('Os arquivos excluídos permanecem aqui até a exclusão definitiva.') : I18n.mark('Envie arquivos ou arraste-os para esta área.')
      content=small_label(card,hint,points:9);content.wrap([tool_width('files')-80,160].max);box.add(content,0,Wx::ALIGN_CENTER_HORIZONTAL|Wx::ALL,4)
      box.add(button(card,I18n.mark('Enviar arquivos'),{primary:true}){upload_files(pick_files,folder:@folder)},0,Wx::ALIGN_CENTER_HORIZONTAL|Wx::ALL,8) if !@trash&&@write
      box.add_stretch_spacer;sizer.add(card,0,Wx::EXPAND|Wx::BOTTOM,10)
    end
    def files(p,s)
      margin=@layout_model.leaves.size==1 ? (@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 30 : 26) : (@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 17 : 16)
      toolbar(p,s,[[WorkspaceNative::I18n.mark('+ Pasta',"+ Pasta"),@write,-> {f=form(WorkspaceNative::I18n.mark('Nova pasta',"Nova pasta"),[['name',WorkspaceNative::I18n.mark('Nome',"Nome"),'','']]);mutate('folder',f.merge('id'=>uid,'parentId'=>@folder)) if f},{primary:false}],[WorkspaceNative::I18n.mark('↑ Enviar arquivos',"↑ Enviar arquivos"),@write,-> {upload_files(pick_files,folder:@folder)},{primary:true}]])
      storage=@state['storage']||@session['storage']||{}
      used=storage['usedBytes'].to_f;free=storage['freeBytes'].to_f;quota=storage['quotaBytes'].to_f;has_quota=!storage['quotaBytes'].nil?
      card=bordered_card(p,@brand==WorkspaceNative::I18n.mark('Mirandesk',"Mirandesk") ? Wx::Colour.new('#0a0a0a') : @surface);cs=Wx::BoxSizer.new(Wx::VERTICAL);card.set_sizer(cs);physical=@api.orbis?&&storage['physicalFreeBytes'].is_a?(Numeric);card.set_min_size([-1,(has_quota ? 156 : 100)+(physical ? (storage['physicalWarning'] ? 110 : 84) : 0)])
      amounts=Wx::BoxSizer.new(Wx::HORIZONTAL)
      metrics=[[WorkspaceNative::I18n.mark('EM USO NO APLICATIVO',"EM USO NO APLICATIVO"),fmt_bytes(used)]];metrics<<[WorkspaceNative::I18n.mark('ESPAÇO LIVRE ALOCADO',"ESPAÇO LIVRE ALOCADO"),fmt_bytes(free)] if has_quota
      metrics.each_with_index do |(label,val),i|
        stack=Wx::BoxSizer.new(Wx::VERTICAL);stack.add(small_label(card,label,points:8),0,Wx::BOTTOM,5);n=colored_label(card,val,large:true);n.set_font(Wx::Font.new(18,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face));n.set_min_size([120,28]);stack.add(n,0,Wx::EXPAND);amounts.add(stack,i==0 ? 1 : 0,Wx::EXPAND)
      end
      cs.add(amounts,0,Wx::EXPAND|Wx::ALL,18)
      if has_quota
      meter=Wx::Panel.new(card);meter.set_min_size([-1,6]);meter.evt_paint do
        meter.paint do |dc|
          w=meter.get_client_size.width;dc.set_background(Wx::Brush.new(@line));dc.clear;dc.set_pen(Wx::TRANSPARENT_PEN);dc.set_brush(Wx::Brush.new(@fg));dc.draw_rectangle(0,0,[(w*(quota>0 ? used/quota : 0)).round,1].max,6)
        end
      end
      cs.add(meter,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,18)
      bottom=Wx::BoxSizer.new(Wx::HORIZONTAL);bottom.add(small_label(card,WorkspaceNative::I18n.mark("Cota alocada: #{fmt_bytes(quota)} · alerta #{fmt_bytes(storage['warningBytes'])}","Cota alocada: {0} · alerta {1}"),points:8),1,Wx::ALIGN_CENTER_VERTICAL)
      if @is_owner
        link=small_label(card,WorkspaceNative::I18n.mark('Alterar cota',"Alterar cota"),@fg,points:10);link.set_cursor(Wx::Cursor.new(Wx::CURSOR_HAND));@debug_file_quota=link if @debug_file;link.evt_left_up{|_|guarded{configure_quota}};bottom.add(link,0,Wx::ALIGN_CENTER_VERTICAL)
      end
      cs.add(bottom,0,Wx::EXPAND|Wx::ALL,18)
      cs.add(small_label(card,WorkspaceNative::I18n.mark('Atenção: espaço livre abaixo do alerta. Faça a revisão manual.',"Atenção: espaço livre abaixo do alerta. Faça a revisão manual."),Wx::Colour.new('#f6a460')),0,Wx::ALL,8) if storage['warning']
      else;cs.add(small_label(card,WorkspaceNative::I18n.mark('Seu código acessa somente o espaço selecionado.',"Seu código acessa somente o espaço selecionado.")),0,Wx::ALL,18);end
      if physical
        line=Wx::Panel.new(card);line.set_background_colour(@line);line.set_min_size([-1,1]);cs.add(line,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,18)
        disk=Wx::BoxSizer.new(Wx::VERTICAL);disk.add(small_label(card,WorkspaceNative::I18n.mark('ESPAÇO LIVRE NO DISCO DO COMPUTADOR',"ESPAÇO LIVRE NO DISCO DO COMPUTADOR"),points:8),0,Wx::BOTTOM,4)
        amount=colored_label(card,fmt_bytes(storage['physicalFreeBytes']),large:true);amount.set_font(Wx::Font.new(18,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face));disk.add(amount,0,Wx::BOTTOM,5)
        disk.add(small_label(card,WorkspaceNative::I18n.mark('Atenção: disco abaixo de 15 GiB livres.',"Atenção: disco abaixo de 15 GiB livres."),@fg,points:10),0) if storage['physicalWarning']
        cs.add(disk,0,Wx::EXPAND|Wx::ALL,18)
      end
      s.add(card,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,margin);s.add_spacer(16)
      folder=item('folders',@folder);if !@folder.empty?&&(!folder||!folder['deletedAt'].to_s.empty?);@folder='';folder=nil;end
      all_files=rows('files');all_folders=rows('folders')
      folder_bytes=->(fd){ids=[fd['id']];loop do;n=all_folders.select{|r|ids.include?(r['parentId'])}.map{|r|r['id']};nextids=(ids+n).uniq;break if nextids==ids;ids=nextids;end;all_files.select{|f|ids.include?(f['folderId'])}.sum{|f|f['bytes'].to_i}}
      if !@trash&&!all_folders.empty?
        sizes=all_folders.map{|fd|[fd,folder_bytes.call(fd)]}
        biggest=wrap_sizer;biggest.add(small_label(p,WorkspaceNative::I18n.mark('MAIORES PASTAS',"MAIORES PASTAS")),0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,8)
        sizes.sort_by{|_,n|-n}.first(3).each do |fd,n|
          b=button(p,"#{fd['name']} · #{fmt_bytes(n)}"){ @folder=fd['id'];@file_query='';@file_grid_page=0;@tool_refreshers['files'].call };b.set_min_size([[fd['name'].size*8+110,110].max,30]);biggest.add(b,0,Wx::RIGHT|Wx::BOTTOM,6)
        end
        s.add(biggest,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,margin)
      end
      tabs=Wx::BoxSizer.new(Wx::HORIZONTAL)
      [[WorkspaceNative::I18n.mark('Arquivos',"Arquivos"),false],[WorkspaceNative::I18n.mark('Lixeira',"Lixeira"),true]].each do |label,trash|
        b=button(p,label,{primary:false,tab_style:@trash==trash ? :selected : :unselected}){@trash=trash;@file_grid_page=0;@tool_refreshers['files'].call};b.set_min_size([label.size*8+12,32]);tabs.add(b,0,Wx::RIGHT,18)
      end
      filler=Wx::Panel.new(p);filler.set_background_colour(@bg);tabs.add(filler,1,Wx::EXPAND);s.add(tabs,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,margin)
      modes=wrap_sizer
      [[WorkspaceNative::I18n.mark('Lista',"Lista"),'list'],[WorkspaceNative::I18n.mark('Grade',"Grade"),'grid']].each do |label,mode|
        b=button(p,label,{primary:file_view_mode==mode}){set_file_view_mode(mode)};b.set_min_size([72,32]);modes.add(b,0,Wx::RIGHT|Wx::BOTTOM,6)
      end
      s.add(modes,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,margin) unless @api.orbis?
      hline=Wx::Panel.new(p);hline.set_background_colour(@line);hline.set_min_size([-1,1]);s.add(hline,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,margin)
      unless @trash
        crumbs=[[WorkspaceNative::I18n.mark('Raiz',"Raiz"),'']];f=folder;visited=[]
        while f&&!visited.include?(f['id']);visited<<f['id'];crumbs.insert(1,[f['name'],f['id']]);f=item('folders',f['parentId']);end
        crumb=wrap_sizer;crumbs.each{|label,id|b=button(p,label){@folder=id;@file_query='';@file_grid_page=0;@tool_refreshers['files'].call};b.set_min_size([[label.length*8+24,52].max,28]);crumb.add(b,0,Wx::RIGHT,5)};s.add(crumb,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,margin);s.add_spacer(8)
      end
      filter=wrap_sizer;search=text(p,WorkspaceNative::I18n.mark('Buscar',"Buscar"),@file_query.to_s);search.set_hint(WorkspaceNative::I18n.mark('Buscar por nome…',"Buscar por nome…"));@debug_file_search=search if @debug_file;search.set_min_size([tool_width('files')>=700 ? 370 : 160,44])
      if @api.orbis?;search.set_background_colour(orbis_tone('#1e292f'));f=search.get_font;f.set_fractional_point_size(11.25*(@orbis_font_size||10)/10.0) if f.respond_to?(:set_fractional_point_size);search.set_font(f);end
      filter.add(search,0,Wx::RIGHT,7)
      sort=choice_control(p,Wx::ID_ANY,choices:[WorkspaceNative::I18n.mark('Mais recentes',"Mais recentes"),WorkspaceNative::I18n.mark('Maior tamanho',"Maior tamanho"),WorkspaceNative::I18n.mark('Nome A–Z',"Nome A–Z")]);@file_sort||=0;sort.set_min_size([@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 164 : 156,44]);if @api.orbis?;sort.set_background_colour(orbis_tone('#1e292f'));sort.instance_variable_set(:@corner_radius,8);end;sort.set_selection(@file_sort);filter.add(sort,0,Wx::EXPAND);filter.add(modes,0,Wx::LEFT|Wx::ALIGN_CENTER_VERTICAL,8) if @api.orbis?;s.add(filter,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,margin);s.add_spacer(14)
      sc,v=scroll_rows(p,s)
      redraw=-> {
        v.clear(true);q=search.get_value.downcase;wide=tool_width('files')>=650
        if @debug_file;@debug_file_rows={};@debug_file_tiles={};end
        folders=rows('folders',trash:@trash).select{|r|(@trash||!q.empty?||r['parentId'].to_s==@folder)&&r['name'].to_s.downcase.include?(q)}
        folders=case @file_sort;when 1;folders.sort_by{|fd|-folder_bytes.call(fd)};when 0;folders.sort{|a,b|b['createdAt'].to_s<=>a['createdAt'].to_s};else;folders.sort_by{|fd|fd['name'].to_s.unicode_normalize(:nfd).gsub(/\p{Mn}/,'').downcase};end
        fs=rows('files',trash:@trash).select{|r|(@trash||!q.empty?||r['folderId'].to_s==@folder)&&r['filename'].to_s.downcase.include?(q)}
        fs=case @file_sort;when 1 then fs.sort_by{|r|-r['bytes'].to_i};when 0 then fs.sort{|a,b|b['createdAt'].to_s<=>a['createdAt'].to_s};else fs.sort_by{|r|r['filename'].to_s.unicode_normalize(:nfd).gsub(/\p{Mn}/,'').downcase};end
        if file_view_mode=='grid'
          entries=folders.map{|f|[:folder,f]}+fs.map{|f|[:file,f]}
          pages=[(entries.length/40.0).ceil,1].max;@file_grid_page=(@file_grid_page||0).clamp(0,pages-1)
          nav=wrap_sizer
          nav.add(small_label(sc,WorkspaceNative::I18n.mark("#{entries.length} itens · Página #{@file_grid_page+1}/#{pages}","{0} itens · Página {1}/{2}")),0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT|Wx::BOTTOM,8)
          nav.add(button(sc,WorkspaceNative::I18n.mark('‹ Anterior',"‹ Anterior"),enabled:@file_grid_page>0){@file_grid_page-=1;redraw.call},0,Wx::RIGHT|Wx::BOTTOM,5)
          nav.add(button(sc,WorkspaceNative::I18n.mark('Próxima ›',"Próxima ›"),enabled:@file_grid_page+1<pages){@file_grid_page+=1;redraw.call},0,Wx::BOTTOM,5)
          v.add(nav,0,Wx::EXPAND|Wx::BOTTOM,8) if pages>1
          grid=wrap_sizer
          available=[tool_width('files')-margin*2-26,126].max
          width=[[available-8,162].min,118].max
          entries.slice(@file_grid_page*40,40).to_a.each do |kind,entry|
            commands=kind==:folder ? folder_commands(entry,all_folders,all_files) : file_commands(entry)
            file_grid_tile(sc,grid,entry,kind,width,folder_bytes,commands)
          end
          v.add(grid,0,Wx::EXPAND)
          if entries.empty?;render_files_empty(sc,v);end
          sc.layout;sc.fit_inside;call_after{write_debug if @debug_file&&native_window_alive?(sc)}
          next
        end
        header=Wx::Panel.new(sc);header.set_background_colour(@brand==WorkspaceNative::I18n.mark('Mirandesk',"Mirandesk") ? Wx::Colour.new('#080808') : orbis_tone('#20282f'));hh=Wx::BoxSizer.new(Wx::HORIZONTAL);header.set_sizer(hh)
        header.set_min_size([-1,48]) if wide
        hh.add(small_label(header,'NOME',points:8),1,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,12)
        if wide;['TAMANHO','DATA',WorkspaceNative::I18n.mark('AÇÃO',"AÇÃO")].zip([120,130,106]).each{|label,w|l=small_label(header,label,points:8);l.set_min_size([w,22]);hh.add(l,0,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,6)};end
        v.add(header,0,Wx::EXPAND)
        folders.each do |fd|
          separator(sc,v);row=Wx::Panel.new(sc);row.set_background_colour(@bg);row.set_min_size([-1,52]);hs=Wx::BoxSizer.new(Wx::HORIZONTAL);row.set_sizer(hs)
          lab=small_label(row,"▱ #{fd['name']}",@fg,points:10);@debug_file_rows[fd['id']]={'name'=>lab} if @debug_file;hs.add(lab,1,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,10)
          unless @trash;lab.set_cursor(Wx::Cursor.new(Wx::CURSOR_HAND));lab.evt_left_up{|_|call_after{@folder=fd['id'];@file_query='';@file_grid_page=0;@tool_refreshers['files'].call}};end
          size=small_label(row,fmt_bytes(folder_bytes.call(fd)));size.set_min_size([wide ? 120 : 65,22]);hs.add(size,0,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,6)
          if wide;date=small_label(row,format_pt_date(fd['createdAt']));date.set_min_size([130,22]);hs.add(date,0,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,6);end
          if @write
            commands=folder_commands(fd,all_folders,all_files)
            glyphs=@trash ? ['↶'] : ['✎','×'];commands.each_with_index do |(label,fn),i|
              b=button(row,glyphs[i],{primary:false,subtle:true,points:wide ? 13.5 : 11.25},&fn);b.set_min_size(wide ? [34,34] : [27,30]);b.set_tool_tip(label);@debug_file_rows[fd['id']][label]=b if @debug_file;hs.add(b,0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,wide ? 2 : 0)
            end
            [row,lab].each{|w|w.evt_right_down{|_|show_context(row,commands)}}
          end
          v.add(row,0,Wx::EXPAND)
        end
        fs.each do |f|
          separator(sc,v);row=Wx::Panel.new(sc);row.set_background_colour(@bg);row.set_min_size([-1,52]);hs=Wx::BoxSizer.new(Wx::HORIZONTAL);row.set_sizer(hs)
          lab=colored_label(row,"▤ #{f['filename']}");@debug_file_rows[f['id']]={'name'=>lab} if @debug_file;lab.wrap([tool_width('files')-(wide ? 400 : 110),130].max)
          if @api.orbis?
            name_stack=Wx::BoxSizer.new(Wx::VERTICAL);name_stack.add(lab,0,Wx::EXPAND)
            who=file_uploader_label(f);provenance=small_label(row,who,points:8);provenance.set_tool_tip(who);provenance.wrap([tool_width('files')-(wide ? 400 : 110),120].max)
            name_stack.add(provenance,0,Wx::EXPAND);name_stack.add(small_label(row,format_pt_date(f['createdAt']),points:8),0,Wx::EXPAND) unless wide
            hs.add(name_stack,1,Wx::ALL,8);row.set_min_size([-1,wide ? 65 : 80]);@debug_file_rows[f['id']]['uploader']=provenance if @debug_file
          else;hs.add(lab,1,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,10);end
          size=small_label(row,fmt_bytes(f['bytes']));size.set_min_size([wide ? 120 : 65,22]);hs.add(size,0,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,6)
          if wide;date=small_label(row,format_pt_date(f['createdAt']));date.set_min_size([130,22]);hs.add(date,0,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,6);end
          commands=file_commands(f)
          commands.each do |label,fn|
            next unless @write||label==WorkspaceNative::I18n.mark('Baixar original',"Baixar original")||media_open_action?(label)
            next if !wide&&media_open_action?(label)
            glyph={WorkspaceNative::I18n.mark('Restaurar',"Restaurar")=>'↶',WorkspaceNative::I18n.mark('Excluir definitivamente',"Excluir definitivamente")=>'×',WorkspaceNative::I18n.mark('Baixar original',"Baixar original")=>'↓',WorkspaceNative::I18n.mark('Mover',"Mover")=>'↝',WorkspaceNative::I18n.mark('Mover à lixeira',"Mover à lixeira")=>'×',WorkspaceNative::I18n.mark('Abrir PDF',"Abrir PDF")=>'▤',WorkspaceNative::I18n.mark('Abrir imagem',"Abrir imagem")=>'▧',WorkspaceNative::I18n.mark('Ver vídeo',"Ver vídeo")=>'▶',WorkspaceNative::I18n.mark('Ouvir áudio',"Ouvir áudio")=>'♪',WorkspaceNative::I18n.mark('Detalhes',"Detalhes")=>'ⓘ'}[label]
            b=button(row,glyph,{primary:false,subtle:true,points:wide ? 13.5 : 11.25},&fn);b.set_min_size(wide ? [34,34] : [27,30]);b.set_tool_tip(label);@debug_file_rows[f['id']][label]=b if @debug_file;hs.add(b,0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,wide ? 2 : 0)
          end
          [row,lab].each{|w|w.evt_right_down{|_|show_context(row,commands.select{|label,_|@write||label==WorkspaceNative::I18n.mark('Baixar original',"Baixar original")||media_open_action?(label)})};w.evt_left_up{|_|open_original_file(f) unless @trash}}
          v.add(row,0,Wx::EXPAND)
        end
        if folders.empty?&&fs.empty?;render_files_empty(sc,v);end
        sc.layout;sc.fit_inside;call_after{write_debug if @debug_file&&native_window_alive?(sc)}
      }
      debounce=Wx::Timer.new(search);search.instance_variable_set(:@filter_timer,debounce);search.evt_timer(debounce.get_id){redraw.call};search.evt_text(search.get_id){|_|@file_query=search.get_value;@file_grid_page=0;debounce.start_once(140)};sort.evt_choice(sort.get_id){|_|@file_sort=sort.get_selection;@file_grid_page=0;redraw.call}
      sc.set_drop_target(WorkspaceFrame::FileDrop.new(->(paths){upload_files(paths,folder:@folder)})) if @write&&!@trash
      redraw.call
    end

  end
end
WorkspaceNative::WorkspaceFrame.prepend(WorkspaceNative::OrganizationWorkspace)
