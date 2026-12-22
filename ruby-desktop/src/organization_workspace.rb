# frozen_string_literal: true
module WorkspaceNative
  module OrganizationWorkspace
    def timeline(p,s)
      @timeline_scale||=31
      toolbar(p,s,[['+ Tarefa',@write,-> {edit_task}]])
      scale=Wx::Choice.new(p,Wx::ID_ANY,choices:%w[Compacto Normal Detalhado]);scale.set_selection([21,31,54].index(@timeline_scale)||1);scale.evt_choice(scale.get_id){|_|@timeline_scale=[21,31,54][scale.get_selection];@tool_refreshers['timeline'].call};s.add(small_label(p,'Escala'),0,Wx::LEFT|Wx::TOP,12);s.add(scale,0,Wx::LEFT|Wx::BOTTOM|Wx::TOP,12)
      all=rows('tasks');dated=all.select{|t|[t['startDate'],t['dueDate']].any?{|d|d.to_s.match?(/\A\d{4}-\d{2}-\d{2}\z/)}}
      begin_date=->(t){Date.parse(t['startDate'].to_s.empty? ? t['dueDate'] : t['startDate']) rescue Date.today}
      end_date=->(t){Date.parse(t['dueDate'].to_s.empty? ? t['startDate'] : t['dueDate']) rescue begin_date.call(t)}
      earliest=([Date.today]+dated.map(&begin_date)).min;latest=([Date.today]+dated.map(&end_date)).max;days=[[(latest-earliest).to_i+1,14].max,366].min
      panel=Wx::ScrolledWindow.new(p,Wx::ID_ANY,style:Wx::HSCROLL|Wx::VSCROLL|Wx::BORDER_SIMPLE);panel.set_background_colour(@bg);panel.set_scroll_rate(10,10);width=200+days*@timeline_scale;panel.set_virtual_size([width,[45+dated.size*43,120].max])
      panel.evt_paint do
        panel.paint do |dc|
          panel.prepare_dc(dc);dc.set_background(Wx::Brush.new(@bg));dc.clear;dc.set_font(get_font);dc.set_pen(Wx::Pen.new(@line));dc.set_text_foreground(@fg)
          dc.draw_text('Tarefa / dia',12,13);height=45+dated.size*43
          (0..days).each do |i|
            x=200+i*@timeline_scale;dc.draw_line(x,0,x,height);next if i==days
            d=earliest+i;dc.set_font(Wx::Font.new(8,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face));dc.draw_text("#{d.day}/#{d.month}",x+2,15)
          end
          dc.set_font(get_font);dc.draw_line(0,45,width,45)
          dated.each_with_index do |t,i|
            y=45+i*43;dc.set_pen(Wx::Pen.new(@line));dc.draw_line(0,y+43,width,y+43);dc.set_text_foreground(@fg)
            dc.set_clipping_region(8,y,184,43);dc.draw_text(t['title'].to_s,10,y+13);dc.destroy_clipping_region
            start=(begin_date.call(t)-earliest).to_i.clamp(0,days-1);finish=(end_date.call(t)-earliest).to_i.clamp(start,days-1)
            x=200+start*@timeline_scale;w=(finish-start+1)*@timeline_scale-4
            dc.set_brush(Wx::Brush.new(t['status']=='done' ? @line : @fg));dc.set_pen(Wx::TRANSPARENT_PEN);dc.draw_rounded_rectangle(x+2,y+8,w,27,3);dc.set_text_foreground(t['status']=='done' ? @fg : @bg)
            dc.set_clipping_region(x+5,y+8,[w-5,1].max,27);dc.draw_text(t['title'].to_s,x+8,y+12);dc.destroy_clipping_region
          end
        end
      end
      panel.evt_left_dclick{|e|xy=panel.calc_unscrolled_position(e.x,e.y);idx=(xy[1]-45)/43;edit_task(dated[idx]) if idx>=0&&dated[idx]&&@write}
      panel.evt_right_down{|e|xy=panel.calc_unscrolled_position(e.x,e.y);idx=(xy[1]-45)/43;show_context(panel,task_commands(dated[idx])) if idx>=0&&dated[idx]}
      s.add(panel,1,Wx::EXPAND|Wx::ALL,12);s.add(small_label(p,'Arraste horizontalmente para navegar pelo período.'),0,Wx::LEFT|Wx::BOTTOM,12)
      undated=all-dated
      unless undated.empty?
        s.add(small_label(p,'Sem data'),0,Wx::ALL,8);sc,v=scroll_rows(p,s);undated.each{|t|task_row(sc,v,t)};sc.fit_inside
      end
    end
    def fmt_bytes(n)
      n=n.to_f;u=%w[B KiB MiB GiB TiB];i=0
      while n>=1024&&i<4;n/=1024;i+=1;end
      "#{n.round(i.zero? ? 0 : 1)} #{u[i]}"
    end
    def files(p,s)
      storage=@state['storage']||@session['storage']||{}
      used=storage['usedBytes'].to_f;free=storage['freeBytes'].to_f;quota=storage['quotaBytes'].to_f;quota=used+free if quota<=0
      card=Wx::Panel.new(p);card.set_background_colour(@surface);cs=Wx::BoxSizer.new(Wx::VERTICAL);card.set_sizer(cs)
      cs.add(small_label(card,'EM USO NO APLICATIVO / ESPAÇO LIVRE ALOCADO'),0,Wx::ALL,10)
      val=colored_label(card,"#{fmt_bytes(used)}  /  #{fmt_bytes(free)}",large:true);val.set_min_size([210,30]);cs.add(val,0,Wx::EXPAND|Wx::LEFT|Wx::BOTTOM,10)
      gauge=Wx::Gauge.new(card,Wx::ID_ANY,100);gauge.set_value(quota>0 ? (used/quota*100).round.clamp(0,100) : 0);gauge.set_min_size([-1,6]);cs.add(gauge,0,Wx::EXPAND|Wx::ALL,10)
      cs.add(small_label(card,'Atenção: espaço livre abaixo do alerta. Revise seus arquivos.',Wx::Colour.new('#f6a460')),0,Wx::ALL,8) if storage['warning']||free<storage['warningBytes'].to_f
      s.add(card,0,Wx::EXPAND|Wx::ALL,12)
      folder=item('folders',@folder);@folder='' if !@folder.empty?&&!folder
      toolbar(p,s,[['↑ Voltar',!@folder.empty?,-> {@folder=folder&.fetch('parentId','')||'';@tool_refreshers['files'].call}],['+ Pasta',@write,-> {f=form('Nova pasta',[['name','Nome','','']]);mutate('folder',f.merge('id'=>uid,'parentId'=>@folder)) if f}],['↑ Enviar arquivos',@write,-> {upload_files(pick_files,folder:@folder)}],[@trash ? 'Arquivos' : 'Lixeira',true,-> {@trash=!@trash;@tool_refreshers['files'].call}]])
      all_files=rows('files');all_folders=rows('folders')
      if !@trash&&!all_folders.empty?
        sizes=all_folders.map{|fd|ids=[fd['id']];loop do;n=all_folders.select{|r|ids.include?(r['parentId'])}.map{|r|r['id']};nextids=(ids+n).uniq;break if nextids==ids;ids=nextids;end;[fd,all_files.select{|f|ids.include?(f['folderId'])}.sum{|f|f['bytes'].to_i}]}
        s.add(small_label(p,'MAIORES PASTAS'),0,Wx::LEFT|Wx::TOP,12);toolbar(p,s,sizes.sort_by{|_,n|-n}.first(3).map{|fd,n|["#{fd['name']} · #{fmt_bytes(n)}",true,-> {@folder=fd['id'];@tool_refreshers['files'].call}]})
      end
      filter=Wx::BoxSizer.new(Wx::HORIZONTAL);search=text(p,'Buscar',@file_query.to_s);search.set_hint('Buscar arquivos…');filter.add(search,1,Wx::EXPAND|Wx::RIGHT,6)
      sort=Wx::Choice.new(p,Wx::ID_ANY,choices:['Nome','Maior tamanho','Mais recentes']);@file_sort||=0;sort.set_selection(@file_sort);filter.add(sort,0,Wx::EXPAND);s.add(filter,0,Wx::EXPAND|Wx::ALL,12)
      sc,v=scroll_rows(p,s)
      redraw=-> {
        v.clear(true);q=search.get_value.downcase
        unless @trash
          all_folders.select{|r|r['parentId'].to_s==@folder&&r['name'].to_s.downcase.include?(q)}.each do |fd|
            b=button(sc,"▱ #{fd['name']}"){@folder=fd['id'];@tool_refreshers['files'].call};v.add(b,0,Wx::EXPAND|Wx::BOTTOM,5)
            b.evt_right_down{|_|show_context(b,{'Renomear'=>-> {f=form('Renomear pasta',[['name','Nome',fd['name'],'']]);mutate('folder',fd.merge(f)) if f},'Mover à lixeira'=>-> {mutate('folder',{'id'=>fd['id']},'delete') if confirm('Mover pasta à lixeira?')}}) if @write}
          end
        end
        fs=rows('files',trash:@trash).select{|r|(@trash||r['folderId'].to_s==@folder)&&r['filename'].to_s.downcase.include?(q)}
        fs=case @file_sort;when 1 then fs.sort_by{|r|-r['bytes'].to_i};when 2 then fs.sort_by{|r|r['createdAt'].to_s}.reverse;else fs.sort_by{|r|r['filename'].to_s.downcase};end
        fs.each do |f|
          separator(sc,v);row=Wx::Panel.new(sc);row.set_background_colour(@bg);hs=Wx::BoxSizer.new(Wx::HORIZONTAL);row.set_sizer(hs)
          lab=colored_label(row,f['filename'].to_s);hs.add(lab,1,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,8);hs.add(small_label(row,fmt_bytes(f['bytes'])),0,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,8)
          commands=if @trash
            {'Restaurar'=>-> {action('file_restore',{'id'=>f['id']})},'Excluir definitivamente'=>-> {action('file_purge',{'id'=>f['id'],'confirm'=>true}) if confirm("Excluir definitivamente #{f['filename']}?")}}
          else
            {'Baixar original'=>-> {save_file(f)},'Mover'=>-> {move_file(f)},'Mover à lixeira'=>-> {action('file_trash',{'id'=>f['id']}) if confirm('Mover à lixeira?')}}
          end
          btn=button(row,@trash ? 'Restaurar' : 'Baixar',enabled:!@trash||@write){@trash ? action('file_restore',{'id'=>f['id']}) : save_file(f)};hs.add(btn,0,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,5)
          [row,lab].each{|w|w.evt_right_down{|_|show_context(row,@write ? commands : {'Baixar original'=>-> {save_file(f)}})};w.evt_left_dclick{|_|save_file(f) unless @trash}}
          v.add(row,0,Wx::EXPAND)
        end
        sc.layout;sc.fit_inside
      }
      search.evt_text(search.get_id){|_|@file_query=search.get_value;redraw.call};sort.evt_choice(sort.get_id){|_|@file_sort=sort.get_selection;redraw.call}
      sc.set_drop_target(WorkspaceFrame::FileDrop.new(->(paths){upload_files(paths,folder:@folder)})) if @write&&!@trash
      redraw.call
    end
  end
end
WorkspaceNative::WorkspaceFrame.prepend(WorkspaceNative::OrganizationWorkspace)
