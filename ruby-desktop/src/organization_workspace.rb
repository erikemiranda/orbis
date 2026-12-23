# frozen_string_literal: true
module WorkspaceNative
  module OrganizationWorkspace
    def timeline(p,s)
      @timeline_scale||=31;compact=@layout_model.leaves.size>1;label_width=compact ? 160 : 200;grid_start=200
      toolbar(p,s,[['+ Tarefa',@write,-> {edit_task}]])
      scale=choice_control(p,Wx::ID_ANY,choices:%w[Compacto Normal Detalhado]);scale.set_selection([21,31,54].index(@timeline_scale)||1);@debug_timeline_scale=scale if @debug_file;scale.evt_choice(scale.get_id){|_|@timeline_scale=[21,31,54][scale.get_selection];@tool_refreshers['timeline'].call};margin=@layout_model.leaves.size==1 ? 26 : (@brand=='Orbis' ? 17 : 16);scale.set_min_size([126,@brand=='Orbis' ? 44 : 42]);if @brand=='Orbis';scale.set_background_colour(orbis_tone('#1e292f'));scale.instance_variable_set(:@corner_radius,8);end;s.add_spacer(@layout_model.leaves.size==1 ? 12 : 4);s.add(small_label(p,'Escala',points:@brand=='Orbis' ? 10 : 9),0,Wx::LEFT,margin);s.add_spacer(6);s.add(scale,0,Wx::LEFT,margin);s.add_spacer(@layout_model.leaves.size==1 ? 21 : 9)
      all=rows('tasks');dated=all.select{|t|[t['startDate'],t['dueDate']].any?{|d|d.to_s.match?(/\A\d{4}-\d{2}-\d{2}\z/)}}
      begin_date=->(t){Date.parse(t['startDate'].to_s.empty? ? t['dueDate'] : t['startDate']) rescue Date.today}
      end_date=->(t){Date.parse(t['dueDate'].to_s.empty? ? t['startDate'] : t['dueDate']) rescue begin_date.call(t)}
      earliest=([Date.today]+dated.map(&begin_date)).min;latest=([Date.today]+dated.map(&end_date)).max;days=[[(latest-earliest).to_i+1,14].max,366].min
      if dated.empty?
        s.add(small_label(p,'Sem datas programadas.'),0,Wx::ALL,margin);s.add(small_label(p,'Defina início e prazo nas tarefas para visualizar o cronograma.'),0,Wx::LEFT|Wx::RIGHT,margin)
        s.add(button(p,'Criar tarefa',enabled:@write){edit_task},0,Wx::ALL,margin)
        unless all.empty?;s.add(small_label(p,'Sem data'),0,Wx::ALL,8);sc,v=scroll_rows(p,s);all.each{|t|task_row(sc,v,t)};sc.fit_inside;end
        return
      end
      panel=Wx::ScrolledWindow.new(p,Wx::ID_ANY,style:Wx::HSCROLL|Wx::VSCROLL|Wx::BORDER_NONE);panel.set_background_colour(@bg);panel.set_scroll_rate(10,10);@debug_timeline_panel=panel if @debug_file;width=grid_start+days*@timeline_scale;panel.set_virtual_size([width,[46+dated.size*46,120].max]);panel.set_min_size([-1,[46+dated.size*46+2,350].min])
      grid_ink=@brand=='Orbis' ? orbis_tone('#34434a') : Wx::Colour.new('#222222')
      cell_ink=@brand=='Orbis' ? orbis_tone('#b6c4c9') : Wx::Colour.new('#aaaaaa')
      label_fill=@brand=='Orbis' ? orbis_tone('#20282f') : Wx::Colour.new('#080808')
      label_font=Wx::Font.new(@brand=='Orbis' ? 11 : 10,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face)
      label_font.set_fractional_point_size(@brand=='Orbis' ? 11.25*(@orbis_font_size||10)/10.0 : 10.5) if label_font.respond_to?(:set_fractional_point_size)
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
            fill=t['status']=='done' ? (@api.orbis? ? orbis_tone('#475a61') : Wx::Colour.new('#373737')) : (@api.orbis? ? (@accent_base||@accent) : Wx::Colour.new('#dadada'));dc.set_brush(Wx::Brush.new(fill));dc.set_pen(Wx::TRANSPARENT_PEN);dc.draw_rounded_rectangle(x+4,y+10,[w,1].max,25,2);dc.set_text_foreground(t['status']=='done' ? cell_ink : (@api.orbis? ? (@accent_ink||@bg) : Wx::Colour.new('#111111')))
            dc.set_font(cell_font);dc.set_clipping_region(x+5,y+10,[w-2,1].max,25);text=t['title'].to_s;label=text.dup;label=label[0...-1] while label.length>1&&dc.get_text_extent(label)[0]>[w-15,1].max;label+='…' if label!=text&&w>24;tw,th=dc.get_text_extent(label);dc.draw_text(label,x+12,y+(46-th)/2);dc.set_font(label_font);dc.destroy_clipping_region
          end
          origin=panel.get_view_start;ox=(origin.respond_to?(:x) ? origin.x : origin[0])*10
          dc.set_pen(Wx::TRANSPARENT_PEN);dc.set_brush(Wx::Brush.new(label_fill));dc.draw_rectangle(ox,0,label_width,height)
          dc.set_pen(Wx::Pen.new(@line));dc.draw_line(ox+label_width-1,0,ox+label_width-1,height);dc.draw_line(ox,46,ox+label_width,46)
          dc.set_text_foreground(@fg);dc.set_font(label_font);_,th=dc.get_text_extent('Tarefa / dia');dc.draw_text('Tarefa / dia',ox+12,(46-th)/2)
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
      margin=@layout_model.leaves.size==1 ? 26 : (@brand=='Orbis' ? 17 : 16)
      s.add(panel,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,margin);s.add(small_label(p,days==366 ? 'Janela de até 366 dias; altere as datas para visualizar períodos posteriores.' : 'Arraste horizontalmente para navegar pelo período.'),0,Wx::LEFT|Wx::BOTTOM,margin)
      undated=all-dated
      unless undated.empty?
        s.add(small_label(p,'Sem data'),0,Wx::ALL,8);sc,v=scroll_rows(p,s);undated.each{|t|task_row(sc,v,t)};sc.fit_inside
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
      "#{format('%02d',date.day)} de #{%w[jan. fev. mar. abr. mai. jun. jul. ago. set. out. nov. dez.][date.month-1]} de #{date.year}"
    end
    def files(p,s)
      margin=@layout_model.leaves.size==1 ? (@brand=='Orbis' ? 30 : 26) : (@brand=='Orbis' ? 17 : 16)
      toolbar(p,s,[['+ Pasta',@write,-> {f=form('Nova pasta',[['name','Nome','','']]);mutate('folder',f.merge('id'=>uid,'parentId'=>@folder)) if f},{primary:false}],['↑ Enviar arquivos',@write,-> {upload_files(pick_files,folder:@folder)},{primary:true}]])
      storage=@state['storage']||@session['storage']||{}
      used=storage['usedBytes'].to_f;free=storage['freeBytes'].to_f;quota=storage['quotaBytes'].to_f;has_quota=!storage['quotaBytes'].nil?
      card=bordered_card(p,@brand=='Mirandesk' ? Wx::Colour.new('#0a0a0a') : @surface);cs=Wx::BoxSizer.new(Wx::VERTICAL);card.set_sizer(cs);physical=@api.orbis?&&storage['physicalFreeBytes'].is_a?(Numeric);card.set_min_size([-1,(has_quota ? 156 : 100)+(physical ? (storage['physicalWarning'] ? 110 : 84) : 0)])
      amounts=Wx::BoxSizer.new(Wx::HORIZONTAL)
      metrics=[['EM USO NO APLICATIVO',fmt_bytes(used)]];metrics<<['ESPAÇO LIVRE ALOCADO',fmt_bytes(free)] if has_quota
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
      bottom=Wx::BoxSizer.new(Wx::HORIZONTAL);bottom.add(small_label(card,"Cota alocada: #{fmt_bytes(quota)} · alerta #{fmt_bytes(storage['warningBytes'])}",points:8),1,Wx::ALIGN_CENTER_VERTICAL)
      if @is_owner
        link=small_label(card,'Alterar cota',@fg,points:10);link.set_cursor(Wx::Cursor.new(Wx::CURSOR_HAND));@debug_file_quota=link if @debug_file;link.evt_left_up{|_|guarded{configure_quota}};bottom.add(link,0,Wx::ALIGN_CENTER_VERTICAL)
      end
      cs.add(bottom,0,Wx::EXPAND|Wx::ALL,18)
      cs.add(small_label(card,'Atenção: espaço livre abaixo do alerta. Faça a revisão manual.',Wx::Colour.new('#f6a460')),0,Wx::ALL,8) if storage['warning']
      else;cs.add(small_label(card,'Seu código acessa somente o espaço selecionado.'),0,Wx::ALL,18);end
      if physical
        line=Wx::Panel.new(card);line.set_background_colour(@line);line.set_min_size([-1,1]);cs.add(line,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,18)
        disk=Wx::BoxSizer.new(Wx::VERTICAL);disk.add(small_label(card,'ESPAÇO LIVRE NO DISCO DO COMPUTADOR',points:8),0,Wx::BOTTOM,4)
        amount=colored_label(card,fmt_bytes(storage['physicalFreeBytes']),large:true);amount.set_font(Wx::Font.new(18,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face));disk.add(amount,0,Wx::BOTTOM,5)
        disk.add(small_label(card,'Atenção: disco abaixo de 15 GiB livres.',@fg,points:10),0) if storage['physicalWarning']
        cs.add(disk,0,Wx::EXPAND|Wx::ALL,18)
      end
      s.add(card,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,margin);s.add_spacer(16)
      folder=item('folders',@folder);if !@folder.empty?&&(!folder||!folder['deletedAt'].to_s.empty?);@folder='';folder=nil;end
      all_files=rows('files');all_folders=rows('folders')
      folder_bytes=->(fd){ids=[fd['id']];loop do;n=all_folders.select{|r|ids.include?(r['parentId'])}.map{|r|r['id']};nextids=(ids+n).uniq;break if nextids==ids;ids=nextids;end;all_files.select{|f|ids.include?(f['folderId'])}.sum{|f|f['bytes'].to_i}}
      if !@trash&&!all_folders.empty?
        sizes=all_folders.map{|fd|[fd,folder_bytes.call(fd)]}
        biggest=wrap_sizer;biggest.add(small_label(p,'MAIORES PASTAS'),0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,8)
        sizes.sort_by{|_,n|-n}.first(3).each do |fd,n|
          b=button(p,"#{fd['name']} · #{fmt_bytes(n)}"){ @folder=fd['id'];@file_query='';@tool_refreshers['files'].call };b.set_min_size([[fd['name'].size*8+110,110].max,30]);biggest.add(b,0,Wx::RIGHT|Wx::BOTTOM,6)
        end
        s.add(biggest,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,margin)
      end
      tabs=Wx::BoxSizer.new(Wx::HORIZONTAL)
      [['Arquivos',false],['Lixeira',true]].each do |label,trash|
        b=button(p,label,{primary:false,tab_style:@trash==trash ? :selected : :unselected}){@trash=trash;@tool_refreshers['files'].call};b.set_min_size([label.size*8+12,32]);tabs.add(b,0,Wx::RIGHT,18)
      end
      filler=Wx::Panel.new(p);filler.set_background_colour(@bg);tabs.add(filler,1,Wx::EXPAND);s.add(tabs,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,margin)
      hline=Wx::Panel.new(p);hline.set_background_colour(@line);hline.set_min_size([-1,1]);s.add(hline,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,margin)
      unless @trash
        crumbs=[['Raiz','']];f=folder;visited=[]
        while f&&!visited.include?(f['id']);visited<<f['id'];crumbs.insert(1,[f['name'],f['id']]);f=item('folders',f['parentId']);end
        crumb=wrap_sizer;crumbs.each{|label,id|b=button(p,label){@folder=id;@file_query='';@tool_refreshers['files'].call};b.set_min_size([[label.length*8+24,52].max,28]);crumb.add(b,0,Wx::RIGHT,5)};s.add(crumb,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,margin);s.add_spacer(8)
      end
      filter=Wx::BoxSizer.new(Wx::HORIZONTAL);search=text(p,'Buscar',@file_query.to_s);search.set_hint('Buscar por nome…');@debug_file_search=search if @debug_file;search.set_min_size([tool_width('files')>=700 ? 370 : 160,44])
      if @api.orbis?;search.set_background_colour(orbis_tone('#1e292f'));f=search.get_font;f.set_fractional_point_size(11.25*(@orbis_font_size||10)/10.0) if f.respond_to?(:set_fractional_point_size);search.set_font(f);end
      filter.add(search,0,Wx::RIGHT,7)
      sort=choice_control(p,Wx::ID_ANY,choices:['Mais recentes','Maior tamanho','Nome A–Z']);@file_sort||=0;sort.set_min_size([@brand=='Orbis' ? 164 : 156,44]);if @api.orbis?;sort.set_background_colour(orbis_tone('#1e292f'));sort.instance_variable_set(:@corner_radius,8);end;sort.set_selection(@file_sort);filter.add(sort,0,Wx::EXPAND);s.add(filter,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,margin);s.add_spacer(14)
      sc,v=scroll_rows(p,s)
      redraw=-> {
        v.clear(true);q=search.get_value.downcase;wide=tool_width('files')>=650
        @debug_file_rows={} if @debug_file
        header=Wx::Panel.new(sc);header.set_background_colour(@brand=='Mirandesk' ? Wx::Colour.new('#080808') : orbis_tone('#20282f'));hh=Wx::BoxSizer.new(Wx::HORIZONTAL);header.set_sizer(hh)
        header.set_min_size([-1,48]) if wide
        hh.add(small_label(header,'NOME',points:8),1,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,12)
        if wide;['TAMANHO','DATA','AÇÃO'].zip([120,130,106]).each{|label,w|l=small_label(header,label,points:8);l.set_min_size([w,22]);hh.add(l,0,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,6)};end
        v.add(header,0,Wx::EXPAND)
        folders=rows('folders',trash:@trash).select{|r|(@trash||!q.empty?||r['parentId'].to_s==@folder)&&r['name'].to_s.downcase.include?(q)}
        folders=case @file_sort;when 1;folders.sort_by{|fd|-folder_bytes.call(fd)};when 0;folders.sort{|a,b|b['createdAt'].to_s<=>a['createdAt'].to_s};else;folders.sort_by{|fd|fd['name'].to_s.unicode_normalize(:nfd).gsub(/\p{Mn}/,'').downcase};end
        folders.each do |fd|
          separator(sc,v);row=Wx::Panel.new(sc);row.set_background_colour(@bg);row.set_min_size([-1,52]);hs=Wx::BoxSizer.new(Wx::HORIZONTAL);row.set_sizer(hs)
          lab=small_label(row,"▱ #{fd['name']}",@fg,points:10);@debug_file_rows[fd['id']]={'name'=>lab} if @debug_file;hs.add(lab,1,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,10)
          unless @trash;lab.set_cursor(Wx::Cursor.new(Wx::CURSOR_HAND));lab.evt_left_up{|_|call_after{@folder=fd['id'];@file_query='';@tool_refreshers['files'].call}};end
          size=small_label(row,fmt_bytes(folder_bytes.call(fd)));size.set_min_size([wide ? 120 : 65,22]);hs.add(size,0,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,6)
          if wide;date=small_label(row,format_pt_date(fd['createdAt']));date.set_min_size([130,22]);hs.add(date,0,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,6);end
          if @write
            commands=if @trash
              {'Restaurar'=>-> {mutate('folder',{'id'=>fd['id']},'restore')}}
            else
              {'Renomear'=>-> {f=form('Renomear pasta',[['name','Nome',fd['name'],'']]);mutate('folder',fd.merge(f)) if f},'Mover à lixeira'=>-> {
                if all_folders.any?{|r|r['parentId']==fd['id']}||all_files.any?{|r|r['folderId']==fd['id']}
                  Wx.message_box('Esvazie ou mova o conteúdo desta pasta antes de excluí-la.',@brand,Wx::OK|Wx::ICON_INFORMATION,self)
                elsif confirm('Mover pasta vazia à lixeira?');mutate('folder',{'id'=>fd['id']},'delete');end
              }}
            end
            glyphs=@trash ? ['↶'] : ['✎','×'];commands.each_with_index do |(label,fn),i|
              b=button(row,glyphs[i],{primary:false,subtle:true,points:wide ? 13.5 : 11.25},&fn);b.set_min_size(wide ? [34,34] : [27,30]);b.set_tool_tip(label);@debug_file_rows[fd['id']][label]=b if @debug_file;hs.add(b,0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,wide ? 2 : 0)
            end
            [row,lab].each{|w|w.evt_right_down{|_|show_context(row,commands)}}
          end
          v.add(row,0,Wx::EXPAND)
        end
        fs=rows('files',trash:@trash).select{|r|(@trash||!q.empty?||r['folderId'].to_s==@folder)&&r['filename'].to_s.downcase.include?(q)}
        fs=case @file_sort;when 1 then fs.sort_by{|r|-r['bytes'].to_i};when 0 then fs.sort{|a,b|b['createdAt'].to_s<=>a['createdAt'].to_s};else fs.sort_by{|r|r['filename'].to_s.unicode_normalize(:nfd).gsub(/\p{Mn}/,'').downcase};end
        fs.each do |f|
          separator(sc,v);row=Wx::Panel.new(sc);row.set_background_colour(@bg);row.set_min_size([-1,52]);hs=Wx::BoxSizer.new(Wx::HORIZONTAL);row.set_sizer(hs)
          lab=colored_label(row,"▤ #{f['filename']}");@debug_file_rows[f['id']]={'name'=>lab} if @debug_file;lab.wrap([tool_width('files')-(wide ? 350 : 110),130].max);hs.add(lab,1,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,10)
          size=small_label(row,fmt_bytes(f['bytes']));size.set_min_size([wide ? 120 : 65,22]);hs.add(size,0,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,6)
          if wide;date=small_label(row,format_pt_date(f['createdAt']));date.set_min_size([130,22]);hs.add(date,0,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,6);end
          commands=if @trash
            {'Restaurar'=>-> {action('file_restore',{'id'=>f['id']})},'Excluir definitivamente'=>-> {action('file_purge',{'id'=>f['id'],'confirm'=>true}) if confirm("Excluir definitivamente #{f['filename']}?")}}
          else
            {'Baixar original'=>-> {save_file(f)},'Mover'=>-> {move_file(f)},'Mover à lixeira'=>-> {action('file_trash',{'id'=>f['id']}) if confirm('Mover à lixeira?')}}
          end
          glyphs=@trash ? ['↶','×'] : ['↓','↝','×'];commands.each_with_index do |(label,fn),i|
            next unless @write||label=='Baixar original'
            b=button(row,glyphs[i],{primary:false,subtle:true,points:wide ? 13.5 : 11.25},&fn);b.set_min_size(wide ? [34,34] : [27,30]);b.set_tool_tip(label);@debug_file_rows[f['id']][label]=b if @debug_file;hs.add(b,0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,wide ? 2 : 0)
          end
          [row,lab].each{|w|w.evt_right_down{|_|show_context(row,@write ? commands : (@trash ? {} : {'Baixar original'=>-> {save_file(f)}}))};w.evt_left_dclick{|_|save_file(f) unless @trash}}
          v.add(row,0,Wx::EXPAND)
        end
        if folders.empty?&&fs.empty?;v.add(small_label(sc,@trash ? 'Lixeira vazia.' : 'Nenhum arquivo nesta pasta.'),0,Wx::ALL,18);end
        sc.layout;sc.fit_inside;call_after{write_debug if @debug_file&&native_window_alive?(sc)}
      }
      debounce=Wx::Timer.new(search);search.instance_variable_set(:@filter_timer,debounce);search.evt_timer(debounce.get_id){redraw.call};search.evt_text(search.get_id){|_|@file_query=search.get_value;debounce.start_once(140)};sort.evt_choice(sort.get_id){|_|@file_sort=sort.get_selection;redraw.call}
      sc.set_drop_target(WorkspaceFrame::FileDrop.new(->(paths){upload_files(paths,folder:@folder)})) if @write&&!@trash
      redraw.call
    end

  end
end
WorkspaceNative::WorkspaceFrame.prepend(WorkspaceNative::OrganizationWorkspace)
