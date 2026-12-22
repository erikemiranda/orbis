# frozen_string_literal: true
require 'tmpdir'
[File.join(__dir__,'vendor'),File.expand_path('../vendor',__dir__)].each{|root|Dir.glob(File.join(root,'*','lib')).each{|path|$LOAD_PATH.unshift(path)}}
module WorkspaceNative
  module AiWorkspace
    def ai(p,s)
      @ai_mode||='off';@ai_model||='';@ai_context||={'notes'=>[],'tasks'=>[],'files'=>[]}
      choices=['Desligada','Local · Ollama'];choices<<'Online · OpenAI API' if @session.dig('ai','onlineAvailable')
      modes=%w[off local online];@ai_mode='off' if !modes.first(choices.size).include?(@ai_mode)
      sel=Wx::Choice.new(p,Wx::ID_ANY,choices:choices);sel.set_selection(modes.index(@ai_mode));sel.evt_choice(sel.get_id){|_|@ai_mode=modes[sel.get_selection];@tool_refreshers['ai'].call};s.add(sel,0,Wx::EXPAND|Wx::ALL,10)
      s.add(small_label(p,'Notas, tarefas, calendário, chat e arquivos não dependem da IA.'),0,Wx::ALL,10)
      if @ai_mode!='off'
        toolbar(p,s,[['Selecionar contexto',@write,-> {choose_ai_context}],['Modelo',true,-> {f=form('Modelo de IA',[['model','Nome do modelo',@ai_model,'']]);@ai_model=f['model'] if f}],['Chave da ponte',@ai_mode=='local'&&@is_owner,-> {bridge_token}]])
        s.add(small_label(p,"#{@ai_mode=='local' ? 'Ollama local' : 'OpenAI API'} · #{@ai_model.empty? ? 'Informe o modelo' : @ai_model}"),0,Wx::ALL,10)
        s.add(small_label(p,"Contexto selecionado: #{@ai_context.values.sum(&:size)} registros. Só serão enviados após confirmação."),0,Wx::ALL,10)
      end
      sc,v=scroll_rows(p,s)
      rows('aiMessages').sort_by{|m|m['createdAt'].to_s}.each do |m|
        card=Wx::Panel.new(sc);card.set_background_colour(@surface);cv=Wx::BoxSizer.new(Wx::VERTICAL);card.set_sizer(cv)
        cv.add(small_label(card,m['role']=='assistant' ? 'ASSISTENTE' : 'VOCÊ'),0,Wx::ALL,9)
        body=colored_label(card,m['text'].to_s);body.wrap([p.get_client_size.width-55,180].max);cv.add(body,0,Wx::ALL,9)
        cv.add(button(card,'Copiar resposta'){Wx::Clipboard.open{|cb|cb.set_data(Wx::TextDataObject.new(m['text'].to_s))}},0,Wx::ALL,6) if m['role']=='assistant'
        v.add(card,0,Wx::EXPAND|Wx::BOTTOM,8)
      end
      v.add(small_label(sc,@ai_mode=='off' ? 'IA desligada. Ative um modo quando precisar.' : 'Nenhuma conversa ainda.'),0,Wx::ALL,8) if rows('aiMessages').empty?
      sc.fit_inside
      return if @ai_mode=='off'
      prompt=text(p,'Pergunte à IA',@ai_draft.to_s,multi:true);prompt.set_hint('Pergunte à IA…');prompt.set_min_size([-1,90]);prompt.evt_text(prompt.get_id){|_|@ai_draft=prompt.get_value};s.add(prompt,0,Wx::EXPAND|Wx::ALL,10)
      toolbar(p,s,[['Trecho adicional',true,-> {f=form('Trecho autorizado',[['manual','Trecho de documento, imagem ou anotação',@ai_manual.to_s,:multi]]);@ai_manual=f['manual'] if f}],[@ai_job ? 'Aguardando resposta…' : 'Enviar para IA ↗',@write&&!@ai_job,-> {submit_ai(prompt.get_value)}]])
    end
    def choose_ai_context
      d=Wx::Dialog.new(self,Wx::ID_ANY,'Contexto autorizado',size:[530,600],style:Wx::DEFAULT_DIALOG_STYLE|Wx::RESIZE_BORDER);d.set_background_colour(@bg);outer=Wx::BoxSizer.new(Wx::VERTICAL);sc=Wx::ScrolledWindow.new(d);sc.set_scroll_rate(0,12);v=Wx::BoxSizer.new(Wx::VERTICAL);sc.set_sizer(v);checks={}
      %w[notes tasks files].zip(%w[Notas Tarefas Arquivos]).each do |type,label|
        v.add(colored_label(sc,label),0,Wx::ALL,9);checks[type]={}
        rows(type).each{|r|ck=Wx::CheckBox.new(sc,Wx::ID_ANY,(r['title']||r['filename']).to_s);ck.set_foreground_colour(@fg);ck.set_value(@ai_context[type].include?(r['id']));checks[type][r['id']]=ck;v.add(ck,0,Wx::ALL,5)}
      end
      sc.fit_inside;outer.add(sc,1,Wx::EXPAND|Wx::ALL,8);outer.add(d.create_button_sizer(Wx::OK|Wx::CANCEL),0,Wx::EXPAND|Wx::ALL,8);d.set_sizer(outer)
      if d.show_modal==Wx::ID_OK
        proposed=checks.transform_values{|h|h.select{|_,ck|ck.get_value}.keys};raise 'Selecione no máximo 30 registros de cada tipo.' if proposed.values.any?{|a|a.size>30};@ai_context=proposed;@tool_refreshers['ai'].call
      end
    ensure;d&.destroy;end
    def bridge_token
      f=form('Código da ponte local',[['label','Identificação','Meu PC','']]);return unless f
      async('Gerando código…',-> {@api.request('bridge_token',body:f)}) do |r|
        token=r['token'];d=Wx::Dialog.new(self,Wx::ID_ANY,'Código exclusivo da ponte',size:[510,170]);v=Wx::BoxSizer.new(Wx::VERTICAL);d.set_background_colour(@bg);v.add(colored_label(d,'Use este código somente na ponte Ollama do seu computador.'),0,Wx::ALL,10);t=text(d,'Código',token);t.set_editable(false);v.add(t,0,Wx::EXPAND|Wx::ALL,8);v.add(button(d,'Copiar código'){Wx::Clipboard.open{|cb|cb.set_data(Wx::TextDataObject.new(token))}},0,Wx::ALL,8);d.set_sizer(v);d.show_modal;d.destroy
      end
    end
    def submit_ai(message)
      return if @ai_job||message.strip.empty?
      if @ai_model.to_s.strip.empty?;f=form('Modelo de IA',[['model','Nome do modelo','','']]);return unless f;@ai_model=f['model'];end
      raise 'Informe um modelo.' if @ai_model.strip.empty?
      sp=@space;mode=@ai_mode;ctx=@ai_context.transform_values(&:dup);files=rows('files').select{|r|ctx['files'].include?(r['id'])}
      prompt=message.strip;prompt+="\n\n---\nTRECHO MANUAL AUTORIZADO:\n"+@ai_manual.strip unless @ai_manual.to_s.strip.empty?
      raise 'A mensagem com trecho deve ter até 32.000 bytes.' if prompt.bytesize>32000
      body={'mode'=>mode,'model'=>@ai_model,'prompt'=>prompt,'noteIds'=>ctx['notes'],'taskIds'=>ctx['tasks'],'fileIds'=>files.map{|r|r['id']},'excerpts'=>[]}
      if mode=='online'
        return unless confirm("Enviar mensagem e os #{ctx.values.sum(&:size)} registros selecionados à API OpenAI? Pode haver cobrança.")
        d=Wx::PasswordEntryDialog.new(self,'Chave API (somente nesta solicitação)','OpenAI API');return unless d.show_modal==Wx::ID_OK;body['apiKey']=d.get_value.strip;body['consent']=true;d.destroy
      end
      async('Preparando contexto…',-> {
        files.each do |f|
          raise "#{f['filename']}: use um trecho manual para arquivo sem texto extraível." if f['bytes'].to_i>15*1024*1024
          Dir.mktmpdir('workspace-ai-') do |dir|
            path=File.join(dir,'selected'+File.extname(f['filename'].to_s)[0,10]);@api.download(sp,f,path)
            text=if f['mime'].to_s=='application/pdf'
              begin
                require 'pdf/reader';PDF::Reader.new(path).pages.first(60).map(&:text).join("\n")
              rescue LoadError
                raise 'Leitura de PDF não está instalada. Selecione um trecho manual.'
              end
            elsif f['mime'].to_s.start_with?('text/')||%w[.md .txt .csv .json .log].include?(File.extname(path).downcase)
              File.binread(path,120_000).force_encoding('UTF-8').scrub
            else;raise "#{f['filename']}: forneça um trecho manual.";end
            raise "#{f['filename']}: nenhum texto encontrado." if text.strip.empty?
            body['excerpts']<<{'fileId'=>f['id'],'label'=>f['filename'].to_s[0,240],'text'=>text.byteslice(0,30000).force_encoding('UTF-8').scrub}
          end
        end
        @api.request('ai_submit',space:sp,body:body)
      }) do |r|
        @ai_draft='';@ai_manual=''
        if r['jobId'];@ai_job={id:r['jobId'],space:sp};@ai_poll=Time.now
        elsif r['status']!='done';raise 'A IA não retornou uma resposta.';end
        refresh_state(true);@tool_refreshers['ai']&.call
      end
    end
    def tick
      super
      return unless @ai_job&&!@busy&&Time.now-(@ai_poll||Time.at(0))>2.5
      job=@ai_job;@ai_poll=Time.now
      async('Aguardando IA…',-> {@api.request('ai_status',space:job[:space],query:{'jobId'=>job[:id]})}) do |r|
        if %w[done error].include?(r['status']);@ai_job=nil;set_status_text(r['status']=='done' ? 'Resposta recebida' : (r['error']||'Falha na IA.'));refresh_state(true);end
      end
    end
  end
end
WorkspaceNative::WorkspaceFrame.prepend(WorkspaceNative::AiWorkspace)
