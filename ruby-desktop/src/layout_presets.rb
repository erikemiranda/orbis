# frozen_string_literal: true
require 'json'
require 'digest'
require 'openssl'
require 'securerandom'
require 'fileutils'
require_relative 'layout'
require_relative 'window_geometry'

module WorkspaceNative
  # Each named organization is stored separately. This keeps the number of
  # presets independent of the number of panels/windows any one layout permits.
  # Scope and encryption are derived from the signed-in identity in memory.
  # Only whitelisted window metadata is serialized, never workspace contents.
  class LayoutPresetStore
    MAX_RECORD_BYTES=256*1024
    def initialize(root,flavor,token)
      @key=OpenSSL::HMAC.digest('SHA256',token.to_s,"Orbis/Mirandesk layout presets v1\0#{flavor}")
      @root=File.join(root,'layout-presets-v1',Digest::SHA256.hexdigest(@key))
    end

    def list(space)
      Dir.glob('*.preset',base:directory(space)).filter_map do |entry|
        id=entry.delete_suffix('.preset')
        read(space,id)
      end.sort_by{|record|[record['name'].downcase,record['id']]}
    end

    def create(space,name,main,windows)
      name=validate_name(space,name)
      id=SecureRandom.hex(16)
      record={'id'=>id,'name'=>name,'main'=>window(main),'windows'=>Array(windows).map{|w|window(w)}}
      write(space,record)
      record
    end

    def rename(space,id,name)
      record=read(space,id)
      raise ArgumentError,I18n.mark('Organização não encontrada.') unless record
      record=record.merge('name'=>validate_name(space,name,except:id))
      write(space,record)
      record
    end

    def delete(space,id)
      record=read(space,id)
      raise ArgumentError,I18n.mark('Organização não encontrada.') unless record
      File.delete(path(space,id))
      true
    end

    def read(space,id)
      return unless id.is_a?(String)&&id.match?(/\A[0-9a-f]{32}\z/)
      p=path(space,id)
      return unless File.file?(p)&&File.size(p).between?(29,MAX_RECORD_BYTES+28)
      raw=File.binread(p)
      c=OpenSSL::Cipher.new('aes-256-gcm');c.decrypt;c.key=@key;c.iv=raw[0,12];c.auth_tag=raw[12,16];c.auth_data=aad(space,id)
      payload=JSON.parse(c.update(raw[28..])+c.final)
      return unless payload.is_a?(Hash)&&payload['id']==id&&payload['name'].is_a?(String)&&payload['windows'].is_a?(Array)
      {'id'=>id,'name'=>payload['name'],'main'=>window(payload['main']),'windows'=>payload['windows'].map{|w|window(w)}}
    rescue JSON::ParserError,OpenSSL::Cipher::CipherError,ArgumentError,Errno::ENOENT
      nil
    end

    private

    def directory(space);File.join(@root,Digest::SHA256.hexdigest(space.to_s));end
    def path(space,id);File.join(directory(space),id+'.preset');end
    def aad(space,id);"workspace-layout-preset-v1\0#{space}\0#{id}";end

    def validate_name(space,name,except:nil)
      name=name.to_s.strip
      raise ArgumentError,'Informe um nome entre 1 e 100 caracteres.' if name.empty?||name.length>100||name.match?(/[\u0000-\u001f\u007f]/)
      raise ArgumentError,'Já existe uma organização com esse nome.' if list(space).any?{|r|r['id']!=except&&r['name'].casecmp?(name)}
      name
    end

    def room(room)
      room.is_a?(String)&&(room=='general'||room.match?(/\A[0-9a-f]{32}\z/i)) ? room : 'general'
    end

    def window(data)
      raise ArgumentError,'Organização de janela inválida.' unless data.is_a?(Hash)
      layout=WorkspaceLayout.new(data['tree'],data['focus'])
      result=layout.to_h
      result['room']=room(data['room']) if layout.leaves.include?('chat')
      result['bounds']=data['bounds'].dup if WindowGeometry.valid?(data['bounds'])
      result['maximized']=data['maximized']==true
      result['monitor_reference']=data['monitor_reference'].dup if WindowGeometry.valid?(data['monitor_reference'])
      result
    end

    def write(space,record)
      p=path(space,record['id'])
      FileUtils.mkdir_p(File.dirname(p),mode:0o700)
      raw=JSON.generate(record)
      raise ArgumentError,'Esta organização excede o tamanho permitido.' if raw.bytesize>MAX_RECORD_BYTES
      iv=SecureRandom.random_bytes(12)
      c=OpenSSL::Cipher.new('aes-256-gcm');c.encrypt;c.key=@key;c.iv=iv;c.auth_data=aad(space,record['id'])
      enc=c.update(raw)+c.final
      tmp=p+'.'+SecureRandom.hex(6)+'.tmp'
      File.open(tmp,'wb',0o600){|f|f.write(iv+c.auth_tag+enc);f.flush;f.fsync}
      File.rename(tmp,p)
    ensure
      File.delete(tmp) if defined?(tmp)&&tmp&&File.file?(tmp)
    end
  end

  module LayoutPresets
    def add_sidebar_controls(s)
      super
      return if @detached
      location=@api.orbis? ? @topbar : @sidebar
      b=nil;b=button(location,I18n.mark('Perfis de tela'),{primary:false,points:9}){layout_presets_dropdown(b)}
      # Draw the native layout icon instead of unsupported Unicode blocks.
      b.set_settings_icon(->(dc,x,y,size,col){draw_tool_icon(dc,'kanban',x,y,size,col)}) if b.respond_to?(:set_settings_icon)
      b.set_min_size([-1,32]);b.set_tool_tip(I18n.mark('Salve e recupere a disposição dos painéis e janelas.'))
      if @api.orbis?
        b.set_min_size([160,37]);@topbar.get_sizer.insert(3,b,0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,14)
        @layout_profiles_top_button=b
      else
        s.add(b,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::TOP,18)
      end
    end

    def layout_presets_dropdown(anchor)
      return unless @pref_file&&!@space.to_s.empty?&&!@session_revoked
      sp=@space;rows=layout_preset_store.list(sp);menu=Wx::Menu.new;actions={}
      fresh=16500;menu.append(fresh,I18n.mark('Novo Perfil'));actions[fresh]=-> {
        name=layout_preset_name('',I18n.mark('Novo Perfil'));next unless name&&sp==@space&&!@session_revoked
        frames=layout_preset_frames;layout_preset_store.create(sp,name,layout_preset_snapshot,frames.map(&:layout_preset_snapshot))
        Wx.message_box(I18n.mark('Perfil salvo neste dispositivo.'),@brand,Wx::OK|Wx::ICON_INFORMATION,self)
      }
      menu.append_separator unless rows.empty?
      rows.each_with_index{|row,i|id=16501+i;menu.append(id,row['name'].to_s.gsub('&','&&'));actions[id]=-> {recall_named_layout(sp,row['id'])}}
      menu.append_separator;manage=16501+rows.size;menu.append(manage,I18n.mark('Gerenciar perfis…'));actions[manage]=-> {layout_presets_dialog}
      id=anchor.get_popup_menu_selection_from_user(menu,0,anchor.get_client_size.height)
      guarded(&actions[id]) if actions[id]
    ensure
      menu=nil
    end

    def layout_preset_store
      @layout_preset_store||=LayoutPresetStore.new(File.dirname(@pref_file),@api.flavor,@api.token)
    end

    def layout_preset_frames
      DockFrame.instances.select do |f|
        !f.equal?(self)&&native_window_alive?(f)&&f.instance_variable_get(:@detached)&&
          f.instance_variable_get(:@api).equal?(@api)&&f.instance_variable_get(:@space)==@space
      end
    end

    def layout_preset_snapshot
      snapshot_ratios
      save_layout
      saved=JSON.parse(File.read(@pref_file)) rescue {}
      r=get_screen_rect
      bounds=WindowGeometry.valid?(saved['bounds']) ? saved['bounds'] : [r.x,r.y,r.width,r.height]
      data=@layout_model.to_h.merge('bounds'=>bounds,'maximized'=>is_maximized,'monitor_reference'=>[r.x,r.y,r.width,r.height])
      if @layout_model.leaves.include?('chat')
        data['room']=Array(@state['chatChannels']).any?{|c|c['id']==@channel} ? @channel : 'general'
      end
      data
    end

    def layout_preset_name(value,title)
      d=Wx::TextEntryDialog.new(self,I18n.mark('Nome desta organização:'),title,value.to_s)
      d.show_modal==Wx::ID_OK ? d.get_value : nil
    ensure
      d&.destroy
    end

    def layout_presets_dialog
      return unless @pref_file&&!@space.to_s.empty?&&!@session_revoked
      sp=@space
      @modal_depth=@modal_depth.to_i+1
      d=Wx::Dialog.new(self,Wx::ID_ANY,I18n.mark('Layouts salvos'),size:[650,500],style:Wx::DEFAULT_DIALOG_STYLE|Wx::RESIZE_BORDER)
      d.set_min_size([530,410]);d.set_background_colour(@bg)
      outer=Wx::BoxSizer.new(Wx::VERTICAL)
      outer.add(small_label(d,I18n.mark('ORGANIZAÇÃO / DISPOSIÇÕES')),0,Wx::LEFT|Wx::TOP|Wx::RIGHT,18)
      outer.add(colored_label(d,I18n.mark('Layouts salvos'),large:true),0,Wx::LEFT|Wx::TOP|Wx::RIGHT,18)
      description=small_label(d,I18n.mark('Salve quantas disposições quiser para este espaço. Elas guardam painéis, janelas e salas de chat, sem mensagens ou rascunhos.'))
      description.wrap(590);outer.add(description,0,Wx::EXPAND|Wx::ALL,18)
      list=Wx::ListBox.new(d,Wx::ID_ANY,choices:[],style:Wx::LB_SINGLE)
      list.set_background_colour(@surface);list.set_foreground_colour(@fg);list.set_font(get_font)
      outer.add(list,1,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,18)
      info=small_label(d,'');outer.add(info,0,Wx::EXPAND|Wx::ALL,18)
      rows=[]
      selected=-> {index=list.get_selection;index&&index>=0 ? rows[index] : nil}
      refresh=nil
      action=nil
      chosen_id=nil
      message=->(v){info.set_label(v.is_a?(I18n::Phrase) ? v : I18n.known(v.to_s));d.layout}
      buttons=Wx::BoxSizer.new(Wx::HORIZONTAL)
      create=button(d,I18n.mark('Salvar organização atual'),{primary:true}) do
        begin
          name=layout_preset_name('',I18n.mark('Salvar organização'))
          if name
            frames=layout_preset_frames
            record=layout_preset_store.create(sp,name,layout_preset_snapshot,frames.map(&:layout_preset_snapshot))
            refresh.call(record['id']);message.call(I18n.mark('Organização salva neste dispositivo.'))
          end
        rescue StandardError=>e
          message.call(e.message)
        end
      end
      apply=button(d,I18n.mark('Aplicar'),{primary:false}) do
        if (row=selected.call);chosen_id=row['id'];action=:apply;d.end_modal(Wx::ID_OK);end
      end
      rename=button(d,I18n.mark('Renomear'),{primary:false}) do
        if (row=selected.call)
          begin
            name=layout_preset_name(row['name'],I18n.mark('Renomear organização'))
            if name;layout_preset_store.rename(sp,row['id'],name);refresh.call(row['id']);message.call(I18n.mark('Nome atualizado.'));end
          rescue StandardError=>e
            message.call(e.message)
          end
        end
      end
      delete=button(d,I18n.mark('Excluir'),{primary:false}) do
        if (row=selected.call)
          answer=Wx.message_box("Excluir a organização \"#{row['name']}\"? Nenhum conteúdo do espaço será excluído.",I18n.mark('Excluir organização'),Wx::YES_NO|Wx::NO_DEFAULT|Wx::ICON_QUESTION,d)
          if answer==Wx::YES
            begin
              layout_preset_store.delete(sp,row['id']);refresh.call(nil);message.call(I18n.mark('Organização excluída.'))
            rescue StandardError=>e
              message.call(e.message)
            end
          end
        end
      end
      close_btn=button(d,I18n.mark('Fechar'),{primary:false}){d.end_modal(Wx::ID_CANCEL)}
      [create,apply,rename,delete,close_btn].each{|b|buttons.add(b,0,Wx::ALL,3)}
      outer.add(buttons,0,Wx::ALIGN_CENTER_HORIZONTAL|Wx::BOTTOM,14)
      enable=-> {row=selected.call;[apply,rename,delete].each{|b|b.enable(!!row)}}
      refresh=->(id=nil) do
        rows=layout_preset_store.list(sp)
        list.clear
        rows.each{|r|list.append(r['name'])}
        index=rows.index{|r|r['id']==id}||(!rows.empty? ? 0 : nil)
        list.set_selection(index) if index
        enable.call
        message.call(rows.empty? ? I18n.mark('Nenhuma organização salva para este espaço.') : "#{rows.size} organização(ões) salvas.")
      end
      list.evt_listbox(list.get_id){|_|enable.call}
      list.evt_listbox_dclick(list.get_id){|_|if (row=selected.call);chosen_id=row['id'];action=:apply;d.end_modal(Wx::ID_OK);end}
      if @debug_file
        @debug_layout_presets_list=list
      end
      d.set_sizer(outer);d.evt_char_hook{|e|if e.get_key_code==Wx::K_ESCAPE;d.end_modal(Wx::ID_CANCEL);else;e.skip;end}
      refresh.call
      call_after{write_debug} if @debug_file
      show_workspace_modal(d)
      call_after{recall_named_layout(sp,chosen_id)} if action==:apply&&chosen_id
    ensure
      @debug_layout_presets_list=nil
      d&.destroy;@modal_depth=[@modal_depth.to_i-1,0].max
    end

    def recall_named_layout(space,id)
      return unless space==@space&&!@session_revoked
      record=layout_preset_store.read(space,id)
      return Wx.message_box(I18n.mark('Organização não encontrada.'),@brand,Wx::OK|Wx::ICON_INFORMATION,self) unless record
      frames=layout_preset_frames
      affected=[self]+frames
      if affected.any?{|f|f.instance_variable_get(:@busy)||f.instance_variable_get(:@voice)||f.instance_variable_get(:@drag)||f.instance_variable_get(:@canvas_drag)||f.instance_variable_get(:@modal_depth).to_i>0}
        return Wx.message_box(I18n.mark('Aguarde a sincronização ou termine a operação atual antes de aplicar o layout.'),@brand,Wx::OK|Wx::ICON_INFORMATION,self)
      end
      if affected.any?{|f|!f.instance_variable_get(:@chat_draft).to_s.empty?||!Array(f.instance_variable_get(:@chat_files)).empty?}
        return Wx.message_box(I18n.mark('Há mensagens ou anexos não enviados. Finalize os rascunhos antes de aplicar outro layout.'),@brand,Wx::OK|Wx::ICON_INFORMATION,self)
      end
      outside=DockFrame.instances.count{|f|native_window_alive?(f)&&f.instance_variable_get(:@detached)&&!frames.include?(f)&&f.instance_variable_get(:@api).equal?(@api)}
      return Wx.message_box(I18n.mark('Feche algumas janelas de outros espaços antes de restaurar esta organização.'),@brand,Wx::OK|Wx::ICON_INFORMATION,self) if outside+record['windows'].size>12
      return unless affected.all?(&:allowed_to_change?)

      # Authorize all room IDs against the current signed-in state. If a team
      # has since withdrawn room access, restore a safe general channel.
      allowed_rooms=Array(@state['chatChannels']).map{|c|c['id']}
      sanitize=->(window) do
        layout=WorkspaceLayout.new(window['tree'],window['focus'],allowed:@layout_allowed)
        room=allowed_rooms.include?(window['room']) ? window['room'] : 'general'
        metadata=layout.to_h.merge('space'=>@space,'active'=>true,'chat_rooms'=>{@space=>room})
        %w[bounds maximized monitor_reference].each{|k|metadata[k]=window[k] if window.key?(k)}
        metadata
      end
      main=sanitize.call(record['main'])
      staged=[]
      # Build all replacement windows before closing current windows. Failed
      # creation leaves the live organization and all workspace data intact.
      begin
        record['windows'].each do |window|
          state=sanitize.call(window)
          file=File.join(File.dirname(@pref_file),"detached-#{uid}.json")
          File.write(file,JSON.generate(state))
          staged<<[nil,file]
          debug=@debug_file ? @debug_file+'.'+File.basename(file) : nil
          frame=WorkspaceFrame.new(@api,Marshal.load(Marshal.dump(@session)),preferences:file,debug_file:debug,initial_space:@space,detached:true)
          staged[-1][0]=frame
          frame.restore_window_geometry(state)
        end
      rescue StandardError=>e
        staged.each do |f,file|
          if native_window_alive?(f);f.instance_variable_set(:@all_windows_closing,true);f.instance_variable_set(:@window_layout_closed,true);f.close;end
          File.delete(file) if File.file?(file)
        end
        Wx.message_box("Não foi possível preparar o layout. A organização anterior foi mantida: #{e.message}",@brand,Wx::OK|Wx::ICON_WARNING,self)
        return
      end
      frames.each do |f|
        f.instance_variable_set(:@window_layout_closed,true)
        f.instance_variable_set(:@all_windows_closing,true)
        f.close
      end
      @layout_model=WorkspaceLayout.new(main['tree'],main['focus'],allowed:@layout_allowed)
      @channel=main['chat_rooms'][@space];@chat_scroll_by_room={}
      if WindowGeometry.valid?(main['bounds'])
        maximize(false) if is_maximized
        restore_window_geometry(main)
        maximize(true) if main['maximized']
      end
      render_layout
      refresh_view_after_transfer('chat') if @layout_model.leaves.include?('chat')
      staged.each do |f,file|
        state=JSON.parse(File.read(file)) rescue {}
        f.show(true);f.maximize(true) if state['maximized'];f.layout;f.save_layout
      end
      raise_window
      set_status_text("Layout aplicado: #{record['name']}")
      write_debug if @debug_file
    end
  end
end
WorkspaceNative::WorkspaceFrame.prepend(WorkspaceNative::LayoutPresets) if defined?(WorkspaceNative::WorkspaceFrame)
