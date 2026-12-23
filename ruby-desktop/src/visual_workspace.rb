# frozen_string_literal: true
require_relative 'native_i18n'
# Native wxWidgets layout and drawing. No HTML engine, browser or WebView.
require 'wx/rtc'
module WorkspaceNative
  class FlatButton < Wx::Panel
    def initialize(parent,label,fg,bg,line,font,primary:false,primary_bg:nil,primary_ink:nil,subtle:false,enabled:true,handler:nil)
      super(parent,Wx::ID_ANY,style:Wx::BORDER_NONE|Wx::TAB_TRAVERSAL|Wx::FULL_REPAINT_ON_RESIZE)
      @label=label;@fg=fg;@bg=bg;@line=line;@font=font;@active=enabled;@primary=primary;@primary_bg=primary_bg||fg;@primary_ink=primary_ink||bg;@subtle=subtle;@handler=handler;@hover=false;@hover_mix=0.0;@hover_timer=nil
      set_background_colour(bg);set_can_focus(true);set_background_style(Wx::BG_STYLE_PAINT);set_cursor(Wx::Cursor.new(enabled ? Wx::CURSOR_HAND : Wx::CURSOR_ARROW))
      set_min_size([[I18n.render(label).length*8+32,38].max,40])
      set_name(label);set_tool_tip(label)
      evt_paint do
        paint_buffered do |dc|
          dc.set_background(Wx::Brush.new(@bg));dc.clear
          fill=@primary&&@active ? @primary_bg : (@active ? UIMotion.blend(@bg,@line,@hover_mix) : @bg)
          dc.set_brush(Wx::Brush.new(fill));dc.set_pen(Wx::Pen.new(@active ? (@primary ? @primary_bg : @line) : Wx::Colour.new('#333333')))
          w,h=get_client_size.width,get_client_size.height
          if @tab_style
            dc.set_pen(Wx::Pen.new(@tab_style==:selected ? @primary_bg : @line,@tab_style==:selected ? 2 : 1));dc.draw_line(0,h-1,w,h-1)
          elsif @subtle&&!@primary
            dc.set_pen(Wx::TRANSPARENT_PEN);dc.draw_rounded_rectangle(0,0,w-1,h-1,@corner_radius||3) if @hover&&@active
          else
            dc.draw_rounded_rectangle(0,0,w-1,h-1,@corner_radius||3)
          end
          if has_focus?&&@active
            dc.set_pen(Wx::Pen.new(@primary ? @primary_ink : @fg,1,Wx::PENSTYLE_DOT));dc.set_brush(Wx::TRANSPARENT_BRUSH);dc.draw_rounded_rectangle(2,2,[w-5,1].max,[h-5,1].max,3)
          end
          dc.set_font(@primary && @strong_primary ? @strong_primary : @font);dc.set_text_foreground(@primary&&@active ? @primary_ink : (@active ? @fg : Wx::Colour.new('#777777')))
          if @settings_icon
            ink=@primary&&@active ? @primary_ink : (@active ? @fg : Wx::Colour.new('#777777'))
            @settings_icon.call(dc,12,(h-17)/2,17,ink);label=I18n.render(@label).dup
            label=label[0...-1] while label.size>1&&dc.get_text_extent(label+'…')[0]>w-40
            label+='…' if label!=I18n.render(@label);_,th=dc.get_text_extent(label);dc.draw_text(label,36,[(h-th)/2,2].max)
          elsif @label=='↻'
            cx=w/2;cy=h/2;r=6
            dc.set_pen(Wx::Pen.new(@active ? @fg : Wx::Colour.new('#777777'),1))
            pts=(0..12).map{|i|angle=(40+i*25)*Math::PI/180;[cx+(r*Math.cos(angle)).round,cy+(r*Math.sin(angle)).round]}
            pts.each_cons(2){|a,b|dc.draw_line(*a,*b)};x,y=pts.last
            dc.draw_line(x,y,x-4,y);dc.draw_line(x,y,x,y-4)
          elsif @label=='▦'
            cx=w/2;cy=h/2;dc.set_pen(Wx::Pen.new(@active ? @fg : Wx::Colour.new('#777777'),1));dc.set_brush(Wx::TRANSPARENT_BRUSH)
            dc.draw_rectangle(cx-7,cy-6,14,13);dc.draw_line(cx-7,cy-2,cx+7,cy-2);dc.draw_line(cx-4,cy-8,cx-4,cy-4);dc.draw_line(cx+4,cy-8,cx+4,cy-4)
          else
            label=I18n.render(@label).dup;if dc.get_text_extent(label)[0]>w-8;label=label[0...-1] while label.size>1&&dc.get_text_extent(label+'…')[0]>w-8;label+='…';end;tw,th=dc.get_text_extent(label);dc.draw_text(label,[(w-tw)/2,4].max,[(h-th)/2,2].max)
          end
        end
      end
      set_hover=->(active){@hover=active;target=active ? 1.0 : 0.0;from=@hover_mix;@hover_timer&.stop;@hover_timer=UIMotion.tween(self,0.11){|t|@hover_mix=from+(target-from)*t;refresh}}
      evt_set_focus{|e|refresh;e.skip};evt_kill_focus{|e|refresh;e.skip}
      evt_enter_window{|e|set_hover.call(true);e.skip};evt_leave_window{|e|set_hover.call(false);e.skip}
      evt_left_up{|_|warn(WorkspaceNative::I18n.mark("BUTTON hit #{@label} active=#{@active}","BUTTON hit {0} active={1}")) if ENV['DOCK_TRACE'];call_after{warn(WorkspaceNative::I18n.mark("BUTTON run #{@label}","BUTTON run {0}")) if ENV['DOCK_TRACE'];@handler.call if @active} if @active}
      evt_key_down{|e|if [Wx::K_SPACE,Wx::K_RETURN].include?(e.get_key_code)&&@active;call_after{@handler.call if @active};else;e.skip;end}
    end
    def enable(value=true);@active=value;refresh;true;end
    def set_foreground_colour(c);@fg=c;refresh;true;end
    def enabled?;@active;end
    def set_settings_icon(drawer)
      @settings_icon=drawer;set_font(@font);refresh;true
    end
    def set_label(value);@label=value;refresh;true;end
    def set_primary(value);@primary=!!value;refresh;true;end
    def get_label;@label;end
  end
  # Combobox renderer matching the old app: native popup menu, native
  # keyboard navigation and focus, but no platform-specific bevel/gradient.
  class FlatChoice < Wx::Panel
    def initialize(parent,choices,fg,bg,line,font)
      super(parent,Wx::ID_ANY,style:Wx::BORDER_NONE|Wx::TAB_TRAVERSAL|Wx::FULL_REPAINT_ON_RESIZE)
      @choices=Array(choices);@selection=@choices.empty? ? -1 : 0
      @fg=fg;@bg=bg;@line=line;@font=font;@enabled=true;@hover=false
      set_background_colour(bg);set_name(WorkspaceNative::I18n.mark('Seleção',"Seleção"));set_can_focus(true)
      set_cursor(Wx::Cursor.new(Wx::CURSOR_HAND));set_min_size([[@choices.map{|v|I18n.render(v).length}.max.to_i*7+32,85].max,38])
      evt_paint do
        paint do |dc|
          w,h=get_client_size.width,get_client_size.height
          dc.set_background(Wx::Brush.new(@bg));dc.clear
          dc.set_pen(Wx::Pen.new(has_focus? ? @fg : @line))
          dc.set_brush(Wx::Brush.new(@bg));dc.draw_rounded_rectangle(0,0,w-1,h-1,@corner_radius||3)
          dc.set_font(@font);dc.set_text_foreground(@enabled ? @fg : @line)
          label=I18n.render(@choices[@selection]).to_s
          label=label[0...-1] while label.length>1&&dc.get_text_extent(label)[0]>w-34
          label+='…' if label!=I18n.render(@choices[@selection]).to_s
          _,th=dc.get_text_extent(label);dc.draw_text(label,11,(h-th)/2)
          dc.set_pen(Wx::Pen.new(@enabled ? @fg : @line,1));dc.draw_line(w-16,h/2-2,w-12,h/2+2);dc.draw_line(w-12,h/2+2,w-8,h/2-2)
        end
      end
      evt_left_up{|_|set_focus;open_choices if @enabled}
      evt_set_focus{|e|refresh;e.skip};evt_kill_focus{|e|refresh;e.skip}
      evt_key_down do |e|
        if @enabled&&[Wx::K_RETURN,Wx::K_SPACE].include?(e.get_key_code);open_choices
        elsif @enabled&&[Wx::K_UP,Wx::K_DOWN].include?(e.get_key_code)
          pick((@selection+(e.get_key_code==Wx::K_DOWN ? 1 : -1)).clamp(0,@choices.length-1)) unless @choices.empty?
        elsif @enabled&&[Wx::K_HOME,Wx::K_END].include?(e.get_key_code)
          pick(e.get_key_code==Wx::K_HOME ? 0 : @choices.length-1) unless @choices.empty?
        else;e.skip;end
      end
    end
    def open_choices
      return if @choices.empty?
      menu=Wx::Menu.new
      map={}
      @choices.each_with_index do |label,i|
        id=14000+i;map[id]=i;menu.append_radio_item(id,label);menu.check(id,true) if i==@selection
      end
      result=get_popup_menu_selection_from_user(menu,0,get_client_size.height)
      pick(map[result]) if map.key?(result)
    ensure
      menu=nil # wxRuby owns the menu; Destroy() is for menu items only.
    end
    def pick(idx)
      return if idx.nil?||idx==@selection
      set_selection(idx);call_after{@handler&.call(nil)}
    end
    def evt_choice(_id,&handler);@handler=handler;end
    def get_selection;@selection;end
    def set_selection(i);@selection=i.to_i;refresh;end
    def append(label);@choices<<label;refresh;@choices.size-1;end
    def clear;@choices.clear;@selection=-1;refresh;end
    def enable(value=true);@enabled=value;super(value);refresh;true;end
    def set_background_colour(c);@bg=c;super(c);refresh;true;end
    def set_foreground_colour(c);@fg=c;super(c);refresh;true;end
    def set_font(f);@font=f;super(f);refresh;true;end
  end
  # CSS uses letter-spacing on title/section/eyebrow text. Native StaticText
  # has no tracking setting, so draw those purely typographic labels at
  # the web reference's fractional point sizes and tracking.
  class TrackedLabel < Wx::Panel
    def initialize(parent,text,font,color,tracking:,height:)
      super(parent,Wx::ID_ANY,style:Wx::BORDER_NONE)
      @text=text;@font=font;@color=color;@tracking=tracking
      set_name(@text);set_background_colour(parent.get_background_colour);set_min_size([-1,height])
      evt_paint do
        paint do |dc|
          dc.set_background(Wx::Brush.new(get_parent.get_background_colour));dc.clear
          dc.set_font(@font);dc.set_text_foreground(@color)
          _,th=dc.get_text_extent(@text);y=[(get_client_size.height-th)/2,0].max
          x=0.0;available=get_client_size.width
          I18n.render(@text).each_char do |ch|
            width=dc.get_text_extent(ch)[0];break if x+width>available
            dc.draw_text(ch,x.round,y);x+=width+@tracking
          end
        end
      end
    end
  end
  module VisualWorkspace
    SECTIONS={
      'home'=>[WorkspaceNative::I18n.mark('ESPAÇO DE TRABALHO',"ESPAÇO DE TRABALHO"),WorkspaceNative::I18n.mark('Seu espaço de trabalho.',"Seu espaço de trabalho."),WorkspaceNative::I18n.mark('Organize ideias, projetos e referências num único plano.',"Organize ideias, projetos e referências num único plano.")],
      'tasks'=>[WorkspaceNative::I18n.mark('ORGANIZAÇÃO / LISTAS',"ORGANIZAÇÃO / LISTAS"),WorkspaceNative::I18n.mark('Tarefas.',"Tarefas."),WorkspaceNative::I18n.mark('Prazos, prioridades, projetos e próximos passos.',"Prazos, prioridades, projetos e próximos passos.")],
      'notes'=>[WorkspaceNative::I18n.mark('ESCREVER / MARKDOWN',"ESCREVER / MARKDOWN"),WorkspaceNative::I18n.mark('Notas.',"Notas."),WorkspaceNative::I18n.mark('Ideias, conhecimento e referências conectadas.',"Ideias, conhecimento e referências conectadas.")],
      'kanban'=>[WorkspaceNative::I18n.mark('ORGANIZAÇÃO / QUADRO',"ORGANIZAÇÃO / QUADRO"),WorkspaceNative::I18n.mark('Kanban.',"Kanban."),WorkspaceNative::I18n.mark('Arraste cartões entre as etapas ou altere o status.',"Arraste cartões entre as etapas ou altere o status.")],
      'calendar'=>[WorkspaceNative::I18n.mark('TEMPO / AGENDA',"TEMPO / AGENDA"),WorkspaceNative::I18n.mark('Calendário.',"Calendário."),WorkspaceNative::I18n.mark('Organize eventos e os prazos das suas tarefas.',"Organize eventos e os prazos das suas tarefas.")],
      'timeline'=>[WorkspaceNative::I18n.mark('TEMPO / LINHA DO TEMPO',"TEMPO / LINHA DO TEMPO"),WorkspaceNative::I18n.mark('Cronograma.',"Cronograma."),WorkspaceNative::I18n.mark('Acompanhe etapas e duração de cada tarefa.',"Acompanhe etapas e duração de cada tarefa.")],
      'chat'=>[WorkspaceNative::I18n.mark('COMUNICAÇÃO / CAIXA DE ENTRADA',"COMUNICAÇÃO / CAIXA DE ENTRADA"),WorkspaceNative::I18n.mark('Chat.',"Chat."),WorkspaceNative::I18n.mark('Seu fluxo privado entre dispositivos: texto, áudios e arquivos originais.',"Seu fluxo privado entre dispositivos: texto, áudios e arquivos originais.")],
      'files'=>[WorkspaceNative::I18n.mark('ACERVO / GERENCIADOR',"ACERVO / GERENCIADOR"),WorkspaceNative::I18n.mark('Arquivos.',"Arquivos."),WorkspaceNative::I18n.mark('Originais privados, espaço alocado e controle sobre o que fica.',"Originais privados, espaço alocado e controle sobre o que fica.")],
      'graph'=>[WorkspaceNative::I18n.mark('CONHECIMENTO / GRAFO',"CONHECIMENTO / GRAFO"),WorkspaceNative::I18n.mark('Rede de notas.',"Rede de notas."),WorkspaceNative::I18n.mark('Veja as conexões entre as suas ideias. Clique em um nó para abrir.',"Veja as conexões entre as suas ideias. Clique em um nó para abrir.")],
      'boards'=>[WorkspaceNative::I18n.mark('CRIAÇÃO / CANVAS',"CRIAÇÃO / CANVAS"),WorkspaceNative::I18n.mark('Referências.',"Referências."),WorkspaceNative::I18n.mark('Crie quadros livres. Arraste ou cole imagens, adicione notas e organize sua composição.',"Crie quadros livres. Arraste ou cole imagens, adicione notas e organize sua composição.")],
      'ai'=>[WorkspaceNative::I18n.mark('IA / CONTROLE PRIVADO',"IA / CONTROLE PRIVADO"),WorkspaceNative::I18n.mark('Assistente.',"Assistente."),WorkspaceNative::I18n.mark('Um chat opcional para trabalhar com o contexto que você escolher.',"Um chat opcional para trabalhar com o contexto que você escolher.")],
      'team'=>[WorkspaceNative::I18n.mark('EQUIPE / COLABORAÇÃO',"EQUIPE / COLABORAÇÃO"),WorkspaceNative::I18n.mark('Equipes.',"Equipes."),WorkspaceNative::I18n.mark('Pessoas, convites e permissões.',"Pessoas, convites e permissões.")],
      'manager'=>[WorkspaceNative::I18n.mark('ADMINISTRAÇÃO / ESTATÍSTICAS',"ADMINISTRAÇÃO / ESTATÍSTICAS"),WorkspaceNative::I18n.mark('Gestão.',"Gestão."),WorkspaceNative::I18n.mark('Acompanhe o andamento das tarefas, sem monitoramento de pessoas.',"Acompanhe o andamento das tarefas, sem monitoramento de pessoas.")]
    }.freeze
    def button(parent,label,opts={},enabled:true,&handler)
      enabled=opts[:enabled] if opts.key?(:enabled)
      # Native button semantics retained where dialogs expect Wx button events.
      compact=@layout_model&&@layout_model.leaves.size>1&&@modal_depth.to_i==0&&parent!=@sidebar&&parent!=@topbar
      dense=compact&&@compact_layout
      font=compact ? Wx::Font.new(dense ? 8 : 9,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face) : get_font
      if opts[:points];points=opts[:points]*(@api.orbis? ? (@orbis_font_size||10)/10.0 : 1.0);font=Wx::Font.new(points.round,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face);font.set_fractional_point_size(points) if font.respond_to?(:set_fractional_point_size);end
      b=FlatButton.new(parent,label,@fg,parent.get_background_colour,@line,font,primary:opts.key?(:primary) ? opts[:primary] : label.start_with?('+ ','＋ ',WorkspaceNative::I18n.mark('Salvar',"Salvar"),WorkspaceNative::I18n.mark('Enviar',"Enviar")),primary_bg:@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? (@accent_base||@accent) : @fg,primary_ink:@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? (@accent_ink||@bg) : @bg,subtle:opts[:subtle]||false,enabled:enabled,handler:-> {guarded(&handler)})
      b.set_min_size(dense ? [[I18n.render(label).length*5+16,25].max,25] : [[I18n.render(label).length*7+24,32].max,32]) if compact
      if @api.orbis?&&label.start_with?('+ ','＋ ',I18n.mark('Salvar'),I18n.mark('Enviar'));strong=font.dup;strong.set_weight(Wx::FONTWEIGHT_BOLD);b.instance_variable_set(:@strong_primary,strong);end
      b.instance_variable_set(:@tab_style,opts[:tab_style]) if opts.key?(:tab_style);b.instance_variable_set(:@corner_radius,opts[:radius]||(@api.orbis? ? 7 : 3))
      if @debug_file
        @debug_buttons||=[]
        @debug_buttons<<[label,b]
        @debug_buttons.select!{|_,w|native_window_alive?(w)} if @debug_buttons.length>250
      end
      b
    end
    def choice_control(parent,_id,choices:)
      control=FlatChoice.new(parent,choices,@fg,@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? orbis_tone('#232d34') : Wx::Colour.new('#0a0a0a'),@line,get_font)
      control.instance_variable_set(:@corner_radius,@api.orbis? ? 7 : 3);control
    end
    def small_label(p,text,color=nil,points:9)
      l=colored_label(p,text);scaled=points+(@api.orbis? ? (@orbis_font_size||10)-10 : 0);l.set_font(Wx::Font.new([scaled,6].max,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face));l.instance_variable_set(:@base_points,points);l.instance_variable_set(:@label_tone,color ? :explicit : :muted);l.set_foreground_colour(color||(@brand==WorkspaceNative::I18n.mark('Mirandesk',"Mirandesk") ? Wx::Colour.new('#999999') : orbis_tone('#b6c4c9')));l
    end
    def sidebar_footer(s)
      if @api.orbis?
        info=@session['profile']||{};profile_panel=bordered_card(@sidebar,@surface);pr=Wx::BoxSizer.new(Wx::HORIZONTAL);profile_panel.set_sizer(pr)
        avatar=Wx::Panel.new(profile_panel);avatar.set_min_size([38,38]);avatar.set_background_colour(@surface);name=info['name'].to_s
        @sidebar_profile_avatar=avatar
        avatar.evt_paint do
          avatar.paint do |dc|
            dc.set_background(Wx::Brush.new(@surface));dc.clear
            current=@session['profile']||{};photo=avatar_photo_bitmap(current,34)
            if photo;dc.draw_bitmap(photo,2,2,true);next;end
            dc.set_pen(Wx::Pen.new(@accent));dc.set_brush(Wx::TRANSPARENT_BRUSH);dc.draw_circle(19,19,17);dc.set_font(get_font);dc.set_text_foreground(@accent);current=@session['profile']||{};n=current['name'].to_s;initials=n.split.first(2).map{|word|word[0]}.join.upcase;initials='?' if initials.empty?;symbol=WorkspaceNative::OrbisFeatures::AVATARS.fetch(current['avatar'],'') rescue '';initials=symbol unless symbol.empty?||current['avatar']=='initials';w,h=dc.get_text_extent(initials);dc.draw_text(initials,19-w/2,19-h/2)
          end
        end
        pr.add(avatar,0,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,6);stack=Wx::BoxSizer.new(Wx::VERTICAL);l=colored_label(profile_panel,name.empty? ? WorkspaceNative::I18n.mark('Meu perfil',"Meu perfil") : name);role=small_label(profile_panel,@is_owner ? WorkspaceNative::I18n.mark('Proprietário',"Proprietário") : WorkspaceNative::I18n.mark('Membro',"Membro"),points:8);@sidebar_profile_name=l;@sidebar_profile_role=role;stack.add(l,0,Wx::BOTTOM,3);stack.add(role,0);pr.add(stack,1,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,7);edit=small_label(profile_panel,'✎',@accent,points:10);pr.add(edit,0,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,7);[profile_panel,avatar,l,role,edit].each{|w|w.evt_left_up{|_|profile}};@sidebar_profile_item=s.add(profile_panel,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,20);@sidebar_profile_spacer=s.add_spacer(8)
      end
      card=Wx::Panel.new(@sidebar);card.set_background_colour(@sidebar_bg);cs=Wx::BoxSizer.new(Wx::VERTICAL);card.set_sizer(cs)
      @sidebar_storage_card=card
      card.evt_paint do
        card.paint do |dc|
          w,h=card.get_client_size.width,card.get_client_size.height
          dc.set_background(Wx::Brush.new(@sidebar_bg));dc.clear;dc.set_pen(Wx::Pen.new(@line));dc.set_brush(Wx::TRANSPARENT_BRUSH);dc.draw_rounded_rectangle(0,0,w-1,h-1,3)
          storage=@state['storage']||@session['storage']||{};total=storage['quotaBytes'].to_f;used=storage['usedBytes'].to_f
          dc.set_pen(Wx::Pen.new(@line,2));dc.draw_line(10,40,w-10,40) if total>0
          dc.set_pen(Wx::Pen.new(@fg,2));fill=total>0 ? ((w-20)*(used/total).clamp(0,1)).round : 0;dc.draw_line(10,40,10+fill,40) if fill>0
        end
      end
      cs.add(small_label(card,WorkspaceNative::I18n.mark('Armazenamento',"Armazenamento"),@fg,points:9),0,Wx::LEFT|Wx::TOP,11)
      @sidebar_storage_spacer=cs.add_spacer(24)
      @sidebar_storage_label=small_label(card,'',points:8);cs.add(@sidebar_storage_label,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,10)
      if @api.orbis?;@sidebar_disk_label=small_label(card,'',points:8);cs.add(@sidebar_disk_label,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,10);end
      refresh_sidebar_summary
      @sidebar_storage_item=s.add(card,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,20)
      check=button(@sidebar,WorkspaceNative::I18n.mark('↻ Checar atualizações',"↻ Checar atualizações"),{primary:false,points:8}){check_desktop_update(true)};check.set_min_size([-1,30]);check.set_tool_tip(WorkspaceNative::I18n.mark('Checar atualizações disponíveis',"Checar atualizações disponíveis"));@sidebar_update_button=check;@sidebar_update_item=s.add(check,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,20)
      actions=Wx::BoxSizer.new(Wx::HORIZONTAL)
      config=small_label(@sidebar,WorkspaceNative::I18n.mark('Configurações ⚙',"Configurações ⚙"),points:8);@debug_settings_button=config if @debug_file;config.set_cursor(Wx::Cursor.new(Wx::CURSOR_HAND));config.evt_left_up{|_|settings};actions.add(config,1,Wx::ALIGN_CENTER_VERTICAL)
      exit_label=small_label(@sidebar,WorkspaceNative::I18n.mark('Sair ↗',"Sair ↗"),points:8);@debug_exit_button=exit_label if @debug_file;exit_label.set_cursor(Wx::Cursor.new(Wx::CURSOR_HAND));exit_label.evt_left_up{|_|@api.orbis? ? close : sign_out};actions.add(exit_label,0,Wx::ALIGN_CENTER_VERTICAL)
      @sidebar_footer_item=s.add(actions,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,20)
    end
    def refresh_sidebar_summary
      storage=@state['storage']||@session['storage']||{}
      signature=[storage,@session['profile'],@is_owner,@orbis_appearance].to_json
      return if @sidebar_summary_signature==signature
      @sidebar_summary_signature=signature
      if native_window_alive?(@sidebar_storage_label)
        label=storage['quotaBytes'].nil? ? WorkspaceNative::I18n.mark("#{fmt_bytes(storage['usedBytes'])} em uso","{0} em uso") : WorkspaceNative::I18n.mark("#{fmt_bytes(storage['freeBytes'])} livres / #{fmt_bytes(storage['quotaBytes'])}","{0} livres / {1}")
        @sidebar_storage_label.set_label(@api.orbis? ? label.tr('.',',') : label);@sidebar_storage_label.wrap(@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 184 : 168)
      end
      if native_window_alive?(@sidebar_disk_label)
        disk=storage['physicalFreeBytes'];@sidebar_disk_label.set_label(disk.is_a?(Numeric) ? WorkspaceNative::I18n.mark("#{fmt_bytes(disk).tr('.',',')} livres no disco","{0} livres no disco") : '');@sidebar_disk_label.show(disk.is_a?(Numeric)&&!@compact_layout)
      end
      if native_window_alive?(@sidebar_profile_name)
        profile=@session['profile']||{};name=profile['name'].to_s.empty? ? I18n.mark('Meu perfil') : profile['name'].to_s;@sidebar_profile_name.set_tool_tip(name);label=name.to_s.dup
        if @compact_layout;label=label[0...-1] while label.size>2&&@sidebar_profile_name.get_text_extent(label+'…').width>85;label+='…' if label!=name.to_s;end
        @sidebar_profile_name.set_label(label)
        @sidebar_profile_role.set_label(@is_owner ? WorkspaceNative::I18n.mark('Proprietário',"Proprietário") : WorkspaceNative::I18n.mark('Membro',"Membro"))
        @sidebar_profile_avatar.refresh if native_window_alive?(@sidebar_profile_avatar)
      end
      if native_window_alive?(@sidebar_storage_card);@sidebar_storage_card.layout;@sidebar_storage_card.refresh;end
      @sidebar.layout if native_window_alive?(@sidebar)
    end
    def layout_changed
      count=@layout_model.leaves.size
      if @last_visual_count&&((count==1)!=(@last_visual_count==1))&&!@notes_dirty&&!@voice
        refresh_tools
      end
      @last_visual_count=count
    end
    def responsive_layout_changed
      return if @reflow_queued||resize_in_progress?
      @reflow_queued=true
      call_after do
        @reflow_queued=false
        next if @rendering||@drag||@voice||@canvas_drag||resize_in_progress?
        @responsive_buckets||={}
        @layout_model.leaves.each do |view|
          @task_reflow&.call if view=='tasks'
          bucket=tool_render_signature(view)
          if view=='notes'&&@note_resize_reflow&.call
            @responsive_buckets[view]=bucket;next
          end
          next if @responsive_buckets[view]==bucket||(view=='notes'&&preserve_note_editor?)
          @tool_refreshers&.fetch(view,nil)&.call if %w[home notes tasks calendar kanban files chat graph boards timeline ai manager team].include?(view)
        end
      end
    end
    def wrap_sizer
      Wx::WrapSizer.new(Wx::HORIZONTAL,0)
    end
    def toolbar(p,s,labels)
      target=(@heading_actions||{}).delete(p.object_id)
      team_heading=target&&@heading_team_actions==p.object_id
      if team_heading
        group=Wx::BoxSizer.new(Wx::VERTICAL)
        usable=[(tool_width('team')*0.56).round,300].max
        line=Wx::BoxSizer.new(Wx::HORIZONTAL);used=0
        labels.each do |label,enabled,callback,appearance|
          width=[I18n.render(label).length*8+38,42].max
          if used>0&&used+width+7>usable
            group.add(line,0,Wx::EXPAND|Wx::BOTTOM,6);line=Wx::BoxSizer.new(Wx::HORIZONTAL);used=0
          end
          btn=button(p,label,appearance||{},enabled:enabled,&callback);btn.set_min_size([width,44])
          line.add(btn,0,Wx::RIGHT,7);used+=width+7
        end
        group.add(line,0,Wx::EXPAND);target.add(group,0,Wx::ALIGN_BOTTOM|Wx::RIGHT,0)
      else
        bar=target ? Wx::BoxSizer.new(Wx::HORIZONTAL) : wrap_sizer
        labels.each do |label,enabled,callback,appearance|
          b=button(p,label,appearance||{},enabled:enabled,&callback);b.set_min_size([[label.size*8+38,40].max,42]) if target
          bar.add(b,0,target ? Wx::RIGHT : Wx::RIGHT|Wx::BOTTOM,6)
        end
        if target;target.add(bar,0,Wx::ALIGN_BOTTOM|Wx::RIGHT,0)
        else
          if @layout_model.leaves.size>1
            s.add(bar,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::TOP,@compact_layout ? 8 : (@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 17 : 16));s.add_spacer(4)
          else;s.add(bar,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::TOP,12);end
        end
      end
    end
    def tracked_label(p,value,css_px,tracking:,height:,color:@fg)
      scale=@api.orbis? ? (@orbis_font_size||10)/10.0 : 1.0
      weight=@api.orbis?&&height>=30 ? (Wx.const_defined?(:FONTWEIGHT_SEMIBOLD) ? Wx::FONTWEIGHT_SEMIBOLD : Wx::FONTWEIGHT_BOLD) : Wx::FONTWEIGHT_NORMAL
      f=Wx::Font.new((css_px*0.75*scale).round,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,weight,false,@font_face)
      f.set_fractional_point_size(css_px*0.75*scale) if f.respond_to?(:set_fractional_point_size)
      TrackedLabel.new(p,value,f,color,tracking:tracking*css_px*scale,height:(height*scale).round)
    end
    def tool_render_signature(view)
      width=tool_width(view)
      single=@layout_model.leaves.size==1
      # Only a real structural breakpoint requires rebuilding native controls.
      thresholds=case view
      when 'kanban','graph','calendar','timeline' then single ? [760,850] : []
      when 'notes' then @api.orbis? ? ([660]+(single ? [760,850] : [])) : (single ? [760,850] : [])
      when 'tasks' then single ? [760,850] : []
      else [400,500,650,760,850,1100]
      end
      [single,!!@compact_layout,*thresholds.map{|n|width<n}]
    end
    def build_tool(view,parent)
      mount_tool(view,parent) do |p,s|
        (@responsive_buckets||={})[view]=tool_render_signature(view)
        if @space.empty?
          s.add(colored_label(p,WorkspaceNative::I18n.mark('Selecione ou crie um espaço.',"Selecione ou crie um espaço.")),0,Wx::ALL,12);next
        end
        # In docked panes the window title is already visible; preserve work area.
        if @layout_model.leaves.size==1
          eyebrow,title,subtitle=SECTIONS.fetch(view)
          eyebrow=WorkspaceNative::I18n.mark('VISÃO GERAL / ',"VISÃO GERAL / ")+active_space_name.upcase if view=='home'
          subtitle=WorkspaceNative::I18n.mark('Arraste cartões entre as etapas ou altere a coluna.',"Arraste cartões entre as etapas ou altere a coluna.") if view=='kanban'&&@api.orbis?
          subtitle=WorkspaceNative::I18n.mark('Converse com os membros deste espaço: texto, áudios e arquivos originais.',"Converse com os membros deste espaço: texto, áudios e arquivos originais.") if view=='chat'&&@api.orbis?
          if view=='team'&&@api.orbis?;eyebrow=WorkspaceNative::I18n.mark('ORGANIZAÇÃO / ',"ORGANIZAÇÃO / ")+active_space_name.upcase;subtitle=WorkspaceNative::I18n.mark('Colabore em um espaço partilhado pela rede privada. Cada pessoa tem seu perfil e permissões.',"Colabore em um espaço partilhado pela rede privada. Cada pessoa tem seu perfil e permissões.");end
          narrow=tool_width(view)<760
          heading=Wx::BoxSizer.new(narrow ? Wx::VERTICAL : Wx::HORIZONTAL)
          text_stack=Wx::BoxSizer.new(Wx::VERTICAL)
          text_stack.add(tracked_label(p,eyebrow,10,tracking:0.09,height:14,color:(@brand==WorkspaceNative::I18n.mark('Mirandesk',"Mirandesk") ? Wx::Colour.new('#777777') : orbis_tone(WorkspaceNative::I18n.mark('#a9bbc1',"#a9bbc1")))),0,Wx::EXPAND|Wx::BOTTOM,3)
          h=tracked_label(p,title,narrow ? 28 : 42,tracking:-0.055,height:narrow ? 34 : 48);text_stack.add(h,0,Wx::EXPAND|Wx::BOTTOM,10)
          sub=small_label(p,subtitle,points:narrow ? 9 : 10);sub.wrap([tool_width(view)-30,180].max) if narrow;sub.wrap([(tool_width(view)*0.40).round,200].max) if view=='team';sub.wrap([[(tool_width(view)*0.60).round,200].max,600].min) if view=='boards';text_stack.add(sub,0,Wx::EXPAND)
          heading.add(text_stack,1,Wx::EXPAND)
          (@heading_actions||={})[p.object_id]=heading if tool_width(view)>=850&&%w[home notes tasks kanban calendar timeline chat files graph boards team].include?(view)
          @heading_team_actions=p.object_id if view=='team'
          s.add(heading,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::TOP,narrow ? 18 : (@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 30 : 26));s.add_spacer(narrow ? 2 : (%w[kanban ai].include?(view) ? 27 : 31))
        end
        public_send(view,p,s)
        @heading_actions&.delete(p.object_id)
      end
    end
    def scroll_rows(p,s)
      sc=Wx::ScrolledWindow.new(p,Wx::ID_ANY,style:Wx::VSCROLL|Wx::BORDER_NONE);sc.set_background_colour(@bg);sc.set_scroll_rate(0,12)
      v=Wx::BoxSizer.new(Wx::VERTICAL);sc.set_sizer(v);margin=@layout_model.leaves.size==1 ? (@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? (@compact_layout ? 14 : 30) : 26) : (@compact_layout ? 8 : 16);s.add(sc,1,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,margin);[sc,v]
    end
    def separator(p,s)
      line=Wx::Panel.new(p);line.set_background_colour(@line);line.set_min_size([-1,1]);s.add(line,0,Wx::EXPAND)
    end
    def show_context(p,commands)
      return if commands.empty?
      menu=Wx::Menu.new;map={}
      commands.each_with_index{|(title,fn),i|id=16000+i;map[id]=fn;menu.append(id,title)}
      id=p.get_popup_menu_selection_from_user(menu)
      guarded(&map[id]) if map[id]
    ensure
      menu=nil
    end
    def task_commands(r)
      return {WorkspaceNative::I18n.mark('Abrir',"Abrir")=>-> {task_readonly(r)}} unless @write
      {WorkspaceNative::I18n.mark('Editar',"Editar")=>-> {edit_task(r)},(r['status']=='done' ? WorkspaceNative::I18n.mark('Reabrir',"Reabrir") : WorkspaceNative::I18n.mark('Concluir',"Concluir"))=>-> {r['status']=='done' ? mutate('task',r.merge('status'=>'todo')) : action('task_complete',{'id'=>r['id']})},WorkspaceNative::I18n.mark('Prioridade alta',"Prioridade alta")=>-> {mutate('task',r.merge('priority'=>'high'))},WorkspaceNative::I18n.mark('Criar subtarefa',"Criar subtarefa")=>-> {edit_task({'id'=>uid,'title'=>'','status'=>'todo','priority'=>'normal','recurrence'=>'none','parentId'=>r['id']})},WorkspaceNative::I18n.mark('Duplicar',"Duplicar")=>-> {mutate('task',r.merge('id'=>uid,'title'=>r['title']+WorkspaceNative::I18n.mark(' (cópia)'," (cópia)"),'status'=>'todo'))},WorkspaceNative::I18n.mark('Mover à lixeira',"Mover à lixeira")=>-> {mutate('task',{'id'=>r['id']},'delete') if confirm(WorkspaceNative::I18n.mark('Mover tarefa à lixeira?',"Mover tarefa à lixeira?"))}}
    end
    def task_readonly(r)
      content=[r['description'].to_s.empty? ? WorkspaceNative::I18n.mark('Sem descrição',"Sem descrição") : r['description'],WorkspaceFrame::TASK_STATUS[r['status']],r['dueDate'].to_s.empty? ? WorkspaceNative::I18n.mark('Sem prazo',"Sem prazo") : format_pt_date(r['dueDate'])+' '+r['dueTime'].to_s].compact.join("\n\n")
      Wx.message_box(content,r['title'].to_s,Wx::OK|Wx::ICON_INFORMATION,self)
    end
    def task_tag(parent,value)
      t=Wx::Panel.new(parent);t.set_background_colour(@bg);t.set_min_size([[I18n.render(value).to_s.length*6+14,36].max,22])
      t.evt_paint do
        t.paint do |dc|
          w,h=t.get_client_size.width,t.get_client_size.height
          dc.set_background(Wx::Brush.new(@bg));dc.clear;dc.set_pen(Wx::Pen.new(@line));dc.set_brush(Wx::TRANSPARENT_BRUSH);dc.draw_rounded_rectangle(0,0,w-1,h-1,@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 8 : 3)
          f=Wx::Font.new(8,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face);f.set_fractional_point_size(7.5) if f.respond_to?(:set_fractional_point_size);f.set_strikethrough(true) if value==WorkspaceNative::I18n.mark('Concluído',"Concluído")&&f.respond_to?(:set_strikethrough);dc.set_font(f);dc.set_text_foreground(value==WorkspaceNative::I18n.mark('Concluído',"Concluído") ? (@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? orbis_tone(WorkspaceNative::I18n.mark('#92a3aa',"#92a3aa")) : Wx::Colour.new('#777777')) : @fg)
          display=I18n.render(value).to_s;tw,th=dc.get_text_extent(display);dc.draw_text(display,(w-tw)/2,(h-th)/2)
        end
      end
      t
    end
    def tool_width(view=nil)
      if view&&@leaf_windows&&@leaf_windows[view]
        w=@leaf_windows[view].get_client_size.width
        return w if w>80
      end
      r=@workspace.get_screen_rect
      root=preview_rect(@layout_model.tree,view||@layout_model.focused,r.x,r.y,r.width,r.height)
      return root[2] if root&&root[2]>80
      [get_client_size.width-236,300].max
    end
    def task_row(parent,v,r,compact:false,separator_first:true)
      separator(parent,v) if separator_first
      row=Wx::Panel.new(parent);row.set_background_colour(parent.get_background_colour)
      width=parent.get_client_size.width; width=tool_width if width<80
      dense=@api.orbis?&&@compact_layout&&@layout_model.leaves.size>1
      row_break=dense ? 330 : 500
      narrow=width<row_break
      outer=Wx::BoxSizer.new(Wx::VERTICAL);row.set_sizer(outer)
      hs=Wx::BoxSizer.new(Wx::HORIZONTAL);outer.add(hs,0,Wx::EXPAND)
      check=Wx::Panel.new(row,Wx::ID_ANY);check.set_min_size([22,25]);check.set_name(r['status']=='done' ? WorkspaceNative::I18n.mark('Reabrir tarefa',"Reabrir tarefa") : WorkspaceNative::I18n.mark('Concluir tarefa',"Concluir tarefa"));check.set_cursor(Wx::Cursor.new(Wx::CURSOR_HAND));check.set_can_focus(true);check.enable(@write)
      @debug_task_rows[r['id']]={'check'=>check} if @debug_file&&@debug_task_parent.equal?(parent)
      check.evt_paint do
        check.paint do |dc|
          dc.set_background(Wx::Brush.new(row.get_background_colour));dc.clear;dc.set_pen(Wx::Pen.new(Wx::Colour.new('#777777')));dc.set_brush(r['status']=='done' ? Wx::Brush.new(@api.orbis? ? @accent : @fg) : (@api.orbis? ? Wx::TRANSPARENT_BRUSH : Wx::Brush.new(Wx::Colour.new('#383838'))));dc.draw_rounded_rectangle(4,6,13,13,2)
          if r['status']=='done';dc.set_pen(Wx::Pen.new(@bg,2));dc.draw_line(6,12,9,15);dc.draw_line(9,15,15,8);end
        end
      end
      toggle=-> {if @write;r['status']=='done' ? mutate('task',r.merge('status'=>'todo')) : action('task_complete',{'id'=>r['id']});end}
      check.evt_left_up{|_|toggle.call};check.evt_key_down{|e|if [Wx::K_RETURN,Wx::K_SPACE].include?(e.get_key_code);toggle.call;else;e.skip;end}
      hs.add(check,0,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,8)
      center=Wx::BoxSizer.new(Wx::VERTICAL);title=colored_label(row,r['title'].to_s);f=title.get_font;f.set_fractional_point_size(@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? (dense ? 8.25 : 11.25)*(@orbis_font_size||10)/10.0 : 10.5) if f.respond_to?(:set_fractional_point_size);f.set_weight(Wx::FONTWEIGHT_BOLD) if @api.orbis?;title.set_font(f);title.set_foreground_colour(@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? orbis_tone(WorkspaceNative::I18n.mark('#92a3aa',"#92a3aa")) : Wx::Colour.new('#777777')) if r['status']=='done';center.add(title,0,Wx::EXPAND|Wx::BOTTOM,4)
      note=item('notes',r['noteId']);parent_task=item('tasks',r['parentId'])
      meta=[r['project'],parent_task ? WorkspaceNative::I18n.mark("Subtarefa de #{parent_task['title']}","Subtarefa de {0}") : nil,(!r['startDate'].to_s.empty?&&!r['startTime'].to_s.empty?) ? WorkspaceNative::I18n.mark("Início #{format_pt_date(r['startDate'])} #{r['startTime']}","Início {0} {1}") : nil,r['dueDate'].to_s.empty? ? nil : WorkspaceNative::I18n.mark("Prazo #{format_pt_date(r['dueDate'])} #{r['dueTime']}","Prazo {0} {1}"),(!r['recurrence'].to_s.empty?&&r['recurrence']!='none') ? WorkspaceNative::I18n.mark('Recorrente',"Recorrente") : nil,note ? "Nota: #{note['title']}" : nil].compact.reject(&:empty?).join(' · ')
      meta=WorkspaceNative::I18n.mark('Sem prazo',"Sem prazo") if meta.empty?
      # The original web task row wraps the growing text column, not the
      # entire pane. Reserve the real action/badge width before wrapping so
      # long metadata does not intrude into buttons in a split pane.
      reserved=narrow ? 65 : (dense ? 190+(note ? 45 : 0) : (42+(get_client_size.width>=760 ? 135 : 0)+72+(note ? 66 : 0)))
      text_width=[width-reserved,100].max
      # Keep metadata and title in explicit text rows; Gtk native Wrap
      # can change the label without updating its previous best height.
      # The note reference is its own visual line in compact panes.
      if @layout_model.leaves.size>1&&note
        meta=meta.sub(WorkspaceNative::I18n.mark(" · Nota: #{note['title']}"," · Nota: {0}"),WorkspaceNative::I18n.mark("\n· Nota: #{note['title']}","\n· Nota: {0}"))
      end
      meta_label=small_label(row,meta,points:8);meta_label.wrap(text_width);title.wrap(text_width)
      [title,meta_label].each do |label|
        label.invalidate_best_size if label.respond_to?(:invalidate_best_size)
        best=label.get_best_size;line_height=label.get_char_height rescue 14
        height=[best.height,(label.get_label.count("\n")+1)*[line_height+2,13].max].max
        label.set_min_size([-1,height])
      end
      center.add(meta_label,0,Wx::EXPAND)
      if @api.orbis?
        # On the original compact layout a short creator + unassigned
        # label fits one row when no note action consumes its width.
        inline_people=@layout_model.leaves.size>1&&width>=525&&!note&&!r['createdBy'].to_s.empty?&&r['assigneeId'].to_s.empty?&&r['createdByName'].to_s.size<=16
        people=inline_people ? Wx::BoxSizer.new(Wx::HORIZONTAL) : wrap_sizer
        if inline_people
          person=(@orbis_members||[]).find{|m|m['id']==r['createdBy']}||{}
          person=person.merge('name'=>r['createdByName'].to_s.empty? ? person.fetch('name',WorkspaceNative::I18n.mark('Membro',"Membro")) : r['createdByName'],'avatar'=>r['createdByAvatar']||person['avatar'])
          people.add(native_avatar(row,person,25),0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,5)
          summary=small_label(row,WorkspaceNative::I18n.mark("Criado por #{person['name']}   Sem responsável","Criado por {0}   Sem responsável"),points:8);people.add(summary,0,Wx::ALIGN_CENTER_VERTICAL)
        else
        [['createdBy','createdByName','createdByAvatar',WorkspaceNative::I18n.mark('Criado por ',"Criado por "),WorkspaceNative::I18n.mark('Criador não registrado',"Criador não registrado")],['assigneeId','assigneeName','assigneeAvatar',WorkspaceNative::I18n.mark('Responsável: ',"Responsável: "),WorkspaceNative::I18n.mark('Sem responsável',"Sem responsável")]].each do |id_key,name_key,avatar_key,prefix,fallback|
          if !r[id_key].to_s.empty?
            person=(@orbis_members||[]).find{|m|m['id']==r[id_key]}||{}
            person=person.merge('name'=>r[name_key].to_s.empty? ? person.fetch('name',WorkspaceNative::I18n.mark('Membro',"Membro")) : r[name_key],'avatar'=>r[avatar_key]||person['avatar'])
            group=Wx::BoxSizer.new(Wx::HORIZONTAL);group.add(native_avatar(row,person,25),0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,5)
            group.add(small_label(row,prefix+person['name'].to_s,points:8),0,Wx::ALIGN_CENTER_VERTICAL)
            people.add(group,0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,10)
          else
            people.add(small_label(row,fallback,points:8),0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,8)
          end
        end
        end
        center.add(people,0,Wx::EXPAND|Wx::TOP,5)
      end
      hs.add(center,1,Wx::ALIGN_CENTER_VERTICAL|Wx::TOP|Wx::BOTTOM,dense ? 5 : 10)
      controls=Wx::BoxSizer.new(Wx::HORIZONTAL)
      if get_client_size.width>=760
        badges=Wx::BoxSizer.new(Wx::HORIZONTAL)
        badges.add(task_tag(row,WorkspaceFrame::PRIORITIES[r['priority']]||WorkspaceNative::I18n.mark('Normal',"Normal")),0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,5)
        badges.add(task_tag(row,WorkspaceFrame::TASK_STATUS[r['status']]||r['status'].to_s),0,Wx::ALIGN_CENTER_VERTICAL)
        controls.add(badges,0,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,5)
      end
      if note
        link=button(row,WorkspaceNative::I18n.mark('Nota',"Nota"),{subtle:true}){if allowed_to_change?;@selected_note=note['id'];already=@layout_model.leaves.include?('notes');navigate('notes');@tool_refreshers['notes'].call if already;end};controls.add(link,0,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,4)
      end
      edit=button(row,WorkspaceNative::I18n.mark('Editar',"Editar")){@write ? edit_task(r) : task_readonly(r)};controls.add(edit,0,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,6)
      if @debug_file&&@debug_task_parent.equal?(parent);@debug_task_rows[r['id']].merge!('title'=>title,'edit'=>edit);end
      if narrow;outer.add(controls,0,Wx::EXPAND|Wx::LEFT,30);else;hs.add(controls,0,Wx::ALIGN_CENTER_VERTICAL);end
      if @task_reflow_parent.equal?(parent)
        last_width=width
        wrap_labels=->(new_width) do
          next unless native_window_alive?(row)
          next if (new_width-last_width).abs<8&&(new_width<row_break)==narrow
          last_width=new_width;next_narrow=new_width<row_break
          if next_narrow!=narrow
            if narrow;outer.detach(controls);hs.add(controls,0,Wx::ALIGN_CENTER_VERTICAL)
            else;hs.detach(controls);outer.add(controls,0,Wx::EXPAND|Wx::LEFT,30);end
            narrow=next_narrow
          end
          reserved=narrow ? 65 : (dense ? 190+(note ? 45 : 0) : (42+(get_client_size.width>=760 ? 135 : 0)+72+(note ? 66 : 0)))
          [[title,r['title'].to_s],[meta_label,meta]].each do |label,value|
            label.set_min_size([-1,-1]);label.set_label(I18n.render(value));label.wrap([new_width-reserved,100].max);label.invalidate_best_size
            best=label.get_best_size;lh=label.get_char_height rescue 14
            label.set_min_size([-1,[best.height,(label.get_label.count("\n")+1)*[lh+2,13].max].max])
          end
          row.layout
        end
        @task_row_reflows<<wrap_labels
      end
      [row,title].each{|w|w.evt_right_down{|_|show_context(row,task_commands(r))};w.evt_left_dclick{|_|@write ? edit_task(r) : task_readonly(r)}}
      v.add(row,0,Wx::EXPAND);animate_new_item(row,r['id']);row
    end
    # Render first visible task rows immediately; construct remaining rows in
    # bounded native timer batches. Filtering replaces pending generation.
    def queue_task_rows(sc,v,records,&finished)
      @task_render_batches||={};key=sc.object_id
      entry=@task_render_batches[key]
      unless entry
        entry={remaining:[],timer:Wx::Timer.new(sc),finished:nil,window:sc};@task_render_batches[key]=entry
        paint_rows=->(limit){
          next unless native_window_alive?(sc)&&@task_render_batches[key].equal?(entry)
          if limit<12&&!sc.is_shown_on_screen;entry[:timer].stop;next;end
          if resize_in_progress?;entry[:timer].start_once(100);next;end
          started=Process.clock_gettime(Process::CLOCK_MONOTONIC);made=0
          while made<limit&&!entry[:remaining].empty?
            task_row(sc,v,entry[:remaining].shift);made+=1
            break if made>=3&&Process.clock_gettime(Process::CLOCK_MONOTONIC)-started>=0.015&&limit<12
          end
          sc.layout;sc.fit_inside
          if entry[:remaining].empty?
            entry[:timer].stop;callback=entry.delete(:finished);callback&.call
          else
            entry[:timer].start_once(16)
          end
        }
        entry[:paint]=paint_rows
        sc.evt_timer(entry[:timer].get_id){paint_rows.call(4)}
        sc.evt_window_destroy{|e|if e.get_event_object==sc;entry[:timer].stop;@task_render_batches.delete(key);end;e.skip}
      end
      entry[:timer].stop;entry[:remaining]=records.dup;entry[:finished]=finished
      entry[:paint].call(12)
    end
    def resume_pending_task_rows
      (@task_render_batches||{}).each_value do |entry|
        sc=entry[:window]
        if !entry[:remaining].empty?&&native_window_alive?(sc)&&sc.is_shown_on_screen
          entry[:timer].start_once(16)
        end
      end
    end
    def tasks(p,s)
      toolbar(p,s,[[WorkspaceNative::I18n.mark('+ Nova tarefa',"+ Nova tarefa"),@write,-> {edit_task}]])
      filters=Wx::BoxSizer.new(Wx::HORIZONTAL);search=text(p,WorkspaceNative::I18n.mark('Buscar tarefas',"Buscar tarefas"),@task_query.to_s,borderless:@api.orbis?)
      search.set_hint(WorkspaceNative::I18n.mark('Buscar tarefas ou projetos…',"Buscar tarefas ou projetos…"));@debug_task_search=search if @debug_file
      if @api.orbis?;search.set_background_colour(orbis_tone('#1e292f'));f=search.get_font;f.set_fractional_point_size(11.25*(@orbis_font_size||10)/10.0) if f.respond_to?(:set_fractional_point_size);search.set_font(f);end
      search.set_min_size(@compact_layout ? [[tool_width('tasks')-135,270].min.clamp(90,270),@api.orbis? ? 22 : 28] : [[tool_width('tasks')-175,370].min.clamp(100,370),@api.orbis? ? 38 : 44]);search_shell=native_text_shell(p,search);filters.add(search_shell,0,Wx::EXPAND|Wx::RIGHT,6)
      opts={'all'=>WorkspaceNative::I18n.mark('Todas',"Todas"),'open'=>WorkspaceNative::I18n.mark('Pendentes',"Pendentes"),'todo'=>WorkspaceNative::I18n.mark('A fazer',"A fazer"),'doing'=>WorkspaceNative::I18n.mark('Em andamento',"Em andamento"),'done'=>WorkspaceNative::I18n.mark('Concluídas',"Concluídas"),'high'=>WorkspaceNative::I18n.mark('Prioridade alta',"Prioridade alta")}
      choice=choice_control(p,Wx::ID_ANY,choices:opts.values);choice.set_selection(opts.keys.index(@tasks_filter)||0);@debug_task_filter=choice if @debug_file;choice.set_min_size(@compact_layout ? [100,28] : [154,44]) if @api.orbis?&&(@compact_layout||tool_width('tasks')>=540);filters.add(choice,0,Wx::EXPAND)
      margin=@layout_model.leaves.size==1 ? 26 : (@compact_layout ? 8 : (@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 17 : 16));s.add(filters,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,margin);s.add_spacer(@layout_model.leaves.size>1 ? 10 : margin);sc,v=scroll_rows(p,s)
      @task_reflow_parent=sc
      @resize_layout_targets||={};@resize_layout_targets['tasks']=[sc,-> {Array(@task_row_reflows).size>=12}]
      @task_reflow=-> {
        next unless native_window_alive?(sc)
        width=sc.get_client_size.width
        next if width<80
        search.set_min_size(@compact_layout ? [[tool_width('tasks')-135,270].min.clamp(90,270),@api.orbis? ? 22 : 28] : [[tool_width('tasks')-175,370].min.clamp(100,370),@api.orbis? ? 38 : 44])
        search_shell.invalidate_best_size if search_shell.respond_to?(:invalidate_best_size)
        frozen=Wx::PLATFORM=='WXMSW'&&sc.is_shown_on_screen
        sc.freeze if frozen
        begin
          Array(@task_row_reflows).each{|callback|callback.call(width)}
          sc.layout;sc.fit_inside;p.layout
        ensure
          sc.thaw if frozen&&native_window_alive?(sc)
        end
      }
      render=proc do
        @task_row_reflows=[]
        v.clear(true);q=search.get_value.downcase
        if @debug_file;@debug_task_parent=sc;@debug_task_rows={};end
        rs=rows('tasks').select{|r|([r['title'],r['project'],r['description']].join(' ').downcase.include?(q))&&case @tasks_filter;when 'all' then true;when 'open' then r['status']!='done';when 'high' then r['priority']=='high';else r['status']==@tasks_filter;end}
        queue_task_rows(sc,v,rs.sort_by{|r|r['order'].to_f}){call_after{write_debug if @debug_file&&native_window_alive?(sc)}}
        v.add(small_label(sc,WorkspaceNative::I18n.mark('Nenhuma tarefa encontrada.',"Nenhuma tarefa encontrada.")),0,Wx::ALL,12) if rs.empty?
        sc.layout;sc.fit_inside;call_after{write_debug if @debug_file&&native_window_alive?(sc)}
      end
      debounce=Wx::Timer.new(search);search.instance_variable_set(:@filter_timer,debounce);search.evt_timer(debounce.get_id){render.call};search.evt_text(search.get_id){|_|@task_query=search.get_value;debounce.start_once(140)}
      choice.evt_choice(choice.get_id){|_|@tasks_filter=opts.keys[choice.get_selection];render.call};render.call
      trash=rows('tasks',trash:true)
      unless trash.empty?
        s.add(button(p,WorkspaceNative::I18n.mark("Lixeira de tarefas (#{trash.size})","Lixeira de tarefas ({0})")){
          names=trash.map{|r|r['title'].to_s+' · '+r['id'][0,5]}
          f=form(WorkspaceNative::I18n.mark('Restaurar tarefas',"Restaurar tarefas"),[['task',WorkspaceNative::I18n.mark('Tarefa',"Tarefa"),names.first,names]])
          mutate('task',{'id'=>trash[names.index(f['task'])||0]['id']},'restore') if f&&@write
        },0,Wx::ALL,12)
      end
    end
    # Layout from measured native glyph widths, not a fixed pixel offset. The
    # same rectangles drive painting and input, including long titles and people.
    def kanban_wrap(dc,value,width)
      lines=[]
      value.to_s.split("\n",-1).each do |paragraph|
        line=''
        paragraph.split(/\s+/).each do |word|
          next if word.empty?
          candidate=line.empty? ? word : "#{line} #{word}"
          if dc.get_text_extent(candidate)[0]<=width;line=candidate;next;end
          lines<<line unless line.empty?;line=word.dup
          while line.length>1&&dc.get_text_extent(line)[0]>width
            n=1;n+=1 while n<line.length&&dc.get_text_extent(line[0,n+1])[0]<=width
            lines<<line.slice!(0,n)
          end
        end
        lines<<line unless line.empty?
      end
      lines.empty? ? [''] : lines
    end
    def kanban_font(css_px,bold=false)
      scale=@api.orbis? ? (@orbis_font_size||10)/10.0 : 1.0
      points=css_px*0.75*scale;f=Wx::Font.new(points.round,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,bold ? (Wx.const_defined?(:FONTWEIGHT_SEMIBOLD) ? Wx::FONTWEIGHT_SEMIBOLD : Wx::FONTWEIGHT_BOLD) : Wx::FONTWEIGHT_NORMAL,false,@font_face)
      f.set_fractional_point_size(points) if f.respond_to?(:set_fractional_point_size);f
    end
    def kanban_card_plan(t,width)
      result={};width=[width,186].max;limit=width-24
      Wx::MemoryDC.draw_on(Wx::Bitmap.new(1,1)) do |dc|
        title_font=kanban_font(@api.orbis? ? 15 : 14,true);meta_font=kanban_font(@api.orbis? ? 12 : 11);person_font=kanban_font(11);chip_font=kanban_font(10);action_font=kanban_font(14)
        y=12;pieces=[]
        dc.set_font(title_font);title_lines=kanban_wrap(dc,t['title'],limit);line_h=[dc.get_text_extent(WorkspaceNative::I18n.mark('Ag',"Ag"))[1]+2,19].max
        title_lines.each{|line|pieces<<[line,12,y,title_font,@fg];y+=line_h};title_end=y
        y+=5;dc.set_font(meta_font);meta=[t['project'],t['dueDate'].to_s.empty? ? WorkspaceNative::I18n.mark('Sem prazo',"Sem prazo") : [format_pt_date(t['dueDate']),t['dueTime']].compact.reject(&:empty?).join(' ')].compact.reject(&:empty?).join(' · ')
        muted=@api.orbis? ? orbis_tone(WorkspaceNative::I18n.mark('#a9bbc1',"#a9bbc1")) : Wx::Colour.new('#999999')
        kanban_wrap(dc,meta,limit).each{|line|pieces<<[line,12,y,meta_font,muted];y+=[dc.get_text_extent(WorkspaceNative::I18n.mark('Ag',"Ag"))[1]+2,15].max}
        y+=5;dc.set_font(chip_font);priority=WorkspaceFrame::PRIORITIES[t['priority']]||WorkspaceNative::I18n.mark('Normal',"Normal");pw=dc.get_text_extent(priority)[0]+14;chip=[12,y,pw,20];pieces<<[priority,19,y+2,chip_font,@fg];y+=20
        avatars=[]
        if @api.orbis?
          y+=7;dc.set_font(person_font);ph=[dc.get_text_extent(WorkspaceNative::I18n.mark('Ag',"Ag"))[1]+2,15].max
          creator=t['createdByName'].to_s;assignee=t['assigneeName'].to_s
          groups=[[creator.empty? ? WorkspaceNative::I18n.mark('Criador não registrado',"Criador não registrado") : WorkspaceNative::I18n.mark("Criado por #{creator}","Criado por {0}"),creator],[assignee.empty? ? WorkspaceNative::I18n.mark('Sem responsável',"Sem responsável") : WorkspaceNative::I18n.mark("Responsável: #{assignee}","Responsável: {0}"),assignee]]
          x=12;row_height=0
          groups.each do |value,name|
            icon=name.empty? ? 0 : 25;natural=dc.get_text_extent(value)[0]+icon
            if x>12&&x+natural>width-12;y+=row_height+5;x=12;row_height=0;end
            available=width-12-x-icon;lines=kanban_wrap(dc,value,[available,20].max)
            if icon>0;avatars<<[x+10,y+10,name.split.first[0].upcase,person_font];end
            lines.each_with_index{|line,i|pieces<<[line,x+icon,y+i*ph,person_font,muted]}
            row_height=[row_height,lines.size*ph,icon>0 ? 25 : 0].max
            x+=natural+10
          end
          y+=row_height
        end
        y+=10;dc.set_font(action_font)
        edit=[12,y,76,44];move=[95,y,[92,limit-83].min,44];move_label=!@api.orbis?&&t['status']=='done' ? WorkspaceNative::I18n.mark('Reabrir',"Reabrir") : WorkspaceNative::I18n.mark('Mover →',"Mover →")
        result={pieces:pieces,chip:chip,avatars:avatars,edit:edit,move:move,move_label:move_label,action_font:action_font,title_end:title_end,title_lines:title_lines.size,height:y+56,width:width}
      end
      result
    end
    KANBAN_PASTELS={'rose'=>[WorkspaceNative::I18n.mark('Rosa',"Rosa"),WorkspaceNative::I18n.mark('#f6cbd4',"#f6cbd4")],'peach'=>[WorkspaceNative::I18n.mark('Pêssego',"Pêssego"),'#f7d1b7'],'butter'=>[WorkspaceNative::I18n.mark('Amarelo',"Amarelo"),WorkspaceNative::I18n.mark('#f8e7ac',"#f8e7ac")],'mint'=>[WorkspaceNative::I18n.mark('Menta',"Menta"),WorkspaceNative::I18n.mark('#c8ead8',"#c8ead8")],'sky'=>[WorkspaceNative::I18n.mark('Azul',"Azul"),'#c5e1f5'],'lilac'=>[WorkspaceNative::I18n.mark('Lilás',"Lilás"),WorkspaceNative::I18n.mark('#dcccf2',"#dcccf2")],'sand'=>[WorkspaceNative::I18n.mark('Areia',"Areia"),'#e6d7c4'],'sage'=>[WorkspaceNative::I18n.mark('Sálvia',"Sálvia"),'#d4e4c5'],'coral'=>[WorkspaceNative::I18n.mark('Coral',"Coral"),WorkspaceNative::I18n.mark('#f2bfc0',"#f2bfc0")],'lavender'=>[WorkspaceNative::I18n.mark('Lavanda',"Lavanda"),WorkspaceNative::I18n.mark('#cdd3ef',"#cdd3ef")],'aqua'=>[WorkspaceNative::I18n.mark('Água',"Água"),WorkspaceNative::I18n.mark('#bfe7e6',"#bfe7e6")],'grey'=>[WorkspaceNative::I18n.mark('Cinza',"Cinza"),WorkspaceNative::I18n.mark('#d9dce1',"#d9dce1")]}.freeze
    def kanban_pastel_colors
      map=@state['kanbanColumnColors'];map.is_a?(Hash) ? map : {}
    end
    def set_kanban_pastel_widget(widget,color,ink=nil)
      return unless color
      widget.instance_variable_set(:@kanban_pastel,[color,ink])
      widget.set_background_colour(color)
      widget.set_foreground_colour(ink) if ink
      if widget.is_a?(FlatButton)
        widget.instance_variable_set(:@bg,color);widget.instance_variable_set(:@line,Wx::Colour.new('#888888'))
      end
    end
    def kanban_color_dialog(column)
      return unless @is_owner&&@write&&!@offline
      d=Wx::Dialog.new(self,Wx::ID_ANY,WorkspaceNative::I18n.mark('Editar coluna',"Editar coluna"),size:[415,450],style:Wx::DEFAULT_DIALOG_STYLE)
      d.set_background_colour(@bg);@modal_depth+=1
      box=Wx::BoxSizer.new(Wx::VERTICAL);d.set_sizer(box)
      box.add(colored_label(d,WorkspaceNative::I18n.mark('Nome da coluna',"Nome da coluna")),0,Wx::EXPAND|Wx::ALL,10)
      name=Wx::TextCtrl.new(d,Wx::ID_ANY,column['title'].to_s);name.set_max_length(160);name.set_font(get_font);box.add(name,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,12)
      title=colored_label(d,WorkspaceNative::I18n.mark('Escolha uma cor pastel para toda a coluna.',"Escolha uma cor pastel para toda a coluna."));title.wrap(365);box.add(title,0,Wx::EXPAND|Wx::ALL,12)
      grid=Wx::GridSizer.new(0,3,8,8)
      selected=kanban_pastel_colors[column['id']]||'default';swatches={};@kanban_debug_swatches={}
      palette={'default'=>[WorkspaceNative::I18n.mark('Padrão',"Padrão"),nil]}.merge(KANBAN_PASTELS)
      palette.each do |key,(label,hex)|
        bg=hex ? Wx::Colour.new(hex) : @surface;ink=hex ? Wx::Colour.new('#24252a') : @fg
        swatch=FlatButton.new(d,(selected==key ? '✓ ' : '')+label,ink,bg,Wx::Colour.new('#888888'),get_font,handler:-> {
          selected=key;swatches.each{|k,w|w.set_label((k==selected ? '✓ ' : '')+palette[k][0])}
        })
        swatch.set_can_focus(true);swatch.set_min_size([100,35]);grid.add(swatch,1,Wx::EXPAND);swatches[key]=swatch;@kanban_debug_swatches[key]=swatch if @debug_file
      end
      box.add(grid,1,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,12)
      original=Array(@state['kanbanColumns']).map(&:dup)
      same=original.select{|c|c['id']!=column['id']&&c['kind']==column['kind']}
      destination=nil
      unless same.empty?
        box.add(colored_label(d,WorkspaceNative::I18n.mark('Mover cartões para, ao excluir',"Mover cartões para, ao excluir")),0,Wx::EXPAND|Wx::ALL,10)
        destination=choice_control(d,Wx::ID_ANY,choices:same.map{|c|c['title']});destination.set_selection(0);box.add(destination,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,12)
      else
        box.add(small_label(d,WorkspaceNative::I18n.mark('Mantenha uma coluna por categoria.',"Mantenha uma coluna por categoria."),points:8),0,Wx::ALL,10)
      end
      result_action=nil
      bar=Wx::BoxSizer.new(Wx::HORIZONTAL)
      remove=button(d,WorkspaceNative::I18n.mark('Excluir coluna',"Excluir coluna"),{},enabled:@api.orbis?&&!same.empty?) do
        if destination&&same[destination.get_selection]&&confirm(WorkspaceNative::I18n.mark("Excluir a coluna “#{column['title']}”? Todos os cartões serão preservados na coluna de destino.","Excluir a coluna “{0}”? Todos os cartões serão preservados na coluna de destino."))
          result_action=[:delete,same[destination.get_selection]['id']];d.end_modal(Wx::ID_OK)
        end
      end
      bar.add(remove,0,Wx::RIGHT,6);bar.add_stretch_spacer(1)
      bar.add(button(d,WorkspaceNative::I18n.mark('Cancelar',"Cancelar")){d.end_modal(Wx::ID_CANCEL)},0,Wx::RIGHT,6)
      bar.add(button(d,WorkspaceNative::I18n.mark('Salvar coluna',"Salvar coluna")) do
        if name.get_value.strip.empty?
          Wx.message_box(WorkspaceNative::I18n.mark('Informe o nome da coluna.',"Informe o nome da coluna."),@brand,Wx::OK,d)
        else
          result_action=[:save,name.get_value.strip,selected];d.end_modal(Wx::ID_OK)
        end
      end,0)
      box.add(bar,0,Wx::EXPAND|Wx::ALL,12)
      d.fit;d.centre_on_parent;call_after{write_debug if @debug_file}
      result=d.show_modal
      if result==Wx::ID_OK&&result_action&&@is_owner&&@write
        if result_action[0]==:delete
          action('kanban_columns',{'columns'=>original.reject{|c|c['id']==column['id']},'moves'=>{column['id']=>result_action[1]},'expectedColumns'=>original})
        else
          action('kanban_column_color',{'columnId'=>column['id'],'color'=>result_action[2],'title'=>result_action[1],'expectedTitle'=>column['title']})
        end
      end
    ensure
      if d;d.destroy;@modal_depth=[@modal_depth-1,0].max;end
    end
    def kanban(p,s)
      cols=Array(@state['kanbanColumns']);cols=WorkspaceFrame::TASK_STATUS.map{|id,title|{'id'=>id,'title'=>(@state['kanbanColumnTitles'].is_a?(Hash) ? @state['kanbanColumnTitles'][id]||title : title),'kind'=>id}} if cols.empty?
      actions=[[WorkspaceNative::I18n.mark('+ Cartão',"+ Cartão"),@write,-> {edit_task}]];actions<<[WorkspaceNative::I18n.mark('Configurar colunas',"Configurar colunas"),@is_owner,-> {edit_columns(cols)}] if @api.orbis?;toolbar(p,s,actions)
      sc=Wx::ScrolledWindow.new(p,Wx::ID_ANY,style:Wx::VSCROLL|Wx::BORDER_NONE);sc.set_background_colour(@bg);sc.set_scroll_rate(0,12);hs=Wx::BoxSizer.new(Wx::VERTICAL);sc.set_sizer(hs);targets={};@kanban_debug_targets=targets;@kanban_debug_cards={};@kanban_debug_plans={};@kanban_debug_titles={}
      drag=nil;column_cards={};headers={};reflow_pending=false
      # Native captured drag needs edge scrolling when a modular pane only
      # exposes a portion of the board. Stop immediately on release/capture loss.
      edge_timer=Wx::Timer.new(sc)
      sc.evt_timer(edge_timer.get_id) do
        next unless drag&&native_window_alive?(sc)
        pos=Wx.get_mouse_position;drag[:moved]||=(pos.x-drag[:start].x).abs+(pos.y-drag[:start].y).abs>7
        next unless drag[:moved]
        r=sc.get_screen_rect;edge=26
        next unless pos.x.between?(r.x,r.x+r.width)&&pos.y.between?(r.y,r.y+r.height)
        origin=sc.get_view_start;ox=origin.respond_to?(:x) ? origin.x : origin[0];oy=origin.respond_to?(:y) ? origin.y : origin[1]
        dx=0
        dy=pos.y<r.y+edge ? -1 : pos.y>r.y+r.height-edge ? 1 : 0
        virtual=sc.get_virtual_size;client=sc.get_client_size
        vw,vh=virtual.respond_to?(:width) ? [virtual.width,virtual.height] : virtual
        cw,ch=client.respond_to?(:width) ? [client.width,client.height] : client
        max_x=[((vw-cw)/12.0).ceil,0].max
        max_y=[((vh-ch)/12.0).ceil,0].max
        warn(WorkspaceNative::I18n.mark("KANBAN edge #{ox},#{oy} delta=#{dx},#{dy} max=#{max_x},#{max_y}","KANBAN edge {0},{1} delta={2},{3} max={4},{5}")) if ENV['DOCK_TRACE']&&(dx!=0||dy!=0)
        nx=(ox+dx).clamp(0,max_x);ny=(oy+dy).clamp(0,max_y)
        if nx!=ox||ny!=oy
          sc.scroll(nx,ny);write_debug if @debug_file
        end
      end
      sc.evt_window_destroy{|e|edge_timer.stop if e.get_event_object==sc;e.skip}
      wide=@layout_model.leaves.size==1&&tool_width('kanban')>=760
      gutter=wide ? (@api.orbis? ? 30 : 26) : (@compact_layout ? 8 : 16)
      initial_width=[210,[(tool_width('kanban')-gutter*2-14*([cols.size,4].min-1))/[cols.size,4].min,500].min].max
      pending_card_reflows={};reflow_timer=nil;reflow_running=false;card_geometry_changed=false;layout_count=nil
      reflow=-> {
        unless native_window_alive?(sc)&&sc.is_shown_on_screen
          reflow_pending=false;next
        end
        reflow_pending=false;reflow_running=true
        # Measure text in small batches, yielding to native input between
        # groups. This avoids a long stall after committing a dense split.
        t0=Process.clock_gettime(Process::CLOCK_MONOTONIC);processed=0
        viewport=sc.get_screen_rect
        ordered=pending_card_reflows.keys.sort_by do |card|
          next 2 unless native_window_alive?(card)
          r=card.get_screen_rect;r.y+r.height>=viewport.y&&r.y<=viewport.y+viewport.height ? 0 : 1
        end
        ordered.each do |card|
          break if processed>0&&(processed>=3||Process.clock_gettime(Process::CLOCK_MONOTONIC)-t0>=0.012)
          pending_card_reflows.delete(card)&.call;processed+=1
        end
        min_height=column_cards.filter_map do |column,cards|
          next unless native_window_alive?(column)
          height=cards.sum{|card|card.get_min_size.height+9}
          header=headers[column];head_height=native_window_alive?(header) ? header.get_best_size.height : 46
          head_height+height+50
        end.max||420
        # Explicit vertical rows avoid native WrapSizer collapsing wrapped
        # columns to zero height when the pane is narrower than two columns.
        # Card/column windows and drag handlers are retained; only row sizers
        # are regrouped, then the scroll extent is recalculated vertically.
        available=[sc.get_client_size.width-18,80].max
        count=[cols.size,[(available+14)/224,1].max,4].min
        width=[(available-14*count)/count,66].max
        changed=false
        if layout_count!=count
          hs.clear(false)
          column_cards.keys.each_slice(count) do |group|
            row=Wx::BoxSizer.new(Wx::HORIZONTAL)
            group.each{|column|row.add(column,0,Wx::ALIGN_TOP|Wx::RIGHT,14)}
            hs.add(row,0,Wx::EXPAND|Wx::BOTTOM,14)
          end
          layout_count=count;changed=true
        end
        column_cards.each_key do |column|
          next unless native_window_alive?(column)
          size=[width,[420,min_height].max]
          if [column.get_min_size.width,column.get_min_size.height]!=size;column.set_min_size(size);changed=true;end
        end
        if changed||card_geometry_changed
          sc.layout;sc.fit_inside
          rows_count=(column_cards.size.to_f/[count,1].max).ceil
          sc.set_virtual_size([sc.get_client_size.width,[rows_count*([420,min_height].max+14),sc.get_client_size.height].max])
          sc.layout;card_geometry_changed=false
        end
        reflow_running=false
        if !pending_card_reflows.empty?
          reflow_pending=true;reflow_timer.start_once(16);next
        end
        # Windows can preserve old client pixels as a child grows. Repaint the
        # entire parent and each column once layout is settled, not only the
        # newly exposed strips. This prevents old rounded outlines remaining.
        sc.refresh(true);column_cards.each_key{|column|column.refresh(true) if native_window_alive?(column)}
        write_debug if @debug_file
      }
      reflow_timer=Wx::Timer.new(sc)
      sc.evt_timer(reflow_timer.get_id) do
        if resize_in_progress?
          reflow_timer.start_once(180)
        else
          reflow.call
        end
      end
      sc.evt_window_destroy{|e|reflow_timer.stop if e.get_event_object==sc;e.skip}
      request_reflow=-> {
        if resize_in_progress?
          reflow_pending=true;reflow_timer.start_once(180)
        elsif reflow_running
          # Current pass will schedule the next batch if needed.
          next
        elsif !reflow_pending
          reflow_pending=true;call_after{reflow.call}
        end
      }
      inside=->(r,x,y){x>=r[0]&&x<r[0]+r[2]&&y>=r[1]&&y<r[1]+r[3]}
      cols.each_with_index do |c,index|
        next_column=cols[(index+1)%cols.size]
        column=Wx::Panel.new(sc);hex=KANBAN_PASTELS.dig(kanban_pastel_colors[c['id']],1);pastel=hex&&Wx::Colour.new(hex);ink=pastel&&Wx::Colour.new('#24252a');color=pastel||(@brand==WorkspaceNative::I18n.mark('Mirandesk',"Mirandesk") ? Wx::Colour.new('#080808') : orbis_tone('#20282f'));column.set_background_colour(color);set_kanban_pastel_widget(column,pastel);column.set_background_style(Wx::BG_STYLE_PAINT);column.set_double_buffered(true) if column.respond_to?(:set_double_buffered);column.set_min_size([initial_width,420]);targets[c['id']]=column;column_cards[column]=[]
        column.evt_size{|e|column.refresh(true);e.skip}
        column.evt_paint do
          column.paint do |dc|
            w,h=column.get_client_size.width,column.get_client_size.height;dc.set_background(Wx::Brush.new(@bg));dc.clear;dc.set_pen(Wx::Pen.new(@line));dc.set_brush(Wx::Brush.new(column.get_background_colour));dc.draw_rounded_rectangle(0,0,w-1,h-1,@api.orbis? ? 10 : 5)
          end
        end
        cs=Wx::BoxSizer.new(Wx::VERTICAL);column.set_sizer(cs)
        rs=rows('tasks').select{|t|(t['kanbanColumnId']||t['status'])==c['id']}.sort_by{|t|t['order'].to_f}
        head=Wx::Panel.new(column);head.set_background_colour(color);head_sizer=Wx::BoxSizer.new(Wx::HORIZONTAL);head.set_sizer(head_sizer);headers[column]=head
        labels=Wx::BoxSizer.new(Wx::VERTICAL);label=colored_label(head,c['title']);label.set_font(kanban_font(@api.orbis? ? 15 : 14,true));label.wrap([initial_width-65,100].max);@kanban_debug_titles[c['id']]=label if @debug_file
        if @write&&@is_owner;label.set_cursor(Wx::Cursor.new(Wx::CURSOR_HAND));label.set_tool_tip(WorkspaceNative::I18n.mark('Clique para escolher a cor da coluna',"Clique para escolher a cor da coluna"));label.evt_left_up{|_|call_after{guarded{kanban_color_dialog(c)}}};end
        set_kanban_pastel_widget(head,pastel);set_kanban_pastel_widget(label,pastel,ink)
        labels.add(label,0,Wx::BOTTOM,3);count=small_label(head,WorkspaceNative::I18n.mark("#{rs.size} cartões","{0} cartões")+(@api.orbis? ? " · #{I18n.render(WorkspaceFrame::TASK_STATUS[c['kind']])}" : ""));count.set_font(kanban_font(@api.orbis? ? 12 : 11));count.wrap([initial_width-65,100].max);set_kanban_pastel_widget(count,pastel,ink);labels.add(count,0);head_sizer.add(labels,1,Wx::EXPAND)
        plus=button(head,'+',{subtle:true,points:12},enabled:@write){edit_task({'id'=>uid,'title'=>'','status'=>c['kind'],'kanbanColumnId'=>c['id'],'priority'=>'normal','recurrence'=>'none'})};set_kanban_pastel_widget(plus,pastel,ink);plus.set_min_size([28,32]);head_sizer.add(plus,0,Wx::ALIGN_CENTER_VERTICAL)
        cs.add(head,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::TOP,12);cs.add_spacer(23)
        rs.each do |t|
          card=Wx::Panel.new(column);card.set_background_colour(@brand==WorkspaceNative::I18n.mark('Mirandesk',"Mirandesk") ? Wx::Colour.new('#121212') : orbis_tone('#2b373e'))
          plan=kanban_card_plan(t,initial_width-24);card.set_min_size([-1,plan[:height]]);column_cards[column]<<card;@kanban_debug_cards[t['id']]=card;@kanban_debug_plans[t['id']]=plan
          card.evt_size do |ev|
            width=card.get_client_size.width
            if width>=186&&width!=plan[:width]
              update_plan=-> {
                next unless native_window_alive?(card)
                w=card.get_client_size.width
                next if w<186||w==plan[:width]
                plan=kanban_card_plan(t,w)
                if card.get_min_size.height!=plan[:height];card.set_min_size([-1,plan[:height]]);card_geometry_changed=true;end
                @kanban_debug_plans[t['id']]=plan
                vr=sc.get_screen_rect;cr=card.get_screen_rect;card.refresh if cr.y+cr.height>=vr.y&&cr.y<=vr.y+vr.height
              }
              if resize_in_progress?||@api.orbis?
                pending_card_reflows[card]=update_plan
              else
                update_plan.call
              end
              request_reflow.call
            end
            ev.skip
          end
          card.evt_paint do
            card.paint do |dc|
              dc.set_background(Wx::Brush.new(column.get_background_colour));dc.clear;dc.set_pen(Wx::Pen.new(@line));dc.set_brush(Wx::Brush.new(card.get_background_colour));dc.draw_rounded_rectangle(0,0,card.get_client_size.width-1,card.get_client_size.height-1,@api.orbis? ? 8 : 3)
              dc.set_brush(Wx::TRANSPARENT_BRUSH);dc.draw_rounded_rectangle(*plan[:chip],@api.orbis? ? 8 : 3)
              plan[:avatars].each do |x,y,letter,font|
                dc.set_pen(Wx::Pen.new(@accent));dc.set_brush(Wx::TRANSPARENT_BRUSH);dc.draw_circle(x,y,10);dc.set_font(font);dc.set_text_foreground(@accent);tw,th=dc.get_text_extent(letter);dc.draw_text(letter,x-tw/2,y-th/2)
              end
              plan[:pieces].each{|line,x,y,font,color|dc.set_font(font);dc.set_text_foreground(color);dc.draw_text(line,x,y)}
              dc.set_font(plan[:action_font]);dc.set_text_foreground(@fg)
              [[plan[:edit],WorkspaceNative::I18n.mark('Editar',"Editar")],[plan[:move],plan[:move_label]]].each_with_index do |(r,label_text),j|
                if j==1;dc.set_pen(Wx::Pen.new(@line));dc.set_brush(Wx::TRANSPARENT_BRUSH);dc.draw_rounded_rectangle(*r,3);end
                tw,th=dc.get_text_extent(label_text);dc.draw_text(label_text,r[0]+(r[2]-tw)/2,r[1]+(r[3]-th)/2)
              end
            end
          end
          card.set_cursor(Wx::Cursor.new(Wx::CURSOR_HAND));card.set_can_focus(true)
          card.evt_right_down{|_|show_context(card,task_commands(t).merge(cols.to_h{|dest|[WorkspaceNative::I18n.mark("Mover → #{dest['title']}","Mover → {0}"),-> {move_task(t,dest)}]})) if @write}
          open_task=-> {@write ? edit_task(t) : task_readonly(t)}
          card.evt_key_down{|e|if [Wx::K_RETURN,Wx::K_SPACE].include?(e.get_key_code);call_after{open_task.call};else;e.skip;end}
          if @write
            card.evt_left_down do |_|
              pending_card_reflows.delete(card)&.call
              drag={source:card,task:t,start:Wx.get_mouse_position};@canvas_drag=true;card.capture_mouse unless card.has_capture?;edge_timer.start(65);warn(WorkspaceNative::I18n.mark('KANBAN down ',"KANBAN down ")+t['id']) if ENV['DOCK_TRACE']
            end
            card.evt_motion do |e|
              if drag&&drag[:source]==card&&e.left_is_down
                pos=Wx.get_mouse_position;drag[:moved]||=(pos.x-drag[:start].x).abs+(pos.y-drag[:start].y).abs>7
                targets.each_value{|col|r=col.get_screen_rect;col.set_background_colour(pos.x.between?(r.x,r.x+r.width)&&pos.y.between?(r.y,r.y+r.height) ? @line : color);col.refresh}
              end
              e.skip
            end
            card.evt_left_up do |e|
              if drag&&drag[:source]==card
                pos=Wx.get_mouse_position;info=drag;drag=nil;edge_timer.stop;@canvas_drag=false;card.release_mouse if card.has_capture?
                targets.each_value{|col|col.set_background_colour(color);col.refresh}
                viewport=sc.get_screen_rect
                dest=cols.find{|d|r=targets[d['id']].get_screen_rect;pos.x.between?(r.x,r.x+r.width)&&pos.y.between?(r.y,r.y+r.height)} if pos.x.between?(viewport.x,viewport.x+viewport.width)&&pos.y.between?(viewport.y,viewport.y+viewport.height)
                warn(WorkspaceNative::I18n.mark("KANBAN up #{t['id']} moved=#{info[:moved]} target=#{dest&&dest['id']} pos=#{pos.x},#{pos.y}","KANBAN up {0} moved={1} target={2} pos={3},{4}")) if ENV['DOCK_TRACE']
                if info[:moved]
                  move_task(t,dest) if dest&&dest['id']!=c['id']
                elsif inside.call(plan[:move],e.x,e.y);move_task(t,next_column)
                elsif inside.call(plan[:edit],e.x,e.y)||e.y<=plan[:title_end];open_task.call
                end
              end
            end
            card.evt_mouse_capture_lost{|_|warn(WorkspaceNative::I18n.mark('KANBAN capture lost',"KANBAN capture lost")) if ENV['DOCK_TRACE'];drag=nil;edge_timer.stop;@canvas_drag=false;targets.each_value{|col|col.set_background_colour(color);col.refresh}} if card.respond_to?(:evt_mouse_capture_lost)
          else
            card.evt_left_up{|e|pending_card_reflows.delete(card)&.call;open_task.call if e.y<=plan[:title_end]||inside.call(plan[:edit],e.x,e.y)}
          end
          cs.add(card,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,12);animate_new_item(card,t['id']);cs.add_spacer(9)
        end
        cs.add_spacer(12);initial_row=Wx::BoxSizer.new(Wx::HORIZONTAL);initial_row.add(column,0,Wx::ALIGN_TOP|Wx::RIGHT,14);hs.add(initial_row,0,Wx::EXPAND|Wx::BOTTOM,14)
      end
      s.add(sc,1,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,gutter);sc.evt_size{|e|request_reflow.call;e.skip};sc.fit_inside;request_reflow.call
      @resize_layout_targets||={};@resize_layout_targets['kanban']=[sc,-> {column_cards.values.sum(&:size)>=12}]
      if @debug_file
        @kanban_debug_viewport=sc;sc.evt_scrollwin{|e|e.skip;call_after{write_debug if native_window_alive?(sc)}};sc.evt_mousewheel{|e|e.skip;call_after{write_debug if native_window_alive?(sc)}}
      end
    end
    def notes(p,s)
      @note_resize_reflow=nil
      phone_width=get_client_size.width<760&&@layout_model.leaves.size==1
      phone_orbis=phone_width&&@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis")
      if phone_orbis
        bar=wrap_sizer
        options=@notes_trash ? [[WorkspaceNative::I18n.mark('Voltar às notas',"Voltar às notas"),true,-> {@notes_trash=false;@tool_refreshers['notes'].call}]] : [[WorkspaceNative::I18n.mark('Rede de notas',"Rede de notas"),true,-> {navigate('graph')}],[WorkspaceNative::I18n.mark('+ Nova nota',"+ Nova nota"),@write,-> {new_note}]]
        options.each{|label,enabled,fn|b=button(p,label,{points:12},enabled:enabled,&fn);b.set_min_size([label.start_with?('+') ? 139 : [(label.size*9.6+22).round,110].max,44]);bar.add(b,0,Wx::RIGHT,6)}
        s.add_spacer(11);s.add(bar,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,16);s.add_spacer(15)
      else
        toolbar(p,s,@notes_trash ? [[WorkspaceNative::I18n.mark('Voltar às notas',"Voltar às notas"),true,-> {@notes_trash=false;@tool_refreshers['notes'].call}]] : [[WorkspaceNative::I18n.mark('Rede de notas',"Rede de notas"),true,-> {navigate('graph')}],[WorkspaceNative::I18n.mark('+ Nova nota',"+ Nova nota"),@write,-> {new_note}]])
      end
      note_records=-> do
        available=rows('notes',trash:!!@notes_trash)
        if !@notes_trash&&note_can_edit?
          available=available+@note_journal.local_notes(@space).reject{|r|available.any?{|n|n['id']==r['id']}}
        end
        available
      end
      records=note_records.call
      @selected_note=records.first&.fetch('id',nil) unless records.any?{|r|r['id']==@selected_note}
      dense=@api.orbis?&&@compact_layout&&@layout_model.leaves.size>1
      reflowable=@api.orbis?&&!dense&&@layout_model.leaves.size>1
      docked=@api.orbis? ? (phone_width||tool_width('notes')<(dense ? 315 : 660)) : (@layout_model.leaves.size>1||tool_width('notes')<850)
      outer=p;outer_s=s;editor_scroll=nil
      if docked||dense||reflowable
        editor_scroll=Wx::ScrolledWindow.new(outer,Wx::ID_ANY,style:Wx::VSCROLL|Wx::BORDER_NONE)
        editor_scroll.set_background_colour(@bg);editor_scroll.set_scroll_rate(0,12)
        p=Wx::Panel.new(editor_scroll);p.set_background_colour(@bg);s=Wx::BoxSizer.new(Wx::VERTICAL);p.set_sizer(s)
        p.set_min_size([[tool_width('notes')-18,240].max,440])
        scroll_sizer=Wx::BoxSizer.new(Wx::VERTICAL);scroll_sizer.add(p,1,Wx::EXPAND);editor_scroll.set_sizer(scroll_sizer)
        outer_s.add(editor_scroll,1,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,10)
      end
      fit_editor=-> {if editor_scroll;min=s.get_min_size;p.set_min_size([[tool_width('notes')-18,240].max,min.height]);p.layout;editor_scroll.fit_inside;end}
      wrap=Wx::BoxSizer.new(docked ? Wx::VERTICAL : Wx::HORIZONTAL)
      left=Wx::Panel.new(p);left.set_background_colour(@bg);ls=Wx::BoxSizer.new(docked ? Wx::HORIZONTAL : Wx::VERTICAL);left.set_sizer(ls)
      search=text(left,'',@notes_query.to_s);search.set_hint(WorkspaceNative::I18n.mark('Buscar notas…',"Buscar notas…"));search.set_min_size(phone_width ? [[(tool_width('notes')*0.34).round,220].min,42] : (docked ? [[(tool_width('notes')*0.34).round,200].min,42] : (dense ? [[(tool_width('notes')*0.245).round,85].max,28] : [190,42])));if phone_orbis
        search.set_min_size([[(tool_width('notes')*0.367).round,235].min,44]);search.set_background_colour(orbis_tone('#1e292f'));font=Wx::Font.new(12,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face);search.set_font(font);ls.add(search,0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,7)
      else
        ls.add(search,0,(phone_width ? Wx::ALIGN_CENTER_VERTICAL : (docked ? Wx::ALIGN_TOP : Wx::EXPAND))|Wx::ALL,6)
      end
      listp=Wx::ScrolledWindow.new(left,Wx::ID_ANY,style:Wx::VSCROLL|Wx::BORDER_NONE);listp.set_background_colour(@bg);listp.set_scroll_rate(0,12)
      listp.set_min_size(docked ? [phone_width ? 160 : 180,[records.size*100,100].max.clamp(100,250)] : (dense ? [[(tool_width('notes')*0.245).round,85].max,-1] : [218,-1]))
      lv=Wx::BoxSizer.new(Wx::VERTICAL);listp.set_sizer(lv);ls.add(listp,phone_width ? 0 : 1,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,phone_orbis ? 0 : 6)
      select_note=->(r){if r['id']!=@selected_note&&allowed_to_change?;@selected_note=r['id'];@tool_refreshers['notes'].call;end}
      note_rows={}
      compact_title=->(value){v=value.to_s.gsub(/\s+/,' ').strip;v.empty? ? WorkspaceNative::I18n.mark('Sem título',"Sem título") : (v.length>64 ? v[0,61]+'…' : v)}
      compact_preview=->(value){v=value.to_s.gsub(/\s+/,' ').strip;v.empty? ? WorkspaceNative::I18n.mark('Sem conteúdo',"Sem conteúdo") : (v.length>95 ? v[0,92]+'…' : v)}
      label_width=phone_width ? 140 : (docked ? 154 : (dense ? [(tool_width('notes')*0.245).round-16,65].max : 192))
      update_note_list_row=->(id,t,b) do
        if (row=note_rows[id])&&native_window_alive?(row[:title])&&native_window_alive?(row[:preview])
          row[:title].set_label(compact_title.call(t));row[:title].wrap(label_width)
          row[:preview].set_label(compact_preview.call(b));row[:preview].wrap(label_width)
          row[:title].set_tool_tip(t.to_s);row[:preview].set_tool_tip(compact_preview.call(b))
          if (server=item('notes',id))&&native_window_alive?(row[:date]);row[:date].set_label(format_pt_date((Time.parse(server['updatedAt'].to_s).getlocal.to_date.to_s rescue server['updatedAt'].to_s[0,10])));end
          row[:panel].layout;listp.fit_inside;left.layout
        end
      end
      redraw=proc do
        lv.clear(true);note_rows.clear
        drafts=note_can_edit?&&!@notes_trash ? @note_journal.pending(@space).to_h{|d|[d['id'],d]} : {}
        records.select{|r|v=drafts[r['id']]&.fetch('item',nil)||r;[v['title'],v['body']].join(' ').downcase.include?(search.get_value.downcase)}.each_with_index.sort{|(a,i),(b,j)|(b['updatedAt'].to_s<=>a['updatedAt'].to_s).nonzero?||i<=>j}.map(&:first).each do |r|
          c=Wx::Panel.new(listp);c.set_background_colour(r['id']==@selected_note ? (phone_orbis ? orbis_tone('#2c3941') : @surface) : @bg);cv=Wx::BoxSizer.new(Wx::VERTICAL);c.set_sizer(cv)
          if phone_width
            c.evt_paint do
              c.paint do |dc|
                dc.set_background(Wx::Brush.new(c.get_background_colour));dc.clear;dc.set_pen(Wx::Pen.new(r['id']==@selected_note ? @fg : @line));dc.set_brush(Wx::TRANSPARENT_BRUSH);if phone_orbis;dc.draw_rounded_rectangle(0,0,c.get_client_size.width-1,c.get_client_size.height-1,8);else;dc.draw_rectangle(0,0,c.get_client_size.width-1,c.get_client_size.height-1);end
              end
            end
          elsif r['id']==@selected_note
            c.evt_paint do
              c.paint do |dc|
                dc.set_background(Wx::Brush.new(@surface));dc.clear;dc.set_pen(Wx::Pen.new(@api.orbis? ? @accent : @fg,2));dc.draw_line(1,0,1,c.get_client_size.height)
              end
            end
          end
          display=drafts[r['id']]&.fetch('item',nil)||r
          title=colored_label(c,compact_title.call(display['title']));if @api.orbis?;f=title.get_font;f.set_weight(Wx::FONTWEIGHT_BOLD);title.set_font(f);end;title.wrap(label_width);title.set_tool_tip(display['title'].to_s)
          if phone_orbis;f=title.get_font;f.set_fractional_point_size(11.25*(@orbis_font_size||10)/10.0);title.set_font(f);title.wrap(label_width);end
          snippet=small_label(c,compact_preview.call(display['body']),points:8);snippet.wrap(label_width);snippet.set_tool_tip(compact_preview.call(display['body']))
          date=small_label(c,r['localDraft'] ? WorkspaceNative::I18n.mark('Rascunho local',"Rascunho local") : format_pt_date((Time.parse(r['updatedAt'].to_s).getlocal.to_date.to_s rescue r['updatedAt'].to_s[0,10])),points:8)
          cv.add(title,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::TOP,9)
          cv.add(snippet,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::TOP,9)
          cv.add(date,0,Wx::LEFT|Wx::RIGHT|Wx::TOP|Wx::BOTTOM,9)
          separator(c,cv) unless phone_orbis
          note_rows[r['id']]={panel:c,title:title,preview:snippet,date:date}
          context=-> do
            if @notes_trash
              {WorkspaceNative::I18n.mark('Restaurar',"Restaurar")=>-> {mutate('note',{'id'=>r['id']},'restore')}}
            elsif @note_journal.read(@space,r['id'])&.fetch('base',nil)==NoteJournal::NEW_BASE
              {WorkspaceNative::I18n.mark('Abrir',"Abrir")=>-> {select_note.call(r)},WorkspaceNative::I18n.mark('Descartar rascunho local',"Descartar rascunho local")=>-> {discard_local_note(r['id'])}}
            else
              {WorkspaceNative::I18n.mark('Abrir',"Abrir")=>-> {select_note.call(r)},WorkspaceNative::I18n.mark('Duplicar',"Duplicar")=>-> {
                if @write&&allowed_to_change?
                  fields=(@note_journal.read(@space,r['id'])&.fetch('item',nil)||item('notes',r['id'])||display).slice('title','body','links')
                  note_autosave_enabled? ? mutate('note',fields.merge('id'=>uid)) : create_local_note(fields)
                end
              },WorkspaceNative::I18n.mark('Mover à lixeira',"Mover à lixeira")=>-> {mutate('note',{'id'=>r['id']},'delete') if @write&&confirm(WorkspaceNative::I18n.mark('Mover esta nota para a lixeira?',"Mover esta nota para a lixeira?"))}}
            end
          end
          [c,title,snippet,date].each{|w|w.set_cursor(Wx::Cursor.new(Wx::CURSOR_HAND));w.evt_left_up{|_|if @notes_trash;mutate('note',{'id'=>r['id']},'restore') if @write&&confirm(WorkspaceNative::I18n.mark('Restaurar esta nota?',"Restaurar esta nota?"));else;select_note.call(r);end};w.evt_right_down{|_|show_context(c,context.call)}}
          lv.add(c,0,Wx::EXPAND)
        end
        if phone_width;listp.set_min_size([160,lv.get_min_size.height.clamp(90,260)]);end
        @debug_note_rows=note_rows if @debug_file
        listp.fit_inside;listp.layout;left.layout
      end
      search.evt_text(search.get_id){|_|@notes_query=search.get_value;redraw.call};redraw.call
      note_list_space=@space
      @note_list_refresh=-> do
        if @space==note_list_space&&native_window_alive?(listp)&&listp.is_shown_on_screen
          records=note_records.call;redraw.call
        end
      end
      wrap.add(left,0,Wx::EXPAND|Wx::RIGHT,(docked||dense) ? 6 : 14)
      switch_separator=nil
      if reflowable
        switch_separator=Wx::Panel.new(p);switch_separator.set_background_colour(@line);switch_separator.set_min_size([-1,1]);wrap.add(switch_separator,0,Wx::EXPAND|Wx::BOTTOM,8);switch_separator.show(docked)
      elsif docked
        wrap.add_spacer(6) if phone_orbis;separator(p,wrap);wrap.add_spacer(12)
      end
      if @notes_trash;s.add(wrap,1,Wx::EXPAND);fit_editor.call;return;end
      n=records.find{|r|r['id']==@selected_note}
      if n
        right=Wx::Panel.new(p);right.set_background_colour(@bg);rs=Wx::BoxSizer.new(Wx::VERTICAL);right.set_sizer(rs)
        title=Wx::TextCtrl.new(right,Wx::ID_ANY,n['title'].to_s,style:Wx::BORDER_NONE);title.set_background_colour(@bg);title.set_foreground_colour(@fg);title.set_font(Wx::Font.new(dense ? 12 : 18,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,@api.orbis? ? Wx::FONTWEIGHT_SEMIBOLD : Wx::FONTWEIGHT_NORMAL,false,@font_face));title.set_min_size([-1,dense ? 30 : (docked ? 58 : 40)])
        body_parent=right
        wrapped_body=@api.orbis?
        if wrapped_body
          body_parent=Wx::Panel.new(right);body_parent.set_background_colour(orbis_tone('#1e272c'));body_parent.set_sizer(Wx::BoxSizer.new(Wx::VERTICAL));body_parent.evt_paint do
            body_parent.paint do |dc|
              dc.set_background(Wx::Brush.new(@bg));dc.clear;dc.set_pen(Wx::Pen.new(orbis_tone('#4a5e66')));dc.set_brush(Wx::Brush.new(orbis_tone('#1e272c')));dc.draw_rounded_rectangle(0,0,body_parent.get_client_size.width-1,body_parent.get_client_size.height-1,8)
            end
          end
        end
        body=Wx::RTC::RichTextCtrl.new(body_parent,Wx::ID_ANY,'',style:Wx::TE_MULTILINE|(@api.orbis? ? Wx::BORDER_NONE : Wx::BORDER_SIMPLE))
        note_bg=@brand==WorkspaceNative::I18n.mark('Mirandesk',"Mirandesk") ? Wx::Colour.new('#050505') : orbis_tone('#1e272c');body.set_background_colour(note_bg);body.set_foreground_colour(@fg)
        note_font=Wx::Font.new(10,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face);note_font.set_fractional_point_size(@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis")&&!phone_orbis ? 10.5 : 9.75) if note_font.respond_to?(:set_fractional_point_size)
        attr=Wx::RTC::RichTextAttr.new;attr.set_font(note_font);attr.set_text_colour(@fg);attr.set_background_colour(note_bg);attr.set_line_spacing(@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis")&&!phone_orbis ? 14 : 13)
        body.set_basic_style(attr);body.set_default_style(attr);body.set_value(n['body'].to_s);body.set_margins(phone_orbis ? 12 : 14,12);body.set_hint(WorkspaceNative::I18n.mark('Escreva em Markdown. Use [[Nome da nota]] para vincular.',"Escreva em Markdown. Use [[Nome da nota]] para vincular."))
        body.set_min_size([-1,dense ? 94 : (phone_width ? 225 : 120)])
        # Markdown is plain source, never import rich clipboard styles/images.
        body.evt_text_paste(body.get_id) do |event|
          pasted=false;Wx::Clipboard.open{|cb|data=Wx::TextDataObject.new;if cb.get_data(data);body.write_text(data.get_text);pasted=true;end};event.skip unless pasted
        end
        note_elsewhere=note_editor_open_elsewhere?(n['id']);note_editable=%w[owner write].include?(@session['role'])&&!@session_revoked&&!note_elsewhere;title.enable(note_editable);body.enable(note_editable)
        rs.add(title,0,Wx::EXPAND|Wx::ALL,docked ? 0 : 5);separator(right,rs)
        links=Array(n['links']).dup;previewing=false
        if @pending_note_draft&&@pending_note_draft[:id]==n['id']
          draft=@pending_note_draft;@pending_note_draft=nil;title.change_value(draft[:title]);body.change_value(draft[:body]);links=draft[:links].dup;@notes_dirty=true
        end
        recovered=@note_journal.read(@space,n['id'])
        if recovered&&note_editable
          title.change_value(recovered['item']['title']);body.change_value(recovered['item']['body']);links.replace(Array(recovered['item']['links']));@notes_dirty=true
        end
        @note_draft_controls={title:title,body:body,links:links,id:n['id'],space:@space,editable:note_editable,base:recovered ? recovered['base'] : NoteJournal.digest(n)}
        preview=Wx::RTC::RichTextCtrl.new(right,Wx::ID_ANY,'',style:Wx::TE_MULTILINE|Wx::BORDER_NONE);preview.set_background_colour(@bg);preview.set_foreground_colour(@fg);preview.set_font(get_font);preview.set_editable(false);preview.hide
        preview.evt_text_url(preview.get_id) do |event|
          url=event.respond_to?(:get_string) ? event.get_string.to_s : ''
          rel=item('notes',url.delete_prefix('note:')) if url.start_with?('note:')
          select_note.call(rel) if rel
        end
        status=small_label(right,note_elsewhere ? WorkspaceNative::I18n.mark('● Aberta em outra janela · leitura',"● Aberta em outra janela · leitura") : note_idle_status,points:8)
        @note_draft_controls[:status]=status
        @note_draft_controls[:refresh_note_row]=-> {update_note_list_row.call(n['id'],title.get_value,body.get_value)}
        mark=-> {update_note_list_row.call(n['id'],title.get_value,body.get_value);mark_note_edit;right.layout;fit_editor.call}
        title.evt_text(title.get_id){|_|mark.call};body.evt_text(body.get_id){|_|mark.call}
        save=-> {save_note_now}
        actions=wrap_sizer;refresh_links=nil
        action_style=phone_orbis ? {points:12} : {}
        size_action=->(b,label){if phone_orbis;b.set_min_size([[(label.size*9.6+24).round,44].max,44]);end;b}
        mode_button=nil;mode_button=button(right,WorkspaceNative::I18n.mark('Visualizar',"Visualizar"),action_style){previewing=!previewing;if previewing;render_markdown(preview,body.get_value);end;mode_button.set_label(previewing ? WorkspaceNative::I18n.mark('Editar',"Editar") : WorkspaceNative::I18n.mark('Visualizar',"Visualizar"));body_parent.show(!previewing) if wrapped_body;body.show(!previewing);preview.show(previewing);right.layout;fit_editor.call;write_debug if @debug_file};@markdown_preview=preview;@markdown_button=mode_button
        auto_toggle=Wx::CheckBox.new(right,Wx::ID_ANY,WorkspaceNative::I18n.mark('Salvar automaticamente',"Salvar automaticamente"));auto_toggle.set_value(note_autosave_enabled?);auto_toggle.set_foreground_colour(@fg);auto_toggle.set_background_colour(@bg);auto_toggle.enable(note_editable)
        if dense;f=auto_toggle.get_font;f.set_fractional_point_size(7.5);auto_toggle.set_font(f);end
        actions.add(auto_toggle,0,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,4)
        auto_toggle.evt_checkbox(auto_toggle.get_id) do
          ok=set_note_autosave_mode(auto_toggle.get_value);auto_toggle.set_value(note_autosave_enabled?) unless ok
        end
        save_btn=button(right,WorkspaceNative::I18n.mark('Salvar agora',"Salvar agora"),action_style,enabled:note_editable){save.call};actions.add(size_action.call(save_btn,WorkspaceNative::I18n.mark('Salvar agora',"Salvar agora")),0,Wx::ALL,3)
        @note_draft_controls[:autosave_toggle]=auto_toggle;@note_draft_controls[:save_button]=save_btn
        @note_draft_controls[:save_relayout]=-> {right.layout;fit_editor.call}
        save_btn.show(note_editable&&(!note_autosave_enabled?||!!(@note_conflicts&&@note_conflicts[[@space,n['id']]])))
        @note_draft_controls[:save_mode]=note_autosave_enabled?;@note_draft_controls[:save_visible]=save_btn.is_shown
        actions.add(status,0,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,4);actions.add(size_action.call(mode_button,WorkspaceNative::I18n.mark('Visualizar',"Visualizar")),0,Wx::ALL,3);actions.add(button(right,WorkspaceNative::I18n.mark('Editar nesta janela',"Editar nesta janela")){if note_editor_open_elsewhere?(n['id']);set_status_text(WorkspaceNative::I18n.mark('Feche ou selecione outra nota na janela que está editando.',"Feche ou selecione outra nota na janela que está editando."));else;@tool_refreshers['notes'].call;end},0,Wx::ALL,3) if note_elsewhere
        link_btn=button(right,WorkspaceNative::I18n.mark('Vincular nota',"Vincular nota"),action_style,enabled:@write&&note_editable){others=records.reject{|r|r['localDraft']||r['id']==n['id']||links.include?(r['id'])};unless others.empty?;names=others.map{|r|r['title']+' · '+r['id'][0,5]};f=form(WorkspaceNative::I18n.mark('Vincular nota',"Vincular nota"),[['target',WorkspaceNative::I18n.mark('Nota relacionada',"Nota relacionada"),names.first,names]]);if f;links<<others[names.index(f['target'])]['id'];mark.call;refresh_links&.call;end;end};actions.add(size_action.call(link_btn,WorkspaceNative::I18n.mark('Vincular nota',"Vincular nota")),0,Wx::ALL,3)
        if docked&&!links.empty?;actions.add(button(right,WorkspaceNative::I18n.mark('↗ Vínculos',"↗ Vínculos")){show_context(right,links.filter_map{|id|rel=item('notes',id);rel ? [rel['title'],-> {select_note.call(rel)}] : nil}.to_h)},0,Wx::ALL,3);end
        trash_btn=button(right,n['localDraft'] ? WorkspaceNative::I18n.mark('Descartar',"Descartar") : WorkspaceNative::I18n.mark('Lixeira',"Lixeira"),action_style.merge(subtle:true),enabled:@write&&note_editable){if n['localDraft']&&@note_journal.read(@space,n['id'])&.fetch('base',nil)==NoteJournal::NEW_BASE;discard_local_note(n['id']);elsif @write&&confirm(WorkspaceNative::I18n.mark('Mover esta nota para a lixeira?',"Mover esta nota para a lixeira?"));@notes_dirty=false;mutate('note',{'id'=>n['id']},'delete');end};actions.add(size_action.call(trash_btn,WorkspaceNative::I18n.mark('Lixeira',"Lixeira")),0,Wx::ALL,3);@note_draft_controls[:write_buttons]=[save_btn,link_btn,trash_btn];@note_draft_controls[:trash_button]=trash_btn
        if dense
          # Same controls and callbacks as the full editor; expose secondary
          # actions through one compact menu rather than starving text area.
          [mode_button,link_btn,trash_btn].each(&:hide)
          more=button(right,I18n.mark('Ações…')) do
            options={I18n.mark(previewing ? 'Editar' : 'Visualizar')=>-> {mode_button.instance_variable_get(:@handler).call}}
            options[I18n.mark('Vincular nota')]=-> {link_btn.instance_variable_get(:@handler).call} if link_btn.enabled?
            options[I18n.mark(n['localDraft'] ? 'Descartar' : 'Lixeira')]=-> {trash_btn.instance_variable_get(:@handler).call} if trash_btn.enabled?
            show_context(more,options)
          end
          actions.add(more,0,Wx::ALL,3)
        end
        rs.add_spacer(8) if docked;rs.add(actions,0,Wx::EXPAND);rs.add_spacer(8) if docked;if wrapped_body;body_parent.get_sizer.add(body,1,Wx::EXPAND|Wx::ALL,3);body_parent.set_min_size([-1,phone_orbis ? 225 : (dense ? 94 : 120)]);rs.add(body_parent,1,Wx::EXPAND);else;rs.add(body,1,Wx::EXPAND|Wx::ALL,docked ? 0 : 6);end;preview.set_min_size([-1,phone_width ? 225 : 120]);rs.add(preview,1,Wx::EXPAND|Wx::ALL,6)
        rs.add(small_label(right,WorkspaceNative::I18n.mark('VÍNCULOS',"VÍNCULOS")),0,Wx::ALL,5)
        link_panel=Wx::Panel.new(right);link_panel.set_background_colour(@bg);link_sizer=wrap_sizer;link_panel.set_sizer(link_sizer);rs.add(link_panel,0,Wx::EXPAND|Wx::ALL,5)
        refresh_links=-> do
          link_sizer.clear(true);linked=links.filter_map{|id|rel=item('notes',id);rel if rel&&rel['deletedAt'].to_s.empty?}
          if linked.empty?
            link_sizer.add(small_label(link_panel,WorkspaceNative::I18n.mark('Nenhuma nota vinculada.',"Nenhuma nota vinculada.")),0,Wx::ALL,5)
          else
            linked.each do |rel|
              link_sizer.add(button(link_panel,rel['title']){select_note.call(rel)},0,Wx::RIGHT,5)
              link_sizer.add(button(link_panel,'×',enabled:@write&&note_editable){links.delete(rel['id']);mark.call;refresh_links.call},0,Wx::RIGHT,6) if @write&&note_editable
            end
          end
          link_panel.layout;right.layout;fit_editor.call
        end
        refresh_links.call
        backlinks=records.select{|r|r['id']!=n['id']&&(Array(r['links']).include?(n['id'])||r['body'].to_s.scan(/\[\[([^\]]+)\]\]/).flatten.any?{|name|name.strip.casecmp?(n['title'].to_s)||name.strip==n['id']})}
        rs.add(small_label(right,WorkspaceNative::I18n.mark('REFERÊNCIAS RECEBIDAS',"REFERÊNCIAS RECEBIDAS")),0,Wx::ALL,5)
        if backlinks.empty?;rs.add(small_label(right,WorkspaceNative::I18n.mark('Nenhuma nota aponta para esta nota.',"Nenhuma nota aponta para esta nota.")),0,Wx::ALL,5)
        else;toolbar(right,rs,backlinks.map{|r|[r['title'],true,-> {select_note.call(r)}]});end
        trashed=rows('notes',trash:true)
        unless trashed.empty?;rs.add(button(right,WorkspaceNative::I18n.mark("Lixeira de notas (#{trashed.size})","Lixeira de notas ({0})")){if allowed_to_change?;@notes_trash=true;@tool_refreshers['notes'].call;end},0,Wx::ALL,5);end
        [title,body].each{|w|w.evt_key_down{|e|if e.control_down&&e.get_key_code==83&&@write;save.call;else;e.skip;end}}
        wrap.add(right,1,Wx::EXPAND|Wx::ALL,docked ? 0 : 6)
        if reflowable
          layout_width=tool_width('notes')
          @note_resize_reflow=-> {
            next false unless !@compact_layout&&@layout_model.leaves.size>1&&note_list_space==@space&&native_window_alive?(p)&&native_window_alive?(body)&&native_window_alive?(switch_separator)
            width=tool_width('notes');new_docked=width<660
            next true if new_docked==docked&&(width-layout_width).abs<8
            layout_width=width
            if new_docked!=docked
              docked=new_docked
              # Existing rich editor, native controls and encrypted draft
              # survive the breakpoint. Only change sizer orientation.
              wrap.set_orientation(docked ? Wx::VERTICAL : Wx::HORIZONTAL)
              ls.set_orientation(docked ? Wx::HORIZONTAL : Wx::VERTICAL)
              li=ls.get_item(search);li.set_flag((docked ? Wx::ALIGN_TOP : Wx::EXPAND)|Wx::ALL)
              search.set_min_size(docked ? [[(width*0.34).round,200].min,42] : [190,42])
              listp.set_min_size(docked ? [180,[records.size*100,100].max.clamp(100,250)] : [218,-1])
              wrap.get_item(left).set_border(docked ? 6 : 14)
              wrap.get_item(right).set_border(docked ? 0 : 6)
              switch_separator.show(docked);title.set_min_size([-1,docked ? 58 : 40])
              label_width=docked ? 154 : 192
              note_rows.each_value do |row|
                next unless native_window_alive?(row[:panel])
                [row[:title],row[:preview]].each do |label|
                  label.set_min_size([-1,-1]);label.set_label(label.get_label.gsub(/\s+/,' '));label.wrap(label_width);label.invalidate_best_size
                end
                row[:panel].layout
              end
              left.layout;listp.fit_inside
            end
            p.set_min_size([-1,-1]);right.layout;fit_editor.call;editor_scroll.layout;editor_scroll.fit_inside
            true
          }
        end
      else
        empty=Wx::Panel.new(p);empty.set_background_colour(@bg);es=Wx::BoxSizer.new(Wx::VERTICAL);empty.set_sizer(es)
        es.add(small_label(empty,WorkspaceNative::I18n.mark('Seu caderno começa aqui. Crie uma nota e conecte-a com outras.',"Seu caderno começa aqui. Crie uma nota e conecte-a com outras.")),0,Wx::EXPAND|Wx::ALL,12)
        empty_toggle=Wx::CheckBox.new(empty,Wx::ID_ANY,WorkspaceNative::I18n.mark('Salvar automaticamente',"Salvar automaticamente"));empty_toggle.set_value(note_autosave_enabled?);empty_toggle.set_foreground_colour(@fg);empty_toggle.set_background_colour(@bg);empty_toggle.enable(note_can_edit?)
        empty_toggle.evt_checkbox(empty_toggle.get_id){set_note_autosave_mode(empty_toggle.get_value);empty_toggle.set_value(note_autosave_enabled?)}
        es.add(empty_toggle,0,Wx::ALL,12);wrap.add(empty,1,Wx::EXPAND)
      end
      s.add(wrap,1,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,dense ? 8 : (docked ? 6 : 26));fit_editor.call
    end
    def render_markdown(ctrl,source)
      ctrl.set_editable(true);ctrl.clear;ctrl.begin_suppress_undo;ctrl.begin_text_colour(@fg)
      code=false
      source.to_s.split("\n",-1).each do |line|
        if line.start_with?('```');code=!code;next;end
        heading=line.match(/\A(\#{1,6})\s+(.+)/)
        if code
          ctrl.begin_text_colour(Wx::Colour.new(WorkspaceNative::I18n.mark('#aaaaaa',"#aaaaaa")));ctrl.write_text(line+"\n");ctrl.end_text_colour;next
        end
        if heading;ctrl.begin_bold;ctrl.begin_font_size(heading[1].size==1 ? 19 : 14);line=heading[2];end
        line=line.sub(/\A\s*[-*+]\s+/,'• ')
        offset=0
        line.to_enum(:scan,/\[\[[^\]]+\]\]|\*\*[^*]+\*\*|`[^`]+`/).each do
          m=Regexp.last_match;ctrl.write_text(line[offset...m.begin(0)]);token=m[0]
          if token.start_with?('[[')
            name=token[2...-2].strip
            target=rows('notes').find{|r|r['id']==name||r['title'].to_s.casecmp?(name)}
            if target
              ctrl.begin_url("note:#{target['id']}");ctrl.begin_underline;ctrl.begin_text_colour(@accent);ctrl.write_text(target['title'].to_s);ctrl.end_text_colour;ctrl.end_underline;ctrl.end_url
            else;ctrl.write_text(token);end
          elsif token.start_with?('**')
            ctrl.begin_bold;ctrl.write_text(token[2...-2]);ctrl.end_bold
          else
            ctrl.begin_text_colour(Wx::Colour.new(WorkspaceNative::I18n.mark('#aaaaaa',"#aaaaaa")));ctrl.write_text(token[1...-1]);ctrl.end_text_colour
          end
          offset=m.end(0)
        end
        ctrl.write_text(line[offset..].to_s+"\n")
        if heading;ctrl.end_font_size;ctrl.end_bold;end
      end
      ctrl.end_text_colour;ctrl.end_suppress_undo
      ctrl.set_editable(false);ctrl.set_insertion_point(0)
    ensure
      ctrl.set_editable(false) if ctrl
    end
    MONTHS=%w[janeiro fevereiro março abril maio junho julho agosto setembro outubro novembro dezembro].freeze
    def calendar(p,s)
      @calendar_mode||='month'
      toolbar(p,s,[[WorkspaceNative::I18n.mark('+ Evento',"+ Evento"),@write,-> {edit_event}]])
      wide=@layout_model.leaves.size==1&&tool_width('calendar')>=850
      bar=wide ? Wx::BoxSizer.new(Wx::HORIZONTAL) : Wx::WrapSizer.new(Wx::HORIZONTAL,0)
      [['‹',-> {calendar_move(-1)}],[WorkspaceNative::I18n.mark('Hoje',"Hoje"),-> {@calendar=Date.today;@tool_refreshers['calendar'].call}],['›',-> {calendar_move(1)}]].each{|label,fn|b=button(p,label,&fn);b.set_min_size([label==WorkspaceNative::I18n.mark('Hoje',"Hoje") ? 50 : 29,32]) unless wide;bar.add(b,0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT|Wx::BOTTOM,5)}
      month_names={'en'=>%w[January February March April May June July August September October November December],'fr'=>%w[janvier février mars avril mai juin juillet août septembre octobre novembre décembre],'es'=>%w[enero febrero marzo abril mayo junio julio agosto septiembre octubre noviembre diciembre]}
      date_text=@calendar_mode=='month'&&@api.orbis?&&I18n.locale!='pt' ? "#{month_names.fetch(I18n.locale)[@calendar.month-1]} #{@calendar.year}" : @calendar_mode=='month' ? WorkspaceNative::I18n.mark("#{MONTHS[@calendar.month-1]} de #{@calendar.year}","{0} de {1}") : format_pt_date(@calendar.to_s)
      if wide;date_label=colored_label(p,date_text)
      else
        css=@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 15 : 14;date_label=tracked_label(p,date_text,css,tracking:0,height:25);date_label.set_min_size([[(date_text.length*css*0.62).ceil+2,@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 145 : 134].max,25])
      end
      bar.add(date_label,0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,5)
      datepicker=calendar_date_field(p,wide);bar.add(datepicker,0,Wx::RIGHT|Wx::BOTTOM,5)
      bar.add_stretch_spacer if wide
      %w[day week month].zip(%w[Dia Semana Mês]).each do |mode,label|
        b=button(p,label,{primary:@calendar_mode==mode,radius:8,points:8.25}){@calendar_mode=mode;@tool_refreshers['calendar'].call};b.set_min_size([label.size*7+20,29]);bar.add(b,0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT|Wx::BOTTOM,5)
      end
      margin=@layout_model.leaves.size==1 ? 26 : (@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 17 : 16)
      s.add(bar,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,margin);s.add_spacer(wide ? 12 : 1)
      scroll=Wx::ScrolledWindow.new(p,Wx::ID_ANY,style:Wx::VSCROLL|Wx::BORDER_NONE);scroll.set_scroll_rate(0,14);scroll.set_background_colour(@bg)
      grid_sizer=Wx::BoxSizer.new(Wx::VERTICAL);scroll.set_sizer(grid_sizer)
      canvas=Wx::Panel.new(scroll);canvas.set_background_colour(@bg)
      first=Date.new(@calendar.year,@calendar.month,1)
      start=@calendar_mode=='month' ? first-first.wday : (@calendar_mode=='week' ? @calendar-@calendar.wday : @calendar)
      columns=@calendar_mode=='day' ? 1 : 7;weeks=@calendar_mode=='month' ? 6 : 1
      days=Array.new(columns*weeks){|i|start+i}
      local_day=->(value){Time.parse(value.to_s).getlocal.to_date rescue nil}
      entries=days.to_h do |day|
        events=rows('events').select{|e|start=local_day.call(e['start']);finish=local_day.call(e['end']);start&&finish&&start<=day&&day<=finish}.sort_by{|e|e['start'].to_s}
        tasks=rows('tasks').select{|t|t['dueDate']==day.to_s||t['startDate']==day.to_s}
        [day,events.map{|e|['event',e]}+tasks.map{|t|['task',t]}]
      end
      hit=[];@debug_calendar_canvas=canvas if @debug_file
      compact=@layout_model.leaves.size>1
      header_height=columns==1 ? 0 : (compact ? 29 : 28)
      vh=get_client_size.height
      cell_height=case @calendar_mode
        when 'month' then compact ? 47 : (vh*0.13).round.clamp(100,150)
        when 'week' then compact ? 170 : [(vh*0.54).round,200].max
        else compact ? 170 : [(vh*0.65).round,200].max
      end
      entry_h=compact ? 28 : 22;entry_gap=compact ? 3 : 2;entry_start=29
      row_heights=days.each_slice(columns).map{|week|[cell_height,entry_start+(week.map{|day|entries[day].size}.max||0)*(entry_h+entry_gap)+3].max}
      total_height=row_heights.sum+header_height
      canvas.set_min_size([-1,total_height]);grid_sizer.add(canvas,1,Wx::EXPAND)
      canvas.evt_paint do
        canvas.paint do |dc|
          dc.set_background(Wx::Brush.new(@bg));dc.clear;dc.set_font(Wx::Font.new(8,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face));dc.set_pen(Wx::Pen.new(@line));hit.clear
          w=canvas.get_client_size.width;h=canvas.get_client_size.height;cw=w.to_f/columns;extra=[h-total_height,0].max/weeks
          if columns>1
            columns.times do |i|
              x=(i*cw).to_i;dc.set_text_foreground(@fg);dc.set_brush(Wx::Brush.new(@bg));dc.draw_rectangle(x,0,cw.ceil,header_height)
              text=(@api.orbis? ? {'en'=>%w[SUN MON TUE WED THU FRI SAT],'fr'=>%w[DIM LUN MAR MER JEU VEN SAM],'es'=>%w[DOM LUN MAR MIÉ JUE VIE SÁB]}.fetch(I18n.locale,%w[DOM SEG TER QUA QUI SEX SÁB]) : %w[DOM SEG TER QUA QUI SEX SÁB])[i];tw,th=dc.get_text_extent(text);dc.draw_text(text,x+(cw-tw).to_i/2,(header_height-th)/2)
            end
          end
          days.each_with_index do |day,i|
            week=i/columns;x=(i%columns*cw).to_i;y=header_height+row_heights.take(week).sum+week*extra;ww=[cw.ceil,1].max;hh=row_heights[week]+extra
            color=if @brand==WorkspaceNative::I18n.mark('Orbis',"Orbis");day==Date.today ? (@accent_surface||@surface) : (@calendar_mode=='month'&&day.month!=@calendar.month ? orbis_tone('#1b2227') : orbis_tone('#20282f'));elsif day==Date.today;Wx::Colour.new('#141414');elsif @calendar_mode=='month'&&day.month!=@calendar.month;Wx::Colour.new('#030303');else;Wx::Colour.new('#080808');end
            dc.set_brush(Wx::Brush.new(color));dc.set_pen(Wx::TRANSPARENT_PEN);dc.draw_rectangle(x,y,ww,hh)
            dc.set_pen(Wx::Pen.new(@line));dc.draw_line(x,y,x+ww,y);dc.draw_line(x,y,x,y+hh);dc.draw_line(x+ww-1,y,x+ww-1,y+hh) if i%columns==columns-1;dc.draw_line(x,y+hh-1,x+ww,y+hh-1) if week==weeks-1
            if day==Date.today;dc.set_pen(Wx::Pen.new(@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? (@accent_base||@accent) : @fg));dc.set_brush(Wx::TRANSPARENT_BRUSH);dc.draw_rectangle(x,y,ww,hh);end
            dc.set_text_foreground(day.month==@calendar.month ? @fg : Wx::Colour.new('#777777'));dc.draw_text(columns==1 ? format_pt_date(day.to_s) : day.day.to_s,x+(compact ? 4 : 7),y+7);if @write;dc.set_font(Wx::Font.new(compact ? 10 : 12,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face));dc.draw_text('+',x+ww-(compact ? 14 : 20),y+4);dc.set_font(Wx::Font.new(8,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face));end
            hit<<[x,y,ww,hh,day,nil,nil]
            entries[day].each_with_index do |(type,e),j|
              yy=y+entry_start+j*(entry_h+entry_gap);break if yy+entry_h>y+hh
              fill=@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? (type=='task' ? Wx::Colour.new('#2e424e') : (@accent_surface||@surface)) : Wx::Colour.new(type=='task' ? '#161616' : '#212121')
              dc.set_pen(Wx::TRANSPARENT_PEN);dc.set_brush(Wx::Brush.new(fill));if @brand==WorkspaceNative::I18n.mark('Orbis',"Orbis");dc.draw_rounded_rectangle(x+4,yy,[ww-8,1].max,entry_h,7);else;dc.draw_rectangle(x+4,yy,[ww-8,1].max,entry_h);end
              dc.set_brush(Wx::Brush.new(@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? (type=='task' ? Wx::Colour.new(WorkspaceNative::I18n.mark('#9dbcd5',"#9dbcd5")) : (@accent_base||@accent)) : (type=='task' ? @line : @fg)));dc.draw_rectangle(x+4,yy,2,entry_h);dc.set_text_foreground(@api.orbis?&&type=='task' ? Wx::Colour.new('#e6f3f2') : @fg)
              time=if type=='task'
                if e['dueDate']==day.to_s&&e['startDate']==day.to_s&&!e['startTime'].to_s.empty?&&!e['dueTime'].to_s.empty?;e['startTime']+'–'+e['dueTime'];else;e['dueDate']==day.to_s ? e['dueTime'] : e['startTime'];end
              elsif @calendar_mode!='month'
                Time.parse(e['start'].to_s).getlocal.strftime('%H:%M') rescue nil
              end
              prefix=compact ? '' : (type=='task' ? (e['status']=='done' ? '✓ ' : '□ ') : '')
              label=prefix+[time,e['title']].compact.reject(&:empty?).join(' ')
              label=label[0...-1] while label.length>1&&dc.get_text_extent(label)[0]>ww-23
              dc.draw_text(label,x+9,yy+4)
              hit<<[x+4,yy,ww-8,entry_h,day,type,e]
            end
          end
          if @debug_file;@debug_calendar_hits=hit.map{|x,y,w,h,day,type,e|[x,y,w,h,day.to_s,type,e&&e['id']]};call_after{write_debug if native_window_alive?(canvas)};end
        end
      end
      canvas.evt_size{|e|canvas.refresh;e.skip}
      clicked=->(e){hit.reverse.find{|x,y,w,h,*_|e.x.between?(x,x+w)&&e.y.between?(y,y+h)}}
      canvas.evt_left_up do |e|
        target=clicked.call(e);next unless target
        x,y,w,h,day,type,record=target;@calendar=day
        if type=='event'
          if @write;edit_event(record)
          else;Wx.message_box([record['notes'],record['start'],record['end']].compact.join("\n"),record['title'].to_s,Wx::OK|Wx::ICON_INFORMATION,self);end
        elsif type=='task';@write ? edit_task(record) : task_readonly(record)
        elsif e.x>=x+w-19&&@write;edit_event
        else;canvas.refresh;end
      end
      canvas.evt_right_down do |e|
        target=clicked.call(e);next unless target;@calendar=target[4]
        show_context(canvas,{WorkspaceNative::I18n.mark('+ Evento',"+ Evento")=>-> {edit_event},WorkspaceNative::I18n.mark('+ Tarefa',"+ Tarefa")=>-> {edit_task({'id'=>uid,'title'=>'','status'=>'todo','priority'=>'normal','recurrence'=>'none','dueDate'=>@calendar.to_s})}}) if @write
      end
      scroll.fit_inside;s.add(scroll,1,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,margin)
    end
    # Native, editable date field and actual wx calendar popup. Match the
    # original control's flat border and spacing without an HTML renderer.
    def calendar_date_field(parent,wide)
      field=Wx::Panel.new(parent,Wx::ID_ANY,style:Wx::BORDER_NONE)
      fill=@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? orbis_tone('#1e292f') : Wx::Colour.new('#0a0a0a')
      line=@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? orbis_tone('#4a5e66') : @line
      w=@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 159 : 146;h=@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 47 : 45
      field.set_min_size([w,h]);field.set_background_colour(parent.get_background_colour)
      field.evt_paint do
        field.paint do |dc|
          dc.set_background(Wx::Brush.new(parent.get_background_colour));dc.clear;dc.set_pen(Wx::Pen.new(line));dc.set_brush(Wx::Brush.new(fill));dc.draw_rounded_rectangle(0,0,field.get_client_size.width-1,field.get_client_size.height-1,@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 8 : 3)
        end
      end
      row=Wx::BoxSizer.new(Wx::HORIZONTAL);field.set_sizer(row)
      locale=Wx::Locale.get_language_canonical_name(Wx::Locale.get_system_language).to_s rescue WorkspaceNative::I18n.mark('en_US',"en_US")
      day_first=locale.downcase.start_with?('pt','es','fr','de','it','en_gb')
      date_format=day_first ? '%d/%m/%Y' : '%m/%d/%Y';date_hint=day_first ? WorkspaceNative::I18n.mark('DD/MM/AAAA',"DD/MM/AAAA") : WorkspaceNative::I18n.mark('MM/DD/AAAA',"MM/DD/AAAA")
      input=Wx::TextCtrl.new(field,Wx::ID_ANY,@calendar.strftime(date_format),style:Wx::BORDER_NONE|Wx::TE_PROCESS_ENTER)
      input.set_background_colour(fill);input.set_foreground_colour(@fg);input.set_tool_tip(WorkspaceNative::I18n.mark("Data (#{date_hint} ou AAAA-MM-DD); Enter para aplicar","Data ({0} ou AAAA-MM-DD); Enter para aplicar"))
      points=@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 11.25*(@orbis_font_size||10)/10.0 : 10.5;f=Wx::Font.new(points.round,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face);f.set_fractional_point_size(points) if f.respond_to?(:set_fractional_point_size);input.set_font(f)
      input.set_min_size([82,26]);row.add(input,1,Wx::ALIGN_CENTER_VERTICAL|Wx::LEFT,12)
      parse=->(v){str=v.to_s.strip;str.match?(/\A\d{4}-\d{2}-\d{2}\z/) ? Date.iso8601(str) : (str.match?(/\A\d{1,2}\/\d{1,2}\/\d{4}\z/) ? Date.strptime(str,date_format) : raise(ArgumentError,WorkspaceNative::I18n.mark('Data inválida.',"Data inválida.")))}
      input.evt_text_enter(input.get_id) do |_|
        guarded do
          date=parse.call(input.get_value);@calendar=date;call_after{@tool_refreshers['calendar'].call unless @session_revoked}
        end
      end
      icon=Wx::Panel.new(field,Wx::ID_ANY);icon.set_background_colour(fill);icon.set_min_size([28,30]);icon.set_can_focus(true);icon.set_name(WorkspaceNative::I18n.mark('Selecionar data',"Selecionar data"));icon.set_tool_tip(WorkspaceNative::I18n.mark('Selecionar data',"Selecionar data"));icon.set_cursor(Wx::Cursor.new(Wx::CURSOR_HAND));row.add(icon,0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,7)
      icon.evt_paint do
        icon.paint do |dc|
          dc.set_background(Wx::Brush.new(fill));dc.clear;draw_tool_icon(dc,'calendar',6,7,16,@fg)
        end
      end
      choose=-> do
        d=nil;@modal_depth+=1
        begin
          initial=parse.call(input.get_value) rescue @calendar
          d=Wx::Dialog.new(self,Wx::ID_ANY,WorkspaceNative::I18n.mark('Selecionar data',"Selecionar data"),size:[340,290]);d.set_background_colour(@bg)
          s=Wx::BoxSizer.new(Wx::VERTICAL);cal=Wx::CalendarCtrl.new(d,Wx::ID_ANY,initial);s.add(cal,1,Wx::EXPAND|Wx::ALL,12);s.add(d.create_button_sizer(Wx::OK|Wx::CANCEL),0,Wx::EXPAND|Wx::ALL,10);d.set_sizer(s);d.center_on_parent
          if @debug_file
            @debug_calendar_modal_cal=cal;@debug_calendar_modal_ok=d.find_window_by_id(Wx::ID_OK)
            cal.evt_calendar_sel_changed(cal.get_id){|_|call_after{write_debug}}
            call_after{write_debug}
          end
          cal.set_focus
          if show_workspace_modal(d)==Wx::ID_OK&&!@session_revoked;v=cal.get_date;@calendar=Date.new(v.year,v.month,v.day);call_after{@tool_refreshers['calendar'].call};end
        ensure
          d&.destroy;@modal_depth=[@modal_depth-1,0].max
        end
      end
      icon.evt_left_up{|_|choose.call};icon.evt_key_down{|e|if [Wx::K_RETURN,Wx::K_SPACE].include?(e.get_key_code);choose.call;else;e.skip;end}
      @debug_calendar_date_input=input if @debug_file;@debug_calendar_date_icon=icon if @debug_file
      field
    end
    def calendar_move(delta)
      @calendar=case @calendar_mode;when 'day' then @calendar+delta;when 'week' then @calendar+7*delta;else first=Date.new(@calendar.year,@calendar.month,1);delta>0 ? first>>1 : first<<1;end
      @tool_refreshers['calendar'].call
    end
    def section_heading(p,s,title,action=nil,&callback)
      row=Wx::BoxSizer.new(Wx::HORIZONTAL);label=tracked_label(p,title,22,tracking:-0.035,height:30);row.add(label,1,Wx::ALIGN_CENTER_VERTICAL)
      if action
        if @brand==WorkspaceNative::I18n.mark('Orbis',"Orbis")&&action==WorkspaceNative::I18n.mark('Atualizar',"Atualizar");link=button(p,action,{primary:false},&callback);link.set_min_size([112,40]);else;link=small_label(p,action,@fg,points:10);link.set_cursor(Wx::Cursor.new(Wx::CURSOR_HAND));link.evt_left_up{|_|callback.call};end;row.add(link,0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,5)
      end
      s.add_spacer(28);s.add(row,0,Wx::EXPAND|Wx::BOTTOM,@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis")&&action==WorkspaceNative::I18n.mark('Atualizar',"Atualizar") ? 6 : 16)
    end
    def bordered_card(p,background=@surface)
      card=Wx::Panel.new(p,Wx::ID_ANY,style:Wx::FULL_REPAINT_ON_RESIZE);card.set_background_colour(background);card.instance_variable_set(:@visual_role,:card)
      card.evt_size{|e|card.refresh;e.skip}
      card.evt_paint do
        card.paint do |dc|
          w,h=card.get_client_size.width,card.get_client_size.height
          dc.set_background(Wx::Brush.new(card.instance_variable_get(:@visual_outer_colour)||@bg));dc.clear;dc.set_pen(Wx::Pen.new(card.instance_variable_get(:@visual_border_colour)||@line));dc.set_brush(Wx::Brush.new(card.get_background_colour));dc.draw_rounded_rectangle(0,0,w-1,h-1,card.instance_variable_get(:@visual_radius)||(@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 10 : 4))
        end
      end
      card
    end
    def home(p,s)
      toolbar(p,s,[[WorkspaceNative::I18n.mark('+ Tarefa',"+ Tarefa"),@write,-> {edit_task}],[WorkspaceNative::I18n.mark('+ Nota',"+ Nota"),@write,-> {new_note},{primary:false}]])
      sc,v=scroll_rows(p,s)
      counts=[[WorkspaceNative::I18n.mark('A FAZER',"A FAZER"),rows('tasks').count{|r|r['status']!='done'},WorkspaceNative::I18n.mark('Tarefas em aberto',"Tarefas em aberto"),'tasks'],[WorkspaceNative::I18n.mark('PRAZOS PRÓXIMOS',"PRAZOS PRÓXIMOS"),rows('tasks').count{|r|r['status']!='done'&&!r['dueDate'].to_s.empty?&&r['dueDate']<=Date.today.to_s},WorkspaceNative::I18n.mark('Até hoje, inclusive',"Até hoje, inclusive"),'calendar'],[I18n.mark('NOTAS'),rows('notes').size,WorkspaceNative::I18n.mark('Conhecimento conectado',"Conhecimento conectado"),'notes'],[I18n.mark('ARQUIVOS'),rows('files').size,fmt_bytes(rows('files').sum{|r|r['bytes'].to_i}),'files'],[WorkspaceNative::I18n.mark('REFERÊNCIAS',"REFERÊNCIAS"),rows('boards').size,WorkspaceNative::I18n.mark('Quadros visuais',"Quadros visuais"),'boards'],[I18n.mark('MENSAGENS'),rows('messages').size,WorkspaceNative::I18n.mark('Entre seus dispositivos',"Entre seus dispositivos"),'chat']]
      width=tool_width('home');compact=@layout_model.leaves.size>1;cols=width>=1100 ? 6 : (width>=681 ? 3 : (width>=371 ? 2 : 1))
      background=@brand==WorkspaceNative::I18n.mark('Mirandesk',"Mirandesk") ? Wx::Colour.new('#0a0a0a') : @surface
      grid=Wx::GridSizer.new(cols,12,14)
      counts.each do |name,count,desc,view|
        c=bordered_card(sc,background);c.set_min_size([compact ? 110 : 150,compact ? 105 : 140]);cs=Wx::BoxSizer.new(Wx::VERTICAL);c.set_sizer(cs)
        pad=compact ? 10 : 18
        label=small_label(c,name,points:8);cs.add(label,0,Wx::TOP|Wx::LEFT,pad);num=colored_label(c,count.to_s,large:true);num.set_font(Wx::Font.new(compact ? 24 : 31,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face));num.set_foreground_colour(@accent) if @api.orbis?;num.set_min_size([60,compact ? 35 : 48]);cs.add(num,0,Wx::EXPAND|Wx::LEFT,pad);cs.insert_spacer(1,8) unless compact;cs.add_stretch_spacer;sub=small_label(c,desc,points:(compact||@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis")) ? 8 : 9);sub.wrap([width/cols-pad*2-15,70].max) if compact||@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis");cs.add(sub,0,Wx::LEFT|Wx::BOTTOM,pad)
        [c,num,label,sub].each{|w|w.set_cursor(Wx::Cursor.new(Wx::CURSOR_HAND));w.evt_left_up{|_|navigate(view)}};grid.add(c,1,Wx::EXPAND)
      end
      v.add(grid,0,Wx::EXPAND)
      section_heading(sc,v,WorkspaceNative::I18n.mark('Prioridades',"Prioridades"),WorkspaceNative::I18n.mark('Todas →',"Todas →")){navigate('tasks')}
      tc=bordered_card(sc,background);shell=Wx::BoxSizer.new(Wx::VERTICAL);tv=Wx::BoxSizer.new(Wx::VERTICAL);tc.set_sizer(shell);shell.add(tv,1,Wx::EXPAND|Wx::ALL,18)
      pending=rows('tasks').select{|r|r['status']!='done'}.sort_by{|r|r['dueDate'].to_s.empty? ? '9999' : r['dueDate']}.first(5)
      if pending.empty?
        tv.add(colored_label(tc,WorkspaceNative::I18n.mark('Nenhuma pendência.',"Nenhuma pendência.")),0,Wx::ALL,18)
      else
        pending.each_with_index{|r,i|task_row(tc,tv,r,separator_first:i>0)}
      end
      v.add(tc,0,Wx::EXPAND|Wx::BOTTOM,@brand==WorkspaceNative::I18n.mark('Mirandesk',"Mirandesk") && !compact ? 0 : 14)
      section_heading(sc,v,WorkspaceNative::I18n.mark('Atividade recente',"Atividade recente"),WorkspaceNative::I18n.mark('Notas →',"Notas →")){navigate('notes')}
      nc=bordered_card(sc,background);shell=Wx::BoxSizer.new(Wx::VERTICAL);nv=Wx::BoxSizer.new(Wx::VERTICAL);nc.set_sizer(shell);shell.add(nv,1,Wx::EXPAND|Wx::ALL,18)
      recent=rows('notes').each_with_index.sort{|(a,i),(b,j)|(b['updatedAt'].to_s<=>a['updatedAt'].to_s).nonzero?||i<=>j}.map(&:first).first(4)
      recent.each_with_index do |r,i|
        separator(nc,nv) if i>0
        row=Wx::Panel.new(nc);row.set_background_colour(background);hs=Wx::BoxSizer.new(Wx::HORIZONTAL);row.set_sizer(hs);labels=Wx::BoxSizer.new(Wx::VERTICAL)
        labels.add(colored_label(row,r['title']),0,Wx::BOTTOM,5);labels.add(small_label(row,format_pt_date((Time.parse(r['updatedAt'].to_s).getlocal.to_date.to_s rescue r['updatedAt'].to_s[0,10]))),0,Wx::EXPAND)
        hs.add(labels,1,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,10);hs.add(button(row,WorkspaceNative::I18n.mark('Abrir',"Abrir")){if allowed_to_change?;@selected_note=r['id'];already=@layout_model.leaves.include?('notes');navigate('notes');@tool_refreshers['notes'].call if already;end},0,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,10);nv.add(row,0,Wx::EXPAND)
      end
      nv.add(small_label(nc,WorkspaceNative::I18n.mark('Comece anotando uma ideia.',"Comece anotando uma ideia.")),0,Wx::ALL,18) if recent.empty?
      v.add(nc,0,Wx::EXPAND)
      sc.fit_inside
    end

  end
end
WorkspaceNative::WorkspaceFrame.prepend(WorkspaceNative::VisualWorkspace)
