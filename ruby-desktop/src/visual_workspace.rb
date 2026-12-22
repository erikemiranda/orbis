# frozen_string_literal: true
# Native wxWidgets layout and drawing. No HTML engine, browser or WebView.
module WorkspaceNative
  class FlatButton < Wx::Panel
    def initialize(parent,label,fg,bg,line,font,primary:false,enabled:true,handler:nil)
      super(parent,Wx::ID_ANY,style:Wx::BORDER_NONE|Wx::TAB_TRAVERSAL)
      @label=label;@fg=fg;@bg=bg;@line=line;@font=font;@active=enabled;@primary=primary;@handler=handler;@hover=false
      set_background_colour(bg);set_cursor(Wx::Cursor.new(enabled ? Wx::CURSOR_HAND : Wx::CURSOR_ARROW))
      set_min_size([[label.length*8+22,38].max,32])
      evt_paint do
        paint do |dc|
          dc.set_background(Wx::Brush.new(@bg));dc.clear
          fill=@primary&&@active ? @fg : (@hover&&@active ? @line : @bg)
          dc.set_brush(Wx::Brush.new(fill));dc.set_pen(Wx::Pen.new(@active ? @line : Wx::Colour.new('#333333')))
          w,h=get_client_size.width,get_client_size.height
          dc.draw_rounded_rectangle(0,0,w-1,h-1,3)
          dc.set_font(@font);dc.set_text_foreground(@primary&&@active ? @bg : (@active ? @fg : Wx::Colour.new('#777777')))
          tw,th=dc.get_text_extent(@label);dc.draw_text(@label,[(w-tw)/2,4].max,[(h-th)/2,2].max)
        end
      end
      evt_enter_window{|e|@hover=true;refresh;e.skip};evt_leave_window{|e|@hover=false;refresh;e.skip}
      evt_left_up{|_|@handler.call if @active}
      evt_key_down{|e|if [Wx::K_SPACE,Wx::K_RETURN].include?(e.get_key_code)&&@active;@handler.call;else;e.skip;end}
    end
    def enable(value=true);@active=value;refresh;true;end
    def set_foreground_colour(c);@fg=c;refresh;true;end
    def enabled?;@active;end
  end
  module VisualWorkspace
    SECTIONS={
      'home'=>['ESPAÇO DE TRABALHO','Seu espaço de trabalho.','Organize ideias, projetos e referências num único plano.'],
      'tasks'=>['ORGANIZAÇÃO / LISTAS','Tarefas.','Prazos, prioridades, projetos e próximos passos.'],
      'notes'=>['CONHECIMENTO / ESCRITA','Notas.','Registre ideias, referências e conexões.'],
      'kanban'=>['ORGANIZAÇÃO / FLUXO','Kanban.','Organize os cartões e arraste entre as etapas.'],
      'calendar'=>['ORGANIZAÇÃO / TEMPO','Calendário.','Compromissos, prazos e eventos.'],
      'timeline'=>['ORGANIZAÇÃO / PRAZOS','Cronograma.','Planeje as tarefas ao longo do tempo.'],
      'chat'=>['COMUNICAÇÃO / CAIXA DE ENTRADA','Chat.','Seu fluxo privado entre dispositivos: texto, áudios e arquivos originais.'],
      'files'=>['ARMAZENAMENTO / DOCUMENTOS','Arquivos.','Organize os seus arquivos originais.'],
      'graph'=>['CONHECIMENTO / CONEXÕES','Rede de notas.','Explore as relações entre suas ideias.'],
      'boards'=>['CRIAÇÃO / REFERÊNCIAS','Referências.','Um espaço visual para organizar inspirações.'],
      'ai'=>['ASSISTENTE / OPCIONAL','IA opcional.','Use seus documentos como contexto quando desejar.'],
      'team'=>['EQUIPE / COLABORAÇÃO','Equipes.','Pessoas, convites e permissões.'],
      'manager'=>['EQUIPE / INDICADORES','Gestão.','Acompanhe o andamento e os resultados.']
    }.freeze
    def button(parent,label,opts={},enabled:true,&handler)
      enabled=opts[:enabled] if opts.key?(:enabled)
      # Native button semantics retained where dialogs expect Wx button events.
      FlatButton.new(parent,label,@fg,@bg,@line,get_font,primary:label.start_with?('+ ','Salvar','Enviar'),enabled:enabled,handler:-> {guarded(&handler)})
    end
    def small_label(p,text,color=nil,points:9)
      l=colored_label(p,text);l.set_font(Wx::Font.new(points,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face));l.set_foreground_colour(color||Wx::Colour.new(@brand=='Mirandesk' ? '#999999' : '#b6c4c9'));l
    end
    def sidebar_footer(s)
      @storage_label=small_label(@sidebar,'Armazenamento',points:9);s.add(@storage_label,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,20)
      storage=@session['storage']||{};free=(storage['freeBytes'].to_f/1073741824).round(1)
      gauge=Wx::Gauge.new(@sidebar,Wx::ID_ANY,100);gauge.set_min_size([-1,4]);used=storage['usedBytes'].to_f;total=used+storage['freeBytes'].to_f;gauge.set_value(total>0 ? (used/total*100).round.clamp(0,100) : 0);s.add(gauge,0,Wx::EXPAND|Wx::ALL,20)
      s.add(small_label(@sidebar,"#{free} GiB livres",points:8),0,Wx::LEFT|Wx::BOTTOM,20)
      s.add(button(@sidebar,'Configurações ⚙'){settings},0,Wx::EXPAND|Wx::ALL,12)
    end
    def layout_changed
      count=@layout_model.leaves.size
      if @last_visual_count&&((count==1)!=(@last_visual_count==1))&&!@notes_dirty&&!@voice
        refresh_tools
      end
      @last_visual_count=count
    end
    def wrap_sizer
      Wx::WrapSizer.new(Wx::HORIZONTAL,0)
    end
    def toolbar(p,s,labels)
      bar=wrap_sizer
      labels.each{|label,enabled,callback|bar.add(button(p,label,enabled:enabled,&callback),0,Wx::RIGHT|Wx::BOTTOM,6)}
      s.add(bar,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::TOP,12)
    end
    def build_tool(view,parent)
      mount_tool(view,parent) do |p,s|
        if @space.empty?
          s.add(colored_label(p,'Selecione ou crie um espaço.'),0,Wx::ALL,12);next
        end
        # In docked panes the window title is already visible; preserve work area.
        if @layout_model.leaves.size==1
          eyebrow,title,subtitle=SECTIONS.fetch(view)
          s.add(small_label(p,eyebrow,points:8),0,Wx::LEFT|Wx::TOP,24)
          h=colored_label(p,title,large:true);h.set_font(Wx::Font.new(27,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face))
          h.set_min_size([240,46]);s.add(h,0,Wx::EXPAND|Wx::LEFT|Wx::TOP|Wx::BOTTOM,10)
          s.add(small_label(p,subtitle,points:10),0,Wx::LEFT|Wx::BOTTOM,24)
        end
        public_send(view,p,s)
      end
    end
    def scroll_rows(p,s)
      sc=Wx::ScrolledWindow.new(p,Wx::ID_ANY,style:Wx::VSCROLL|Wx::BORDER_NONE);sc.set_background_colour(@bg);sc.set_scroll_rate(0,12)
      v=Wx::BoxSizer.new(Wx::VERTICAL);sc.set_sizer(v);s.add(sc,1,Wx::EXPAND|Wx::ALL,12);[sc,v]
    end
    def separator(p,s)
      line=Wx::Panel.new(p);line.set_background_colour(@line);line.set_min_size([-1,1]);s.add(line,0,Wx::EXPAND)
    end
    def show_context(p,commands)
      return if commands.empty?
      menu=Wx::Menu.new;commands.each{|title,fn|id=next_id;menu.append(id,title);evt_menu(id){guarded(&fn)}}
      p.popup_menu(menu)
    ensure;menu&.destroy;end
    def task_commands(r)
      return {} unless @write
      {'Editar'=>-> {edit_task(r)},(r['status']=='done' ? 'Reabrir' : 'Concluir')=>-> {r['status']=='done' ? mutate('task',r.merge('status'=>'todo')) : action('task_complete',{'id'=>r['id']})},'Prioridade alta'=>-> {mutate('task',r.merge('priority'=>'high'))},'Criar subtarefa'=>-> {edit_task({'id'=>uid,'title'=>'','status'=>'todo','priority'=>'normal','recurrence'=>'none','parentId'=>r['id']})},'Duplicar'=>-> {mutate('task',r.merge('id'=>uid,'title'=>r['title']+' (cópia)','status'=>'todo'))},'Mover à lixeira'=>-> {mutate('task',{'id'=>r['id']},'delete') if confirm('Mover tarefa à lixeira?')}}
    end
    def task_row(parent,v,r,compact:false)
      separator(parent,v)
      row=Wx::Panel.new(parent);row.set_background_colour(@bg);hs=Wx::BoxSizer.new(Wx::HORIZONTAL);row.set_sizer(hs)
      check=Wx::CheckBox.new(row,Wx::ID_ANY,'');check.set_value(r['status']=='done');check.enable(@write)
      check.evt_checkbox(check.get_id){|_|if check.get_value;action('task_complete',{'id'=>r['id']});else;mutate('task',r.merge('status'=>'todo'));end}
      hs.add(check,0,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,8)
      center=Wx::BoxSizer.new(Wx::VERTICAL);title=colored_label(row,r['title'].to_s);center.add(title,0,Wx::EXPAND|Wx::BOTTOM,4)
      note=item('notes',r['noteId']);meta=[r['project'],r['dueDate'].to_s.empty? ? nil : "Prazo #{r['dueDate']} #{r['dueTime']}",note ? "Nota: #{note['title']}" : nil].compact.reject(&:empty?).join(' · ')
      center.add(small_label(row,meta),0,Wx::EXPAND);hs.add(center,1,Wx::ALIGN_CENTER_VERTICAL|Wx::TOP|Wx::BOTTOM,10)
      badges=Wx::BoxSizer.new(Wx::VERTICAL)
      badges.add(small_label(row,WorkspaceFrame::PRIORITIES[r['priority']]||'Normal',points:8),0,Wx::ALIGN_RIGHT|Wx::BOTTOM,3)
      badges.add(small_label(row,WorkspaceFrame::TASK_STATUS[r['status']]||r['status'].to_s,points:8),0,Wx::ALIGN_RIGHT)
      hs.add(badges,0,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,5)
      hs.add(button(row,'Editar',enabled:@write){edit_task(r)},0,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,6)
      [row,title].each{|w|w.evt_right_down{|_|show_context(row,task_commands(r))};w.evt_left_dclick{|_|edit_task(r) if @write}}
      v.add(row,0,Wx::EXPAND);row
    end
    def tasks(p,s)
      toolbar(p,s,[['+ Nova tarefa',@write,-> {edit_task}]])
      filters=Wx::BoxSizer.new(Wx::HORIZONTAL);search=text(p,'Buscar tarefas',@task_query.to_s)
      search.set_hint('Buscar tarefas ou projetos…')
      filters.add(search,1,Wx::EXPAND|Wx::RIGHT,6)
      opts={'all'=>'Todas','open'=>'Pendentes','todo'=>'A fazer','doing'=>'Em andamento','done'=>'Concluídas','high'=>'Prioridade alta'}
      choice=Wx::Choice.new(p,Wx::ID_ANY,choices:opts.values);choice.set_selection(opts.keys.index(@tasks_filter)||0);filters.add(choice,0,Wx::EXPAND)
      s.add(filters,0,Wx::EXPAND|Wx::ALL,12);sc,v=scroll_rows(p,s)
      render=proc do
        v.clear(true);q=search.get_value.downcase
        rs=rows('tasks').select{|r|([r['title'],r['project'],r['description']].join(' ').downcase.include?(q))&&case @tasks_filter;when 'all' then true;when 'open' then r['status']!='done';when 'high' then r['priority']=='high';else r['status']==@tasks_filter;end}
        rs.sort_by{|r|[r['status']=='done' ? 1 : 0,r['dueDate'].to_s.empty? ? '9999' : r['dueDate'].to_s]}.each{|r|task_row(sc,v,r)}
        v.add(small_label(sc,'Nenhuma tarefa encontrada.'),0,Wx::ALL,12) if rs.empty?
        sc.layout;sc.fit_inside
      end
      search.evt_text(search.get_id){|_|@task_query=search.get_value;render.call}
      choice.evt_choice(choice.get_id){|_|@tasks_filter=opts.keys[choice.get_selection];render.call};render.call
    end
    def kanban(p,s)
      cols=Array(@state['kanbanColumns']);cols=WorkspaceFrame::TASK_STATUS.map{|id,title|{'id'=>id,'title'=>title,'kind'=>id}} if cols.empty?
      toolbar(p,s,[['+ Cartão',@write,-> {edit_task}],['Configurar colunas',@api.orbis?&&@is_owner,-> {edit_columns(cols)}]])
      sc=Wx::ScrolledWindow.new(p,Wx::ID_ANY,style:Wx::HSCROLL|Wx::VSCROLL|Wx::BORDER_NONE);sc.set_background_colour(@bg);sc.set_scroll_rate(12,12);hs=Wx::BoxSizer.new(Wx::HORIZONTAL);sc.set_sizer(hs);targets={};@kanban_debug_targets=targets;@kanban_debug_cards={}
      drag=nil
      cols.each do |c|
        column=Wx::Panel.new(sc);column.set_background_colour(@surface);column.set_min_size([200,240]);targets[c['id']]=column
        cs=Wx::BoxSizer.new(Wx::VERTICAL);column.set_sizer(cs)
        rs=rows('tasks').select{|t|(t['kanbanColumnId']||t['status'])==c['id']}
        label=colored_label(column,c['title']);cs.add(label,0,Wx::ALL,12);cs.add(small_label(column,"#{rs.size} cartões"),0,Wx::LEFT|Wx::BOTTOM,12)
        rs.each do |t|
          card=Wx::Panel.new(column);card.set_background_colour(@bg);card.set_min_size([-1,66]);@kanban_debug_cards[t['id']]=card
          card.evt_paint do
            card.paint do |dc|
              dc.set_background(Wx::Brush.new(@bg));dc.clear;dc.set_pen(Wx::Pen.new(@line));dc.set_brush(Wx::Brush.new(@bg));dc.draw_rounded_rectangle(0,0,card.get_client_size.width-1,card.get_client_size.height-1,3)
              dc.set_font(get_font);dc.set_text_foreground(@fg);dc.draw_text(t['title'].to_s,10,10)
              dc.set_font(Wx::Font.new(8,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face));dc.set_text_foreground(Wx::Colour.new('#999999'));dc.draw_text([WorkspaceFrame::PRIORITIES[t['priority']],t['dueDate'],t['project']].compact.reject(&:empty?).join(' · '),10,39)
            end
          end
          card.set_cursor(Wx::Cursor.new(Wx::CURSOR_HAND));card.evt_left_dclick{|_|edit_task(t) if @write}
          card.evt_right_down{|_|show_context(card,task_commands(t).merge(cols.to_h{|dest|["Mover → #{dest['title']}",-> {move_task(t,dest)}]})) if @write}
          if @write
            card.evt_left_down do |_|
              drag={source:card,task:t,start:Wx.get_mouse_position};@canvas_drag=true;card.capture_mouse unless card.has_capture?
            end
            card.evt_motion do |e|
              if drag&&drag[:source]==card&&e.left_is_down
                pos=Wx.get_mouse_position;drag[:moved]||=(pos.x-drag[:start].x).abs+(pos.y-drag[:start].y).abs>7
                targets.each_value{|col|r=col.get_screen_rect;col.set_background_colour(pos.x.between?(r.x,r.x+r.width)&&pos.y.between?(r.y,r.y+r.height) ? @line : @surface);col.refresh}
              end
              e.skip
            end
            card.evt_left_up do |_|
              if drag&&drag[:source]==card
                pos=Wx.get_mouse_position;info=drag;drag=nil;@canvas_drag=false;card.release_mouse if card.has_capture?
                targets.each_value{|col|col.set_background_colour(@surface);col.refresh}
                dest=cols.find{|d|r=targets[d['id']].get_screen_rect;pos.x.between?(r.x,r.x+r.width)&&pos.y.between?(r.y,r.y+r.height)}
                move_task(t,dest) if info[:moved]&&dest&&dest['id']!=c['id']
              end
            end
            card.evt_mouse_capture_lost{|_|drag=nil;@canvas_drag=false} if card.respond_to?(:evt_mouse_capture_lost)
          end
          cs.add(card,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,8)
        end
        cs.add(button(column,'+ Cartão',enabled:@write){edit_task({'id'=>uid,'title'=>'','status'=>c['kind'],'kanbanColumnId'=>c['id'],'priority'=>'normal','recurrence'=>'none'})},0,Wx::EXPAND|Wx::ALL,8);cs.add_stretch_spacer
        hs.add(column,1,Wx::EXPAND|Wx::ALL,5)
      end
      sc.fit_inside;s.add(sc,1,Wx::EXPAND|Wx::ALL,10);call_after{write_debug} if @debug_file
    end
    def notes(p,s)
      toolbar(p,s,[['Rede de notas',true,-> {navigate('graph')}],['+ Nova nota',@write,-> {new_note}],['Lixeira',true,-> {if allowed_to_change?;@notes_trash=!@notes_trash;@tool_refreshers['notes'].call;end}]])
      records=rows('notes',trash:!!@notes_trash)
      @selected_note=records.first&.fetch('id',nil) unless records.any?{|r|r['id']==@selected_note}
      docked=@layout_model.leaves.size>1
      wrap=Wx::BoxSizer.new(docked ? Wx::VERTICAL : Wx::HORIZONTAL)
      left=Wx::Panel.new(p);left.set_background_colour(@bg);ls=Wx::BoxSizer.new(docked ? Wx::HORIZONTAL : Wx::VERTICAL);left.set_sizer(ls)
      search=text(left,'',@notes_query.to_s);search.set_hint('Buscar notas…');search.set_min_size(docked ? [160,32] : [190,32]);ls.add(search,0,(docked ? Wx::ALIGN_TOP : Wx::EXPAND)|Wx::ALL,6)
      listp=Wx::ScrolledWindow.new(left,Wx::ID_ANY,style:Wx::VSCROLL|Wx::BORDER_NONE);listp.set_background_colour(@bg);listp.set_scroll_rate(0,12)
      listp.set_min_size(docked ? [180,96] : [205,-1])
      lv=Wx::BoxSizer.new(Wx::VERTICAL);listp.set_sizer(lv);ls.add(listp,1,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,6)
      select_note=->(r){if allowed_to_change?;@selected_note=r['id'];@tool_refreshers['notes'].call;end}
      redraw=proc do
        lv.clear(true)
        records.select{|r|[r['title'],r['body']].join(' ').downcase.include?(search.get_value.downcase)}.sort_by{|r|r['updatedAt'].to_s}.reverse.each do |r|
          c=Wx::Panel.new(listp);c.set_background_colour(r['id']==@selected_note ? @surface : @bg);cv=Wx::BoxSizer.new(Wx::VERTICAL);c.set_sizer(cv)
          title=colored_label(c,r['title'].to_s);date=small_label(c,r['updatedAt'].to_s[0,10],points:8)
          cv.add(title,0,Wx::EXPAND|Wx::LEFT|Wx::TOP,6);cv.add(date,0,Wx::ALL,6);separator(c,cv)
          [c,title,date].each{|w|w.set_cursor(Wx::Cursor.new(Wx::CURSOR_HAND));w.evt_left_up{|_|if @notes_trash;mutate('note',{'id'=>r['id']},'restore') if @write&&confirm('Restaurar esta nota?');else;select_note.call(r);end};w.evt_right_down{|_|show_context(c,@notes_trash ? {'Restaurar'=>-> {mutate('note',{'id'=>r['id']},'restore')}} : {'Abrir'=>-> {select_note.call(r)},'Duplicar'=>-> {mutate('note',r.slice('title','body','links').merge('id'=>uid))},'Mover à lixeira'=>-> {mutate('note',{'id'=>r['id']},'delete') if @write&&confirm('Mover à lixeira?')}})}}
          lv.add(c,0,Wx::EXPAND)
        end
        listp.fit_inside;listp.layout
      end
      search.evt_text(search.get_id){|_|@notes_query=search.get_value;redraw.call};redraw.call
      wrap.add(left,docked ? 0 : 0,Wx::EXPAND|Wx::ALL,6)
      if @notes_trash;s.add(wrap,1,Wx::EXPAND);return;end
      n=item('notes',@selected_note)
      if n
        right=Wx::Panel.new(p);right.set_background_colour(@bg);rs=Wx::BoxSizer.new(Wx::VERTICAL);right.set_sizer(rs)
        title=text(right,'Título',n['title']);title.set_font(Wx::Font.new(18,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face));title.set_min_size([-1,40])
        body=text(right,'Texto',n['body'],multi:true);body.set_min_size([-1,35]);body.set_hint('Escreva em Markdown. Use [[Nome da nota]] para vincular.')
        title.enable(@write);body.enable(@write)
        rs.add(title,0,Wx::EXPAND|Wx::ALL,5);separator(right,rs)
        links=Array(n['links']).dup;previewing=false
        preview=Wx::TextCtrl.new(right,Wx::ID_ANY,'',style:Wx::TE_MULTILINE|Wx::TE_READONLY|Wx::TE_RICH2);preview.set_background_colour(@bg);preview.set_foreground_colour(@fg);preview.set_font(get_font);preview.hide
        status=small_label(right,'Salvo',points:8)
        mark=-> {@notes_dirty=true;status.set_label('● Não salvo')}
        title.evt_text(title.get_id){|_|mark.call};body.evt_text(body.get_id){|_|mark.call}
        save=-> {found=body.get_value.scan(/\[\[([^\]]+)\]\]/).flatten.filter_map{|name|records.find{|x|x['title'].to_s.casecmp?(name.strip)||x['id']==name}&.fetch('id',nil)};mutate('note',n.merge('title'=>title.get_value,'body'=>body.get_value,'links'=>(links+found).uniq))}
        actions=wrap_sizer
        actions.add(button(right,'Visualizar'){previewing=!previewing;if previewing;render_markdown(preview,body.get_value);end;body.show(!previewing);preview.show(previewing);right.layout},0,Wx::ALL,3)
        actions.add(button(right,'Salvar',enabled:@write){save.call},0,Wx::ALL,3)
        actions.add(status,0,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,4)
        actions.add(button(right,'Vincular nota',enabled:@write){others=records.reject{|r|r['id']==n['id']||links.include?(r['id'])};unless others.empty?;names=others.map{|r|r['title']+' · '+r['id'][0,5]};f=form('Vincular nota',[['target','Nota relacionada',names.first,names]]);if f;links<<others[names.index(f['target'])]['id'];mark.call;save.call;end;end},0,Wx::ALL,3)
        if docked&&!links.empty?;actions.add(button(right,'↗ Vínculos'){show_context(right,links.filter_map{|id|rel=item('notes',id);rel ? [rel['title'],-> {select_note.call(rel)}] : nil}.to_h)},0,Wx::ALL,3);end
        actions.add(button(right,'Lixeira',enabled:@write){if confirm('Mover esta nota para a lixeira?');@notes_dirty=false;mutate('note',{'id'=>n['id']},'delete');end},0,Wx::ALL,3)
        rs.add(actions,0,Wx::EXPAND);rs.add(body,1,Wx::EXPAND|Wx::ALL,6);rs.add(preview,1,Wx::EXPAND|Wx::ALL,6)
        linked=links.filter_map{|id|item('notes',id)}
        unless linked.empty?||docked
          toolbar(right,rs,linked.map{|rel|["↗ #{rel['title']}",true,-> {select_note.call(rel)}]})
        end
        backlinks=records.select{|x|Array(x['links']).include?(n['id'])};unless backlinks.empty?||docked;rs.add(small_label(right,'REFERÊNCIAS RECEBIDAS'),0,Wx::ALL,5);toolbar(right,rs,backlinks.map{|r|[r['title'],true,-> {select_note.call(r)}]});end
        [title,body].each{|w|w.evt_key_down{|e|if e.control_down&&e.get_key_code==83&&@write;save.call;else;e.skip;end}}
        wrap.add(right,1,Wx::EXPAND|Wx::ALL,6)
      end
      s.add(wrap,1,Wx::EXPAND|Wx::ALL,5)
    end
    def render_markdown(ctrl,source)
      out=source.lines.map do |line|
        line.sub(/\A#+\s+/,'').sub(/\A\s*[-*+]\s+/,'• ').gsub(/\*\*([^*]+)\*\*/,'\1').gsub(/`([^`]+)`/,'\1').gsub(/\[\[([^\]]+)\]\]/,'↗ \1')
      end.join
      ctrl.change_value(out)
    end
    MONTHS=%w[janeiro fevereiro março abril maio junho julho agosto setembro outubro novembro dezembro].freeze
    def calendar(p,s)
      @calendar_mode||='month'
      toolbar(p,s,[['+ Evento',@write,-> {edit_event}],['‹',true,-> {calendar_move(-1)}],['Hoje',true,-> {@calendar=Date.today;@tool_refreshers['calendar'].call}],['›',true,-> {calendar_move(1)}]])
      header=Wx::BoxSizer.new(Wx::HORIZONTAL);header.add(colored_label(p,"#{MONTHS[@calendar.month-1]} de #{@calendar.year}"),1,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,6);header.add(button(p,@calendar.strftime('%d/%m/%Y')){f=form('Ir para data',[['date','Data (AAAA-MM-DD)',@calendar.to_s,'']]);if f;@calendar=Date.iso8601(f['date']);@tool_refreshers['calendar'].call;end},0,Wx::ALL,4)
      selector=Wx::Choice.new(p,Wx::ID_ANY,choices:%w[Dia Semana Mês]);selector.set_selection(%w[day week month].index(@calendar_mode));selector.evt_choice(selector.get_id){|_|@calendar_mode=%w[day week month][selector.get_selection];@tool_refreshers['calendar'].call};header.add(selector,0,Wx::ALL,6);s.add(header,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,12)
      canvas=Wx::Panel.new(p);canvas.set_background_colour(@bg)
      first=Date.new(@calendar.year,@calendar.month,1)
      start=@calendar_mode=='month' ? first-first.wday : (@calendar_mode=='week' ? @calendar-@calendar.wday : @calendar)
      columns=@calendar_mode=='day' ? 1 : 7;weeks=@calendar_mode=='month' ? 6 : 1
      days=Array.new(columns*weeks){|i|start+i}
      entries=days.to_h{|day|[day,rows('events').select{|e|e['start'].to_s[0,10]<=day.to_s&&day.to_s<=e['end'].to_s[0,10]}.map{|e|['event',e]}+rows('tasks').select{|t|t['dueDate']==day.to_s||t['startDate']==day.to_s}.map{|t|['task',t]}]}
      hit=[]
      canvas.evt_paint do
        canvas.paint do |dc|
          dc.set_background(Wx::Brush.new(@bg));dc.clear;dc.set_font(Wx::Font.new(8,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face));dc.set_pen(Wx::Pen.new(@line));hit.clear
          w=canvas.get_client_size.width;h=canvas.get_client_size.height;cw=w.to_f/columns;ch=[(h-25).to_f/weeks,20].max
          columns.times{|i|dc.set_text_foreground(@fg);dc.draw_text(columns==1 ? @calendar.to_s : %w[DOM SEG TER QUA QUI SEX SÁB][i],(i*cw+6).to_i,5)}
          days.each_with_index do |day,i|
            x=(i%columns*cw).to_i;y=(25+i/columns*ch).to_i;ww=[cw.to_i,1].max;hh=ch.to_i
            dc.set_brush(Wx::Brush.new(day==@calendar ? @surface : @bg));dc.set_pen(Wx::Pen.new(day==@calendar ? @fg : @line));dc.draw_rectangle(x,y,ww,hh)
            dc.set_text_foreground(day.month==@calendar.month ? @fg : Wx::Colour.new('#777777'));dc.draw_text(day.day.to_s,x+5,y+3);dc.draw_text('+',x+ww-13,y+4) if @write
            hit<<[x,y,ww,hh,day,nil,nil]
            entries[day].each_with_index do |(type,e),j|
              yy=y+15+j*15;break if yy+14>y+hh
              dc.set_pen(Wx::TRANSPARENT_PEN);dc.set_brush(Wx::Brush.new(@line));dc.draw_rectangle(x+3,yy,[ww-6,1].max,13);dc.set_text_foreground(@fg)
              max=[(ww-12)/6,1].max;label=(type=='task' ? '▫ ' : '')+e['title'].to_s;dc.draw_text(label.length>max ? label[0,max-1]+'…' : label,x+5,yy+1)
              hit<<[x+3,yy,ww-6,15,day,type,e]
            end
          end
        end
      end
      canvas.evt_size{|e|canvas.refresh;e.skip}
      clicked=->(e){hit.reverse.find{|x,y,w,h,*_|e.x.between?(x,x+w)&&e.y.between?(y,y+h)}}
      canvas.evt_left_up do |e|
        target=clicked.call(e);next unless target
        x,y,w,h,day,type,record=target;@calendar=day
        if type=='event';edit_event(record) if @write
        elsif type=='task';edit_task(record) if @write
        elsif e.x>=x+w-19&&@write;edit_event
        else;canvas.refresh;end
      end
      canvas.evt_right_down do |e|
        target=clicked.call(e);next unless target;@calendar=target[4]
        show_context(canvas,{'+ Evento'=>-> {edit_event},'+ Tarefa'=>-> {edit_task({'id'=>uid,'title'=>'','status'=>'todo','priority'=>'normal','recurrence'=>'none','dueDate'=>@calendar.to_s})}}) if @write
      end
      s.add(canvas,1,Wx::EXPAND|Wx::ALL,12)
    end
    def calendar_move(delta)
      @calendar=case @calendar_mode;when 'day' then @calendar+delta;when 'week' then @calendar+7*delta;else delta>0 ? @calendar>>1 : @calendar<<1;end
      @tool_refreshers['calendar'].call
    end
    def home(p,s)
      toolbar(p,s,[['+ Tarefa',@write,-> {edit_task}],['+ Nota',@write,-> {new_note}],['Sincronizar',true,-> {refresh_state(true)}]])
      sc,v=scroll_rows(p,s)
      counts=[['A FAZER',rows('tasks').count{|r|r['status']!='done'},'Tarefas em aberto','tasks'],['PRAZOS PRÓXIMOS',rows('tasks').count{|r|r['status']!='done'&&!r['dueDate'].to_s.empty?&&r['dueDate']<=Date.today.to_s},'Até hoje, inclusive','calendar'],['NOTAS',rows('notes').size,'Ideias e documentos','notes'],['EVENTOS',rows('events').size,'No calendário','calendar'],['ARQUIVOS',rows('files').size,'Originais no espaço','files'],['REFERÊNCIAS',rows('boards').size,'Quadros visuais','boards'],['MENSAGENS',rows('messages').size,'Entre seus dispositivos','chat']]
      grid=Wx::GridSizer.new(2,8,8)
      counts.each do |name,count,desc,view|
        c=Wx::Panel.new(sc);c.set_background_colour(@surface);cs=Wx::BoxSizer.new(Wx::VERTICAL);c.set_sizer(cs)
        cs.add(small_label(c,name,points:8),0,Wx::ALL,12);num=colored_label(c,count.to_s,large:true);num.set_font(Wx::Font.new(26,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face));num.set_min_size([80,46]);cs.add(num,0,Wx::EXPAND|Wx::LEFT|Wx::BOTTOM,12);cs.add(small_label(c,desc),0,Wx::LEFT|Wx::BOTTOM,12)
        [c,num].each{|w|w.evt_left_up{|_|navigate(view)}};grid.add(c,1,Wx::EXPAND)
      end
      v.add(grid,0,Wx::EXPAND|Wx::BOTTOM,18);v.add(colored_label(sc,'Próximas tarefas'),0,Wx::BOTTOM,10)
      rows('tasks').select{|r|r['status']!='done'}.sort_by{|r|r['priority']=='high' ? 0 : 1}.first(5).each{|r|task_row(sc,v,r)}
      v.add(colored_label(sc,'Notas recentes'),0,Wx::TOP|Wx::BOTTOM,16)
      rows('notes').last(4).reverse.each{|r|v.add(button(sc,r['title']){@selected_note=r['id'];navigate('notes')},0,Wx::EXPAND|Wx::BOTTOM,4)}
      sc.fit_inside
    end
  end
end
WorkspaceNative::WorkspaceFrame.prepend(WorkspaceNative::VisualWorkspace)
