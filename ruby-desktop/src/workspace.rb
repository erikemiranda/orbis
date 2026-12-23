# frozen_string_literal: true
require 'date'
require 'time'
require 'securerandom'
require 'tempfile'
require 'fileutils'
require 'wx/core'
require 'wx/grid'
require 'wx/aui'
require_relative 'native_i18n'
WorkspaceNative::I18n.install
require_relative 'dock_frame'
require_relative 'api'
require_relative 'voice'
require_relative 'inline_audio'
require_relative 'image_cache'
require_relative 'session_preference'
require_relative 'note_journal'
require_relative 'ui_motion'
require_relative 'quick_browser'
module WorkspaceNative
  class WorkspaceFrame < DockFrame
    include NoteAutosave
    include InlineAudio
    TASK_STATUS={'todo'=>WorkspaceNative::I18n.mark('A fazer',"A fazer"),'doing'=>WorkspaceNative::I18n.mark('Em andamento',"Em andamento"),'done'=>WorkspaceNative::I18n.mark('Concluído',"Concluído")}.freeze
    PRIORITIES={'high'=>WorkspaceNative::I18n.mark('Alta',"Alta"),'normal'=>WorkspaceNative::I18n.mark('Normal',"Normal"),'low'=>WorkspaceNative::I18n.mark('Baixa',"Baixa")}.freeze
    RECURRENCES=%w[none daily weekly monthly].freeze
    def initialize(api,session,preferences:,debug_file:nil,initial_space:nil,detached:false)
      I18n.setup(api.orbis?,preferences);@api=api;@session=session;@space=Array(session['spaces']).first&.fetch('id','')||'';@state={};@revision=-1
      saved_space=initial_space||(JSON.parse(File.read(preferences))['space'] rescue nil)
      @space=saved_space if saved_space&&Array(session['spaces']).any?{|sp|sp['id']==saved_space}
      @detached=detached
      @is_owner=session['role']=='owner';@write=%w[owner write].include?(session['role'])
      CanvasRenderer.load_preference(File.dirname(preferences)) if api.orbis?
      @selected_note=nil;@notes_dirty=false;@note_journal=NoteJournal.new(File.dirname(preferences),api.flavor,api.token);@folder='';@trash=false;@channel=saved_chat_room(preferences,@space);@chat_scroll_by_room={};@board=nil
      @dirty_forms={};@busy=false;@offline=false;@session_revoked=false;@pending_operations=[];@modal_depth=0;@queue=Queue.new;@images=ImageCache.new(api,@queue);@tasks_filter='all';@calendar=Date.today;@timeline_days=31
      allowed=WorkspaceLayout::VIEWS.reject{|v|v=='manager'&&!(@api.orbis?&&@is_owner)||v=='team'&&!@api.orbis?}
      allowed=%w[home notes tasks kanban calendar timeline chat team manager files graph boards ai]&allowed if @api.orbis?
      super(brand:api.orbis? ? WorkspaceNative::I18n.mark('Orbis',"Orbis") : WorkspaceNative::I18n.mark('Mirandesk',"Mirandesk"),pref_file:preferences,allowed:allowed,debug_file:debug_file)
      if QuickBrowser.installed?
        quick=button(@topbar,'↗',{subtle:true,points:12}){QuickBrowser.launch(@brand)}
        quick.set_min_size([34,35]);quick.set_tool_tip(WorkspaceNative::I18n.mark('Navegador rápido · consulta HTTPS isolada',"Navegador rápido · consulta HTTPS isolada"))
        @topbar.get_sizer.add(quick,0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,6)
        @topbar.layout
      end
      refresh_state(true) unless @space.empty?
      @timer=Wx::Timer.new(self);evt_timer(@timer.get_id){tick};@timer.start(250)
      @last_poll=Time.now
    end
    def active_space_name;Array(@session['spaces']).find{|x|x['id']==@space}&.fetch('name',WorkspaceNative::I18n.mark('Pessoal',"Pessoal"))||WorkspaceNative::I18n.mark('Pessoal',"Pessoal");end
    def add_sidebar_controls(s)
      actions=Wx::BoxSizer.new(Wx::HORIZONTAL)
      @spaces=choice_control(@sidebar,Wx::ID_ANY,choices:Array(@session['spaces']).map{|x|x['name']})
      @spaces.set_background_colour(@surface);@spaces.set_foreground_colour(@fg);@spaces.set_font(get_font);@spaces.set_min_size([-1,36])
      @spaces.set_selection(Array(@session['spaces']).index{|x|x['id']==@space}||0) unless @space.empty?
      @spaces.evt_choice(@spaces.get_id){|_|index=@spaces.get_selection; switch_space(Array(@session['spaces'])[index]['id']) if index>=0}
      actions.add(@spaces,1,Wx::EXPAND|Wx::RIGHT,7)
      b=button(@sidebar,'+',@api.orbis? ? {subtle:true,points:13.5} : {},enabled:@is_owner){new_space};b.set_min_size([33,36]);@sidebar_space_add=b;actions.add(b,0,Wx::EXPAND)
      s.add(actions,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,18)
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
      set_status_text(I18n.known(e.message));Wx.message_box(I18n.known(e.message),@brand,Wx::OK|Wx::ICON_WARNING,self)
    end
    def tick
      return if @session_revoked
      update_inline_audio
      refresh_automatic_theme if respond_to?(:refresh_automatic_theme)&&@api.orbis?&&!resize_in_progress?
      if @voice&&@voice.elapsed>=NativeVoice::LIMIT;@voice.cancel;@voice=nil;set_status_text(WorkspaceNative::I18n.mark('Gravação cancelada: limite de 5 minutos.',"Gravação cancelada: limite de 5 minutos."));end
      until @queue.empty?
        job=@queue.pop(true) rescue nil;guarded(&job) if job
      end
      return if @session_revoked
      guarded{flush_image_refreshes}
      guarded{flush_deferred_resize_refresh} unless resize_in_progress?
      start_queued_operation
      guarded{process_pending_detach} if respond_to?(:process_pending_detach)
      flush_note_autosave if respond_to?(:flush_note_autosave)
      return if @busy||@space.empty?
      if Time.now-@last_poll>4
        @last_poll=Time.now
        if @modal_depth.to_i>0||@drag||@voice||@canvas_drag||resize_in_progress?||!is_shown_on_screen||is_iconized
          # Do not refresh/recreate controls during a native dialog or gesture.
          # Credential checks still run so revoked content cannot sit open
          # indefinitely in a modal or minimized independent window.
          probe_session_access
        else
          refresh_state
        end
      end
    end
    # Image download callbacks must not retain a native child control. wx
    # destroys cards on every render; on Windows the Ruby proxy may survive
    # after the C++ pointer is gone, including calls to IsBeingDeleted.
    def schedule_image_refresh(view,space,channel=nil)
      return unless space==@space
      return if view=='chat'&&channel&&channel!=@channel
      (@image_refresh_pending||={})[view]=true
    end
    def flush_image_refreshes
      return if @voice||@drag||@canvas_drag||@rendering||resize_in_progress?
      pending=@image_refresh_pending||={}
      @image_refresh_pending={}
      pending.each_key{|view|refresh_one_tool(view)}
    end
    def start_queued_operation
      return if @session_revoked||@busy||@pending_operations.empty?
      label,work,finished,on_error=@pending_operations.shift
      async(label,work,on_error:on_error,&finished)
    end
    def async(label,work,on_error:nil,&finished)
      return if @session_revoked
      if @busy
        @pending_operations<<[label,work,finished,on_error]
        set_status_text(WorkspaceNative::I18n.mark('Operação na fila…',"Operação na fila…"))
        return :queued
      end
      @busy=true;set_status_text(label)
      Thread.new do
        begin
          value=work.call
          @queue<<proc do
            @busy=false
            begin;finished&.call(value) unless @session_revoked;ensure;start_queued_operation unless @session_revoked;end
          end
        rescue StandardError=>e
          @queue<<proc do
            @busy=false
            begin
              unless @session_revoked
                if on_error;on_error.call(e)
                elsif e.is_a?(WorkspaceApi::Error)&&e.status==401;handle_poll_error(e)
                else;set_status_text(I18n.known(e.message));Wx.message_box(I18n.known(e.message),@brand,Wx::OK|Wx::ICON_WARNING,self);end
              end
            ensure;start_queued_operation unless @session_revoked;end
          end
        end
      end
    end
    def probe_session_access
      return if @session_probe_busy||@session_revoked
      @session_probe_busy=true
      Thread.new do
        begin
          @api.request('session')
          @queue<<proc{@session_probe_busy=false}
        rescue StandardError=>e
          @queue<<proc do
            @session_probe_busy=false
            revoke_current_session if !@session_revoked&&e.is_a?(WorkspaceApi::Error)&&[401,403].include?(e.status)
          end
        end
      end
    end
    def restore_online_access
      was_offline=@offline;@offline=false;@write=%w[owner write].include?(@session['role'])
      update_dirty_note_access if was_offline
      was_offline
    end
    def update_dirty_note_access
      return unless @notes_dirty&&@note_draft_controls
      %i[title body].each{|key|w=@note_draft_controls[key];w.set_editable(@note_draft_controls[:editable]&&%w[owner write].include?(@session['role'])&&!@session_revoked) if native_window_alive?(w)}
      Array(@note_draft_controls[:write_buttons]).each{|w|w.enable(@write) if native_window_alive?(w)}
    end
    def handle_poll_error(error)
      if error.is_a?(WorkspaceApi::Error)&&[401,403].include?(error.status)
        revoke_current_session
        return
      end
      first=!@offline;@offline=true;@write=false
      update_dirty_note_access
      set_status_text(@api.orbis? ? WorkspaceNative::I18n.mark('● PC desconectado',"● PC desconectado") : WorkspaceNative::I18n.mark('● Sem conexão',"● Sem conexão"))
      if first&&!@state.empty?&&!@drag&&!@canvas_drag&&!@voice&&@modal_depth.to_i==0
        refresh_tools(except:@notes_dirty ? ['notes'] : [])
      end
      write_debug if @debug_file
    end
    def revoke_current_session
      return if @session_revoked
      frames=DockFrame.instances.select{|f|native_window_alive?(f)&&f.instance_variable_get(:@api).equal?(@api)}
      root=frames.find{|f|!f.instance_variable_get(:@detached)}||self
      frames.each{|f|f.purge_revoked_session}
      # No private state remains on screen before the notification is shown.
      root.instance_variable_set(:@signout_requested,true) unless @api.orbis?
      root.instance_variable_set(:@pending_team_mode,'local') if @api.orbis?&&!@api.owner_host
      frames.each{|f|f.dismiss_revoked_dialogs}
      # EndModal unwinds each dialog's own ensure block first. Then close
      # the revoked frames and display a single non-sensitive notification.
      root.call_after do
        frames.reject{|f|f.equal?(root)}.each{|f|if native_window_alive?(f);f.instance_variable_set(:@all_windows_closing,true);f.close;end}
        if native_window_alive?(root)
          root.iconize(false) if root.is_iconized
          Wx.message_box(WorkspaceNative::I18n.mark('Acesso revogado. Entre novamente com um código autorizado.',"Acesso revogado. Entre novamente com um código autorizado."),@brand,Wx::OK|Wx::ICON_WARNING,root)
          root.close
        end
      end
    end
    def dismiss_revoked_dialogs
      walk=->(w) do
        next unless native_window_alive?(w)
        w.get_children.to_a.each{|child|walk.call(child)}
        if w.is_a?(Wx::Dialog)&&w.is_shown
          w.is_modal ? w.end_modal(Wx::ID_CANCEL) : w.hide
        end
      end
      walk.call(self)
    end
    def purge_revoked_session
      AudioEngine.stop(self)
      @session_revoked=true;@offline=true;@write=false;@is_owner=false
      @timer&.stop;@voice&.cancel;@voice=nil;@images&.dispose
      @pending_operations.clear;@queue.clear if @queue.respond_to?(:clear)
      @notes_dirty=false;@note_draft_controls=nil;@pending_note_draft=nil;@note_list_refresh=nil;@selected_note=nil
      @chat_draft='';@chat_files=[];@chat_send_pending={};@chat_scroll_by_room={};@channel='general';@ai_draft='';@ai_manual='';@ai_context={};@ai_job=nil;@ai_submit_pending=nil;@ai_key=''
      @state={};@session={'spaces'=>[],'role'=>'read'};@space='';@revision=-1
      @orbis_members=[];@orbis_report=nil;@orbis_report_error=nil;@orbis_local_config=nil;@dirty_forms.clear;@image_refresh_pending={};@tool_refreshers.clear
      @spaces.clear if @spaces.respond_to?(:clear)
      @panels.each_value{|p|p.hide if native_window_alive?(p)}
      @workspace.hide;@sidebar.hide;@topbar.hide;@rail.hide if native_window_alive?(@rail)
      if native_window_alive?(@sidebar_overlay_frame);@sidebar_overlay_frame.hide;end
      refresh;update
      write_debug if @debug_file
    end
    def refresh_state(force=false)
      return if @session_revoked||@space.empty?||@busy||@modal_depth.to_i>0
      sp=@space
      async(WorkspaceNative::I18n.mark('Sincronizando…',"Sincronizando…"),-> {@api.request('state',space:sp)},on_error:->(e){handle_poll_error(e)}) do |data|
        next unless @space==sp
        recovered=restore_online_access;changed=force||recovered||data['revision']!=@revision
        @state=data;@revision=data['revision'];set_status_text(WorkspaceNative::I18n.mark('● Sincronizado',"● Sincronizado"));refresh_sidebar_summary
        if changed&&resize_in_progress?
          @deferred_resize_refresh=true
        elsif changed&&!@canvas_drag&&!@drag&&!@voice&&@modal_depth.to_i==0
          preserve=preserve_note_editor?
          @note_list_refresh&.call if preserve
          refresh_tools(except:preserve ? ['notes'] : [])
        end
        write_debug if @debug_file
      end
    end
    def animate_new_item(control,id)
      return unless @recent_creation&&@recent_creation.key?(id)&&Time.now-@recent_creation[id]<2
      @animated_items||={};key=[id,control.get_parent.get_id];return if @animated_items[key]&&Time.now-@animated_items[key]<2
      @animated_items.delete_if{|_,at|Time.now-at>3};@animated_items[key]=Time.now;UIMotion.pulse(control,@accent)
    end
    def rows(key,trash:false)
      Array(@state[key]).select{|n|trash ? !n['deletedAt'].to_s.empty? : n['deletedAt'].to_s.empty?}
    end
    def item(key,id);Array(@state[key]).find{|x|x['id']==id};end
    def uid;SecureRandom.hex(16);end
    def mutate(entity,item,operation='upsert',&finished)
      return set_status_text(WorkspaceNative::I18n.mark('Reconecte antes de salvar. Seu rascunho foi preservado.',"Reconecte antes de salvar. Seu rascunho foi preservado.")) if @offline
      return unless @write
      sp=@space
      collection={'note'=>'notes','task'=>'tasks','event'=>'events','board'=>'boards','folder'=>'folders','boardItem'=>'boardItems'}.fetch(entity,nil)
      fresh=operation=='upsert'&&collection&&(!item['id']||!self.item(collection,item['id']))
      async(WorkspaceNative::I18n.mark('Salvando…',"Salvando…"),-> {@api.request('mutate',space:sp,body:{'entity'=>entity,'op'=>operation,'item'=>item})}) do |result|
        if fresh&&result.dig('item','id');@recent_creation||={};@recent_creation.delete_if{|_,at|Time.now-at>3};@recent_creation[result['item']['id']]=Time.now;end
        if entity=='note'&&operation=='delete'&&item['id']==@selected_note;@notes_dirty=false;@note_journal.delete(sp,item['id']);end;finished&.call(result);refresh_state(true)
      end
    end
    def action(name,body,&finished)
      return set_status_text(WorkspaceNative::I18n.mark('Reconecte antes de continuar.',"Reconecte antes de continuar.")) if @offline
      sp=@space
      async(WorkspaceNative::I18n.mark('Sincronizando…',"Sincronizando…"),-> {@api.request(name,space:sp,body:body)}) do |result|
        finished&.call(result);refresh_state(true)
      end
    end
    def allowed_to_change?
      return true unless @notes_dirty
      return false unless persist_current_note
      @notes_dirty=false;true
    end
    def preserve_note_editor?
      return true if @notes_dirty||@note_autosave_inflight
      return false unless @note_draft_controls
      focus=Wx::Window.find_focus rescue nil
      %i[title body].any?{|key|w=@note_draft_controls[key];native_window_alive?(w)&&focus==w}
    end
    def close_view(view)
      super
    end
    # Native modal ownership disables the workspace until dismissal. A second
    # translucent owned top-level window can cover the dialog on Windows and
    # consume its pointer input, especially on mixed-DPI monitor arrangements.
    # Keep the dialog opaque and use wx's native modality, not a shade window.
    def center_workspace_modal(dialog)
      owner=dialog.get_parent
      owner=self unless native_window_alive?(owner)
      rect=owner.get_screen_rect
      point=Wx::Point.new(rect.x+rect.width/2,rect.y+rect.height/2)
      monitor=Wx::Display.get_from_point(point);monitor=0 if monitor<0
      work=Wx::Display.new(monitor).get_client_area
      size=dialog.get_size
      x=(point.x-size.width/2).clamp(work.x,[work.x+work.width-size.width,work.x].max)
      y=(point.y-size.height/2).clamp(work.y,[work.y+work.height-size.height,work.y].max)
      dialog.move(x,y)
    end
    def show_workspace_modal(dialog)
      center_workspace_modal(dialog)
      # ShowModal enters native modality and raises its owned dialog. A single
      # deferred raise after the OS maps it covers MSW/GTK z-order differences.
      dialog.call_after{dialog.raise_window if native_window_alive?(dialog)&&dialog.is_shown_on_screen&&dialog.is_modal}
      dialog.show_modal
    end
    def confirm(text)
      warn WorkspaceNative::I18n.mark("CONFIRM dialog #{text}","CONFIRM dialog {0}") if ENV['DOCK_TRACE']
      @modal_depth=@modal_depth.to_i+1
      d=Wx::Dialog.new(self,Wx::ID_ANY,@brand,size:[480,190],style:Wx::DEFAULT_DIALOG_STYLE)
      d.set_background_colour(@bg);outer=Wx::BoxSizer.new(Wx::VERTICAL)
      label=colored_label(d,text);label.wrap(430);outer.add(label,1,Wx::EXPAND|Wx::ALL,20)
      actions=Wx::BoxSizer.new(Wx::HORIZONTAL);actions.add_stretch_spacer
      cancel_label=WorkspaceNative::I18n.mark('Cancelar',"Cancelar")
      yes_label=WorkspaceNative::I18n.mark('Confirmar',"Confirmar")
      # Real dialog button IDs provide native keyboard traversal and safe
      # Escape/default behavior. Cancel is focused and default (safe choice).
      cancel=Wx::Button.new(d,Wx::ID_CANCEL,cancel_label)
      yes=Wx::Button.new(d,Wx::ID_OK,yes_label)
      [cancel,yes].each{|b|b.set_font(get_font);b.set_min_size([110,40])}
      cancel.evt_button(Wx::ID_CANCEL){d.end_modal(Wx::ID_CANCEL)}
      yes.evt_button(Wx::ID_OK){d.end_modal(Wx::ID_OK)}
      cancel.set_default
      if @debug_file
        @debug_buttons||=[];@debug_buttons<<[cancel_label,cancel]<<[yes_label,yes]
      end
      actions.add(cancel,0,Wx::ALL,8);actions.add(yes,0,Wx::ALL,8);outer.add(actions,0,Wx::EXPAND|Wx::RIGHT|Wx::BOTTOM,10)
      d.set_sizer(outer);d.evt_char_hook{|e|if e.get_key_code==Wx::K_ESCAPE;d.end_modal(Wx::ID_CANCEL);else;e.skip;end}
      cancel.set_focus
      call_after{write_debug} if @debug_file
      show_workspace_modal(d)==Wx::ID_OK
    ensure
      d&.destroy;@modal_depth=[@modal_depth.to_i-1,0].max
    end
    def text(parent,label,value='',multi:false,borderless:false)
      style=multi ? Wx::TE_MULTILINE : 0
      style|=Wx::BORDER_NONE if borderless
      t=Wx::TextCtrl.new(parent,Wx::ID_ANY,value.to_s,style:style)
      t.set_foreground_colour(@fg);t.set_background_colour(@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? orbis_tone('#232d34') : Wx::Colour.new('#0a0a0a'));t.set_font(get_font);t.set_margins(12,multi ? 10 : -1) if t.respond_to?(:set_margins)
      t.set_min_size([-1,multi ? 125 : 30]);t
    end
    # Retain real native text controls, IME, selection, accessibility, and
    # editing events. Paint only the outside border on a parent shell.
    def native_text_shell(parent,control,radius:8,inset:3)
      return control unless @api.orbis?
      shell=Wx::Panel.new(parent,Wx::ID_ANY,style:Wx::BORDER_NONE)
      shell.set_background_colour(parent.get_background_colour);shell.set_background_style(Wx::BG_STYLE_PAINT)
      control.hide;control.reparent(shell)
      box=Wx::BoxSizer.new(Wx::VERTICAL);shell.set_sizer(box);box.add(control,1,Wx::EXPAND|Wx::ALL,inset);control.show
      shell.evt_paint do
        shell.paint_buffered do |dc|
          w,h=shell.get_client_size.width,shell.get_client_size.height
          dc.set_background(Wx::Brush.new(parent.get_background_colour));dc.clear
          dc.set_pen(Wx::Pen.new(control.has_focus? ? @accent : @line));dc.set_brush(Wx::Brush.new(control.get_background_colour));dc.draw_rounded_rectangle(0,0,[w-1,1].max,[h-1,1].max,radius)
        end
      end
      shell.evt_left_down{|e|control.set_focus;e.skip}
      control.evt_set_focus{|e|shell.refresh;e.skip};control.evt_kill_focus{|e|shell.refresh;e.skip}
      shell
    end
    def native_date_format
      return I18n.locale=='en' ? '%m/%d/%Y' : '%d/%m/%Y' if @api.orbis?
      locale=Wx::Locale.get_language_canonical_name(Wx::Locale.get_system_language).to_s rescue WorkspaceNative::I18n.mark('en_US',"en_US")
      locale.downcase.start_with?('pt','es','fr','de','it','en_gb') ? '%d/%m/%Y' : '%m/%d/%Y'
    end
    def native_date_hint
      native_date_format.start_with?('%d') ? 'dd/mm/aaaa' : 'mm/dd/yyyy'
    end
    def parse_native_date(value)
      v=value.to_s.strip
      return '' if v.empty?
      return Date.iso8601(v).to_s if v.match?(/\A\d{4}-\d{2}-\d{2}\z/)
      return Date.strptime(v,native_date_format).to_s if v.match?(/\A\d{1,2}\/\d{1,2}\/\d{4}\z/)
      raise Date::Error,WorkspaceNative::I18n.mark('Data inválida',"Data inválida")
    end
    def validate_native_form!(title,values)
      if title==WorkspaceNative::I18n.mark('Cota alocada',"Cota alocada")
        begin
          quota=Integer(values['quota']);warning=Integer(values['warning'])
          raise ArgumentError unless quota>0&&warning.between?(0,quota)
        rescue ArgumentError,TypeError
          raise ArgumentError,WorkspaceNative::I18n.mark('Informe uma cota positiva e um alerta entre zero e o limite.',"Informe uma cota positiva e um alerta entre zero e o limite.")
        end
        return
      end
      if values.key?('title')&&values['title'].to_s.strip.empty?
        raise ArgumentError,WorkspaceNative::I18n.mark('Informe um título.',"Informe um título.") if title.include?('tarefa')||title.include?('evento')||title.include?('quadro')
      end
      if values.key?('name')&&values['name'].to_s.strip.empty?&&title.match?(/pasta|espaço/i)
        raise ArgumentError,WorkspaceNative::I18n.mark('Informe um nome.',"Informe um nome.")
      end
      return unless title.include?('tarefa')||title.include?('evento')
      task=title.include?('tarefa');start=values['startDate'].to_s;finish=values[task ? 'dueDate' : 'endDate'].to_s
      start_time=values['startTime'].to_s;finish_time=values[task ? 'dueTime' : 'endTime'].to_s
      [start_time,finish_time].each{|time|raise ArgumentError,WorkspaceNative::I18n.mark('Informe um horário válido (HH:MM).',"Informe um horário válido (HH:MM).") unless time.empty?||/\A(?:[01]\d|2[0-3]):[0-5]\d\z/.match?(time)}
      if task
        raise ArgumentError,WorkspaceNative::I18n.mark('Escolha a data correspondente ao horário.',"Escolha a data correspondente ao horário.") if (!start_time.empty?&&start.empty?)||(!finish_time.empty?&&finish.empty?)
        raise ArgumentError,WorkspaceNative::I18n.mark('O prazo deve ser igual ou posterior ao início.',"O prazo deve ser igual ou posterior ao início.") if !start.empty?&&!finish.empty?&&start>finish
        raise ArgumentError,WorkspaceNative::I18n.mark('O horário do prazo não pode ser anterior ao início.',"O horário do prazo não pode ser anterior ao início.") if !start.empty?&&start==finish&&!start_time.empty?&&!finish_time.empty?&&finish_time<start_time
      else
        raise ArgumentError,WorkspaceNative::I18n.mark('Selecione um intervalo válido.',"Selecione um intervalo válido.") if [start,finish,start_time,finish_time].any?(&:empty?)||[finish,finish_time].join('T')<[start,start_time].join('T')
      end
    end
    def form(title,fields,delete_action:nil,subtask_action:nil,task_people:nil)
      @modal_depth+=1
      task=title.include?('tarefa')||title==WorkspaceNative::I18n.mark('Tarefa',"Tarefa");event=title.include?('evento')||title==WorkspaceNative::I18n.mark('Evento',"Evento");grouped=task||event
      if @debug_file;@debug_form_fields={};@debug_form_error=nil;end
      rect=get_screen_rect;monitor=Wx::Display.get_from_point(Wx::Point.new(rect.x+rect.width/2,rect.y+rect.height/2));monitor=0 if monitor<0
      available=Wx::Display.new(monitor).get_client_area.height
      desired=task ? 856 : (event ? 680 : [166+fields.size*79,740].min)
      width=@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 590 : 550
      d=Wx::Dialog.new(self,Wx::ID_ANY,title,size:[width,[desired,[available-30,300].max].min],style:Wx::DEFAULT_DIALOG_STYLE|Wx::RESIZE_BORDER)
      dlg_bg=@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? orbis_tone('#26343b') : Wx::Colour.new('#0a0a0a')
      d.set_background_colour(dlg_bg);d.set_foreground_colour(@fg)
      outer=Wx::BoxSizer.new(Wx::VERTICAL)
      head=Wx::BoxSizer.new(Wx::HORIZONTAL);heading=Wx::BoxSizer.new(Wx::VERTICAL)
      heading.add(small_label(d,@brand.upcase+WorkspaceNative::I18n.mark(' / EDITAR'," / EDITAR"),points:8),0,Wx::BOTTOM,5)
      heading.add(tracked_label(d,title,22,tracking:-0.035,height:29),0,Wx::EXPAND)
      head.add(heading,1,Wx::EXPAND);close_button=button(d,'×',{primary:false}){d.end_modal(Wx::ID_CANCEL)};close_button.set_min_size([28,28]);head.add(close_button,0,Wx::ALIGN_TOP)
      outer.add(head,0,Wx::EXPAND|Wx::TOP|Wx::LEFT|Wx::RIGHT,18);outer.add_spacer(9)
      divider=Wx::Panel.new(d);divider.set_background_colour(@line);divider.set_min_size([-1,1]);outer.add(divider,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,18)
      outer.add_spacer(8);sc=Wx::ScrolledWindow.new(d,Wx::ID_ANY,style:Wx::VSCROLL|Wx::BORDER_NONE);sc.set_background_colour(dlg_bg);sc.set_scroll_rate(0,12);s=Wx::BoxSizer.new(Wx::VERTICAL);sc.set_sizer(s);inputs={};initial_focus=nil
      if @debug_file
        @debug_form_viewport=sc
        sc.evt_scrollwin{|e|e.skip;call_after{write_debug if native_window_alive?(sc)}}
        sc.evt_mousewheel{|e|e.skip;call_after{write_debug if native_window_alive?(sc)}}
      end
      make=->(field,parent,show_caption=true){
        key,caption,value,kind=field
        if task;caption={'startDate'=>WorkspaceNative::I18n.mark('Data de início',"Data de início"),'startTime'=>WorkspaceNative::I18n.mark('Hora de início (opcional)',"Hora de início (opcional)"),'dueDate'=>WorkspaceNative::I18n.mark('Data do prazo',"Data do prazo"),'dueTime'=>WorkspaceNative::I18n.mark('Hora do prazo (opcional)',"Hora do prazo (opcional)"),'recurrence'=>WorkspaceNative::I18n.mark('Recorrência',"Recorrência"),'noteId'=>WorkspaceNative::I18n.mark('Nota relacionada',"Nota relacionada"),'note'=>WorkspaceNative::I18n.mark('Nota relacionada',"Nota relacionada"),'parentId'=>WorkspaceNative::I18n.mark('Tarefa-pai',"Tarefa-pai")}.fetch(key,caption);end
        container=Wx::Panel.new(parent);container.set_background_colour(dlg_bg);v=Wx::BoxSizer.new(Wx::VERTICAL);container.set_sizer(v);v.add(small_label(container,caption,@fg,points:9),0,Wx::BOTTOM,5) if show_caption
        if kind.is_a?(Array)
          display=key=='recurrence' ? kind.map{|v|{'none'=>WorkspaceNative::I18n.mark('Não repetir',"Não repetir"),'daily'=>WorkspaceNative::I18n.mark('Diariamente',"Diariamente"),'weekly'=>WorkspaceNative::I18n.mark('Semanalmente',"Semanalmente"),'monthly'=>WorkspaceNative::I18n.mark('Mensalmente',"Mensalmente")}.fetch(v,v)} : kind.map{|v|v==WorkspaceNative::I18n.mark('Nenhuma',"Nenhuma")&&key=='noteId' ? WorkspaceNative::I18n.mark('Sem nota',"Sem nota") : (v==WorkspaceNative::I18n.mark('Nenhuma',"Nenhuma")&&key=='parentId' ? WorkspaceNative::I18n.mark('Sem tarefa-pai',"Sem tarefa-pai") : v)};w=Wx::Choice.new(container,Wx::ID_ANY,choices:display);w.set_background_colour(@surface);w.set_foreground_colour(@fg);w.set_font(get_font);w.set_min_size([-1,40]);w.set_selection(kind.index(value)||0);inputs[key]=-> {kind[w.get_selection]}
        elsif kind==:date
          # Optional date entry must remain blank rather than requesting an
          # invalid wxDateTime (MSW/GTK can assert on that value).
          w=Wx::Panel.new(container);w.set_background_colour(dlg_bg);date_row=Wx::BoxSizer.new(Wx::HORIZONTAL);w.set_sizer(date_row);display_date=begin;value.to_s.empty? ? '' : Date.iso8601(value.to_s).strftime(native_date_format);rescue Date::Error;value.to_s;end;entry=text(w,caption,display_date);entry.set_hint(native_date_hint);entry.set_tool_tip(WorkspaceNative::I18n.mark('Aceita também AAAA-MM-DD',"Aceita também AAAA-MM-DD"));entry.set_min_size([-1,39]);date_row.add(entry,1,Wx::EXPAND|Wx::RIGHT,4)
          cal_button=button(w,'▦',{points:11.25}) do
            picker=Wx::Dialog.new(d,Wx::ID_ANY,WorkspaceNative::I18n.mark('Selecionar data',"Selecionar data"),size:[320,260]);picker.set_background_colour(@bg);ps=Wx::BoxSizer.new(Wx::VERTICAL)
            date=Date.iso8601(parse_native_date(entry.get_value)) rescue Date.today
            cal=Wx::CalendarCtrl.new(picker,Wx::ID_ANY,date);ps.add(cal,1,Wx::EXPAND|Wx::ALL,8);ps.add(picker.create_button_sizer(Wx::OK|Wx::CANCEL),0,Wx::EXPAND|Wx::ALL,8);picker.set_sizer(ps)
            if picker.show_modal==Wx::ID_OK;entry.set_value(cal.get_date.strftime(native_date_format));end
            picker.destroy
          end
          cal_button.set_min_size([34,39]);date_row.add(cal_button,0,Wx::EXPAND)
          inputs[key]=-> {parse_native_date(entry.get_value)}
        else
          w=text(container,caption,value,multi:kind==:multi);initial_focus=w if task&&key=="title";w.set_hint(WorkspaceNative::I18n.mark('HH:MM',"HH:MM")) if kind==:time
          w.set_min_size([-1,kind==:multi ? 88 : 42]);w.set_hint(WorkspaceNative::I18n.mark('O que precisa ser feito?',"O que precisa ser feito?")) if task&&key=='title';w.set_hint(WorkspaceNative::I18n.mark('Detalhes',"Detalhes")) if task&&key=='description';w.set_hint(WorkspaceNative::I18n.mark('Ex.: Mandelarium',"Ex.: Mandelarium")) if task&&key=='project';w.set_hint(WorkspaceNative::I18n.mark('Nome da pasta',"Nome da pasta")) if title==WorkspaceNative::I18n.mark('Nova pasta',"Nova pasta")&&key=='name'
          inputs[key]=-> {w.get_value}
        end
        @debug_form_fields[key]=w if @debug_file;v.add(w,0,Wx::EXPAND);container
      }
      if task
        singles=[];pairs=[]
        fields.each{|f|%w[title description assignee].include?(f[0]) ? singles<<f : pairs<<f}
        order=%w[status column priority assignee startDate startTime dueDate dueTime project recurrence noteId note parentId]
        pairs.sort_by!{|f|order.index(f[0])||100}
        singles.each{|f|s.add(make.call(f,sc),0,Wx::EXPAND|Wx::ALL,9)}
        if task_people&&@api.orbis?
          people=Wx::BoxSizer.new(Wx::HORIZONTAL);panel=Wx::Panel.new(sc);panel.set_background_colour(dlg_bg);panel.set_sizer(people)
          [['createdByName','createdByAvatar',WorkspaceNative::I18n.mark('Criado por ',"Criado por "),WorkspaceNative::I18n.mark('Criador não registrado',"Criador não registrado")],['assigneeName','assigneeAvatar',WorkspaceNative::I18n.mark('Responsável: ',"Responsável: "),WorkspaceNative::I18n.mark('Sem responsável',"Sem responsável")]].each do |key,avatar,prefix,fallback|
            name=task_people[key].to_s
            unless name.empty?;people.add(native_avatar(panel,{'name'=>name,'avatar'=>task_people[avatar]},25),0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,5);end
            text=name.empty? ? fallback : prefix+name;people.add(small_label(panel,text,points:8),0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,10)
          end
          s.add(panel,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,9)
        end
        rows=pairs.each_slice(2).to_a;rows.each_with_index do |fs,i|
          row=Wx::BoxSizer.new(Wx::HORIZONTAL);fs.each{|f|row.add(make.call(f,sc),1,Wx::EXPAND|Wx::ALL,7)};s.add(row,0,Wx::EXPAND);s.add_spacer(17) if i<rows.size-1
        end
      elsif event
        %w[title startDate startTime endDate endTime notes taskId noteId].each_slice(1) do |keys|
          key=keys.first;next if %w[startTime endTime].include?(key)
          field=fields.find{|f|f[0]==key};next unless field
          if %w[startDate endDate].include?(key)
            group=Wx::Panel.new(sc);group.set_background_colour(dlg_bg);g=Wx::BoxSizer.new(Wx::VERTICAL);group.set_sizer(g)
            g.add(small_label(group,field[1],@fg,points:9),0,Wx::BOTTOM,5);row=Wx::BoxSizer.new(Wx::HORIZONTAL)
            row.add(make.call(field,group,false),2,Wx::EXPAND|Wx::RIGHT,4);other=fields.find{|f|f[0]==(key=='startDate' ? 'startTime' : 'endTime')};row.add(make.call(other,group,false),1,Wx::EXPAND);g.add(row,0,Wx::EXPAND);s.add(group,0,Wx::EXPAND|Wx::ALL,7)
          else;s.add(make.call(field,sc),0,Wx::EXPAND|Wx::ALL,7);end
        end
      else
        fields.each{|f|s.add(make.call(f,sc),0,Wx::EXPAND|Wx::ALL,9)}
      end
      sc.fit_inside;outer.add(sc,1,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,11)
      buttons=Wx::BoxSizer.new(Wx::HORIZONTAL)
      if subtask_action
        buttons.add(button(d,WorkspaceNative::I18n.mark('+ Subtarefa',"+ Subtarefa"),{primary:false}){d.end_modal(Wx::ID_CANCEL);call_after{subtask_action.call}},0,Wx::ALL,8)
      end
      if delete_action
        buttons.add(button(d,WorkspaceNative::I18n.mark('Mover à lixeira',"Mover à lixeira")){if confirm(WorkspaceNative::I18n.mark('Mover este registro à lixeira?',"Mover este registro à lixeira?"));d.end_modal(Wx::ID_CANCEL);call_after{delete_action.call};end},0,Wx::ALL,8)
      end
      status=small_label(d,'',@fg,points:9);status.hide
      show_error=->(message){status.set_label(message);status.wrap(width-40);status.show;d.layout;if @debug_file;@debug_form_error=message;write_debug;end}
      outer.add(status,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,18)
      buttons.add_stretch_spacer;buttons.add(button(d,WorkspaceNative::I18n.mark('Cancelar',"Cancelar")){d.end_modal(Wx::ID_CANCEL)},0,Wx::ALL,8);buttons.add(button(d,WorkspaceNative::I18n.mark('Salvar',"Salvar")){begin;validate_native_form!(title,inputs.transform_values(&:call));d.end_modal(Wx::ID_OK);rescue Date::Error;show_error.call(WorkspaceNative::I18n.mark("Informe uma data válida (#{native_date_hint} ou AAAA-MM-DD).","Informe uma data válida ({0} ou AAAA-MM-DD)."));rescue ArgumentError=>e;show_error.call(e.message);end},0,Wx::ALL,8)
      outer.add(buttons,0,Wx::EXPAND|Wx::ALL,10);d.set_sizer(outer);d.center_on_parent;d.evt_char_hook{|e|if e.get_key_code==Wx::K_ESCAPE;d.end_modal(Wx::ID_CANCEL);else;e.skip;end}
      if initial_focus
        d.evt_show{|event|if event.is_shown;d.call_after{if native_window_alive?(initial_focus);initial_focus.set_focus;initial_focus.set_insertion_point_end;end};end;event.skip}
        initial_focus.set_focus
      end
      call_after{write_debug} if @debug_file
      show_workspace_modal(d)==Wx::ID_OK ? inputs.transform_values(&:call) : nil
    ensure
      if @debug_file;@debug_form_fields=nil;@debug_form_error=nil;@debug_form_viewport=nil;end
      @modal_depth=[@modal_depth-1,0].max
      d&.destroy
    end
    def new_space(default_kind='personal')
      return if @offline||!@is_owner
      kinds=@api.orbis? ? %w[personal work project team] : %w[personal work project]
      f=form(WorkspaceNative::I18n.mark('Criar espaço',"Criar espaço"),[['name',WorkspaceNative::I18n.mark('Nome',"Nome"),'',''],['kind',WorkspaceNative::I18n.mark('Tipo',"Tipo"),default_kind,kinds]])
      return unless f
      async(WorkspaceNative::I18n.mark('Criando espaço…',"Criando espaço…"),-> {@api.request('space_create',body:f)}) do |r|
        @session['spaces']<<r['space'];@spaces.append(r['space']['name']);@spaces.set_selection(@session['spaces'].length-1);broadcast_session_snapshot;switch_space(r['space']['id'])
      end
    end
    def switch_space(id)
      return if @space==id
      if @busy||@voice||!allowed_to_change?
        index=Array(@session['spaces']).index{|sp|sp['id']==@space};@spaces.set_selection(index) if index
        return
      end
      snapshot_ratios;save_layout
      AudioEngine.stop(self)
      @images.dispose;@images=ImageCache.new(@api,@queue);@space=id;@state={};@revision=-1;@folder='';@selected_note=nil;@pending_note_draft=nil;@note_draft_controls=nil;@note_list_refresh=nil;@board=nil;@channel=saved_chat_room(@pref_file,@space);@chat_draft='';@chat_files=[];@chat_scroll_by_room={}
      @ai_draft='';@ai_manual='';@ai_context={'notes'=>[],'tasks'=>[],'files'=>[]};@ai_job=nil;@ai_submit_pending=nil
      index=Array(@session['spaces']).index{|sp|sp['id']==id};@spaces.set_selection(index) if index
      restore_space_layout if respond_to?(:restore_space_layout)
      update_crumb;refresh_tools(all:true);refresh_state(true)
    end
    def flush_deferred_resize_refresh
      return unless @deferred_resize_refresh
      return if @session_revoked||@modal_depth.to_i>0||@drag||@voice||@canvas_drag
      @deferred_resize_refresh=false
      preserve=preserve_note_editor?
      @note_list_refresh&.call if preserve
      refresh_tools(except:preserve ? ['notes'] : [])
    end
    def refresh_one_tool(view,force:false)
      pr=@tool_refreshers&.fetch(view,nil);return unless pr
      if force||@layout_model.leaves.include?(view)
        pr.call;(@dirty_tool_views||={}).delete(view)
      else
        (@dirty_tool_views||={})[view]=true
      end
    end
    def refresh_visible_dirty_tools
      dirty=@dirty_tool_views||={}
      @layout_model.leaves.each do |view|
        next unless dirty[view]
        if view=='notes'&&preserve_note_editor?;@note_list_refresh&.call;dirty.delete(view)
        else;refresh_one_tool(view);end
      end
    end
    def refresh_tools(except:[],all:false)
      restore_resize_layouts if resize_in_progress?
      (@tool_refreshers||{}).each_key{|view|refresh_one_tool(view,force:all) unless except.include?(view)}
      update_splitter_motion_mode if respond_to?(:update_splitter_motion_mode)
    end
    def mount_tool(view,parent,&render)
      panel=Wx::Panel.new(parent);panel.set_background_colour(@bg)
      panel.set_sizer(Wx::BoxSizer.new(Wx::VERTICAL))
      @tool_refreshers||={}
      @tool_refreshers[view]=proc do
        next unless native_window_alive?(panel)
        frozen=Wx::PLATFORM=='WXMSW'&&panel.is_shown_on_screen
        panel.freeze if frozen
        begin
          s=panel.get_sizer;s.clear(true);render.call(panel,s);panel.layout;(@dirty_tool_views||={}).delete(view)
        ensure
          panel.thaw if frozen&&native_window_alive?(panel)
        end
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
        show_context(l,commands.transform_values{|cb|-> {cb.call(r)}}) unless commands.empty?
      end
      s.add(l,1,Wx::EXPAND|Wx::ALL,4);l
    end
    def build_tool(view,parent)
      mount_tool(view,parent) do |p,s|
        s.add(colored_label(p,LABELS[view],large:true),0,Wx::ALL,9)
        if @space.empty?;s.add(colored_label(p,WorkspaceNative::I18n.mark('Selecione ou crie um espaço.',"Selecione ou crie um espaço.")),0,Wx::ALL,5);next;end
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
      counts={WorkspaceNative::I18n.mark('Tarefas',"Tarefas")=>rows('tasks').count{|x|x['status']!='done'},WorkspaceNative::I18n.mark('Notas',"Notas")=>rows('notes').size,WorkspaceNative::I18n.mark('Eventos',"Eventos")=>rows('events').size,WorkspaceNative::I18n.mark('Arquivos',"Arquivos")=>rows('files').size,WorkspaceNative::I18n.mark('Mensagens',"Mensagens")=>rows('messages').size}
      counts.each{|k,v|s.add(colored_label(p,"#{k}: #{v}"),0,Wx::ALL,10)}
      toolbar(p,s,[[WorkspaceNative::I18n.mark('+ Tarefa',"+ Tarefa"),@write,-> {edit_task}],[WorkspaceNative::I18n.mark('+ Nota',"+ Nota"),@write,-> {new_note}],[WorkspaceNative::I18n.mark('Sincronizar',"Sincronizar"),true,-> {refresh_state(true)}]])
      s.add(colored_label(p,WorkspaceNative::I18n.mark('Tarefas pendentes',"Tarefas pendentes")),0,Wx::ALL,8)
      list(p,s,'tasks',[[WorkspaceNative::I18n.mark('Tarefa',"Tarefa"),260,->(r){r['title']}],[WorkspaceNative::I18n.mark('Prazo',"Prazo"),110,->(r){r['dueDate']}]],rows('tasks').select{|r|r['status']!='done'},{WorkspaceNative::I18n.mark('Editar',"Editar")=>->(r){edit_task(r)}},->(r){edit_task(r)})
    end
    def new_note
      return unless @write&&allowed_to_change?
      return create_local_note unless note_autosave_enabled?
      id=uid
      mutate('note',{'id'=>id,'title'=>WorkspaceNative::I18n.mark('Nova nota',"Nova nota"),'body'=>'','links'=>[]}) do |r|
        @selected_note=r.dig('item','id')||id
        navigate('notes') unless @layout_model.leaves.include?('notes')
      end
    end
    def note_form(n)
      f=form(WorkspaceNative::I18n.mark('Editar nota',"Editar nota"),[['title',WorkspaceNative::I18n.mark('Título',"Título"),n['title'],''],['body',WorkspaceNative::I18n.mark('Texto',"Texto"),n['body'],:multi],['links',WorkspaceNative::I18n.mark('IDs de notas relacionadas (separados por vírgula)',"IDs de notas relacionadas (separados por vírgula)"),Array(n['links']).join(', '),'']])
      return unless f
      f['links']=f['links'].split(',').map(&:strip).reject(&:empty?);mutate('note',n.merge(f))
    end
    def notes(p,s)
      toolbar(p,s,[[WorkspaceNative::I18n.mark('+ Nota',"+ Nota"),@write,-> {new_note}],[WorkspaceNative::I18n.mark('Lixeira',"Lixeira"),true,-> {if allowed_to_change?;@notes_trash=!@notes_trash;@tool_refreshers['notes'].call;end}]])
      search=text(p,'','');s.add(search,0,Wx::EXPAND|Wx::ALL,5)
      records=rows('notes',trash:!!@notes_trash)
      if @notes_trash
        list(p,s,'notes',[[WorkspaceNative::I18n.mark('Título',"Título"),280,->(r){r['title']}]],records,{WorkspaceNative::I18n.mark('Restaurar',"Restaurar")=>->(r){mutate('note',{'id'=>r['id']},'restore')}})
        return
      end
      @selected_note=records.first&.fetch('id',nil) unless records.any?{|r|r['id']==@selected_note}
      splitter=Wx::SplitterWindow.new(p,Wx::ID_ANY,style:Wx::SP_LIVE_UPDATE|Wx::SP_3DSASH)
      left=Wx::Panel.new(splitter);right=Wx::Panel.new(splitter);ls=Wx::BoxSizer.new(Wx::VERTICAL);rs=Wx::BoxSizer.new(Wx::VERTICAL);left.set_sizer(ls);right.set_sizer(rs)
      cmd={WorkspaceNative::I18n.mark('Abrir',"Abrir")=>->(r){if allowed_to_change?;@selected_note=r['id'];@tool_refreshers['notes'].call;end},WorkspaceNative::I18n.mark('Vincular',"Vincular")=>->(r){link_note(r)},WorkspaceNative::I18n.mark('Duplicar',"Duplicar")=>->(r){mutate('note',r.slice('title','body','links').merge('id'=>uid))},WorkspaceNative::I18n.mark('Mover à lixeira',"Mover à lixeira")=>->(r){mutate('note',{'id'=>r['id']},'delete') if confirm(WorkspaceNative::I18n.mark('Mover esta nota à lixeira?',"Mover esta nota à lixeira?"))}}
      l=list(left,ls,'notes',[[WorkspaceNative::I18n.mark('Título',"Título"),210,->(r){r['title']}]],records,cmd,cmd[WorkspaceNative::I18n.mark('Abrir',"Abrir")])
      l.evt_list_item_selected(l.get_id){|e|r=records[e.get_index];if r&&r['id']!=@selected_note&&allowed_to_change?;@selected_note=r['id'];call_after{@tool_refreshers['notes'].call};end}
      search.evt_text(search.get_id){|_|q=search.get_value.downcase;l.delete_all_items;records.replace(rows('notes').select{|n|[n['title'],n['body']].join(' ').downcase.include?(q)});records.each_with_index{|n,i|l.insert_item(i,n['title'])}}
      n=item('notes',@selected_note)
      if n
        title=text(right,WorkspaceNative::I18n.mark('Título',"Título"),n['title']);body=text(right,WorkspaceNative::I18n.mark('Texto',"Texto"),n['body'],multi:true)
        title.enable(@write);body.enable(@write)
        rs.add(title,0,Wx::EXPAND|Wx::ALL,6);rs.add(body,1,Wx::EXPAND|Wx::ALL,6)
        title.evt_text(title.get_id){|_|@notes_dirty=true};body.evt_text(body.get_id){|_|@notes_dirty=true}
        toolbar(right,rs,[[WorkspaceNative::I18n.mark('Salvar nota',"Salvar nota"),@write,-> {mutate('note',n.merge('title'=>title.get_value,'body'=>body.get_value))}],[WorkspaceNative::I18n.mark('Vincular',"Vincular"),@write,-> {link_note(n)}]])
        Array(n['links']).each{|id|related=item('notes',id);next unless related;rs.add(button(right,"↗ #{related['title']}"){if allowed_to_change?;@selected_note=id;@tool_refreshers['notes'].call;end},0,Wx::EXPAND|Wx::ALL,2)}
      else;rs.add(colored_label(right,WorkspaceNative::I18n.mark('Escolha ou crie uma nota.',"Escolha ou crie uma nota.")),0,Wx::ALL,8);end
      splitter.set_minimum_pane_size(85);splitter.split_vertically(left,right,180);s.add(splitter,1,Wx::EXPAND|Wx::ALL,4)
    end
    def link_note(n)
      others=rows('notes').reject{|x|x['id']==n['id']}
      names=others.map{|x|x['title']+" — "+x['id'][0,6]}
      return if names.empty?
      f=form(WorkspaceNative::I18n.mark('Vincular nota',"Vincular nota"),[['target',WorkspaceNative::I18n.mark('Nota relacionada',"Nota relacionada"),names.first,names]])
      return unless f
      target=others[names.index(f['target'])]['id'];mutate('note',n.merge('links'=>(Array(n['links'])+[target]).uniq))
    end
    def distinct_choice_labels(records,reserved:[])
      bases=records.map{|r|yield(r).to_s};counts=bases.tally
      records.each_with_index.map{|r,i|(counts[bases[i]]>1||reserved.include?(bases[i])) ? "#{bases[i]} · #{r['id'].to_s[0,6]}" : bases[i]}
    end
    def next_task_order
      [1_000_000_000,rows('tasks').map{|r|r['order'].to_i}.max.to_i+1].min
    end
    def edit_task(t=nil)
      return unless @write
      t||={'id'=>uid,'title'=>'','description'=>'','priority'=>'normal','status'=>'todo','recurrence'=>'none','dueDate'=>'','startDate'=>'','dueTime'=>'','startTime'=>'','project'=>'','noteId'=>'','parentId'=>''}
      notes=rows('notes');note_options={WorkspaceNative::I18n.mark('Nenhuma',"Nenhuma")=>''}.merge(distinct_choice_labels(notes,reserved:[WorkspaceNative::I18n.mark('Nenhuma',"Nenhuma")]){|n|n['title']}.zip(notes.map{|n|n['id']}).to_h)
      parents=rows('tasks').reject{|r|r['id']==t['id']||r['parentId']==t['id']};parent_options={WorkspaceNative::I18n.mark('Nenhuma',"Nenhuma")=>''}.merge(distinct_choice_labels(parents,reserved:[WorkspaceNative::I18n.mark('Nenhuma',"Nenhuma")]){|r|r['title']}.zip(parents.map{|r|r['id']}).to_h)
      existing=!!item('tasks',t['id']);f=form(existing ? WorkspaceNative::I18n.mark('Editar tarefa',"Editar tarefa") : WorkspaceNative::I18n.mark('Nova tarefa',"Nova tarefa"),[['title',WorkspaceNative::I18n.mark('Título',"Título"),t['title'],''],['description',WorkspaceNative::I18n.mark('Descrição',"Descrição"),t['description'],:multi],['priority',WorkspaceNative::I18n.mark('Prioridade',"Prioridade"),PRIORITIES[t['priority']]||WorkspaceNative::I18n.mark('Normal',"Normal"),PRIORITIES.values],['status',WorkspaceNative::I18n.mark('Status',"Status"),TASK_STATUS[t['status']]||WorkspaceNative::I18n.mark('A fazer',"A fazer"),TASK_STATUS.values],['startDate',WorkspaceNative::I18n.mark('Início',"Início"),t['startDate'],:date],['startTime',WorkspaceNative::I18n.mark('Hora de início',"Hora de início"),t['startTime'],:time],['dueDate',WorkspaceNative::I18n.mark('Prazo',"Prazo"),t['dueDate'],:date],['dueTime',WorkspaceNative::I18n.mark('Hora do prazo',"Hora do prazo"),t['dueTime'],:time],['recurrence',WorkspaceNative::I18n.mark('Repetição',"Repetição"),t['recurrence'],RECURRENCES],['project',WorkspaceNative::I18n.mark('Projeto',"Projeto"),t['project'],''],['noteId',WorkspaceNative::I18n.mark('Nota vinculada',"Nota vinculada"),note_options.key(t['noteId'])||WorkspaceNative::I18n.mark('Nenhuma',"Nenhuma"),note_options.keys],['parentId',WorkspaceNative::I18n.mark('Tarefa pai',"Tarefa pai"),parent_options.key(t['parentId'])||WorkspaceNative::I18n.mark('Nenhuma',"Nenhuma"),parent_options.keys]],delete_action:existing ? -> {mutate('task',{'id'=>t['id']},'delete')} : nil,subtask_action:existing ? -> {edit_task({'id'=>uid,'title'=>'','description'=>'','status'=>'todo','priority'=>'normal','recurrence'=>'none','project'=>t['project'].to_s,'parentId'=>t['id']})} : nil)
      return unless f
      f['priority']=PRIORITIES.key(f['priority']);f['status']=TASK_STATUS.key(f['status']);f['noteId']=note_options[f['noteId']];f['parentId']=parent_options[f['parentId']]
      updated=t.merge(f);updated['order']=next_task_order if updated['order'].nil?
      if f['status']=='done'&&t['status']!='done';action('task_complete',{'id'=>t['id'],'item'=>updated})
      else;mutate('task',updated);end
    end
    def tasks(p,s)
      toolbar(p,s,[[WorkspaceNative::I18n.mark('+ Tarefa',"+ Tarefa"),@write,-> {edit_task}],[WorkspaceNative::I18n.mark('Pendentes / Todas',"Pendentes / Todas"),true,-> {@tasks_filter=@tasks_filter=='all' ? 'open' : 'all';@tool_refreshers['tasks'].call}]])
      records=rows('tasks').select{|r|@tasks_filter=='all'||r['status']!='done'}
      cmd={WorkspaceNative::I18n.mark('Editar',"Editar")=>->(r){edit_task(r)},WorkspaceNative::I18n.mark('Concluir',"Concluir")=>->(r){action('task_complete',{'id'=>r['id']})},WorkspaceNative::I18n.mark('Prioridade alta',"Prioridade alta")=>->(r){mutate('task',r.merge('priority'=>'high'))},WorkspaceNative::I18n.mark('Criar subtarefa',"Criar subtarefa")=>->(r){edit_task({'id'=>uid,'title'=>'','status'=>'todo','priority'=>'normal','recurrence'=>'none','parentId'=>r['id']})},WorkspaceNative::I18n.mark('Duplicar',"Duplicar")=>->(r){mutate('task',r.merge('id'=>uid,'title'=>r['title']+WorkspaceNative::I18n.mark(' (cópia)'," (cópia)"),'status'=>'todo'))},WorkspaceNative::I18n.mark('Mover à lixeira',"Mover à lixeira")=>->(r){mutate('task',{'id'=>r['id']},'delete') if confirm(WorkspaceNative::I18n.mark('Mover tarefa à lixeira?',"Mover tarefa à lixeira?"))}}
      list(p,s,'tasks',[[WorkspaceNative::I18n.mark('Tarefa',"Tarefa"),260,->(r){r['title']}],[WorkspaceNative::I18n.mark('Status',"Status"),100,->(r){TASK_STATUS[r['status']]}],[WorkspaceNative::I18n.mark('Prioridade',"Prioridade"),90,->(r){PRIORITIES[r['priority']]}],[WorkspaceNative::I18n.mark('Prazo',"Prazo"),120,->(r){[r['dueDate'],r['dueTime']].compact.join(' ')}]],records,@write ? cmd : {},->(r){edit_task(r) if @write})
    end
    def kanban(p,s)
      cols=Array(@state['kanbanColumns']);cols=TASK_STATUS.map{|id,title|{'id'=>id,'title'=>title,'kind'=>id}} if cols.empty?
      toolbar(p,s,[[WorkspaceNative::I18n.mark('+ Tarefa',"+ Tarefa"),@write,-> {edit_task}],[WorkspaceNative::I18n.mark('Configurar colunas',"Configurar colunas"),@api.orbis?&&@is_owner,-> {edit_columns(cols)}]])
      row=Wx::BoxSizer.new(Wx::HORIZONTAL)
      cols.each do |c|
        panel=Wx::Panel.new(p);panel.set_background_colour(@surface);v=Wx::BoxSizer.new(Wx::VERTICAL);v.add(colored_label(panel,c['title']),0,Wx::ALL,5)
        rs=rows('tasks').select{|t|(t['kanbanColumnId']||t['status'])==c['id']}
        cmds=cols.to_h{|dest|[WorkspaceNative::I18n.mark("Mover → #{dest['title']}","Mover → {0}"),->(t){move_task(t,dest)}]}
        l=list(panel,v,'tasks',[[WorkspaceNative::I18n.mark('Cartão',"Cartão"),170,->(r){r['title']}]],rs,@write ? cmds : {},->(r){edit_task(r) if @write})
        if @write
          l.evt_list_begin_drag(l.get_id) do |ev|
            t=rs[ev.get_index];next unless t
            data=Wx::TextDataObject.new(WorkspaceNative::I18n.mark("workspace-task:#{t['id']}","workspace-task:{0}"))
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
      f=form(WorkspaceNative::I18n.mark('Editar colunas',"Editar colunas"),[['titles',WorkspaceNative::I18n.mark('Uma linha ID|nome|categoria (todo/doing/done)',"Uma linha ID|nome|categoria (todo/doing/done)"),cols.map{|c|[c['id'],c['title'],c['kind']].join('|')}.join("\n"),:multi]])
      return unless f
      revised=f['titles'].lines.map{|l|id,title,kind=l.strip.split('|',3);{'id'=>id.to_s.empty? ? uid : id,'title'=>title,'kind'=>kind}}
      moves={};removed=cols.reject{|c|revised.any?{|x|x['id']==c['id']}}
      removed.each{|c|target=revised.find{|x|x['kind']==c['kind']};moves[c['id']]=target['id'] if target}
      return unless confirm(WorkspaceNative::I18n.mark('Salvar as colunas e mover os cartões das colunas removidas?',"Salvar as colunas e mover os cartões das colunas removidas?"))
      action('kanban_columns',{'columns'=>revised,'moves'=>moves,'expectedColumns'=>cols})
    end
    def edit_event(e=nil)
      existing=!!e
      e||={'id'=>uid,'title'=>'','start'=>@calendar.to_s+'T09:00:00','end'=>@calendar.to_s+'T10:00:00','notes'=>'','taskId'=>'','noteId'=>''}
      ns={WorkspaceNative::I18n.mark('Sem nota',"Sem nota")=>''};rows('notes').each{|r|ns[r['title']+' · '+r['id'][0,5]]=r['id']}
      ts={WorkspaceNative::I18n.mark('Sem tarefa',"Sem tarefa")=>''};rows('tasks').each{|r|ts[r['title']+' · '+r['id'][0,5]]=r['id']}
      start=Time.parse(e['start']).getlocal rescue Time.now;finish=Time.parse(e['end']).getlocal rescue start+3600
      f=form(existing ? WorkspaceNative::I18n.mark('Editar evento',"Editar evento") : WorkspaceNative::I18n.mark('Novo evento',"Novo evento"),[['title',WorkspaceNative::I18n.mark('Título',"Título"),e['title'],''],['notes',WorkspaceNative::I18n.mark('Notas',"Notas"),e['notes'],:multi],['startDate',WorkspaceNative::I18n.mark('Início',"Início"),start.strftime('%Y-%m-%d'),:date],['startTime',WorkspaceNative::I18n.mark('Hora de início',"Hora de início"),start.strftime('%H:%M'),:time],['endDate',WorkspaceNative::I18n.mark('Fim',"Fim"),finish.strftime('%Y-%m-%d'),:date],['endTime',WorkspaceNative::I18n.mark('Hora de fim',"Hora de fim"),finish.strftime('%H:%M'),:time],['taskId',WorkspaceNative::I18n.mark('Tarefa',"Tarefa"),ts.key(e['taskId'])||WorkspaceNative::I18n.mark('Sem tarefa',"Sem tarefa"),ts.keys],['noteId',WorkspaceNative::I18n.mark('Nota',"Nota"),ns.key(e['noteId'])||WorkspaceNative::I18n.mark('Sem nota',"Sem nota"),ns.keys]],delete_action:existing ? -> {mutate('event',{'id'=>e['id']},'delete')} : nil)
      if f
        from=Time.parse(f.delete('startDate')+'T'+f.delete('startTime')).getutc;to=Time.parse(f.delete('endDate')+'T'+f.delete('endTime')).getutc
        raise WorkspaceNative::I18n.mark('Selecione um intervalo válido.',"Selecione um intervalo válido.") if to<from
        f['start']=from.iso8601;f['end']=to.iso8601;f['taskId']=ts[f['taskId']];f['noteId']=ns[f['noteId']];mutate('event',e.merge(f))
      end
    end
    def calendar(p,s)
      toolbar(p,s,[['‹',true,-> { @calendar=@calendar<<1;@tool_refreshers['calendar'].call }],[@calendar.strftime('%Y / %m'),true,-> {@calendar=Date.today;@tool_refreshers['calendar'].call}],['›',true,-> {@calendar=@calendar>>1;@tool_refreshers['calendar'].call}],[WorkspaceNative::I18n.mark('+ Evento',"+ Evento"),@write,-> {edit_event}],[WorkspaceNative::I18n.mark('+ Tarefa',"+ Tarefa"),@write,-> {edit_task({'id'=>uid,'title'=>'','status'=>'todo','priority'=>'normal','recurrence'=>'none','dueDate'=>@calendar.to_s})}]])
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
      list(p,s,'events',[[WorkspaceNative::I18n.mark('Evento',"Evento"),230,->(r){r['title']}],[WorkspaceNative::I18n.mark('Hora',"Hora"),75,->(r){r['start'].to_s[11,5]}]],records,{WorkspaceNative::I18n.mark('Editar',"Editar")=>->(r){edit_event(r)},WorkspaceNative::I18n.mark('Excluir',"Excluir")=>->(r){mutate('event',{'id'=>r['id']},'delete') if confirm(WorkspaceNative::I18n.mark('Excluir evento?',"Excluir evento?"))}},->(r){edit_event(r)})
    end
    def timeline(p,s)
      toolbar(p,s,[[WorkspaceNative::I18n.mark('14 dias',"14 dias"),true,-> {@timeline_days=14;@tool_refreshers['timeline'].call}],[WorkspaceNative::I18n.mark('31 dias',"31 dias"),true,-> {@timeline_days=31;@tool_refreshers['timeline'].call}],[WorkspaceNative::I18n.mark('90 dias',"90 dias"),true,-> {@timeline_days=90;@tool_refreshers['timeline'].call}]])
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
      @modal_depth+=1
      d=Wx::FileDialog.new(self,WorkspaceNative::I18n.mark('Escolher arquivos',"Escolher arquivos"),style:Wx::FD_OPEN|Wx::FD_FILE_MUST_EXIST|Wx::FD_MULTIPLE)
      result=d.show_modal==Wx::ID_OK ? d.get_paths : []
      warn(WorkspaceNative::I18n.mark("Test file picker returned #{result.size} file(s)","Test file picker returned {0} file(s)")) if @debug_file
      result
    ensure
      @modal_depth=[@modal_depth-1,0].max;d&.destroy
    end
    def upload_files(paths,folder:'',channel:nil,&finished)
      return if paths.empty?||!@write
      warn(WorkspaceNative::I18n.mark("Test upload starts #{paths.size} file(s); busy=#{@busy}","Test upload starts {0} file(s); busy={1}")) if @debug_file
      sp=@space
      async(WorkspaceNative::I18n.mark('Enviando arquivos originais…',"Enviando arquivos originais…"),-> {paths.map{|path|@api.upload(sp,path,folder:folder,channel:channel)}}) do |files|
        finished&.call(files);refresh_state(true)
      end
    end
    def save_file(f)
      d=Wx::FileDialog.new(self,WorkspaceNative::I18n.mark('Salvar original',"Salvar original"),default_file:File.basename(f['filename']),style:Wx::FD_SAVE|Wx::FD_OVERWRITE_PROMPT)
      return unless d.show_modal==Wx::ID_OK
      dest=d.get_path;sp=@space
      async(WorkspaceNative::I18n.mark('Baixando original verificado…',"Baixando original verificado…"),-> {@api.download(sp,f,dest)}){set_status_text("Salvo: #{dest}")}
    ensure;d&.destroy;end
    def preview_attachment(f,img)
      return open_image_viewer(f) if respond_to?(:image_file?)&&image_file?(f)
      d=Wx::Dialog.new(self,Wx::ID_ANY,f['filename'].to_s,size:[740,600],style:Wx::DEFAULT_DIALOG_STYLE|Wx::RESIZE_BORDER)
      d.set_background_colour(@bg)
      box=Wx::BoxSizer.new(Wx::VERTICAL);ratio=[680.0/img.get_width,470.0/img.get_height,1.0].min
      bm=Wx::Bitmap.new(img.scale([(img.get_width*ratio).round,1].max,[(img.get_height*ratio).round,1].max))
      box.add(Wx::StaticBitmap.new(d,Wx::ID_ANY,bm),1,Wx::ALIGN_CENTER|Wx::ALL,12)
      box.add(button(d,WorkspaceNative::I18n.mark('↓ Baixar original',"↓ Baixar original")){save_file(f)},0,Wx::ALIGN_RIGHT|Wx::ALL,12)
      d.set_sizer(box);d.show_modal
    ensure
      d&.destroy
    end
    def valid_chat_room_id?(room)
      room.is_a?(String)&&(room=='general'||room.match?(/\A[0-9a-f]{32}\z/i))
    end
    def saved_chat_room(preference,space)
      return 'general' unless @api.orbis?&&preference
      saved=JSON.parse(File.read(preference))
      rooms=saved['chat_rooms']
      room=rooms[space] if rooms.is_a?(Hash)
      valid_chat_room_id?(room) ? room : 'general'
    rescue StandardError
      'general'
    end
    def chat_view_position(sc)
      start=sc.get_view_start
      y=start.respond_to?(:y) ? start.y : start[1]
      virtual=sc.get_virtual_size;vh=virtual.respond_to?(:height) ? virtual.height : virtual[1]
      bottom=([vh-sc.get_client_size.height,0].max/15.0).ceil
      # Preserve reading position when away from the bottom; otherwise follow
      # subsequent messages. A fresh room defaults to following live messages.
      {'y'=>y,'bottom'=>y>=bottom-1}
    end
    def chat(p,s)
      # First render may precede the first authenticated state reply. Do not
      # reset a saved private-room selection until the host authorizes rooms.
      if @api.orbis?&&@state.empty?;s.add(small_label(p,WorkspaceNative::I18n.mark('Carregando salas…',"Carregando salas…")),0,Wx::ALL,12);return;end
      channels=Array(@state['chatChannels']);channels=[{'id'=>'general','title'=>WorkspaceNative::I18n.mark('Geral',"Geral")}] if channels.empty?
      @channel='general' unless channels.any?{|c|c['id']==@channel}
      current=channels.find{|c|c['id']==@channel}||channels.first;@channel=current['id']
      @chat_files||=[];@chat_draft||=''
      sp=@space;room=@channel
      compact=@layout_model.leaves.size>1||tool_width('chat')<760
      dense=@api.orbis?&&@compact_layout&&compact
      inline_composer=@api.orbis?&&tool_width('chat')>=700&&!dense
      margin=@layout_model.leaves.size==1 ? 26 : (dense ? 8 : 12)
      add_paths=->(paths) do
        next unless @write&&sp==@space&&room==@channel
        upload_files(paths,channel:room) do |files|
          next unless sp==@space&&room==@channel
          @chat_files+=files.select{|f|!@api.orbis?||(f['channelId']||'general')==room}.map{|f|f['id']}
          @tool_refreshers['chat'].call
        end
      end
      actions=[[WorkspaceNative::I18n.mark('+ Anexos',"+ Anexos"),@write,-> {add_paths.call(pick_files)},{primary:false}]]
      actions<<[WorkspaceNative::I18n.mark('Gerenciar salas',"Gerenciar salas"),true,-> {edit_channels(channels)},{primary:false}] if @api.orbis?&&@is_owner
      toolbar(p,s,actions) if !compact||inline_composer 
      if @api.orbis?
        @debug_chat_rooms={} if @debug_file
        switch_room=->(c) do
          next true if c['id']==@channel
          if @busy||@voice;set_status_text(WorkspaceNative::I18n.mark('Conclua o envio ou gravação antes de trocar de sala.',"Conclua o envio ou gravação antes de trocar de sala."));next false;end
          if (!@chat_draft.to_s.empty?||!@chat_files.empty?)&&!confirm(WorkspaceNative::I18n.mark('Descartar o rascunho e a seleção de anexos desta sala? Os arquivos originais permanecem salvos.',"Descartar o rascunho e a seleção de anexos desta sala? Os arquivos originais permanecem salvos."));next false;end
          AudioEngine.stop(self)
          @channel=c['id'];@chat_draft='';@chat_files=[];save_layout;@tool_refreshers['chat'].call;true
        end
        if dense
          # One native choice row keeps history visible even with many rooms
          # or a storage warning. Same permission and draft guard as chips.
          rooms=Wx::BoxSizer.new(Wx::HORIZONTAL)
          labels=channels.map{|c|(c['restricted'] ? '↳ ' : '# ')+c['title']}
          selector=choice_control(p,Wx::ID_ANY,choices:labels);selector.set_min_size([86,28]);selector.set_selection(channels.index{|c|c['id']==room}||0)
          selector.set_tool_tip((current['restricted'] ? I18n.mark('Sala privada · ') : I18n.mark('Conversa geral · '))+current['title'])
          selector.evt_choice(selector.get_id) do
            idx=selector.get_selection;c=idx&&idx>=0 ? channels[idx] : nil
            unless c&&switch_room.call(c)
              selector.set_selection(channels.index{|item|item['id']==@channel}||0) if native_window_alive?(selector)
            end
          end
          @debug_chat_selector=selector if @debug_file;rooms.add(selector,1,Wx::EXPAND)
          if @is_owner
            manage=button(p,I18n.mark('Gerenciar salas'),{primary:false,points:8}){edit_channels(channels)}
            manage.set_min_size([[I18n.render(I18n.mark('Gerenciar salas')).length*6+12,75].max.clamp(75,112),28]);rooms.add(manage,0,Wx::LEFT,4)
          end
        else
          @debug_chat_selector=nil
          rooms=wrap_sizer
          channels.each do |c|
            label=(c['restricted'] ? '↳ ' : '# ')+c['title'];room_btn=button(p,label,{primary:c['id']==room}){switch_room.call(c)}
            @debug_chat_rooms[c['id']]=room_btn if @debug_file;room_btn.set_min_size([label.size*8+24,30]);rooms.add(room_btn,0,Wx::RIGHT|Wx::BOTTOM,6)
          end
        end
        s.add(rooms,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,margin)
        s.add(small_label(p,(current['restricted'] ? WorkspaceNative::I18n.mark('Sala privada · ',"Sala privada · ") : WorkspaceNative::I18n.mark('Conversa geral · ',"Conversa geral · "))+current['title']),0,Wx::LEFT|Wx::RIGHT,margin) unless dense;s.add_spacer(dense ? 4 : (compact ? 8 : 14))
      end
      messages=rows('messages').select{|m|(m['channelId']||'general')==room}.sort_by{|m|m['createdAt'].to_s};@chat_thumbnail_count=0
      chat_fill=@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? orbis_tone('#202930') : Wx::Colour.new('#060606')
      frame=bordered_card(p,chat_fill);frame.instance_variable_set(:@visual_radius,@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 10 : 0);frame.instance_variable_set(:@visual_border_colour,@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? orbis_tone('#40515a') : Wx::Colour.new('#333333'))
      frame_layout=Wx::BoxSizer.new(Wx::VERTICAL);frame.set_sizer(frame_layout)
      sc=Wx::ScrolledWindow.new(frame,Wx::ID_ANY,style:Wx::VSCROLL|Wx::BORDER_NONE);sc.set_background_colour(chat_fill);sc.set_scroll_rate(0,15);frame_layout.add(sc,1,Wx::EXPAND|Wx::ALL,@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 3 : 1)
      @chat_history_view=sc
      @chat_scroll_by_room||={};scroll_key=[sp,room]
      remember_scroll=-> do
        if native_window_alive?(sc)&&@chat_history_view.equal?(sc)&&@space==sp&&@channel==room
          @chat_scroll_by_room[scroll_key]=chat_view_position(sc);write_debug if @debug_file
        end
      end
      sc.evt_scrollwin{|e|e.skip;call_after{remember_scroll.call}}
      sc.evt_mousewheel{|e|e.skip;call_after{remember_scroll.call}}
      messages_sizer=Wx::BoxSizer.new(Wx::VERTICAL);sc.set_sizer(messages_sizer)
      messages_sizer.add_stretch_spacer unless @api.orbis?
      messages_sizer.add_spacer(dense ? 3 : 10) if @api.orbis?
      max_card_width=[tool_width('chat')-margin*2-(compact ? 18 : 30)-12,100].max
      messages.each do |m|
        own=!@api.orbis?||m['authorId']==@session.dig('profile','id')
        author=@api.orbis? ? (@orbis_members||[]).find{|x|x['id']==m['authorId']} : nil
        card=bordered_card(sc,@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? (own ? (@accent_surface||@surface) : orbis_tone('#28373e')) : Wx::Colour.new('#1a1a1a'));card.instance_variable_set(:@visual_outer_colour,chat_fill);card.instance_variable_set(:@visual_radius,@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 11 : 6);card.instance_variable_set(:@visual_border_colour,@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? (own ? (@accent_base||@accent) : @line) : Wx::Colour.new('#444444'));cs=Wx::BoxSizer.new(Wx::VERTICAL);card.set_sizer(cs)
        stamp=begin;Time.parse(m['createdAt'].to_s).getlocal.strftime('%d/%m/%Y, %H:%M');rescue; m['createdAt'].to_s[0,16];end
        name=m['authorName']||author&.fetch('name',WorkspaceNative::I18n.mark('Membro',"Membro"))||WorkspaceNative::I18n.mark('Você',"Você")
        who=small_label(card,"#{own&&@api.orbis? ? WorkspaceNative::I18n.mark('Você · ',"Você · ") : ''}#{name}    #{stamp}",points:8)
        who.wrap([max_card_width-28-(@api.orbis? ? 37 : 0),60].max)
        head=Wx::BoxSizer.new(Wx::HORIZONTAL)
        if @api.orbis?
          person={'name'=>name,'avatar'=>m['authorAvatar']||author&.fetch('avatar','initials'),'avatarImage'=>m['authorAvatarImage']||author&.fetch('avatarImage',nil)}
          head.add(native_avatar(card,person,30),0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,7)
        end
        head.add(who,1,Wx::ALIGN_CENTER_VERTICAL);cs.add(head,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::TOP,14)
        detail=[author&&author['position'],author&&author['company']].compact.reject(&:empty?).join(' · ')
        cs.add(small_label(card,detail,points:8),0,Wx::LEFT|Wx::RIGHT,14) unless detail.empty?
        body=small_label(card,m['text'].to_s,@fg,points:9);body.wrap([[[tool_width('chat')*0.75,600,max_card_width-28].min.to_i,60].max,max_card_width].min);cs.add(body,0,Wx::EXPAND|Wx::ALL,14) unless m['text'].to_s.empty?
        body.hide if m['text'].to_s.empty?
        Array(m['fileIds']).each do |id|
          f=item('files',id);unless f&&f['deletedAt'].to_s.empty?&&(!@api.orbis?||(f['channelId']||'general')==room);cs.add(small_label(card,WorkspaceNative::I18n.mark('Anexo movido à lixeira.',"Anexo movido à lixeira."),points:8),0,Wx::ALL,7);next;end
          img=nil
          if f['mime'].to_s.start_with?('image/')
            img=@images.lookup(sp,f){schedule_image_refresh('chat',sp,room)}
            if img
              @chat_thumbnail_count+=1
              photo_width=[320,[tool_width('chat')-margin*2-70,80].max].min
              scale=[photo_width.to_f/img.get_width,150.0/img.get_height].min
              w=(img.get_width*scale).round.clamp(1,photo_width);h=(img.get_height*scale).round.clamp(1,150)
              photo=Wx::Panel.new(card,Wx::ID_ANY,style:Wx::BORDER_SIMPLE);photo.set_background_colour(@bg);photo.set_min_size([photo_width,150])
              ps=Wx::BoxSizer.new(Wx::VERTICAL);photo.set_sizer(ps);ps.add_stretch_spacer
              bitmap=Wx::StaticBitmap.new(photo,Wx::ID_ANY,Wx::Bitmap.new(img.scale(w,h)))
              ps.add(bitmap,0,Wx::ALIGN_CENTER_HORIZONTAL);ps.add_stretch_spacer
              [photo,bitmap].each{|ctl|ctl.evt_left_up{|_|preview_attachment(f,img)}}
              cs.add(photo,0,Wx::LEFT|Wx::RIGHT|Wx::TOP,14)
            end
          end
          audio=audio_file?(f);photo_file=respond_to?(:image_file?)&&image_file?(f);video=respond_to?(:video_file?)&&video_file?(f);pdf=respond_to?(:pdf_file?)&&pdf_file?(f)
          audio_player_row(card,cs,f,room) if audio&&AudioEngine.available?
          actions=Wx::BoxSizer.new(Wx::HORIZONTAL)
          if pdf
            actions.add(button(card,"▤ #{f['filename']}"){open_pdf_reader(f)},1,Wx::EXPAND|Wx::RIGHT,5)
          elsif video
            actions.add(button(card,WorkspaceNative::I18n.mark('▶ Ver vídeo',"▶ Ver vídeo")){open_video_player(f)},1,Wx::EXPAND|Wx::RIGHT,5)
          elsif photo_file&&!img
            actions.add(button(card,WorkspaceNative::I18n.mark('▧ Abrir imagem',"▧ Abrir imagem")){open_image_viewer(f)},1,Wx::EXPAND|Wx::RIGHT,5)
          elsif audio&&!AudioEngine.available?
            actions.add(button(card,WorkspaceNative::I18n.mark('♪ Ouvir áudio',"♪ Ouvir áudio")){Wx.message_box(WorkspaceNative::I18n.mark('O leitor interno de áudio está indisponível neste dispositivo.',"O leitor interno de áudio está indisponível neste dispositivo."),@brand,Wx::OK|Wx::ICON_INFORMATION,self)},1,Wx::EXPAND|Wx::RIGHT,5)
          elsif !audio&&!photo_file&&!video
            actions.add(button(card,f['filename'].to_s){open_original_file(f)},1,Wx::EXPAND|Wx::RIGHT,5)
          else
            actions.add_stretch_spacer
          end
          download=button(card,'↓',{primary:false,subtle:true}){save_file(f)};download.set_min_size([29,32]);download.set_tool_tip(WorkspaceNative::I18n.mark('Baixar original',"Baixar original"));actions.add(download,0,Wx::ALIGN_CENTER_VERTICAL);cs.add(actions,0,Wx::EXPAND|Wx::ALL,5)
        end
        card.evt_right_down do |_|
          next unless @write&&sp==@space&&room==@channel&&(own||@is_owner)
          commands={}
          commands[WorkspaceNative::I18n.mark('Editar mensagem',"Editar mensagem")]=-> {f=form(WorkspaceNative::I18n.mark('Editar mensagem',"Editar mensagem"),[['text',WorkspaceNative::I18n.mark('Mensagem',"Mensagem"),m['text'],:multi]]);mutate('message',m.merge(f)) if f} if own
          commands[WorkspaceNative::I18n.mark('Excluir',"Excluir")]=-> {mutate('message',{'id'=>m['id']},'delete') if confirm(WorkspaceNative::I18n.mark('Mover mensagem à lixeira? Os arquivos permanecem salvos.',"Mover mensagem à lixeira? Os arquivos permanecem salvos."))}
          show_context(card,commands)
        end
        if @write&&(own||@is_owner)
          rm=button(card,'×',{primary:false}){mutate('message',{'id'=>m['id']},'delete') if sp==@space&&room==@channel&&confirm(WorkspaceNative::I18n.mark('Mover mensagem à lixeira? Os arquivos permanecem salvos.',"Mover mensagem à lixeira? Os arquivos permanecem salvos."))};rm.set_min_size([28,26]);cs.add(rm,0,Wx::ALL,5)
        end
        row=Wx::BoxSizer.new(Wx::HORIZONTAL);row.add_stretch_spacer if own;row.add(card,0,Wx::LEFT|Wx::RIGHT,compact ? 9 : 15);row.add_stretch_spacer unless own;messages_sizer.add(row,0,Wx::EXPAND);messages_sizer.add_spacer(dense ? 4 : 10)
      end
      unless messages.any?
        empty=small_label(sc,@api.orbis? ? WorkspaceNative::I18n.mark('Conversa deste espaço.',"Conversa deste espaço.") : WorkspaceNative::I18n.mark('Sua caixa de entrada privada.',"Sua caixa de entrada privada."),@fg,points:10);messages_sizer.add(empty,0,Wx::ALL,18)
        messages_sizer.add(small_label(sc,@api.orbis? ? WorkspaceNative::I18n.mark('Envie uma mensagem ou arquivo para os membros autorizados.',"Envie uma mensagem ou arquivo para os membros autorizados.") : WorkspaceNative::I18n.mark('Envie uma mensagem ou arquivo para acessar em outro dispositivo.',"Envie uma mensagem ou arquivo para acessar em outro dispositivo.")),0,Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,18)
      end
      messages_sizer.add_spacer(dense ? 1 : 5)
      sc.fit_inside
      frame.set_min_size([-1,dense ? 50 : 78]);@debug_chat_frame=frame if @debug_file;s.add(frame,1,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,margin)
      call_after do
        if native_window_alive?(sc)
          sc.fit_inside
          virtual=sc.get_virtual_size;vh=virtual.respond_to?(:height) ? virtual.height : virtual[1]
          bottom=([vh-sc.get_client_size.height,0].max/15.0).ceil
          last=@chat_scroll_by_room[scroll_key]
          sc.scroll(0,last&&!last['bottom'] ? last['y'].clamp(0,bottom) : bottom)
          remember_scroll.call
          write_debug if @debug_file
        end
      end
      s.add_spacer(dense ? 6 : 14)
      @chat_files||=[]
      unless @chat_files.empty?
        files=wrap_sizer
        @chat_files.dup.each do |id|
          f=item('files',id);next unless f&&(!@api.orbis?||(f['channelId']||'general')==room)
          filename=audio_file?(f) ? WorkspaceNative::I18n.mark('Áudio',"Áudio") : (respond_to?(:image_file?)&&image_file?(f) ? WorkspaceNative::I18n.mark('Imagem',"Imagem") : (respond_to?(:video_file?)&&video_file?(f) ? WorkspaceNative::I18n.mark('Vídeo',"Vídeo") : f['filename']))
          files.add(button(p,"#{filename} ×"){ @chat_files.delete(id);@tool_refreshers['chat'].call },0,Wx::RIGHT|Wx::BOTTOM,6)
        end
        s.add(files,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,margin);s.add_spacer(8)
      end
      input=text(p,'',@chat_draft.to_s,multi:true,borderless:@api.orbis?);input.set_hint(WorkspaceNative::I18n.mark('Escreva uma mensagem…',"Escreva uma mensagem…"));@debug_chat_input=input if @debug_file;input.set_min_size([-1,@api.orbis? ? (dense ? 38 : 62) : (dense ? 54 : 68)]);input.set_background_colour(orbis_tone('#1e292f')) if @api.orbis?;input.set_editable(@write)
      input.evt_text(input.get_id){|_|@chat_draft=input.get_value if sp==@space&&room==@channel}
      stacked=compact&&!inline_composer
      compose=Wx::BoxSizer.new(stacked ? Wx::VERTICAL : Wx::HORIZONTAL)
      # MSW WrapSizer can allocate zero height to the composer controls when
      # the history uses a proportional row. Reserve their actual BoxSizer size.
      controls=Wx::BoxSizer.new(!dense&&compact&&tool_width('chat')<(@api.orbis?&&@is_owner ? 665 : 465) ? Wx::VERTICAL : Wx::HORIZONTAL)
      input_shell=native_text_shell(p,input);compose.add(input_shell,stacked ? 0 : 1,stacked ? Wx::EXPAND|Wx::BOTTOM : Wx::ALIGN_BOTTOM|Wx::RIGHT,dense ? 4 : 8)
      add_file=button(p,WorkspaceNative::I18n.mark('+ Arquivo',"+ Arquivo"),{primary:false},enabled:@write){add_paths.call(pick_files)}
      controls.add(add_file,0,Wx::RIGHT,dense ? 4 : 8)
      add_file.set_min_size([76,26]) if dense
      voice=drag_handle(p,dense ? I18n.mark('● Gravar') : WorkspaceNative::I18n.mark('● Segure para gravar',"● Segure para gravar"));voice.set_min_size(dense ? [92,26] : [205,42]);voice.set_tool_tip(I18n.mark('● Segure para gravar'));voice.enable(@write)
      controls.add(voice,0,Wx::RIGHT,dense ? 4 : 8)
      @chat_send_pending||={};key=[sp,room];send=nil
      send=button(p,WorkspaceNative::I18n.mark('Enviar ↗',"Enviar ↗"),enabled:@write&&!@chat_send_pending[key]) do
        next unless @write&&sp==@space&&room==@channel&&!@chat_send_pending[key]
        raw=input.get_value;f={'id'=>uid,'text'=>raw.strip,'fileIds'=>@chat_files.dup};f['channelId']=room if @api.orbis?
        next if f['text'].empty?&&f['fileIds'].empty?
        @chat_send_pending[key]=true;send.enable(false)
        fail_send=->(error) do
          @chat_send_pending.delete(key)
          if error.is_a?(WorkspaceApi::Error)&&error.status==401
            handle_poll_error(error)
          else
            send.enable(@write) if native_window_alive?(send)
            set_status_text(WorkspaceNative::I18n.mark('Não foi possível enviar. Rascunho preservado.',"Não foi possível enviar. Rascunho preservado."))
            Wx.message_box(error.message,@brand,Wx::OK|Wx::ICON_WARNING,self)
            refresh_state(true)
          end
        end
        async(WorkspaceNative::I18n.mark('Enviando…',"Enviando…"),-> {@api.request('mutate',space:sp,body:{'entity'=>'message','op'=>'upsert','item'=>f})},on_error:fail_send) do
          @chat_send_pending.delete(key)
          if sp==@space&&room==@channel
            @chat_files-=f['fileIds']
            @chat_draft='' if @chat_draft.to_s==raw
          end
          refresh_state(true)
        end
      end
      send.set_min_size([72,26]) if dense;controls.add(send,0)
      input.evt_key_down{|e|if e.control_down&&e.get_key_code==Wx::K_RETURN&&@write;send.instance_variable_get(:@handler).call;else;e.skip;end}
      if compact&&!dense&&!inline_composer&&@api.orbis?&&@is_owner
        controls.add(button(p,WorkspaceNative::I18n.mark('Gerenciar salas',"Gerenciar salas")){edit_channels(channels)},0,Wx::LEFT,6)
      end
      compose.add(controls,0,stacked ? Wx::EXPAND : Wx::ALIGN_BOTTOM)
      s.add(compose,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,margin)
      if @write
        voice.evt_left_down do |_|
          guarded do
            next if @voice||@busy||sp!=@space||room!=@channel
            @voice=NativeVoice.new;@voice.start;@voice_origin=Wx.get_mouse_position.x;@voice_space=@space;@voice_channel=@channel
            voice.capture_mouse unless voice.has_capture?;set_status_text(WorkspaceNative::I18n.mark('● Gravando… arraste para esquerda para cancelar',"● Gravando… arraste para esquerda para cancelar"))
          end
        end
        voice.evt_motion do |_|
          if @voice && Wx.get_mouse_position.x < @voice_origin-90
            @voice.cancel;@voice=nil;voice.release_mouse if voice.has_capture?;set_status_text(WorkspaceNative::I18n.mark('Gravação cancelada.',"Gravação cancelada."))
          end
        end
        voice.evt_left_up do |_|
          if @voice
            rec=@voice;@voice=nil;voice.release_mouse if voice.has_capture?
            guarded do
              path=rec.finish;vspace=@voice_space;vroom=@voice_channel
              if vspace!=@space||vroom!=@channel;File.delete(path) if File.exist?(path);next;end
              async(WorkspaceNative::I18n.mark('Enviando áudio original…',"Enviando áudio original…"),-> {
                begin
                  f=@api.upload(vspace,path,channel:vroom);m={'id'=>uid,'text'=>'','fileIds'=>[f['id']]};m['channelId']=vroom if @api.orbis?;@api.request('mutate',space:vspace,body:{'entity'=>'message','op'=>'upsert','item'=>m})
                ensure;File.delete(path) if File.exist?(path);end
              }){refresh_state(true)}
            end
          end
        end
        voice.evt_mouse_capture_lost{|_|@voice&.cancel;@voice=nil} if voice.respond_to?(:evt_mouse_capture_lost)
      end
      p.set_drop_target(FileDrop.new(add_paths)) if @write
    end
    def all_chat_attachments
      ids=rows('messages').select{|m|(m['channelId']||'general')==@channel}.flat_map{|m|Array(m['fileIds'])}.uniq
      message_files({'fileIds'=>ids})
      set_status_text(WorkspaceNative::I18n.mark('Nenhum anexo nesta conversa.',"Nenhum anexo nesta conversa.")) if ids.empty?
    end
    def message_files(m)
      files=Array(m['fileIds']).filter_map{|id|item('files',id)}
      return if files.empty?
      names=files.map{|f|f['filename']}
      result=form(WorkspaceNative::I18n.mark('Anexos',"Anexos"),[['file',WorkspaceNative::I18n.mark('Salvar original',"Salvar original"),names.first,names]])
      save_file(files[names.index(result['file'])]) if result
    end
    def edit_channels(channels)
      result=form(WorkspaceNative::I18n.mark('Salas de chat',"Salas de chat"),[['channels',WorkspaceNative::I18n.mark('Uma sala por linha: ID|nome (geral e membros existentes preservados)',"Uma sala por linha: ID|nome (geral e membros existentes preservados)"),channels.map{|c|[c['id'],c['title']].join('|')}.join("\n"),:multi]])
      return unless result
      cols=result['channels'].lines.map{|line|id,name=line.strip.split('|',2);old=channels.find{|c|c['id']==id};old ? old.merge('title'=>name) : {'id'=>id.to_s.empty? ? uid : id,'title'=>name,'restricted'=>false,'memberIds'=>[]}}
      action('chat_channels',{'channels'=>cols,'expectedChannels'=>channels})
    end
    def files(p,s)
      storage=@session['storage']||{};s.add(colored_label(p,WorkspaceNative::I18n.mark("Uso: #{(storage['usedBytes'].to_f/1048576).round(1)} MiB • Livre: #{(storage['freeBytes'].to_f/1073741824).round(1)} GiB","Uso: {0} MiB • Livre: {1} GiB")),0,Wx::ALL,5)
      folder_item=item('folders',@folder)
      toolbar(p,s,[[WorkspaceNative::I18n.mark('↑ Voltar',"↑ Voltar"),!@folder.empty?,-> {@folder=folder_item&.fetch('parentId','')||'';@tool_refreshers['files'].call}],[WorkspaceNative::I18n.mark('+ Pasta',"+ Pasta"),@write,-> {f=form(WorkspaceNative::I18n.mark('Nova pasta',"Nova pasta"),[['name',WorkspaceNative::I18n.mark('Nome',"Nome"),'','']]);mutate('folder',f.merge('id'=>uid,'parentId'=>@folder)) if f}],[WorkspaceNative::I18n.mark('↑ Enviar',"↑ Enviar"),@write,-> {upload_files(pick_files,folder:@folder)}],[@trash ? WorkspaceNative::I18n.mark('Arquivos',"Arquivos") : WorkspaceNative::I18n.mark('Lixeira',"Lixeira"),true,-> {@trash=!@trash;@tool_refreshers['files'].call}]])
      flds=rows('folders').select{|r|r['parentId'].to_s==@folder}
      toolbar(p,s,flds.map{|f|["▸ #{f['name']}",true,-> {@folder=f['id'];@tool_refreshers['files'].call}]}) unless @trash
      files=rows('files',trash:@trash).select{|r|@trash||r['folderId'].to_s==@folder}
      cmds=@trash ? {WorkspaceNative::I18n.mark('Restaurar',"Restaurar")=>->(f){action('file_restore',{'id'=>f['id']})},WorkspaceNative::I18n.mark('Excluir definitivamente',"Excluir definitivamente")=>->(f){action('file_purge',{'id'=>f['id'],'confirm'=>true}) if confirm(WorkspaceNative::I18n.mark("Excluir definitivamente #{f['filename']}?","Excluir definitivamente {0}?"))}} : {WorkspaceNative::I18n.mark('Baixar original',"Baixar original")=>->(f){save_file(f)},WorkspaceNative::I18n.mark('Mover',"Mover")=>->(f){move_file(f)},WorkspaceNative::I18n.mark('Mover à lixeira',"Mover à lixeira")=>->(f){action('file_trash',{'id'=>f['id']}) if confirm(WorkspaceNative::I18n.mark('Mover arquivo à lixeira?',"Mover arquivo à lixeira?"))}}
      l=list(p,s,'files',[[WorkspaceNative::I18n.mark('Nome',"Nome"),270,->(r){r['filename']}],[WorkspaceNative::I18n.mark('Tamanho',"Tamanho"),95,->(r){WorkspaceNative::I18n.mark("#{(r['bytes'].to_f/1024).round(1)} KiB","{0} KiB")}],[WorkspaceNative::I18n.mark('Tipo',"Tipo"),130,->(r){r['mime']}]],files,@write ? cmds : {WorkspaceNative::I18n.mark('Baixar',"Baixar")=>->(f){save_file(f)}},->(f){save_file(f) unless @trash})
      l.set_drop_target(FileDrop.new(->(paths){upload_files(paths,folder:@folder)})) unless @trash
    end
    def move_file(f)
      folders=[{'id'=>'','name'=>WorkspaceNative::I18n.mark('Raiz',"Raiz")}]+rows('folders');labels=folders.map{|x|x['name']+" · "+x['id'][0,5]}
      r=form(WorkspaceNative::I18n.mark('Mover arquivo',"Mover arquivo"),[['folder',WorkspaceNative::I18n.mark('Destino',"Destino"),labels.first,labels]]);return unless r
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
      selector=choice_control(p,Wx::ID_ANY,choices:bs.map{|b|b['title']});selector.set_selection(bs.index{|b|b['id']==@board}||0) unless bs.empty?
      selector.evt_choice(selector.get_id){|_|@board=bs[selector.get_selection]['id'];@tool_refreshers['boards'].call}
      s.add(selector,0,Wx::EXPAND|Wx::ALL,4)
      toolbar(p,s,[[WorkspaceNative::I18n.mark('+ Quadro',"+ Quadro"),@write,-> {f=form(WorkspaceNative::I18n.mark('Novo quadro',"Novo quadro"),[['title',WorkspaceNative::I18n.mark('Nome',"Nome"),'','']]);mutate('board',f.merge('id'=>uid)) if f}],[WorkspaceNative::I18n.mark('+ Texto',"+ Texto"),@write&&!!@board,-> {f=form(WorkspaceNative::I18n.mark('Referência de texto',"Referência de texto"),[['text',WorkspaceNative::I18n.mark('Texto',"Texto"),'',:multi]]);mutate('boardItem',f.merge('id'=>uid,'boardId'=>@board,'kind'=>'text','x'=>20,'y'=>20,'w'=>200,'h'=>120,'z'=>0)) if f}],[WorkspaceNative::I18n.mark('+ Imagens',"+ Imagens"),@write&&!!@board,-> {board_upload(pick_files)}]])
      canvas=Wx::Panel.new(p);canvas.set_background_colour(@bg);items=rows('boardItems').select{|i|i['boardId']==@board}
      canvas.evt_paint do
        canvas.paint do |dc|
          dc.set_background(Wx::Brush.new(@bg));dc.clear;dc.set_text_foreground(@fg);dc.set_brush(Wx::Brush.new(@surface));dc.set_pen(Wx::Pen.new(@accent))
          items.each do |i|
            x=i['x'].to_i;y=i['y'].to_i;w=[i['w'].to_i,15].max;h=[i['h'].to_i,15].max;dc.draw_rectangle(x,y,w,h)
            f=item('files',i['fileId'])
            sp=@space;image=i['kind']=='image' ? @images.lookup(sp,f){schedule_image_refresh('boards',sp)} : nil
            if image;dc.draw_bitmap(Wx::Bitmap.new(image.scale(w,h)),x,y,true)
            else;dc.draw_text(i['kind']=='text' ? i['text'].to_s[0,120] : (f&.fetch('filename',WorkspaceNative::I18n.mark('Imagem',"Imagem"))||WorkspaceNative::I18n.mark('Imagem',"Imagem")),x+7,y+7);end
            dc.set_brush(Wx::Brush.new(@accent));dc.draw_rectangle(x+w-7,y+h-7,7,7);dc.set_brush(Wx::Brush.new(@surface))
          end
        end
      end
      drag=nil;delta=[];resize=false
      canvas.evt_left_down{|e|drag=items.reverse.find{|i|e.x.between?(i['x'].to_i,i['x'].to_i+i['w'].to_i)&&e.y.between?(i['y'].to_i,i['y'].to_i+i['h'].to_i)};if drag;delta=[e.x-drag['x'].to_i,e.y-drag['y'].to_i];resize=delta[0]>=drag['w'].to_i-12&&delta[1]>=drag['h'].to_i-12;canvas.capture_mouse;end}
      canvas.evt_motion{|e|if drag&&e.left_is_down;if resize;drag['w']=[e.x-drag['x'].to_i,40].max;drag['h']=[e.y-drag['y'].to_i,40].max;else;drag['x']=e.x-delta[0];drag['y']=e.y-delta[1];end;canvas.refresh;end}
      canvas.evt_left_up{|_|if drag;v=drag;drag=nil;canvas.release_mouse if canvas.has_capture?;mutate('boardItem',v);end}
      canvas.evt_right_down{|e|i=items.reverse.find{|it|e.x.between?(it['x'].to_i,it['x'].to_i+it['w'].to_i)&&e.y.between?(it['y'].to_i,it['y'].to_i+it['h'].to_i)};if i&&confirm(WorkspaceNative::I18n.mark('Remover esta referência do quadro?',"Remover esta referência do quadro?"));mutate('boardItem',{'id'=>i['id']},'delete');end}
      canvas.set_drop_target(FileDrop.new(->(paths){board_upload(paths)})) if @board&&@write
      s.add(canvas,1,Wx::EXPAND|Wx::ALL,4)
    end
    def board_upload(paths,position:[40,40])
      return if !@board
      bid=@board;paths=paths.select{|p|%w[.jpg .jpeg .png .webp .gif].include?(File.extname(p).downcase)}
      return if paths.empty?
      sp=@space;origin=position.dup
      base_z=(rows('boardItems').select{|i|i['boardId']==bid}.map{|i|i['z'].to_i}.max||0)+1
      specs=paths.map do |path|
        image=Wx::Image.new(path)
        iw,ih=image.is_ok ? [image.get_width,image.get_height] : [250,250]
        w=iw.clamp(90,340);h=(w*ih.to_f/[iw,1].max).round.clamp(60,600)
        [path,w,h]
      end
      async(WorkspaceNative::I18n.mark('Importando referências…',"Importando referências…"),-> {
        specs.each_with_index do |(p,w,h),i|
          file=@api.upload(sp,p);@api.request('mutate',space:sp,body:{'entity'=>'boardItem','op'=>'upsert','item'=>{'id'=>uid,'boardId'=>bid,'fileId'=>file['id'],'kind'=>'image','x'=>origin[0].round+i*24,'y'=>origin[1].round+i*24,'w'=>w,'h'=>h,'z'=>base_z+i}})
        end
      }){refresh_state(true)}
    end
    def team(p,s)
      toolbar(p,s,[[WorkspaceNative::I18n.mark('Convidar',"Convidar"),@is_owner,-> {f=form(WorkspaceNative::I18n.mark('Novo convite',"Novo convite"),[['label',WorkspaceNative::I18n.mark('Nome',"Nome"),'',''],['role',WorkspaceNative::I18n.mark('Permissão',"Permissão"),'write',%w[write read]]]);if f;async(WorkspaceNative::I18n.mark('Criando convite…',"Criando convite…"),-> {@api.request('space_token',body:f.merge('spaceId'=>@space))}){|r|info=@api.local('/orbis/local');code=Array(info['pairingCodes']).first&.fetch('code','').to_s.split('|');code[-1]=r['token'];form(WorkspaceNative::I18n.mark('Convite',"Convite"),[['code',WorkspaceNative::I18n.mark('Código individual (não compartilhe publicamente)',"Código individual (não compartilhe publicamente)"),code.join('|'),'']])};end}],[WorkspaceNative::I18n.mark('Perfil',"Perfil"),true,-> {profile}]])
      async(WorkspaceNative::I18n.mark('Buscando membros…',"Buscando membros…"),-> {@api.request('team_members',space:@space)}){|r|list(p,s,'members',[[WorkspaceNative::I18n.mark('Nome',"Nome"),180,->(m){m['name']}],[WorkspaceNative::I18n.mark('Cargo',"Cargo"),140,->(m){m['position']}],[WorkspaceNative::I18n.mark('Permissão',"Permissão"),85,->(m){m['role']}]],Array(r['members']),{WorkspaceNative::I18n.mark('Revogar',"Revogar")=>->(m){action('space_token_revoke',{'id'=>m['id']}) if confirm(WorkspaceNative::I18n.mark('Revogar este membro?',"Revogar este membro?"))} }) ;p.layout}
    end
    def profile
      f=form(WorkspaceNative::I18n.mark('Perfil',"Perfil"),[['name',WorkspaceNative::I18n.mark('Nome',"Nome"),@session.dig('profile','name'),''],['position',WorkspaceNative::I18n.mark('Cargo',"Cargo"),@session.dig('profile','position'),''],['company',WorkspaceNative::I18n.mark('Empresa',"Empresa"),@session.dig('profile','company'),''],['avatar',WorkspaceNative::I18n.mark('Avatar',"Avatar"),@session.dig('profile','avatar')||'initials',%w[initials planet star moon leaf cat fox bird lightning flame wave gem sun]]])
      if f;async(WorkspaceNative::I18n.mark('Salvando perfil…',"Salvando perfil…"),-> {@api.request('profile_update',body:f)}){|r|@session['profile']=r['profile']};end
    end
    def manager(p,s)
      toolbar(p,s,%w[7 30 90 0].map{|d|["#{d=='0' ? WorkspaceNative::I18n.mark('Tudo',"Tudo") : d+WorkspaceNative::I18n.mark(' dias'," dias")}",true,-> {load_report(p,s,d)}]})
      s.add(colored_label(p,WorkspaceNative::I18n.mark('Selecione o período para consultar relatório gerencial.',"Selecione o período para consultar relatório gerencial.")),0,Wx::ALL,5)
    end
    def load_report(p,s,days)
      async(WorkspaceNative::I18n.mark('Consultando relatório…',"Consultando relatório…"),-> {@api.request('manager_report',space:@space,query:{'days'=>days})}) do |r|
        form(WorkspaceNative::I18n.mark('Relatório gerencial',"Relatório gerencial"),[['report',WorkspaceNative::I18n.mark('Dados reais (tempo transcorrido, não horas trabalhadas)',"Dados reais (tempo transcorrido, não horas trabalhadas)"),JSON.pretty_generate(r),:multi]])
      end
    end
    def ai(p,s)
      list(p,s,'aiMessages',[[WorkspaceNative::I18n.mark('Papel',"Papel"),90,->(m){m['role']}],[WorkspaceNative::I18n.mark('Mensagem',"Mensagem"),450,->(m){m['text']}]],rows('aiMessages'))
      toolbar(p,s,[[WorkspaceNative::I18n.mark('Consultar IA',"Consultar IA"),@is_owner,-> {ai_dialog}]])
    end
    def ai_dialog
      available=['local'];available<<'online' if @session.dig('ai','onlineAvailable')
      f=form(WorkspaceNative::I18n.mark('IA opcional',"IA opcional"),[['mode',WorkspaceNative::I18n.mark('Modo',"Modo"),'local',available],['model',WorkspaceNative::I18n.mark('Modelo',"Modelo"),'qwen2.5:7b',''],['prompt',WorkspaceNative::I18n.mark('Pergunta',"Pergunta"),'',:multi],['noteIds',WorkspaceNative::I18n.mark('IDs de notas selecionadas (separados por vírgulas)',"IDs de notas selecionadas (separados por vírgulas)"),'',''],['taskIds',WorkspaceNative::I18n.mark('IDs de tarefas selecionadas',"IDs de tarefas selecionadas"),'','']])
      return unless f
      f['noteIds']=f['noteIds'].split(',').map(&:strip).reject(&:empty?);f['taskIds']=f['taskIds'].split(',').map(&:strip).reject(&:empty?);f['fileIds']=[];f['excerpts']=[]
      if f['mode']=='online'
        return unless confirm(WorkspaceNative::I18n.mark('Enviar somente o contexto selecionado ao provedor externo?',"Enviar somente o contexto selecionado ao provedor externo?"))
        key=Wx::PasswordEntryDialog.new(self,WorkspaceNative::I18n.mark('Chave API (não será salva)',"Chave API (não será salva)"),WorkspaceNative::I18n.mark('IA online',"IA online"))
        return unless key.show_modal==Wx::ID_OK
        f['apiKey']=key.get_value;f['consent']=true;key.destroy
      end
      action('ai_submit',f)
    end
    def sign_out
      return close if @api.orbis?
      root=DockFrame.instances.find{|frame|!frame.instance_variable_get(:@detached)&&native_window_alive?(frame)&&frame.instance_variable_get(:@api).equal?(@api)}||self
      return unless root.confirm(WorkspaceNative::I18n.mark('Sair desta sessão Mirandesk? O código salvo desta interface será esquecido. Seus arquivos e dados continuam no servidor.',"Sair desta sessão Mirandesk? O código salvo desta interface será esquecido. Seus arquivos e dados continuam no servidor."))
      root.instance_variable_set(:@signout_requested,true)
      root.instance_variable_set(:@signout_requested,false) unless root.close
    end
    def refresh_session
      async(WorkspaceNative::I18n.mark('Atualizando sessão…',"Atualizando sessão…"),-> {@api.request('session')}) do |result|
        apply_session_snapshot(result);broadcast_session_snapshot
        refresh_state(true)
      end
    end
    def apply_session_snapshot(result)
      return if @session_revoked
      @session=Marshal.load(Marshal.dump(result));@is_owner=result['role']=='owner';@write=!@offline&&%w[owner write].include?(result['role'])
      update_space_selector
    end
    def broadcast_session_snapshot
      copy=Marshal.load(Marshal.dump(@session))
      DockFrame.instances.each do |frame|
        next if frame.equal?(self)||!native_window_alive?(frame)||!frame.instance_variable_get(:@api).equal?(@api)
        frame.call_after{frame.apply_session_snapshot(copy) if native_window_alive?(frame)}
      end
    end
    def update_space_selector
      spaces=Array(@session['spaces']);@spaces.clear if @spaces.respond_to?(:clear)
      spaces.each{|sp|@spaces.append(sp['name'])}
      if !spaces.any?{|sp|sp['id']==@space}
        target=spaces.first&.fetch('id','')||''
        if target.empty?;@space='';@state={};@revision=-1;refresh_tools;update_crumb
        else;switch_space(target);end
      else;@spaces.set_selection(spaces.index{|sp|sp['id']==@space});end
      refresh_sidebar_summary
    end
    def manage_space_access
      return unless @is_owner&&!@offline
      async(WorkspaceNative::I18n.mark('Consultando códigos…',"Consultando códigos…"),-> {@api.request('space_tokens')}) do |result|
        tokens=Array(result['tokens']).reject{|t|!t['revokedAt'].to_s.empty?}
        @modal_depth+=1
        d=Wx::Dialog.new(self,Wx::ID_ANY,WorkspaceNative::I18n.mark('Códigos de acesso',"Códigos de acesso"),size:[570,560],style:Wx::DEFAULT_DIALOG_STYLE|Wx::RESIZE_BORDER);d.set_background_colour(@bg)
        outer=Wx::BoxSizer.new(Wx::VERTICAL);outer.add(tracked_label(d,WorkspaceNative::I18n.mark('Códigos de acesso',"Códigos de acesso"),22,tracking:-0.035,height:34),0,Wx::EXPAND|Wx::ALL,18)
        outer.add(button(d,WorkspaceNative::I18n.mark('+ Criar código',"+ Criar código")){d.end_modal(Wx::ID_OK);call_after{create_space_access}},0,Wx::LEFT|Wx::BOTTOM,18)
        sc=Wx::ScrolledWindow.new(d,Wx::ID_ANY,style:Wx::VSCROLL|Wx::BORDER_NONE);sc.set_background_colour(@bg);sc.set_scroll_rate(0,12);v=Wx::BoxSizer.new(Wx::VERTICAL);sc.set_sizer(v)
        tokens.each do |t|
          row=Wx::BoxSizer.new(Wx::HORIZONTAL);labels=Wx::BoxSizer.new(Wx::VERTICAL);labels.add(colored_label(sc,t['label'].to_s.empty? ? WorkspaceNative::I18n.mark('Código',"Código") : t['label']),0,Wx::BOTTOM,4)
          space=Array(@session['spaces']).find{|sp|sp['id']==t['spaceId']};role={'read'=>WorkspaceNative::I18n.mark('Somente leitura',"Somente leitura"),'write'=>WorkspaceNative::I18n.mark('Leitura e edição',"Leitura e edição"),'bridge'=>WorkspaceNative::I18n.mark('Ponte local',"Ponte local")}.fetch(t['role'],t['role'].to_s)
          labels.add(small_label(sc,role+' / '+(space&.fetch('name','')||WorkspaceNative::I18n.mark('Ponte local',"Ponte local"))),0,Wx::EXPAND);row.add(labels,1,Wx::ALIGN_CENTER_VERTICAL)
          row.add(button(sc,WorkspaceNative::I18n.mark('Revogar',"Revogar"),{primary:false}){if confirm(WorkspaceNative::I18n.mark('Revogar este código agora?',"Revogar este código agora?"));d.end_modal(Wx::ID_OK);call_after{async(WorkspaceNative::I18n.mark('Revogando…',"Revogando…"),-> {@api.request('space_token_revoke',body:{'id'=>t['id']})}){manage_space_access}};end},0,Wx::ALL,5);v.add(row,0,Wx::EXPAND|Wx::ALL,8);separator(sc,v)
        end
        v.add(small_label(sc,WorkspaceNative::I18n.mark('Nenhum código adicional.',"Nenhum código adicional.")),0,Wx::ALL,12) if tokens.empty?
        sc.fit_inside;outer.add(sc,1,Wx::EXPAND|Wx::ALL,8);outer.add(button(d,WorkspaceNative::I18n.mark('Fechar',"Fechar")){d.end_modal(Wx::ID_CANCEL)},0,Wx::ALIGN_RIGHT|Wx::ALL,14);d.set_sizer(outer);d.center_on_parent;d.evt_char_hook{|e|if e.get_key_code==Wx::K_ESCAPE;d.end_modal(Wx::ID_CANCEL);else;e.skip;end}
        call_after{write_debug} if @debug_file
        show_workspace_modal(d)
      ensure
        d&.destroy;@modal_depth=[@modal_depth.to_i-1,0].max
      end
    end
    def create_space_access
      return unless @is_owner&&!@offline
      spaces=Array(@session['spaces']);return if spaces.empty?
      names=spaces.map{|s|s['name'].to_s+' · '+s['id'][0,5]};index=spaces.index{|s|s['id']==@space}||0
      f=form(WorkspaceNative::I18n.mark('Novo código privado',"Novo código privado"),[['space',WorkspaceNative::I18n.mark('Espaço',"Espaço"),names[index],names],['role',WorkspaceNative::I18n.mark('Permissões',"Permissões"),WorkspaceNative::I18n.mark('Somente leitura',"Somente leitura"),[WorkspaceNative::I18n.mark('Somente leitura',"Somente leitura"),WorkspaceNative::I18n.mark('Leitura e edição',"Leitura e edição")]],['label',WorkspaceNative::I18n.mark('Identificação',"Identificação"),'','']]);return unless f
      id=spaces[names.index(f['space'])]['id'];role=f['role']==WorkspaceNative::I18n.mark('Somente leitura',"Somente leitura") ? 'read' : 'write'
      async(WorkspaceNative::I18n.mark('Gerando código…',"Gerando código…"),-> {@api.request('space_token',body:{'spaceId'=>id,'role'=>role,'label'=>f['label'].to_s.strip})}) do |result|
        show_space_access_code(result.fetch('token'))
      end
    end
    def show_space_access_code(code)
      @modal_depth+=1
      d=Wx::Dialog.new(self,Wx::ID_ANY,WorkspaceNative::I18n.mark('Código do espaço',"Código do espaço"),size:[550,250]);d.set_background_colour(@bg);s=Wx::BoxSizer.new(Wx::VERTICAL)
      s.add(colored_label(d,WorkspaceNative::I18n.mark('Código do espaço',"Código do espaço"),large:true),0,Wx::ALL,14)
      s.add(small_label(d,WorkspaceNative::I18n.mark('Copie e compartilhe somente com a pessoa autorizada.',"Copie e compartilhe somente com a pessoa autorizada.")),0,Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,14)
      field=text(d,WorkspaceNative::I18n.mark('Código',"Código"),code);field.set_editable(false);s.add(field,0,Wx::EXPAND|Wx::ALL,14)
      s.add(button(d,WorkspaceNative::I18n.mark('Copiar código',"Copiar código")){Wx::Clipboard.open{|cb|cb.set_data(Wx::TextDataObject.new(code))};set_status_text(WorkspaceNative::I18n.mark('Código copiado.',"Código copiado."))},0,Wx::ALL,8)
      s.add(button(d,WorkspaceNative::I18n.mark('Fechar',"Fechar")){d.end_modal(Wx::ID_OK)},0,Wx::ALIGN_RIGHT|Wx::ALL,10);d.set_sizer(s);d.center_on_parent;d.evt_char_hook{|e|if e.get_key_code==Wx::K_ESCAPE;d.end_modal(Wx::ID_OK);else;e.skip;end};call_after{write_debug} if @debug_file;show_workspace_modal(d)
    ensure
      d&.destroy;@modal_depth=[@modal_depth.to_i-1,0].max
    end
    def remove_empty_space
      return unless @is_owner&&!@offline
      spaces=Array(@session['spaces']);return if spaces.empty?
      names=spaces.map{|s|s['name'].to_s+' · '+s['id'][0,5]};index=spaces.index{|s|s['id']==@space}||0
      f=form(WorkspaceNative::I18n.mark('Remover espaço vazio',"Remover espaço vazio"),[['space',WorkspaceNative::I18n.mark('Espaço',"Espaço"),names[index],names]]);return unless f
      target=spaces[names.index(f['space'])]
      if DockFrame.instances.any?{|frame|!frame.equal?(self)&&native_window_alive?(frame)&&frame.instance_variable_get(:@api).equal?(@api)&&frame.instance_variable_get(:@space)==target['id']}
        set_status_text(WorkspaceNative::I18n.mark('Feche ou troque as outras janelas deste espaço antes de removê-lo.',"Feche ou troque as outras janelas deste espaço antes de removê-lo."));return
      end
      return if target['id']==@space&&!allowed_to_change?
      return unless confirm(WorkspaceNative::I18n.mark("Remover definitivamente o espaço vazio #{target['name']}? O servidor recusará se existirem itens ativos, arquivos retidos ou envios pendentes.","Remover definitivamente o espaço vazio {0}? O servidor recusará se existirem itens ativos, arquivos retidos ou envios pendentes."))
      async(WorkspaceNative::I18n.mark('Removendo espaço…',"Removendo espaço…"),-> {@api.request('space_delete',body:{'spaceId'=>target['id'],'confirm'=>true})}){refresh_session}
    end
    def configure_quota
      return unless @is_owner&&!@offline
      st=@state['storage']||@session['storage']||{}
      f=form(WorkspaceNative::I18n.mark('Cota alocada',"Cota alocada"),[['quota',WorkspaceNative::I18n.mark('Limite do aplicativo (GiB)',"Limite do aplicativo (GiB)"),(st.fetch('quotaBytes',60*1073741824).to_f/1073741824).round.to_s,''],['warning',WorkspaceNative::I18n.mark('Limite de alerta / espaço livre (GiB)',"Limite de alerta / espaço livre (GiB)"),(st.fetch('warningBytes',15*1073741824).to_f/1073741824).round.to_s,'']]);return unless f
      quota=Integer(f['quota']);warning=Integer(f['warning']);raise WorkspaceNative::I18n.mark('Informe uma cota positiva e um alerta entre zero e o limite.',"Informe uma cota positiva e um alerta entre zero e o limite.") unless quota>0&&warning.between?(0,quota)
      async(WorkspaceNative::I18n.mark('Salvando cota…',"Salvando cota…"),-> {@api.request('storage_config',body:{'quotaBytes'=>quota*1073741824,'warningBytes'=>warning*1073741824})}){refresh_session}
    end
    def settings_dialog(sections)
      @modal_depth+=1
      sections=sections+[[WorkspaceNative::I18n.mark('Navegador rápido',"Navegador rápido"),WorkspaceNative::I18n.mark('Consulta independente do workspace. Sem os códigos privados, cookies do aplicativo ou downloads.',"Consulta independente do workspace. Sem os códigos privados, cookies do aplicativo ou downloads."),[[WorkspaceNative::I18n.mark('Abrir navegador',"Abrir navegador"),-> {QuickBrowser.launch(@brand)}]]]] if QuickBrowser.installed?
      sections=sections+[[WorkspaceNative::I18n.mark('Sobre',"Sobre"),WorkspaceNative::I18n.mark("Criado por Erike Miranda.\n#{@brand} · Interface #{ruby_version_name}","Criado por Erike Miranda.\n{0} · Interface {1}"),[]]]
      rect=get_screen_rect;monitor=Wx::Display.get_from_point(Wx::Point.new(rect.x+rect.width/2,rect.y+rect.height/2));monitor=0 if monitor<0
      area=Wx::Display.new(monitor).get_client_area
      width=[900,[area.width-36,520].max].min;height=[700,[area.height-(@api.orbis? ? 64 : 40),390].max].min
      d=Wx::Dialog.new(self,Wx::ID_ANY,WorkspaceNative::I18n.mark('Configurações',"Configurações"),size:[width,height],style:Wx::DEFAULT_DIALOG_STYLE|Wx::RESIZE_BORDER);d.set_background_colour(@bg);d.set_min_size([500,390])
      outer=Wx::BoxSizer.new(Wx::VERTICAL);header=Wx::BoxSizer.new(Wx::VERTICAL)
      header.add(small_label(d,@brand.upcase+I18n.render(I18n.mark(' / SISTEMA')),@accent,points:8),0,Wx::BOTTOM,5)
      header.add(tracked_label(d,WorkspaceNative::I18n.mark('Configurações',"Configurações"),25,tracking:-0.035,height:35),0,Wx::EXPAND)
      outer.add(header,0,Wx::EXPAND|Wx::TOP|Wx::LEFT|Wx::RIGHT,20);outer.add_spacer(9);separator(d,outer)
      center=Wx::BoxSizer.new(Wx::HORIZONTAL)
      side=Wx::Panel.new(d);side.set_background_colour(@sidebar_bg);side.set_min_size([120,-1]);side_sizer=Wx::BoxSizer.new(Wx::VERTICAL);side.set_sizer(side_sizer)
      menu=Wx::ScrolledWindow.new(side,Wx::ID_ANY,style:Wx::VSCROLL|Wx::BORDER_NONE);menu.set_background_colour(@sidebar_bg);menu.set_scroll_rate(0,12);nav=Wx::BoxSizer.new(Wx::VERTICAL);menu.set_sizer(nav);side_sizer.add(menu,1,Wx::EXPAND)
      divider=Wx::Panel.new(d);divider.set_background_colour(@line);divider.set_min_size([1,-1])
      center.add(side,0,Wx::EXPAND|Wx::RIGHT,8);center.add(divider,0,Wx::EXPAND|Wx::RIGHT,14)
      sc=Wx::ScrolledWindow.new(d,Wx::ID_ANY,style:Wx::VSCROLL|Wx::BORDER_NONE);sc.set_background_colour(@bg);sc.set_scroll_rate(0,12);v=Wx::BoxSizer.new(Wx::VERTICAL);sc.set_sizer(v);center.add(sc,1,Wx::EXPAND)
      @debug_settings_scroll=sc if @debug_file
      aliases={WorkspaceNative::I18n.mark('Equipe e perfil',"Equipe e perfil")=>WorkspaceNative::I18n.mark('Perfil e equipe',"Perfil e equipe"),WorkspaceNative::I18n.mark('IA local / ponte',"IA local / ponte")=>WorkspaceNative::I18n.mark('IA e conexão',"IA e conexão"),WorkspaceNative::I18n.mark('Permissões de espaço',"Permissões de espaço")=>WorkspaceNative::I18n.mark('Permissões',"Permissões"),WorkspaceNative::I18n.mark('Espaços de trabalho',"Espaços de trabalho")=>WorkspaceNative::I18n.mark('Espaços',"Espaços"),WorkspaceNative::I18n.mark('Rede e armazenamento',"Rede e armazenamento")=>WorkspaceNative::I18n.mark('Rede e dados',"Rede e dados"),WorkspaceNative::I18n.mark('Equipe vinculada',"Equipe vinculada")=>WorkspaceNative::I18n.mark('Equipe vinculada',"Equipe vinculada"),WorkspaceNative::I18n.mark('Equipe remota',"Equipe remota")=>WorkspaceNative::I18n.mark('Equipe remota',"Equipe remota"),WorkspaceNative::I18n.mark('Administração',"Administração")=>WorkspaceNative::I18n.mark('Administração',"Administração")}
      idx=sections.index{|title,_,_|title==@settings_last_section}||0;render=nil;body_label=nil
      categories={}
      icon_keys={WorkspaceNative::I18n.mark('Atualizações',"Atualizações")=>'settings-update',WorkspaceNative::I18n.mark('Equipe e perfil',"Equipe e perfil")=>'team',WorkspaceNative::I18n.mark('Aparência',"Aparência")=>'boards',WorkspaceNative::I18n.mark('Sessão',"Sessão")=>'settings-person',WorkspaceNative::I18n.mark('Permissões de espaço',"Permissões de espaço")=>'settings-access',WorkspaceNative::I18n.mark('Espaços de trabalho',"Espaços de trabalho")=>'files',WorkspaceNative::I18n.mark('IA local / ponte',"IA local / ponte")=>'ai',WorkspaceNative::I18n.mark('Administração',"Administração")=>'manager',WorkspaceNative::I18n.mark('Rede e armazenamento',"Rede e armazenamento")=>'graph',WorkspaceNative::I18n.mark('Equipe vinculada',"Equipe vinculada")=>'team',WorkspaceNative::I18n.mark('Equipe remota',"Equipe remota")=>'team',WorkspaceNative::I18n.mark('Armazenamento',"Armazenamento")=>'settings-storage',WorkspaceNative::I18n.mark('Navegador rápido',"Navegador rápido")=>'settings-browser',WorkspaceNative::I18n.mark('Sobre',"Sobre")=>'settings-info',WorkspaceNative::I18n.mark('Perfis de tela',"Perfis de tela")=>'kanban',WorkspaceNative::I18n.mark('Layouts salvos',"Layouts salvos")=>'kanban'}
      reflow=-> {if native_window_alive?(sc);if body_label&&native_window_alive?(body_label);body_label.set_label(sections[idx][1]);body_label.wrap([sc.get_client_size.width-44,180].max);end;sc.layout;sc.fit_inside;write_debug if @debug_file;end}
      render=->(selected){
        idx=selected;@settings_last_section=sections[idx][0]
        if categories.empty?
          nav.add(small_label(menu,I18n.mark('CATEGORIAS'),@accent,points:8),0,Wx::ALL,12)
          sections.each_with_index do |(title,description,entries),i|
            label=i==0 ? WorkspaceNative::I18n.mark('Geral',"Geral") : aliases.fetch(title,title)
            parent=title==WorkspaceNative::I18n.mark('Sobre',"Sobre") ? side : menu
            target=title==WorkspaceNative::I18n.mark('Sobre',"Sobre") ? side_sizer : nav
            b=button(parent,label,{primary:i==idx,points:9,subtle:@api.orbis?}){call_after{render.call(i) if native_window_alive?(d)}}
            if @api.orbis?;b.instance_variable_set(:@primary_bg,@accent_surface||@surface);b.instance_variable_set(:@primary_ink,@accent_fg||@fg);end
            key=i==0 ? 'home' : icon_keys.fetch(title,'notes')
            b.set_settings_icon(->(dc,x,y,size,col){draw_tool_icon(dc,key,x,y,size,col)})
            measured=(b.get_text_extent(label)[0] rescue label.length*8);b.set_min_size([[measured+50,126].max,42]);target.add(b,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,6);categories[label]=b
          end
        end
        nav_width=[categories.values.map{|b|b.get_min_size.width}.max.to_i+22,@api.orbis? ? (width*0.288).round : 140].max;side.set_min_size([[nav_width,[width-270,300].min].min,-1])
        categories.each_with_index{|(label,b),i|b.set_label(label);b.set_primary(i==idx)}
        menu.layout;menu.fit_inside;side.layout
        v.clear(true);body_label=nil;@debug_theme_tiles=nil;title,description,entries=sections[idx]

        if title==WorkspaceNative::I18n.mark('Aparência',"Aparência")&&@api.orbis?&&respond_to?(:render_appearance_settings)
          v.add(small_label(sc,format(I18n.render(I18n.mark('SEÇÃO %02d / %02d')),idx+1,sections.size),@accent,points:8),0,Wx::ALL,10)
          v.add(tracked_label(sc,WorkspaceNative::I18n.mark('Aparência',"Aparência"),24,tracking:-0.035,height:38),0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,10)
          render_appearance_settings(sc,v,d);v.add_spacer(20);sc.scroll(0,0);sc.layout;sc.fit_inside;d.layout
          if @debug_file;@debug_settings_categories=categories;@debug_settings_selected=title;write_debug;end
          call_after{reflow.call};next
        end
        card=bordered_card(sc,@brand==WorkspaceNative::I18n.mark('Mirandesk',"Mirandesk") ? Wx::Colour.new('#0a0a0a') : @surface);cs=Wx::BoxSizer.new(Wx::VERTICAL);card.set_sizer(cs)
        cs.add(small_label(card,format(I18n.render(I18n.mark('SEÇÃO %02d / %02d')),idx+1,sections.size),@accent,points:8),0,Wx::TOP|Wx::LEFT,15)
        h=tracked_label(card,idx==0 ? WorkspaceNative::I18n.mark('Geral',"Geral") : title,24,tracking:-0.035,height:38);cs.add(h,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::TOP,15);separator(card,cs)
        body_label=small_label(card,description,@fg,points:10);body_label.wrap([sc.get_client_size.width-44,180].max);cs.add(body_label,0,Wx::EXPAND|Wx::ALL,15)
        entries.each do |label,fn|
          b=button(card,label){d.end_modal(Wx::ID_OK);call_after{guarded(&fn)}};cs.add(b,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,12)
        end
        cs.add_spacer(14);v.add(card,0,Wx::EXPAND|Wx::ALL,8);v.add_spacer(30)
        sc.scroll(0,0);sc.layout;sc.fit_inside;d.layout;sc.refresh(true);side.refresh(true)
        if @debug_file;@debug_settings_categories=categories;@debug_settings_selected=title;write_debug;end
        call_after{reflow.call}
      }
      outer.add(center,1,Wx::EXPAND|Wx::ALL,12);footer=Wx::BoxSizer.new(Wx::HORIZONTAL);footer.add(small_label(d,WorkspaceNative::I18n.mark('ESC  ·  VOLTAR',"ESC  ·  VOLTAR"),points:8),1,Wx::ALIGN_CENTER_VERTICAL);footer.add(button(d,WorkspaceNative::I18n.mark('Fechar',"Fechar")){d.end_modal(Wx::ID_CANCEL)},0);outer.add(footer,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,16)
      d.set_sizer(outer);d.evt_char_hook{|e|if e.get_key_code==Wx::K_ESCAPE;d.end_modal(Wx::ID_CANCEL);else;e.skip;end}
      if @debug_file
        sc.evt_scrollwin{|e|e.skip;call_after{write_debug if native_window_alive?(sc)}}
        sc.evt_mousewheel{|e|e.skip;call_after{write_debug if native_window_alive?(sc)}}
      end
      sc.evt_size{|e|e.skip;call_after{reflow.call}};render.call(idx);d.center_on_parent;show_workspace_modal(d)
    ensure
      @debug_settings_categories=nil;@debug_settings_selected=nil;@debug_theme_tiles=nil
      @modal_depth=[@modal_depth-1,0].max;d&.destroy
    end
    def settings
      sections=[
        [WorkspaceNative::I18n.mark("Mirandesk · Interface #{ruby_version_name}","Mirandesk · Interface {0}"),WorkspaceNative::I18n.mark('Layout modular com até quatro ferramentas por janela.',"Layout modular com até quatro ferramentas por janela."),[[WorkspaceNative::I18n.mark('Voltar a um painel',"Voltar a um painel"),-> {@layout_model.reset;render_layout}]]],
        [WorkspaceNative::I18n.mark('Atualizações',"Atualizações"),WorkspaceNative::I18n.mark('Canal de atualizações Ruby.',"Canal de atualizações Ruby."),[[WorkspaceNative::I18n.mark('Verificar atualizações',"Verificar atualizações"),-> {check_desktop_update(true)}]]],
        [WorkspaceNative::I18n.mark('Sessão',"Sessão"),"Acesso: #{@is_owner ? WorkspaceNative::I18n.mark('Proprietário',"Proprietário") : (@write ? WorkspaceNative::I18n.mark('Leitura e edição',"Leitura e edição") : WorkspaceNative::I18n.mark('Somente leitura',"Somente leitura"))}",[[WorkspaceNative::I18n.mark('Atualizar sessão',"Atualizar sessão"),-> {refresh_session}],[WorkspaceNative::I18n.mark('Sair da sessão',"Sair da sessão"),-> {sign_out}]]],
        [WorkspaceNative::I18n.mark('IA local / ponte',"IA local / ponte"),WorkspaceNative::I18n.mark('Crie um código exclusivo para a ponte Ollama.',"Crie um código exclusivo para a ponte Ollama."),@is_owner ? [[WorkspaceNative::I18n.mark('Criar código da ponte',"Criar código da ponte"),-> {bridge_token}]] : []]
      ]
      if @is_owner
        sections<<[WorkspaceNative::I18n.mark('Permissões de espaço',"Permissões de espaço"),WorkspaceNative::I18n.mark('Códigos separados, limitados ao espaço escolhido.',"Códigos separados, limitados ao espaço escolhido."),[[WorkspaceNative::I18n.mark('Gerenciar acessos',"Gerenciar acessos"),-> {manage_space_access}]]]
        sections<<[WorkspaceNative::I18n.mark('Espaços de trabalho',"Espaços de trabalho"),WorkspaceNative::I18n.mark('Só é possível remover um espaço não padrão e vazio.',"Só é possível remover um espaço não padrão e vazio."),[[WorkspaceNative::I18n.mark('Remover espaço vazio',"Remover espaço vazio"),-> {remove_empty_space}]]]
        sections<<[WorkspaceNative::I18n.mark('Armazenamento',"Armazenamento"),WorkspaceNative::I18n.mark('Limite do aplicativo, não da hospedagem.',"Limite do aplicativo, não da hospedagem."),[[WorkspaceNative::I18n.mark('Configurar cota',"Configurar cota"),-> {configure_quota}]]]
      end
      settings_dialog(sections)
    end

  end
end

require_relative 'visual_workspace'
require_relative 'orbis_features'

require_relative 'canvas_workspace'

require_relative 'ai_workspace'

require_relative 'updater_workspace'

require_relative 'organization_workspace'

require_relative 'multiwindow'

require_relative 'layout_presets'
