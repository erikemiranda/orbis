# frozen_string_literal: true
require_relative 'native_i18n'
require_relative 'module_icons'
require_relative 'ui_motion'
require 'wx/core'
require 'wx/aui'
require_relative 'layout'
require_relative 'windows_taskbar'
require 'json'
require 'fileutils'
module WorkspaceNative
  ICONS={'home'=>'⌂','notes'=>'▤','tasks'=>'☑','kanban'=>'▥','calendar'=>'▦','timeline'=>'≋','chat'=>'◫','files'=>'▱','graph'=>'◎','boards'=>'▧','team'=>'◎','manager'=>'▥','ai'=>'◇'}.freeze
  LABELS={'home'=>WorkspaceNative::I18n.mark('Visão geral',"Visão geral"),'notes'=>WorkspaceNative::I18n.mark('Notas',"Notas"),'tasks'=>WorkspaceNative::I18n.mark('Tarefas',"Tarefas"),'kanban'=>WorkspaceNative::I18n.mark('Kanban',"Kanban"),'calendar'=>WorkspaceNative::I18n.mark('Calendário',"Calendário"),'timeline'=>WorkspaceNative::I18n.mark('Cronograma',"Cronograma"),'chat'=>WorkspaceNative::I18n.mark('Chat',"Chat"),'files'=>WorkspaceNative::I18n.mark('Arquivos',"Arquivos"),'graph'=>WorkspaceNative::I18n.mark('Rede de notas',"Rede de notas"),'boards'=>WorkspaceNative::I18n.mark('Referências',"Referências"),'team'=>WorkspaceNative::I18n.mark('Equipes',"Equipes"),'manager'=>WorkspaceNative::I18n.mark('Gestão',"Gestão"),'ai'=>WorkspaceNative::I18n.mark('IA opcional',"IA opcional")}.freeze
  class DockFrame < Wx::Frame
    @instances=[]
    class << self
      attr_reader :instances
      # A multiresolution brand icon belongs to the application window,
      # not rubyw.exe. Detached frames inherit the exact product identity.
      def apply_window_icon(window,brand)
        return false unless %w[Mirandesk Orbis].include?(brand)
        root=ENV['ORBIS_APP_ROOT']||File.dirname(__FILE__)
        filename=brand+'.ico'
        paths=[File.join(root,'assets',filename)]
        paths << File.join(File.dirname(ENV['WORKSPACE_LOGO']),filename) if ENV['WORKSPACE_LOGO']
        path=paths.find{|candidate|File.file?(candidate)}
        return false unless path
        bundle=Wx::IconBundle.new
        bundle.add_icon(path,Wx::BITMAP_TYPE_ICO)
        return false if bundle.get_icon_count==0
        window.set_icons(bundle)
        true
      rescue StandardError=>e
        warn WorkspaceNative::I18n.mark("#{brand} window icon not loaded: #{e.message}","{0} window icon not loaded: {1}") if ENV['DOCK_TRACE']
        false
      end
      def apply_mirandesk_icon(window);apply_window_icon(window,WorkspaceNative::I18n.mark('Mirandesk',"Mirandesk"));end
    end
    # Native wx destruction can bypass EVT_CLOSE when opening a detached
    # frame fails. Release window-local taskbar properties before HWND destruction.
    def destroy(*args)
      WindowsTaskbar.clear(self)
      super
    end
    attr_reader :layout_model,:panels
    def initialize(brand:'Mirandesk',pref_file:nil,allowed:WorkspaceLayout::VIEWS,debug_file:nil)
      super(nil,Wx::ID_ANY,brand+WorkspaceNative::I18n.mark(' • Ruby desktop'," • Ruby desktop"),size:[1440,900])
      @brand=brand; @pref_file=pref_file;@debug_file=debug_file;@layout_allowed=allowed
      DockFrame.apply_window_icon(self,brand)
      WindowsTaskbar.apply(self,brand)
      @bg=Wx::Colour.new(brand==WorkspaceNative::I18n.mark('Mirandesk',"Mirandesk") ? '#000000' : '#1b2227')
      @surface=Wx::Colour.new(brand==WorkspaceNative::I18n.mark('Mirandesk',"Mirandesk") ? '#101010' : '#202930')
      @sidebar_bg=Wx::Colour.new(brand==WorkspaceNative::I18n.mark('Mirandesk',"Mirandesk") ? '#060606' : '#222d34')
      @line=Wx::Colour.new(brand==WorkspaceNative::I18n.mark('Mirandesk',"Mirandesk") ? '#383838' : '#46565e')
      @fg=Wx::Colour.new(brand==WorkspaceNative::I18n.mark('Mirandesk',"Mirandesk") ? WorkspaceNative::I18n.mark('#eeeeee',"#eeeeee") : '#e6f3f2');@accent=Wx::Colour.new(brand==WorkspaceNative::I18n.mark('Mirandesk',"Mirandesk") ? WorkspaceNative::I18n.mark('#FFFFFF',"#FFFFFF") : '#83d4c0')
      @font_face=WorkspaceNative::I18n.mark('JetBrains Mono',"JetBrains Mono");set_font(Wx::Font.new(10,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face))
      @panels={};@pane_headers={};@pane_titles={};@pane_closers={};@leaf_windows={};@splitters={};@nav={};@drag=nil;@hint=nil;@rendering=false
      saved=JSON.parse(File.read(pref_file)) rescue {}
      @sidebar_collapsed=saved.is_a?(Hash)&&saved['sidebar_collapsed']==true
      saved=WorkspaceLayout.saved_for_space(saved,@space) if defined?(@space)
      @layout_model=WorkspaceLayout.new(saved['tree'],saved['focus'],allowed:allowed)
      @outer=Wx::Panel.new(self);@outer.set_background_colour(@bg)
      @sidebar=Wx::Panel.new(@outer);@sidebar.set_background_colour(@sidebar_bg);@sidebar.set_min_size([brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 254 : 236,100])
      @main=Wx::Panel.new(@outer);@main.set_background_colour(@bg)
      @topbar=Wx::Panel.new(@main);@topbar.set_background_colour(brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? Wx::Colour.new('#222d34') : @bg);@topbar.set_min_size([-1,brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 62 : 59])
      top=Wx::BoxSizer.new(Wx::HORIZONTAL)
      @sidebar_toggle=drag_handle(@topbar,'☰');@sidebar_toggle.set_min_size(brand==I18n.mark('Orbis') ? [34,34] : [36,37]);@sidebar_toggle.set_tool_tip(WorkspaceNative::I18n.mark('Abrir menu de ferramentas',"Abrir menu de ferramentas"));top.add(@sidebar_toggle,0,Wx::ALIGN_CENTER_VERTICAL|Wx::LEFT,brand==I18n.mark('Orbis') ? 24 : 7)
      @sidebar_toggle.evt_left_up{|_|toggle_module_sidebar}
      @crumb=colored_label(@topbar,WorkspaceNative::I18n.mark('Pessoal / Visão geral',"Pessoal / Visão geral"));top.add(@crumb,1,Wx::ALIGN_CENTER_VERTICAL|Wx::LEFT,brand==I18n.mark('Orbis') ? 14 : 24);@sync_label=colored_label(@topbar,WorkspaceNative::I18n.mark('● Conectando',"● Conectando"));top.add(@sync_label,0,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,10);@dock_reset=drag_handle(@topbar,'▣');@dock_reset.set_min_size([34,32]);@dock_reset.set_tool_tip(WorkspaceNative::I18n.mark('Voltar para um painel',"Voltar para um painel"));@dock_reset.evt_left_up{|_|warn('RESET_NATIVE_CLICK') if ENV['DOCK_TRACE'];call_after{reset_dock_view}};top.add(@dock_reset,0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,6);@dock_reset.hide;@topbar.set_sizer(top)
      @workspace=Wx::Panel.new(@main);@workspace.set_background_colour(@bg)
      main_sizer=Wx::BoxSizer.new(Wx::VERTICAL);main_sizer.add(@topbar,0,Wx::EXPAND)
      if brand==WorkspaceNative::I18n.mark('Orbis',"Orbis")
        @storage_warning=Wx::Panel.new(@main);@storage_warning.set_background_colour(Wx::Colour.new('#393025'));@storage_warning.set_min_size([-1,36]);ws=Wx::BoxSizer.new(Wx::HORIZONTAL);@storage_warning_label=colored_label(@storage_warning,'');@storage_warning_label.set_foreground_colour(Wx::Colour.new(WorkspaceNative::I18n.mark('#f1cd95',"#f1cd95")));ws.add(@storage_warning_label,1,Wx::ALIGN_CENTER_VERTICAL|Wx::LEFT|Wx::RIGHT,18);@storage_warning.set_sizer(ws);main_sizer.add(@storage_warning,0,Wx::EXPAND);@storage_warning.hide
      end
      main_sizer.add(@workspace,1,Wx::EXPAND);@main.set_sizer(main_sizer)
      @parking=Wx::Panel.new(@outer);@parking.hide
      s=Wx::BoxSizer.new(Wx::HORIZONTAL);s.add(@sidebar,0,Wx::EXPAND)
      if brand==I18n.mark('Orbis')
        @rail=Wx::Panel.new(@outer);@rail.set_background_colour(@sidebar_bg);@rail.set_min_size([60,100]);s.add(@rail,0,Wx::EXPAND);@rail.hide
      end
      s.add(@main,1,Wx::EXPAND);@outer.set_sizer(s)
      v=Wx::BoxSizer.new(Wx::VERTICAL);v.add(@outer,1,Wx::EXPAND);set_sizer(v)
      create_status_bar(1);get_status_bar.set_background_colour(@surface);get_status_bar.set_foreground_colour(@fg);get_status_bar.hide;set_status_text(WorkspaceNative::I18n.mark('Arraste as ferramentas para as bordas • até quatro painéis',"Arraste as ferramentas para as bordas • até quatro painéis"))
      build_sidebar(allowed);build_module_rail(allowed) if @rail;build_menu(allowed)
      evt_close do |e|
        if can_close?
          end_pointer_drag(false) if @drag
          snapshot_ratios if resize_in_progress?
          @resize_timer&.stop
          save_layout
          after_close_accepted if respond_to?(:after_close_accepted)
          WindowsTaskbar.clear(self)
          e.skip
        else
          e.veto
        end
      end
      @resize_timer=Wx::Timer.new(self)
      evt_timer(@resize_timer.get_id){settle_resize_motion}
      render_layout
      DockFrame.instances<<self
      evt_window_destroy do |e|
        if e.get_event_object.equal?(self)
          @resize_timer&.stop
          DockFrame.instances.delete(self)
          destroy_dock_preview
        end
        e.skip
      end
      evt_move{|e|call_after{apply_responsive_sidebar if @last_narrow&&@sidebar_open_narrow;refresh_active_drag_geometry};e.skip}
      evt_size do |e|
        e.skip;mark_resize_motion(save:true)
        unless @resize_geometry_queued
          @resize_geometry_queued=true
          call_after do
            @resize_geometry_queued=false
            apply_responsive_sidebar if @last_narrow!=(get_client_size.width<760)||@compact_layout!=compact_tablet_layout?||(@last_narrow&&@sidebar_open_narrow)
            refresh_active_drag_geometry if DockFrame.instances.any?{|f|f.instance_variable_get(:@drag)}
          end
        end
      end
      if Wx::PLATFORM=='WXMSW'&&respond_to?(:evt_dpi_changed)
        evt_dpi_changed do |e|
          e.skip # wx native default scales the top-level frame and its controls
          call_after do
            unless @drag||@rendering
              @outer.layout;layout;refresh_pane_chrome
              @responsive_buckets={}
              responsive_layout_changed if respond_to?(:responsive_layout_changed)
              refresh_tools if respond_to?(:refresh_tools)&&!@notes_dirty&&!@voice
              save_layout
            end
          end
        end
      end

    end
    def resize_in_progress?;!!@resize_in_progress;end
    # Keep native splitter motion immediate. Heavy reflow and disk persistence
    # run once after the last pointer movement, not on every sash event.
    def mark_resize_motion(save:false)
      return if @rendering||!@resize_timer
      unless resize_in_progress?
        @resize_suspended_layouts={}
        (@resize_layout_targets||{}).each_value do |window,heavy|
          next unless native_window_alive?(window)&&window.is_shown_on_screen&&heavy.call
          @resize_suspended_layouts[window]=window.get_auto_layout
          window.set_auto_layout(false)
        end
      end
      @resize_in_progress=true
      @resize_save_pending||=save
      @resize_timer.start_once(180)
    end
    def settle_resize_motion
      return unless resize_in_progress?
      if @rendering||@drag||@canvas_drag||@voice||Wx.get_mouse_state.left_is_down
        @resize_timer.start_once(180);return
      end
      @resize_in_progress=false
      restore_resize_layouts
      if @resize_save_pending
        @resize_save_pending=false;snapshot_ratios;save_layout
      end
      responsive_layout_changed if respond_to?(:responsive_layout_changed)
      flush_deferred_resize_refresh if respond_to?(:flush_deferred_resize_refresh)
      write_debug if @debug_file
    end
    # wx's native tracking sash is a low-cost interactive preview for dense
    # workspaces. Small layouts continue resizing actual content live; large
    # lists would otherwise re-layout hundreds of native controls per pixel.
    def update_splitter_motion_mode
      return unless @brand==I18n.mark('Orbis')&&respond_to?(:rows)&&@state.is_a?(Hash)
      return if @rendering||resize_in_progress?||@drag
      views=@layout_model.leaves
      units=views.sum do |view|
        case view
        when 'tasks','kanban';rows('tasks').size
        when 'notes';rows('notes').size/2
        when 'chat';rows('messages').size/2
        when 'files';rows('files').size/2
        when 'boards';rows('boardItems').size/4
        else;0
        end
      end
      preview=views.size>=3||units>=24||(views.size>=2&&(views&%w[notes tasks kanban chat files]).any?)
      preview=false if ENV['ORBIS_LIVE_CONTENT_RESIZE']=='1'
      @resize_motion_mode=preview ? 'native-sash-preview' : 'live-content'
      @splitters.each_value do |sw|
        next unless native_window_alive?(sw)
        old=sw.get_window_style_flag
        desired=preview ? (old & ~Wx::SP_LIVE_UPDATE) : (old | Wx::SP_LIVE_UPDATE)
        sw.set_window_style_flag(desired) if desired!=old
      end
    end
    def restore_resize_layouts
      layouts=@resize_suspended_layouts||{}
      @resize_suspended_layouts={}
      layouts.each do |window,automatic|
        next unless native_window_alive?(window)
        window.set_auto_layout(automatic)
        window.layout if window.is_shown_on_screen
      end
    end
    def compact_tablet_layout?
      z=get_client_size
      @brand==I18n.mark('Orbis')&&z.width.between?(840,1150)&&z.height.between?(450,700)&&z.width>z.height
    end
    def update_compact_chrome
      compact=@compact_layout
      return unless @brand==I18n.mark('Orbis')
      if @last_narrow
        @sidebar.set_max_size([-1,-1])
      else
        @sidebar.set_min_size([compact ? 190 : 254,100])
        @sidebar.set_max_size([compact ? 190 : -1,-1])
      end
      @topbar.set_min_size([-1,compact ? 42 : (@last_narrow ? 56 : 62)])
      @sidebar_toggle.set_min_size(compact ? [28,28] : [34,34])
      @layout_profiles_top_button.set_min_size(compact ? [144,30] : [160,37]) if native_window_alive?(@layout_profiles_top_button)
      @nav.each_value do |n|
        n.set_min_size(compact ? [150,29] : [190,@last_narrow ? 52 : 43]);n.refresh
        item=@nav_list.get_sizer.get_item(n);item.set_border(compact ? 7 : 13) if item
      end
      @nav_list.layout;@nav_list.fit_inside
      @pane_titles.each_value{|t|t.set_min_size([compact ? 72 : 120,compact ? 29 : (@last_narrow ? 41 : 38)]) if native_window_alive?(t)}
      (@pane_header_buttons||{}).each_value{|arr|arr.each{|b|b.set_min_size(compact ? [25,25] : [28,28]) if native_window_alive?(b)}}
      @pane_headers.each_value{|h|h.layout if native_window_alive?(h)}
      @brand_row_item.set_border(compact ? 11 : 23) if @brand_row_item
      @brand_spacer_item.set_min_size(0,compact ? 8 : 37) if @brand_spacer_item
      @nav_section_spacer.set_min_size(0,compact ? 8 : 25) if @nav_section_spacer
      if native_window_alive?(@sidebar_wordmark)
        f=@sidebar_wordmark.get_font;f.set_fractional_point_size(compact ? 11.25 : 17.25);@sidebar_wordmark.set_font(f)
      end
      if native_window_alive?(@sidebar_subtitle)
        f=@sidebar_subtitle.get_font;f.set_fractional_point_size(compact ? 5.25 : 7);@sidebar_subtitle.set_font(f)
      end
      if native_window_alive?(@spaces)
        @spaces.set_min_size([-1,compact ? 31 : 36]);f=get_font;f.set_fractional_point_size(compact ? 8.25 : 11.25);@spaces.set_font(f)
      end
      @sidebar_space_add.set_min_size(compact ? [28,31] : [33,36]) if native_window_alive?(@sidebar_space_add)
      apply_sidebar_logo_size
      [@sidebar_profile_item,@sidebar_storage_item,@sidebar_update_item,@sidebar_footer_item].compact.each{|item|item.set_border(compact ? 11 : 20)}
      @sidebar_profile_spacer.set_min_size(0,compact ? 5 : 8) if @sidebar_profile_spacer
      @sidebar_storage_spacer.set_min_size(0,compact ? 14 : 24) if @sidebar_storage_spacer
      @sidebar_update_button.set_min_size([-1,compact ? 20 : 30]) if native_window_alive?(@sidebar_update_button)
      @sidebar_summary_signature=nil;refresh_sidebar_summary if respond_to?(:refresh_sidebar_summary)
      style_topbar_labels(@last_narrow)
      @sidebar.layout
    end
    def apply_sidebar_logo_size
      return unless native_window_alive?(@sidebar_brand_bitmap)
      full=@sidebar_brand_source_bitmap||@sidebar_default_bitmap
      return unless full&&full.is_ok
      size=@compact_layout ? 30 : 45
      bmp=if size==full.get_width&&size==full.get_height;full;else;Wx::Bitmap.new(full.convert_to_image.scale(size,size,Wx::IMAGE_QUALITY_HIGH));end
      @sidebar_brand_bitmap.set_bitmap(bmp);@sidebar_brand_bitmap.set_min_size([size,size])
    end
    def style_topbar_labels(narrow)
      return unless @sync_label&&@crumb
      [[@crumb,@compact_layout ? 8.25 : (narrow ? 9.0 : (@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 11.25 : 10.5))],[@sync_label,@compact_layout ? 7.5 : (narrow ? 6.75 : (@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 8.25 : 7.5))]].each do |label,points|
        f=Wx::Font.new(points.round,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face);f.set_fractional_point_size(points) if f.respond_to?(:set_fractional_point_size);label.set_font(f)
      end
    end
    def toggle_module_sidebar
      return if @drag||@rendering
      if get_client_size.width<760
        @sidebar_open_narrow=!@sidebar_open_narrow
        apply_responsive_sidebar
      else
        @sidebar_collapsed=!@sidebar_collapsed
        # Resize existing controls, not the dock tree. Keep logical ratios and
        # focus unchanged, including a selected editor with an unsaved draft.
        apply_responsive_sidebar
        save_layout
      end
    end
    def apply_responsive_sidebar
      return if @drag||!native_window_alive?(@sidebar)||!native_window_alive?(@sidebar_toggle)
      narrow=get_client_size.width<760
      compact=compact_tablet_layout?;compact_transition=@compact_layout!=compact;@compact_layout=compact
      transition=@last_narrow!=narrow
      @sidebar_open_narrow=false if transition
      @last_narrow=narrow
      visible=narrow ? @sidebar_open_narrow : !@sidebar_collapsed
      changed=transition||compact_transition||(@sidebar.is_shown!=visible)||(@rail&&@rail.is_shown==visible)
      if transition
        sizer=@outer.get_sizer
        if narrow
          @sidebar.hide;sizer.detach(@sidebar);@sidebar_overlay=true
          # Native GTK child panels can remain underneath sibling windows even
          # after Raise(); use an owned, borderless tool window as the overlay.
          @sidebar_overlay_frame=Wx::Frame.new(self,Wx::ID_ANY,'',style:Wx::FRAME_NO_TASKBAR|Wx::FRAME_TOOL_WINDOW|Wx::BORDER_NONE)
          @sidebar_overlay_frame.set_background_colour(@sidebar_bg)
          @sidebar.reparent(@sidebar_overlay_frame)
          os=Wx::BoxSizer.new(Wx::VERTICAL);os.add(@sidebar,1,Wx::EXPAND);@sidebar_overlay_frame.set_sizer(os)
          @sidebar_overlay_frame.evt_char_hook do |e|
            if e.get_key_code==Wx::K_ESCAPE&&!@drag;@sidebar_open_narrow=false;apply_responsive_sidebar;else;e.skip;end
          end
          @sidebar_overlay_frame.evt_close{|e|e.veto;@sidebar_open_narrow=false;apply_responsive_sidebar}
        elsif @sidebar_overlay
          @sidebar_overlay=false
          if native_window_alive?(@sidebar_overlay_frame)
            @sidebar_overlay_frame.hide;@sidebar_overlay_frame.get_sizer.detach(@sidebar);@sidebar.reparent(@outer);old=@sidebar_overlay_frame;@sidebar_overlay_frame=nil;old.destroy
          end
          @sidebar.set_min_size([@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 254 : 236,100]);sizer.insert(0,@sidebar,0,Wx::EXPAND)
        end
        @topbar.set_min_size([-1,narrow ? (@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 56 : 54) : (@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 62 : 59)])
        @nav.each_value{|n|n.set_min_size([190,narrow ? 52 : (@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 43 : 42)]);n.refresh}
        @nav_list&.layout;@nav_list&.fit_inside
        @pane_titles.each_value{|t|t.set_min_size([120,narrow ? (@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 41 : 38) : (@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 38 : 33)]) if native_window_alive?(t)}
        @pane_headers.each_value{|h|h.layout if native_window_alive?(h)}
        style_topbar_labels(narrow)

      end
      update_compact_chrome if compact_transition||transition
      @sidebar_toggle.set_tool_tip(visible ? WorkspaceNative::I18n.mark('Recolher menu de ferramentas',"Recolher menu de ferramentas") : WorkspaceNative::I18n.mark('Mostrar menu de ferramentas',"Mostrar menu de ferramentas"))
      @sidebar.show(visible)
      @rail.show(!visible) if native_window_alive?(@rail)
      @layout_profiles_top_button.show(!narrow) if native_window_alive?(@layout_profiles_top_button)
      if changed
        was_rendering=@rendering
        @rendering=true
        begin
          @topbar.layout;@outer.layout;layout;@workspace.layout
          @splitters.to_a.reverse_each do |node,sw|
            next unless native_window_alive?(sw)
            extent=(node['axis']=='x' ? sw.get_client_size.width : sw.get_client_size.height)-sw.get_sash_size
            sw.set_sash_position((extent*node['ratio']).round) if extent>40
            sw.layout
          end
        ensure
          @rendering=was_rendering
        end
      end
      if narrow&&native_window_alive?(@sidebar_overlay_frame)
        if visible
          sz=@outer.get_screen_rect;width=@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? [310,(sz.width*0.87).round].min : [290,(sz.width*0.85).round].min
          @sidebar.set_min_size([width,100]);@sidebar_overlay_frame.set_size(sz.x,sz.y,width,sz.height)
          @sidebar_overlay_frame.show_without_activating;@sidebar_overlay_frame.layout;@sidebar_overlay_frame.raise_window;@sidebar.layout
        else;@sidebar_overlay_frame.hide;end
      end
      return unless changed
      responsive_layout_changed if respond_to?(:responsive_layout_changed)
      write_debug if @debug_file
    end
    def colored_label(parent,text,large:false)
      t=Wx::StaticText.new(parent,Wx::ID_ANY,text)
      t.set_foreground_colour(@fg)
      f=Wx::Font.new(large ? 14 : 10,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face)
      t.set_font(f);t
    end
    def drag_handle(parent,text,view:nil)
      nav_parent=parent==@sidebar||parent==@nav_list
      obj=Wx::Panel.new(parent);obj.set_background_colour(nav_parent ? @sidebar_bg : @surface);hover=false
      obj.set_cursor(Wx::Cursor.new(Wx::CURSOR_HAND))
      obj.evt_paint do
        obj.paint do |dc|
          active=(nav_parent && @nav[@layout_model.focused]==obj)
          open=nav_parent&&view&&@layout_model.leaves.include?(view)
          if active&&@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis")
            base=@accent_surface||Wx::Colour.new('#324949')
          else
            base=active ? @fg : (nav_parent ? (@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis")&&respond_to?(:orbis_tone) ? (hover ? orbis_tone('#304148') : (open ? orbis_tone('#2d4146') : @sidebar_bg)) : (hover||open ? @surface : @sidebar_bg)) : parent.get_background_colour)
          end
          dc.set_background(Wx::Brush.new(nav_parent ? @sidebar_bg : parent.get_background_colour));dc.clear
          dc.set_pen(Wx::TRANSPARENT_PEN);dc.set_brush(Wx::Brush.new(base));dc.draw_rounded_rectangle(0,0,obj.get_client_size.width,obj.get_client_size.height,@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 8 : 3)
          if text.include?(WorkspaceNative::I18n.mark('Segure',"Segure"))||text==I18n.mark('● Gravar');dc.set_pen(Wx::Pen.new(@line));dc.set_brush(Wx::TRANSPARENT_BRUSH);dc.draw_rounded_rectangle(0,0,obj.get_client_size.width-1,obj.get_client_size.height-1,3);end
          if active&&@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis");dc.set_brush(Wx::Brush.new(@accent));dc.draw_rounded_rectangle(1,1,3,[obj.get_client_size.height-2,1].max,2);end
          if open&&!active
            dc.set_brush(Wx::Brush.new(@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? (@accent_base||@accent) : @line));dc.draw_rectangle(0,3,2,[obj.get_client_size.height-6,1].max)
          end
          dc.set_text_foreground(active ? (@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? (@accent_fg||@accent) : @bg) : (nav_parent ? (@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis")&&respond_to?(:orbis_tone) ? orbis_tone('#c6d1d5') : Wx::Colour.new(WorkspaceNative::I18n.mark('#bbbbbb',"#bbbbbb"))) : @fg))
          scale=@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? (@orbis_font_size||10)/10.0 : 1.0
          points=(nav_parent ? (@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? (@compact_layout ? 8.25 : 10.5) : 9.0) : (view ? (@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 9.0 : 7.5) : ((text.include?(WorkspaceNative::I18n.mark('Segure',"Segure"))||text==I18n.mark('● Gravar')) ? 9.75 : 13.0)))*scale
          font=Wx::Font.new(points.round,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,active ? (Wx.const_defined?(:FONTWEIGHT_SEMIBOLD) ? Wx::FONTWEIGHT_SEMIBOLD : Wx::FONTWEIGHT_BOLD) : Wx::FONTWEIGHT_NORMAL,false,@font_face)
          font.set_fractional_point_size(points) if font.respond_to?(:set_fractional_point_size)
          dc.set_font(font)
          icon_color=@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? @accent : (active ? @bg : @fg)
          if view&&nav_parent
            icon_size=@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? (@compact_layout ? 15 : 20) : 12
            draw_tool_icon(dc,view,@compact_layout ? 8 : 14,(obj.get_client_size.height-icon_size)/2,icon_size,icon_color)
            label=LABELS[view];tw,th=dc.get_text_extent(label);dc.draw_text(label,@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? (@compact_layout ? 29 : 41) : 39,[(obj.get_client_size.height-th)/2,2].max)
            if view=='ai'
              indicator=%w[local online].include?(@ai_mode) ? 'ON' : 'OFF'
              f=Wx::Font.new(8,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face);f.set_fractional_point_size(7.5) if f.respond_to?(:set_fractional_point_size);dc.set_font(f)
              bw,bh=dc.get_text_extent(indicator);dc.draw_text(indicator,[obj.get_client_size.width-58-bw,tw+47].max,(obj.get_client_size.height-bh)/2)
            end
            grip_color=active ? icon_color : (@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis")&&respond_to?(:orbis_tone) ? orbis_tone(WorkspaceNative::I18n.mark('#a2b9bc',"#a2b9bc")) : Wx::Colour.new('#666666'))
            draw_grip(dc,[obj.get_client_size.width-29,18].max,(obj.get_client_size.height-10)/2,grip_color)
          elsif view
            strength=obj.instance_variable_get(:@dock_settle_strength).to_f
            if strength>0
              dc.set_pen(Wx::TRANSPARENT_PEN);dc.set_brush(Wx::Brush.new(UIMotion.blend(base,Wx::Colour.new('#387CD8'),strength*0.28)))
              dc.draw_rounded_rectangle(0,0,obj.get_client_size.width,obj.get_client_size.height,3)
            end
            grip_color=@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis")&&respond_to?(:orbis_tone) ? orbis_tone(WorkspaceNative::I18n.mark('#a2b9bc',"#a2b9bc")) : Wx::Colour.new('#666666')
            draw_grip(dc,5,(obj.get_client_size.height-10)/2,grip_color)
            label=LABELS[view];tw,th=dc.get_text_extent(label);dc.draw_text(label,23,[(obj.get_client_size.height-th)/2,2].max)
          elsif %w[☰ ▣].include?(text)
            # Draw toolbar icons directly instead of relying on a font glyph that
            # may be absent on the target Windows installation.
            cx=obj.get_client_size.width/2;cy=obj.get_client_size.height/2
            dc.set_pen(Wx::Pen.new(@fg,1));dc.set_brush(Wx::TRANSPARENT_BRUSH)
            if text=='☰'
              [-5,0,5].each{|dy|dc.draw_line(cx-7,cy+dy,cx+7,cy+dy)}
            else
              dc.draw_rectangle(cx-7,cy-6,14,12);dc.draw_rectangle(cx-4,cy-3,8,6)
            end
          else
            tw,th=dc.get_text_extent(text);dc.draw_text(text,[(obj.get_client_size.width-tw)/2,2].max,[(obj.get_client_size.height-th)/2,2].max)
          end
        end
      end
      obj.evt_enter_window{|e|hover=true;obj.refresh;e.skip};obj.evt_leave_window{|e|hover=false;obj.refresh;e.skip}
      obj
    end
    # Resolution-independent glyphs: not Unicode emoji, no font fallback on Windows.
    def refresh_module_navigation
      (@nav.values+(@rail_nav||{}).values).each{|w|w.refresh if native_window_alive?(w)}
    end
    def rail_button(parent,key,label,view:nil,&action)
      w=Wx::Panel.new(parent,Wx::ID_ANY,style:Wx::BORDER_NONE|Wx::TAB_TRAVERSAL)
      w.set_min_size([48,48]);w.set_background_colour(@sidebar_bg);w.set_background_style(Wx::BG_STYLE_PAINT)
      w.set_name(I18n.render(label));w.set_tool_tip(I18n.render(label));w.set_can_focus(true);w.set_cursor(Wx::Cursor.new(Wx::CURSOR_HAND))
      hover=false
      w.evt_paint do
        w.paint_buffered do |dc|
          cw,ch=w.get_client_size.width,w.get_client_size.height
          active=view&&@layout_model.focused==view
          opened=view&&@layout_model.leaves.include?(view)
          dc.set_background(Wx::Brush.new(@sidebar_bg));dc.clear
          if active||hover||opened||w.has_focus?
            bg=active ? (@accent_surface||@surface) : @surface
            dc.set_pen(Wx::TRANSPARENT_PEN);dc.set_brush(Wx::Brush.new(bg));dc.draw_rounded_rectangle(0,1,cw-1,ch-2,8)
          end
          if active
            dc.set_brush(Wx::Brush.new(@accent));dc.draw_rounded_rectangle(1,6,2,ch-12,2)
          end
          if w.has_focus?
            dc.set_pen(Wx::Pen.new(@accent,1,Wx::PENSTYLE_DOT));dc.set_brush(Wx::TRANSPARENT_BRUSH);dc.draw_rounded_rectangle(2,2,cw-5,ch-5,8)
          end
          draw_tool_icon(dc,key,(cw-24)/2,(ch-24)/2,24,active ? (@accent_fg||@accent) : @fg)
        end
      end
      w.evt_enter_window{|e|hover=true;w.refresh;e.skip};w.evt_leave_window{|e|hover=false;w.refresh;e.skip}
      w.evt_set_focus{|e|w.refresh;e.skip};w.evt_kill_focus{|e|w.refresh;e.skip}
      w.evt_key_down{|e|if [Wx::K_SPACE,Wx::K_RETURN].include?(e.get_key_code);call_after{action.call};else;e.skip;end}
      w.evt_left_up{|_|call_after{action.call}} unless view
      w
    end
    def build_module_rail(allowed)
      @rail_nav={}
      rs=Wx::BoxSizer.new(Wx::VERTICAL)
      logo=Wx::Panel.new(@rail);logo.set_min_size([48,56]);logo.set_background_style(Wx::BG_STYLE_PAINT)
      logo.set_tool_tip(I18n.render(I18n.mark('Expandir módulos')));logo.set_can_focus(true);logo.set_cursor(Wx::Cursor.new(Wx::CURSOR_HAND))
      logo.evt_paint do
        logo.paint_buffered do |dc|
          dc.set_background(Wx::Brush.new(@sidebar_bg));dc.clear
          bitmap=@sidebar_brand_source_bitmap||@sidebar_default_bitmap
          if bitmap&&bitmap.is_ok
            bm=@rail_logo_bitmap_cache
            unless bm&&@rail_logo_source.equal?(bitmap)
              source=bitmap.convert_to_image;scale=[42.0/source.get_width,42.0/source.get_height].min
              bm=Wx::Bitmap.new(source.scale((source.get_width*scale).round,(source.get_height*scale).round,Wx::IMAGE_QUALITY_HIGH));@rail_logo_source=bitmap;@rail_logo_bitmap_cache=bm
            end
            dc.draw_bitmap(bm,(logo.get_client_size.width-bm.get_width)/2,(logo.get_client_size.height-bm.get_height)/2,true)
          end
        end
      end
      logo.evt_left_up{|_|toggle_module_sidebar};logo.evt_key_down{|e|if [Wx::K_SPACE,Wx::K_RETURN].include?(e.get_key_code);toggle_module_sidebar;else;e.skip;end}
      @rail_logo=logo;rs.add(logo,0,Wx::ALIGN_CENTER_HORIZONTAL|Wx::TOP,8)
      expand=rail_button(@rail,'rail-expand',I18n.mark('Expandir módulos')){toggle_module_sidebar};rs.add(expand,0,Wx::ALIGN_CENTER_HORIZONTAL)
      navigation=Wx::ScrolledWindow.new(@rail,Wx::ID_ANY,style:Wx::VSCROLL|Wx::BORDER_NONE)
      navigation.set_background_colour(@sidebar_bg);navigation.set_scroll_rate(0,12);ns=Wx::BoxSizer.new(Wx::VERTICAL);navigation.set_sizer(ns)
      allowed.each do |view|
        w=rail_button(navigation,view,LABELS[view],view:view){navigate(view)}
        @rail_nav[view]=w;bind_drag(w,view,true)
        if respond_to?(:open_tool_instance)
          w.evt_right_down do |_|
            m=Wx::Menu.new;id=next_id;m.append(id,I18n.mark('Nova instância em nova janela'))
            call_after{guarded{open_tool_instance(view)}} if w.get_popup_menu_selection_from_user(m)==id
          end
        end
        ns.add(w,0,Wx::ALIGN_CENTER_HORIZONTAL|Wx::BOTTOM,1)
      end
      navigation.fit_inside;rs.add(navigation,1,Wx::EXPAND)
      @rail_controls={}
      [['settings-person',I18n.mark('Meu perfil'),-> {profile}],['rail-layout',I18n.mark('Perfis de tela'),-> {layout_presets_dropdown(@rail_controls['rail-layout'])}],['settings-update',I18n.mark('Checar atualizações'),-> {check_desktop_update(true)}],['rail-settings',I18n.mark('Configurações'),-> {settings}]].each do |key,label,cb|
        next if key=='rail-layout'&&@detached
        w=rail_button(@rail,key,label,&cb);@rail_controls[key]=w;rs.add(w,0,Wx::ALIGN_CENTER_HORIZONTAL)
      end
      rs.add_spacer(7);@rail.set_sizer(rs)
    end
    def draw_grip(dc,x,y,col)
      dc.set_pen(Wx::TRANSPARENT_PEN);dc.set_brush(Wx::Brush.new(col))
      3.times{|r|2.times{|c|dc.draw_rectangle(x+c*4,y+r*4,2,2)}}
    end
    def draw_tool_icon(dc,key,x,y,size,col)
      canonical={'rail-expand'=>'expand','rail-layout'=>'spaces','rail-settings'=>'settings','settings-person'=>'profile','settings-update'=>'update','settings-storage'=>'storage','settings-browser'=>'browser'}.fetch(key,key)
      if @brand==I18n.mark('Orbis')&&(paths=MODULE_ICON_POINTS[canonical])
        f=size.to_f/24
        pen=Wx::Pen.new(col,[(2*f).round,1].max)
        pen.set_cap(Wx::CAP_ROUND) if pen.respond_to?(:set_cap);pen.set_join(Wx::JOIN_ROUND) if pen.respond_to?(:set_join)
        dc.set_pen(pen);dc.set_brush(Wx::TRANSPARENT_BRUSH)
        paths.each do |path|
          points=path.map{|a,b|Wx::Point.new(x+(a*f).round,y+(b*f).round)}
          dc.draw_lines(points) if points.size>=2
        end
        return
      end
      f=size.to_f/20
      pt=->(a,b){[x+(a*f).round,y+(b*f).round]}
      ln=->(a,b,c,d){dc.draw_line(*pt.call(a,b),*pt.call(c,d))}
      poly=->(points){points.each_cons(2){|a,b|ln.call(*a,*b)}}
      rect=->(a,b,w,h){dc.draw_rectangle(*pt.call(a,b),[(w*f).round,1].max,[(h*f).round,1].max)}
      ellipse=->(a,b,w,h){dc.draw_ellipse(*pt.call(a,b),[(w*f).round,1].max,[(h*f).round,1].max)}
      dc.set_pen(Wx::Pen.new(col,[ (1.5*f).round,1].max));dc.set_brush(Wx::TRANSPARENT_BRUSH)
      case key
      when 'home';poly.call([[2,9],[10,2],[18,9],[16,9],[16,18],[12,18],[12,12],[8,12],[8,18],[4,18],[4,9],[2,9]])
      when 'notes';rect.call(4,2,13,16);ln.call(7,6,14,6);ln.call(7,10,14,10);ln.call(7,14,12,14);ln.call(2,5,5,5);ln.call(2,9,5,9);ln.call(2,13,5,13)
      when 'tasks';rect.call(2,2,16,16);poly.call([[5,10],[8,13],[15,6]])
      when 'kanban';rect.call(2,3,4,14);rect.call(8,3,4,10);rect.call(14,3,4,14)
      when 'calendar';rect.call(2,4,16,14);ln.call(2,8,18,8);ln.call(6,1,6,6);ln.call(14,1,14,6);rect.call(5,11,2,2);rect.call(9,11,2,2);rect.call(13,11,2,2);rect.call(5,15,2,1)
      when 'timeline';ln.call(3,3,3,18);ln.call(3,18,18,18);rect.call(5,4,8,3);rect.call(8,9,10,3);rect.call(5,14,5,2)
      when 'chat';poly.call([[2,3],[18,3],[18,14],[9,14],[5,18],[5,14],[2,14],[2,3]]);ln.call(6,7,14,7);ln.call(6,10,12,10)
      when 'files';poly.call([[2,5],[8,5],[10,7],[18,7],[18,17],[2,17],[2,5]]);ln.call(2,10,18,10)
      when 'graph';ln.call(5,5,15,5);ln.call(5,5,10,15);ln.call(15,5,10,15);ellipse.call(2,2,6,6);ellipse.call(12,2,6,6);ellipse.call(7,12,6,6)
      when 'boards';rect.call(2,3,16,14);ellipse.call(12,6,3,3);poly.call([[3,15],[7,10],[10,13],[13,11],[17,15]])
      when 'team';ellipse.call(7,2,6,6);ellipse.call(1,5,5,5);ellipse.call(14,5,5,5);poly.call([[5,18],[5,13],[7,10],[13,10],[15,13],[15,18]]);poly.call([[1,16],[1,12],[4,10]]);poly.call([[19,16],[19,12],[16,10]])
      when 'manager';ln.call(2,18,18,18);rect.call(3,11,3,7);rect.call(9,7,3,11);rect.call(15,3,3,15)
      when 'ai';poly.call([[10,1],[12,7],[19,10],[12,12],[10,19],[8,12],[1,10],[8,7],[10,1]])
      when 'rail-expand';poly.call([[4,3],[12,10],[4,17]]);poly.call([[10,3],[18,10],[10,17]])
      when 'rail-layout';rect.call(2,3,16,14);ln.call(10,3,10,17);ln.call(10,10,18,10)
      when 'rail-settings';ellipse.call(4,4,12,12);ellipse.call(8,8,4,4);[[10,0,10,4],[10,16,10,20],[0,10,4,10],[16,10,20,10],[3,3,6,6],[14,14,17,17],[3,17,6,14],[14,6,17,3]].each{|a|ln.call(*a)}
      when 'settings-update';poly.call([[17,8],[17,3],[13,6]]);poly.call([[17,8],[15,13],[10,17],[5,15],[2,10],[4,5],[9,3],[13,6]])
      when 'settings-person';ellipse.call(7,2,6,6);poly.call([[4,18],[4,13],[7,10],[13,10],[16,13],[16,18]])
      when 'settings-access';rect.call(4,9,12,9);poly.call([[6,9],[6,5],[8,3],[12,3],[14,5],[14,9]]);ln.call(10,12,10,15)
      when 'settings-storage';rect.call(2,4,16,6);rect.call(2,11,16,6);ln.call(5,7,7,7);ln.call(5,14,7,14)
      when 'settings-browser';ellipse.call(2,2,16,16);ellipse.call(7,2,6,16);ln.call(2,10,18,10)
      when 'settings-info';ellipse.call(2,2,16,16);ln.call(10,9,10,15);ellipse.call(9,5,2,2)
      else;ellipse.call(3,3,14,14)
      end
    end
    def build_sidebar(allowed)
      s=Wx::BoxSizer.new(Wx::VERTICAL);brand_row=Wx::BoxSizer.new(Wx::HORIZONTAL)
      logo_path=ENV['WORKSPACE_LOGO'];if logo_path&&File.file?(logo_path)
        begin
          im=Wx::Image.new(logo_path);size=@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 45 : 40;bm=Wx::Bitmap.new(im.scale(size,size));@sidebar_default_bitmap=bm;@sidebar_brand_bitmap=Wx::StaticBitmap.new(@sidebar,Wx::ID_ANY,bm);@sidebar_brand_bitmap.set_min_size([size,size]);brand_row.add(@sidebar_brand_bitmap,0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 12 : 8)
        rescue StandardError
        end
      end
      words=Wx::BoxSizer.new(Wx::VERTICAL);wordmark=colored_label(@sidebar,@brand,large:true);if @brand==WorkspaceNative::I18n.mark('Orbis',"Orbis");f=wordmark.get_font;f.set_fractional_point_size(17.25) if f.respond_to?(:set_fractional_point_size);wordmark.set_font(f);end;@sidebar_wordmark=wordmark;words.add(wordmark,0,Wx::ALL,1);subtitle=colored_label(@sidebar,@brand==WorkspaceNative::I18n.mark('Mirandesk',"Mirandesk") ? WorkspaceNative::I18n.mark('ERIKE MIRANDA / STUDIO',"ERIKE MIRANDA / STUDIO") : WorkspaceNative::I18n.mark('WORKSPACE / LOCAL',"WORKSPACE / LOCAL"));subtitle.set_font(Wx::Font.new(@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 7 : 6,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face));@sidebar_subtitle=subtitle;words.add(subtitle,0,Wx::ALL,1);brand_row.add(words,1,Wx::EXPAND)
      @brand_row_item=s.add(brand_row,0,Wx::EXPAND|Wx::TOP|Wx::LEFT|Wx::RIGHT,@brand==I18n.mark('Orbis') ? 23 : 22)
      @brand_spacer_item=s.add_spacer(@brand==WorkspaceNative::I18n.mark('Mirandesk',"Mirandesk") ? 34 : 37)
      l=colored_label(@sidebar,WorkspaceNative::I18n.mark('ESPAÇOS DE TRABALHO',"ESPAÇOS DE TRABALHO"));l.set_font(Wx::Font.new(7,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face));l.set_foreground_colour(Wx::Colour.new('#888888'));s.add(l,0,Wx::LEFT|Wx::BOTTOM,@brand==WorkspaceNative::I18n.mark('Mirandesk',"Mirandesk") ? 10 : 9)
      add_sidebar_controls(s)
      @nav_section_spacer=s.add_spacer(@brand==WorkspaceNative::I18n.mark('Mirandesk',"Mirandesk") ? 24 : 25);l=colored_label(@sidebar,WorkspaceNative::I18n.mark('ORGANIZAÇÃO',"ORGANIZAÇÃO"));l.set_font(Wx::Font.new(7,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face));l.set_foreground_colour(Wx::Colour.new('#888888'));s.add(l,0,Wx::LEFT|Wx::BOTTOM,@brand==WorkspaceNative::I18n.mark('Mirandesk',"Mirandesk") ? 16 : 13)
      @nav_list=Wx::ScrolledWindow.new(@sidebar,Wx::ID_ANY,style:Wx::VSCROLL|Wx::BORDER_NONE)
      @nav_list.set_background_colour(@sidebar_bg);@nav_list.set_scroll_rate(0,12)
      nav_sizer=Wx::BoxSizer.new(Wx::VERTICAL);@nav_list.set_sizer(nav_sizer)
      allowed.each do |view|
        label=drag_handle(@nav_list,LABELS[view],view:view)
        label.set_min_size([190,@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 43 : 42]);label.set_cursor(Wx::Cursor.new(Wx::CURSOR_HAND));label.set_tool_tip(WorkspaceNative::I18n.mark('Clique para abrir · arraste qualquer área do botão',"Clique para abrir · arraste qualquer área do botão"))
        @nav[view]=label;nav_sizer.add(label,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 13 : 12)
        bind_drag(label,view,true)
        if respond_to?(:open_tool_instance)
          label.evt_right_down do |_|
            m=Wx::Menu.new;id=next_id;m.append(id,WorkspaceNative::I18n.mark('Nova instância em nova janela',"Nova instância em nova janela"))
            if label.get_popup_menu_selection_from_user(m)==id
              call_after{guarded{open_tool_instance(view)}}
            end
          end
        end
      end
      @nav_list.fit_inside;s.add(@nav_list,1,Wx::EXPAND)
      @nav_list.evt_scrollwin{|e|e.skip;call_after{write_debug} if @debug_file}
      @nav_list.evt_mousewheel{|e|e.skip;call_after{write_debug} if @debug_file}
      sidebar_footer(s)
      @sidebar.set_sizer(s)
    end
    def add_sidebar_controls(_s);end
    def sidebar_footer(s);help=colored_label(@sidebar,WorkspaceNative::I18n.mark('Arraste para dividir a tela',"Arraste para dividir a tela"));s.add(help,0,Wx::ALL,12);end
    def next_id; @menu_id ||= 12000; @menu_id+=1; end
    def build_menu(allowed)
      id=next_id
      evt_menu(id){reset_dock_view}
      set_accelerator_table(Wx::AcceleratorTable.new([Wx::ACCEL_CTRL.to_i,48,id,nil]))
      # Child text controls and native scrollers can swallow accelerators;
      # intercept this workspace shortcut before the focused child.
      evt_char_hook do |e|
        if @drag&&e.get_key_code==Wx::K_ESCAPE;end_pointer_drag(false)
        elsif e.control_down && e.get_key_code==48
          reset_dock_view
        else;e.skip;end
      end
    end
    def reset_dock_view
      if @rendering;@pending_dock_action=[:reset];return;end
      return if @layout_model.leaves.size<=1
      return if @layout_model.focused!='notes'&&!allowed_to_change?
      @layout_model.reset;render_layout
    end
    def can_close?;allowed_to_change?;end
    def allowed_to_change?;true;end
    def navigate(view)
      if @rendering;@pending_dock_action=[:navigate,view];return;end
      return unless @layout_model.leaves.include?(view)||@layout_model.focused!='notes'||allowed_to_change?
      old=@layout_model.tree.to_json
      if @layout_model.select(view)
        old==@layout_model.tree.to_json ? focus_view(view) : render_layout
        if @last_narrow&&@sidebar_open_narrow;@sidebar_open_narrow=false;call_after{apply_responsive_sidebar};end
      end
    end
    def split(view,target,side)
      if @rendering;@pending_dock_action=[:split,view,target,side];return;end
      # Reparent the actual native pane; its editor and unsaved text survive docking.
      return if side=='center'&&target=='notes'&&!@layout_model.leaves.include?(view)&&!allowed_to_change?
      if side=='center'&&@layout_model.leaves.include?(view);focus_view(view);return;end
      if @layout_model.split(view,target,side);render_layout;call_after{animate_dock_settle(view)}
      else;set_status_text(WorkspaceNative::I18n.mark('Não foi possível encaixar: no máximo quatro ferramentas por janela. Use Nova instância para repetir.',"Não foi possível encaixar: no máximo quatro ferramentas por janela. Use Nova instância para repetir."));end
    end
    def animate_dock_settle(view)
      title=@pane_titles[view]
      return unless UIMotion.enabled?&&native_window_alive?(title)&&@layout_model.leaves.include?(view)
      # Damped elastic visual pulse only: the actual splitter geometry, native
      # controls, focus, and hit targets are already committed and never bounce.
      UIMotion.tween(title,0.30) do |t|
        next unless native_window_alive?(title)
        strength=(1-t)*(0.55+0.45*Math.cos(t*Math::PI*2).abs)
        title.instance_variable_set(:@dock_settle_strength,strength);title.refresh
      end
    end
    def close_view(view)
      if @rendering;@pending_dock_action=[:close,view];return;end
      render_layout if (view!='notes'||allowed_to_change?) && @layout_model.close(view)
    end
    def focus_view(view)
      @layout_model.focus(view); @leaf_windows[view]&.set_focus;refresh_pane_chrome;refresh_module_navigation;update_crumb;save_layout;write_debug
    end
    def leaf(view,parent)
      pane=@panels[view]
      if pane
        pane.reparent(parent)
        pane.show
      else
        pane=Wx::Panel.new(parent);pane.set_background_colour(@bg)
        header=Wx::Panel.new(pane);@pane_headers[view]=header;header.set_background_colour(@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? Wx::Colour.new('#293941') : @surface)
        hs=Wx::BoxSizer.new(Wx::HORIZONTAL)
        title=drag_handle(header,LABELS[view],view:view);@pane_titles[view]=title;title.set_min_size(@compact_layout ? [72,29] : [120,get_client_size.width<760 ? (@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 41 : 38) : (@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 38 : 33)]);title.set_cursor(Wx::Cursor.new(Wx::CURSOR_HAND));bind_drag(title,view,false)
        hs.add(title,1,Wx::ALIGN_CENTER_VERTICAL|Wx::LEFT|Wx::RIGHT,3)
        plus=drag_handle(header,'+');close=drag_handle(header,'×')
        @pane_closers[view]=close
        (@pane_header_buttons||={})[view]=[plus,close]
        [plus,close].each{|b|b.set_min_size(@compact_layout ? [25,25] : [28,28])}
        hs.add(plus,0,Wx::ALL,2);hs.add(close,0,Wx::ALL,2);header.set_sizer(hs)
        plus.evt_left_up{|_|dock_menu(view,plus)}
        close.evt_left_up{|_|close_view(view)}
        title.evt_right_down{|_|dock_menu(view,title)}
        content=build_tool(view,pane)
        ps=Wx::BoxSizer.new(Wx::VERTICAL);ps.add(header,0,Wx::EXPAND|Wx::LEFT|Wx::TOP|Wx::RIGHT,1);ps.add(content,1,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,1);pane.set_sizer(ps)
        pane.evt_child_focus do |e|
          if !@rendering&&!@drag&&@layout_model.leaves.include?(view)&&@layout_model.focused!=view
            @layout_model.focus(view);refresh_pane_chrome;refresh_module_navigation;update_crumb;save_layout;write_debug
          end
          e.skip
        end
        @panels[view]=pane
      end
      @leaf_windows[view]=pane
      pane
    end
    def refresh_pane_chrome
      if native_window_alive?(@dock_reset);@dock_reset.show(@layout_model.leaves.size>1);@topbar.layout;end
      @leaf_windows.each do |view,pane|
        active=@layout_model.focused==view
        border=if @brand==WorkspaceNative::I18n.mark('Orbis',"Orbis");active ? (@accent_base||@accent) : (respond_to?(:orbis_tone) ? orbis_tone('#3c5157') : @line);else;Wx::Colour.new(active ? '#686868' : '#282828');end
        pane.set_background_colour(border);pane.refresh
        header=@pane_headers[view]
        if native_window_alive?(header)
          color=if @brand==WorkspaceNative::I18n.mark('Orbis',"Orbis")
            active ? (@accent_panel||Wx::Colour.new('#273739')) : (respond_to?(:orbis_tone) ? orbis_tone('#293941') : @surface)
          else;Wx::Colour.new(active ? '#181818' : '#111111');end
          header.set_background_colour(color);header.refresh
          Array(header.get_children).each(&:refresh)
        end
        close=@pane_closers[view];close.show(@layout_model.leaves.size>1) if native_window_alive?(close)
        header.layout if native_window_alive?(header)
      end
    end
    def dock_menu(target,anchor)
      m=Wx::Menu.new;map={};next_id=12000
      # Native popup commands use positive menu-local IDs: MSW truncates auto IDs.
      @layout_allowed.each do |key|
        next if key==target
        sub=Wx::Menu.new
        WorkspaceLayout::DIRECTIONS.each do |d|
          id=next_id;next_id+=1;map[id]=[key,d]
          sub.append(id,{'left'=>WorkspaceNative::I18n.mark('À esquerda',"À esquerda"),'right'=>WorkspaceNative::I18n.mark('À direita',"À direita"),'top'=>WorkspaceNative::I18n.mark('Acima',"Acima"),'bottom'=>WorkspaceNative::I18n.mark('Abaixo',"Abaixo"),'center'=>WorkspaceNative::I18n.mark('Abrir aqui',"Abrir aqui")}[d])
        end
        m.append_sub_menu(sub,LABELS[key])
      end
      # Drag remains the primary interaction, but the same detachable
      # workspace can be opened explicitly from the native dock menu.
      if respond_to?(:detach_view)
        m.append_separator
        if respond_to?(:open_tool_instance)
          id=next_id;next_id+=1;map[id]=[target,'duplicate'];m.append(id,WorkspaceNative::I18n.mark('Nova instância em nova janela',"Nova instância em nova janela"))
        end
        id=next_id;next_id+=1;map[id]=[target,'detached'];m.append(id,WorkspaceNative::I18n.mark('Destacar em nova janela',"Destacar em nova janela"))
        if respond_to?(:monitor_work_areas)&&monitor_work_areas.size>1
          monitors=Wx::Menu.new
          monitor_work_areas.each_with_index do |area,i|
            id=next_id;next_id+=1;map[id]=[target,'monitor',area]
            monitors.append(id,WorkspaceNative::I18n.mark("Monitor #{i+1} · #{area[2]} × #{area[3]}","Monitor {0} · {1} × {2}"))
          end
          m.append_sub_menu(monitors,WorkspaceNative::I18n.mark('Destacar em outro monitor',"Destacar em outro monitor"))
        end
      end
      selection=anchor.get_popup_menu_selection_from_user(m)
      if map[selection]
        key,d,area=map[selection]
        if d=='duplicate'
          call_after{guarded{open_tool_instance(key)}}
        elsif d=='detached'||d=='monitor'
          call_after do
            rect=@leaf_windows[key].get_screen_rect
            pt=area ? Wx::Point.new(area[0]+area[2]/2,area[1]+area[3]/3) : Wx::Point.new(rect.x+rect.width/2+48,rect.y+rect.height/3+48)
            detach_view(key,detached_bounds(pt))
          end
        else;call_after{split(key,target,d)};end
      end
    ensure
      m=nil
    end
    def build_tool(view,parent)
      body=Wx::Panel.new(parent);body.set_background_colour(@bg)
      s=Wx::BoxSizer.new(Wx::VERTICAL);s.add(colored_label(body,LABELS[view],large:true),0,Wx::ALL,20);body.set_sizer(s);body
    end
    def native_window_alive?(window)
      window&&!window.being_deleted?
    rescue ArgumentError,TypeError,RuntimeError
      false
    end
    def snapshot_ratios
      @splitters.each do |node,sw|
        next unless sw && native_window_alive?(sw)
        rect=sw.get_client_size
        extent=(node['axis']=='x' ? rect.width : rect.height)-sw.get_sash_size
        node['ratio']=(sw.get_sash_position.to_f/extent).clamp(0.1,0.9) if extent>50
      end
    end
    def render_layout
      restore_resize_layouts
      @rendering=true;@layout_generation=(@layout_generation||0)+1;generation=@layout_generation
      # Native widgets must be unmapped before changing parent. In particular
      # GTK can deliver a queued mapped-widget/tooltip event after an old
      # splitter dies if it is destroyed inside its own native input callback.
      @panels.values.each{|p|p.hide;p.reparent(@parking) unless p.get_parent.equal?(@parking)}
      if @root
        @workspace.get_sizer&.detach(@root)
        unless @panels.value?(@root)
          retired=@root;retired.hide
          (@retired_splitters||=[])<<retired
          call_after do
            next unless @retired_splitters.delete(retired)
            retired.destroy if native_window_alive?(retired)
          end
        end
      end
      @leaf_windows={};@splitters={}
      @root=build_node(@layout_model.tree,@workspace)
      s=Wx::BoxSizer.new(Wx::VERTICAL);s.add(@root,1,Wx::EXPAND);@workspace.set_sizer(s);@workspace.layout;@outer.layout;layout;@workspace.refresh
      call_after do
        next if generation!=@layout_generation||!native_window_alive?(@workspace)
        @splitters.each do |node,sw|
          rect=sw.get_client_size;extent=(node['axis']=='x' ? rect.width : rect.height)-sw.get_sash_size
          sw.set_sash_position((extent*node['ratio']).round) if extent>40
        end
        @rendering=false;refresh_visible_dirty_tools if respond_to?(:refresh_visible_dirty_tools);resume_pending_task_rows if respond_to?(:resume_pending_task_rows);update_splitter_motion_mode;refresh_pane_chrome;refresh_module_navigation;update_crumb;save_layout;write_debug;layout_changed if respond_to?(:layout_changed);responsive_layout_changed if respond_to?(:responsive_layout_changed);@workspace.layout;@workspace.refresh;call_after{write_debug} if @debug_file
        if @pending_dock_action
          action=@pending_dock_action;@pending_dock_action=nil
          call_after do
            next if @session_revoked||!native_window_alive?(@workspace)
            case action[0]
            when :reset then reset_dock_view
            when :navigate then navigate(action[1])
            when :split then split(*action[1..])
            when :close then close_view(action[1])
            end
          end
        end
      end
    end
    def build_node(node,parent)
      return leaf(node['view'],parent) if node.key?('view')
      sw=Wx::SplitterWindow.new(parent,Wx::ID_ANY,style:Wx::SP_LIVE_UPDATE|Wx::SP_3DSASH|Wx::SP_BORDER)
      sw.set_minimum_pane_size(90);sw.set_sash_gravity(0.5)
      first=build_node(node['first'],sw);second=build_node(node['second'],sw)
      node['axis']=='x' ? sw.split_vertically(first,second,0) : sw.split_horizontally(first,second,0)
      @splitters[node]=sw
      sw.evt_splitter_sash_pos_changing(sw){|e|mark_resize_motion(save:true);e.skip}
      sw.evt_splitter_sash_pos_changed(sw){|e| extent=(node['axis']=='x' ? sw.get_client_size.width : sw.get_client_size.height)-sw.get_sash_size;node['ratio']=(e.get_sash_position.to_f/extent).clamp(0.1,0.9) if extent>0&&!@rendering;mark_resize_motion(save:true);e.skip}
      sw
    end
    def drag_target(point)
      root=@workspace.get_screen_rect
      if @layout_model.leaves.length>1
        side=@layout_model.root_edge(point.x-root.x,point.y-root.y,root.width,root.height)
        return [WorkspaceLayout::ROOT_TARGET,side,root] if side
      end
      @leaf_windows.each do |key,p|
        r=p.get_screen_rect
        next unless point.x>=r.x&&point.x<r.x+r.width&&point.y>=r.y&&point.y<r.y+r.height
        d=@layout_model.direction(point.x-r.x,point.y-r.y,r.width,r.height)
        return [key,d,r]
      end
      nil
    end
    def visible_dock_frames
      DockFrame.instances.reject!{|f|!native_window_alive?(f)}
      DockFrame.instances.select{|f|f.is_shown_on_screen&&!f.is_iconized}
    end
    def inside_frame?(frame,point)
      r=frame.get_screen_rect
      point.x>=r.x&&point.x<r.x+r.width&&point.y>=r.y&&point.y<r.y+r.height
    end
    def drag_destination(point,view)
      t=drag_target(point)
      return [:dock,self,t] if t&&t[0]!=view&&(t[1]=='center'||@layout_model.leaves.include?(view)||@layout_model.leaves.length<WorkspaceLayout::MAX)
      return nil if inside_frame?(self,point)
      visible_dock_frames.reverse_each do |frame|
        next if frame.equal?(self)||!inside_frame?(frame,point)
        other=frame.drag_target(point)
        return [:dock,frame,other] if other&&frame.accept_external_view?(self,view,other[1])
        return nil
      end
      return [:detach,self,detached_bounds(point)] if respond_to?(:detach_view)
      nil
    end
    def refresh_active_drag_geometry
      DockFrame.instances.each do |frame|
        info=frame.instance_variable_get(:@drag)
        next unless info&&info[:started]&&native_window_alive?(frame)
        info[:geometry]=frame.capture_dock_geometry;info[:signature]=nil
        frame.update_pointer_drag(Wx.get_mouse_position)
      end
    end
    def capture_dock_geometry
      visible_dock_frames.map do |frame|
        leaves=frame.instance_variable_get(:@leaf_windows).map{|key,pane|[key,pane.get_screen_rect]}
        {frame:frame,bounds:frame.get_screen_rect,workspace:frame.instance_variable_get(:@workspace).get_screen_rect,leaves:leaves}
      end
    end
    def cached_dock_destination(point,view,geometry)
      # Window/pane bounds cannot change while a captured tab is being dragged;
      # use a Ruby snapshot to avoid native window lookups on every motion.
      geometry.sort_by{|g|g[:frame].equal?(self) ? 0 : 1}.each do |g|
        r=g[:bounds]
        next unless point.x>=r.x&&point.x<r.x+r.width&&point.y>=r.y&&point.y<r.y+r.height
        frame=g[:frame]
        root=g[:workspace]
        root_side=g[:leaves].size>1&&root&&frame.layout_model.root_edge(point.x-root.x,point.y-root.y,root.width,root.height)
        if root_side
          key=WorkspaceLayout::ROOT_TARGET;side=root_side;pr=root
        else
          pair=g[:leaves].find{|_,p|point.x>=p.x&&point.x<p.x+p.width&&point.y>=p.y&&point.y<p.y+p.height}
          return nil unless pair
          key,pr=pair;side=frame.layout_model.direction(point.x-pr.x,point.y-pr.y,pr.width,pr.height)
        end
        if frame.equal?(self)
          return nil if key==view||!(side=='center'||@layout_model.leaves.include?(view)||@layout_model.leaves.length<WorkspaceLayout::MAX)
        else
          return nil unless native_window_alive?(frame)&&frame.accept_external_view?(self,view,side)
        end
        return [:dock,frame,[key,side,pr]]
      end
      respond_to?(:detach_view) ? [:detach,self,detached_bounds(point)] : nil
    end
    def detached_bounds(point)
      i=Wx::Display.get_from_point(point)
      i=0 if i<0
      area=Wx::Display.new(i).get_client_area
      w=[960,area.width].min;h=[700,area.height].min
      x=(point.x-w/2).clamp(area.x,area.x+area.width-w)
      y=(point.y-48).clamp(area.y,area.y+area.height-h)
      [x,y,w,h]
    end
    def clear_drag_hints
      owner=@drag_hint_owner;@drag_hint_owner=nil
      owner.hide_hint if owner&&native_window_alive?(owner)&&!owner.equal?(self)
      hide_hint
    end
    def update_pointer_drag(position)
      info=@drag;return unless info
      was_started=info[:started]
      info[:started] ||= (position.x-info[:start].x).abs+(position.y-info[:start].y).abs>8
      return unless info[:started]
      if !was_started&&info[:navigation]&&@last_narrow&&@sidebar_open_narrow
        @sidebar_open_narrow=false;@sidebar_overlay_frame.hide if native_window_alive?(@sidebar_overlay_frame)
      end
      target=cached_dock_destination(position,info[:view],info[:geometry])
      unless target
        clear_drag_hints if @drag_hint_owner
        info[:signature]=nil;return
      end
      type,owner,entry=target
      warn(WorkspaceNative::I18n.mark("TARGET #{type} #{type==:dock ? entry[0,2].inspect : entry.inspect}","TARGET {0} {1}")) if ENV['DOCK_TRACE_VERBOSE']
      signature=if type==:detach;[type,owner.object_id,*entry];else;r=entry[2];[type,owner.object_id,entry[0],entry[1],r.x,r.y,r.width,r.height];end
      if info[:signature]==signature
        owner.keep_preview_above if Wx::PLATFORM=='WXGTK'
        return
      end
      clear_drag_hints if @drag_hint_owner&&@drag_hint_owner!=owner
      info[:signature]=signature;@drag_hint_owner=owner
      type==:detach ? show_preview(entry,WorkspaceNative::I18n.mark("#{LABELS[info[:view]]} · NOVA JANELA","{0} · NOVA JANELA")) : owner.show_hint(entry,drag_view:info[:view])
    end
    def end_pointer_drag(commit,point=nil)
      info=@drag;return unless info
      point||=info[:last_position]||info[:start] if commit
      @drag=nil;@dock_poll_timer&.stop;call_after{apply_responsive_sidebar} if @last_narrow
      source=info[:source];source.release_mouse if native_window_alive?(source)&&source.has_capture?
      clear_drag_hints
      return unless commit
      view=info[:view]
      if info[:started]
        target=cached_dock_destination(point,view,info[:geometry]);return unless target
        type,owner,entry=target
        if type==:detach;detach_view(view,entry)
        elsif owner.equal?(self);snapshot_ratios;split(view,entry[0],entry[1])
        else;transfer_view(view,owner,entry);end
      elsif info[:navigation];navigate(view)
      else;focus_view(view);end
    end
    def bind_drag(source,view,navigation)
      source.evt_left_down do |e|
        warn WorkspaceNative::I18n.mark("DOWN #{view}","DOWN {0}") if ENV["DOCK_TRACE"]
        end_pointer_drag(false) if @drag
        source_rect=source.get_screen_rect;point=Wx.get_mouse_position
        @drag={view:view,start:point,last_position:point,last_motion:Process.clock_gettime(Process::CLOCK_MONOTONIC),source_rect:source_rect,started:false,navigation:navigation,source:source,geometry:capture_dock_geometry}
        source.capture_mouse unless source.has_capture?
        unless @dock_poll_timer
          # Native overlay windows occasionally coalesce or absorb motion
          # events. Poll the real pointer during an active gesture only.
          @dock_poll_timer=Wx::Timer.new(self)
          evt_timer(@dock_poll_timer.get_id) do
            if @drag
              if Wx.get_key_state(Wx::K_ESCAPE)
                end_pointer_drag(false);next
              end
              if Process.clock_gettime(Process::CLOCK_MONOTONIC)-@drag[:last_motion]>0.12
                # Global pointer APIs are only a fallback when native motion
                # events cease, e.g. when an OS overlay takes capture.
                point=Wx.get_mouse_position;@drag[:last_position]=point
                if Wx.get_mouse_state.left_is_down;update_pointer_drag(point)
                else;update_pointer_drag(point);end_pointer_drag(true,point);end
              end
            else;@dock_poll_timer.stop;end
          end
        end
        @dock_poll_timer.start(25)
      end
      source.evt_motion do |e|
        warn WorkspaceNative::I18n.mark("MOTION #{view} #{e.left_is_down}","MOTION {0} {1}") if ENV["DOCK_TRACE"]
        if @drag&&@drag[:source]==source&&e.left_is_down
          point=Wx.get_mouse_position;@drag[:last_position]=point;@drag[:last_motion]=Process.clock_gettime(Process::CLOCK_MONOTONIC);update_pointer_drag(point)
        end
        e.skip
      end
      source.evt_left_up do |e|
        warn WorkspaceNative::I18n.mark("UP #{view}","UP {0}") if ENV["DOCK_TRACE"]
        if @drag&&@drag[:source]==source
          point=Wx.get_mouse_position;update_pointer_drag(point);end_pointer_drag(true,point)
        end
        e.skip
      end
      source.evt_mouse_capture_lost do |_|
        # If the overlay temporarily takes native capture, keep tracking the
        # button state via the timer rather than discarding a held drag.
        warn WorkspaceNative::I18n.mark('Dock native capture lost; timer continues',"Dock native capture lost; timer continues") if @drag&&ENV['DOCK_TRACE']
      end if source.respond_to?(:evt_mouse_capture_lost)
    end
    def preview_rect(node,view,x,y,w,h)
      return node['view']==view ? [x,y,w,h] : nil if node.key?('view')
      sash=5
      if node['axis']=='x'
        cut=(w*node['ratio']).round
        preview_rect(node['first'],view,x,y,cut,h)||preview_rect(node['second'],view,x+cut+sash,y,[w-cut-sash,1].max,h)
      else
        cut=(h*node['ratio']).round
        preview_rect(node['first'],view,x,y,w,cut)||preview_rect(node['second'],view,x,y+cut+sash,w,[h-cut-sash,1].max)
      end
    end
    def show_hint(t,drag_view:@drag&.fetch(:view,nil))
      r=t[2];x=r.x;y=r.y;w=r.width;h=r.height
      case t[1];when 'left';w/=2;when 'right';x+=w/2;w-=w/2;when 'top';h/=2;when 'bottom';y+=h/2;h-=h/2;end
      # Moving an already-docked view collapses its old branch first, so the
      # destination may grow. Preview the resulting tree rather than merely
      # the old target rectangle in that case.
      if t[1]!='center'&&(t[0]==WorkspaceLayout::ROOT_TARGET||@layout_model.leaves.include?(drag_view))
        preview=WorkspaceLayout.new(@layout_model.tree,@layout_model.focused,allowed:WorkspaceLayout::VIEWS)
        if preview.split(drag_view,t[0],t[1])
          root_rect=@workspace.get_screen_rect
          candidate=preview_rect(preview.tree,drag_view,root_rect.x,root_rect.y,root_rect.width,root_rect.height)
          x,y,w,h=candidate if candidate
        end
      end
      return hide_hint if w<4||h<4
      direction={'left'=>WorkspaceNative::I18n.mark('À ESQUERDA',"À ESQUERDA"),'right'=>WorkspaceNative::I18n.mark('À DIREITA',"À DIREITA"),'top'=>'ACIMA','bottom'=>'ABAIXO','center'=>WorkspaceNative::I18n.mark('ABRIR AQUI',"ABRIR AQUI")}[t[1]]
      scope=t[0]==WorkspaceLayout::ROOT_TARGET ? WorkspaceNative::I18n.mark(' · ÁREA INTEIRA'," · ÁREA INTEIRA") : ''
      show_preview([x,y,w,h],"#{I18n.render(LABELS[drag_view])} · #{I18n.render(direction)}#{I18n.render(scope)}")
    end
    def show_preview(rect,label)
      x,y,w,h=rect
      @hint_label=label
      @hint_rect=rect
      warn(WorkspaceNative::I18n.mark("HINT start #{rect.inspect}","HINT start {0}")) if ENV['DOCK_TRACE_VERBOSE']
      # Reuse a native tool overlay across targets. The exact logical target
      # remains @hint_rect; only the visual rectangle is interpolated.
      @hint_fallback&.hide
      unless native_window_alive?(@hint);@hint=nil;@hint_panel=nil;end
      unless @hint
        style=Wx::FRAME_NO_TASKBAR|Wx::FRAME_TOOL_WINDOW|Wx::STAY_ON_TOP|Wx::BORDER_NONE
        style|=Wx::FRAME_FLOAT_ON_PARENT unless Wx::PLATFORM=='WXGTK'
        @hint=Wx::Frame.new(Wx::PLATFORM=='WXGTK' ? nil : self,Wx::ID_ANY,'',style:style)
        @hint.evt_char_hook do |event|
          if event.get_key_code==Wx::K_ESCAPE
            DockFrame.instances.each{|frame|frame.end_pointer_drag(false) if frame.instance_variable_get(:@drag)}
          else;event.skip;end
        end
        @hint_panel=Wx::Panel.new(@hint,Wx::ID_ANY)
        @hint_panel.set_background_colour(Wx::Colour.new('#2266C5'))
        s=Wx::BoxSizer.new(Wx::VERTICAL);s.add(@hint_panel,1,Wx::EXPAND);@hint.set_sizer(s)
        panel=@hint_panel
        panel.evt_paint do
          panel.paint do |dc|
            size=panel.get_client_size;ww=size.width;hh=size.height
            dc.set_background(Wx::Brush.new(Wx::Colour.new(WorkspaceNative::I18n.mark('#2569CE',"#2569CE"))));dc.clear
            dc.set_pen(Wx::Pen.new(Wx::Colour.new(WorkspaceNative::I18n.mark('#8FC7FF',"#8FC7FF")),3));dc.set_brush(Wx::TRANSPARENT_BRUSH);dc.draw_rectangle(2,2,[ww-4,1].max,[hh-4,1].max)
            dc.set_font(Wx::Font.new(12,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_BOLD,false,@font_face));dc.set_text_foreground(Wx::Colour.new(WorkspaceNative::I18n.mark('#FFFFFF',"#FFFFFF")))
            tw,th=dc.get_text_extent(I18n.render(@hint_label).to_s);dc.draw_text(I18n.render(@hint_label).to_s,[(ww-tw)/2,5].max,[(hh-th)/2,5].max)
          end
        end
      end
      hint=@hint;panel=@hint_panel
      visible=hint.is_shown
      animate=UIMotion.enabled?
      from=visible&&@hint_visual_rect ? @hint_visual_rect.dup : [x+8,y+8,[w-16,1].max,[h-16,1].max]
      # Keep MSW opacity where supported; GTK without a compositor uses the
      # same visible geometric transition and never needs a new popup.
      transparent=hint.can_set_transparent
      from_alpha=visible ? (@hint_alpha||180) : 105
      if !visible
        initial=animate ? from : rect
        hint.set_size(*initial);@hint_visual_rect=initial.dup
        @hint_alpha=animate ? 105 : 180;hint.set_transparent(@hint_alpha) if transparent
        hint.show_without_activating
        hint.raise_window if Wx::PLATFORM=='WXGTK'
      end
      UIMotion.cancel(hint)
      draw=->(t){
        next unless native_window_alive?(hint)&&hint.equal?(@hint)&&@hint_rect==rect&&hint.is_shown
        current=from.zip(rect).map{|f,to|(f+(to-f)*t).round};current[2]=[current[2],1].max;current[3]=[current[3],1].max
        @hint_visual_rect=current
        hint.set_size(*current);hint.layout
        @hint_alpha=(from_alpha+(180-from_alpha)*t).round;hint.set_transparent(@hint_alpha) if transparent&&@hint_alpha!=(@hint_last_alpha||-1);@hint_last_alpha=@hint_alpha
        panel.refresh
        write_debug if t>=1.0&&@debug_file
      }
      if animate
        UIMotion.tween(hint,0.12,&draw)
      else
        draw.call(1.0)
      end
      set_status_text(label)
      write_debug if @debug_file
    rescue StandardError=>e
      warn WorkspaceNative::I18n.mark("Dock hint: #{e.class}: #{e.message}","Dock hint: {0}: {1}") if @debug_file
      # A raised child panel is the opaque fallback when the native compositor
      # cannot host a layered window. Mouse capture remains on the drag source.
      begin
        UIMotion.cancel(@hint);@hint&.hide
        @hint_fallback||=Wx::Panel.new(@workspace,Wx::ID_ANY)
        @hint_fallback.set_background_colour(Wx::Colour.new(WorkspaceNative::I18n.mark('#397BCB',"#397BCB")))
        p=@workspace.screen_to_client(Wx::Point.new(x,y))
        @hint_fallback.set_size(p.x,p.y,w,h)
        @hint_fallback.show;@hint_fallback.raise_window;@hint_fallback.refresh
      rescue StandardError=>fallback
        warn WorkspaceNative::I18n.mark("Dock hint fallback: #{fallback.class}: #{fallback.message}","Dock hint fallback: {0}: {1}") if @debug_file
      end
    end
    def keep_preview_above
      return unless @hint&&@hint_rect&&@hint.is_shown
      now=Process.clock_gettime(Process::CLOCK_MONOTONIC);return if @hint_raise_at&&now-@hint_raise_at<0.12
      @hint_raise_at=now;@hint.raise_window;@hint_panel.refresh
    end
    def hide_hint
      UIMotion.cancel(@hint)
      @hint&.hide if native_window_alive?(@hint)
      @hint_fallback&.hide;@hint_rect=nil;@hint_visual_rect=nil;@hint_last_alpha=nil
      @sync_label&.set_label(@last_sync_status||WorkspaceNative::I18n.mark('● Sincronizado',"● Sincronizado"));@topbar&.layout;write_debug if @debug_file
    end
    def destroy_dock_preview
      hint=@hint;@hint=nil;@hint_panel=nil;UIMotion.cancel(hint)
      hint.destroy if native_window_alive?(hint)
    end
    def update_crumb
      @crumb&.set_label("#{active_space_name} / #{I18n.render(LABELS[@layout_model.focused])}")
    end
    def active_space_name; WorkspaceNative::I18n.mark('Pessoal',"Pessoal");end
    def set_status_text(value,*args)
      super(value,*args)
      if @sync_label
        @last_sync_status=value if value.to_s.start_with?('●')||value.to_s.include?(WorkspaceNative::I18n.mark('Sincronizando',"Sincronizando"))
        @sync_label.set_label(I18n.render(value).to_s[0,85])
        @topbar&.layout
      end
    end
    def save_layout
      return if @rendering||!@pref_file
      FileUtils.mkdir_p(File.dirname(@pref_file))
      temp=@pref_file+'.tmp';File.write(temp,JSON.pretty_generate(@layout_model.to_h.merge('sidebar_collapsed'=>@sidebar_collapsed)));File.rename(temp,@pref_file)
    rescue SystemCallError
    end
    def write_debug
      return unless @debug_file
      geo=lambda{|w|r=w.get_screen_rect;[r.x,r.y,r.width,r.height]}
      data=@layout_model.to_h.merge('nav'=>(native_window_alive?(@rail)&&@rail.is_shown ? @rail_nav : @nav).transform_values(&geo),'panels'=>@leaf_windows.transform_values(&geo),'splitters'=>@splitters.values.map(&geo),'workspaceRect'=>geo.call(@workspace))
      if @drag||@hint_rect
        old=JSON.parse(File.read(@debug_file)) rescue {}
        old.merge!(data);if @hint_rect;old['hint']=@hint_rect;old['hintLabel']=@hint_label;old['hintVisual']=@hint_visual_rect;old['hintObject']=@hint&.object_id;else;old.delete('hint');old.delete('hintLabel');old.delete('hintVisual');old.delete('hintObject');end
        File.write(@debug_file+'.tmp',JSON.generate(old));File.rename(@debug_file+'.tmp',@debug_file);return
      end
      if @kanban_debug_cards
        alive=@kanban_debug_cards.reject{|_,w|!native_window_alive?(w)}
        data['cards']=alive.transform_values(&geo);data['columns']=@kanban_debug_targets.reject{|_,w|!native_window_alive?(w)}.transform_values(&geo)
        data['kanbanTitles']=(@kanban_debug_titles||{}).reject{|_,w|!native_window_alive?(w)}.transform_values(&geo)
        data['kanbanSwatches']=(@kanban_debug_swatches||{}).reject{|_,w|!native_window_alive?(w)}.transform_values(&geo)
        data['kanbanActions']=alive.to_h{|id,w|r=geo.call(w);plan=(@kanban_debug_plans||{})[id]||{};[id,{'titleLines'=>plan[:title_lines],'height'=>plan[:height],'edit'=>plan[:edit]&&[r[0]+plan[:edit][0],r[1]+plan[:edit][1],*plan[:edit][2,2]],'move'=>plan[:move]&&[r[0]+plan[:move][0],r[1]+plan[:move][1],*plan[:move][2,2]]}]}
        if native_window_alive?(@kanban_debug_viewport);data['kanbanViewport']=geo.call(@kanban_debug_viewport);o=@kanban_debug_viewport.get_view_start;data['kanbanScroll']=o.respond_to?(:x) ? [o.x,o.y] : o;end
      end
      data['navViewport']=geo.call(@nav_list) if native_window_alive?(@nav_list)
      data['resizeMotionMode']=@resize_motion_mode;data['sidebarVisible']=@sidebar.is_shown;data['railVisible']=@rail&&@rail.is_shown;data['railRect']=geo.call(@rail) if @rail&&@rail.is_shown;if @rail&&@rail.is_shown;data['railControls']=(@rail_controls||{}).filter_map{|key,w|[key,geo.call(w)] if native_window_alive?(w)}.to_h;data['railLogo']=geo.call(@rail_logo) if native_window_alive?(@rail_logo);end;data['sidebarToggle']=geo.call(@sidebar_toggle) if @sidebar_toggle.is_shown
      data['dockReset']=geo.call(@dock_reset) if @dock_reset&&@dock_reset.is_shown
      data['space']=@space if defined?(@space)
      data['revision']=@revision if defined?(@revision)
      data['offline']=!!@offline;data['revoked']=!!@session_revoked;data['canWrite']=!!@write if defined?(@write)
      if @layout_model.leaves.include?('manager');data['managerReady']=!!@debug_report_ready;data['managerDailyCount']=@debug_manager_daily_count;data['managerPeriodDays']=@debug_manager_period_days;end
      if native_window_alive?(@debug_manager_chart)&&@debug_manager_chart.is_shown_on_screen;data['managerChart']=geo.call(@debug_manager_chart);v=@debug_manager_chart.get_virtual_size;data['managerChartVirtual']=v.respond_to?(:width) ? [v.width,v.height] : v;o=@debug_manager_chart.get_view_start;data['managerChartScroll']=o.respond_to?(:x) ? [o.x,o.y] : o;end
      if native_window_alive?(@debug_manager_scroll)&&@debug_manager_scroll.is_shown_on_screen;data['managerViewport']=geo.call(@debug_manager_scroll);end
      if native_window_alive?(@debug_manager_period)&&@debug_manager_period.is_shown_on_screen;data['managerPeriod']=geo.call(@debug_manager_period);data['managerPeriodSelection']=@debug_manager_period.get_selection;end
      data['nativeAppearance']=NativeAppearance.diagnostics if defined?(NativeAppearance)
      data['autoThemeControls']=(@debug_auto_theme_controls||{}).filter_map{|k,w|[k,geo.call(w)] if native_window_alive?(w)&&w.is_shown_on_screen}.to_h if @debug_auto_theme_controls
      data['locale']=I18n.locale;data['autoTheme']=@orbis_auto_theme;data['manualAppearance']=@orbis_manual_appearance
      data['appearance']=@orbis_appearance if @brand==WorkspaceNative::I18n.mark('Orbis',"Orbis")&&@orbis_appearance
      data['spacePicker']=geo.call(@spaces) if defined?(@spaces)&&native_window_alive?(@spaces)
      data['settingsButton']=geo.call(@debug_settings_button) if native_window_alive?(@debug_settings_button)&&@debug_settings_button.is_shown_on_screen
      data['exitButton']=geo.call(@debug_exit_button) if native_window_alive?(@debug_exit_button)&&@debug_exit_button.is_shown_on_screen
      if native_window_alive?(@debug_settings_scroll)&&@debug_settings_scroll.is_shown_on_screen
        sc=@debug_settings_scroll;data['settingsViewport']=geo.call(sc);p=sc.get_view_start
        data['settingsScroll']=(p.respond_to?(:x) ? [p.x,p.y] : p)
        data['settingsScrollBar']={'pos'=>sc.get_scroll_pos(Wx::VERTICAL),'range'=>sc.get_scroll_range(Wx::VERTICAL),'thumb'=>sc.get_scroll_thumb(Wx::VERTICAL)}
      end
      if @hint_rect;data['hint']=@hint_rect;data['hintLabel']=@hint_label;data['hintVisual']=@hint_visual_rect;data['hintObject']=@hint&.object_id;end
      if @markdown_preview&&native_window_alive?(@markdown_preview)&&native_window_alive?(@markdown_button);data['markdown']={'button'=>geo.call(@markdown_button),'visible'=>@markdown_preview.is_shown,'text'=>@markdown_preview.get_value};end
      data['windows']=visible_dock_frames.map{|frame|{'rect'=>geo.call(frame),'views'=>frame.layout_model.leaves,'debug'=>frame.instance_variable_get(:@debug_file)}}
      data['chatThumbnails']=@chat_thumbnail_count if defined?(@chat_thumbnail_count)
      if defined?(@debug_timeline_panel)&&native_window_alive?(@debug_timeline_panel)&&@debug_timeline_panel.is_shown_on_screen
        data['timelinePanel']=geo.call(@debug_timeline_panel);origin=@debug_timeline_panel.get_view_start;data['timelineScroll']=origin.respond_to?(:x) ? [origin.x,origin.y] : origin;data['timelineScale']=@timeline_scale
        data['timelineScaleRect']=geo.call(@debug_timeline_scale) if native_window_alive?(@debug_timeline_scale);data['timelineBars']=@debug_timeline_bars;data['timelineRange']=@debug_timeline_range
      end

      if defined?(@debug_chat_input)&&native_window_alive?(@debug_chat_input)&&@debug_chat_input.is_shown_on_screen
        data['chatRoom']=@channel
        if native_window_alive?(@chat_history_view)&&@chat_history_view.is_shown_on_screen
          data['chatHistory']=geo.call(@chat_history_view);data['chatScroll']=chat_view_position(@chat_history_view)
          data['chatSelector']=geo.call(@debug_chat_selector) if native_window_alive?(@debug_chat_selector)
        end
        data['chatRooms']=(@debug_chat_rooms||{}).reject{|_,w|!native_window_alive?(w)}.transform_values(&geo)
        data['chatFiles']=@chat_files
        data['chatDraft']=@chat_draft
      end

      if defined?(@debug_task_search)&&native_window_alive?(@debug_task_search)&&@debug_task_search.is_shown_on_screen
        data['taskSearch']=geo.call(@debug_task_search);data['taskFilter']=geo.call(@debug_task_filter) if native_window_alive?(@debug_task_filter)
        data['taskRows']=(@debug_task_rows||{}).transform_values{|controls|controls.reject{|_,w|!native_window_alive?(w)}.transform_values(&geo)}
      end

      if defined?(@debug_file_search)&&native_window_alive?(@debug_file_search)&&@debug_file_search.is_shown_on_screen
        data['fileSearch']=geo.call(@debug_file_search);data['fileFolder']=@folder;data['fileTrash']=@trash
        data['fileQuota']=geo.call(@debug_file_quota) if native_window_alive?(@debug_file_quota)&&@debug_file_quota.is_shown_on_screen
        data['fileRows']=(@debug_file_rows||{}).transform_values{|controls|controls.reject{|_,w|!native_window_alive?(w)}.transform_values(&geo)}
        data['fileView']=file_view_mode;data['fileTiles']=@debug_file_tiles||{}
      end

      if defined?(@debug_calendar_canvas)&&native_window_alive?(@debug_calendar_canvas)&&@debug_calendar_canvas.is_shown_on_screen
        data['calendarDateInput']=geo.call(@debug_calendar_date_input) if native_window_alive?(@debug_calendar_date_input);data['calendarDateIcon']=geo.call(@debug_calendar_date_icon) if native_window_alive?(@debug_calendar_date_icon);data['calendarSelectedDate']=@calendar.to_s
        if native_window_alive?(@debug_calendar_modal_cal)&&@debug_calendar_modal_cal.is_shown_on_screen;v=@debug_calendar_modal_cal.get_date;data['calendarModalDate']=Date.new(v.year,v.month,v.day).to_s;data['calendarModalCal']=geo.call(@debug_calendar_modal_cal);data['calendarModalOK']=geo.call(@debug_calendar_modal_ok) if native_window_alive?(@debug_calendar_modal_ok);end
        panel=geo.call(@debug_calendar_canvas);data['calendarPanel']=panel;data['calendarMode']=@calendar_mode
        data['calendarHits']=(@debug_calendar_hits||[]).map{|x,y,w,h,day,type,id|[x+panel[0],y+panel[1],w,h,day,type,id]}
      end

      if defined?(@debug_ai_mode)&&native_window_alive?(@debug_ai_mode)&&@debug_ai_mode.is_shown_on_screen
        data['aiModeRect']=geo.call(@debug_ai_mode);data['aiMode']=@ai_mode
        if native_window_alive?(@debug_ai_page);data['aiViewport']=geo.call(@debug_ai_page);data['aiScroll']=@debug_ai_page.get_view_start;data['aiVirtual']=@debug_ai_page.get_virtual_size;end
        {'aiModel'=>:@debug_ai_model,'aiManual'=>:@debug_ai_manual,'aiPrompt'=>:@debug_ai_prompt}.each{|name,ivar|w=instance_variable_get(ivar);data[name]=geo.call(w) if native_window_alive?(w)&&w.is_shown_on_screen}
        data['aiChecks']=(@debug_ai_checks||{}).reject{|_,w|!native_window_alive?(w)}.transform_values(&geo)
        data['aiJob']=!!@ai_job;data['aiPending']=!!@ai_submit_pending;data['aiDraft']=@ai_draft;data['aiManualDraft']=@ai_manual
      end

      if defined?(@debug_graph_panel)&&native_window_alive?(@debug_graph_panel)&&@debug_graph_panel.is_shown_on_screen
        panel=geo.call(@debug_graph_panel);data['graphPanel']=panel
        data['graphSearch']=geo.call(@debug_graph_search) if native_window_alive?(@debug_graph_search)
        data['graphNodes']=(@debug_graph_nodes||{}).transform_values{|x,y,w,h|[x+panel[0],y+panel[1],w,h]}
        data['graphZoom']=@graph_zoom;data['graphPan']=@graph_pan
      end
      if defined?(@debug_board_canvas)&&native_window_alive?(@debug_board_canvas)&&@debug_board_canvas.is_shown_on_screen
        panel=geo.call(@debug_board_canvas);data['boardPanel']=panel
        data['boardItems']=(@debug_board_items||{}).transform_values{|x,y,w,h|[x+panel[0],y+panel[1],w,h]}
        data['boardZoom']=@board_zoom;data['boardPan']=@board_pan
        data['boardHandles']=(@debug_board_handles||{}).transform_values{|x,y|[x+panel[0],y+panel[1]]};data['boardSelected']=@debug_board_selected
      end

      if ENV['TEST_EMPTY_STATES']=='1'
        labels=[];walk=->(w){next unless native_window_alive?(w)&&w.is_shown_on_screen;labels<<w.get_label.to_s if w.is_a?(Wx::StaticText);w.get_children.each{|ch|walk.call(ch)}}
        @leaf_windows.each_value{|w|walk.call(w)};data['visibleLabels']=labels
      end
      data['imageViewer']=@debug_image_viewer if @debug_image_viewer
      data['imageControls']=@debug_image_controls.transform_values(&geo) if @debug_image_controls
      data['videoPlayer']=@debug_video_player if @debug_video_player
      data['videoControls']=@debug_video_controls.transform_values(&geo) if @debug_video_controls
      data['pdfReader']=@debug_pdf_reader if @debug_pdf_reader
      data['pdfSearch']=@debug_pdf_search if @debug_pdf_search
      data['pdfControls']=@debug_pdf_controls.transform_values(&geo) if @debug_pdf_controls
      data['buttons']=Array(@debug_buttons).filter_map{|label,w|[label,geo.call(w)] if native_window_alive?(w)&&w.is_shown_on_screen}
      if @debug_kanban_config&&native_window_alive?(@debug_kanban_config[:viewport])
        config=@debug_kanban_config
        data['kanbanConfig']=config.reject{|k,_|k==:rows}.transform_values(&geo)
        data['kanbanConfig']['rows']=config[:rows].transform_values{|controls|controls.transform_values{|v|v.is_a?(Numeric)||v.is_a?(String) ? v : native_window_alive?(v) ? geo.call(v) : nil}}
        data['kanbanConfig']['newKindSelection']=config[:newKind].get_selection
        data['kanbanConfig']['errorText']=config[:error].get_label if config[:error]&.is_shown
      end
      if @debug_form_fields
        data['formFields']=@debug_form_fields.transform_values(&geo)
        focus=Wx::Window.find_focus rescue nil;data['formFocus']=@debug_form_fields.find{|_,w|w==focus}&.first
        data['formViewport']=geo.call(@debug_form_viewport) if native_window_alive?(@debug_form_viewport)
        data['formSelections']=@debug_form_fields.filter_map{|k,w|[k,w.get_selection] if native_window_alive?(w)&&w.is_a?(Wx::Choice)}.to_h
      end
      if @sidebar_wordmark&&native_window_alive?(@sidebar_wordmark);data['brandWordmark']=@sidebar_wordmark.get_label;data['brandLogo']=geo.call(@sidebar_brand_bitmap) if native_window_alive?(@sidebar_brand_bitmap);end
      data['formError']=@debug_form_error if @debug_form_error
      if @debug_theme_tiles;data['themeTiles']=@debug_theme_tiles.filter_map{|w|[w.get_name,geo.call(w)] if native_window_alive?(w)&&w.is_shown_on_screen}.to_h;end
      if @debug_settings_categories;data['settingsCategories']=@debug_settings_categories.filter_map{|k,w|[k,geo.call(w)] if native_window_alive?(w)&&w.is_shown_on_screen}.to_h;data['settingsSelected']=@debug_settings_selected;end
      data['chatHistory']=geo.call(@debug_chat_frame) if @debug_chat_frame&&native_window_alive?(@debug_chat_frame)&&@debug_chat_frame.is_shown_on_screen
      data['chatInput']=geo.call(@debug_chat_input) if @debug_chat_input&&native_window_alive?(@debug_chat_input)&&@debug_chat_input.is_shown_on_screen
      if @debug_note_rows
        data['noteListRows']=@debug_note_rows.filter_map{|id,r|[id,{'rect'=>geo.call(r[:panel]),'title'=>r[:title].get_label,'preview'=>r[:preview].get_label}] if native_window_alive?(r[:panel])&&r[:panel].is_shown_on_screen}.to_h
      end
      if @note_draft_controls&&native_window_alive?(@note_draft_controls[:title])
        data['noteEditor']={'titleRect'=>geo.call(@note_draft_controls[:title]),'bodyRect'=>geo.call(@note_draft_controls[:body]),'title'=>@note_draft_controls[:title].get_value,'body'=>@note_draft_controls[:body].get_value,'dirty'=>@notes_dirty,'autosave'=>note_autosave_enabled?}
        ctl=@note_draft_controls;data['noteEditor']['autosaveRect']=geo.call(ctl[:autosave_toggle]) if native_window_alive?(ctl[:autosave_toggle]);data['noteEditor']['saveVisible']=native_window_alive?(ctl[:save_button])&&ctl[:save_button].is_shown_on_screen;data['noteEditor']['saveRect']=geo.call(ctl[:save_button]) if data['noteEditor']['saveVisible']
      end
      File.write(@debug_file+'.tmp',JSON.generate(data));File.rename(@debug_file+'.tmp',@debug_file)
    rescue StandardError=>e
      warn "debug: #{e.message}"
    end
  end
end
