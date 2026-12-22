# frozen_string_literal: true
require 'json'
require 'csv'
require 'fileutils'
require 'date'
require_relative 'pairing_qr'
module WorkspaceNative
  # Additional native wx controls for the local/team edition. No HTML or browser rendering.
  module OrbisFeatures
    THEMES={
      'Grafite'=>%w[#1b2227 #202930 #202930 #46565e #e6f3f2],
      'Preto puro'=>%w[#000000 #101010 #060606 #383838 #eeeeee],
      'Claro'=>%w[#eff3f4 #ffffff #e1eaec #a9b9bf #20343a],
      'Sépia / quente'=>%w[#eee6d6 #fff9ed #e6d6bb #b8a88a #433a2e]
    }.freeze
    ACCENTS={'Menta'=>'#83d4c0','Azul'=>'#83b9ff','Roxo'=>'#c0a2ff','Âmbar'=>'#f0ba69','Vermelho'=>'#f598a1'}.freeze
    FONTS={'JetBrains Mono'=>'JetBrains Mono','Sans-serif do sistema'=>'Segoe UI','Serifada do sistema'=>'Georgia','Monoespaçada do sistema'=>'Consolas'}.freeze
    SIZES={'Pequeno'=>9,'Normal'=>10,'Grande'=>12}.freeze
    AVATARS={'initials'=>'Iniciais','planet'=>'🪐','star'=>'⭐','moon'=>'🌙','leaf'=>'🌿','cat'=>'🐈','fox'=>'🦊','bird'=>'🐦','lightning'=>'⚡','flame'=>'🔥','wave'=>'🌊','gem'=>'💎','sun'=>'☀️'}.freeze
    def initialize(*args,**kwargs)
      @orbis_members=[];@orbis_report_days='30';@orbis_report=nil;@orbis_report_key=nil;@orbis_setup_checked=false
      super
      if @api.orbis?
        load_orbis_appearance
        unless @debug_file
          # Do not open a modal before the native workspace is visible.
          # First-run setup is still available in the main window.
          unless marked_orbis?('tour.done')&&(!@api.owner_host||marked_orbis?('storage.done'))
            top=@topbar.get_sizer
            @intro_button=button(@topbar,'Primeiros passos'){orbis_first_access}
            top.add(@intro_button,0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,6)
            @topbar.layout
          end
        end
      end
    end
    def orbis_pref_path
      File.join(File.dirname(@pref_file||File.join(Dir.home,'.orbis','layout.json')),'appearance.json')
    end
    def orbis_default_appearance
      {'theme'=>'Grafite','accent'=>'Menta','hex'=>ACCENTS['Menta'],'font'=>'JetBrains Mono','size'=>'Normal'}
    end
    def orbis_appearance(raw)
      a=orbis_default_appearance.merge(raw.is_a?(Hash) ? raw : {})
      a['theme']='Grafite' unless THEMES.key?(a['theme'])
      a['accent']='Menta' unless ACCENTS.key?(a['accent'])||a['accent']=='Personalizada'
      a['font']='JetBrains Mono' unless FONTS.key?(a['font'])
      a['size']='Normal' unless SIZES.key?(a['size'])
      a['hex']=ACCENTS['Menta'] unless /\A#[a-f0-9]{6}\z/i.match?(a['hex'].to_s)
      a
    end
    def contrast_ratio(a,b)
      lum=lambda do |x|
        vals=x.delete_prefix('#').scan(/../).map{|c|v=c.to_i(16)/255.0;v<=0.04045 ? v/12.92 : ((v+0.055)/1.055)**2.4}
        vals.zip([0.2126,0.7152,0.0722]).sum{|v,k|v*k}
      end
      l1,l2=[lum.call(a),lum.call(b)].sort; (l2+0.05)/(l1+0.05)
    end
    def accessible_accent(value,bg)
      return value if contrast_ratio(value,bg)>=4.5
      target=contrast_ratio('#ffffff',bg)>contrast_ratio('#000000',bg) ? '#ffffff' : '#000000'
      a=value.delete_prefix('#').scan(/../).map{|x|x.to_i(16)};b=target.delete_prefix('#').scan(/../).map{|x|x.to_i(16)}
      (1..100).each do |step|
        color='#'+a.zip(b).map{|x,y|format('%02x',(x+(y-x)*step/100.0).round)}.join
        return color if contrast_ratio(color,bg)>=4.5
      end
      target
    end
    def load_orbis_appearance
      a=JSON.parse(File.read(orbis_pref_path)) rescue {}
      apply_orbis_appearance(orbis_appearance(a),false)
    end
    def apply_orbis_appearance(value,persist=true)
      @orbis_appearance=orbis_appearance(value);palette=THEMES.fetch(@orbis_appearance['theme'])
      @bg,@surface,@sidebar_bg,@line,@fg=palette.map{|x|Wx::Colour.new(x)}
      raw=@orbis_appearance['accent']=='Personalizada' ? @orbis_appearance['hex'] : ACCENTS.fetch(@orbis_appearance['accent'])
      @accent=Wx::Colour.new(accessible_accent(raw,palette[0]))
      @font_face=FONTS.fetch(@orbis_appearance['font']);@orbis_font_size=SIZES.fetch(@orbis_appearance['size'])
      family=@orbis_appearance['font'].include?('Mono')||@orbis_appearance['font'].include?('Monoespaçada') ? Wx::FONTFAMILY_MODERN : Wx::FONTFAMILY_DEFAULT
      set_font(Wx::Font.new(@orbis_font_size,family,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face))
      if @outer
        recolour=lambda do |node|
          return if node.being_deleted?
          node.set_foreground_colour(@fg) if node.respond_to?(:set_foreground_colour)
          if defined?(FlatButton)&&node.is_a?(FlatButton)
            node.instance_variable_set(:@fg,@fg);node.instance_variable_set(:@bg,@bg);node.instance_variable_set(:@line,@line);node.instance_variable_set(:@font,get_font);node.refresh
          elsif node.is_a?(Wx::StaticText)
            old=node.get_font;points=old.get_point_size
            node.set_font(Wx::Font.new(points>15 ? @orbis_font_size+9 : @orbis_font_size,Wx::FONTFAMILY_DEFAULT,Wx::FONTSTYLE_NORMAL,old.get_weight,false,@font_face))
          end
          node.set_font(get_font) if node.respond_to?(:set_font)&&!node.is_a?(Wx::StaticText)
          if node.is_a?(Wx::Panel)
            node.set_background_colour(node==@sidebar ? @sidebar_bg : (node==@topbar ? @surface : @bg))
          elsif node.is_a?(Wx::TextCtrl)||node.is_a?(Wx::ListCtrl)||node.is_a?(Wx::Button)
            node.set_background_colour(@surface)
          end
          Array(node.get_children).each{|c|recolour.call(c)} if node.respond_to?(:get_children)
        end
        recolour.call(@outer);@nav.values.each(&:refresh)
        get_status_bar.set_background_colour(@surface);get_status_bar.set_foreground_colour(@fg)
        refresh_tools unless @notes_dirty
        refresh_branding if @brand_panel;@outer.layout;refresh
      end
      if persist
        FileUtils.mkdir_p(File.dirname(orbis_pref_path));tmp=orbis_pref_path+'.tmp';File.write(tmp,JSON.pretty_generate(@orbis_appearance));File.rename(tmp,orbis_pref_path)
      end
    end
    def colored_label(parent,text,large:false)
      return super unless @api&.orbis?&&@orbis_font_size
      t=Wx::StaticText.new(parent,Wx::ID_ANY,text.to_s);t.set_foreground_colour(@fg)
      t.set_font(Wx::Font.new(@orbis_font_size+(large ? 9 : 0),Wx::FONTFAMILY_DEFAULT,Wx::FONTSTYLE_NORMAL,large ? Wx::FONTWEIGHT_BOLD : Wx::FONTWEIGHT_NORMAL,false,@font_face));t
    end
    def appearance_dialog
      return unless allowed_to_change?
      before=orbis_appearance(@orbis_appearance)
      d=Wx::Dialog.new(self,Wx::ID_ANY,'Aparência',size:[500,470],style:Wx::DEFAULT_DIALOG_STYLE|Wx::RESIZE_BORDER);d.set_background_colour(@bg)
      s=Wx::BoxSizer.new(Wx::VERTICAL);choices={}
      [['theme','Tema',THEMES.keys],['accent','Cor de destaque',ACCENTS.keys+['Personalizada']],['font','Fonte',FONTS.keys],['size','Tamanho do texto',SIZES.keys]].each do |key,label,values|
        s.add(colored_label(d,label),0,Wx::TOP|Wx::LEFT,10);c=Wx::Choice.new(d,Wx::ID_ANY,choices:values);c.set_selection(values.index(before[key])||0);choices[key]=[c,values];s.add(c,0,Wx::EXPAND|Wx::ALL,8)
      end
      hex=text(d,'Cor HEX',before['hex']);s.add(colored_label(d,'Cor personalizada (#RRGGBB)'),0,Wx::LEFT,10);s.add(hex,0,Wx::EXPAND|Wx::ALL,8)
      preview=Wx::Panel.new(d);ps=Wx::BoxSizer.new(Wx::VERTICAL);px=Wx::StaticText.new(preview,Wx::ID_ANY,'Seu espaço, do seu jeito.');sample=Wx::StaticText.new(preview,Wx::ID_ANY,'● Sincronizado    + Nova tarefa')
      ps.add(px,0,Wx::ALL,8);ps.add(sample,0,Wx::ALL,8);preview.set_sizer(ps);s.add(preview,0,Wx::EXPAND|Wx::ALL,10)
      current=-> {orbis_appearance(choices.transform_values{|c,arr|arr[c.get_selection]}.merge('hex'=>hex.get_value))}
      paint=-> {a=current.call;colors=THEMES[a['theme']];preview.set_background_colour(Wx::Colour.new(colors[0]));px.set_foreground_colour(Wx::Colour.new(colors[4]));sample.set_foreground_colour(Wx::Colour.new(accessible_accent(a['accent']=='Personalizada' ? a['hex'] : ACCENTS[a['accent']],colors[0])));px.set_font(Wx::Font.new(SIZES[a['size']]+4,Wx::FONTFAMILY_DEFAULT,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_BOLD,false,FONTS[a['font']]));preview.refresh}
      choices.each_value{|c,_|c.evt_choice(c.get_id){paint.call}};hex.evt_text(hex.get_id){paint.call}
      s.add(button(d,'Restaurar padrão'){default=orbis_default_appearance;choices.each{|k,(c,arr)|c.set_selection(arr.index(default[k]))};hex.set_value(default['hex']);paint.call},0,Wx::ALL,8)
      s.add(d.create_button_sizer(Wx::OK|Wx::CANCEL),0,Wx::EXPAND|Wx::ALL,10);d.set_sizer(s);paint.call
      apply_orbis_appearance(current.call,true) if d.show_modal==Wx::ID_OK
    ensure
      d&.destroy
    end
    def refresh_state(force=false)
      return super unless @api.orbis?
      return if @space.empty?||@busy
      sp=@space
      async('Sincronizando…',-> {@api.request('state',space:sp)}) do |data|
        next unless @space==sp
        previous=Array(@state['chatChannels']);incoming=Array(data['chatChannels'])
        lost=previous.any?{|c|c['restricted']&&!incoming.any?{|n|n['id']==c['id']}}
        if lost
          @voice&.cancel;@voice=nil;@images.dispose;@images=ImageCache.new(@api,@queue)
          @channel='general' unless incoming.any?{|x|x['id']==@channel}
          @chat_files=[];@chat_draft=''
          set_status_text('Acesso a uma sala foi alterado.')
        end
        changed=force||data['revision']!=@revision||lost
        @state=data;@revision=data['revision'];set_status_text('● Sincronizado')
        if changed
          @orbis_report=nil
          refresh_tools unless @notes_dirty&&!lost
          refresh_branding
        end
        if changed||@orbis_members.empty?
          async('Consultando equipe…',-> {@api.request('team_members',space:sp)}) do |r|
            next unless sp==@space
            @orbis_members=Array(r['members'])
            @tool_refreshers&.fetch('team',nil)&.call;set_status_text('● Sincronizado')
          end
        end
      end
    end
    def switch_space(id)
      return super unless @api.orbis?
      return if @busy||@space==id
      old=@space;super
      if old!=@space
        @chat_draft='';@chat_files=[];@orbis_members=[];@orbis_report=nil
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
      branding=@state['branding']||{};name=branding['name'].to_s;f=item('files',branding['logoFileId'])
      key=[@space,name,f&&f['sha256']]
      @brand_panel.get_sizer.clear(true)
      if name.empty?&&!f;@brand_panel.hide;@sidebar.layout;return;end
      @brand_panel.show
      if f&&%w[image/png image/jpeg image/webp].include?(f['mime'])
        img=@images.lookup(@space,f){refresh_branding if @space==key[0]&&(@state['branding']||{})['logoFileId']==f['id']}
        if img
          w=[img.get_width,175].min;h=(img.get_height.to_f/img.get_width*w).round.clamp(1,58);ratio=[w.to_f/img.get_width,h.to_f/img.get_height].min
          bm=Wx::Bitmap.new(img.scale((img.get_width*ratio).round.clamp(1,175),(img.get_height*ratio).round.clamp(1,58)))
          @brand_panel.get_sizer.add(Wx::StaticBitmap.new(@brand_panel,Wx::ID_ANY,bm),0,Wx::ALL,6)
        end
      end
      unless name.empty?;l=colored_label(@brand_panel,name);l.wrap(190);@brand_panel.get_sizer.add(l,0,Wx::ALL,6);end
      @brand_panel.layout;@sidebar.layout;update_crumb
    end
    def update_crumb
      super
      name=@state&.dig('branding','name').to_s
      @crumb&.set_label("#{name} · #{active_space_name} / #{LABELS[@layout_model.focused]}") unless name.empty?
    end
    def brand_dialog
      return unless @is_owner&&!@space.empty?
      current=@state['branding']||{};files=rows('files').select{|f|%w[image/png image/jpeg image/webp].include?(f['mime'])&&f['bytes'].to_i<=2*1024*1024&&(f['channelId']||'general')=='general'}
      labels=['Sem logo','Enviar novo logo…']+files.map{|f|"#{f['filename']} · #{f['id'][0,6]}"}
      initial=files.index{|f|f['id']==current['logoFileId']}
      result=form('Identidade da empresa',[['name','Nome da empresa',current['name']||'',''],['logo','Logo (PNG/JPEG/WebP até 2 MiB, máx. 2048 px)',initial ? labels[initial+2] : labels[0],labels]])
      return unless result
      logo='';path=nil
      if result['logo']==labels[1];path=pick_files.first;return unless path;raise 'Escolha uma imagem PNG/JPEG/WebP de até 2 MiB.' unless %w[.png .jpg .jpeg .webp].include?(File.extname(path).downcase)&&File.size(path)<=2*1024*1024
      elsif result['logo']!=labels[0];logo=files[labels.index(result['logo'])-2]['id'];end
      sp=@space
      async('Salvando identidade…',-> {logo=@api.upload(sp,path)['id'] if path;@api.request('workspace_branding',space:sp,body:{'name'=>result['name'],'logoFileId'=>logo})}){refresh_state(true)}
    end
    def profile
      return super unless @api.orbis?
      current=@session['profile']||{};f=form('Meu perfil',[['name','Nome',current['name']||'',''],['position','Cargo (informativo)',current['position']||'',''],['company','Empresa',current['company']||'',''],['avatar','Avatar',AVATARS.fetch(current['avatar']||'initials','Iniciais'),AVATARS.values]])
      return unless f
      f['avatar']=AVATARS.key(f['avatar'])||'initials'
      async('Salvando perfil…',-> {@api.request('profile_update',body:f)}){|r|@session['profile']=r['profile'];refresh_state(true)}
    end
    def token_dialog(title,code,desc)
      d=Wx::Dialog.new(self,Wx::ID_ANY,title,size:[530,590]);d.set_background_colour(@bg);s=Wx::BoxSizer.new(Wx::VERTICAL)
      intro=colored_label(d,desc);intro.wrap(460);s.add(intro,0,Wx::EXPAND|Wx::ALL,10)
      begin
        matrix=PairingQR.encode(code);factor=matrix.size>60 ? 3 : 4;n=(matrix.size+8)*factor
        qr=Wx::Panel.new(d);qr.set_min_size([n,n]);qr.set_background_colour(Wx::Colour.new('#ffffff'))
        qr.evt_paint do
          qr.paint do |dc|
            dc.set_background(Wx::Brush.new(Wx::Colour.new('#ffffff')));dc.clear;dc.set_brush(Wx::Brush.new(Wx::Colour.new('#000000')));dc.set_pen(Wx::Pen.new(Wx::Colour.new('#000000'),1,Wx::PenStyle::PENSTYLE_TRANSPARENT))
            matrix.each_with_index{|r,y|r.each_with_index{|dark,x|dc.draw_rectangle((x+4)*factor,(y+4)*factor,factor,factor) if dark}}
          end
        end
        s.add(qr,0,Wx::ALIGN_CENTER_HORIZONTAL|Wx::ALL,8)
      rescue ArgumentError
      end
      control=text(d,'Código',code,multi:true);control.set_editable(false);s.add(control,1,Wx::EXPAND|Wx::ALL,8)
      s.add(button(d,'Copiar código'){Wx::Clipboard.open{|cb|cb.set_data(Wx::TextDataObject.new(code))};set_status_text('Código copiado.')},0,Wx::ALL,8)
      s.add(d.create_button_sizer(Wx::CLOSE),0,Wx::EXPAND|Wx::ALL,8);d.set_sizer(s);d.show_modal
    ensure
      d&.destroy
    end
    def invite_member
      return unless @is_owner&&@api.owner_host&&!@space.empty?
      f=form('Convidar membro',[['label','Nome da pessoa','',''],['role','Permissão','write',%w[write read]]]);return unless f
      sp=@space
      async('Criando convite…',-> {
        local=@api.local('/orbis/local');code=Array(local['pairingCodes']).map{|x|x['code']}.find{|x|x.to_s.match?(/\Aorbis1\|[^|]+\|[0-9a-f]{64}\|[A-Za-z0-9_-]{32,160}\z/)}
        raise 'Nenhuma rede privada disponível. Conecte o computador e reabra o Orbis.' unless code
        r=@api.request('space_token',body:f.merge('spaceId'=>sp));parts=code.split('|');parts[-1]=r.fetch('token');parts.join('|')
      }){|code|token_dialog('Convite individual',code,'Envie somente a esta pessoa. O convite dá acesso apenas ao espaço escolhido; use na mesma rede privada.');refresh_state(true)}
    end
    def team(p,s)
      return super unless @api.orbis?
      branding=@state['branding']||{};s.add(colored_label(p,branding['name'],large:true),0,Wx::ALL,5) unless branding['name'].to_s.empty?
      toolbar(p,s,[['+ Equipe',@is_owner,-> {new_space}],['Convidar',@is_owner&&@api.owner_host,-> {invite_member}],['Perfil',true,-> {profile}],['Identidade',@is_owner,-> {brand_dialog}]])
      commands=@is_owner ? {'Revogar acesso'=>->(m){next if m['role']=='owner'||!m['active'];if confirm("Revogar #{m['name']}? O histórico de atribuições será mantido.");async('Revogando…',-> {@api.request('space_token_revoke',body:{'id'=>m['id']})}){refresh_state(true)};end}} : {}
      list(p,s,'members',[['Membro',170,->(m){(AVATARS[m['avatar']]||'')+' '+m['name'].to_s}],['Cargo',120,->(m){m['position']}],['Empresa',120,->(m){m['company']}],['Permissão',100,->(m){m['role']}],['Estado',85,->(m){m['active'] ? 'Ativo' : 'Revogado'}]],@orbis_members,commands)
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
    def task_row(parent,v,r,compact:false)
      row=super
      if @api.orbis?&&row.respond_to?(:get_sizer)
        who=Wx::BoxSizer.new(Wx::VERTICAL)
        creator=r['createdByName'].to_s;assignee=r['assigneeName'].to_s
        a=small_label(row,creator.empty? ? 'Criador não registrado' : "Criado por #{creator}",points:8);a.wrap(145)
        b=small_label(row,assignee.empty? ? 'Sem responsável' : "Responsável: #{assignee}",points:8);b.wrap(145)
        who.add(a,0,Wx::ALL,2);who.add(b,0,Wx::ALL,2);row.get_sizer.insert(2,who,0,Wx::ALIGN_CENTER_VERTICAL|Wx::ALL,5);row.layout
      end
      row
    end
    def edit_task(t=nil)
      return super unless @api.orbis?
      return unless @write
      t||={'id'=>uid,'title'=>'','description'=>'','priority'=>'normal','status'=>'todo','recurrence'=>'none','dueDate'=>'','startDate'=>'','dueTime'=>'','startTime'=>'','project'=>'','noteId'=>'','parentId'=>''}
      cols=Array(@state['kanbanColumns']);cols=WorkspaceFrame::TASK_STATUS.map{|id,title|{'id'=>id,'title'=>title,'kind'=>id}} if cols.empty?
      colnames=cols.map{|c|"#{c['title']} · #{c['id'][0,6]}"};ci=cols.index{|c|c['id']==t['kanbanColumnId']}||cols.index{|c|c['id']==t['status']}||cols.index{|c|c['kind']==t['status']}||0
      people=@orbis_members.select{|m|m['active']&&%w[owner write].include?(m['role'])};old=@orbis_members.find{|m|m['id']==t['assigneeId']}
      people<<old if old&&!people.include?(old);labels=['Sem responsável']+people.map{|m|"#{m['name']} · #{m['id'][0,6]}"}
      assignee=people.index{|m|m['id']==t['assigneeId']}
      notes=rows('notes');notenames=['Sem nota']+notes.map{|n|"#{n['title']} · #{n['id'][0,6]}"};ni=notes.index{|n|n['id']==t['noteId']}
      fields=[['title','Título',t['title'],''],['description','Descrição',t['description'],:multi],['priority','Prioridade',t['priority'],WorkspaceFrame::PRIORITIES.keys],['column','Coluna do Kanban',colnames[ci],colnames],['assignee','Responsável',assignee ? labels[assignee+1] : labels[0],labels],['startDate','Início (AAAA-MM-DD)',t['startDate'],''],['startTime','Hora início (HH:MM)',t['startTime'],''],['dueDate','Prazo (AAAA-MM-DD)',t['dueDate'],''],['dueTime','Hora prazo (HH:MM)',t['dueTime'],''],['recurrence','Repetição',t['recurrence']||'none',WorkspaceFrame::RECURRENCES],['project','Projeto',t['project'],''],['note','Nota vinculada',ni ? notenames[ni+1] : notenames[0],notenames]]
      f=form('Tarefa',fields);return unless f
      col=cols[colnames.index(f.delete('column'))];i=labels.index(f.delete('assignee'));n=notenames.index(f.delete('note'))
      f['kanbanColumnId']=col['id'];f['status']=col['kind'];f['assigneeId']=i==0 ? '' : people[i-1]['id'];f['noteId']=n==0 ? '' : notes[n-1]['id']
      updated=t.merge(f);f['status']=='done'&&t['status']!='done' ? action('task_complete',{'id'=>t['id'],'item'=>updated}) : mutate('task',updated)
    end
    def chat(p,s)
      return super unless @api.orbis?
      channels=Array(@state['chatChannels']);channels=[{'id'=>'general','title'=>'Geral','restricted'=>false}] if channels.empty?
      @channel='general' unless channels.any?{|c|c['id']==@channel}
      current=channels.find{|c|c['id']==@channel};return unless current
      @chat_files||=[];@chat_draft||=''
      sp=@space;room=@channel
      names=channels.map{|c|(c['restricted'] ? '↳ Privada · ' : '# ')+c['title']}
      selector=Wx::Choice.new(p,Wx::ID_ANY,choices:names);selector.set_selection(channels.index(current))
      selector.evt_choice(selector.get_id) do |_|
        target=channels[selector.get_selection]
        if !target||@busy||@voice
          selector.set_selection(channels.index(current));set_status_text('Conclua o envio ou gravação antes de trocar de sala.');next
        end
        if !@chat_draft.to_s.empty?||!@chat_files.empty?
          unless confirm('Descartar o rascunho e a seleção de anexos desta sala? Os arquivos originais já enviados permanecem salvos.');selector.set_selection(channels.index(current));next;end
        end
        @channel=target['id'];@chat_draft='';@chat_files=[];@tool_refreshers['chat'].call
      end
      s.add(selector,0,Wx::EXPAND|Wx::ALL,7);s.add(colored_label(p,current['restricted'] ? 'Sala privada · acesso por convite' : 'Geral · todos os membros do espaço'),0,Wx::ALL,5)
      messages=rows('messages').select{|m|(m['channelId']||'general')==room}.sort_by{|m|m['createdAt'].to_s}
      sc=Wx::ScrolledWindow.new(p);sc.set_background_colour(@bg);sc.set_scroll_rate(0,14);ms=Wx::BoxSizer.new(Wx::VERTICAL);sc.set_sizer(ms)
      messages.each do |m|
        card=Wx::Panel.new(sc);card.set_background_colour(@surface);cs=Wx::BoxSizer.new(Wx::VERTICAL);card.set_sizer(cs)
        own=m['authorId']==@session.dig('profile','id');author=@orbis_members.find{|x|x['id']==m['authorId']}
        avatar=AVATARS[m['authorAvatar']||author&.fetch('avatar','initials')]||''
        who=colored_label(card,"#{avatar} #{own ? 'Você · ' : ''}#{m['authorName']||author&.fetch('name','Membro')||'Autor não registrado'}   #{m['createdAt'].to_s[0,16]}")
        cs.add(who,0,Wx::ALL,7)
        detail=[author&&author['position'],author&&author['company']].compact.reject(&:empty?).join(' · ');cs.add(colored_label(card,detail),0,Wx::LEFT|Wx::RIGHT,7) unless detail.empty?
        body=colored_label(card,m['text'].to_s);body.wrap([[p.get_client_size.width*0.72,560].min.to_i,140].max);cs.add(body,0,Wx::ALL,7)
        Array(m['fileIds']).each do |id|
          f=item('files',id);next unless f&&(f['channelId']||'general')==room
          if f['mime'].to_s.start_with?('image/')
            img=@images.lookup(sp,f){@tool_refreshers['chat'].call if sp==@space&&room==@channel&&!card.being_deleted?&&item('files',id)}
            if img
              w=[img.get_width,225].min;h=(img.get_height.to_f/img.get_width*w).round.clamp(1,200)
              bitmap=Wx::StaticBitmap.new(card,Wx::ID_ANY,Wx::Bitmap.new(img.scale(w,h)));bitmap.evt_left_dclick{|_|save_file(f)};cs.add(bitmap,0,Wx::ALL,7)
            end
          end
          cs.add(button(card,"↓ #{f['filename']}"){save_file(f)},0,Wx::ALL,5)
          cs.add(button(card,'▶ Ouvir áudio'){play_attachment(f)},0,Wx::ALL,5) if f['mime'].to_s.start_with?('audio/')&&NativeVoice.windows?
        end
        if @write&&(own||@is_owner)
          card.evt_right_down do |_|
            commands={}
            if own;commands['Editar mensagem']=-> {f=form('Editar mensagem',[['text','Mensagem',m['text'],:multi]]);mutate('message',m.merge(f)) if f};end
            commands['Excluir mensagem']=-> {mutate('message',{'id'=>m['id']},'delete') if confirm('Mover mensagem à lixeira? Os arquivos permanecem salvos.')}
            show_context(card,commands)
          end
        end
        row=Wx::BoxSizer.new(Wx::HORIZONTAL)
        own ? row.add_stretch_spacer : nil;row.add(card,0,Wx::ALL,5);row.add_stretch_spacer unless own
        ms.add(row,0,Wx::EXPAND)
      end
      ms.add(colored_label(sc,'Nenhuma mensagem nesta sala.'),0,Wx::ALL,8) if messages.empty?
      sc.fit_inside;s.add(sc,1,Wx::EXPAND|Wx::ALL,5);sc.scroll(0,sc.get_virtual_size.height/14) rescue nil
      input=text(p,'',@chat_draft,multi:true);input.set_editable(@write);s.add(input,0,Wx::EXPAND|Wx::ALL,4)
      input.evt_text(input.get_id){@chat_draft=input.get_value if sp==@space&&room==@channel}
      add=->(paths){next unless sp==@space&&room==@channel&&@write;upload_files(paths,channel:room){|fs|if sp==@space&&room==@channel;@chat_files+=fs.select{|f|(f['channelId']||'general')==room}.map{|f|f['id']};@tool_refreshers['chat'].call;end}}
      send=-> {next unless @write&&sp==@space&&room==@channel;content=input.get_value;ids=@chat_files.dup;next if content.strip.empty?&&ids.empty?;mutate('message',{'id'=>uid,'text'=>content,'fileIds'=>ids,'channelId'=>room}){if sp==@space&&room==@channel;@chat_files=[];@chat_draft='';end}}
      toolbar(p,s,[['+ Anexos',@write,-> {add.call(pick_files)}],['Enviar',@write,send],['Gerenciar salas',@is_owner,-> {edit_channels(channels)}]])
      voice=drag_handle(p,'● Segure para gravar áudio');voice.set_min_size([200,33]);s.add(voice,0,Wx::ALL,5)
      if @write
        voice.evt_left_down do |_|
          guarded do
            next if @voice||@busy||sp!=@space||room!=@channel
            @voice=NativeVoice.new;@voice.start;@voice_origin=Wx.get_mouse_position.x;@voice_space=sp;@voice_channel=room
            voice.capture_mouse unless voice.has_capture?;set_status_text('● Gravando… arraste para esquerda para cancelar')
          end
        end
        voice.evt_motion do |_|
          if @voice&&Wx.get_mouse_position.x<@voice_origin-90;@voice.cancel;@voice=nil;voice.release_mouse if voice.has_capture?;set_status_text('Gravação cancelada.');end
        end
        voice.evt_left_up do |_|
          if @voice
            rec=@voice;@voice=nil;voice.release_mouse if voice.has_capture?
            guarded do
              path=rec.finish;vspace=@voice_space;vroom=@voice_channel
              if vspace!=@space||vroom!=@channel;File.delete(path) if File.exist?(path);next;end
              async('Enviando áudio original…',-> {begin;f=@api.upload(vspace,path,channel:vroom);@api.request('mutate',space:vspace,body:{'entity'=>'message','op'=>'upsert','item'=>{'id'=>uid,'text'=>'','fileIds'=>[f['id']],'channelId'=>vroom}});ensure;File.delete(path) if File.exist?(path);end}){refresh_state(true)}
            end
          end
        end
        voice.evt_mouse_capture_lost{|_|@voice&.cancel;@voice=nil} if voice.respond_to?(:evt_mouse_capture_lost)
        p.set_drop_target(WorkspaceFrame::FileDrop.new(add))
      end
      s.add(colored_label(p,"Anexos selecionados: #{@chat_files.size}"),0,Wx::ALL,4)
    end
    def edit_channels(channels)
      return super unless @api.orbis?
      return unless @is_owner
      old=Marshal.load(Marshal.dump(channels));draft=Marshal.load(Marshal.dump(channels))
      d=Wx::Dialog.new(self,Wx::ID_ANY,'Gerenciar salas de chat',size:[620,580],style:Wx::DEFAULT_DIALOG_STYLE|Wx::RESIZE_BORDER)
      d.set_background_colour(@bg);outer=Wx::BoxSizer.new(Wx::VERTICAL);sc=Wx::ScrolledWindow.new(d);sc.set_scroll_rate(0,12);list_sizer=Wx::BoxSizer.new(Wx::VERTICAL);sc.set_sizer(list_sizer)
      redraw=nil
      redraw=-> {
        list_sizer.clear(true)
        draft.each do |room|
          p=Wx::Panel.new(sc);p.set_background_colour(@surface);s=Wx::BoxSizer.new(Wx::VERTICAL);p.set_sizer(s)
          name=text(p,'Nome',room['title']);name.evt_text(name.get_id){room['title']=name.get_value};s.add(name,0,Wx::EXPAND|Wx::ALL,6)
          if room['id']=='general';s.add(colored_label(p,'Geral: todos os membros têm acesso.'),0,Wx::ALL,6)
          else
            s.add(colored_label(p,'Sala privada • selecione os participantes'),0,Wx::ALL,6)
            room['memberIds']=Array(room['memberIds']).select{|id|@orbis_members.any?{|m|m['id']==id&&m['active']}}
            @orbis_members.select{|m|m['active']&&m['role']!='owner'}.each do |m|
              ck=Wx::CheckBox.new(p,Wx::ID_ANY,"#{m['name']} · #{m['position']}");ck.set_foreground_colour(@fg);ck.set_value(room['memberIds'].include?(m['id']))
              ck.evt_checkbox(ck.get_id){ck.get_value ? (room['memberIds']<<m['id'];room['memberIds'].uniq!) : room['memberIds'].delete(m['id'])}
              s.add(ck,0,Wx::ALL,5)
            end
            s.add(button(p,'Remover sala vazia'){if Array(@state['messages']).any?{|m|(m['channelId']||'general')==room['id']}||Array(@state['files']).any?{|f|f['channelId']==room['id']};set_status_text('Esta sala contém mensagens ou arquivos.');elsif confirm('Remover esta sala vazia?');draft.delete(room);redraw.call;end},0,Wx::ALL,5)
          end
          list_sizer.add(p,0,Wx::EXPAND|Wx::ALL,5)
        end
        sc.fit_inside;sc.layout
      }
      redraw.call;outer.add(sc,1,Wx::EXPAND|Wx::ALL,5)
      outer.add(button(d,'+ Nova sala privada'){result=form('Nova sala',[['title','Nome','','']]);if result&&draft.length<60;draft<<{'id'=>uid,'title'=>result['title'],'restricted'=>true,'memberIds'=>[]};redraw.call;end},0,Wx::ALL,8)
      outer.add(d.create_button_sizer(Wx::OK|Wx::CANCEL),0,Wx::EXPAND|Wx::ALL,8);d.set_sizer(outer)
      return unless d.show_modal==Wx::ID_OK
      action('chat_channels',{'channels'=>draft,'expectedChannels'=>old})
    ensure
      d&.destroy
    end
    def manager(p,s)
      return super unless @api.orbis?
      return unless @is_owner
      toolbar(p,s,%w[7 30 90 0].map{|days|[days=='0' ? 'Tudo' : days+' dias',true,-> {@orbis_report_days=days;@orbis_report=nil;@orbis_report_key=nil;@tool_refreshers['manager'].call}]}+[['Atualizar',true,-> {@orbis_report=nil;@orbis_report_key=nil;@tool_refreshers['manager'].call}]])
      report=@orbis_report
      unless report
        s.add(colored_label(p,'Consultando relatório gerencial…'),0,Wx::ALL,8)
        key=[@space,@revision,@orbis_report_days];sp=@space;days=@orbis_report_days
        unless @busy||@orbis_report_key==key
          @orbis_report_key=key
          async('Consultando relatório…',-> {@api.request('manager_report',space:sp,query:{'days'=>days})}) do |r|
            @orbis_report_key=nil
            next unless sp==@space&&days==@orbis_report_days
            @orbis_report=r;@tool_refreshers['manager'].call
          end
        end
        return
      end
      t=report['totals']||{}
      sc=Wx::ScrolledWindow.new(p);sc.set_scroll_rate(0,12);sc.set_background_colour(@bg);ss=Wx::BoxSizer.new(Wx::VERTICAL);sc.set_sizer(ss)
      cols=Wx::GridSizer.new(0,2,5,5)
      [['Tarefas','tasks'],['Concluídas','done'],['Em aberto','open'],['Em atraso','overdue'],['Conclusão (%)','completionRate'],['Concluídas no período','completedInPeriod'],['Tempo total médio (h)','avgElapsedHours'],['Tempo em andamento (h)','avgFlowHours']].each do |title,k|
        box=Wx::Panel.new(sc);box.set_background_colour(@surface);bs=Wx::BoxSizer.new(Wx::VERTICAL);box.set_sizer(bs);bs.add(colored_label(box,title),0,Wx::ALL,5);bs.add(colored_label(box,t[k].nil? ? '—' : t[k].to_s,large:true),0,Wx::LEFT|Wx::BOTTOM,6);cols.add(box,1,Wx::EXPAND)
      end
      ss.add(cols,0,Wx::EXPAND|Wx::ALL,7)
      explanation=colored_label(sc,'Tempo transcorrido do ciclo, não horas trabalhadas. Sem timestamps: —. Atribuição e autoria da conclusão são medidas distintas.');explanation.wrap([p.get_client_size.width-20,180].max);ss.add(explanation,0,Wx::ALL,8)
      ss.add(colored_label(sc,'Resultados por pessoa',large:true),0,Wx::ALL,5)
      members=Array(report['members']).sort_by{|m|[-m['completedInPeriod'].to_i,m['name'].to_s]}
      members.each_with_index do |m,i|
        panel=Wx::Panel.new(sc);panel.set_background_colour(@surface);bs=Wx::BoxSizer.new(Wx::VERTICAL);panel.set_sizer(bs)
        bs.add(colored_label(panel,"#{i+1}. #{m['name']}"),0,Wx::ALL,5);bs.add(colored_label(panel,"#{m['assigned']} atribuídas · #{m['done']} concluídas · #{m['overdue']} atrasadas"),0,Wx::ALL,5)
        g=Wx::Gauge.new(panel,Wx::ID_ANY,100);g.set_value(m['completionRate'].to_f.round.clamp(0,100));bs.add(g,0,Wx::EXPAND|Wx::ALL,5)
        bs.add(colored_label(panel,"#{m['completedInPeriod']} atribuídas concluídas no período · #{m['completedBy']} concluídas pela pessoa"),0,Wx::ALL,5)
        bs.add(colored_label(panel,"Ciclo: #{m['avgElapsedHours']||'—'} h · Fluxo: #{m['avgFlowHours']||'—'} h"),0,Wx::ALL,5);ss.add(panel,0,Wx::EXPAND|Wx::ALL,5)
      end
      ss.add(colored_label(sc,'Conclusões por dia',large:true),0,Wx::ALL,5)
      daily=Array(report['daily']);maximum=[daily.map{|d|d['completed'].to_i}.max.to_i,1].max
      plot=Wx::Panel.new(sc);plot.set_min_size([240,160]);plot.set_background_colour(@surface);plot.evt_paint do
        plot.paint do |dc|
          dc.set_background(Wx::Brush.new(@surface));dc.clear;dc.set_brush(Wx::Brush.new(@accent));dc.set_pen(Wx::Pen.new(@accent));w=plot.get_client_size.width;h=plot.get_client_size.height;step=w.to_f/[daily.length,1].max
          daily.each_with_index{|d,i|bar=(d['completed'].to_i.to_f/maximum*(h-26)).round;dc.draw_rectangle((i*step).round,h-21-bar,[step.floor-2,1].max,[bar,1].max)}
        end
      end
      ss.add(plot,0,Wx::EXPAND|Wx::ALL,7);sc.fit_inside;s.add(sc,1,Wx::EXPAND)
      s.add(button(p,'Exportar CSV'){export_report(report)},0,Wx::ALL,5)
    end
    def export_report(report)
      d=Wx::FileDialog.new(self,'Salvar relatório',default_file:'orbis-relatorio.csv',wildcard:'CSV (*.csv)|*.csv',style:Wx::FD_SAVE|Wx::FD_OVERWRITE_PROMPT);return unless d.show_modal==Wx::ID_OK
      cols=%w[name assigned done open overdue completionRate completedInPeriod completedBy avgElapsedHours avgFlowHours]
      safe=->(v){v=v.to_s;/\A[=+@-]/.match?(v) ? "'"+v : v}
      CSV.open(d.get_path,'wb',col_sep:';'){|csv|csv<<cols;Array(report['members']).each{|m|csv<<cols.map{|k|safe.call(m[k])}}};set_status_text('Relatório exportado.')
    ensure;d&.destroy;end
    def directory_picker(title,initial='')
      d=Wx::DirDialog.new(self,title,default_path:initial,style:Wx::DD_DEFAULT_STYLE|Wx::DD_DIR_MUST_EXIST);d.show_modal==Wx::ID_OK ? d.get_path : nil
    ensure;d&.destroy;end
    def pair_phone
      return unless @api.owner_host
      async('Consultando códigos…',-> {@api.local('/orbis/local')}) do |r|
        codes=Array(r['pairingCodes']);if codes.empty?;Wx.message_box('Conecte o PC à rede privada e reabra o Orbis.','Parear celular',Wx::OK,self);next;end
        if codes.size>1;addresses=codes.map{|c|c['address']};f=form('Escolher rede',[['address','Rede compartilhada',addresses.first,addresses]]);next unless f;code=codes[addresses.index(f['address'])]['code'];else;code=codes.first['code'];end
        token_dialog('Parear celular',code,'Abra o Orbis no Android, na mesma rede Wi-Fi. Cole o código. Mantenha o computador anfitrião ligado.')
      end
    end
    def central_storage
      return unless @api.owner_host
      async('Consultando armazenamento…',-> {@api.local('/orbis/storage')}) do |info|
        path=directory_picker("Escolha uma pasta existente e vazia",info['path'].to_s);next unless path
        next unless confirm("Migrar dados de #{info['path']} para #{path}? A pasta original será mantida. Um único computador pode hospedar o armazenamento central. Após a cópia verificada, reabra o Orbis.")
        async('Copiando e verificando…',-> {@api.local('/orbis/storage',body:{'folder'=>path,'confirm'=>true})}){|result|Wx.message_box("Armazenamento migrado: #{result['path']}\nReabra o Orbis.",'Armazenamento',Wx::OK,self);close}
      end
    end
    def backup_workspace
      return unless @api.owner_host
      path=directory_picker('Escolha uma pasta local ou sincronizada com o Google Drive');return unless path
      return unless confirm('Criar uma cópia ZIP sem criptografia? Ela contém registros e arquivos privados. Se a pasta estiver ligada ao Google Drive, a cópia poderá ser enviada a essa conta.')
      async('Criando backup…',-> {@api.local('/orbis/backup',body:{'folder'=>path,'confirm'=>true})}){|r|Wx.message_box("Backup criado em #{r['path']}\nSHA-256: #{r['sha256']}",'Backup',Wx::OK,self)}
    end
    def join_team
      f=form('Participar de equipe existente',[['code','Código do convite','','']]);return unless f
      return unless confirm('Vincular a equipe? Seus dados locais permanecem separados. Será necessário reabrir o Orbis.')
      async('Conectando…',-> {@api.local('/orbis/team/join',body:{'code'=>f['code'].strip})}){|_|Wx.message_box('Equipe vinculada. Abra o Orbis novamente.','Equipes',Wx::OK,self);close}
    end
    def tour
      steps=[
        ['Bem-vindo ao Orbis','Use o menu lateral para abrir uma ferramenta ou trocar de espaço. Os dados ficam no seu computador ou no anfitrião da equipe.'],
        ['Organização modular','Arraste pelo puxador ⠿ em direção à borda de um painel. Até quatro ferramentas podem ficar juntas; arraste as divisórias para ajustar o tamanho.'],
        ['Tarefas em conjunto','Tarefas, Kanban, calendário e cronograma compartilham os mesmos registros. Configure prazo, prioridade ou responsável.'],
        ['Notas e arquivos','Conecte notas, organize referências, troque mensagens e anexos originais em salas de chat.'],
        ['Rede privada',@api.owner_host ? 'Pareie o celular, convide colegas, escolha a pasta central e crie backups em Configurações.' : 'O computador anfitrião deve permanecer ligado na rede privada. Seu perfil identifica você no espaço.']
      ]
      d=Wx::Dialog.new(self,Wx::ID_ANY,'Tour do Orbis',size:[480,300]);d.set_background_colour(@bg);d.evt_char_hook{|e|if e.get_key_code==Wx::K_ESCAPE;d.end_modal(Wx::ID_CANCEL);else;e.skip;end};s=Wx::BoxSizer.new(Wx::VERTICAL);idx=0
      title=colored_label(d,'',large:true);body=colored_label(d,'');step=colored_label(d,'')
      s.add(step,0,Wx::EXPAND|Wx::ALL,10);s.add(title,0,Wx::EXPAND|Wx::ALL,10);s.add(body,1,Wx::EXPAND|Wx::ALL,10)
      row=Wx::BoxSizer.new(Wx::HORIZONTAL);back=nil;next_button=nil;draw=-> {step.set_label("GUIA RÁPIDO · #{idx+1}/#{steps.length}");title.set_label(steps[idx][0]);body.set_label(steps[idx][1]);body.wrap(430);back&.enable(idx>0);next_button&.set_label(idx==steps.length-1 ? 'Concluir' : 'Próximo');d.layout}
      back=button(d,'Voltar'){idx=[idx-1,0].max;draw.call};row.add(back,0,Wx::ALL,4);row.add(button(d,'Pular'){d.end_modal(Wx::ID_CANCEL)},0,Wx::ALL,4)
      next_button=button(d,'Próximo'){if idx==steps.length-1;d.end_modal(Wx::ID_OK);else;idx+=1;draw.call;end};row.add(next_button,0,Wx::ALL,4)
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
        async('Consultando pasta inicial…',-> {@api.local('/orbis/storage')}) do |r|
          if r['external'];mark_orbis('storage.done')
          else
            f=form('Onde deseja salvar seus dados?',[['path','Pasta padrão atual',r['path'],''],['choice','Escolha','Usar pasta padrão',['Usar pasta padrão','Escolher outra pasta / NAS','Entrar em equipe existente','Decidir depois']]])
            case f&&f['choice'];when 'Usar pasta padrão';mark_orbis('storage.done');when 'Escolher outra pasta / NAS';central_storage;when 'Entrar em equipe existente';join_team;end
          end
          tour unless marked_orbis?('tour.done')||@busy
        end
      elsif !marked_orbis?('tour.done')
        tour
      end
    end
    def settings
      return super unless @api.orbis?
      menu=Wx::Menu.new
      entries={'Verificar atualizações'=>-> {check_desktop_update(true)},'Atualizar sessão'=>-> {refresh_state(true)},'Personalizar aparência'=>-> {appearance_dialog},'Meu perfil'=>-> {profile},'Primeiros passos'=>-> {orbis_first_access},'Rever tour'=>-> {tour},'Voltar a um painel'=>-> {@layout_model.reset;render_layout}}
      if @is_owner
        entries['Identidade da empresa']=-> {brand_dialog}
        entries['Cota de armazenamento']=-> {f=form('Armazenamento',[['quota','Limite em GiB','60',''],['warning','Alerta em GiB','15','']]);if f;async('Salvando cota…',-> {@api.request('storage_config',body:{'quotaBytes'=>f['quota'].to_i*1073741824,'warningBytes'=>f['warning'].to_i*1073741824})}){};end}
      end
      if @api.owner_host
        entries.merge!('Parear celular'=>-> {pair_phone},'Participar de equipe existente'=>-> {join_team},'Convidar membro'=>-> {invite_member},'Armazenamento central / NAS'=>-> {central_storage},'Backup / Google Drive'=>-> {backup_workspace},'Encerrar servidor'=>-> {if confirm('Desconectar dispositivos e encerrar o servidor?');async('Encerrando…',-> {@api.local('/orbis/native/stop',body:{})}){|_|close};end})
      end
      entries.each{|label,fn|id=next_id;menu.append(id,label);evt_menu(id){guarded(&fn)}}
      @sidebar.popup_menu(menu)
    ensure
      menu&.destroy
    end
  end
end
if defined?(WorkspaceNative::WorkspaceFrame)
  WorkspaceNative::WorkspaceFrame.prepend(WorkspaceNative::OrbisFeatures) unless WorkspaceNative::WorkspaceFrame.ancestors.include?(WorkspaceNative::OrbisFeatures)
end
