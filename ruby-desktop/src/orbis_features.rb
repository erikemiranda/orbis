# frozen_string_literal: true
require_relative 'native_i18n'
require 'json'
require 'csv'
require 'fileutils'
require 'date'
require_relative 'pairing_qr'
require_relative 'orbis_palette'
require_relative 'avatar_photo'
require_relative 'auto_theme'
require_relative 'native_appearance'
module WorkspaceNative
  # Additional native wx controls for the local/team edition. No HTML or browser rendering.
  module OrbisFeatures
    THEMES=ORBIS_TONES.transform_values{|tones|%w[#1b2227 #253239 #222d34 #43575e #e6f3f2].map{|key|tones.fetch(key,key)}.freeze}.freeze
    ACCENTS={WorkspaceNative::I18n.mark('Menta',"Menta")=>'#83d4c0',WorkspaceNative::I18n.mark('Azul',"Azul")=>WorkspaceNative::I18n.mark('#83b9ff',"#83b9ff"),WorkspaceNative::I18n.mark('Roxo',"Roxo")=>WorkspaceNative::I18n.mark('#c0a2ff',"#c0a2ff"),WorkspaceNative::I18n.mark('Âmbar',"Âmbar")=>WorkspaceNative::I18n.mark('#f0ba69',"#f0ba69"),WorkspaceNative::I18n.mark('Vermelho',"Vermelho")=>'#f598a1'}.freeze
    THEME_ACCENTS={WorkspaceNative::I18n.mark('Grafite',"Grafite")=>'#83d4c0',WorkspaceNative::I18n.mark('Preto puro',"Preto puro")=>'#d0d0d0',WorkspaceNative::I18n.mark('Claro',"Claro")=>'#356b7c',WorkspaceNative::I18n.mark('Sépia / quente',"Sépia / quente")=>'#855e29',WorkspaceNative::I18n.mark('Obsidiana',"Obsidiana")=>WorkspaceNative::I18n.mark('#b6a7ff',"#b6a7ff"),WorkspaceNative::I18n.mark('Noite azul',"Noite azul")=>WorkspaceNative::I18n.mark('#84b8ff',"#84b8ff"),WorkspaceNative::I18n.mark('Oceano profundo',"Oceano profundo")=>WorkspaceNative::I18n.mark('#63d6ef',"#63d6ef"),WorkspaceNative::I18n.mark('Atlântico',"Atlântico")=>WorkspaceNative::I18n.mark('#7fe3cc',"#7fe3cc"),WorkspaceNative::I18n.mark('Floresta',"Floresta")=>'#a5e7a0',WorkspaceNative::I18n.mark('Musgo',"Musgo")=>WorkspaceNative::I18n.mark('#bed98b',"#bed98b"),WorkspaceNative::I18n.mark('Oliva',"Oliva")=>WorkspaceNative::I18n.mark('#dacb75',"#dacb75"),WorkspaceNative::I18n.mark('Café',"Café")=>'#e7b98b',WorkspaceNative::I18n.mark('Cacau',"Cacau")=>WorkspaceNative::I18n.mark('#df9fb0',"#df9fb0"),WorkspaceNative::I18n.mark('Vinho',"Vinho")=>'#f6a8b9',WorkspaceNative::I18n.mark('Borgonha',"Borgonha")=>WorkspaceNative::I18n.mark('#ffa995',"#ffa995"),WorkspaceNative::I18n.mark('Ameixa',"Ameixa")=>WorkspaceNative::I18n.mark('#d0a6ef',"#d0a6ef"),WorkspaceNative::I18n.mark('Íris',"Íris")=>WorkspaceNative::I18n.mark('#a8a7ff',"#a8a7ff"),WorkspaceNative::I18n.mark('Neblina violeta',"Neblina violeta")=>'#d4b5e3',WorkspaceNative::I18n.mark('Chumbo',"Chumbo")=>WorkspaceNative::I18n.mark('#b5c8fb',"#b5c8fb"),WorkspaceNative::I18n.mark('Cobre noturno',"Cobre noturno")=>'#f1b889',WorkspaceNative::I18n.mark('Areia escura',"Areia escura")=>WorkspaceNative::I18n.mark('#e6cf96',"#e6cf96"),WorkspaceNative::I18n.mark('Terminal',"Terminal")=>WorkspaceNative::I18n.mark('#5ff09b',"#5ff09b"),WorkspaceNative::I18n.mark('Papel',"Papel")=>'#7a5c37',WorkspaceNative::I18n.mark('Porcelana',"Porcelana")=>'#315e86',WorkspaceNative::I18n.mark('Gelo',"Gelo")=>'#176c99',WorkspaceNative::I18n.mark('Menta clara',"Menta clara")=>'#2a775c',WorkspaceNative::I18n.mark('Sálvia',"Sálvia")=>'#4c783e',WorkspaceNative::I18n.mark('Lavanda',"Lavanda")=>'#7553a7',WorkspaceNative::I18n.mark('Rosé',"Rosé")=>'#9d4f6b',WorkspaceNative::I18n.mark('Deserto',"Deserto")=>'#96592a'}.freeze
    FONTS={WorkspaceNative::I18n.mark('IBM Plex Sans',"IBM Plex Sans")=>WorkspaceNative::I18n.mark('IBM Plex Sans',"IBM Plex Sans"),WorkspaceNative::I18n.mark('JetBrains Mono',"JetBrains Mono")=>WorkspaceNative::I18n.mark('JetBrains Mono',"JetBrains Mono"),WorkspaceNative::I18n.mark('DejaVu Sans',"DejaVu Sans")=>WorkspaceNative::I18n.mark('DejaVu Sans',"DejaVu Sans"),WorkspaceNative::I18n.mark('DejaVu Sans Mono',"DejaVu Sans Mono")=>WorkspaceNative::I18n.mark('DejaVu Sans Mono',"DejaVu Sans Mono"),WorkspaceNative::I18n.mark('DejaVu Serif',"DejaVu Serif")=>WorkspaceNative::I18n.mark('DejaVu Serif',"DejaVu Serif"),WorkspaceNative::I18n.mark('Liberation Sans',"Liberation Sans")=>WorkspaceNative::I18n.mark('Liberation Sans',"Liberation Sans"),WorkspaceNative::I18n.mark('Liberation Mono',"Liberation Mono")=>WorkspaceNative::I18n.mark('Liberation Mono',"Liberation Mono"),WorkspaceNative::I18n.mark('Liberation Serif',"Liberation Serif")=>WorkspaceNative::I18n.mark('Liberation Serif',"Liberation Serif"),WorkspaceNative::I18n.mark('Noto Sans',"Noto Sans")=>WorkspaceNative::I18n.mark('Noto Sans',"Noto Sans"),WorkspaceNative::I18n.mark('Noto Sans Mono',"Noto Sans Mono")=>WorkspaceNative::I18n.mark('Noto Sans Mono',"Noto Sans Mono"),WorkspaceNative::I18n.mark('Noto Serif',"Noto Serif")=>WorkspaceNative::I18n.mark('Noto Serif',"Noto Serif"),WorkspaceNative::I18n.mark('Open Sans',"Open Sans")=>WorkspaceNative::I18n.mark('Open Sans',"Open Sans"),WorkspaceNative::I18n.mark('Sans-serif do sistema',"Sans-serif do sistema")=>WorkspaceNative::I18n.mark('Segoe UI',"Segoe UI"),WorkspaceNative::I18n.mark('Serifada do sistema',"Serifada do sistema")=>WorkspaceNative::I18n.mark('Georgia',"Georgia"),WorkspaceNative::I18n.mark('Monoespaçada do sistema',"Monoespaçada do sistema")=>WorkspaceNative::I18n.mark('Consolas',"Consolas")}.freeze
    SIZES={WorkspaceNative::I18n.mark('Pequeno',"Pequeno")=>9,WorkspaceNative::I18n.mark('Normal',"Normal")=>10,WorkspaceNative::I18n.mark('Grande',"Grande")=>12}.freeze
    AVATARS={'initials'=>WorkspaceNative::I18n.mark('Iniciais',"Iniciais"),'planet'=>'🪐','star'=>'⭐','moon'=>'🌙','leaf'=>'🌿','cat'=>'🐈','fox'=>'🦊','bird'=>'🐦','lightning'=>'⚡','flame'=>'🔥','wave'=>'🌊','gem'=>'💎','sun'=>'☀️'}.freeze
    def initialize(*args,**kwargs)
      @orbis_members=[];@orbis_report_days='30';@orbis_report=nil;@orbis_report_key=nil;@orbis_setup_checked=false
      super
      if @api.orbis?
        load_orbis_appearance
        refresh_local_team_config if @api.owner_host
        unless @debug_file
          # Do not open a modal before the native workspace is visible.
          # First-run setup is still available in the main window.
          unless marked_orbis?('tour.done')&&(!@api.owner_host||marked_orbis?('storage.done'))
            top=@topbar.get_sizer
            @intro_button=button(@topbar,WorkspaceNative::I18n.mark('Primeiros passos',"Primeiros passos")){orbis_first_access}
            top.add(@intro_button,0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,6)
            @topbar.layout
          end
        end
      end
    end
    def language_dialog
      locales=I18n::LOCALES
      values=form(WorkspaceNative::I18n.mark('Idioma da interface',"Idioma da interface"),[['locale',WorkspaceNative::I18n.mark('Idioma',"Idioma"),locales[I18n.locale],locales.values]])
      return unless values
      code=locales.key(values['locale']);return unless code
      I18n.select(code)
      DockFrame.instances.each do |frame|
        next unless native_window_alive?(frame)&&frame.instance_variable_get(:@api)&.orbis?
        I18n.refresh(frame);frame.refresh_tools unless frame.instance_variable_get(:@notes_dirty)
        frame.refresh_pane_chrome;frame.update_crumb;frame.layout;frame.refresh;frame.write_debug
      end
    end
    def auto_theme_path;File.join(File.dirname(orbis_pref_path),'auto-theme.json');end
    def load_auto_theme
      AutoTheme.normalize((JSON.parse(File.read(auto_theme_path)) rescue {}),THEMES.keys)
    end
    def auto_theme_dialog
      a=@orbis_auto_theme||load_auto_theme;options=[WorkspaceNative::I18n.mark('Desativado',"Desativado"),WorkspaceNative::I18n.mark('Ativado',"Ativado")]
      v=form(WorkspaceNative::I18n.mark('Tema automático',"Tema automático"),[['enabled',WorkspaceNative::I18n.mark('Tema automático',"Tema automático"),options[a['enabled'] ? 1 : 0],options],['dayTheme',WorkspaceNative::I18n.mark('Tema do dia',"Tema do dia"),a['dayTheme'],THEMES.keys],['nightTheme',WorkspaceNative::I18n.mark('Tema da noite',"Tema da noite"),a['nightTheme'],THEMES.keys],['dayStart',WorkspaceNative::I18n.mark('Início do dia (HH:MM)',"Início do dia (HH:MM)"),a['dayStart'],:time],['nightStart',WorkspaceNative::I18n.mark('Início da noite (HH:MM)',"Início da noite (HH:MM)"),a['nightStart'],:time]])
      return unless v
      unless AutoTheme.valid_time?(v['dayStart'])&&AutoTheme.valid_time?(v['nightStart'])&&v['dayStart']!=v['nightStart']
        raise WorkspaceNative::I18n.mark('Informe horários diferentes no formato HH:MM.',"Informe horários diferentes no formato HH:MM.")
      end
      v['enabled']=v['enabled']==options[1];schedule=AutoTheme.normalize(v,THEMES.keys)
      persist_auto_theme(schedule)
    end
    def persist_auto_theme(schedule,modal:nil)
      FileUtils.mkdir_p(File.dirname(auto_theme_path));tmp=auto_theme_path+'.tmp';File.write(tmp,JSON.generate(schedule));File.rename(tmp,auto_theme_path)
      DockFrame.instances.each do |frame|
        next unless native_window_alive?(frame)&&frame.respond_to?(:auto_theme_path)&&frame.auto_theme_path==auto_theme_path&&frame.instance_variable_get(:@api)&.orbis?
        frame.instance_variable_set(:@orbis_auto_theme,schedule.dup)
        if modal&&frame.equal?(self)
          target=AutoTheme.active(schedule)||@orbis_manual_appearance['theme']
          if @orbis_appearance['theme']!=target
            apply_orbis_appearance(@orbis_manual_appearance,false);recolor_appearance_modal(modal)
          end
        else
          frame.refresh_automatic_theme
        end
      end
      write_debug if @debug_file
    end
    def refresh_automatic_theme
      return unless @orbis_manual_appearance&&@orbis_auto_theme
      return if @modal_depth.to_i>0||@drag||@canvas_drag||@voice
      target=AutoTheme.active(@orbis_auto_theme)||@orbis_manual_appearance['theme']
      apply_orbis_appearance(@orbis_manual_appearance,false) if @orbis_appearance['theme']!=target
    end
    def orbis_pref_path
      File.join(File.dirname(@pref_file||File.join(Dir.home,'.orbis','layout.json')),'appearance.json')
    end
    def orbis_default_appearance
      {'theme'=>WorkspaceNative::I18n.mark('Claro',"Claro"),'accent'=>WorkspaceNative::I18n.mark('Âmbar',"Âmbar"),'hex'=>ACCENTS[WorkspaceNative::I18n.mark('Âmbar',"Âmbar")],'font'=>WorkspaceNative::I18n.mark('IBM Plex Sans',"IBM Plex Sans"),'customFace'=>'','size'=>WorkspaceNative::I18n.mark('Normal',"Normal")}
    end
    def orbis_appearance(raw)
      a=orbis_default_appearance.merge(raw.is_a?(Hash) ? raw : {})
      a['theme']=orbis_default_appearance['theme'] unless THEMES.key?(a['theme'])
      a['accent']=orbis_default_appearance['accent'] unless ACCENTS.key?(a['accent'])||%w[Personalizada].include?(a['accent'])||a['accent']==WorkspaceNative::I18n.mark('Do tema',"Do tema")
      a['customFace']='' unless a['customFace'].is_a?(String)&&a['customFace'].length.between?(1,80)&&a['customFace'].match?(/\A[\p{L}\p{N} ._()'-]+\z/u)
      a['font']=orbis_default_appearance['font'] unless FONTS.key?(a['font'])||(a['font']==WorkspaceNative::I18n.mark('Fonte instalada',"Fonte instalada")&&!a['customFace'].empty?)
      a['size']=WorkspaceNative::I18n.mark('Normal',"Normal") unless SIZES.key?(a['size'])
      a['hex']=orbis_default_appearance['hex'] unless /\A#[a-f0-9]{6}\z/i.match?(a['hex'].to_s)
      a
    end
    def orbis_accent_value(value);value['accent']==WorkspaceNative::I18n.mark('Do tema',"Do tema") ? THEME_ACCENTS.fetch(value['theme'],'#83d4c0') : (value['accent']==WorkspaceNative::I18n.mark('Personalizada',"Personalizada") ? value['hex'] : ACCENTS.fetch(value['accent']));end
    def orbis_face_name(value);value['font']==WorkspaceNative::I18n.mark('Fonte instalada',"Fonte instalada") ? value['customFace'] : FONTS.fetch(value['font'],WorkspaceNative::I18n.mark('IBM Plex Sans',"IBM Plex Sans"));end
    def contrast_ratio(a,b)
      lum=lambda do |x|
        vals=x.delete_prefix('#').scan(/../).map{|c|v=c.to_i(16)/255.0;v<=0.04045 ? v/12.92 : ((v+0.055)/1.055)**2.4}
        vals.zip([0.2126,0.7152,0.0722]).sum{|v,k|v*k}
      end
      l1,l2=[lum.call(a),lum.call(b)].sort; (l2+0.05)/(l1+0.05)
    end
    def accessible_accent(value,bg,minimum=4.5)
      return value if contrast_ratio(value,bg)>=minimum
      target=contrast_ratio(WorkspaceNative::I18n.mark('#ffffff',"#ffffff"),bg)>contrast_ratio('#000000',bg) ? WorkspaceNative::I18n.mark('#ffffff',"#ffffff") : '#000000'
      a=value.delete_prefix('#').scan(/../).map{|x|x.to_i(16)};b=target.delete_prefix('#').scan(/../).map{|x|x.to_i(16)}
      (1..100).each do |step|
        color='#'+a.zip(b).map{|x,y|format('%02x',(x+(y-x)*step/100.0).round)}.join
        return color if contrast_ratio(color,bg)>=minimum
      end
      target
    end
    def orbis_tone(key)
      theme=@orbis_appearance&.fetch('theme',WorkspaceNative::I18n.mark('Grafite',"Grafite"))||WorkspaceNative::I18n.mark('Grafite',"Grafite")
      Wx::Colour.new(ORBIS_TONES.fetch(theme,ORBIS_TONES[WorkspaceNative::I18n.mark('Grafite',"Grafite")]).fetch(key,key))
    end
    def mix_orbis_color(base,accent,amount)
      Wx::Colour.new(*[base.red,base.green,base.blue].zip([accent.red,accent.green,accent.blue]).map{|a,b|(a*(1-amount)+b*amount).round})
    end
    def load_orbis_appearance
      a=JSON.parse(File.read(orbis_pref_path)) rescue {}
      @orbis_auto_theme=load_auto_theme;apply_orbis_appearance(orbis_appearance(a),false)
    end
    def apply_orbis_appearance(value,persist=true)
      old_size=@orbis_font_size||10
      @orbis_manual_appearance=orbis_appearance(value);@orbis_auto_theme||=load_auto_theme;@orbis_appearance=@orbis_manual_appearance.merge('theme'=>AutoTheme.active(@orbis_auto_theme)||@orbis_manual_appearance['theme']);palette=THEMES.fetch(@orbis_appearance['theme'])
      @bg,@surface,@sidebar_bg,@line,@fg=palette.map{|x|Wx::Colour.new(x)}
      raw=orbis_accent_value(@orbis_appearance)
      @accent_base=Wx::Colour.new(accessible_accent(raw,palette[0],3));@accent=Wx::Colour.new(accessible_accent(raw,palette[0]))
      light=NativeAppearance.light_colour?(palette[0])
      NativeAppearance.apply(light)
      @accent_surface=mix_orbis_color(@bg,@accent_base,light ? 0.16 : 0.22);@accent_panel=mix_orbis_color(@bg,@accent_base,light ? 0.08 : 0.12)
      surface_hex=format('#%02x%02x%02x',@accent_surface.red,@accent_surface.green,@accent_surface.blue);@accent_fg=Wx::Colour.new(accessible_accent(raw,surface_hex));base_hex=format('#%02x%02x%02x',@accent_base.red,@accent_base.green,@accent_base.blue);@accent_ink=Wx::Colour.new(contrast_ratio('#000000',base_hex)>=contrast_ratio(WorkspaceNative::I18n.mark('#ffffff',"#ffffff"),base_hex) ? '#000000' : WorkspaceNative::I18n.mark('#ffffff',"#ffffff"))
      @font_face=orbis_face_name(@orbis_appearance);@orbis_font_size=SIZES.fetch(@orbis_appearance['size'])
      family=@font_face.downcase.include?('mono')||@font_face==WorkspaceNative::I18n.mark('Consolas',"Consolas") ? Wx::FONTFAMILY_MODERN : Wx::FONTFAMILY_DEFAULT
      set_font(Wx::Font.new(@orbis_font_size,family,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face))
      if @outer
        recolour=lambda do |node|
          return unless native_window_alive?(node)
          node.set_foreground_colour(@fg) if node.respond_to?(:set_foreground_colour)
          if defined?(FlatButton)&&node.is_a?(FlatButton)
            node.instance_variable_set(:@fg,@fg);node.instance_variable_set(:@bg,@bg);node.instance_variable_set(:@line,@line);node.instance_variable_set(:@font,get_font);node.instance_variable_set(:@primary_bg,@accent_base||@accent);node.instance_variable_set(:@primary_ink,@accent_ink||@bg);node.refresh
          elsif defined?(FlatChoice)&&node.is_a?(FlatChoice)
            node.instance_variable_set(:@line,@line);node.instance_variable_set(:@bg,orbis_tone('#232d34'));node.refresh
          elsif node.is_a?(Wx::StaticText)
            old=node.get_font;base=node.instance_variable_get(:@base_points)||old.get_point_size-old_size+10;node.instance_variable_set(:@base_points,base)
            points=[base+@orbis_font_size-10,6].max
            node.set_font(Wx::Font.new(points,family,Wx::FONTSTYLE_NORMAL,old.get_weight,false,@font_face))
            node.set_foreground_colour(orbis_tone('#b6c4c9')) if node.instance_variable_get(:@label_tone)==:muted
          end
          node.set_font(get_font) if node.respond_to?(:set_font)&&!node.is_a?(Wx::StaticText)
          if node.is_a?(Wx::Panel)
            if node==@storage_warning
              node.set_background_colour(Wx::Colour.new('#393025'))
            elsif node==@topbar
              node.set_background_colour(orbis_tone('#222d34'))
            elsif node==@sidebar||node==@nav_list
              node.set_background_colour(@sidebar_bg)
            elsif node.instance_variable_get(:@visual_role)==:card||node.is_a?(FlatChoice)
              node.set_background_colour(@surface)
            else
              node.set_background_colour(@bg)
            end
          elsif node.is_a?(Wx::TextCtrl)||node.is_a?(Wx::ListCtrl)||node.is_a?(Wx::Button)
            node.set_background_colour(@surface)
          end
          if (pastel=node.instance_variable_get(:@kanban_pastel));set_kanban_pastel_widget(node,*pastel);end
          Array(node.get_children).each{|c|recolour.call(c)} if node.respond_to?(:get_children)
        end
        recolour.call(@outer);recolour.call(@sidebar_overlay_frame) if native_window_alive?(@sidebar_overlay_frame);refresh_module_navigation;style_topbar_labels(!!@last_narrow) if respond_to?(:style_topbar_labels);style_storage_warning
        get_status_bar.set_background_colour(@surface);get_status_bar.set_foreground_colour(@fg)
        refresh_tools unless @notes_dirty
        refresh_branding if @brand_panel;refresh_sidebar_summary;refresh_pane_chrome;@outer.layout;refresh
      end
      if persist
        FileUtils.mkdir_p(File.dirname(orbis_pref_path));tmp=orbis_pref_path+'.tmp';File.write(tmp,JSON.pretty_generate(@orbis_manual_appearance));File.rename(tmp,orbis_pref_path)
        snapshot=@orbis_manual_appearance.dup
        DockFrame.instances.each do |frame|
          next if frame.equal?(self)||!native_window_alive?(frame)||!frame.respond_to?(:orbis_pref_path)||frame.orbis_pref_path!=orbis_pref_path||!frame.instance_variable_get(:@api)&.orbis?
          frame.call_after{frame.apply_orbis_appearance(snapshot,false) if native_window_alive?(frame)}
        end
      end
      write_debug if @debug_file
    end
    def colored_label(parent,text,large:false)
      return super unless @api&.orbis?&&@orbis_font_size
      t=Wx::StaticText.new(parent,Wx::ID_ANY,text);t.set_foreground_colour(@fg)
      t.set_font(Wx::Font.new(@orbis_font_size+(large ? 9 : 0),Wx::FONTFAMILY_DEFAULT,Wx::FONTSTYLE_NORMAL,large ? Wx::FONTWEIGHT_BOLD : Wx::FONTWEIGHT_NORMAL,false,@font_face));t
    end
    def recolor_appearance_modal(dialog)
      walk=->(node){
        next unless native_window_alive?(node)
        node.set_background_colour(@bg) if node.is_a?(Wx::Panel)||node.is_a?(Wx::Dialog)||node.is_a?(Wx::ScrolledWindow)
        if node.is_a?(FlatButton)
          node.instance_variable_set(:@bg,node.get_parent.get_background_colour);node.instance_variable_set(:@line,@line);node.instance_variable_set(:@primary_bg,@accent_base||@accent);node.instance_variable_set(:@primary_ink,@accent_ink||@bg);node.set_foreground_colour(@fg)
        elsif node.is_a?(FlatChoice)
          node.set_background_colour(@surface);node.set_foreground_colour(@fg);node.instance_variable_set(:@line,@line)
        elsif node.is_a?(TrackedLabel)
          node.instance_variable_set(:@color,@fg);node.refresh
        elsif node.is_a?(Wx::StaticText)||node.is_a?(Wx::TextCtrl)
          node.set_foreground_colour(@fg);node.set_background_colour(@surface) if node.is_a?(Wx::TextCtrl)
        end
        node.get_children.each{|child|walk.call(child)} if node.respond_to?(:get_children)
      }
      walk.call(dialog);dialog.refresh(true)
    end
    def render_auto_theme_settings(sc,s,d)
      schedule=@orbis_auto_theme||load_auto_theme
      card=bordered_card(sc,@surface);box=Wx::BoxSizer.new(Wx::VERTICAL);card.set_sizer(box)
      # Keep the actual system checkbox accessible, but paint the accompanying
      # label with the selected palette: some OS themes ignore checkbox text FG.
      title=I18n.mark('Ativar tema dia/noite')
      header=Wx::CheckBox.new(card,Wx::ID_ANY,'');header.set_name(I18n.render(title));header.set_tool_tip(title);header.set_value(schedule['enabled']);header.set_min_size([22,24])
      header_row=Wx::BoxSizer.new(Wx::HORIZONTAL);header_row.add(header,0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,8)
      heading=colored_label(card,title);header_row.add(heading,1,Wx::ALIGN_CENTER_VERTICAL);box.add(header_row,0,Wx::EXPAND|Wx::ALL,12)
      hint=small_label(card,I18n.mark('Configure temas separados e horários locais. Ao desligar, o tema manual será restaurado.'),@fg,points:9)
      hint.wrap([sc.get_client_size.width-64,240].max);box.add(hint,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,12)
      details=Wx::Panel.new(card);details.set_background_colour(@surface);fields=Wx::BoxSizer.new(Wx::VERTICAL);details.set_sizer(fields)
      controls={};themes=THEMES.keys
      [['dayTheme','dayStart','Tema do dia','Início do dia (HH:MM)'],['nightTheme','nightStart','Tema da noite','Início da noite (HH:MM)']].each do |theme_key,time_key,theme_label,time_label|
        row=Wx::BoxSizer.new(Wx::HORIZONTAL)
        theme_col=Wx::BoxSizer.new(Wx::VERTICAL);theme_col.add(small_label(details,I18n.mark(theme_label)),0,Wx::BOTTOM,4)
        choice=choice_control(details,Wx::ID_ANY,choices:themes);choice.set_selection(themes.index(schedule[theme_key])||0);choice.set_min_size([-1,38]);theme_col.add(choice,0,Wx::EXPAND)
        time_col=Wx::BoxSizer.new(Wx::VERTICAL);time_col.add(small_label(details,I18n.mark(time_label)),0,Wx::BOTTOM,4)
        input=text(details,'',schedule[time_key]);input.set_min_size([115,38]);input.set_hint('HH:MM');time_col.add(input,0,Wx::EXPAND)
        row.add(theme_col,1,Wx::EXPAND|Wx::RIGHT,8);row.add(time_col,0,Wx::EXPAND);fields.add(row,0,Wx::EXPAND|Wx::ALL,6)
        controls[theme_key]=choice;controls[time_key]=input
      end
      notice=small_label(details,'',@accent,points:9);fields.add(notice,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,8)
      box.add(details,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,6)
      s.add(card,0,Wx::EXPAND|Wx::ALL,8)
      reflow=-> {details.show(header.get_value);card.layout;sc.layout;sc.fit_inside;d.layout;write_debug if @debug_file}
      valid=-> {
        raw={'enabled'=>header.get_value,'dayTheme'=>themes[controls['dayTheme'].get_selection],'nightTheme'=>themes[controls['nightTheme'].get_selection],'dayStart'=>controls['dayStart'].get_value,'nightStart'=>controls['nightStart'].get_value}
        if !raw['enabled']
          raw=@orbis_auto_theme.merge('enabled'=>false) unless AutoTheme.valid_time?(raw['dayStart'])&&AutoTheme.valid_time?(raw['nightStart'])&&raw['dayStart']!=raw['nightStart']
        elsif !AutoTheme.valid_time?(raw['dayStart'])||!AutoTheme.valid_time?(raw['nightStart'])||raw['dayStart']==raw['nightStart']
          notice.set_label(I18n.mark('Informe horários diferentes no formato HH:MM.'));details.layout;return
        end
        normalized=AutoTheme.normalize(raw,themes)
        notice.set_label('')
        persist_auto_theme(normalized,modal:d) if normalized!=@orbis_auto_theme
      }
      header.evt_checkbox(header.get_id){valid.call;reflow.call}
      heading.evt_left_up{|_|header.set_value(!header.get_value);header.set_focus;valid.call;reflow.call}
      %w[dayTheme nightTheme].each{|key|c=controls[key];c.evt_choice(c.get_id){valid.call}}
      %w[dayStart nightStart].each{|key|c=controls[key];c.evt_text(c.get_id){valid.call}}
      @debug_auto_theme_controls=controls.merge('enabled'=>header) if @debug_file
      reflow.call
    end
    def render_appearance_settings(sc,s,d)
      render_auto_theme_settings(sc,s,d)
      before=orbis_appearance(@orbis_manual_appearance);choices={}
      paint=nil;apply_now=nil;tiles=[]
      [['theme',I18n.mark('Tema manual'),THEMES.keys],['accent',WorkspaceNative::I18n.mark('Cor de destaque',"Cor de destaque"),[WorkspaceNative::I18n.mark('Do tema',"Do tema")]+ACCENTS.keys+[WorkspaceNative::I18n.mark('Personalizada',"Personalizada")]],['font',WorkspaceNative::I18n.mark('Fonte',"Fonte"),FONTS.keys+[WorkspaceNative::I18n.mark('Fonte instalada',"Fonte instalada")]],['size',WorkspaceNative::I18n.mark('Tamanho do texto',"Tamanho do texto"),SIZES.keys]].each do |key,label,values|
        s.add(colored_label(sc,label),0,Wx::TOP|Wx::LEFT,10);c=choice_control(sc,Wx::ID_ANY,choices:values);c.set_selection(values.index(before[key])||0);choices[key]=[c,values];s.add(c,0,Wx::EXPAND|Wx::ALL,8)
        next unless key=='theme'
        s.add(small_label(sc,WorkspaceNative::I18n.mark('30 TEMAS · SELECIONE A MINIATURA',"30 TEMAS · SELECIONE A MINIATURA"),@accent,points:8),0,Wx::LEFT|Wx::TOP,10)
        gallery=Wx::ScrolledWindow.new(sc,Wx::ID_ANY,style:Wx::VSCROLL|Wx::BORDER_NONE);gallery.set_background_colour(@bg);gallery.set_scroll_rate(0,12);gallery.set_min_size([-1,@compact_layout ? 240 : 410]);grid=wrap_sizer;gallery.set_sizer(grid)
        THEMES.each_with_index do |(name,colors),i|
          tile=Wx::Panel.new(gallery,Wx::ID_ANY,style:Wx::BORDER_NONE|Wx::FULL_REPAINT_ON_RESIZE)
          tile.set_background_colour(@bg);tile.set_min_size([123,100]);tile.set_cursor(Wx::Cursor.new(Wx::CURSOR_HAND));tile.set_can_focus(true);tile.set_name(WorkspaceNative::I18n.mark("Tema #{name}","Tema {0}"));tile.set_tool_tip(name)
          tile.evt_paint do
            tile.paint do |dc|
              dc.set_background(Wx::Brush.new(@bg));dc.clear
              w=tile.get_client_size.width;h=tile.get_client_size.height;selected=choices['theme'][0].get_selection==i
              bg,sidebar,surface,line,fg=colors.map{|v|Wx::Colour.new(v)}
              acc=Wx::Colour.new(accessible_accent(THEME_ACCENTS[name]||'#83d4c0',colors[0]))
              dc.set_pen(Wx::Pen.new(selected ? @accent : @line,selected ? 2 : 1));dc.set_brush(Wx::Brush.new(bg));dc.draw_rounded_rectangle(4,4,w-8,h-28,5)
              dc.set_pen(Wx::TRANSPARENT_PEN);dc.set_brush(Wx::Brush.new(sidebar));dc.draw_rectangle(9,9,36,h-39)
              dc.set_brush(Wx::Brush.new(acc));dc.draw_rounded_rectangle(13,15,26,7,2)
              3.times{|j|dc.set_brush(Wx::Brush.new(line));dc.draw_rounded_rectangle(13,30+j*12,25-j*3,3,1)}
              dc.set_brush(Wx::Brush.new(surface));dc.draw_rectangle(48,9,w-58,15)
              dc.set_brush(Wx::Brush.new(acc));dc.draw_rounded_rectangle(w-39,13,23,7,2)
              dc.set_brush(Wx::Brush.new(fg));dc.draw_rounded_rectangle(55,15,43,3,1)
              dc.set_brush(Wx::Brush.new(surface));dc.draw_rounded_rectangle(49,31,(w-58)/2-3,h-69,3);dc.draw_rounded_rectangle(51+(w-58)/2,31,(w-58)/2-3,h-69,3)
              dc.set_brush(Wx::Brush.new(line));dc.draw_rounded_rectangle(56,38,(w-78)/2,3,1);dc.draw_rounded_rectangle(57+(w-58)/2,38,(w-78)/2,3,1)
              dc.set_font(Wx::Font.new(9,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,selected ? Wx::FONTWEIGHT_BOLD : Wx::FONTWEIGHT_NORMAL,false,@font_face));dc.set_text_foreground(selected ? @accent : @fg);label=(selected ? '> ' : '')+I18n.render(name).to_s;original=label.dup;label=label[0...-1] while label.size>2&&dc.get_text_extent(label+'…')[0]>w-8;label+='…' if label!=original;tw,th=dc.get_text_extent(label);dc.draw_text(label,[(w-tw)/2,4].max,h-21)
            end
          end
          choose=-> {choices['theme'][0].set_selection(i);choices['accent'][0].set_selection(0);tiles.each(&:refresh);apply_now&.call}
          tile.evt_left_up{|_|choose.call};tile.evt_key_down{|event|if [Wx::K_SPACE,Wx::K_RETURN].include?(event.get_key_code);choose.call;else;event.skip;end}
          tiles<<tile;grid.add(tile,0,Wx::ALL,3)
        end
        s.add(gallery,0,Wx::EXPAND|Wx::ALL,8);gallery.fit_inside
        gallery.evt_size{|event|event.skip;call_after{if native_window_alive?(gallery);gallery.layout;gallery.fit_inside;end}}
        @debug_theme_tiles=tiles if @debug_file
      end
      hex=text(sc,WorkspaceNative::I18n.mark('Cor HEX',"Cor HEX"),before['hex']);s.add(colored_label(sc,WorkspaceNative::I18n.mark('Cor personalizada (#RRGGBB)',"Cor personalizada (#RRGGBB)")),0,Wx::LEFT,10);s.add(hex,0,Wx::EXPAND|Wx::ALL,8)
      preview=Wx::Panel.new(sc);ps=Wx::BoxSizer.new(Wx::VERTICAL);px=Wx::StaticText.new(preview,Wx::ID_ANY,WorkspaceNative::I18n.mark('Seu espaço, do seu jeito.',"Seu espaço, do seu jeito."));sample=Wx::StaticText.new(preview,Wx::ID_ANY,WorkspaceNative::I18n.mark('● Sincronizado    + Nova tarefa',"● Sincronizado    + Nova tarefa"))
      ps.add(px,0,Wx::ALL,8);ps.add(sample,0,Wx::ALL,8);preview.set_sizer(ps);s.add(preview,0,Wx::EXPAND|Wx::ALL,10)
      custom_face=before['customFace'].to_s
      current=-> {orbis_appearance(choices.transform_values{|c,arr|arr[c.get_selection]}.merge('hex'=>hex.get_value,'customFace'=>custom_face))}
      paint=-> {tiles.each(&:refresh);a=current.call;colors=THEMES[a['theme']];preview.set_background_colour(Wx::Colour.new(colors[0]));px.set_foreground_colour(Wx::Colour.new(colors[4]));sample.set_foreground_colour(Wx::Colour.new(accessible_accent(orbis_accent_value(a),colors[0])));px.set_font(Wx::Font.new(SIZES[a['size']]+4,Wx::FONTFAMILY_DEFAULT,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_BOLD,false,orbis_face_name(a)));preview.refresh}
      applying=false
      apply_now=-> {
        next if applying
        applying=true
        begin
          a=current.call
          paint.call
          unless a==orbis_appearance(@orbis_manual_appearance)
            apply_orbis_appearance(a,true);recolor_appearance_modal(d);paint.call
          end
        ensure;applying=false;end
      }
      choices.each do |key,(c,_)|
        c.evt_choice(c.get_id){choices['accent'][0].set_selection(0) if key=='theme';apply_now.call}
      end
      hex.evt_text(hex.get_id){if hex.get_value.match?(/\A#[0-9A-Fa-f]{6}\z/);apply_now.call;else;paint.call;end}

      s.add(button(sc,WorkspaceNative::I18n.mark('Escolher fonte instalada…',"Escolher fonte instalada…")){
        data=Wx::FontData.new;data.set_allow_symbols(false);data.set_initial_font(Wx::Font.new(10,Wx::FONTFAMILY_DEFAULT,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,orbis_face_name(current.call)))
        chooser=Wx::FontDialog.new(d,data);begin;if chooser.show_modal==Wx::ID_OK;custom_face=chooser.get_font_data.get_chosen_font.get_face_name.to_s;control,values=choices['font'];control.set_selection(values.index(WorkspaceNative::I18n.mark('Fonte instalada',"Fonte instalada")));apply_now.call;end;ensure;chooser.destroy;end
      },0,Wx::ALL,8)
      s.add(button(sc,WorkspaceNative::I18n.mark('Restaurar padrão',"Restaurar padrão")){default=orbis_default_appearance;choices.each{|k,(c,arr)|c.set_selection(arr.index(default[k]))};custom_face='';hex.set_value(default['hex']);apply_now.call},0,Wx::ALL,8)
      s.add(small_label(sc,WorkspaceNative::I18n.mark('● Alterações aplicadas e salvas automaticamente.',"● Alterações aplicadas e salvas automaticamente."),@accent,points:8),0,Wx::ALL,10)
      sc.layout;sc.fit_inside;paint.call;call_after{write_debug} if @debug_file
    end
    def appearance_dialog
      return unless allowed_to_change?
      @modal_depth=@modal_depth.to_i+1
      d=Wx::Dialog.new(self,Wx::ID_ANY,WorkspaceNative::I18n.mark('Aparência',"Aparência"),size:[800,760],style:Wx::DEFAULT_DIALOG_STYLE|Wx::RESIZE_BORDER);d.set_background_colour(@bg)
      outer=Wx::BoxSizer.new(Wx::VERTICAL);sc=Wx::ScrolledWindow.new(d,Wx::ID_ANY,style:Wx::VSCROLL|Wx::BORDER_NONE);sc.set_background_colour(@bg);sc.set_scroll_rate(0,14);s=Wx::BoxSizer.new(Wx::VERTICAL);sc.set_sizer(s)
      render_appearance_settings(sc,s,d);outer.add(sc,1,Wx::EXPAND);outer.add(button(d,WorkspaceNative::I18n.mark('Fechar',"Fechar")){d.end_modal(Wx::ID_OK)},0,Wx::ALIGN_RIGHT|Wx::ALL,8);d.set_sizer(outer);sc.fit_inside
      d.evt_char_hook{|event|if event.get_key_code==Wx::K_ESCAPE;d.end_modal(Wx::ID_OK);else;event.skip;end}
      show_workspace_modal(d)
    ensure
      @debug_theme_tiles=nil;d&.destroy;@modal_depth=[@modal_depth.to_i-1,0].max
    end
    def style_storage_warning
      return unless native_window_alive?(@storage_warning_label)
      light=(@bg.red*0.299+@bg.green*0.587+@bg.blue*0.114)>145
      fill=Wx::Colour.new(light ? '#fff3d6' : '#3a3227');ink=Wx::Colour.new(light ? '#714717' : '#f2d59d')
      @storage_warning.set_background_colour(fill);@storage_warning_label.set_background_colour(fill);@storage_warning_label.set_foreground_colour(ink)
      @storage_warning.refresh
      points=9.0*(@orbis_font_size||10)/10.0;f=Wx::Font.new(points.round,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face)
      f.set_fractional_point_size(points) if f.respond_to?(:set_fractional_point_size);@storage_warning_label.set_font(f)
    end
    def update_storage_warning
      return unless @storage_warning
      storage=@state['storage']||@session['storage']||{}
      physical=storage['physicalFreeBytes']
      threshold=storage['warningBytes'].to_f
      low=physical.is_a?(Numeric)&&threshold>0&&physical<threshold
      if low
        @storage_warning_label.set_label(WorkspaceNative::I18n.mark("Atenção: #{fmt_bytes(physical).tr('.',',')} livres no disco do computador. Revise os arquivos armazenados.","Atenção: {0} livres no disco do computador. Revise os arquivos armazenados."))
        @storage_warning.show
      else;@storage_warning.hide;end
      @main.layout
    end
    def refresh_state(force=false)
      return super unless @api.orbis?
      return if @session_revoked||@space.empty?||@busy||@modal_depth.to_i>0
      sp=@space
      async(WorkspaceNative::I18n.mark('Sincronizando…',"Sincronizando…"),-> {@api.request('state',space:sp)},on_error:->(e){handle_poll_error(e)}) do |data|
        next unless @space==sp
        previous=Array(@state['chatChannels']);incoming=Array(data['chatChannels'])
        lost=previous.any?{|c|c['restricted']&&!incoming.any?{|n|n['id']==c['id']}}
        if lost
          @voice&.cancel;@voice=nil;@images.dispose;@images=ImageCache.new(@api,@queue)
          unless incoming.any?{|x|x['id']==@channel}
            @channel='general';@chat_files=[];@chat_draft=''
          end
          set_status_text(WorkspaceNative::I18n.mark('Acesso a uma sala foi alterado.',"Acesso a uma sala foi alterado."))
        end
        recovered=restore_online_access;changed=force||recovered||data['revision']!=@revision||lost
        @state=data;@revision=data['revision'];update_storage_warning;set_status_text(WorkspaceNative::I18n.mark('● Sincronizado',"● Sincronizado"));refresh_sidebar_summary
        if changed
          @orbis_report=nil;@orbis_report_error=nil
          if !lost&&resize_in_progress?
            @deferred_resize_refresh=true
          elsif lost||(!@canvas_drag&&!@drag&&!@voice&&@modal_depth.to_i==0)
            preserve=preserve_note_editor?
            @note_list_refresh&.call if preserve
            refresh_tools(except:preserve ? ['notes'] : [],all:lost)
          end
          refresh_branding
        end
        write_debug if @debug_file
        if changed||@orbis_members.empty?
          async(WorkspaceNative::I18n.mark('Consultando equipe…',"Consultando equipe…"),-> {@api.request('team_members',space:sp)},on_error:->(e){if e.is_a?(WorkspaceApi::Error)&&e.status==401;handle_poll_error(e);else;set_status_text(WorkspaceNative::I18n.mark('● Sincronizado',"● Sincronizado"));end}) do |r|
            next unless sp==@space
            @orbis_members=Array(r['members'])
            refresh_one_tool('team');set_status_text(WorkspaceNative::I18n.mark('● Sincronizado',"● Sincronizado"))
          end
        end
      end
    end
    def switch_space(id)
      return super unless @api.orbis?
      return if @space==id
      old=@space;super
      if old!=@space
        @chat_draft='';@chat_files=[];@orbis_members=[];@orbis_report=nil;@orbis_report_error=nil
        refresh_branding
      end
    end
    def add_sidebar_controls(s)
      super
      return unless @api&.orbis?
      @brand_panel=Wx::Panel.new(@sidebar);@brand_panel.set_background_colour(@surface);@brand_panel.set_sizer(Wx::BoxSizer.new(Wx::VERTICAL))
      s.add(@brand_panel,0,Wx::EXPAND|Wx::ALL,5);@brand_panel.hide
    end
    def refresh_branding
      return unless @api.orbis?&&@brand_panel
      branding=@state['branding']||{};name=branding['name'].to_s.strip;f=item('files',branding['logoFileId'])
      key=[@space,name,f&&f['sha256']]
      # Brand replaces the original wordmark/mark instead of duplicating it.
      @brand_panel.hide
      if native_window_alive?(@sidebar_wordmark)
        title=name.empty? ? WorkspaceNative::I18n.mark('Orbis',"Orbis") : name
        font=@sidebar_wordmark.get_font;points=@compact_layout ? 11.25 : (title.length>10 ? 13.0 : 17.25);font.set_fractional_point_size(points) if font.respond_to?(:set_fractional_point_size);@sidebar_wordmark.set_font(font)
        while !name.empty?&&@sidebar_wordmark.get_text_extent(title).width>155&&points>10.0;points-=0.75;font.set_fractional_point_size(points) if font.respond_to?(:set_fractional_point_size);@sidebar_wordmark.set_font(font);end
        label=title
        while label.length>2&&@sidebar_wordmark.get_text_extent(label).width>155;label=label.delete_suffix('…')[0...-1]+'…';end
        @sidebar_wordmark.set_label(label);@sidebar_wordmark.set_tool_tip(title)
      end
      @sidebar_subtitle.set_label(name.empty? ? WorkspaceNative::I18n.mark('WORKSPACE / LOCAL',"WORKSPACE / LOCAL") : WorkspaceNative::I18n.mark('WORKSPACE / EQUIPE',"WORKSPACE / EQUIPE")) if native_window_alive?(@sidebar_subtitle)
      if native_window_alive?(@sidebar_brand_bitmap)
        @sidebar_brand_source_bitmap=@sidebar_default_bitmap;@sidebar_brand_bitmap.set_bitmap(@sidebar_default_bitmap) if @sidebar_default_bitmap
        if f&&f['deletedAt'].to_s.empty?&&%w[image/png image/jpeg image/webp].include?(f['mime'])
          img=@images.lookup(@space,f){refresh_branding if @space==key[0]&&(@state['branding']||{})['logoFileId']==f['id']}
          if img
            ratio=[42.0/img.get_width,42.0/img.get_height].min
            sw=(img.get_width*ratio).round.clamp(1,42);sh=(img.get_height*ratio).round.clamp(1,42)
            bm=Wx::Bitmap.new(45,45)
            Wx::MemoryDC.draw_on(bm){|dc|dc.set_background(Wx::Brush.new(@sidebar_bg));dc.clear;dc.draw_bitmap(Wx::Bitmap.new(img.scale(sw,sh)),(45-sw)/2,(45-sh)/2,true)}
            @sidebar_brand_source_bitmap=bm;@sidebar_brand_bitmap.set_bitmap(bm)
          end
        end
      end
      apply_sidebar_logo_size;@sidebar.layout;@rail_logo_source=nil;@rail_logo_bitmap_cache=nil;@rail_logo.refresh if native_window_alive?(@rail_logo);update_crumb
      write_debug if @debug_file
    end
    def update_crumb
      super
      name=@state&.dig('branding','name').to_s
      @crumb&.set_label("#{name} · #{active_space_name} / #{I18n.render(LABELS[@layout_model.focused])}") unless name.empty?
    end
    def brand_dialog
      return unless @is_owner&&!@space.empty?
      current=@state['branding']||{};files=rows('files').select{|f|%w[image/png image/jpeg image/webp].include?(f['mime'])&&f['bytes'].to_i<=2*1024*1024&&(f['channelId']||'general')=='general'}
      labels=[WorkspaceNative::I18n.mark('Sem logo',"Sem logo"),WorkspaceNative::I18n.mark('Enviar novo logo…',"Enviar novo logo…")]+files.map{|f|"#{f['filename']} · #{f['id'][0,6]}"}
      initial=files.index{|f|f['id']==current['logoFileId']}
      result=form(WorkspaceNative::I18n.mark('Identidade da empresa',"Identidade da empresa"),[['name',WorkspaceNative::I18n.mark('Nome da empresa',"Nome da empresa"),current['name']||'',''],['logo',WorkspaceNative::I18n.mark('Logo (PNG/JPEG/WebP até 2 MiB, máx. 2048 px)',"Logo (PNG/JPEG/WebP até 2 MiB, máx. 2048 px)"),initial ? labels[initial+2] : labels[0],labels]])
      return unless result
      logo='';path=nil
      if result['logo']==labels[1];path=pick_files.first;return unless path;raise WorkspaceNative::I18n.mark('Escolha uma imagem PNG/JPEG/WebP de até 2 MiB.',"Escolha uma imagem PNG/JPEG/WebP de até 2 MiB.") unless %w[.png .jpg .jpeg .webp].include?(File.extname(path).downcase)&&File.size(path)<=2*1024*1024
      elsif result['logo']!=labels[0];logo=files[labels.index(result['logo'])-2]['id'];end
      sp=@space
      async(WorkspaceNative::I18n.mark('Salvando identidade…',"Salvando identidade…"),-> {logo=@api.upload(sp,path)['id'] if path;@api.request('workspace_branding',space:sp,body:{'name'=>result['name'],'logoFileId'=>logo})}){refresh_state(true)}
    end
    def profile
      return super unless @api.orbis?
      current=@session['profile']||{};has_photo=AvatarPhoto.valid_encoded?(current['avatarImage'])
      keep=has_photo ? WorkspaceNative::I18n.mark('Manter foto atual',"Manter foto atual") : WorkspaceNative::I18n.mark('Usar iniciais / símbolo',"Usar iniciais / símbolo")
      photo_options=[keep,WorkspaceNative::I18n.mark('Escolher foto do dispositivo…',"Escolher foto do dispositivo…")];photo_options<<WorkspaceNative::I18n.mark('Remover foto (usar símbolo)',"Remover foto (usar símbolo)") if has_photo
      f=form(WorkspaceNative::I18n.mark('Meu perfil',"Meu perfil"),[['name',WorkspaceNative::I18n.mark('Nome',"Nome"),current['name']||'',''],['position',WorkspaceNative::I18n.mark('Cargo (informativo)',"Cargo (informativo)"),current['position']||'',''],['company',WorkspaceNative::I18n.mark('Empresa',"Empresa"),current['company']||'',''],['avatar',WorkspaceNative::I18n.mark('Avatar alternativo',"Avatar alternativo"),AVATARS.fetch(current['avatar']||'initials',WorkspaceNative::I18n.mark('Iniciais',"Iniciais")),AVATARS.values],['photo',WorkspaceNative::I18n.mark('Foto de perfil',"Foto de perfil"),keep,photo_options]])
      return unless f
      f['avatar']=AVATARS.key(f['avatar'])||'initials'
      case f.delete('photo')
      when WorkspaceNative::I18n.mark('Escolher foto do dispositivo…',"Escolher foto do dispositivo…")
        path=pick_files.first;return unless path
        begin
          encoded=AvatarPhoto.encode_file(path)
          return unless confirm_avatar_photo(encoded)
          f['avatarImage']=encoded
        rescue StandardError=>e
          Wx.message_box(e.message,@brand,Wx::OK|Wx::ICON_WARNING,self);return
        end
      when WorkspaceNative::I18n.mark('Remover foto (usar símbolo)',"Remover foto (usar símbolo)")
        f['avatarImage']=''
      end
      async(WorkspaceNative::I18n.mark('Salvando perfil…',"Salvando perfil…"),-> {@api.request('profile_update',body:f)}){|r|@session['profile']=r['profile'];refresh_sidebar_summary;refresh_state(true)}
    end
    def confirm_avatar_photo(encoded)
      d=Wx::Dialog.new(self,Wx::ID_ANY,WorkspaceNative::I18n.mark('Prévia da foto',"Prévia da foto"),size:[320,290]);d.set_background_colour(@bg);s=Wx::BoxSizer.new(Wx::VERTICAL);d.set_sizer(s)
      photo=AvatarPhoto.bitmap(encoded,128);return false unless photo
      s.add(Wx::StaticBitmap.new(d,Wx::ID_ANY,photo),0,Wx::ALIGN_CENTER_HORIZONTAL|Wx::ALL,14)
      label=small_label(d,WorkspaceNative::I18n.mark('O avatar aparecerá em formato circular. A miniatura é enviada sem os metadados do original.',"O avatar aparecerá em formato circular. A miniatura é enviada sem os metadados do original."));label.wrap(270);s.add(label,0,Wx::EXPAND|Wx::ALL,10)
      s.add(button(d,WorkspaceNative::I18n.mark('Usar esta foto',"Usar esta foto")){d.end_modal(Wx::ID_OK)},0,Wx::ALIGN_CENTER_HORIZONTAL|Wx::ALL,6);s.add(button(d,WorkspaceNative::I18n.mark('Cancelar',"Cancelar")){d.end_modal(Wx::ID_CANCEL)},0,Wx::ALIGN_CENTER_HORIZONTAL|Wx::ALL,6)
      d.center_on_parent;@modal_depth+=1;d.call_after{write_debug if @debug_file};show_workspace_modal(d)==Wx::ID_OK
    ensure
      @modal_depth=[@modal_depth-1,0].max if d;d&.destroy
    end
    def avatar_photo_bitmap(person,size)
      return nil unless @api.orbis?&&AvatarPhoto.valid_encoded?(person['avatarImage'])
      @avatar_photo_cache||={};key=[person['avatarImage'],size]
      @avatar_photo_cache.shift if @avatar_photo_cache.size>=32&&!@avatar_photo_cache.key?(key)
      @avatar_photo_cache[key] ||= AvatarPhoto.bitmap(person['avatarImage'],size)
    end
    def token_dialog(title,code,desc)
      d=Wx::Dialog.new(self,Wx::ID_ANY,title,size:[530,590]);d.set_background_colour(@bg);s=Wx::BoxSizer.new(Wx::VERTICAL)
      intro=colored_label(d,desc);intro.wrap(460);s.add(intro,0,Wx::EXPAND|Wx::ALL,10)
      begin
        matrix=PairingQR.encode(code);factor=matrix.size>60 ? 3 : 4;n=(matrix.size+8)*factor
        qr=Wx::Panel.new(d);qr.set_min_size([n,n]);qr.set_background_colour(Wx::Colour.new(WorkspaceNative::I18n.mark('#ffffff',"#ffffff")))
        qr.evt_paint do
          qr.paint do |dc|
            dc.set_background(Wx::Brush.new(Wx::Colour.new(WorkspaceNative::I18n.mark('#ffffff',"#ffffff"))));dc.clear;dc.set_brush(Wx::Brush.new(Wx::Colour.new('#000000')));dc.set_pen(Wx::Pen.new(Wx::Colour.new('#000000'),1,Wx::PenStyle::PENSTYLE_TRANSPARENT))
            matrix.each_with_index{|r,y|r.each_with_index{|dark,x|dc.draw_rectangle((x+4)*factor,(y+4)*factor,factor,factor) if dark}}
          end
        end
        s.add(qr,0,Wx::ALIGN_CENTER_HORIZONTAL|Wx::ALL,8)
      rescue ArgumentError
      end
      control=text(d,WorkspaceNative::I18n.mark('Código',"Código"),code,multi:true);control.set_editable(false);s.add(control,1,Wx::EXPAND|Wx::ALL,8)
      s.add(button(d,WorkspaceNative::I18n.mark('Copiar código',"Copiar código")){Wx::Clipboard.open{|cb|cb.set_data(Wx::TextDataObject.new(code))};set_status_text(WorkspaceNative::I18n.mark('Código copiado.',"Código copiado."))},0,Wx::ALL,8)
      s.add(d.create_button_sizer(Wx::CLOSE),0,Wx::EXPAND|Wx::ALL,8);d.set_sizer(s);d.show_modal
    ensure
      d&.destroy
    end
    def invite_member
      return unless @is_owner&&@api.owner_host&&!@space.empty?
      f=form(WorkspaceNative::I18n.mark('Convidar membro',"Convidar membro"),[['label',WorkspaceNative::I18n.mark('Nome da pessoa',"Nome da pessoa"),'',''],['role',WorkspaceNative::I18n.mark('Permissão',"Permissão"),'write',%w[write read]]]);return unless f
      sp=@space
      async(WorkspaceNative::I18n.mark('Criando convite…',"Criando convite…"),-> {
        local=@api.local('/orbis/local');code=Array(local['pairingCodes']).map{|x|x['code']}.find{|x|x.to_s.match?(/\Aorbis1\|[^|]+\|[0-9a-f]{64}\|[A-Za-z0-9_-]{32,160}\z/)}
        raise WorkspaceNative::I18n.mark('Nenhuma rede privada disponível. Conecte o computador e reabra o Orbis.',"Nenhuma rede privada disponível. Conecte o computador e reabra o Orbis.") unless code
        r=@api.request('space_token',body:f.merge('spaceId'=>sp));parts=code.split('|');parts[-1]=r.fetch('token');parts.join('|')
      }){|code|token_dialog(WorkspaceNative::I18n.mark('Convite individual',"Convite individual"),code,WorkspaceNative::I18n.mark('Envie somente a esta pessoa. O convite dá acesso apenas ao espaço escolhido; use na mesma rede privada.',"Envie somente a esta pessoa. O convite dá acesso apenas ao espaço escolhido; use na mesma rede privada."));refresh_state(true)}
    end
    def native_avatar(parent,person,size=42)
      avatar=Wx::Panel.new(parent);avatar.set_min_size([size,size]);avatar.set_background_colour(@surface)
      avatar.evt_paint do
        avatar.paint do |dc|
          dc.set_background(Wx::Brush.new(parent.get_background_colour));dc.clear
          photo=avatar_photo_bitmap(person,size-4)
          if photo;dc.draw_bitmap(photo,2,2,true);next;end
          dc.set_pen(Wx::Pen.new(@accent));dc.set_brush(Wx::Brush.new(@surface));dc.draw_circle(size/2,size/2,size/2-2)
          name=person['name'].to_s;v=person['avatar']=='initials'||person['avatar'].to_s.empty? ? name.split.first(2).map{|w|w[0]}.join.upcase : AVATARS.fetch(person['avatar'],'?');v='?' if v.empty?
          dc.set_font(get_font);dc.set_text_foreground(@accent);w,h=dc.get_text_extent(v);dc.draw_text(v,(size-w)/2,(size-h)/2)
        end
      end
      avatar
    end
    def role_name(value)
      {'owner'=>WorkspaceNative::I18n.mark('Proprietário',"Proprietário"),'write'=>WorkspaceNative::I18n.mark('Leitura e edição',"Leitura e edição"),'read'=>WorkspaceNative::I18n.mark('Somente leitura',"Somente leitura"),'unassigned'=>WorkspaceNative::I18n.mark('Sem responsável',"Sem responsável")}.fetch(value.to_s,value.to_s)
    end
    def team(p,s)
      return super unless @api.orbis?
      actions=[[WorkspaceNative::I18n.mark('Meu perfil',"Meu perfil"),true,-> {profile}]]
      actions<<[WorkspaceNative::I18n.mark('Identidade da empresa',"Identidade da empresa"),true,-> {brand_dialog}] if @is_owner&&@write
      if @api.owner_host
        actions+= [[WorkspaceNative::I18n.mark('+ Criar equipe',"+ Criar equipe"),@is_owner,-> {new_space('team')},{primary:false}],[WorkspaceNative::I18n.mark('+ Convidar',"+ Convidar"),@is_owner,-> {invite_member}],[WorkspaceNative::I18n.mark('Participar de uma equipe',"Participar de uma equipe"),true,-> {join_team},{primary:false}]]
        if @orbis_local_config&&@orbis_local_config['teamSaved'];actions+= [[WorkspaceNative::I18n.mark('Reabrir equipe salva',"Reabrir equipe salva"),true,-> {rejoin_saved_team},{primary:false}],[WorkspaceNative::I18n.mark('Desconectar equipe salva',"Desconectar equipe salva"),true,-> {disconnect_saved_team},{primary:false}]];end
      else;actions<<[WorkspaceNative::I18n.mark('Voltar ao meu workspace',"Voltar ao meu workspace"),true,-> {return_local_workspace},{primary:false}];end
      toolbar(p,s,actions);sc,v=scroll_rows(p,s)
      me=@session['profile']||{};roster=@orbis_members;active=roster.count{|m|m['active']!=false}
      summary=bordered_card(sc);hs=Wx::BoxSizer.new(Wx::HORIZONTAL);summary.set_sizer(hs);hs.add(native_avatar(summary,me),0,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,16);hs.add(small_label(summary,me['name'].to_s),0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,8)
      labels=Wx::BoxSizer.new(Wx::VERTICAL);labels.add(colored_label(summary,active_space_name),0,Wx::BOTTOM,5);labels.add(small_label(summary,WorkspaceNative::I18n.mark("#{active} membro(s) ativo(s) · #{role_name(@session['role'])}","{0} membro(s) ativo(s) · {1}")),0);hs.add(labels,1,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,7);hs.add(task_tag(summary,@api.owner_host ? WorkspaceNative::I18n.mark('Rede local',"Rede local") : WorkspaceNative::I18n.mark('Equipe conectada',"Equipe conectada")),0,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,15)
      v.add(summary,0,Wx::EXPAND|Wx::BOTTOM,12)
      section_heading(sc,v,WorkspaceNative::I18n.mark('Membros',"Membros"),WorkspaceNative::I18n.mark('Atualizar',"Atualizar")){refresh_state(true)}
      if roster.empty?;v.add(small_label(sc,WorkspaceNative::I18n.mark('Nenhum membro carregado. A lista será atualizada com a conexão.',"Nenhum membro carregado. A lista será atualizada com a conexão.")),0,Wx::ALL,12);end
      roster.each do |m|
        card=bordered_card(sc);row=Wx::BoxSizer.new(Wx::HORIZONTAL);card.set_sizer(row);row.add(native_avatar(card,m),0,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,16)
        stack=Wx::BoxSizer.new(Wx::VERTICAL);name=m['name'].to_s+(m['id']==me['id'] ? WorkspaceNative::I18n.mark(' (você)'," (você)") : '');stack.add(colored_label(card,name),0,Wx::BOTTOM,6)
        count=rows('tasks').count{|t|t['assigneeId']==m['id']&&t['status']!='done'};meta=[m['position'],m['company'],role_name(m['role']),m['active']==false ? WorkspaceNative::I18n.mark('Acesso revogado',"Acesso revogado") : (m['configured']==false ? WorkspaceNative::I18n.mark('Convite aguardando perfil',"Convite aguardando perfil") : WorkspaceNative::I18n.mark('Ativo',"Ativo")),WorkspaceNative::I18n.mark("#{count} tarefa(s) aberta(s)","{0} tarefa(s) aberta(s)")].compact.reject(&:empty?).join(' · ')
        label=small_label(card,meta);label.wrap([tool_width('team')-220,150].max);stack.add(label,0,Wx::EXPAND);row.add(stack,1,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,6)
        if @is_owner&&m['active']!=false&&m['role']!='owner'
          row.add(button(card,WorkspaceNative::I18n.mark('Revogar acesso',"Revogar acesso")){if confirm(WorkspaceNative::I18n.mark("Revogar #{m['name']}? O histórico de atribuições será mantido.","Revogar {0}? O histórico de atribuições será mantido."));async(WorkspaceNative::I18n.mark('Revogando…',"Revogando…"),-> {@api.request('space_token_revoke',body:{'id'=>m['id']})}){refresh_state(true)};end},0,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,12)
        end
        v.add(card,0,Wx::EXPAND|Wx::BOTTOM,12)
      end
      connection=bordered_card(sc);cs=Wx::BoxSizer.new(Wx::VERTICAL);connection.set_sizer(cs);cs.add(colored_label(connection,WorkspaceNative::I18n.mark('Conexão da equipe',"Conexão da equipe")),0,Wx::ALL,14);l=small_label(connection,WorkspaceNative::I18n.mark('O computador anfitrião armazena e sincroniza os dados. A equipe não precisa de conta externa, mas todos precisam ter acesso à rede privada do anfitrião. Códigos individuais podem ser revogados.',"O computador anfitrião armazena e sincroniza os dados. A equipe não precisa de conta externa, mas todos precisam ter acesso à rede privada do anfitrião. Códigos individuais podem ser revogados."));l.wrap([tool_width('team')-100,150].max);cs.add(l,0,Wx::EXPAND|Wx::ALL,14);v.add(connection,0,Wx::EXPAND);sc.fit_inside
    end
    def mutate(entity,item,operation='upsert',&finished)
      if @api.orbis?&&entity=='task'&&operation=='upsert'&&item['status']
        columns=Array(@state['kanbanColumns']);column=columns.find{|c|c['id']==item['kanbanColumnId']}
        if column&&column['kind']!=item['status']
          dest=columns.find{|c|c['id']==item['status']&&c['kind']==item['status']}||columns.find{|c|c['kind']==item['status']}
          item=item.merge('kanbanColumnId'=>dest['id']) if dest
        end
      end
      super(entity,item,operation,&finished)
    end
    def edit_task(t=nil)
      return super unless @api.orbis?
      return unless @write
      t||={'id'=>uid,'title'=>'','description'=>'','priority'=>'normal','status'=>'todo','recurrence'=>'none','dueDate'=>'','startDate'=>'','dueTime'=>'','startTime'=>'','project'=>'','noteId'=>'','parentId'=>''}
      cols=Array(@state['kanbanColumns']);cols=WorkspaceFrame::TASK_STATUS.map{|id,title|{'id'=>id,'title'=>title,'kind'=>id}} if cols.empty?
      colnames=distinct_choice_labels(cols){|c|"#{c['title']} · #{WorkspaceFrame::TASK_STATUS[c['kind']]||c['kind']}"};ci=cols.index{|c|c['id']==t['kanbanColumnId']}||cols.index{|c|c['id']==t['status']}||cols.index{|c|c['kind']==t['status']}||0
      people=@orbis_members.select{|m|m['active']&&%w[owner write].include?(m['role'])};old=@orbis_members.find{|m|m['id']==t['assigneeId']}
      if !t['assigneeId'].to_s.empty?&&!people.any?{|m|m['id']==t['assigneeId']}
        previous=old||{'id'=>t['assigneeId'],'name'=>t['assigneeName'],'avatar'=>t['assigneeAvatar']}
        name=previous['name'].to_s.empty? ? WorkspaceNative::I18n.mark('Membro',"Membro") : previous['name'].to_s
        people<<previous.merge('name'=>name+WorkspaceNative::I18n.mark(' (inativo)'," (inativo)"))
      end
      labels=[WorkspaceNative::I18n.mark('Sem responsável',"Sem responsável")]+distinct_choice_labels(people,reserved:[WorkspaceNative::I18n.mark('Sem responsável',"Sem responsável")]){|m|m['name']}
      assignee=people.index{|m|m['id']==t['assigneeId']}
      notes=rows('notes');notenames=[WorkspaceNative::I18n.mark('Sem nota',"Sem nota")]+distinct_choice_labels(notes,reserved:[WorkspaceNative::I18n.mark('Sem nota',"Sem nota")]){|n|n['title']};ni=notes.index{|n|n['id']==t['noteId']}
      parent_rows=rows('tasks').reject{|r|r['id']==t['id']||r['parentId']==t['id']};parents={WorkspaceNative::I18n.mark('Sem tarefa-pai',"Sem tarefa-pai")=>''}.merge(distinct_choice_labels(parent_rows,reserved:[WorkspaceNative::I18n.mark('Sem tarefa-pai',"Sem tarefa-pai")]){|r|r['title']}.zip(parent_rows.map{|r|r['id']}).to_h)
      fields=[['title',WorkspaceNative::I18n.mark('Título',"Título"),t['title'],''],['description',WorkspaceNative::I18n.mark('Descrição',"Descrição"),t['description'],:multi],['priority',WorkspaceNative::I18n.mark('Prioridade',"Prioridade"),WorkspaceFrame::PRIORITIES[t['priority']]||WorkspaceNative::I18n.mark('Normal',"Normal"),WorkspaceFrame::PRIORITIES.values],['column',WorkspaceNative::I18n.mark('Coluna do Kanban',"Coluna do Kanban"),colnames[ci],colnames],['assignee',WorkspaceNative::I18n.mark('Responsável',"Responsável"),assignee ? labels[assignee+1] : labels[0],labels],['startDate',WorkspaceNative::I18n.mark('Início',"Início"),t['startDate'],:date],['startTime',WorkspaceNative::I18n.mark('Hora de início',"Hora de início"),t['startTime'],:time],['dueDate',WorkspaceNative::I18n.mark('Prazo',"Prazo"),t['dueDate'],:date],['dueTime',WorkspaceNative::I18n.mark('Hora do prazo',"Hora do prazo"),t['dueTime'],:time],['recurrence',WorkspaceNative::I18n.mark('Repetição',"Repetição"),t['recurrence']||'none',WorkspaceFrame::RECURRENCES],['project',WorkspaceNative::I18n.mark('Projeto',"Projeto"),t['project'],''],['note',WorkspaceNative::I18n.mark('Nota vinculada',"Nota vinculada"),ni ? notenames[ni+1] : notenames[0],notenames],['parentId',WorkspaceNative::I18n.mark('Tarefa pai',"Tarefa pai"),parents.key(t['parentId'])||WorkspaceNative::I18n.mark('Sem tarefa-pai',"Sem tarefa-pai"),parents.keys]]
      existing=!!item('tasks',t['id']);f=form(existing ? WorkspaceNative::I18n.mark('Editar tarefa',"Editar tarefa") : WorkspaceNative::I18n.mark('Nova tarefa',"Nova tarefa"),fields,task_people:existing ? t : nil,delete_action:existing ? -> {mutate('task',{'id'=>t['id']},'delete')} : nil,subtask_action:existing ? -> {edit_task({'id'=>uid,'title'=>'','description'=>'','status'=>'todo','priority'=>'normal','recurrence'=>'none','project'=>t['project'].to_s,'parentId'=>t['id']})} : nil);return unless f
      f['priority']=WorkspaceFrame::PRIORITIES.key(f['priority']);f['parentId']=parents[f['parentId']]
      col=cols[colnames.index(f.delete('column'))];i=labels.index(f.delete('assignee'));n=notenames.index(f.delete('note'))
      f['kanbanColumnId']=col['id'];f['status']=col['kind'];f['assigneeId']=i==0 ? '' : people[i-1]['id'];f['noteId']=n==0 ? '' : notes[n-1]['id']
      updated=t.merge(f);updated['order']=next_task_order if updated['order'].nil?;f['status']=='done'&&t['status']!='done' ? action('task_complete',{'id'=>t['id'],'item'=>updated}) : mutate('task',updated)
    end
    def edit_columns(cols)
      return super unless @api.orbis?
      return unless @is_owner && @write && !@offline
      original=Marshal.load(Marshal.dump(cols));draft=Marshal.load(Marshal.dump(cols));moves={}
      kinds=WorkspaceFrame::TASK_STATUS
      # Match the server's taskCurrentColumn, including soft-deleted cards.
      card_ids=Array(@state['tasks']).map do |t|
        kind=t['status']||'todo'
        (original.find{|c|c['id']==t['kanbanColumnId']&&c['kind']==kind}||original.find{|c|c['id']==kind&&c['kind']==kind}||original.find{|c|c['kind']==kind})&.fetch('id')
      end
      @modal_depth=@modal_depth.to_i+1
      d=Wx::Dialog.new(self,Wx::ID_ANY,WorkspaceNative::I18n.mark('Configurar colunas',"Configurar colunas"),size:[660,810],style:Wx::DEFAULT_DIALOG_STYLE|Wx::RESIZE_BORDER)
      d.set_min_size([460,450]);d.set_background_colour(@bg);outer=Wx::BoxSizer.new(Wx::VERTICAL)
      outer.add(small_label(d,WorkspaceNative::I18n.mark('ORBIS / KANBAN',"ORBIS / KANBAN"),@accent,points:8),0,Wx::LEFT|Wx::TOP,20)
      outer.add(tracked_label(d,WorkspaceNative::I18n.mark('Configurar colunas',"Configurar colunas"),26,tracking:-0.035,height:42),0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,20)
      sc=Wx::ScrolledWindow.new(d,Wx::ID_ANY,style:Wx::VSCROLL|Wx::BORDER_NONE);sc.set_background_colour(@bg);sc.set_scroll_rate(0,12);ss=Wx::BoxSizer.new(Wx::VERTICAL);sc.set_sizer(ss)
      notice=small_label(sc,WorkspaceNative::I18n.mark('Personalize os nomes e a ordem do quadro. A categoria define o ciclo da tarefa (a fazer, em andamento, concluído). Remover uma coluna move seus cartões, sem concluir tarefas por acidente.',"Personalize os nomes e a ordem do quadro. A categoria define o ciclo da tarefa (a fazer, em andamento, concluído). Remover uma coluna move seus cartões, sem concluir tarefas por acidente."))
      notice.wrap(570);ss.add(notice,0,Wx::EXPAND|Wx::ALL,12)
      list=Wx::BoxSizer.new(Wx::VERTICAL);ss.add(list,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,10)
      new_card=bordered_card(sc);ns=Wx::BoxSizer.new(Wx::VERTICAL);new_card.set_sizer(ns)
      ns.add(colored_label(new_card,WorkspaceNative::I18n.mark('Nova coluna',"Nova coluna"),large:true),0,Wx::ALL,10)
      ns.add(small_label(new_card,WorkspaceNative::I18n.mark('Nome da nova coluna',"Nome da nova coluna"),@fg),0,Wx::LEFT|Wx::RIGHT,10)
      new_title=text(new_card,WorkspaceNative::I18n.mark('Nome da nova coluna',"Nome da nova coluna"));new_title.set_max_length(160);new_title.set_hint(WorkspaceNative::I18n.mark('Ex.: Backlog, Sprint ou Revisão',"Ex.: Backlog, Sprint ou Revisão"))
      ns.add(new_title,0,Wx::EXPAND|Wx::ALL,10)
      ns.add(small_label(new_card,WorkspaceNative::I18n.mark('Categoria',"Categoria"),@fg),0,Wx::LEFT|Wx::RIGHT,10)
      new_kind=choice_control(new_card,Wx::ID_ANY,choices:kinds.values);ns.add(new_kind,0,Wx::EXPAND|Wx::ALL,10)
      error=small_label(d,'',@fg);error.hide
      show_error=->(msg){error.set_label(msg);error.wrap([d.get_client_size.width-36,200].max);error.show;d.layout;write_debug if @debug_file}
      redraw=nil;dest_controls={};row_debug={}
      update_dest_names=-> {
        dest_controls.each_value do |control,same|
          selected=control.get_selection;control.clear
          distinct_choice_labels(same){|c|c['title']}.each{|label|control.append(label)}
          control.set_selection(selected.clamp(0,same.size-1))
        end
      }
      redraw=-> {
        next unless native_window_alive?(sc)
        origin=sc.get_view_start;list.clear(true);dest_controls.clear;row_debug.clear
        draft.each_with_index do |c,index|
          card=bordered_card(sc);cs=Wx::BoxSizer.new(Wx::VERTICAL);card.set_sizer(cs)
          cs.add(small_label(card,WorkspaceNative::I18n.mark('Nome da coluna',"Nome da coluna"),@fg),0,Wx::TOP|Wx::LEFT,10)
          name=text(card,WorkspaceNative::I18n.mark('Nome da coluna',"Nome da coluna"),c['title']);name.set_max_length(160);cs.add(name,0,Wx::EXPAND|Wx::ALL,10)
          name.evt_text(name.get_id){c['title']=name.get_value;update_dest_names.call}
          meta=Wx::BoxSizer.new(Wx::HORIZONTAL);meta.add(task_tag(card,kinds[c['kind']]),0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,10)
          count=card_ids.count{|id|(moves[id]||id)==c['id']}
          meta.add(small_label(card,WorkspaceNative::I18n.mark("#{count} cartão(ões)","{0} cartão(ões)")),0,Wx::ALIGN_CENTER_VERTICAL);meta.add_stretch_spacer
          up=button(card,'↑',enabled:index>0){draft[index-1],draft[index]=draft[index],draft[index-1];call_after{redraw.call}}
          down=button(card,'↓',enabled:index<draft.size-1){draft[index],draft[index+1]=draft[index+1],draft[index];call_after{redraw.call}}
          meta.add(up,0,Wx::RIGHT,6);meta.add(down,0);cs.add(meta,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,10)
          same=draft.reject{|x|x['id']==c['id']||x['kind']!=c['kind']}
          dest=nil
          if same.empty?
            cs.add(small_label(card,WorkspaceNative::I18n.mark('Mantenha ao menos uma coluna nesta categoria.',"Mantenha ao menos uma coluna nesta categoria.")),0,Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,10)
          else
            cs.add(small_label(card,WorkspaceNative::I18n.mark('Mover cartões para, ao remover',"Mover cartões para, ao remover"),@fg),0,Wx::LEFT|Wx::RIGHT,10)
            dest=choice_control(card,Wx::ID_ANY,choices:distinct_choice_labels(same){|x|x['title']});dest.set_min_size([100,38]);cs.add(dest,0,Wx::EXPAND|Wx::ALL,10)
            dest_controls[c['id']]=[dest,same]
          end
          remove=button(card,WorkspaceNative::I18n.mark('Remover',"Remover"),enabled:!same.empty?) do
            next if same.empty?||@offline||@session_revoked
            replacement=same[dest.get_selection];next unless replacement&&draft.include?(replacement)
            next if count>0&&!confirm(WorkspaceNative::I18n.mark("Mover #{count} cartão(ões) de #{c['title']} para #{replacement['title']} e remover a coluna?","Mover {0} cartão(ões) de {1} para {2} e remover a coluna?"))
            next if @session_revoked||!native_window_alive?(d)
            moves.transform_values!{|id|id==c['id'] ? replacement['id'] : id}
            moves[c['id']]=replacement['id'] if original.any?{|x|x['id']==c['id']}
            draft.delete(c);call_after{redraw.call}
          end
          cs.add(remove,0,Wx::ALL,10);list.add(card,0,Wx::EXPAND|Wx::BOTTOM,10)
          row_debug[c['id']]={name:name,up:up,down:down,remove:remove,dest:dest,count:count,kind:c['kind']}
        end
        sc.layout;sc.fit_inside;sc.scroll(0,origin.respond_to?(:y) ? origin.y : origin[1]);d.layout
        call_after{write_debug} if @debug_file
      }
      add=button(new_card,WorkspaceNative::I18n.mark('Adicionar coluna',"Adicionar coluna")) do
        title=new_title.get_value.strip
        if title.empty?;show_error.call(WorkspaceNative::I18n.mark('Informe o nome da nova coluna.',"Informe o nome da nova coluna."))
        elsif draft.length>=60;show_error.call(WorkspaceNative::I18n.mark('Limite de 60 colunas.',"Limite de 60 colunas."))
        else
          draft<<{'id'=>uid,'title'=>title,'kind'=>kinds.keys[new_kind.get_selection]};new_title.set_value('');error.hide;call_after{redraw.call}
        end
      end
      ns.add(add,0,Wx::ALL,10);ss.add(new_card,0,Wx::EXPAND|Wx::ALL,10)
      outer.add(sc,1,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,10);outer.add(error,0,Wx::EXPAND|Wx::ALL,10)
      actions=Wx::BoxSizer.new(Wx::HORIZONTAL);actions.add_stretch_spacer
      pending=false;saved=false
      cancel=button(d,WorkspaceNative::I18n.mark('Cancelar',"Cancelar")){d.end_modal(Wx::ID_CANCEL) unless pending}
      save=nil
      save=button(d,WorkspaceNative::I18n.mark('Salvar colunas',"Salvar colunas")) do
        next if pending
        if @offline||@session_revoked;show_error.call(WorkspaceNative::I18n.mark('Reconecte antes de continuar.',"Reconecte antes de continuar."))
        elsif draft.any?{|c|c['title'].strip.empty?||c['title'].length>160};show_error.call(WorkspaceNative::I18n.mark('Preencha o nome de todas as colunas.',"Preencha o nome de todas as colunas."))
        elsif kinds.keys.any?{|k|draft.none?{|c|c['kind']==k}};show_error.call(WorkspaceNative::I18n.mark('Mantenha ao menos uma coluna de cada categoria.',"Mantenha ao menos uma coluna de cada categoria."))
        else
          payload={'columns'=>draft.map{|c|c.merge('title'=>c['title'].strip)},'moves'=>moves.dup,'expectedColumns'=>original}
          pending=true;sc.enable(false);save.enable(false);cancel.enable(false);error.hide;d.layout
          space=@space
          async(WorkspaceNative::I18n.mark('Salvando colunas…',"Salvando colunas…"),-> {@api.request('kanban_columns',space:space,body:payload)},on_error:->(e) {
            if e.is_a?(WorkspaceApi::Error)&&e.status==401;handle_poll_error(e);next;end
            next unless native_window_alive?(d)&&!@session_revoked
            pending=false;sc.enable(true);save.enable(true);cancel.enable(true);show_error.call(e.message);set_status_text(e.message)
          }) do |_result|
            next unless native_window_alive?(d)&&!@session_revoked
            pending=false;saved=true;d.end_modal(Wx::ID_OK)
          end
        end
      end
      actions.add(cancel,0,Wx::ALL,8);actions.add(save,0,Wx::ALL,8);outer.add(actions,0,Wx::EXPAND|Wx::ALL,10)
      d.set_sizer(outer);d.center_on_parent
      d.evt_char_hook{|e|if e.get_key_code==Wx::K_ESCAPE;d.end_modal(Wx::ID_CANCEL) unless pending;else;e.skip;end}
      d.evt_close{|e|pending ? e.veto : e.skip}
      if @debug_file
        @debug_kanban_config={rows:row_debug,viewport:sc,newTitle:new_title,newKind:new_kind,add:add,save:save,cancel:cancel,error:error}
        sc.evt_scrollwin{|e|e.skip;call_after{write_debug if native_window_alive?(sc)}}
        sc.evt_mousewheel{|e|e.skip;call_after{write_debug if native_window_alive?(sc)}}
        debug_timer=Wx::Timer.new(d);d.evt_timer(debug_timer.get_id){write_debug if native_window_alive?(sc)&&sc.is_shown_on_screen};debug_timer.start(150)
      end
      redraw.call
      show_workspace_modal(d)
    ensure
      if d
        debug_timer&.stop;@debug_kanban_config=nil;d.destroy;@modal_depth=[@modal_depth.to_i-1,0].max;write_debug if @debug_file
        refresh_state(true) if saved&&!@session_revoked
      end
    end
    def edit_channels(channels)
      return super unless @api.orbis?
      return unless @is_owner
      old=Marshal.load(Marshal.dump(channels));draft=Marshal.load(Marshal.dump(channels))
      d=Wx::Dialog.new(self,Wx::ID_ANY,WorkspaceNative::I18n.mark('Gerenciar salas de chat',"Gerenciar salas de chat"),size:[620,580],style:Wx::DEFAULT_DIALOG_STYLE|Wx::RESIZE_BORDER)
      d.set_background_colour(@bg);outer=Wx::BoxSizer.new(Wx::VERTICAL);sc=Wx::ScrolledWindow.new(d);sc.set_scroll_rate(0,12);list_sizer=Wx::BoxSizer.new(Wx::VERTICAL);sc.set_sizer(list_sizer)
      redraw=nil
      redraw=-> {
        list_sizer.clear(true)
        draft.each do |room|
          p=Wx::Panel.new(sc);p.set_background_colour(@surface);s=Wx::BoxSizer.new(Wx::VERTICAL);p.set_sizer(s)
          name=text(p,WorkspaceNative::I18n.mark('Nome',"Nome"),room['title']);name.evt_text(name.get_id){room['title']=name.get_value};s.add(name,0,Wx::EXPAND|Wx::ALL,6)
          if room['id']=='general';s.add(colored_label(p,WorkspaceNative::I18n.mark('Geral: todos os membros têm acesso.',"Geral: todos os membros têm acesso.")),0,Wx::ALL,6)
          else
            s.add(colored_label(p,WorkspaceNative::I18n.mark('Sala privada • selecione os participantes',"Sala privada • selecione os participantes")),0,Wx::ALL,6)
            room['memberIds']=Array(room['memberIds']).select{|id|@orbis_members.any?{|m|m['id']==id&&m['active']}}
            @orbis_members.select{|m|m['active']&&m['role']!='owner'}.each do |m|
              ck=Wx::CheckBox.new(p,Wx::ID_ANY,"#{m['name']} · #{m['position']}");ck.set_foreground_colour(@fg);ck.set_value(room['memberIds'].include?(m['id']))
              ck.evt_checkbox(ck.get_id){ck.get_value ? (room['memberIds']<<m['id'];room['memberIds'].uniq!) : room['memberIds'].delete(m['id'])}
              s.add(ck,0,Wx::ALL,5)
            end
            s.add(button(p,WorkspaceNative::I18n.mark('Remover sala vazia',"Remover sala vazia")){if Array(@state['messages']).any?{|m|(m['channelId']||'general')==room['id']}||Array(@state['files']).any?{|f|f['channelId']==room['id']};set_status_text(WorkspaceNative::I18n.mark('Esta sala contém mensagens ou arquivos.',"Esta sala contém mensagens ou arquivos."));elsif confirm(WorkspaceNative::I18n.mark('Remover esta sala vazia?',"Remover esta sala vazia?"));draft.delete(room);redraw.call;end},0,Wx::ALL,5)
          end
          list_sizer.add(p,0,Wx::EXPAND|Wx::ALL,5)
        end
        sc.fit_inside;sc.layout
      }
      redraw.call;outer.add(sc,1,Wx::EXPAND|Wx::ALL,5)
      outer.add(button(d,WorkspaceNative::I18n.mark('+ Nova sala privada',"+ Nova sala privada")){result=form(WorkspaceNative::I18n.mark('Nova sala',"Nova sala"),[['title',WorkspaceNative::I18n.mark('Nome',"Nome"),'','']]);if result&&draft.length<60;draft<<{'id'=>uid,'title'=>result['title'],'restricted'=>true,'memberIds'=>[]};redraw.call;end},0,Wx::ALL,8)
      outer.add(d.create_button_sizer(Wx::OK|Wx::CANCEL),0,Wx::EXPAND|Wx::ALL,8);d.set_sizer(outer)
      return unless d.show_modal==Wx::ID_OK
      action('chat_channels',{'channels'=>draft,'expectedChannels'=>old})
    ensure
      d&.destroy
    end
    def manager(p,s)
      return super unless @api.orbis?
      return unless @is_owner
      gutter=@layout_model.leaves.size==1 ? 30 : 15
      bar=Wx::BoxSizer.new(Wx::HORIZONTAL);period=Wx::BoxSizer.new(Wx::VERTICAL);period.add(small_label(p,WorkspaceNative::I18n.mark('Período',"Período"),points:10),0,Wx::BOTTOM,6)
      days=%w[7 30 90 0];choice=choice_control(p,Wx::ID_ANY,choices:[WorkspaceNative::I18n.mark('Últimos 7 dias',"Últimos 7 dias"),WorkspaceNative::I18n.mark('Últimos 30 dias',"Últimos 30 dias"),WorkspaceNative::I18n.mark('Últimos 90 dias',"Últimos 90 dias"),WorkspaceNative::I18n.mark('Todo o período',"Todo o período")]);@debug_manager_period=choice if @debug_file;choice.set_min_size([190,44]);choice.set_background_colour(orbis_tone('#1e292f'));choice.instance_variable_set(:@corner_radius,8);choice.set_selection(days.index(@orbis_report_days)||1);choice.evt_choice(choice.get_id){|_|@orbis_report_days=days[choice.get_selection];@orbis_report=nil;@orbis_report_error=nil;@orbis_report_key=nil;@tool_refreshers['manager'].call};period.add(choice,0,Wx::EXPAND);bar.add(period,0,Wx::RIGHT,8);refresh_button=button(p,WorkspaceNative::I18n.mark('Atualizar',"Atualizar"),{radius:3}){@orbis_report=nil;@orbis_report_error=nil;@orbis_report_key=nil;@tool_refreshers['manager'].call};refresh_button.set_min_size([110,44]);bar.add(refresh_button,0,Wx::ALIGN_BOTTOM)
      s.add(bar,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,gutter)
      report=@orbis_report
      @debug_report_ready=!!report if @debug_file
      if @orbis_report_error
        s.add(colored_label(p,WorkspaceNative::I18n.mark('Relatório indisponível.',"Relatório indisponível.")),0,Wx::ALL,gutter);s.add(small_label(p,@orbis_report_error),0,Wx::LEFT|Wx::RIGHT,gutter);return
      end
      unless report
        s.add(colored_label(p,WorkspaceNative::I18n.mark('Carregando relatório…',"Carregando relatório…")),0,Wx::ALL,gutter)
        key=[@space,@revision,@orbis_report_days];sp=@space;days=@orbis_report_days
        unless @orbis_report_key==key
          @orbis_report_key=key
          async(WorkspaceNative::I18n.mark('Consultando relatório…',"Consultando relatório…"),-> {begin;{report:@api.request('manager_report',space:sp,query:{'days'=>days})};rescue StandardError=>e;{error:e.message};end}) do |result|
            @orbis_report_key=nil if @orbis_report_key==key
            next unless sp==@space&&days==@orbis_report_days&&key[1]==@revision
            @orbis_report=result[:report];@orbis_report_error=result[:error];@tool_refreshers&.fetch('manager',nil)&.call;set_status_text(result[:error] ? WorkspaceNative::I18n.mark('Relatório indisponível.',"Relatório indisponível.") : WorkspaceNative::I18n.mark('● Sincronizado',"● Sincronizado"))
          end
        end
        return
      end
      t=report['totals']||{};sc,ss=scroll_rows(p,s)
      if @debug_file
        @debug_manager_scroll=sc
        sc.evt_scrollwin{|e|e.skip;call_after{write_debug if native_window_alive?(sc)}}
        sc.evt_mousewheel{|e|e.skip;call_after{write_debug if native_window_alive?(sc)}}
      end
      width=tool_width('manager');ncols=width>=1050 ? 6 : (width>=650 ? 3 : (width>=400 ? 2 : 1));cols=Wx::GridSizer.new(ncols,12,12)
      [['TAREFAS','tasks'],[WorkspaceNative::I18n.mark('CONCLUÍDAS',"CONCLUÍDAS"),'done'],[WorkspaceNative::I18n.mark('EM ABERTO',"EM ABERTO"),'open'],[WorkspaceNative::I18n.mark('EM ATRASO',"EM ATRASO"),'overdue'],[WorkspaceNative::I18n.mark('TAXA DE CONCLUSÃO',"TAXA DE CONCLUSÃO"),'completionRate'],[WorkspaceNative::I18n.mark('CONCLUÍDAS NO PERÍODO',"CONCLUÍDAS NO PERÍODO"),'completedInPeriod'],[WorkspaceNative::I18n.mark('TEMPO MÉDIO TOTAL',"TEMPO MÉDIO TOTAL"),'avgElapsedHours'],[WorkspaceNative::I18n.mark('TEMPO MÉDIO EM ANDAMENTO',"TEMPO MÉDIO EM ANDAMENTO"),'avgFlowHours']].each do |title,k|
        card=bordered_card(sc);card.set_min_size([155,120]);bs=Wx::BoxSizer.new(Wx::VERTICAL);card.set_sizer(bs)
        label=small_label(card,title,points:8);label.wrap(140);bs.add(label,0,Wx::TOP|Wx::LEFT,18)
        value=t[k].nil? ? '—' : (k=='completionRate' ? "#{t[k].to_f.round}%" : (k.start_with?('avg') ? manager_hours(t[k]) : manager_number(t[k])))
        number=colored_label(card,value,large:true);number.set_font(Wx::Font.new(20,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face));number.set_min_size([100,38]);bs.add(number,0,Wx::EXPAND|Wx::LEFT|Wx::TOP,18);cols.add(card,1,Wx::EXPAND)
      end
      ss.add(cols,0,Wx::EXPAND|Wx::BOTTOM,10)
      explanation=small_label(sc,WorkspaceNative::I18n.mark('Contagens gerais refletem o quadro atual; o período filtra conclusões e tempos medidos. Tempo total mede criação até conclusão; tempo em andamento mede a primeira entrada em andamento até concluir. Não representa horas trabalhadas. Sem registro de tempo, aparece —.',"Contagens gerais refletem o quadro atual; o período filtra conclusões e tempos medidos. Tempo total mede criação até conclusão; tempo em andamento mede a primeira entrada em andamento até concluir. Não representa horas trabalhadas. Sem registro de tempo, aparece —."))
      explanation.wrap([width-80,180].max);ss.add(explanation,0,Wx::EXPAND|Wx::BOTTOM,18)
      heading=Wx::BoxSizer.new(Wx::HORIZONTAL);heading.add(tracked_label(sc,WorkspaceNative::I18n.mark('Resultados por pessoa',"Resultados por pessoa"),22,tracking:-0.035,height:30),1,Wx::ALIGN_CENTER_VERTICAL)
      export=button(sc,WorkspaceNative::I18n.mark('Exportar CSV',"Exportar CSV")){export_report(report)};export.set_min_size([138,44]);heading.add(export,0,Wx::ALIGN_CENTER_VERTICAL)
      ss.add_spacer(28);ss.add(heading,0,Wx::EXPAND|Wx::BOTTOM,16)
      members=manager_members(report)
      members.each_with_index do |m,i|
        panel=bordered_card(sc);bs=Wx::BoxSizer.new(Wx::VERTICAL);panel.set_sizer(bs)
        heading=Wx::BoxSizer.new(Wx::HORIZONTAL);heading.add(small_label(panel,"##{i+1}",points:10),0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,10);heading.add(native_avatar(panel,m,26),0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,6);heading.add(small_label(panel,m['name'].to_s,points:8),0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,12);heading.add(task_tag(panel,m['id']=='unassigned' ? WorkspaceNative::I18n.mark('Sem responsável',"Sem responsável") : role_name(m['role'])),0,Wx::ALIGN_CENTER_VERTICAL);heading.add_stretch_spacer
        bs.add(heading,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::TOP,16);bs.add_spacer(7);separator(panel,bs);bs.add_spacer(7)
        bs.add(small_label(panel,WorkspaceNative::I18n.mark("#{m['assigned']} atribuídas · #{m['done']} concluídas · #{m['open']} abertas · #{m['overdue']} em atraso","{0} atribuídas · {1} concluídas · {2} abertas · {3} em atraso")),0,Wx::LEFT|Wx::BOTTOM,16)
        meter=Wx::Panel.new(panel);meter.set_min_size([-1,6]);meter.evt_paint do
          meter.paint do |dc|
            w=meter.get_client_size.width;dc.set_background(Wx::Brush.new(@line));dc.clear;dc.set_brush(Wx::Brush.new(@accent));dc.set_pen(Wx::TRANSPARENT_PEN);dc.draw_rectangle(0,0,(w*m['completionRate'].to_f.clamp(0,100)/100).round,6)
          end
        end
        bs.add(meter,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,16)
        bs.add(small_label(panel,WorkspaceNative::I18n.mark("#{m['completionRate'].to_f.round}% concluídas · #{m['completedInPeriod']} atribuídas concluídas no período · #{m['completedBy']} concluídas pela pessoa","{0}% concluídas · {1} atribuídas concluídas no período · {2} concluídas pela pessoa")),0,Wx::ALL,16)
        bs.add(small_label(panel,WorkspaceNative::I18n.mark("Tempo total #{manager_hours(m['avgElapsedHours'])} · em andamento #{manager_hours(m['avgFlowHours'])}","Tempo total {0} · em andamento {1}")),0,Wx::LEFT|Wx::BOTTOM,16)
        ss.add(panel,0,Wx::EXPAND|Wx::BOTTOM,12)
      end
      section_heading(sc,ss,WorkspaceNative::I18n.mark('Conclusões ao longo do tempo',"Conclusões ao longo do tempo"))
      daily=Array(report['daily']);@debug_manager_daily_count=daily.length if @debug_file;@debug_manager_period_days=report['periodDays'] if @debug_file;maximum=[daily.map{|d|d['completed'].to_i}.max.to_i,1].max
      if daily.empty?
        ss.add(small_label(sc,WorkspaceNative::I18n.mark('Ainda sem conclusões. Os dados aparecerão conforme as tarefas forem concluídas.',"Ainda sem conclusões. Os dados aparecerão conforme as tarefas forem concluídas.")),0,Wx::ALL,12)
      else
        plot=Wx::ScrolledWindow.new(sc,Wx::ID_ANY,style:Wx::HSCROLL|Wx::BORDER_NONE);plot.set_min_size([240,180]);plot.set_background_colour(@surface);plot.set_scroll_rate(10,0);plot.set_virtual_size([daily.length*41+28,180]);@debug_manager_chart=plot if @debug_file
        if @debug_file
          plot.evt_scrollwin{|e|e.skip;call_after{write_debug if native_window_alive?(plot)}}
          plot.evt_mousewheel{|e|e.skip;call_after{write_debug if native_window_alive?(plot)}}
        end
        plot.evt_paint do
          plot.paint do |dc|
            plot.prepare_dc(dc);dc.set_background(Wx::Brush.new(@surface));dc.clear;dc.set_brush(Wx::Brush.new(@accent_base||@accent));dc.set_pen(Wx::TRANSPARENT_PEN);dc.set_text_foreground(@fg);dc.set_font(Wx::Font.new(7,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face))
            h=plot.get_client_size.height
            daily.each_with_index do |day,i|
              x=14+i*41+17;bar=[(day['completed'].to_i.to_f/maximum*115).round,1].max
              dc.draw_rounded_rectangle(x-7,h-44-bar,15,bar,3);count=day['completed'].to_s;tw,th=dc.get_text_extent(count);dc.draw_text(count,x-tw/2,h-40)
              text=day['date'].to_s[-5,5];tw,th=dc.get_text_extent(text);dc.set_text_foreground(orbis_tone(WorkspaceNative::I18n.mark('#a9bbc1',"#a9bbc1")));dc.draw_text(text,x-tw/2,h-22);dc.set_text_foreground(@fg)
            end
          end
        end
        plot.evt_motion do |e|
          pos=plot.calc_unscrolled_position(e.x,e.y);xp=pos.respond_to?(:x) ? pos.x : pos[0];idx=((xp-14)/41).floor;day=daily[idx] if idx>=0;plot.set_tool_tip("#{day['date']}: #{day['completed']}") if day
        end
        ss.add(plot,0,Wx::EXPAND|Wx::BOTTOM,16)
      end
      sc.fit_inside
    end
    def manager_number(value)
      value.to_i.to_s.reverse.scan(/.{1,3}/).join('.').reverse
    end
    def manager_hours(value)
      return '—' if value.nil?
      n=value.to_f.round(1);text=n==n.to_i ? manager_number(n) : (manager_number(n.floor)+','+((n-n.floor)*10).round.to_s)
      "#{text} h"
    end
    def manager_members(report)
      Array(report['members']).sort_by{|m|[-m['completedInPeriod'].to_i,m['name'].to_s.unicode_normalize(:nfd).gsub(/\p{Mn}/,'').downcase]}
    end
    def manager_csv(report)
      headers=[WorkspaceNative::I18n.mark('Pessoa',"Pessoa"),WorkspaceNative::I18n.mark('Atribuídas',"Atribuídas"),WorkspaceNative::I18n.mark('Concluídas',"Concluídas"),WorkspaceNative::I18n.mark('Em aberto',"Em aberto"),WorkspaceNative::I18n.mark('Em atraso',"Em atraso"),WorkspaceNative::I18n.mark('Concluídas no período (atribuídas)',"Concluídas no período (atribuídas)"),WorkspaceNative::I18n.mark('Concluídas pela pessoa',"Concluídas pela pessoa"),WorkspaceNative::I18n.mark('Tempo total (h)',"Tempo total (h)"),WorkspaceNative::I18n.mark('Tempo em andamento (h)',"Tempo em andamento (h)")]
      cols=%w[name assigned done open overdue completedInPeriod completedBy avgElapsedHours avgFlowHours]
      safe=->(v){v=v.to_s;/\A[=+@-]/.match?(v) ? "'"+v : v}
      body=CSV.generate(col_sep:';',row_sep:"\n",force_quotes:true){|csv|csv<<headers;manager_members(report).each{|m|csv<<cols.map{|k|safe.call(m[k])}}}
      WorkspaceNative::I18n.mark("\uFEFF","\\uFEFF")+body.delete_suffix("\n")
    end
    def export_report(report)
      return unless @is_owner&&!@session_revoked
      opts={default_file:'orbis-relatorio.csv',wildcard:'CSV (*.csv)|*.csv',style:Wx::FD_SAVE|Wx::FD_OVERWRITE_PROMPT}
      opts[:default_dir]=ENV['TEST_EXPORT_DIR'] if @debug_file&&ENV['TEST_EXPORT_DIR']&&File.directory?(ENV['TEST_EXPORT_DIR'])
      d=Wx::FileDialog.new(self,WorkspaceNative::I18n.mark('Salvar relatório',"Salvar relatório"),**opts);return unless d.show_modal==Wx::ID_OK&&!@session_revoked
      File.binwrite(d.get_path,manager_csv(report));set_status_text(WorkspaceNative::I18n.mark('Relatório exportado.',"Relatório exportado."))
    ensure;d&.destroy;end
    def directory_picker(title,initial='')
      d=Wx::DirDialog.new(self,title,default_path:initial,style:Wx::DD_DEFAULT_STYLE|Wx::DD_DIR_MUST_EXIST);d.show_modal==Wx::ID_OK ? d.get_path : nil
    ensure;d&.destroy;end
    def pair_phone
      return unless @api.owner_host
      async(WorkspaceNative::I18n.mark('Consultando códigos…',"Consultando códigos…"),-> {@api.local('/orbis/local')}) do |r|
        codes=Array(r['pairingCodes']);if codes.empty?;Wx.message_box(WorkspaceNative::I18n.mark('Conecte o PC à rede privada e reabra o Orbis.',"Conecte o PC à rede privada e reabra o Orbis."),WorkspaceNative::I18n.mark('Parear celular',"Parear celular"),Wx::OK,self);next;end
        if codes.size>1;addresses=codes.map{|c|c['address']};f=form(WorkspaceNative::I18n.mark('Escolher rede',"Escolher rede"),[['address',WorkspaceNative::I18n.mark('Rede compartilhada',"Rede compartilhada"),addresses.first,addresses]]);next unless f;code=codes[addresses.index(f['address'])]['code'];else;code=codes.first['code'];end
        token_dialog(WorkspaceNative::I18n.mark('Parear celular',"Parear celular"),code,WorkspaceNative::I18n.mark('Abra o Orbis no Android, na mesma rede Wi-Fi. Cole o código. Mantenha o computador anfitrião ligado.',"Abra o Orbis no Android, na mesma rede Wi-Fi. Cole o código. Mantenha o computador anfitrião ligado."))
      end
    end
    def central_storage
      return unless @api.owner_host
      async(WorkspaceNative::I18n.mark('Consultando armazenamento…',"Consultando armazenamento…"),-> {@api.local('/orbis/storage')}) do |info|
        path=directory_picker(WorkspaceNative::I18n.mark("Escolha uma pasta existente e vazia","Escolha uma pasta existente e vazia"),info['path'].to_s);next unless path
        next unless confirm(WorkspaceNative::I18n.mark("Migrar dados de #{info['path']} para #{path}? A pasta original será mantida. Um único computador pode hospedar o armazenamento central. Após a cópia verificada, reabra o Orbis.","Migrar dados de {0} para {1}? A pasta original será mantida. Um único computador pode hospedar o armazenamento central. Após a cópia verificada, reabra o Orbis."))
        async(WorkspaceNative::I18n.mark('Copiando e verificando…',"Copiando e verificando…"),-> {@api.local('/orbis/storage',body:{'folder'=>path,'confirm'=>true})}){|result|Wx.message_box(WorkspaceNative::I18n.mark("Armazenamento migrado: #{result['path']}\nReabra o Orbis.","Armazenamento migrado: {0}\nReabra o Orbis."),WorkspaceNative::I18n.mark('Armazenamento',"Armazenamento"),Wx::OK,self);close}
      end
    end
    def backup_workspace
      return unless @api.owner_host
      path=directory_picker(WorkspaceNative::I18n.mark('Escolha uma pasta local ou sincronizada com o Google Drive',"Escolha uma pasta local ou sincronizada com o Google Drive"));return unless path
      return unless confirm(WorkspaceNative::I18n.mark('Criar uma cópia ZIP sem criptografia? Ela contém registros e arquivos privados. Se a pasta estiver ligada ao Google Drive, a cópia poderá ser enviada a essa conta.',"Criar uma cópia ZIP sem criptografia? Ela contém registros e arquivos privados. Se a pasta estiver ligada ao Google Drive, a cópia poderá ser enviada a essa conta."))
      async(WorkspaceNative::I18n.mark('Criando backup…',"Criando backup…"),-> {@api.local('/orbis/backup',body:{'folder'=>path,'confirm'=>true})}){|r|Wx.message_box(WorkspaceNative::I18n.mark("Backup criado em #{r['path']}\nSHA-256: #{r['sha256']}","Backup criado em {0}\nSHA-256: {1}"),WorkspaceNative::I18n.mark('Backup',"Backup"),Wx::OK,self)}
    end
    def refresh_local_team_config
      return unless @api.owner_host
      async(WorkspaceNative::I18n.mark('Consultando rede local…',"Consultando rede local…"),-> {begin;data=@api.local('/orbis/local');{'teamSaved'=>!!data['teamSaved'],'teamUrl'=>data['teamUrl'].to_s};rescue StandardError;{};end}) do |result|
        changed=@orbis_local_config!=result;@orbis_local_config=result
        @tool_refreshers&.fetch('team',nil)&.call if changed
      end
    end
    def request_team_mode(mode,message)
      root=DockFrame.instances.find{|frame|!frame.instance_variable_get(:@detached)&&native_window_alive?(frame)&&frame.instance_variable_get(:@api).equal?(@api)}||self
      Wx.message_box(message,WorkspaceNative::I18n.mark('Equipes',"Equipes"),Wx::OK,root)
      root.instance_variable_set(:@pending_team_mode,mode)
      root.instance_variable_set(:@pending_team_mode,nil) unless root.close
    end
    def local_join_profile
      p=@session['profile']||{}
      name=p['name'].to_s.strip
      return nil if name.empty?
      identity={'name'=>name,'avatar'=>AVATARS.key?(p['avatar']) ? p['avatar'] : 'initials','position'=>p['position'].to_s,'company'=>p['company'].to_s}
      identity['avatarImage']=p['avatarImage'] if AvatarPhoto.valid_encoded?(p['avatarImage'])
      identity
    end
    def join_team
      return unless @api.owner_host
      identity=local_join_profile
      unless identity
        Wx.message_box(WorkspaceNative::I18n.mark('Crie seu perfil primeiro. Seu nome, avatar, cargo e empresa serão usados para entrar em projetos.',"Crie seu perfil primeiro. Seu nome, avatar, cargo e empresa serão usados para entrar em projetos."),WorkspaceNative::I18n.mark('Meu perfil',"Meu perfil"),Wx::OK,self)
        profile;return
      end
      f=form(WorkspaceNative::I18n.mark('Participar de equipe existente',"Participar de equipe existente"),[['code',WorkspaceNative::I18n.mark('Código do convite',"Código do convite"),'','']]);return unless f
      return unless confirm(WorkspaceNative::I18n.mark("Vincular a equipe como #{identity['name']}? Seu perfil pode acompanhar o convite. Seus dados locais permanecem separados.","Vincular a equipe como {0}? Seu perfil pode acompanhar o convite. Seus dados locais permanecem separados."))
      code=f['code'].to_s.strip;raise WorkspaceNative::I18n.mark('Código de convite inválido.',"Código de convite inválido.") unless code.match?(/\Aorbis1\|https:\/\/[^|]+\|[0-9a-f]{64}\|[A-Za-z0-9_-]{32,160}\z/)
      async(WorkspaceNative::I18n.mark('Conectando…',"Conectando…"),-> {
        result=@api.local('/orbis/team/join',body:{'code'=>code});url=URI(result.fetch('url'))
        raise WorkspaceNative::I18n.mark('Endereço de equipe inválido.',"Endereço de equipe inválido.") unless url.scheme=='http'&&url.host=='127.0.0.1'&&url.port!=39370&&url.userinfo.nil?&&url.path=='/'&&url.query.nil?&&url.fragment.nil?
        peer=WorkspaceApi.bootstrap_local(url.to_s);raise WorkspaceNative::I18n.mark('Equipe indisponível.',"Equipe indisponível.") unless peer['team']==true
        remote=WorkspaceApi.new(base:url.to_s,token:peer.fetch('token'),flavor:'orbis')
        session=remote.request('session');raise WorkspaceNative::I18n.mark('Perfil de equipe inválido.',"Perfil de equipe inválido.") unless %w[read write].include?(session['role'])&&session['profile'].is_a?(Hash)
        [remote,session['profile']]
      }) do |remote,existing|
        configured=existing['name'].to_s.strip
        message=configured.empty? ? WorkspaceNative::I18n.mark("Usar seu perfil #{identity['name']} neste projeto? Nome, avatar, cargo e empresa serão enviados.","Usar seu perfil {0} neste projeto? Nome, avatar, cargo e empresa serão enviados.") : WorkspaceNative::I18n.mark("O convite já está associado a #{configured}. Deseja substituir os dados de apresentação pelo seu perfil #{identity['name']}?","O convite já está associado a {0}. Deseja substituir os dados de apresentação pelo seu perfil {1}?")
        if confirm(message)
          async(WorkspaceNative::I18n.mark('Enviando perfil…',"Enviando perfil…"),-> {remote.request('profile_update',body:identity)}){|_|request_team_mode('team',WorkspaceNative::I18n.mark('Equipe vinculada com seu perfil. Abra o Orbis novamente.',"Equipe vinculada com seu perfil. Abra o Orbis novamente."))}
        else
          request_team_mode('team',WorkspaceNative::I18n.mark('Equipe vinculada com o perfil existente. Abra o Orbis novamente.',"Equipe vinculada com o perfil existente. Abra o Orbis novamente."))
        end
      end
    end
    def rejoin_saved_team
      return unless @api.owner_host
      async(WorkspaceNative::I18n.mark('Consultando equipe salva…',"Consultando equipe salva…"),-> {
        config=@api.local('/orbis/local');raise WorkspaceNative::I18n.mark('Nenhuma equipe salva neste computador.',"Nenhuma equipe salva neste computador.") unless config['teamSaved']
        @api.local('/orbis/team/join',body:{'code'=>''}) if config['teamUrl'].to_s.empty?
        true
      }){|_|request_team_mode('team',WorkspaceNative::I18n.mark('Equipe pronta. Abra o Orbis novamente.',"Equipe pronta. Abra o Orbis novamente."))}
    end
    def disconnect_saved_team
      return unless @api.owner_host
      return unless confirm(WorkspaceNative::I18n.mark('Desconectar a equipe salva deste computador? Os dados permanecem com o anfitrião; será necessário novo convite para voltar.',"Desconectar a equipe salva deste computador? Os dados permanecem com o anfitrião; será necessário novo convite para voltar."))
      async(WorkspaceNative::I18n.mark('Desconectando equipe…',"Desconectando equipe…"),-> {@api.local('/orbis/team/leave',body:{})}) do |_|
        WorkspaceNative::SessionPreference.set_team_mode(File.dirname(File.dirname(@pref_file)),'local');set_status_text(WorkspaceNative::I18n.mark('Conexão com a equipe removida.',"Conexão com a equipe removida."));refresh_local_team_config
      end
    end
    def return_local_workspace
      return if @api.owner_host
      return unless confirm(WorkspaceNative::I18n.mark('Voltar ao seu workspace local? A equipe permanece salva neste computador.',"Voltar ao seu workspace local? A equipe permanece salva neste computador."))
      request_team_mode('local',WorkspaceNative::I18n.mark('Abra o Orbis novamente para voltar ao workspace local.',"Abra o Orbis novamente para voltar ao workspace local."))
    end
    def tour
      steps=[
        [WorkspaceNative::I18n.mark('Bem-vindo ao Orbis',"Bem-vindo ao Orbis"),WorkspaceNative::I18n.mark('Use o menu lateral para abrir uma ferramenta ou trocar de espaço. Os dados ficam no seu computador ou no anfitrião da equipe.',"Use o menu lateral para abrir uma ferramenta ou trocar de espaço. Os dados ficam no seu computador ou no anfitrião da equipe.")],
        [WorkspaceNative::I18n.mark('Organização modular',"Organização modular"),WorkspaceNative::I18n.mark('Arraste pelo puxador ⠿ em direção à borda de um painel. Até quatro ferramentas podem ficar juntas; arraste as divisórias para ajustar o tamanho.',"Arraste pelo puxador ⠿ em direção à borda de um painel. Até quatro ferramentas podem ficar juntas; arraste as divisórias para ajustar o tamanho.")],
        [WorkspaceNative::I18n.mark('Tarefas em conjunto',"Tarefas em conjunto"),WorkspaceNative::I18n.mark('Tarefas, Kanban, calendário e cronograma compartilham os mesmos registros. Configure prazo, prioridade ou responsável.',"Tarefas, Kanban, calendário e cronograma compartilham os mesmos registros. Configure prazo, prioridade ou responsável.")],
        [WorkspaceNative::I18n.mark('Notas e arquivos',"Notas e arquivos"),WorkspaceNative::I18n.mark('Conecte notas, organize referências, troque mensagens e anexos originais em salas de chat.',"Conecte notas, organize referências, troque mensagens e anexos originais em salas de chat.")],
        [WorkspaceNative::I18n.mark('Rede privada',"Rede privada"),@api.owner_host ? WorkspaceNative::I18n.mark('Pareie o celular, convide colegas, escolha a pasta central e crie backups em Configurações.',"Pareie o celular, convide colegas, escolha a pasta central e crie backups em Configurações.") : WorkspaceNative::I18n.mark('O computador anfitrião deve permanecer ligado na rede privada. Seu perfil identifica você no espaço.',"O computador anfitrião deve permanecer ligado na rede privada. Seu perfil identifica você no espaço.")]
      ]
      d=Wx::Dialog.new(self,Wx::ID_ANY,WorkspaceNative::I18n.mark('Tour do Orbis',"Tour do Orbis"),size:[480,300]);d.set_background_colour(@bg);d.evt_char_hook{|e|if e.get_key_code==Wx::K_ESCAPE;d.end_modal(Wx::ID_CANCEL);else;e.skip;end};s=Wx::BoxSizer.new(Wx::VERTICAL);idx=0
      title=colored_label(d,'',large:true);body=colored_label(d,'');step=colored_label(d,'')
      s.add(step,0,Wx::EXPAND|Wx::ALL,10);s.add(title,0,Wx::EXPAND|Wx::ALL,10);s.add(body,1,Wx::EXPAND|Wx::ALL,10)
      row=Wx::BoxSizer.new(Wx::HORIZONTAL);back=nil;next_button=nil;draw=-> {step.set_label(WorkspaceNative::I18n.mark("GUIA RÁPIDO · #{idx+1}/#{steps.length}","GUIA RÁPIDO · {0}/{1}"));title.set_label(steps[idx][0]);body.set_label(steps[idx][1]);body.wrap(430);back&.enable(idx>0);next_button&.set_label(idx==steps.length-1 ? WorkspaceNative::I18n.mark('Concluir',"Concluir") : WorkspaceNative::I18n.mark('Próximo',"Próximo"));d.layout}
      back=button(d,WorkspaceNative::I18n.mark('Voltar',"Voltar")){idx=[idx-1,0].max;draw.call};row.add(back,0,Wx::ALL,4);row.add(button(d,WorkspaceNative::I18n.mark('Pular',"Pular")){d.end_modal(Wx::ID_CANCEL)},0,Wx::ALL,4)
      next_button=button(d,WorkspaceNative::I18n.mark('Próximo',"Próximo")){if idx==steps.length-1;d.end_modal(Wx::ID_OK);else;idx+=1;draw.call;end};row.add(next_button,0,Wx::ALL,4)
      s.add(row,0,Wx::ALIGN_RIGHT|Wx::ALL,8);d.set_sizer(s);draw.call;d.show_modal
      mark_orbis('tour.done')
      @intro_button&.hide if !@api.owner_host||marked_orbis?('storage.done');@topbar.layout
    ensure;d&.destroy;raise_window if is_shown;end
    def mark_orbis(name)
      FileUtils.mkdir_p(File.dirname(orbis_pref_path));File.write(File.join(File.dirname(orbis_pref_path),name),'done')
    end
    def marked_orbis?(name);File.file?(File.join(File.dirname(orbis_pref_path),name));end
    def orbis_first_access
      return if @busy||!is_shown_on_screen
      @orbis_setup_checked=false
      # Let initial state fetch finish before opening the first modal; never loop call_after.
      if !@orbis_profile_seen
        @orbis_profile_seen=true
        profile if @session.dig('profile','name').to_s.empty?
        return if @busy
      end
      @orbis_setup_checked=true
      if @api.owner_host&&!marked_orbis?('storage.done')
        async(WorkspaceNative::I18n.mark('Consultando pasta inicial…',"Consultando pasta inicial…"),-> {@api.local('/orbis/storage')}) do |r|
          if r['external'];mark_orbis('storage.done')
          else
            f=form(WorkspaceNative::I18n.mark('Onde deseja salvar seus dados?',"Onde deseja salvar seus dados?"),[['path',WorkspaceNative::I18n.mark('Pasta padrão atual',"Pasta padrão atual"),r['path'],''],['choice',WorkspaceNative::I18n.mark('Escolha',"Escolha"),WorkspaceNative::I18n.mark('Usar pasta padrão',"Usar pasta padrão"),[WorkspaceNative::I18n.mark('Usar pasta padrão',"Usar pasta padrão"),WorkspaceNative::I18n.mark('Escolher outra pasta / NAS',"Escolher outra pasta / NAS"),WorkspaceNative::I18n.mark('Entrar em equipe existente',"Entrar em equipe existente"),WorkspaceNative::I18n.mark('Decidir depois',"Decidir depois")]]])
            case f&&f['choice'];when WorkspaceNative::I18n.mark('Usar pasta padrão',"Usar pasta padrão");mark_orbis('storage.done');when WorkspaceNative::I18n.mark('Escolher outra pasta / NAS',"Escolher outra pasta / NAS");central_storage;when WorkspaceNative::I18n.mark('Entrar em equipe existente',"Entrar em equipe existente");join_team;end
          end
          tour unless marked_orbis?('tour.done')||@busy
        end
      elsif !marked_orbis?('tour.done')
        tour
      end
    end
    def settings
      return super unless @api.orbis?
      sections=[
        [WorkspaceNative::I18n.mark("Orbis · Interface #{WorkspaceNative::UpdaterWorkspace::RUBY_VERSION_NAME}","Orbis · Interface {0}"),WorkspaceNative::I18n.mark('Layout modular com até quatro ferramentas por janela.',"Layout modular com até quatro ferramentas por janela."),[[WorkspaceNative::I18n.mark('Voltar a um painel',"Voltar a um painel"),-> {@layout_model.reset;render_layout}]]],
        [WorkspaceNative::I18n.mark('Atualizações',"Atualizações"),WorkspaceNative::I18n.mark('Verificação do canal Ruby nativo.',"Verificação do canal Ruby nativo."),[[WorkspaceNative::I18n.mark('Verificar atualizações',"Verificar atualizações"),-> {check_desktop_update(true)}]]],
        [WorkspaceNative::I18n.mark('Equipe e perfil',"Equipe e perfil"),WorkspaceNative::I18n.mark('Perfil pessoal, membros, convites e tarefas atribuídas.',"Perfil pessoal, membros, convites e tarefas atribuídas."),[[WorkspaceNative::I18n.mark('Meu perfil',"Meu perfil"),-> {profile}],[WorkspaceNative::I18n.mark('Equipes',"Equipes"),-> {navigate('team')}]]],
        [WorkspaceNative::I18n.mark('Aparência',"Aparência"),WorkspaceNative::I18n.mark('Tema, cor de destaque, fonte e tamanho do texto.',"Tema, cor de destaque, fonte e tamanho do texto."),[[WorkspaceNative::I18n.mark('Personalizar aparência',"Personalizar aparência"),-> {appearance_dialog}],[WorkspaceNative::I18n.mark('Rever tour',"Rever tour"),-> {tour}]]],
        [WorkspaceNative::I18n.mark('Idioma',"Idioma"),WorkspaceNative::I18n.mark('Selecione o idioma da interface.',"Selecione o idioma da interface."),[[WorkspaceNative::I18n.mark('Escolher idioma',"Escolher idioma"),-> {language_dialog}]]],
        [WorkspaceNative::I18n.mark('Sessão',"Sessão"),"Acesso: #{@is_owner ? WorkspaceNative::I18n.mark('Proprietário',"Proprietário") : (@write ? WorkspaceNative::I18n.mark('Leitura e edição',"Leitura e edição") : WorkspaceNative::I18n.mark('Somente leitura',"Somente leitura"))}",[[WorkspaceNative::I18n.mark('Atualizar sessão',"Atualizar sessão"),-> {refresh_session}]]]
      ]
      if CanvasRenderer.windows_available?
        d=CanvasRenderer.diagnostics
        status=d[:session_fallback] ? I18n.mark('Fallback nativo ativo nesta sessão.') : (d[:active] ? I18n.mark("Renderizador ativo: #{d[:active]}",'Renderizador ativo: {0}') : I18n.mark('Renderizador será detectado ao abrir o canvas.'))
        description=I18n.mark('Direct2D experimental aplica-se apenas à Rede de notas e ao Quadro de referências. Não altera drivers e não garante aceleração de hardware ou maior velocidade.')+"\n\n"+I18n.render(status)
        actions=[[I18n.mark(CanvasRenderer.requested? ? 'Desativar Direct2D experimental' : 'Ativar Direct2D experimental'),-> {
          enabled=!CanvasRenderer.requested?
          CanvasRenderer.save_preference(File.dirname(@pref_file),enabled)
          DockFrame.instances.each do |frame|
            %w[graph boards].each do |view|
              canvas=frame.panels[view];canvas.refresh(true) if frame.native_window_alive?(canvas)&&canvas.is_shown_on_screen
            end
          end
          set_status_text(I18n.mark(enabled ? 'Direct2D experimental solicitado.' : 'Renderização nativa padrão restaurada.'))
        }]]
        sections.insert(4,[I18n.mark('Desempenho'),description,actions])
      end
      if @is_owner
        sections<<[WorkspaceNative::I18n.mark('Permissões de espaço',"Permissões de espaço"),WorkspaceNative::I18n.mark('Códigos separados limitados ao espaço escolhido.',"Códigos separados limitados ao espaço escolhido."),[[WorkspaceNative::I18n.mark('Gerenciar acessos',"Gerenciar acessos"),-> {manage_space_access}]]]
        sections<<[WorkspaceNative::I18n.mark('Espaços de trabalho',"Espaços de trabalho"),WorkspaceNative::I18n.mark('Só é possível remover um espaço não padrão e vazio.',"Só é possível remover um espaço não padrão e vazio."),[[WorkspaceNative::I18n.mark('Remover espaço vazio',"Remover espaço vazio"),-> {remove_empty_space}]]]
        sections<<[WorkspaceNative::I18n.mark('IA local / ponte',"IA local / ponte"),WorkspaceNative::I18n.mark('Código exclusivo para a ponte do computador.',"Código exclusivo para a ponte do computador."),[[WorkspaceNative::I18n.mark('Criar código da ponte',"Criar código da ponte"),-> {bridge_token}]]]
        sections<<[WorkspaceNative::I18n.mark('Administração',"Administração"),WorkspaceNative::I18n.mark('Identidade visual e cota de armazenamento.',"Identidade visual e cota de armazenamento."),[[WorkspaceNative::I18n.mark('Identidade da empresa',"Identidade da empresa"),-> {brand_dialog}],[WorkspaceNative::I18n.mark('Configurar cota',"Configurar cota"),-> {configure_quota}]]]
      end
      if @api.owner_host
        sections<<[WorkspaceNative::I18n.mark('Rede e armazenamento',"Rede e armazenamento"),WorkspaceNative::I18n.mark('Pareie dispositivos, compartilhe espaços e mantenha seus dados no local escolhido.',"Pareie dispositivos, compartilhe espaços e mantenha seus dados no local escolhido."),[[WorkspaceNative::I18n.mark('Primeiros passos',"Primeiros passos"),-> {orbis_first_access}],[WorkspaceNative::I18n.mark('Parear celular',"Parear celular"),-> {pair_phone}],[WorkspaceNative::I18n.mark('Participar de equipe existente',"Participar de equipe existente"),-> {join_team}],[WorkspaceNative::I18n.mark('Convidar membro',"Convidar membro"),-> {invite_member}],[WorkspaceNative::I18n.mark('Armazenamento central / NAS',"Armazenamento central / NAS"),-> {central_storage}],[WorkspaceNative::I18n.mark('Backup / Google Drive',"Backup / Google Drive"),-> {backup_workspace}],[WorkspaceNative::I18n.mark('Encerrar servidor',"Encerrar servidor"),-> {if confirm(WorkspaceNative::I18n.mark('Desconectar dispositivos e encerrar o servidor?',"Desconectar dispositivos e encerrar o servidor?"));async(WorkspaceNative::I18n.mark('Encerrando…',"Encerrando…"),-> {@api.local('/orbis/native/stop',body:{})}){|_|close};end}]]]
      end
      if @api.owner_host&&@orbis_local_config&&@orbis_local_config['teamSaved'];sections<<[WorkspaceNative::I18n.mark('Equipe vinculada',"Equipe vinculada"),WorkspaceNative::I18n.mark('A equipe salva permanece no anfitrião.',"A equipe salva permanece no anfitrião."),[[WorkspaceNative::I18n.mark('Reabrir equipe salva',"Reabrir equipe salva"),-> {rejoin_saved_team}],[WorkspaceNative::I18n.mark('Desconectar equipe salva',"Desconectar equipe salva"),-> {disconnect_saved_team}]]];end
      sections<<[WorkspaceNative::I18n.mark('Equipe remota',"Equipe remota"),WorkspaceNative::I18n.mark('Seus dados locais permanecem separados.',"Seus dados locais permanecem separados."),[[WorkspaceNative::I18n.mark('Voltar ao meu workspace',"Voltar ao meu workspace"),-> {return_local_workspace}]]] unless @api.owner_host
      settings_dialog(sections)
    end

  end
end
if defined?(WorkspaceNative::WorkspaceFrame)
  WorkspaceNative::WorkspaceFrame.prepend(WorkspaceNative::OrbisFeatures) unless WorkspaceNative::WorkspaceFrame.ancestors.include?(WorkspaceNative::OrbisFeatures)
end
