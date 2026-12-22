# frozen_string_literal: true
require 'date'
require 'time'
require 'securerandom'
require 'tempfile'
require 'fileutils'
require 'wx/core'
require 'wx/grid'
require 'wx/aui'
require_relative 'dock_frame'
require_relative 'api'
require_relative 'voice'
require_relative 'image_cache'
module WorkspaceNative
  class WorkspaceFrame < DockFrame
    TASK_STATUS={'todo'=>'A fazer','doing'=>'Em andamento','done'=>'Concluído'}.freeze
    PRIORITIES={'high'=>'Alta','normal'=>'Normal','low'=>'Baixa'}.freeze
    RECURRENCES=%w[none daily weekly monthly].freeze
    def initialize(api,session,preferences:,debug_file:nil)
      @api=api;@session=session;@space=Array(session['spaces']).first&.fetch('id','')||'';@state={};@revision=-1
      @is_owner=session['role']=='owner';@write=%w[owner write].include?(session['role'])
      @selected_note=nil;@notes_dirty=false;@folder='';@trash=false;@channel='general';@board=nil
      @dirty_forms={};@busy=false;@queue=Queue.new;@images=ImageCache.new(api,@queue);@tasks_filter='all';@calendar=Date.today;@timeline_days=31
      allowed=WorkspaceLayout::VIEWS.reject{|v|v=='manager'&&!(@api.orbis?&&@is_owner)||v=='team'&&!@api.orbis?}
      super(brand:api.orbis? ? 'Orbis' : 'Mirandesk',pref_file:preferences,allowed:allowed,debug_file:debug_file)
      refresh_state(true) unless @space.empty?
      @timer=Wx::Timer.new(self);evt_timer(@timer.get_id){tick};@timer.start(250)
      @last_poll=Time.now
      evt_close {|e|@voice&.cancel;@images&.dispose;e.skip}
    end
    def active_space_name;Array(@session['spaces']).find{|x|x['id']==@space}&.fetch('name','Pessoal')||'Pessoal';end
    def add_sidebar_controls(s)
      @spaces=Wx::Choice.new(@sidebar,Wx::ID_ANY,choices:Array(@session['spaces']).map{|x|x['name']})
      @spaces.set_selection(0) unless @space.empty?;s.add(@spaces,0,Wx::EXPAND|Wx::ALL,7)
      @spaces.evt_choice(@spaces.get_id){|_|index=@spaces.get_selection; switch_space(Array(@session['spaces'])[index]['id']) if index>=0}
      actions=Wx::BoxSizer.new(Wx::HORIZONTAL)
      b=button(@sidebar,'+ Espaço',enabled:@is_owner){new_space};actions.add(b,1,Wx::EXPAND|Wx::ALL,2)
      b=button(@sidebar,'⚙',{enabled:true}){settings};actions.add(b,0,Wx::ALL,2);s.add(actions,0,Wx::EXPAND|Wx::ALL,3)
    end
    def button(parent,label,opts={},enabled:true,&handler)
      enabled=opts[:enabled] if opts.key?(:enabled)
      b=Wx::Button.new(parent,Wx::ID_ANY,label);b.set_background_colour(@surface);b.set_foreground_colour(@fg);b.set_font(get_font);b.enable(enabled)
      b.evt_button(b.get_id){guarded(&handler)}
      b
    end
    def guarded
      yield
    rescue StandardError=>e
      set_status_text(e.message);Wx.message_box(e.message,@brand,Wx::OK|Wx::ICON_WARNING,self)
    end
    def tick
      if @voice&&@voice.elapsed>=NativeVoice::LIMIT;@voice.cancel;@voice=nil;set_status_text('Gravação cancelada: limite de 5 minutos.');end
      until @queue.empty?
        job=@queue.pop(true) rescue nil;guarded(&job) if job
      end
      return if @busy||@notes_dirty||@drag||@voice||@canvas_drag||@space.empty?||!is_active
      if Time.now-@last_poll>4
        @last_poll=Time.now;refresh_state
      end
    end
    def async(label,work,&finished)
      return if @busy
      @busy=true;set_status_text(label)
      Thread.new do
        begin
          value=work.call
          @queue<<proc{@busy=false;finished&.call(value)}
        rescue StandardError=>e
          @queue<<proc{@busy=false;set_status_text(e.message);Wx.message_box(e.message,@brand,Wx::OK|Wx::ICON_WARNING,self)}
        end
      end
    end
    def refresh_state(force=false)
      return if @space.empty?||@busy
      sp=@space
      async('Sincronizando…',-> {@api.request('state',space:sp)}) do |data|
        next unless @space==sp
        changed=force||data['revision']!=@revision
        @state=data;@revision=data['revision'];set_status_text('● Sincronizado')
        refresh_tools if changed&&!@notes_dirty&&!@canvas_drag&&!@drag&&!@voice
      end
    end
    def rows(key,trash:false)
      Array(@state[key]).select{|n|trash ? !n['deletedAt'].to_s.empty? : n['deletedAt'].to_s.empty?}
    end
    def item(key,id);Array(@state[key]).find{|x|x['id']==id};end
    def uid;SecureRandom.hex(16);end
    def mutate(entity,item,operation='upsert',&finished)
      return unless @write
      sp=@space
      async('Salvando…',-> {@api.request('mutate',space:sp,body:{'entity'=>entity,'op'=>operation,'item'=>item})}) do |result|
        @notes_dirty=false if entity=='note';finished&.call(result);refresh_state(true)
      end
    end
    def action(name,body,&finished)
      sp=@space
      async('Sincronizando…',-> {@api.request(name,space:sp,body:body)}) do |result|
        finished&.call(result);refresh_state(true)
      end
    end
    def allowed_to_change?
      return true unless @notes_dirty
      answer=Wx.message_box('A nota tem alterações não salvas. Descartar essas alterações?',@brand,Wx::YES_NO|Wx::NO_DEFAULT|Wx::ICON_QUESTION,self)
      return false unless answer==Wx::YES
      @notes_dirty=false;true
    end
    def close_view(view)
      super
    end
    def confirm(text);Wx.message_box(text,@brand,Wx::YES_NO|Wx::NO_DEFAULT|Wx::ICON_QUESTION,self)==Wx::YES;end
    def text(parent,label,value='',multi:false)
      style=multi ? Wx::TE_MULTILINE : 0
      t=Wx::TextCtrl.new(parent,Wx::ID_ANY,value.to_s,style:style)
      t.set_foreground_colour(@fg);t.set_background_colour(@surface);t.set_font(get_font)
      t.set_min_size([-1,multi ? 125 : 30]);t
    end
    def form(title,fields)
      d=Wx::Dialog.new(self,Wx::ID_ANY,title,size:[560,[150+fields.size*68,700].min],style:Wx::DEFAULT_DIALOG_STYLE|Wx::RESIZE_BORDER)
      d.set_background_colour(@bg);d.set_foreground_colour(@fg)
      outer=Wx::BoxSizer.new(Wx::VERTICAL);sc=Wx::ScrolledWindow.new(d,Wx::ID_ANY,style:Wx::VSCROLL|Wx::BORDER_NONE);sc.set_background_colour(@bg);sc.set_scroll_rate(0,12);s=Wx::BoxSizer.new(Wx::VERTICAL);sc.set_sizer(s);inputs={}
      fields.each do |key,caption,value,kind|
        s.add(colored_label(sc,caption),0,Wx::LEFT|Wx::TOP,12)
        if kind.is_a?(Array)
          w=Wx::Choice.new(sc,Wx::ID_ANY,choices:kind.map(&:to_s));w.set_selection(kind.index(value)||0);inputs[key]=-> {kind[w.get_selection]}
        else
          w=text(sc,caption,value,multi:kind==:multi);inputs[key]=-> {w.get_value}
        end
        s.add(w,0,Wx::EXPAND|Wx::ALL,10)
      end
      sc.fit_inside;outer.add(sc,1,Wx::EXPAND|Wx::ALL,5);outer.add(d.create_button_sizer(Wx::OK|Wx::CANCEL),0,Wx::EXPAND|Wx::ALL,10);d.set_sizer(outer)
      d.show_modal==Wx::ID_OK ? inputs.transform_values(&:call) : nil
    ensure
      d&.destroy
    end
    def new_space
      kinds=@api.orbis? ? %w[personal work project team] : %w[personal work project]
      f=form('Criar espaço',[['name','Nome','',''],['kind','Tipo','personal',kinds]])
      return unless f
      async('Criando espaço…',-> {@api.request('space_create',body:f)}) do |r|
        @session['spaces']<<r['space'];@spaces.append(r['space']['name']);@spaces.set_selection(@session['spaces'].length-1);switch_space(r['space']['id'])
      end
    end
    def switch_space(id)
      return if @busy||@voice||@space==id||!allowed_to_change?
      @images.dispose;@images=ImageCache.new(@api,@queue);@space=id;update_crumb;@state={};@revision=-1;@folder='';@selected_note=nil;@board=nil;@channel='general';@chat_draft='';@chat_files=[];refresh_tools;refresh_state(true)
    end
    def refresh_tools
      (@tool_refreshers||{}).each_value{|pr|pr.call}
    end
    def mount_tool(view,parent,&render)
      panel=Wx::Panel.new(parent);panel.set_background_colour(@bg)
      panel.set_sizer(Wx::BoxSizer.new(Wx::VERTICAL))
      @tool_refreshers||={}
      @tool_refreshers[view]=proc do
        next if panel.being_deleted?
        s=panel.get_sizer;s.clear(true);render.call(panel,s);panel.layout
      end
      @tool_refreshers[view].call
      panel
    end
    def toolbar(p,s,labels)
      bar=Wx::BoxSizer.new(Wx::HORIZONTAL)
      labels.each{|label,enabled,callback|bar.add(button(p,label,enabled:enabled,&callback),0,Wx::ALL,3)}
      s.add(bar,0,Wx::EXPAND|Wx::ALL,3)
    end
    def list(p,s,key,columns,records,commands={},select=nil)
      l=Wx::ListCtrl.new(p,Wx::ID_ANY,style:Wx::LC_REPORT|Wx::LC_SINGLE_SEL|Wx::BORDER_SIMPLE)
      l.set_background_colour(@surface);l.set_text_colour(@fg);l.set_font(get_font);l.set_header_attr(Wx::ItemAttr.new(@fg,@surface,get_font))
      columns.each_with_index{|(label,width,_fn),i|l.insert_column(i,label,Wx::LIST_FORMAT_LEFT,width)}
      records.each_with_index do |r,i|
        idx=l.insert_item(i,columns.first[2].call(r).to_s)
        columns.each_with_index{|(_,_,fn),j|l.set_item(idx,j,fn.call(r).to_s) if j>0}
      end
      l.evt_list_item_activated(l.get_id){|e|guarded{select&.call(records[e.get_index])}}
      l.evt_list_item_right_click(l.get_id) do |e|
        r=records[e.get_index];next unless r
        menu=Wx::Menu.new
        commands.each{|label,cb|id=next_id;menu.append(id,label);evt_menu(id){guarded{cb.call(r)}}}
        l.popup_menu(menu) unless commands.empty?;menu.destroy
      end
      s.add(l,1,Wx::EXPAND|Wx::ALL,4);l
    end
    def build_tool(view,parent)
      mount_tool(view,parent) do |p,s|
        s.add(colored_label(p,LABELS[view],large:true),0,Wx::ALL,9)
        if @space.empty?;s.add(colored_label(p,'Selecione ou crie um espaço.'),0,Wx::ALL,5);next;end
        case view
        when 'home' then home(p,s)
        when 'notes' then notes(p,s)
        when 'tasks' then tasks(p,s)
        when 'kanban' then kanban(p,s)
        when 'calendar' then calendar(p,s)
        when 'timeline' then timeline(p,s)
        when 'chat' then chat(p,s)
        when 'files' then files(p,s)
        when 'graph' then graph(p,s)
        when 'boards' then boards(p,s)
        when 'team' then team(p,s)
        when 'manager' then manager(p,s)
        when 'ai' then ai(p,s)
        end
      end
    end
    def home(p,s)
      counts={'Tarefas'=>rows('tasks').count{|x|x['status']!='done'},'Notas'=>rows('notes').size,'Eventos'=>rows('events').size,'Arquivos'=>rows('files').size,'Mensagens'=>rows('messages').size}
      counts.each{|k,v|s.add(colored_label(p,"#{k}: #{v}"),0,Wx::ALL,10)}
      toolbar(p,s,[['+ Tarefa',@write,-> {edit_task}],['+ Nota',@write,-> {new_note}],['Sincronizar',true,-> {refresh_state(true)}]])
      s.add(colored_label(p,'Tarefas pendentes'),0,Wx::ALL,8)
      list(p,s,'tasks',[['Tarefa',260,->(r){r['title']}],['Prazo',110,->(r){r['dueDate']}]],rows('tasks').select{|r|r['status']!='done'},{'Editar'=>->(r){edit_task(r)}},->(r){edit_task(r)})
    end
    def new_note
      f=form('Nova nota',[['title','Título','',''],['body','Texto','',:multi]])
      if f;f['id']=uid;f['links']=[];mutate('note',f){|r|@selected_note=r.dig('item','id')};end
    end
    def note_form(n)
      f=form('Editar nota',[['title','Título',n['title'],''],['body','Texto',n['body'],:multi],['links','IDs de notas relacionadas (separados por vírgula)',Array(n['links']).join(', '),'']])
      return unless f
      f['links']=f['links'].split(',').map(&:strip).reject(&:empty?);mutate('note',n.merge(f))
    end
    def notes(p,s)
      toolbar(p,s,[['+ Nota',@write,-> {new_note}],['Lixeira',true,-> {if allowed_to_change?;@notes_trash=!@notes_trash;@tool_refreshers['notes'].call;end}]])
      search=text(p,'','');s.add(search,0,Wx::EXPAND|Wx::ALL,5)
      records=rows('notes',trash:!!@notes_trash)
      if @notes_trash
        list(p,s,'notes',[['Título',280,->(r){r['title']}]],records,{'Restaurar'=>->(r){mutate('note',{'id'=>r['id']},'restore')}})
        return
      end
      @selected_note=records.first&.fetch('id',nil) unless records.any?{|r|r['id']==@selected_note}
      splitter=Wx::SplitterWindow.new(p,Wx::ID_ANY,style:Wx::SP_LIVE_UPDATE|Wx::SP_3DSASH)
      left=Wx::Panel.new(splitter);right=Wx::Panel.new(splitter);ls=Wx::BoxSizer.new(Wx::VERTICAL);rs=Wx::BoxSizer.new(Wx::VERTICAL);left.set_sizer(ls);right.set_sizer(rs)
      cmd={'Abrir'=>->(r){if allowed_to_change?;@selected_note=r['id'];@tool_refreshers['notes'].call;end},'Vincular'=>->(r){link_note(r)},'Duplicar'=>->(r){mutate('note',r.slice('title','body','links').merge('id'=>uid))},'Mover à lixeira'=>->(r){mutate('note',{'id'=>r['id']},'delete') if confirm('Mover esta nota à lixeira?')}}
      l=list(left,ls,'notes',[['Título',210,->(r){r['title']}]],records,cmd,cmd['Abrir'])
      l.evt_list_item_selected(l.get_id){|e|r=records[e.get_index];if r&&r['id']!=@selected_note&&allowed_to_change?;@selected_note=r['id'];call_after{@tool_refreshers['notes'].call};end}
      search.evt_text(search.get_id){|_|q=search.get_value.downcase;l.delete_all_items;records.replace(rows('notes').select{|n|[n['title'],n['body']].join(' ').downcase.include?(q)});records.each_with_index{|n,i|l.insert_item(i,n['title'])}}
      n=item('notes',@selected_note)
      if n
        title=text(right,'Título',n['title']);body=text(right,'Texto',n['body'],multi:true)
        title.enable(@write);body.enable(@write)
        rs.add(title,0,Wx::EXPAND|Wx::ALL,6);rs.add(body,1,Wx::EXPAND|Wx::ALL,6)
        title.evt_text(title.get_id){|_|@notes_dirty=true};body.evt_text(body.get_id){|_|@notes_dirty=true}
        toolbar(right,rs,[['Salvar nota',@write,-> {mutate('note',n.merge('title'=>title.get_value,'body'=>body.get_value))}],['Vincular',@write,-> {link_note(n)}]])
        Array(n['links']).each{|id|related=item('notes',id);next unless related;rs.add(button(right,"↗ #{related['title']}"){if allowed_to_change?;@selected_note=id;@tool_refreshers['notes'].call;end},0,Wx::EXPAND|Wx::ALL,2)}
      else;rs.add(colored_label(right,'Escolha ou crie uma nota.'),0,Wx::ALL,8);end
      splitter.set_minimum_pane_size(85);splitter.split_vertically(left,right,180);s.add(splitter,1,Wx::EXPAND|Wx::ALL,4)
    end
    def link_note(n)
      others=rows('notes').reject{|x|x['id']==n['id']}
      names=others.map{|x|x['title']+" — "+x['id'][0,6]}
      return if names.empty?
      f=form('Vincular nota',[['target','Nota relacionada',names.first,names]])
      return unless f
      target=others[names.index(f['target'])]['id'];mutate('note',n.merge('links'=>(Array(n['links'])+[target]).uniq))
    end
    def edit_task(t=nil)
      t||={'id'=>uid,'title'=>'','description'=>'','priority'=>'normal','status'=>'todo','recurrence'=>'none','dueDate'=>'','startDate'=>'','dueTime'=>'','startTime'=>'','project'=>'','noteId'=>'','parentId'=>''}
      note_options={'Nenhuma'=>''};rows('notes').each{|n|note_options[n['title'].to_s+' · '+n['id'][0,5]]=n['id']}
      parent_options={'Nenhuma'=>''};rows('tasks').reject{|r|r['id']==t['id']||r['parentId']==t['id']}.each{|r|parent_options[r['title'].to_s+' · '+r['id'][0,5]]=r['id']}
      f=form('Tarefa',[['title','Título',t['title'],''],['description','Descrição',t['description'],:multi],['priority','Prioridade',PRIORITIES[t['priority']]||'Normal',PRIORITIES.values],['status','Status',TASK_STATUS[t['status']]||'A fazer',TASK_STATUS.values],['startDate','Início (AAAA-MM-DD)',t['startDate'],''],['startTime','Hora início (HH:MM)',t['startTime'],''],['dueDate','Prazo (AAAA-MM-DD)',t['dueDate'],''],['dueTime','Hora prazo (HH:MM)',t['dueTime'],''],['recurrence','Repetição',t['recurrence'],RECURRENCES],['project','Projeto',t['project'],''],['noteId','Nota vinculada',note_options.key(t['noteId'])||'Nenhuma',note_options.keys],['parentId','Tarefa pai',parent_options.key(t['parentId'])||'Nenhuma',parent_options.keys]])
      return unless f
      f['priority']=PRIORITIES.key(f['priority']);f['status']=TASK_STATUS.key(f['status']);f['noteId']=note_options[f['noteId']];f['parentId']=parent_options[f['parentId']]
      updated=t.merge(f)
      if f['status']=='done'&&t['status']!='done';action('task_complete',{'id'=>t['id'],'item'=>updated})
      else;mutate('task',updated);end
    end
    def tasks(p,s)
      toolbar(p,s,[['+ Tarefa',@write,-> {edit_task}],['Pendentes / Todas',true,-> {@tasks_filter=@tasks_filter=='all' ? 'open' : 'all';@tool_refreshers['tasks'].call}]])
      records=rows('tasks').select{|r|@tasks_filter=='all'||r['status']!='done'}
      cmd={'Editar'=>->(r){edit_task(r)},'Concluir'=>->(r){action('task_complete',{'id'=>r['id']})},'Prioridade alta'=>->(r){mutate('task',r.merge('priority'=>'high'))},'Criar subtarefa'=>->(r){edit_task({'id'=>uid,'title'=>'','status'=>'todo','priority'=>'normal','recurrence'=>'none','parentId'=>r['id']})},'Duplicar'=>->(r){mutate('task',r.merge('id'=>uid,'title'=>r['title']+' (cópia)','status'=>'todo'))},'Mover à lixeira'=>->(r){mutate('task',{'id'=>r['id']},'delete') if confirm('Mover tarefa à lixeira?')}}
      list(p,s,'tasks',[['Tarefa',260,->(r){r['title']}],['Status',100,->(r){TASK_STATUS[r['status']]}],['Prioridade',90,->(r){PRIORITIES[r['priority']]}],['Prazo',120,->(r){[r['dueDate'],r['dueTime']].compact.join(' ')}]],records,@write ? cmd : {},->(r){edit_task(r) if @write})
    end
    def kanban(p,s)
      cols=Array(@state['kanbanColumns']);cols=TASK_STATUS.map{|id,title|{'id'=>id,'title'=>title,'kind'=>id}} if cols.empty?
      toolbar(p,s,[['+ Tarefa',@write,-> {edit_task}],['Configurar colunas',@api.orbis?&&@is_owner,-> {edit_columns(cols)}]])
      row=Wx::BoxSizer.new(Wx::HORIZONTAL)
      cols.each do |c|
        panel=Wx::Panel.new(p);panel.set_background_colour(@surface);v=Wx::BoxSizer.new(Wx::VERTICAL);v.add(colored_label(panel,c['title']),0,Wx::ALL,5)
        rs=rows('tasks').select{|t|(t['kanbanColumnId']||t['status'])==c['id']}
        cmds=cols.to_h{|dest|["Mover → #{dest['title']}",->(t){move_task(t,dest)}]}
        l=list(panel,v,'tasks',[['Cartão',170,->(r){r['title']}]],rs,@write ? cmds : {},->(r){edit_task(r) if @write})
        if @write
          l.evt_list_begin_drag(l.get_id) do |ev|
            t=rs[ev.get_index];next unless t
            data=Wx::TextDataObject.new("workspace-task:#{t['id']}")
            source=Wx::DropSource.new(l);source.set_data(data);source.do_drag_drop(Wx::Drag_DefaultMove)
          end
          drop=TaskDrop.new(->(task_id){t=item('tasks',task_id);move_task(t,c) if t})
          l.set_drop_target(drop);l.instance_variable_set(:@task_drop,drop)
        end
        panel.set_sizer(v)
        row.add(panel,1,Wx::EXPAND|Wx::ALL,4)
      end
      s.add(row,1,Wx::EXPAND)
    end
    class TaskDrop < Wx::TextDropTarget
      def initialize(callback);super();@callback=callback;end
      def on_drop_text(_x,_y,value)
        return false unless value.start_with?('workspace-task:')
        @callback.call(value.delete_prefix('workspace-task:'));true
      end
    end
    def move_task(t,c)
      r=t.merge('status'=>c['kind']);r['kanbanColumnId']=c['id'] if @api.orbis?
      c['kind']=='done'&&t['status']!='done' ? action('task_complete',{'id'=>t['id'],'item'=>r}) : mutate('task',r)
    end
    def edit_columns(cols)
      f=form('Editar colunas',[['titles','Uma linha ID|nome|categoria (todo/doing/done)',cols.map{|c|[c['id'],c['title'],c['kind']].join('|')}.join("\n"),:multi]])
      return unless f
      revised=f['titles'].lines.map{|l|id,title,kind=l.strip.split('|',3);{'id'=>id.to_s.empty? ? uid : id,'title'=>title,'kind'=>kind}}
      moves={};removed=cols.reject{|c|revised.any?{|x|x['id']==c['id']}}
      removed.each{|c|target=revised.find{|x|x['kind']==c['kind']};moves[c['id']]=target['id'] if target}
      return unless confirm('Salvar as colunas e mover os cartões das colunas removidas?')
      action('kanban_columns',{'columns'=>revised,'moves'=>moves,'expectedColumns'=>cols})
    end
    def edit_event(e=nil)
      e||={'id'=>uid,'title'=>'','start'=>@calendar.to_s+'T09:00:00','end'=>@calendar.to_s+'T10:00:00','notes'=>'','taskId'=>'','noteId'=>''}
      ns={'Nenhuma'=>''};rows('notes').each{|r|ns[r['title']+' · '+r['id'][0,5]]=r['id']}
      ts={'Nenhuma'=>''};rows('tasks').each{|r|ts[r['title']+' · '+r['id'][0,5]]=r['id']}
      f=form('Evento',[['title','Título',e['title'],''],['start','Início (AAAA-MM-DDTHH:MM:SS)',e['start'],''],['end','Fim (AAAA-MM-DDTHH:MM:SS)',e['end'],''],['notes','Notas',e['notes'],:multi],['taskId','Tarefa relacionada',ts.key(e['taskId'])||'Nenhuma',ts.keys],['noteId','Nota relacionada',ns.key(e['noteId'])||'Nenhuma',ns.keys]])
      if f;f['taskId']=ts[f['taskId']];f['noteId']=ns[f['noteId']];mutate('event',e.merge(f));end
    end
    def calendar(p,s)
      toolbar(p,s,[['‹',true,-> { @calendar=@calendar<<1;@tool_refreshers['calendar'].call }],[@calendar.strftime('%Y / %m'),true,-> {@calendar=Date.today;@tool_refreshers['calendar'].call}],['›',true,-> {@calendar=@calendar>>1;@tool_refreshers['calendar'].call}],['+ Evento',@write,-> {edit_event}],['+ Tarefa',@write,-> {edit_task({'id'=>uid,'title'=>'','status'=>'todo','priority'=>'normal','recurrence'=>'none','dueDate'=>@calendar.to_s})}]])
      grid=Wx::GridSizer.new(7,3,3)
      %w[Seg Ter Qua Qui Sex Sáb Dom].each{|day|grid.add(colored_label(p,day),1,Wx::EXPAND)}
      first=Date.new(@calendar.year,@calendar.month,1);start=first-(first.cwday-1)
      42.times do |i|
        day=start+i
        events=rows('events').select{|e|e['start'].to_s.start_with?(day.to_s)}
        tasks=rows('tasks').select{|t|t['dueDate']==day.to_s&&t['status']!='done'}
        val="#{day.day}"+(events.empty? ? '' : " · #{events.size}E")+(tasks.empty? ? '' : " · #{tasks.size}T")
        b=button(p,val){@calendar=day;@tool_refreshers['calendar'].call}
        b.set_foreground_colour(@accent) if day==@calendar
        b.evt_right_down{|_|@calendar=day;edit_event}
        grid.add(b,1,Wx::EXPAND)
      end
      s.add(grid,0,Wx::EXPAND|Wx::ALL,6)
      records=rows('events').select{|r|r['start'].to_s.start_with?(@calendar.to_s)}
      list(p,s,'events',[['Evento',230,->(r){r['title']}],['Hora',75,->(r){r['start'].to_s[11,5]}]],records,{'Editar'=>->(r){edit_event(r)},'Excluir'=>->(r){mutate('event',{'id'=>r['id']},'delete') if confirm('Excluir evento?')}},->(r){edit_event(r)})
    end
    def timeline(p,s)
      toolbar(p,s,[['14 dias',true,-> {@timeline_days=14;@tool_refreshers['timeline'].call}],['31 dias',true,-> {@timeline_days=31;@tool_refreshers['timeline'].call}],['90 dias',true,-> {@timeline_days=90;@tool_refreshers['timeline'].call}]])
      panel=Wx::ScrolledWindow.new(p);panel.set_background_colour(@bg);panel.set_scroll_rate(0,20)
      dated=rows('tasks').select{|t|t['dueDate'].to_s.match?(/^\d{4}-\d{2}-\d{2}$/)}
      earliest=dated.map{|t|Date.parse(t['startDate'].to_s.empty? ? t['dueDate'] : t['startDate']) rescue Date.today}.min||Date.today
      panel.set_virtual_size([640,[dated.size*38+70,120].max])
      panel.evt_paint do
        panel.paint do |dc|
          panel.prepare_dc(dc);dc.set_background(Wx::Brush.new(@bg));dc.clear
          dc.set_text_foreground(@fg)
          width=[panel.get_client_size.width-200,100].max
          dc.draw_text(earliest.to_s,180,8);dc.draw_text((earliest+@timeline_days-1).to_s,180+width-75,8)
          dated.each_with_index do |t,i|
            y=45+i*38;dc.draw_text(t['title'].to_s[0,24],8,y)
            start=Date.parse(t['startDate'].to_s.empty? ? t['dueDate'] : t['startDate']) rescue earliest
            finish=Date.parse(t['dueDate']) rescue start
            left=((start-earliest).to_f/@timeline_days*width).clamp(0,width).round
            length=(((finish-start+1).to_f/@timeline_days)*width).clamp(4,width-left).round rescue 4
            dc.set_brush(Wx::Brush.new(@accent));dc.set_pen(Wx::TRANSPARENT_PEN);dc.draw_rectangle(180+left,y,length,16)
          end
        end
      end
      s.add(panel,1,Wx::EXPAND|Wx::ALL,4)
    end
    class FileDrop < Wx::FileDropTarget
      def initialize(callback);super();@callback=callback;end
      def on_drop_files(x,y,files);@callback.call(files);true;end
    end
    def pick_files
      d=Wx::FileDialog.new(self,'Escolher arquivos',style:Wx::FD_OPEN|Wx::FD_FILE_MUST_EXIST|Wx::FD_MULTIPLE)
      d.show_modal==Wx::ID_OK ? d.get_paths : []
    ensure;d&.destroy;end
    def upload_files(paths,folder:'',channel:nil,&finished)
      return if paths.empty?||!@write
      sp=@space
      async('Enviando arquivos originais…',-> {paths.map{|path|@api.upload(sp,path,folder:folder,channel:channel)}}) do |files|
        finished&.call(files);refresh_state(true)
      end
    end
    def save_file(f)
      d=Wx::FileDialog.new(self,'Salvar original',default_file:File.basename(f['filename']),style:Wx::FD_SAVE|Wx::FD_OVERWRITE_PROMPT)
      return unless d.show_modal==Wx::ID_OK
      dest=d.get_path;sp=@space
      async('Baixando original verificado…',-> {@api.download(sp,f,dest)}){set_status_text("Salvo: #{dest}")}
    ensure;d&.destroy;end
    def play_attachment(f)
      return unless NativeVoice.windows?
      path=File.join(Dir.tmpdir,"workspace-audio-#{uid}#{File.extname(f['filename'].to_s)[0,8]}")
      sp=@space
      async('Baixando áudio original…',-> {@api.download(sp,f,path);path}) do |file|
        player=nil;d=nil
        begin
          player=NativeAudio.new(file);d=Wx::Dialog.new(self,Wx::ID_ANY,'Áudio original',size:[500,170]);d.set_background_colour(@bg);v=Wx::BoxSizer.new(Wx::VERTICAL);v.add(colored_label(d,f['filename'].to_s),0,Wx::ALL,12)
          toolbar(d,v,[['▶ Reproduzir',true,-> {player.play}],['Pausar',true,-> {player.pause}],['Parar',true,-> {player.stop}]])
          d.set_sizer(v);player.play;d.show_modal
        ensure
          player&.close;File.delete(file) if File.file?(file);d&.destroy
        end
      end
    end
    def chat(p,s)
      channels=Array(@state['chatChannels']);channels=[{'id'=>'general','title'=>'Geral'}] if channels.empty?
      names=channels.map{|c|c['title']};selector=Wx::Choice.new(p,Wx::ID_ANY,choices:names);selector.set_selection(channels.index{|c|c['id']==@channel}||0)
      selector.evt_choice(selector.get_id) do |_|
        idx=selector.get_selection;target=channels[idx]&&channels[idx]['id'];next unless target
        if @voice||@busy||((!@chat_draft.to_s.empty?||!Array(@chat_files).empty?)&&!confirm('Descartar a mensagem e os anexos selecionados ao mudar de sala? Os arquivos permanecem armazenados.'))
          selector.set_selection(channels.index{|c|c['id']==@channel}||0);next
        end
        @chat_draft='';@chat_files=[];@channel=target;@tool_refreshers['chat'].call
      end
      s.add(selector,0,Wx::EXPAND|Wx::ALL,5)
      messages=rows('messages').select{|m|(m['channelId']||'general')==@channel}
      sc=Wx::ScrolledWindow.new(p);sc.set_background_colour(@bg);sc.set_scroll_rate(0,15);messages_sizer=Wx::BoxSizer.new(Wx::VERTICAL);sc.set_sizer(messages_sizer)
      messages.each do |m|
        card=Wx::Panel.new(sc);card.set_background_colour(@surface);cs=Wx::BoxSizer.new(Wx::VERTICAL);card.set_sizer(cs)
        who=colored_label(card,"#{m['authorName']||'Você'}   #{m['createdAt'].to_s[0,16]}");cs.add(who,0,Wx::ALL,7)
        body=colored_label(card,m['text'].to_s);body.wrap([p.get_client_size.width-35,120].max);cs.add(body,0,Wx::ALL,7)
        Array(m['fileIds']).each do |id|
          f=item('files',id);next unless f
          if f['mime'].to_s.start_with?('image/')
            img=@images.lookup(@space,f){if !card.being_deleted?&&!@voice;@tool_refreshers['chat'].call;end}
            if img
              w=[img.get_width,200].min;h=(img.get_height.to_f/img.get_width*w).round.clamp(1,180)
              bitmap=Wx::StaticBitmap.new(card,Wx::ID_ANY,Wx::Bitmap.new(img.scale(w,h)))
              bitmap.evt_left_dclick{|_|save_file(f)};cs.add(bitmap,0,Wx::ALL,7)
            end
          end
          cs.add(button(card,"↓ #{f['filename']}"){save_file(f)},0,Wx::ALL,5)
          cs.add(button(card,'▶ Ouvir áudio'){play_attachment(f)},0,Wx::ALL,5) if f['mime'].to_s.start_with?('audio/')&&NativeVoice.windows?
        end
        card.evt_right_down do |_|
          next unless @write&&(!@api.orbis?||@is_owner||m['authorId']==@session.dig('profile','id'))
          menu=Wx::Menu.new;id=next_id;menu.append(id,'Editar mensagem');evt_menu(id){f=form('Editar mensagem',[['text','Mensagem',m['text'],:multi]]);mutate('message',m.merge(f)) if f};id2=next_id;menu.append(id2,'Excluir');evt_menu(id2){mutate('message',{'id'=>m['id']},'delete') if confirm('Apagar mensagem?')};card.popup_menu(menu);menu.destroy
        end
        messages_sizer.add(card,0,Wx::EXPAND|Wx::ALL,5)
      end
      sc.fit_inside;s.add(sc,1,Wx::EXPAND|Wx::ALL,5)
      @chat_files||=[]
      input=text(p,'',@chat_draft.to_s,multi:true);s.add(input,0,Wx::EXPAND|Wx::ALL,4)
      input.evt_text(input.get_id){|_|@chat_draft=input.get_value}
      toolbar(p,s,[['+ Anexos',@write,-> {upload_files(pick_files,channel:@channel){|fs|@chat_files+=fs.map{|f|f['id']};@tool_refreshers['chat'].call}}],['Enviar',@write,-> {f={'id'=>uid,'text'=>input.get_value,'fileIds'=>@chat_files.dup};f['channelId']=@channel if @api.orbis?;mutate('message',f){@chat_files=[];@chat_draft=''}}],['Gerenciar salas',@api.orbis?&&@is_owner,-> {edit_channels(channels)}]])
      voice=drag_handle(p,'● Segure para gravar áudio');voice.set_min_size([200,33]);s.add(voice,0,Wx::ALL,5)
      if @write
        voice.evt_left_down do |_|
          guarded do
            next if @voice||@busy
            @voice=NativeVoice.new;@voice.start;@voice_origin=Wx.get_mouse_position.x;@voice_space=@space;@voice_channel=@channel
            voice.capture_mouse unless voice.has_capture?;set_status_text('● Gravando… arraste para esquerda para cancelar')
          end
        end
        voice.evt_motion do |_|
          if @voice && Wx.get_mouse_position.x < @voice_origin-90
            @voice.cancel;@voice=nil;voice.release_mouse if voice.has_capture?;set_status_text('Gravação cancelada.')
          end
        end
        voice.evt_left_up do |_|
          if @voice
            rec=@voice;@voice=nil;voice.release_mouse if voice.has_capture?
            guarded do
              path=rec.finish;sp=@voice_space;room=@voice_channel
              async('Enviando áudio original…',-> {
                begin
                  f=@api.upload(sp,path,channel:room);m={'id'=>uid,'text'=>'','fileIds'=>[f['id']]};m['channelId']=room if @api.orbis?;@api.request('mutate',space:sp,body:{'entity'=>'message','op'=>'upsert','item'=>m})
                ensure;File.delete(path) if File.exist?(path);end
              }){refresh_state(true)}
            end
          end
        end
        voice.evt_mouse_capture_lost{|_|@voice&.cancel;@voice=nil} if voice.respond_to?(:evt_mouse_capture_lost)
      end
      s.add(colored_label(p,"Anexos selecionados: #{@chat_files.size}"),0,Wx::ALL,4)
      p.set_drop_target(FileDrop.new(->(paths){upload_files(paths,channel:@channel){|fs|@chat_files+=fs.map{|f|f['id']};@tool_refreshers['chat'].call}}))
    end
    def message_files(m)
      files=Array(m['fileIds']).filter_map{|id|item('files',id)}
      return if files.empty?
      names=files.map{|f|f['filename']}
      result=form('Anexos',[['file','Salvar original',names.first,names]])
      save_file(files[names.index(result['file'])]) if result
    end
    def edit_channels(channels)
      result=form('Salas de chat',[['channels','Uma sala por linha: ID|nome (geral e membros existentes preservados)',channels.map{|c|[c['id'],c['title']].join('|')}.join("\n"),:multi]])
      return unless result
      cols=result['channels'].lines.map{|line|id,name=line.strip.split('|',2);old=channels.find{|c|c['id']==id};old ? old.merge('title'=>name) : {'id'=>id.to_s.empty? ? uid : id,'title'=>name,'restricted'=>false,'memberIds'=>[]}}
      action('chat_channels',{'channels'=>cols,'expectedChannels'=>channels})
    end
    def files(p,s)
      storage=@session['storage']||{};s.add(colored_label(p,"Uso: #{(storage['usedBytes'].to_f/1048576).round(1)} MiB • Livre: #{(storage['freeBytes'].to_f/1073741824).round(1)} GiB"),0,Wx::ALL,5)
      folder_item=item('folders',@folder)
      toolbar(p,s,[['↑ Voltar',!@folder.empty?,-> {@folder=folder_item&.fetch('parentId','')||'';@tool_refreshers['files'].call}],['+ Pasta',@write,-> {f=form('Nova pasta',[['name','Nome','','']]);mutate('folder',f.merge('id'=>uid,'parentId'=>@folder)) if f}],['↑ Enviar',@write,-> {upload_files(pick_files,folder:@folder)}],[@trash ? 'Arquivos' : 'Lixeira',true,-> {@trash=!@trash;@tool_refreshers['files'].call}]])
      flds=rows('folders').select{|r|r['parentId'].to_s==@folder}
      toolbar(p,s,flds.map{|f|["▸ #{f['name']}",true,-> {@folder=f['id'];@tool_refreshers['files'].call}]}) unless @trash
      files=rows('files',trash:@trash).select{|r|@trash||r['folderId'].to_s==@folder}
      cmds=@trash ? {'Restaurar'=>->(f){action('file_restore',{'id'=>f['id']})},'Excluir definitivamente'=>->(f){action('file_purge',{'id'=>f['id'],'confirm'=>true}) if confirm("Excluir definitivamente #{f['filename']}?")}} : {'Baixar original'=>->(f){save_file(f)},'Mover'=>->(f){move_file(f)},'Mover à lixeira'=>->(f){action('file_trash',{'id'=>f['id']}) if confirm('Mover arquivo à lixeira?')}}
      l=list(p,s,'files',[['Nome',270,->(r){r['filename']}],['Tamanho',95,->(r){"#{(r['bytes'].to_f/1024).round(1)} KiB"}],['Tipo',130,->(r){r['mime']}]],files,@write ? cmds : {'Baixar'=>->(f){save_file(f)}},->(f){save_file(f) unless @trash})
      l.set_drop_target(FileDrop.new(->(paths){upload_files(paths,folder:@folder)})) unless @trash
    end
    def move_file(f)
      folders=[{'id'=>'','name'=>'Raiz'}]+rows('folders');labels=folders.map{|x|x['name']+" · "+x['id'][0,5]}
      r=form('Mover arquivo',[['folder','Destino',labels.first,labels]]);return unless r
      action('file_move',{'id'=>f['id'],'folderId'=>folders[labels.index(r['folder'])]['id']})
    end
    def graph(p,s)
      ns=rows('notes');panel=Wx::Panel.new(p);panel.set_background_colour(@bg)
      node_positions={};ns.each_with_index{|n,i|node_positions[n['id']]=[100+(i%4)*165,65+(i/4)*90]}
      panel.evt_paint do
        panel.paint do |dc|
          dc.set_background(Wx::Brush.new(@bg));dc.clear;dc.set_text_foreground(@fg);dc.set_pen(Wx::Pen.new(Wx::Colour.new('#707880'),1))
          ns.each{|n|a=node_positions[n['id']];Array(n['links']).each{|id|b=node_positions[id];dc.draw_line(*a,*b) if b}}
          dc.set_brush(Wx::Brush.new(@accent));ns.each{|n|x,y=node_positions[n['id']];dc.draw_circle(x,y,9);dc.draw_text(n['title'].to_s[0,22],x-35,y+12)}
        end
      end
      dragged=nil
      panel.evt_left_down{|e|dragged=node_positions.min_by{|_,xy|(xy[0]-e.x)**2+(xy[1]-e.y)**2}&.first;panel.capture_mouse if dragged&&!panel.has_capture?}
      panel.evt_motion{|e|if dragged&&e.left_is_down;node_positions[dragged]=[e.x,e.y];panel.refresh;end}
      panel.evt_left_up{|_|dragged=nil;panel.release_mouse if panel.has_capture?}
      panel.evt_left_dclick{|e|id=node_positions.min_by{|_,xy|(xy[0]-e.x)**2+(xy[1]-e.y)**2}&.first;n=item('notes',id);note_form(n) if n}
      s.add(panel,1,Wx::EXPAND|Wx::ALL,4)
    end
    def boards(p,s)
      bs=rows('boards');@board=bs.first&.fetch('id',nil) unless bs.any?{|b|b['id']==@board}
      selector=Wx::Choice.new(p,Wx::ID_ANY,choices:bs.map{|b|b['title']});selector.set_selection(bs.index{|b|b['id']==@board}||0) unless bs.empty?
      selector.evt_choice(selector.get_id){|_|@board=bs[selector.get_selection]['id'];@tool_refreshers['boards'].call}
      s.add(selector,0,Wx::EXPAND|Wx::ALL,4)
      toolbar(p,s,[['+ Quadro',@write,-> {f=form('Novo quadro',[['title','Nome','','']]);mutate('board',f.merge('id'=>uid)) if f}],['+ Texto',@write&&!!@board,-> {f=form('Referência de texto',[['text','Texto','',:multi]]);mutate('boardItem',f.merge('id'=>uid,'boardId'=>@board,'kind'=>'text','x'=>20,'y'=>20,'w'=>200,'h'=>120,'z'=>0)) if f}],['+ Imagens',@write&&!!@board,-> {board_upload(pick_files)}]])
      canvas=Wx::Panel.new(p);canvas.set_background_colour(@bg);items=rows('boardItems').select{|i|i['boardId']==@board}
      canvas.evt_paint do
        canvas.paint do |dc|
          dc.set_background(Wx::Brush.new(@bg));dc.clear;dc.set_text_foreground(@fg);dc.set_brush(Wx::Brush.new(@surface));dc.set_pen(Wx::Pen.new(@accent))
          items.each do |i|
            x=i['x'].to_i;y=i['y'].to_i;w=[i['w'].to_i,15].max;h=[i['h'].to_i,15].max;dc.draw_rectangle(x,y,w,h)
            f=item('files',i['fileId'])
            image=i['kind']=='image' ? @images.lookup(@space,f){canvas.refresh unless canvas.being_deleted?} : nil
            if image;dc.draw_bitmap(Wx::Bitmap.new(image.scale(w,h)),x,y,true)
            else;dc.draw_text(i['kind']=='text' ? i['text'].to_s[0,120] : (f&.fetch('filename','Imagem')||'Imagem'),x+7,y+7);end
            dc.set_brush(Wx::Brush.new(@accent));dc.draw_rectangle(x+w-7,y+h-7,7,7);dc.set_brush(Wx::Brush.new(@surface))
          end
        end
      end
      drag=nil;delta=[];resize=false
      canvas.evt_left_down{|e|drag=items.reverse.find{|i|e.x.between?(i['x'].to_i,i['x'].to_i+i['w'].to_i)&&e.y.between?(i['y'].to_i,i['y'].to_i+i['h'].to_i)};if drag;delta=[e.x-drag['x'].to_i,e.y-drag['y'].to_i];resize=delta[0]>=drag['w'].to_i-12&&delta[1]>=drag['h'].to_i-12;canvas.capture_mouse;end}
      canvas.evt_motion{|e|if drag&&e.left_is_down;if resize;drag['w']=[e.x-drag['x'].to_i,40].max;drag['h']=[e.y-drag['y'].to_i,40].max;else;drag['x']=e.x-delta[0];drag['y']=e.y-delta[1];end;canvas.refresh;end}
      canvas.evt_left_up{|_|if drag;v=drag;drag=nil;canvas.release_mouse if canvas.has_capture?;mutate('boardItem',v);end}
      canvas.evt_right_down{|e|i=items.reverse.find{|it|e.x.between?(it['x'].to_i,it['x'].to_i+it['w'].to_i)&&e.y.between?(it['y'].to_i,it['y'].to_i+it['h'].to_i)};if i&&confirm('Remover esta referência do quadro?');mutate('boardItem',{'id'=>i['id']},'delete');end}
      canvas.set_drop_target(FileDrop.new(->(paths){board_upload(paths)})) if @board&&@write
      s.add(canvas,1,Wx::EXPAND|Wx::ALL,4)
    end
    def board_upload(paths)
      return if !@board
      bid=@board;paths=paths.select{|p|%w[.jpg .jpeg .png .webp .gif].include?(File.extname(p).downcase)}
      return if paths.empty?
      sp=@space
      async('Importando referências…',-> {
        paths.each_with_index do |p,i|
          file=@api.upload(sp,p);@api.request('mutate',space:sp,body:{'entity'=>'boardItem','op'=>'upsert','item'=>{'id'=>uid,'boardId'=>bid,'fileId'=>file['id'],'kind'=>'image','x'=>20+i*24,'y'=>20+i*24,'w'=>220,'h'=>150,'z'=>i}})
        end
      }){refresh_state(true)}
    end
    def team(p,s)
      toolbar(p,s,[['Convidar',@is_owner,-> {f=form('Novo convite',[['label','Nome','',''],['role','Permissão','write',%w[write read]]]);if f;async('Criando convite…',-> {@api.request('space_token',body:f.merge('spaceId'=>@space))}){|r|info=@api.local('/orbis/local');code=Array(info['pairingCodes']).first&.fetch('code','').to_s.split('|');code[-1]=r['token'];form('Convite',[['code','Código individual (não compartilhe publicamente)',code.join('|'),'']])};end}],['Perfil',true,-> {profile}]])
      async('Buscando membros…',-> {@api.request('team_members',space:@space)}){|r|list(p,s,'members',[['Nome',180,->(m){m['name']}],['Cargo',140,->(m){m['position']}],['Permissão',85,->(m){m['role']}]],Array(r['members']),{'Revogar'=>->(m){action('space_token_revoke',{'id'=>m['id']}) if confirm('Revogar este membro?')} }) ;p.layout}
    end
    def profile
      f=form('Perfil',[['name','Nome',@session.dig('profile','name'),''],['position','Cargo',@session.dig('profile','position'),''],['company','Empresa',@session.dig('profile','company'),''],['avatar','Avatar',@session.dig('profile','avatar')||'initials',%w[initials planet star moon leaf cat fox bird lightning flame wave gem sun]]])
      if f;async('Salvando perfil…',-> {@api.request('profile_update',body:f)}){|r|@session['profile']=r['profile']};end
    end
    def manager(p,s)
      toolbar(p,s,%w[7 30 90 0].map{|d|["#{d=='0' ? 'Tudo' : d+' dias'}",true,-> {load_report(p,s,d)}]})
      s.add(colored_label(p,'Selecione o período para consultar relatório gerencial.'),0,Wx::ALL,5)
    end
    def load_report(p,s,days)
      async('Consultando relatório…',-> {@api.request('manager_report',space:@space,query:{'days'=>days})}) do |r|
        form('Relatório gerencial',[['report','Dados reais (tempo transcorrido, não horas trabalhadas)',JSON.pretty_generate(r),:multi]])
      end
    end
    def ai(p,s)
      list(p,s,'aiMessages',[['Papel',90,->(m){m['role']}],['Mensagem',450,->(m){m['text']}]],rows('aiMessages'))
      toolbar(p,s,[['Consultar IA',@is_owner,-> {ai_dialog}]])
    end
    def ai_dialog
      available=['local'];available<<'online' if @session.dig('ai','onlineAvailable')
      f=form('IA opcional',[['mode','Modo','local',available],['model','Modelo','qwen2.5:7b',''],['prompt','Pergunta','',:multi],['noteIds','IDs de notas selecionadas (separados por vírgulas)','',''],['taskIds','IDs de tarefas selecionadas','','']])
      return unless f
      f['noteIds']=f['noteIds'].split(',').map(&:strip).reject(&:empty?);f['taskIds']=f['taskIds'].split(',').map(&:strip).reject(&:empty?);f['fileIds']=[];f['excerpts']=[]
      if f['mode']=='online'
        return unless confirm('Enviar somente o contexto selecionado ao provedor externo?')
        key=Wx::PasswordEntryDialog.new(self,'Chave API (não será salva)','IA online')
        return unless key.show_modal==Wx::ID_OK
        f['apiKey']=key.get_value;f['consent']=true;key.destroy
      end
      action('ai_submit',f)
    end
    def settings
      menu=Wx::Menu.new
      entries={'Verificar atualizações'=>-> {check_desktop_update(true)},'Atualizar sessão'=>-> {refresh_state(true)},'Voltar a um painel'=>-> {@layout_model.reset;render_layout},'Gerenciar cotas'=>-> {f=form('Armazenamento',[['quota','Limite em GiB','60',''],['warning','Alerta em GiB','15','']]);if f;async('Salvando…',-> {@api.request('storage_config',body:{'quotaBytes'=>f['quota'].to_i*1073741824,'warningBytes'=>f['warning'].to_i*1073741824})}){};end}}
      if @api.orbis?&&@api.owner_host
        entries.merge!('Meu perfil'=>-> {profile},'Parear celular'=>-> {r=@api.local('/orbis/local');v=Array(r['pairingCodes']).first;form('Pareamento',[['code','Copie para o celular',v&.fetch('code','')||'Sem rede local','']])},'Criar backup'=>-> {f=form('Backup',[['folder','Pasta de destino','','']]);@api.local('/orbis/backup',body:f.merge('confirm'=>true)) if f&&confirm('Criar ZIP sem criptografia?')},'Armazenamento NAS'=>-> {f=form('Pasta central',[['folder','Pasta vazia de destino','','']]);@api.local('/orbis/storage',body:f.merge('confirm'=>true)) if f&&confirm('Migrar dados? O original permanece.');},'Encerrar servidor'=>-> {@api.local('/orbis/native/stop',body:{}) if confirm('Desconectar dispositivos e encerrar servidor?')})
      end
      entries.each{|label,fn|id=next_id;menu.append(id,label);evt_menu(id){guarded(&fn)}}
      @sidebar.popup_menu(menu);menu.destroy
    end
  end
end

require_relative 'visual_workspace'
require_relative 'orbis_features'

require_relative 'canvas_workspace'

require_relative 'ai_workspace'

require_relative 'updater_workspace'

require_relative 'organization_workspace'
