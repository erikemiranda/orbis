# frozen_string_literal: true
require_relative 'native_i18n'
require 'fileutils'
require 'tmpdir'
require_relative 'window_geometry'
module WorkspaceNative
  # Every detached frame is a full native workspace. Its data is read/written
  # through the same authenticated API; layout files are separate.
  module MultiWindow
    VIEW_STATE={
      'notes'=>%i[selected_note notes_query notes_trash],
      'tasks'=>%i[tasks_filter task_query],
      'calendar'=>%i[calendar calendar_mode],
      'timeline'=>%i[timeline_scale timeline_days],
      'chat'=>%i[channel chat_draft chat_files chat_scroll_by_room],
      'files'=>%i[folder trash file_query file_sort],
      'graph'=>%i[graph_zoom graph_pan graph_search graph_positions],
      'boards'=>%i[board board_pan board_zoom board_selected]
    }.freeze
    # Persist only window metadata (never tokens or document contents).
    # Detached windows explicitly closed by the user are not restored.
    def initialize(*args,**kwargs)
      super
      @window_layout_ready=true
      @geometry_save_timer=Wx::Timer.new(self);evt_timer(@geometry_save_timer.get_id){save_layout}
      evt_move{|e|@geometry_save_timer.start_once(120) if is_shown_on_screen&&!is_iconized;e.skip}
      evt_size{|e|mark_resize_motion(save:true) if is_shown_on_screen&&!is_iconized;e.skip}
    end
    # One close gate (DockFrame owns EVT_CLOSE). Avoid disposing caches or
    # saving inactive metadata until after a vetoable close is accepted.
    def can_close?
      warn WorkspaceNative::I18n.mark("CLOSE gate detached=#{@detached} busy=#{@busy} dirty=#{@notes_dirty} cascading=#{@all_windows_closing}","CLOSE gate detached={0} busy={1} dirty={2} cascading={3}") if ENV["DOCK_TRACE"]
      return true if @all_windows_closing||@session_revoked
      if @detached
        return false if @busy||@voice||!allowed_to_change?
        return false if (!@chat_draft.to_s.empty?||!Array(@chat_files).empty?)&&!confirm(WorkspaceNative::I18n.mark('Há uma mensagem não enviada. Descartar o rascunho e fechar esta janela?',"Há uma mensagem não enviada. Descartar o rascunho e fechar esta janela?"))
        @window_layout_closed=true
        return true
      end
      siblings=DockFrame.instances.select{|f|!f.equal?(self)&&native_window_alive?(f)}
      warn WorkspaceNative::I18n.mark("CLOSE siblings #{siblings.map{|f|[f.instance_variable_get(:@detached),f.instance_variable_get(:@busy),f.instance_variable_get(:@notes_dirty)]}.inspect}","CLOSE siblings {0}") if ENV["DOCK_TRACE"]
      if @busy||@voice||siblings.any?{|f|f.instance_variable_get(:@busy)||f.instance_variable_get(:@voice)}
        set_status_text(WorkspaceNative::I18n.mark('Aguarde a sincronização ou termine a gravação antes de sair.',"Aguarde a sincronização ou termine a gravação antes de sair."))
        return false
      end
      return false unless ([self]+siblings).all?{|f|f.allowed_to_change?}
      if ([self]+siblings).any?{|f|!f.instance_variable_get(:@chat_draft).to_s.empty?||!Array(f.instance_variable_get(:@chat_files)).empty?}&&!confirm(WorkspaceNative::I18n.mark('Há mensagens não enviadas. Descartá-las e fechar todas as janelas?',"Há mensagens não enviadas. Descartá-las e fechar todas as janelas?"))
        return false
      end
      ([self]+siblings).each{|f|f.instance_variable_set(:@notes_dirty,false)}
      siblings.each do |f|
        f.save_layout
        f.instance_variable_set(:@all_windows_closing,true)
        f.close
      end
      true
    end
    def after_close_accepted
      warn WorkspaceNative::I18n.mark("CLOSE accepted detached=#{@detached}","CLOSE accepted detached={0}") if ENV["DOCK_TRACE"]
      if @pending_team_mode&&!@detached&&@api.orbis?
        profile=File.dirname(File.dirname(@pref_file));WorkspaceNative::SessionPreference.set_team_mode(profile,@pending_team_mode)
      end
      if @signout_requested&&!@detached&&!@api.orbis?
        profile=File.dirname(File.dirname(@pref_file))
        WorkspaceNative::SessionPreference.sign_out(profile)
      end
      @timer&.stop;@geometry_save_timer&.stop
      AudioEngine.stop(self) if defined?(AudioEngine)
      @voice&.cancel
      @images&.dispose
      if native_window_alive?(@sidebar_overlay_frame);@sidebar_overlay_frame.hide;@sidebar_overlay_frame.destroy;@sidebar_overlay_frame=nil;end
      @hint.destroy if native_window_alive?(@hint)
      @hint=nil
    end
    def save_layout
      return unless @window_layout_ready
      return if @rendering||!@pref_file||@space.to_s.empty?
      previous=JSON.parse(File.read(@pref_file)) rescue {}
      previous={} unless previous.is_a?(Hash)
      layouts=previous['space_layouts'].is_a?(Hash) ? previous['space_layouts'].dup : {}
      layouts[@space]=@layout_model.to_h
      metadata=@layout_model.to_h.merge('space'=>@space,'space_layouts'=>layouts,'sidebar_collapsed'=>@sidebar_collapsed)
      # Each layout file is the identity of one window. Only a room ID is
      # persisted per space; bodies, attachments and drafts stay in memory.
      rooms=previous['chat_rooms'].is_a?(Hash) ? previous['chat_rooms'].dup : {}
      if @layout_model.leaves.include?('chat')&&Array(@state['chatChannels']).any?{|c|c['id']==@channel}
        rooms[@space]=@channel
      end
      metadata['chat_rooms']=rooms.select{|space,room|Array(@session['spaces']).any?{|sp|sp['id']==space}&&valid_chat_room_id?(room)}
      board_sidebar=@board_sidebar_collapsed_by_space||previous['board_sidebar_collapsed'];board_sidebar={} unless board_sidebar.is_a?(Hash)
      metadata['board_sidebar_collapsed']=board_sidebar.select{|space,value|Array(@session['spaces']).any?{|sp|sp['id']==space}&&(value==true||value==false)}
      metadata['active']=!@window_layout_closed if @detached
      if is_shown_on_screen&&!is_iconized
        r=get_screen_rect
        metadata['maximized']=is_maximized
        metadata['bounds']=is_maximized&&WindowGeometry.valid?(previous['bounds']) ? previous['bounds'] : [r.x,r.y,r.width,r.height]
        metadata['monitor_reference']=[r.x,r.y,r.width,r.height] if is_maximized
      else
        metadata['bounds']=previous['bounds'];metadata['maximized']=previous['maximized'];metadata['monitor_reference']=previous['monitor_reference']
      end
      temp=@pref_file+'.tmp';FileUtils.mkdir_p(File.dirname(@pref_file));File.write(temp,JSON.pretty_generate(metadata));File.rename(temp,@pref_file)
    rescue SystemCallError
    end
    def restore_space_layout
      previous=JSON.parse(File.read(@pref_file)) rescue {}
      data=WorkspaceLayout.saved_for_space(previous,@space)
      @layout_model=WorkspaceLayout.new(data['tree'],data['focus'],allowed:@layout_allowed)
      render_layout
    end
    def monitor_work_areas
      Array.new(Wx::Display.get_count){|i|a=Wx::Display.new(i).get_client_area;[a.x,a.y,a.width,a.height]}
    end
    def restore_window_geometry(state)
      bounds=state['bounds'];return false unless WindowGeometry.valid?(bounds)
      areas=monitor_work_areas
      # If maximized on another monitor, locate that monitor using the
      # maximized rectangle, while restoring the previous normal size.
      if state['maximized']&&WindowGeometry.valid?(state['monitor_reference'])
        area=WindowGeometry.choose_area(state['monitor_reference'],areas)
        areas=[area] if area
      end
      fit=WindowGeometry.fit(bounds,areas);return false unless fit
      set_size(*fit);true
    end
    def restore_main_window_geometry
      state=JSON.parse(File.read(@pref_file)) rescue {}
      return nil unless restore_window_geometry(state)
      !!state['maximized']
    end
    def restore_detached_windows
      return if @detached||!@pref_file
      # Ruby interprets backslashes in glob patterns, including Windows paths.
      # Keep just the filename wildcard and pass the actual parent as base.
      dir=File.dirname(@pref_file)
      restored=0
      Dir.glob(WorkspaceNative::I18n.mark('detached-*.json',"detached-*.json"),base:dir).sort.each do |entry|
        break if restored>=12
        file=File.join(dir,entry)
        frame=nil
        begin
          state=JSON.parse(File.read(file))
          next unless state['active']==true&&Array(@session['spaces']).any?{|sp|sp['id']==state['space']}
          next if DockFrame.instances.any?{|f|f.instance_variable_get(:@pref_file)==file}
          next unless WindowGeometry.valid?(state['bounds'])
          debug=@debug_file ? @debug_file+'.'+File.basename(file) : nil
          frame=WorkspaceFrame.new(@api,Marshal.load(Marshal.dump(@session)),preferences:file,debug_file:debug,initial_space:state['space'],detached:true)
          frame.restore_window_geometry(state);frame.show(true);frame.maximize(true) if state['maximized'];frame.layout;frame.save_layout
          restored+=1
        rescue StandardError=>e
          warn WorkspaceNative::I18n.mark("Restore detached: #{e.class}: #{e.message}","Restore detached: {0}: {1}")
          frame&.destroy if native_window_alive?(frame)
        end
      end
    end
    def accept_external_view?(source,view,side=nil)
      return false if @busy||@voice||@layout_model.leaves.include?(view)||(side!='center'&&@layout_model.leaves.size>=WorkspaceLayout::MAX)
      return false if view=='manager'&&!(@api.orbis?&&@is_owner)||view=='team'&&!@api.orbis?
      @space==source.instance_variable_get(:@space)&&@api.equal?(source.instance_variable_get(:@api))
    end
    def capture_view_state(view)
      result={}
      Array(VIEW_STATE[view]).each do |key|
        value=instance_variable_get("@#{key}")
        begin;result[key]=Marshal.load(Marshal.dump(value));rescue TypeError;end
      end
      if view=='notes'&&@notes_dirty&&@note_draft_controls
        ctl=@note_draft_controls
        if native_window_alive?(ctl[:title])&&native_window_alive?(ctl[:body])
          result[:note_draft]={id:@selected_note,title:ctl[:title].get_value,body:ctl[:body].get_value,links:ctl[:links].dup}
        end
      end
      result
    end
    def receive_view_state(view,payload)
      Array(VIEW_STATE[view]).each{|key|instance_variable_set("@#{key}",payload[key]) if payload.key?(key)}
      @pending_note_draft=payload[:note_draft] if payload[:note_draft]
    end
    def clear_transferred_view(view)
      if view=='notes';@notes_dirty=false;@note_draft_controls=nil;end
      if view=='chat';@chat_draft='';@chat_files=[];end
      if @layout_model.leaves.include?(view)
        if @layout_model.leaves.size>1
          snapshot_ratios
          @layout_model.close(view)
          render_layout
        elsif view!='home'
          @layout_model.reset('home');render_layout
        end
      end
    end
    # A native popup can run a nested Windows message loop while polling is
    # in flight. Keep the user's detach intent until the sync callback drains.
    def process_pending_detach
      return if @busy||@voice||@modal_depth.to_i>0||@drag||@canvas_drag||@session_revoked
      request=@pending_detach
      @pending_detach=nil
      return unless request
      view,bounds,space,was_visible=request
      return unless space==@space&&(!was_visible||@layout_model.leaves.include?(view))
      detach_view(view,bounds)
    end
    # Open a new instance rather than moving the existing pane. No view state
    # (especially chat drafts) is copied; it loads the authorized host state
    # normally, with a fresh selected room, cache, composer and scroll model.
    def open_tool_instance(view,bounds=nil)
      return if @session_revoked||@space.to_s.empty?||!@layout_allowed.include?(view)
      # A shared recovery journal must not be edited by two copies until the
      # note editor's exclusive lease is available. Other tools (especially
      # chat) are independent already. The guard is bypassed when the note
      # module implements note_editor_open_elsewhere?.
      if view=='notes'&&!respond_to?(:note_editor_open_elsewhere?)&&DockFrame.instances.any?{|f|native_window_alive?(f)&&f.layout_model.leaves.include?('notes')&&f.instance_variable_get(:@api).equal?(@api)&&f.instance_variable_get(:@space)==@space}
        Wx.message_box(WorkspaceNative::I18n.mark('Para proteger os rascunhos, finalize a edição de Notas na outra janela antes de criar uma nova.',"Para proteger os rascunhos, finalize a edição de Notas na outra janela antes de criar uma nova."),@brand,Wx::OK|Wx::ICON_INFORMATION,self)
        return
      end
      live=DockFrame.instances.count{|f|native_window_alive?(f)&&f.instance_variable_get(:@detached)&&f.instance_variable_get(:@api).equal?(@api)}
      if live>=12
        set_status_text(WorkspaceNative::I18n.mark('Limite de 12 janelas adicionais. Feche uma para criar outra.',"Limite de 12 janelas adicionais. Feche uma para criar outra."))
        return
      end
      unless bounds
        r=get_screen_rect
        bounds=detached_bounds(Wx::Point.new(r.x+r.width/2+48,r.y+r.height/3+48))
      end
      spawn_tool_window(view,bounds,{})
    end
    def detach_view(view,bounds)
      return if @voice||@session_revoked
      if @busy
        @pending_detach=[view,bounds,@space,@layout_model.leaves.include?(view)]
        return
      end
      frame=spawn_tool_window(view,bounds,capture_view_state(view))
      if frame
        clear_transferred_view(view)
        write_debug if @debug_file
      end
      frame
    end
    def spawn_tool_window(view,bounds,payload)
      dir=File.dirname(@pref_file||File.join(Dir.tmpdir,'workspace-layout.json'));FileUtils.mkdir_p(dir)
      id=uid
      preference=File.join(dir,WorkspaceNative::I18n.mark("detached-#{id}.json","detached-{0}.json"))
      File.write(preference,JSON.generate({'tree'=>{'view'=>view},'focus'=>view}))
      debug=@debug_file ? @debug_file+WorkspaceNative::I18n.mark(".detached-#{id}.json",".detached-{0}.json") : nil
      frame=nil
      begin
        frame=WorkspaceFrame.new(@api,Marshal.load(Marshal.dump(@session)),preferences:preference,debug_file:debug,initial_space:@space,detached:true)
        frame.receive_view_state(view,payload)
        x,y,w,h=bounds;frame.set_size(x,y,w,h);frame.show(true);frame.call_after{UIMotion.fade_in(frame)};frame.raise_window;frame.layout;frame.save_layout
        frame.refresh_view_after_transfer(view)
        write_debug if @debug_file
      rescue StandardError
        frame&.destroy if native_window_alive?(frame)
        File.delete(preference) if File.file?(preference)
        raise
      end
      frame
    end
    def transfer_view(view,target,entry)
      return unless target.accept_external_view?(self,view,entry[1])
      return if entry[1]=='center'&&entry[0]=='notes'&&!target.allowed_to_change?
      payload=capture_view_state(view)
      target.receive_view_state(view,payload)
      target.snapshot_ratios
      target.split(view,entry[0],entry[1])
      return unless target.layout_model.leaves.include?(view)
      target.refresh_view_after_transfer(view)
      clear_transferred_view(view)
      target.raise_window;write_debug if @debug_file
      # A detached one-panel frame becomes redundant after merging back.
      close if @detached&&@layout_model.leaves.size==1&&@layout_model.leaves==['home']&&view!='home'
    end
    def refresh_view_after_transfer(view)
      return if view=='notes'&&@notes_dirty&&!@pending_note_draft
      @tool_refreshers&.fetch(view,nil)&.call unless @state.empty?
    end
  end
end
WorkspaceNative::WorkspaceFrame.prepend(WorkspaceNative::MultiWindow)
