# frozen_string_literal: true
require_relative 'native_i18n'
require 'tmpdir'
[File.join(__dir__,'vendor'),File.expand_path('../vendor',__dir__)].each{|root|Dir.glob(File.join(root,'*','lib')).each{|path|$LOAD_PATH.unshift(path)}}
module WorkspaceNative
  module AiWorkspace
    # Wheel chaining: native nested scroll controls otherwise swallow the
    # wheel at their limit and make the composer below the history unreachable.
    def ai_scroll_chain(inner,page,step,remember)
      handler=->(e) do
        origin=inner.get_view_start;oy=origin.respond_to?(:y) ? origin.y : origin[1]
        vs=inner.get_virtual_size;cs=inner.get_client_size;vh=vs.respond_to?(:height) ? vs.height : vs[1];ch=cs.respond_to?(:height) ? cs.height : cs[1]
        maximum=[((vh-ch)/step.to_f).ceil,0].max;delta=e.get_wheel_rotation>0 ? -3 : 3
        if maximum.zero?||(delta<0&&oy<=0)||(delta>0&&oy>=maximum)
          outer=page.get_view_start;y=outer.respond_to?(:y) ? outer.y : outer[1]
          page.scroll(0,[y+delta,0].max);call_after{remember.call}
        else;e.skip;end
      end
      inner.evt_mousewheel(&handler);handler
    end
    def ai(p,s)
      @ai_mode||='off';@ai_model||='';@ai_context||={'notes'=>[],'tasks'=>[],'files'=>[]}
      ai_allowed=!@api.orbis?||@is_owner
      choices=ai_allowed ? [WorkspaceNative::I18n.mark('Desligada',"Desligada"),WorkspaceNative::I18n.mark('Local · Ollama',"Local · Ollama")] : [WorkspaceNative::I18n.mark('Desligada',"Desligada")];choices<<WorkspaceNative::I18n.mark('Online · OpenAI API',"Online · OpenAI API") if ai_allowed&&@session.dig('ai','onlineAvailable')
      unless ai_allowed;@ai_key='';@ai_model='';@ai_draft='';@ai_manual='';end
      modes=%w[off local online];@ai_mode='off' if !modes.first(choices.size).include?(@ai_mode)
      page,v=scroll_rows(p,s);sp=@space;@ai_outer_scroll||={};@debug_ai_page=page if @debug_file
      remember_scroll=-> {if native_window_alive?(page)&&@space==sp;o=page.get_view_start;@ai_outer_scroll[sp]=o.respond_to?(:y) ? o.y : o[1];write_debug if @debug_file;end}
      page.evt_scrollwin{|e|e.skip;call_after{remember_scroll.call}};page.evt_mousewheel{|e|e.skip;call_after{remember_scroll.call}}
      cfg=bordered_card(page,@bg);cfg.instance_variable_set(:@visual_radius,0);cfg.instance_variable_set(:@visual_border_colour,@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? orbis_tone('#40515a') : Wx::Colour.new('#333333'));cv=Wx::BoxSizer.new(Wx::VERTICAL);cfg.set_sizer(cv)
      if @debug_file;ai_debug_timer=Wx::Timer.new(page);page.evt_timer(ai_debug_timer.get_id){write_debug if native_window_alive?(page)&&page.is_shown_on_screen};ai_debug_timer.start(150);page.evt_window_destroy{|e|ai_debug_timer.stop if e.get_event_object==page;e.skip};end
      cv.add_spacer(20);cv.add(small_label(cfg,WorkspaceNative::I18n.mark('Modo de IA',"Modo de IA"),@fg,points:9),0,Wx::LEFT|Wx::RIGHT,14);cv.add_spacer(5)
      sel=choice_control(cfg,Wx::ID_ANY,choices:choices);@debug_ai_mode=sel if @debug_file;@ai_mode_control=sel;sel.set_min_size([-1,44]);sel.set_selection(modes.index(@ai_mode));sel.enable(ai_allowed&&!@ai_submit_pending);sel.evt_choice(sel.get_id){|_|@ai_mode=modes[sel.get_selection];@ai_key='';@ai_model='';@ai_outer_scroll[sp]=0;@nav['ai']&.refresh;@tool_refreshers['ai'].call};cv.add(sel,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,14);cv.add_spacer(3)
      privacy=small_label(cfg,WorkspaceNative::I18n.mark('As funções de notas, tarefas, calendário, chat e arquivos não dependem da IA. Nenhuma ação será executada automaticamente.',"As funções de notas, tarefas, calendário, chat e arquivos não dependem da IA. Nenhuma ação será executada automaticamente."));privacy.wrap([tool_width('ai')-90,170].max);cv.add(privacy,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,14)
      if @ai_mode=='off'
        cv.add(small_label(cfg,ai_allowed ? WorkspaceNative::I18n.mark('IA desligada. Selecione um modo quando quiser usá-la.',"IA desligada. Selecione um modo quando quiser usá-la.") : WorkspaceNative::I18n.mark('A IA só pode ser usada pelo administrador deste espaço. Você pode consultar o histórico compartilhado.',"A IA só pode ser usada pelo administrador deste espaço. Você pode consultar o histórico compartilhado."),@fg,points:10),0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,14)
      else
        cv.add(small_label(cfg,WorkspaceNative::I18n.mark('Modelo',"Modelo"),@fg,points:10),0,Wx::LEFT|Wx::TOP,10)
        @debug_ai_checks={} if @debug_file
        model=text(cfg,WorkspaceNative::I18n.mark('Modelo',"Modelo"),@ai_model);@debug_ai_model=model if @debug_file;model.set_min_size([-1,44]);model.set_hint(@ai_mode=='local' ? WorkspaceNative::I18n.mark('Nome do modelo no Ollama (ex.: llama3.2)',"Nome do modelo no Ollama (ex.: llama3.2)") : WorkspaceNative::I18n.mark('Modelo da sua conta da API',"Modelo da sua conta da API"));model.evt_text(model.get_id){|_|@ai_model=model.get_value};cv.add(model,0,Wx::EXPAND|Wx::ALL,10)
        if @ai_mode=='local'
          l=small_label(cfg,WorkspaceNative::I18n.mark('A ponte no computador recebe somente solicitações autorizadas e as envia ao Ollama local. ',"A ponte no computador recebe somente solicitações autorizadas e as envia ao Ollama local. ")+(@session.dig('ai','localAvailable') ? WorkspaceNative::I18n.mark('Ponte configurada.',"Ponte configurada.") : WorkspaceNative::I18n.mark('Configure e abra a ponte antes do envio.',"Configure e abra a ponte antes do envio.")));l.wrap([tool_width('ai')-90,170].max);cv.add(l,0,Wx::EXPAND|Wx::ALL,10)
          if @is_owner;bridge_btn=button(cfg,WorkspaceNative::I18n.mark('Criar chave da ponte',"Criar chave da ponte")){bridge_token};bridge_btn.set_min_size([-1,44]);cv.add(bridge_btn,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,14);end
        else
          key=Wx::TextCtrl.new(cfg,Wx::ID_ANY,@ai_key.to_s,style:Wx::TE_PASSWORD);key.set_background_colour(@surface);key.set_foreground_colour(@fg);key.set_font(get_font);key.set_hint(WorkspaceNative::I18n.mark('Chave da sua API OpenAI',"Chave da sua API OpenAI"));key.set_min_size([-1,40]);key.evt_text(key.get_id){|_|@ai_key=key.get_value};cv.add(small_label(cfg,WorkspaceNative::I18n.mark('Chave API (somente nesta sessão)',"Chave API (somente nesta sessão)")),0,Wx::ALL,10);cv.add(key,0,Wx::EXPAND|Wx::ALL,10)
          online=small_label(cfg,WorkspaceNative::I18n.mark('A IA online envia apenas a mensagem e o contexto selecionado à API OpenAI. Pode haver cobrança pela API. Seu código de acesso e a chave não são armazenados nas mensagens.',"A IA online envia apenas a mensagem e o contexto selecionado à API OpenAI. Pode haver cobrança pela API. Seu código de acesso e a chave não são armazenados nas mensagens."));online.wrap([tool_width('ai')-90,170].max);cv.add(online,0,Wx::EXPAND|Wx::ALL,10)
        end
        cv.add(small_label(cfg,WorkspaceNative::I18n.mark('CONTEXTO AUTORIZADO / OPCIONAL',"CONTEXTO AUTORIZADO / OPCIONAL"),points:8),0,Wx::ALL,10)
        horizontal=tool_width('ai')>=680;groups=Wx::BoxSizer.new(horizontal ? Wx::HORIZONTAL : Wx::VERTICAL)
        group_width=horizontal ? [(tool_width('ai')-115)/3,155].max : [tool_width('ai')-95,155].max
        %w[notes tasks files].zip(%w[Notas Tarefas Arquivos]).each do |type,label|
          pane=Wx::Panel.new(cfg);pane.set_background_colour(cfg.get_background_colour);ps=Wx::BoxSizer.new(Wx::VERTICAL);pane.set_sizer(ps);ps.add(small_label(pane,label.upcase,points:8),0,Wx::ALL,7)
          items=Wx::ScrolledWindow.new(pane,Wx::ID_ANY,style:Wx::VSCROLL|Wx::BORDER_SIMPLE);items.set_background_colour(@bg);items.set_scroll_rate(0,12);iv=Wx::BoxSizer.new(Wx::VERTICAL);items.set_sizer(iv)
          records=rows(type)
          records.each do |record|
            row=Wx::BoxSizer.new(Wx::HORIZONTAL);ck=Wx::CheckBox.new(items,Wx::ID_ANY,'');ck.set_foreground_colour(@fg);@debug_ai_checks[record['id']]=ck if @debug_file;ck.set_value(@ai_context[type].include?(record['id']))
            update=-> {if ck.get_value;@ai_context[type]<<record['id'] unless @ai_context[type].include?(record['id']);else;@ai_context[type].delete(record['id']);end}
            ck.evt_checkbox(ck.get_id){|_|update.call}
            caption=small_label(items,(record['title']||record['filename']).to_s,@fg,points:9);caption.wrap([group_width-55,95].max);caption.evt_left_up{|_|ck.set_value(!ck.get_value);update.call}
            row.add(ck,0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,6);row.add(caption,1,Wx::EXPAND);iv.add(row,0,Wx::EXPAND|Wx::ALL,5)
          end
          iv.add(small_label(items,WorkspaceNative::I18n.mark('Nenhum registro.',"Nenhum registro."),points:8),0,Wx::ALL,8) if records.empty?
          items.fit_inside;ai_scroll_chain(items,page,12,remember_scroll);items.set_min_size([-1,[[iv.get_min_size.height+4,35].max,180].min]);ps.add(items,0,Wx::EXPAND|Wx::ALL,6);groups.add(pane,horizontal ? 1 : 0,Wx::EXPAND|Wx::ALL,4)
        end
        cv.add(groups,0,Wx::EXPAND|Wx::ALL,6)
        cv.add(small_label(cfg,WorkspaceNative::I18n.mark('Trecho adicional autorizado',"Trecho adicional autorizado"),@fg,points:10),0,Wx::ALL,10)
        manual=text(cfg,WorkspaceNative::I18n.mark('Trecho',"Trecho"),@ai_manual.to_s,multi:true);@debug_ai_manual=manual if @debug_file;manual.set_hint(WorkspaceNative::I18n.mark('Trecho manual de um documento, imagem ou anotação (opcional)',"Trecho manual de um documento, imagem ou anotação (opcional)"));manual.set_min_size([-1,80]);manual.evt_text(manual.get_id){|_|@ai_manual=manual.get_value};cv.add(manual,0,Wx::EXPAND|Wx::ALL,10)
        cv.add(small_label(cfg,WorkspaceNative::I18n.mark('Arquivos TXT/Markdown e PDFs com texto podem fornecer trechos limitados. PDF digitalizado requer OCR; imagens e áudio não são interpretados automaticamente.',"Arquivos TXT/Markdown e PDFs com texto podem fornecer trechos limitados. PDF digitalizado requer OCR; imagens e áudio não são interpretados automaticamente.")),0,Wx::ALL,10)
      end
      v.add(cfg,0,Wx::EXPAND|Wx::BOTTOM,12)
      history=rows('aiMessages').sort_by{|m|m['createdAt'].to_s}
      if @ai_mode=='off'&&!history.empty?
        v.add(tracked_label(page,WorkspaceNative::I18n.mark('Histórico deste espaço',"Histórico deste espaço"),23,tracking:-0.035,height:32),0,Wx::EXPAND|Wx::BOTTOM,10)
      end
      if @ai_mode!='off'||!history.empty?
        chat_fill=@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? orbis_tone('#202930') : Wx::Colour.new('#060606')
        frame=bordered_card(page,chat_fill);frame.instance_variable_set(:@visual_radius,@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 10 : 0);frame.instance_variable_set(:@visual_border_colour,@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? orbis_tone('#40515a') : Wx::Colour.new('#333333'));fs=Wx::BoxSizer.new(Wx::VERTICAL);frame.set_sizer(fs)
        messages=Wx::ScrolledWindow.new(frame,Wx::ID_ANY,style:Wx::VSCROLL|Wx::BORDER_NONE);messages.set_background_colour(chat_fill);messages.set_scroll_rate(0,15);ms=Wx::BoxSizer.new(Wx::VERTICAL);messages.set_sizer(ms);fs.add(messages,1,Wx::EXPAND|Wx::ALL,3);frame.evt_mousewheel(&ai_scroll_chain(messages,page,15,remember_scroll))
        ms.add_spacer(15);width=[[((tool_width('ai')-80)*0.86).to_i,600].min,120].max
        history.each do |m|
          own=m['role']!='assistant'
          fill=@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? (own ? (@accent_surface||@surface) : orbis_tone('#28373e')) : Wx::Colour.new(own ? '#1a1a1a' : '#0b0b0b')
          card=bordered_card(messages,fill);card.instance_variable_set(:@visual_outer_colour,chat_fill);card.instance_variable_set(:@visual_radius,@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 11 : 6);card.instance_variable_set(:@visual_border_colour,@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? (@accent_base||@accent) : Wx::Colour.new('#444444'));cs=Wx::BoxSizer.new(Wx::VERTICAL);card.set_sizer(cs)
          head=Wx::BoxSizer.new(Wx::HORIZONTAL);from=small_label(card,own ? WorkspaceNative::I18n.mark('VOCÊ',"VOCÊ") : 'ASSISTENTE',points:8);date=small_label(card,format_pt_date(m['createdAt']),points:8);[from,date].each{|w|w.set_font(kanban_font(@api.orbis? ? 11 : 10))};head.add(from,0,Wx::ALIGN_CENTER_VERTICAL);head.add_stretch_spacer;head.add(date,0,Wx::ALIGN_CENTER_VERTICAL|Wx::LEFT,10);cs.add(head,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::TOP,14)
          body=small_label(card,m['text'].to_s,@fg,points:9);body.set_font(kanban_font(@api.orbis? ? 13 : 12));body.wrap(width);cs.add(body,0,Wx::EXPAND|Wx::ALL,14)
          if !own
            copy=button(card,WorkspaceNative::I18n.mark('Copiar resposta',"Copiar resposta"),{subtle:true,points:9}){Wx::Clipboard.open{|cb|cb.set_data(Wx::TextDataObject.new(m['text'].to_s))};set_status_text(WorkspaceNative::I18n.mark('Resposta copiada.',"Resposta copiada."))};copy.set_min_size([140,30]);cs.add(copy,0,Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,10)
          end
          row=Wx::BoxSizer.new(Wx::HORIZONTAL);row.add_stretch_spacer if own;row.add(card,0,Wx::LEFT|Wx::RIGHT,15);row.add_stretch_spacer unless own;ms.add(row,0,Wx::EXPAND|Wx::BOTTOM,10)
        end
        messages.fit_inside;frame.set_min_size([-1,[(get_client_size.height*0.48).round,320].max]);v.add(frame,0,Wx::EXPAND|Wx::BOTTOM,8)
        call_after{messages.scroll(0,messages.get_scroll_range(Wx::VERTICAL)) if native_window_alive?(messages)&&@ai_mode!='off'}
      end
      unless @ai_mode=='off'
        progress=small_label(page,@ai_job||@ai_submit_pending ? WorkspaceNative::I18n.mark('Solicitação em andamento…',"Solicitação em andamento…") : '',points:9);@ai_progress_label=progress;v.add(progress,0,Wx::EXPAND|Wx::BOTTOM,5)
        prompt=text(page,WorkspaceNative::I18n.mark('Pergunte à IA',"Pergunte à IA"),@ai_draft.to_s,multi:true);@debug_ai_prompt=prompt if @debug_file;prompt.set_hint(WorkspaceNative::I18n.mark('Pergunte à IA…',"Pergunte à IA…"));prompt.set_min_size([-1,68]);prompt.evt_text(prompt.get_id){|_|@ai_draft=prompt.get_value};prompt.set_editable(@write)
        compose=Wx::BoxSizer.new(Wx::HORIZONTAL);compose.add(prompt,1,Wx::EXPAND|Wx::RIGHT,8)
        send=button(page,@ai_job||@ai_submit_pending ? WorkspaceNative::I18n.mark('Aguardando resposta…',"Aguardando resposta…") : WorkspaceNative::I18n.mark('Enviar para IA ↗',"Enviar para IA ↗"),enabled:@write&&!@ai_job&&!@ai_submit_pending){submit_ai(prompt.get_value)};send.set_min_size([170,44]);@ai_send_button=send;compose.add(send,0,Wx::ALIGN_BOTTOM);v.add(compose,0,Wx::EXPAND|Wx::BOTTOM,8)
      end
      page.fit_inside;call_after do
        if native_window_alive?(page);page.layout;page.fit_inside;page.scroll(0,@ai_outer_scroll[sp].to_i);write_debug if @debug_file;end
      end
    end
    def choose_ai_context
      d=Wx::Dialog.new(self,Wx::ID_ANY,WorkspaceNative::I18n.mark('Contexto autorizado',"Contexto autorizado"),size:[530,600],style:Wx::DEFAULT_DIALOG_STYLE|Wx::RESIZE_BORDER);d.set_background_colour(@bg);outer=Wx::BoxSizer.new(Wx::VERTICAL);sc=Wx::ScrolledWindow.new(d);sc.set_scroll_rate(0,12);v=Wx::BoxSizer.new(Wx::VERTICAL);sc.set_sizer(v);checks={}
      %w[notes tasks files].zip(%w[Notas Tarefas Arquivos]).each do |type,label|
        v.add(colored_label(sc,label),0,Wx::ALL,9);checks[type]={}
        rows(type).each{|r|ck=Wx::CheckBox.new(sc,Wx::ID_ANY,(r['title']||r['filename']).to_s);ck.set_foreground_colour(@fg);ck.set_value(@ai_context[type].include?(r['id']));checks[type][r['id']]=ck;v.add(ck,0,Wx::ALL,5)}
      end
      sc.fit_inside;outer.add(sc,1,Wx::EXPAND|Wx::ALL,8);outer.add(d.create_button_sizer(Wx::OK|Wx::CANCEL),0,Wx::EXPAND|Wx::ALL,8);d.set_sizer(outer)
      if d.show_modal==Wx::ID_OK
        proposed=checks.transform_values{|h|h.select{|_,ck|ck.get_value}.keys};raise WorkspaceNative::I18n.mark('Selecione no máximo 30 registros de cada tipo.',"Selecione no máximo 30 registros de cada tipo.") if proposed.values.any?{|a|a.size>30};@ai_context=proposed;@tool_refreshers['ai'].call
      end
    ensure;d&.destroy;end
    def bridge_token
      f=form(WorkspaceNative::I18n.mark('Código da ponte local',"Código da ponte local"),[['label',WorkspaceNative::I18n.mark('Identificação',"Identificação"),WorkspaceNative::I18n.mark('Meu PC',"Meu PC"),'']]);return unless f
      async(WorkspaceNative::I18n.mark('Gerando código…',"Gerando código…"),-> {@api.request('bridge_token',body:f)}) do |r|
        token=r['token'];d=Wx::Dialog.new(self,Wx::ID_ANY,WorkspaceNative::I18n.mark('Código exclusivo da ponte',"Código exclusivo da ponte"),size:[510,170]);v=Wx::BoxSizer.new(Wx::VERTICAL);d.set_background_colour(@bg);v.add(colored_label(d,WorkspaceNative::I18n.mark('Use este código somente na ponte Ollama do seu computador.',"Use este código somente na ponte Ollama do seu computador.")),0,Wx::ALL,10);t=text(d,WorkspaceNative::I18n.mark('Código',"Código"),token);t.set_editable(false);v.add(t,0,Wx::EXPAND|Wx::ALL,8);v.add(button(d,WorkspaceNative::I18n.mark('Copiar código',"Copiar código")){Wx::Clipboard.open{|cb|cb.set_data(Wx::TextDataObject.new(token))}},0,Wx::ALL,8);d.set_sizer(v);d.show_modal;d.destroy
      end
    end
    def submit_ai(message)
      return if @ai_job||@ai_submit_pending||message.strip.empty?||!@write||@offline||(@api.orbis?&&!@is_owner)||!%w[local online].include?(@ai_mode)
      if @ai_model.to_s.strip.empty?;f=form(WorkspaceNative::I18n.mark('Modelo de IA',"Modelo de IA"),[['model',WorkspaceNative::I18n.mark('Nome do modelo',"Nome do modelo"),'','']]);return unless f;@ai_model=f['model'];end
      raise WorkspaceNative::I18n.mark('Informe um modelo.',"Informe um modelo.") if @ai_model.strip.empty?
      sp=@space;mode=@ai_mode;ctx=@ai_context.transform_values(&:dup);ctx.each_key{|kind|ctx[kind]&=rows(kind).map{|r|r['id']}};raise WorkspaceNative::I18n.mark('Selecione no máximo 30 registros de cada tipo.',"Selecione no máximo 30 registros de cada tipo.") if ctx.values.any?{|v|v.size>30};files=rows('files').select{|r|ctx['files'].include?(r['id'])}
      raw_message=message.to_s;raw_manual=@ai_manual.to_s;prompt=raw_message.strip;manual=raw_manual.strip
      raise WorkspaceNative::I18n.mark('A mensagem deve ter até 32.000 bytes.',"A mensagem deve ter até 32.000 bytes.") if prompt.bytesize>32000
      delim=WorkspaceNative::I18n.mark("\n\n---\nTRECHO MANUAL AUTORIZADO PELO USUÁRIO:\n","\n\n---\nTRECHO MANUAL AUTORIZADO PELO USUÁRIO:\n")
      unless manual.empty?
        remaining=[18000,32000-prompt.bytesize-delim.bytesize].min
        raise WorkspaceNative::I18n.mark("Reduza o trecho manual para #{[remaining,0].max} bytes de texto.","Reduza o trecho manual para {0} bytes de texto.") if manual.bytesize>remaining
        prompt+=delim+manual
      end
      body={'mode'=>mode,'model'=>@ai_model,'prompt'=>prompt,'noteIds'=>ctx['notes'],'taskIds'=>ctx['tasks'],'fileIds'=>files.map{|r|r['id']},'excerpts'=>[]}
      if mode=='online'
        return unless confirm(WorkspaceNative::I18n.mark("Enviar mensagem e os #{ctx.values.sum(&:size)} registros selecionados à API OpenAI? Pode haver cobrança.","Enviar mensagem e os {0} registros selecionados à API OpenAI? Pode haver cobrança."))
        raise WorkspaceNative::I18n.mark('Informe a chave da API.',"Informe a chave da API.") if @ai_key.to_s.strip.empty?;body['apiKey']=@ai_key.strip;body['consent']=true
      end
      pending=Object.new;@ai_submit_pending=pending
      if native_window_alive?(@ai_send_button);@ai_send_button.enable(false);@ai_send_button.set_label(WorkspaceNative::I18n.mark('Aguardando resposta…',"Aguardando resposta…"));end
      @ai_mode_control.enable(false) if native_window_alive?(@ai_mode_control)
      @ai_progress_label.set_label(WorkspaceNative::I18n.mark('Preparando contexto selecionado…',"Preparando contexto selecionado…")) if native_window_alive?(@ai_progress_label)
      write_debug if @debug_file
      on_failure=->(e){
        next unless @ai_submit_pending.equal?(pending)
        @ai_submit_pending=nil
        if e.is_a?(WorkspaceApi::Error)&&e.status==401;handle_poll_error(e);next;end
        set_status_text(e.message);@tool_refreshers['ai']&.call if sp==@space;Wx.message_box(e.message,@brand,Wx::OK|Wx::ICON_WARNING,self)
      }
      async(WorkspaceNative::I18n.mark('Preparando contexto…',"Preparando contexto…"),-> {
        files.each do |f|
          raise WorkspaceNative::I18n.mark("#{f['filename']}: use um trecho manual para arquivo sem texto extraível.","{0}: use um trecho manual para arquivo sem texto extraível.") if f['bytes'].to_i>15*1024*1024
          Dir.mktmpdir('workspace-ai-') do |dir|
            path=File.join(dir,'selected'+File.extname(f['filename'].to_s)[0,10]);@api.download(sp,f,path)
            text=if f['mime'].to_s=='application/pdf'
              begin
                require 'pdf/reader';PDF::Reader.new(path).pages.first(60).map(&:text).join("\n")
              rescue LoadError
                raise WorkspaceNative::I18n.mark('Leitura de PDF não está instalada. Selecione um trecho manual.',"Leitura de PDF não está instalada. Selecione um trecho manual.")
              end
            elsif f['mime'].to_s.start_with?('text/')||%w[.md .txt .csv .json .log].include?(File.extname(path).downcase)
              File.binread(path,120_000).force_encoding(WorkspaceNative::I18n.mark('UTF-8',"UTF-8")).scrub
            else;raise WorkspaceNative::I18n.mark("#{f['filename']}: forneça um trecho manual.","{0}: forneça um trecho manual.");end
            raise WorkspaceNative::I18n.mark("#{f['filename']}: nenhum texto encontrado.","{0}: nenhum texto encontrado.") if text.strip.empty?
            body['excerpts']<<{'fileId'=>f['id'],'label'=>f['filename'].to_s[0,240],'text'=>text.byteslice(0,30000).force_encoding(WorkspaceNative::I18n.mark('UTF-8',"UTF-8")).scrub}
          end
        end
        raise WorkspaceNative::I18n.mark('Modo ou espaço alterado; envio cancelado.',"Modo ou espaço alterado; envio cancelado.") unless @space==sp&&@ai_mode==mode&&@ai_submit_pending.equal?(pending)&&!@session_revoked
        @api.request('ai_submit',space:sp,body:body)
      },on_error:on_failure) do |r|
        next unless @ai_submit_pending.equal?(pending)
        @ai_submit_pending=nil
        next unless sp==@space&&mode==@ai_mode
        @ai_draft='' if @ai_draft.to_s==raw_message
        @ai_manual='' if @ai_manual.to_s==raw_manual
        if r['jobId'];@ai_job={id:r['jobId'],space:sp};@ai_poll=Time.now
        elsif r['status']!='done';raise WorkspaceNative::I18n.mark('A IA não retornou uma resposta.',"A IA não retornou uma resposta.");end
        refresh_state(true);@tool_refreshers['ai']&.call
      end
    end
    def tick
      super
      return unless @ai_job&&!@busy&&Time.now-(@ai_poll||Time.at(0))>2.5
      job=@ai_job;@ai_poll=Time.now
      async(WorkspaceNative::I18n.mark('Aguardando IA…',"Aguardando IA…"),-> {@api.request('ai_status',space:job[:space],query:{'jobId'=>job[:id]})},on_error:->(e){
        next unless @ai_job==job
        if e.is_a?(WorkspaceApi::Error)&&e.status==401;@ai_job=nil;handle_poll_error(e)
        elsif e.is_a?(WorkspaceApi::Error)&&e.status==404;@ai_job=nil;set_status_text(e.message);@tool_refreshers['ai']&.call
        else;set_status_text(WorkspaceNative::I18n.mark('Aguardando reconexão para receber a resposta da IA.',"Aguardando reconexão para receber a resposta da IA."));end
      }) do |r|
        next unless @ai_job==job
        if %w[done error].include?(r['status']);@ai_job=nil;set_status_text(r['status']=='done' ? WorkspaceNative::I18n.mark('Resposta recebida',"Resposta recebida") : (r['error']||WorkspaceNative::I18n.mark('Falha na IA.',"Falha na IA.")));refresh_state(true);end
      end
    end
  end
end
WorkspaceNative::WorkspaceFrame.prepend(WorkspaceNative::AiWorkspace)
