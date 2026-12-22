# frozen_string_literal: true
require 'wx/core'
require 'wx/aui'
require_relative 'layout'
require 'json'
require 'fileutils'
module WorkspaceNative
  ICONS={'home'=>'⌂','notes'=>'▤','tasks'=>'☑','kanban'=>'▥','calendar'=>'▦','timeline'=>'≋','chat'=>'◫','files'=>'▱','graph'=>'◎','boards'=>'▧','team'=>'◎','manager'=>'▥','ai'=>'◇'}.freeze
  LABELS={'home'=>'Visão geral','notes'=>'Notas','tasks'=>'Tarefas','kanban'=>'Kanban','calendar'=>'Calendário','timeline'=>'Cronograma','chat'=>'Chat','files'=>'Arquivos','graph'=>'Rede de notas','boards'=>'Referências','team'=>'Equipes','manager'=>'Gestão','ai'=>'IA opcional'}.freeze
  class DockFrame < Wx::Frame
    attr_reader :layout_model,:panels
    def initialize(brand:'Mirandesk',pref_file:nil,allowed:WorkspaceLayout::VIEWS,debug_file:nil)
      super(nil,Wx::ID_ANY,brand+' • Ruby desktop',size:[1440,900])
      @brand=brand; @pref_file=pref_file;@debug_file=debug_file
      @bg=Wx::Colour.new(brand=='Mirandesk' ? '#000000' : '#1b2227')
      @surface=Wx::Colour.new(brand=='Mirandesk' ? '#101010' : '#202930')
      @sidebar_bg=Wx::Colour.new(brand=='Mirandesk' ? '#060606' : '#202930')
      @line=Wx::Colour.new(brand=='Mirandesk' ? '#383838' : '#46565e')
      @fg=Wx::Colour.new(brand=='Mirandesk' ? '#eeeeee' : '#e6f3f2');@accent=Wx::Colour.new(brand=='Mirandesk' ? '#FFFFFF' : '#83d4c0')
      @font_face='JetBrains Mono';set_font(Wx::Font.new(10,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face))
      @panels={};@leaf_windows={};@splitters={};@nav={};@drag=nil;@hint=nil;@rendering=false
      saved=JSON.parse(File.read(pref_file)) rescue {}
      @layout_model=WorkspaceLayout.new(saved['tree'],saved['focus'],allowed:allowed)
      @outer=Wx::Panel.new(self);@outer.set_background_colour(@bg)
      @sidebar=Wx::Panel.new(@outer);@sidebar.set_background_colour(@sidebar_bg);@sidebar.set_min_size([236,100])
      @main=Wx::Panel.new(@outer);@main.set_background_colour(@bg)
      @topbar=Wx::Panel.new(@main);@topbar.set_background_colour(@bg);@topbar.set_min_size([-1,58])
      top=Wx::BoxSizer.new(Wx::HORIZONTAL);@crumb=colored_label(@topbar,'Pessoal / Visão geral');top.add(@crumb,1,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,10);@sync_label=colored_label(@topbar,'● Conectando');top.add(@sync_label,0,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,10);@topbar.set_sizer(top)
      @workspace=Wx::Panel.new(@main);@workspace.set_background_colour(@bg)
      main_sizer=Wx::BoxSizer.new(Wx::VERTICAL);main_sizer.add(@topbar,0,Wx::EXPAND);main_sizer.add(@workspace,1,Wx::EXPAND|Wx::ALL,3);@main.set_sizer(main_sizer)
      @parking=Wx::Panel.new(@outer);@parking.hide
      s=Wx::BoxSizer.new(Wx::HORIZONTAL);s.add(@sidebar,0,Wx::EXPAND);s.add(@main,1,Wx::EXPAND);@outer.set_sizer(s)
      v=Wx::BoxSizer.new(Wx::VERTICAL);v.add(@outer,1,Wx::EXPAND);set_sizer(v)
      create_status_bar(1);get_status_bar.set_background_colour(@surface);get_status_bar.set_foreground_colour(@fg);set_status_text('Arraste as ferramentas para as bordas • até quatro painéis')
      build_sidebar(allowed);build_menu(allowed)
      evt_close do |e|
        if can_close?
          save_layout
          e.skip
        else
          e.veto
        end
      end
      render_layout
      evt_size do |e|
        e.skip;call_after{write_debug} if @debug_file
      end
    end
    def colored_label(parent,text,large:false)
      t=Wx::StaticText.new(parent,Wx::ID_ANY,text)
      t.set_foreground_colour(@fg)
      f=Wx::Font.new(large ? 14 : 10,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face)
      t.set_font(f);t
    end
    def drag_handle(parent,text)
      obj=Wx::Panel.new(parent);obj.set_background_colour(parent==@sidebar ? @sidebar_bg : @surface)
      obj.set_cursor(Wx::Cursor.new(Wx::CURSOR_HAND))
      obj.evt_paint do
        obj.paint do |dc|
          active=(parent==@sidebar && @nav[@layout_model.focused]==obj)
          base=active ? @fg : (parent==@sidebar ? @sidebar_bg : @surface)
          dc.set_background(Wx::Brush.new(base));dc.clear
          dc.set_text_foreground(active ? @bg : @fg);dc.set_font(Wx::Font.new(9,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face))
          if parent==@sidebar
            label=text.sub(/\s+⠿\z/,'')
            dc.draw_text(label,11,10);dc.draw_text('⠿',[obj.get_client_size.width-22,10].max,10)
          else
            dc.draw_text(text,8,8)
          end
        end
      end
      obj
    end
    def build_sidebar(allowed)
      s=Wx::BoxSizer.new(Wx::VERTICAL);brand_row=Wx::BoxSizer.new(Wx::HORIZONTAL)
      logo_path=ENV['WORKSPACE_LOGO'];if logo_path&&File.file?(logo_path)
        begin
          im=Wx::Image.new(logo_path);bm=Wx::Bitmap.new(im.scale(40,40));brand_row.add(Wx::StaticBitmap.new(@sidebar,Wx::ID_ANY,bm),0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,8)
        rescue StandardError
        end
      end
      words=Wx::BoxSizer.new(Wx::VERTICAL);words.add(colored_label(@sidebar,@brand,large:true),0,Wx::ALL,1);subtitle=colored_label(@sidebar,@brand=='Mirandesk' ? 'ERIKE MIRANDA / STUDIO' : 'WORKSPACE / LOCAL');subtitle.set_font(Wx::Font.new(6,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face));words.add(subtitle,0,Wx::ALL,1);brand_row.add(words,1,Wx::EXPAND)
      s.add(brand_row,0,Wx::EXPAND|Wx::ALL,16)
      s.add(colored_label(@sidebar,'ESPAÇOS DE TRABALHO'),0,Wx::LEFT|Wx::TOP,12)
      add_sidebar_controls(s)
      s.add(colored_label(@sidebar,'ORGANIZAÇÃO'),0,Wx::ALL,12)
      allowed.each do |view|
        label=drag_handle(@sidebar,"#{ICONS[view]}   #{LABELS[view]}  ⠿")
        label.set_min_size([215,42]);label.set_cursor(Wx::Cursor.new(Wx::CURSOR_HAND))
        @nav[view]=label;s.add(label,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,12)
        bind_drag(label,view,true)
      end
      s.add_stretch_spacer
      sidebar_footer(s)
      @sidebar.set_sizer(s)
    end
    def add_sidebar_controls(_s);end
    def sidebar_footer(s);help=colored_label(@sidebar,'Arraste para dividir a tela');s.add(help,0,Wx::ALL,12);end
    def next_id; @menu_id ||= 12000; @menu_id+=1; end
    def build_menu(allowed)
      bar=Wx::MenuBar.new;view_menu=Wx::Menu.new
      allowed.each do |name|
        id=next_id
        view_menu.append(id,LABELS[name]);evt_menu(id){navigate(name)}
      end
      view_menu.append_separator; id=next_id;view_menu.append(id,"Voltar para um painel\tCtrl+0");evt_menu(id){if allowed_to_change?;@layout_model.reset;render_layout;end}
      bar.append(view_menu,'Painéis');set_menu_bar(bar)
    end
    def can_close?;allowed_to_change?;end
    def allowed_to_change?;true;end
    def navigate(view)
      return unless allowed_to_change?
      old=@layout_model.tree.to_json
      if @layout_model.select(view)
        old==@layout_model.tree.to_json ? focus_view(view) : render_layout
      end
    end
    def split(view,target,side)
      # Reparent the actual native pane; its editor and unsaved text survive docking.
      if @layout_model.split(view,target,side);render_layout
      else;set_status_text('Não foi possível encaixar: no máximo quatro ferramentas diferentes.');end
    end
    def close_view(view)
      render_layout if allowed_to_change? && @layout_model.close(view)
    end
    def focus_view(view)
      @layout_model.focus(view); @leaf_windows[view]&.set_focus;@nav.values.each(&:refresh);update_crumb;save_layout;write_debug
    end
    def leaf(view,parent)
      pane=@panels[view]
      if pane
        pane.reparent(parent)
        pane.show
      else
        pane=Wx::Panel.new(parent);pane.set_background_colour(@bg)
        header=Wx::Panel.new(pane);header.set_background_colour(@surface)
        hs=Wx::BoxSizer.new(Wx::HORIZONTAL)
        title=drag_handle(header,"⠿  #{LABELS[view]}");title.set_min_size([100,34]);title.set_cursor(Wx::Cursor.new(Wx::CURSOR_HAND));bind_drag(title,view,false)
        hs.add(title,1,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,3)
        plus=drag_handle(header,'+');close=drag_handle(header,'×')
        [plus,close].each{|b|b.set_min_size([29,29])}
        hs.add(plus,0,Wx::ALL,2);hs.add(close,0,Wx::ALL,2);header.set_sizer(hs)
        plus.evt_left_up{|_|dock_menu(view,plus)}
        close.evt_left_up{|_|close_view(view)}
        title.evt_right_down{|_|dock_menu(view,title)}
        content=build_tool(view,pane)
        ps=Wx::BoxSizer.new(Wx::VERTICAL);ps.add(header,0,Wx::EXPAND);ps.add(content,1,Wx::EXPAND);pane.set_sizer(ps)
        pane.evt_set_focus{|e|@layout_model.focus(view);e.skip}
        @panels[view]=pane
      end
      @leaf_windows[view]=pane
      pane
    end
    def dock_menu(target,anchor)
      m=Wx::Menu.new
      LABELS.each do |key,label|
        next if key==target
        sub=Wx::Menu.new
        WorkspaceLayout::DIRECTIONS.each do |d|
          id=next_id
          sub.append(id,{'left'=>'À esquerda','right'=>'À direita','top'=>'Acima','bottom'=>'Abaixo'}[d])
          evt_menu(id){split(key,target,d)}
        end
        m.append_sub_menu(sub,label)
      end
      anchor.popup_menu(m)
    ensure
      m&.destroy
    end
    def build_tool(view,parent)
      body=Wx::Panel.new(parent);body.set_background_colour(@bg)
      s=Wx::BoxSizer.new(Wx::VERTICAL);s.add(colored_label(body,LABELS[view],large:true),0,Wx::ALL,20);body.set_sizer(s);body
    end
    def snapshot_ratios
      @splitters.each do |node,sw|
        next unless sw && !sw.being_deleted?
        rect=sw.get_client_size
        extent=node['axis']=='x' ? rect.width : rect.height
        node['ratio']=(sw.get_sash_position.to_f/extent).clamp(0.1,0.9) if extent>50
      end
    end
    def render_layout
      @rendering=true
      @panels.values.each{|p| p.reparent(@parking);p.hide}
      if @root
        @workspace.get_sizer&.detach(@root)
        @root.destroy unless @panels.value?(@root)
      end
      @leaf_windows={};@splitters={}
      @root=build_node(@layout_model.tree,@workspace)
      s=Wx::BoxSizer.new(Wx::VERTICAL);s.add(@root,1,Wx::EXPAND);@workspace.set_sizer(s);@workspace.layout;@outer.layout;layout;@workspace.refresh;@workspace.update
      call_after do
        @splitters.each do |node,sw|
          rect=sw.get_client_size;extent=node['axis']=='x' ? rect.width : rect.height
          sw.set_sash_position((extent*node['ratio']).round) if extent>40
        end
        @rendering=false;@nav.values.each(&:refresh);update_crumb;save_layout;write_debug;layout_changed if respond_to?(:layout_changed);@workspace.layout;@workspace.refresh;@workspace.update;call_after{write_debug} if @debug_file
      end
    end
    def build_node(node,parent)
      return leaf(node['view'],parent) if node.key?('view')
      sw=Wx::SplitterWindow.new(parent,Wx::ID_ANY,style:Wx::SP_LIVE_UPDATE|Wx::SP_3DSASH|Wx::SP_BORDER)
      sw.set_minimum_pane_size(90);sw.set_sash_gravity(0.5)
      first=build_node(node['first'],sw);second=build_node(node['second'],sw)
      node['axis']=='x' ? sw.split_vertically(first,second,0) : sw.split_horizontally(first,second,0)
      @splitters[node]=sw
      sw.evt_splitter_sash_pos_changed(sw){|e| extent=node['axis']=='x' ? sw.get_client_size.width : sw.get_client_size.height;node['ratio']=(e.get_sash_position.to_f/extent).clamp(0.1,0.9) if extent>0&&!@rendering;save_layout;write_debug;e.skip}
      sw
    end
    def drag_target(point)
      @leaf_windows.each do |key,p|
        r=p.get_screen_rect
        next unless point.x>=r.x&&point.x<r.x+r.width&&point.y>=r.y&&point.y<r.y+r.height
        d=@layout_model.direction(point.x-r.x,point.y-r.y,r.width,r.height)
        return [key,d,r]
      end
      nil
    end
    def bind_drag(source,view,navigation)
      source.evt_left_down do |e|
        warn "DOWN #{view}" if ENV["DOCK_TRACE"]
        @drag={view:view,start:Wx.get_mouse_position,started:false,navigation:navigation,source:source}
        source.capture_mouse unless source.has_capture?
      end
      source.evt_motion do |e|
        warn "MOTION #{view} #{e.left_is_down}" if ENV["DOCK_TRACE"]
        if @drag && @drag[:source]==source && e.left_is_down
          p=Wx.get_mouse_position
          @drag[:started] ||= (p.x-@drag[:start].x).abs+(p.y-@drag[:start].y).abs>8
          if @drag[:started]
            target=drag_target(p)
            if target&&target[0]!=view&&(@layout_model.leaves.include?(view)||@layout_model.leaves.length<WorkspaceLayout::MAX)
              show_hint(target)
            else;hide_hint;end
          end
        end
        e.skip
      end
      source.evt_left_up do |e|
        warn "UP #{view} #{@drag.inspect}" if ENV["DOCK_TRACE"]
        info=@drag;@drag=nil;source.release_mouse if source.has_capture?;hide_hint
        if info&&info[:source]==source
          if info[:started]
            t=drag_target(Wx.get_mouse_position)
            if t; snapshot_ratios;split(view,t[0],t[1]);end
          elsif navigation;navigate(view)
          else;focus_view(view)
          end
        end
        e.skip
      end
      source.evt_mouse_capture_lost{|_|@drag=nil;hide_hint} if source.respond_to?(:evt_mouse_capture_lost)
    end
    def show_hint(t)
      r=t[2];x=r.x;y=r.y;w=r.width;h=r.height
      case t[1];when 'left';w/=2;when 'right';x+=w/2;w-=w/2;when 'top';h/=2;when 'bottom';y+=h/2;h-=h/2;end
      @hint ||= begin
        panel=Wx::PopupWindow.new(self,Wx::BORDER_SIMPLE);panel.set_background_colour(Wx::Colour.new('#357AD9'));panel
      end
      @hint.set_size([x,y,w,h]);@hint.set_transparent(115) if @hint.can_set_transparent
      @hint.show;set_status_text("Encaixar #{LABELS[@drag[:view]]} em #{LABELS[t[0]]} · #{t[1]}")
    rescue StandardError
      set_status_text("Encaixar #{LABELS[t[0]]} · #{t[1]}")
    end
    def hide_hint;@hint&.hide;end
    def update_crumb
      @crumb&.set_label("#{active_space_name} / #{LABELS[@layout_model.focused]}")
    end
    def active_space_name; 'Pessoal';end
    def set_status_text(value,*args)
      super(value,*args)
      @sync_label&.set_label(value.start_with?('●') ? value : (value.include?('Sincronizando') ? 'Sincronizando…' : (@sync_label.get_label.empty? ? '● Conectado' : @sync_label.get_label)))
    end
    def save_layout
      return if @rendering||!@pref_file
      FileUtils.mkdir_p(File.dirname(@pref_file))
      temp=@pref_file+'.tmp';File.write(temp,JSON.pretty_generate(@layout_model.to_h));File.rename(temp,@pref_file)
    rescue SystemCallError
    end
    def write_debug
      return unless @debug_file
      geo=lambda{|w|r=w.get_screen_rect;[r.x,r.y,r.width,r.height]}
      data=@layout_model.to_h.merge('nav'=>@nav.transform_values(&geo),'panels'=>@leaf_windows.transform_values(&geo),'splitters'=>@splitters.values.map(&geo))
      if @kanban_debug_cards;data['cards']=@kanban_debug_cards.reject{|_,w|w.being_deleted?}.transform_values(&geo);data['columns']=@kanban_debug_targets.reject{|_,w|w.being_deleted?}.transform_values(&geo);end
      File.write(@debug_file,JSON.generate(data))
    rescue StandardError=>e
      warn "debug: #{e.message}"
    end
  end
end
