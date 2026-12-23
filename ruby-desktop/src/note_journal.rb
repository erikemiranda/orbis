# frozen_string_literal: true
require 'json'
require 'digest'
require 'openssl'
require 'securerandom'
require 'fileutils'
require 'time'
module WorkspaceNative
  # Authenticated, scoped, crash-recoverable drafts. The access code is used
  # only in memory to derive a key; neither it nor unencrypted note content is
  # written to disk. A different login cannot decrypt or enumerate this scope.
  class NoteJournal
    MAX=2*1024*1024
    NEW_BASE='local-new-note-v1'.freeze
    @claims={}
    @claim_lock=Mutex.new
    class << self;attr_reader :claims,:claim_lock;end
    def initialize(root,flavor,token)
      @key=OpenSSL::HMAC.digest('SHA256',token.to_s,"Orbis/Mirandesk note recovery v1\0#{flavor}")
      @dir=File.join(root,'note-recovery-v1',Digest::SHA256.hexdigest(@key))
    end
    def self.fields(item)
      {'title'=>item['title'].to_s.strip.empty? ? 'Sem título' : item['title'].to_s.strip,'body'=>item['body'].to_s,'links'=>Array(item['links']).map(&:to_s).uniq.sort}
    end
    def self.digest(item);Digest::SHA256.hexdigest(JSON.generate(fields(item)));end
    def claim(space,id)
      k=path(space,id);self.class.claim_lock.synchronize{next false if self.class.claims[k];self.class.claims[k]=true;true}
    end
    def release(space,id);self.class.claim_lock.synchronize{self.class.claims.delete(path(space,id))};end
    def path(space,id);File.join(@dir,Digest::SHA256.hexdigest("#{space}\0#{id}")+'.draft');end
    def preference_path(space);File.join(@dir,Digest::SHA256.hexdigest("autosave\0#{space}")+'.mode');end
    def autosave_enabled?(space)
      p=preference_path(space);return true unless File.file?(p)
      # Corrupt/unknown persisted mode is fail-closed, not an implicit upload.
      File.binread(p,8)=='on'
    rescue SystemCallError;false
    end
    def set_autosave_enabled(space,value)
      FileUtils.mkdir_p(@dir,mode:0o700);p=preference_path(space);tmp=p+'.'+SecureRandom.hex(6)+'.tmp'
      File.open(tmp,'wb',0o600){|f|f.write(value ? 'on' : 'off');f.flush;f.fsync}
      File.rename(tmp,p);true
    ensure
      File.delete(tmp) if defined?(tmp)&&tmp&&File.exist?(tmp)
    end
    def local_notes(space)
      pending(space).select{|d|d['base']==NEW_BASE}.map do |d|
        when_text=Time.at(d['at'].to_f).utc.iso8601
        d['item'].merge('createdAt'=>when_text,'updatedAt'=>when_text,'localDraft'=>true)
      end
    end
    def cipher(mode,iv)
      c=OpenSSL::Cipher.new('aes-256-gcm');mode==:encrypt ? c.encrypt : c.decrypt;c.key=@key;c.iv=iv;c.auth_data='workspace-note-draft-v1';c
    end
    def decode(path)
      return nil unless File.file?(path)&&File.size(path).between?(29,MAX+28)
      raw=File.binread(path);c=cipher(:decrypt,raw[0,12]);c.auth_tag=raw[12,16];v=JSON.parse(c.update(raw[28..])+c.final)
      return nil unless v.is_a?(Hash)&&v['space'].is_a?(String)&&v['id'].is_a?(String)&&v['item'].is_a?(Hash)&&v['base'].is_a?(String)&&path==self.path(v['space'],v['id'])
      v
    rescue OpenSSL::Cipher::CipherError,JSON::ParserError,Errno::ENOENT
      nil
    end
    def read(space,id);decode(path(space,id));end
    def save(space,id,item,base)
      old=read(space,id);v={'space'=>space,'id'=>id,'item'=>self.class.fields(item).merge('id'=>id),'base'=>old ? old['base'] : base,'at'=>Time.now.to_f}
      write(v);v
    end
    def write(v)
      p=path(v['space'],v['id']);FileUtils.mkdir_p(@dir,mode:0o700)
      raw=JSON.generate(v);raise 'Nota muito grande para o rascunho protegido; reduza o texto.' if raw.bytesize>MAX
      iv=SecureRandom.random_bytes(12);c=cipher(:encrypt,iv);enc=c.update(raw)+c.final;tmp=p+'.'+SecureRandom.hex(6)+'.tmp'
      File.open(tmp,'wb',0o600){|f|f.write(iv+c.auth_tag+enc);f.flush;f.fsync}
      File.rename(tmp,p)
    ensure
      File.delete(tmp) if defined?(tmp)&&tmp&&File.exist?(tmp)
    end
    def pending(space)
      Dir.glob(File.join(@dir,'*.draft')).filter_map{|p|v=decode(p);v if v&&v['space']==space}.sort_by{|v|v['at']}
    end
    def ack(sent)
      now=read(sent['space'],sent['id']);return unless now
      digest=self.class.digest(sent['item'])
      if self.class.digest(now['item'])==digest;delete(sent['space'],sent['id'])
      elsif now['base']==sent['base'];now['base']=digest;write(now);end
    end
    def delete(space,id);p=path(space,id);File.delete(p) if File.file?(p);end
  end
  module NoteAutosave
    def note_editor_open_elsewhere?(id=@selected_note)
      return false unless id&&defined?(DockFrame)
      DockFrame.instances.any? do |frame|
        next false if frame.equal?(self)||!native_window_alive?(frame)||!frame.instance_variable_get(:@api).equal?(@api)||frame.instance_variable_get(:@space)!=@space
        control=frame.instance_variable_get(:@note_draft_controls)
        control&&control[:id]==id&&control[:editable]&&native_window_alive?(control[:title])&&control[:title].is_shown_on_screen
      end
    end
    def note_snapshot
      ctl=@note_draft_controls
      return nil unless ctl&&ctl[:editable]&&native_window_alive?(ctl[:title])&&native_window_alive?(ctl[:body])&&ctl[:id]&&ctl[:space]==@space
      body=ctl[:body].get_value
      found=body.scan(/\[\[([^\]]+)\]\]/).flatten.filter_map{|name|rows('notes').find{|x|x['id']!=ctl[:id]&&(x['title'].to_s.casecmp?(name.strip)||x['id']==name)}&.fetch('id',nil)}
      {'id'=>ctl[:id],'title'=>ctl[:title].get_value,'body'=>body,'links'=>(ctl[:links]+found).uniq}
    end
    def note_autosave_enabled?
      @note_journal.autosave_enabled?(@space)
    end
    def note_can_edit?
      !@session_revoked&&%w[owner write].include?(@session['role'])
    end
    def set_note_autosave_mode(enabled)
      return false unless note_can_edit?
      # A network request already dispatched cannot be unsent. Do not claim
      # manual mode until in-flight autosave across these windows completes.
      in_flight=defined?(DockFrame)&&DockFrame.instances.any? do |f|
        f.instance_variable_get(:@api).equal?(@api)&&f.instance_variable_get(:@space)==@space&&f.instance_variable_get(:@note_autosave_inflight)
      end
      if !enabled&&in_flight
        set_status_text('Aguarde a nota em envio antes de desligar o salvamento automático.');return false
      end
      @note_journal.set_autosave_enabled(@space,enabled)
      refresh_note_save_controls(true);note_status(note_idle_status) if @note_draft_controls
      true
    rescue StandardError=>e
      set_status_text('Não foi possível salvar a preferência: '+e.message);false
    end
    def note_idle_status
      pending=@selected_note&&@note_journal.read(@space,@selected_note)
      conflict=pending&&@note_conflicts&&@note_conflicts[[@space,@selected_note]]==NoteJournal.digest(pending['item'])
      return '⚠ Conflito · rascunho protegido. Use Salvar agora para criar uma cópia.' if conflict
      if pending
        return '● Rascunho protegido · offline' if @offline
        note_autosave_enabled? ? '● Rascunho protegido · aguardando envio' : '● Rascunho local protegido · aguardando Salvar agora'
      else
        note_autosave_enabled? ? '✓ Salvo automaticamente' : '✓ Salvo'
      end
    end
    def refresh_note_save_controls(force=false)
      ctl=@note_draft_controls
      return unless ctl&&ctl[:space]==@space&&native_window_alive?(ctl[:title])
      mode=note_autosave_enabled?
      conflict=@note_conflicts&&@note_conflicts[[@space,ctl[:id]]]
      show=ctl[:editable]&&(!mode||!!conflict)
      return if !force&&ctl[:save_mode]==mode&&ctl[:save_visible]==show
      ctl[:save_mode]=mode;ctl[:save_visible]=show
      toggle=ctl[:autosave_toggle];button=ctl[:save_button]
      toggle.set_value(mode) if native_window_alive?(toggle)
      button.show(show) if native_window_alive?(button)
      if native_window_alive?(ctl[:status])&&ctl[:editable]
        ctl[:status].set_label(note_idle_status);ctl[:status].get_parent.layout
      end
      ctl[:save_relayout]&.call
      write_debug if @debug_file
    end
    def note_status(message,id=nil)
      ctl=@note_draft_controls
      return unless ctl&&(!id||ctl[:id]==id)&&native_window_alive?(ctl[:status])
      refresh_note_save_controls
      ctl[:status].set_label(message);ctl[:status].get_parent.layout
    end
    def create_local_note(fields={'title'=>'Nova nota','body'=>'','links'=>[]})
      return unless note_can_edit?&&@write
      id=uid;@note_journal.save(@space,id,fields.merge('id'=>id),NoteJournal::NEW_BASE)
      @selected_note=id;@notes_trash=false
      if @layout_model.leaves.include?('notes');@tool_refreshers['notes'].call
      else;navigate('notes');@tool_refreshers['notes']&.call;end
      set_status_text('● Nova nota local · use Salvar agora para enviar.')
    rescue StandardError=>e
      set_status_text('Não foi possível criar o rascunho: '+e.message)
    end
    def discard_local_note(id)
      return unless note_can_edit?&&@note_journal.read(@space,id)&.fetch('base',nil)==NoteJournal::NEW_BASE
      return unless confirm('Descartar este rascunho local? Ele ainda não foi enviado ao servidor.')
      @note_journal.delete(@space,id);@notes_dirty=false if @selected_note==id;@selected_note=nil if @selected_note==id
      @tool_refreshers['notes'].call
    end
    def persist_current_note
      snapshot=note_snapshot
      return !!(@note_journal&&@selected_note&&@note_journal.read(@space,@selected_note)) unless snapshot
      return false if @session_revoked||!%w[owner write].include?(@session['role'])
      @note_journal.save(@space,snapshot['id'],snapshot,@note_draft_controls[:base]||NoteJournal.digest(item('notes',snapshot['id'])||{}))
      @note_local_error=nil;true
    rescue StandardError=>e
      @note_local_error=e.message;note_status('⚠ Falha ao preservar rascunho; mantenha esta janela aberta.')
      set_status_text('Não foi possível proteger o rascunho: '+e.message);false
    end
    def mark_note_edit
      return unless @note_draft_controls&&@note_draft_controls[:editable]&&note_can_edit?
      @notes_dirty=true
      if persist_current_note
        note_status(note_idle_status)
      end
      write_debug if @debug_file
    end
    def flush_note_autosave(force=false,target_id:nil)
      refresh_note_save_controls
      request=@note_manual_save_request
      if !force&&request
        pending=request[:space]==@space ? @note_journal.read(@space,request[:id]) : nil
        if pending&&NoteJournal.digest(pending['item'])==request[:digest]
          force=true;target_id=request[:id]
        else
          @note_manual_save_request=nil;note_status('● Rascunho atualizado · use Salvar agora novamente.') if pending
        end
      end
      return unless force ? target_id : note_autosave_enabled?
      return if @busy||@offline||!@write||@session_revoked||@space.empty?||@modal_depth.to_i>0||@note_autosave_inflight
      return if @note_retry_at&&Time.now<@note_retry_at&&!force
      @note_conflicts||={}
      sent=@note_journal.pending(@space).find do |d|
        next false if target_id&&d['id']!=target_id
        next false unless (force||Time.now.to_f-d['at']>=0.65)&&@note_conflicts[[d['space'],d['id']]]!=NoteJournal.digest(d['item'])
        # A detached editor owns its note's synchronization. The main frame
        # retries journals for notes without an open editor; no two windows
        # may submit the same journal simultaneously.
        owner=DockFrame.instances.find do |frame|
          next false unless native_window_alive?(frame)&&frame.instance_variable_get(:@api).equal?(@api)&&frame.instance_variable_get(:@space)==d['space']
          control=frame.instance_variable_get(:@note_draft_controls)
          control&&control[:id]==d['id']&&control[:editable]&&native_window_alive?(control[:title])&&control[:title].is_shown_on_screen
        end if defined?(DockFrame)
        next false if owner&&!owner.equal?(self)
        next false if !owner&&@detached&&!force
        @note_journal.claim(d['space'],d['id'])
      end
      return unless sent
      @note_manual_save_request=nil if force&&@note_manual_save_request&&@note_manual_save_request[:id]==sent['id']
      @note_autosave_inflight=sent;sp=sent['space'];id=sent['id'];note_status(force ? '● Salvando…' : '● Salvando automaticamente…',id)
      async('Salvando nota…',-> {
        state=@api.request('state',space:sp);remote=Array(state['notes']).find{|r|r['id']==id&&r['deletedAt'].to_s.empty?}
        expected=NoteJournal.digest(sent['item'])
        if remote&&NoteJournal.digest(remote)==expected;{'item'=>remote}
        elsif !remote&&sent['base']==NoteJournal::NEW_BASE
          @api.request('mutate',space:sp,body:{'entity'=>'note','op'=>'upsert','item'=>sent['item'],'expectedNoteAbsent'=>true})
        elsif !remote||NoteJournal.digest(remote)!=sent['base'];{'conflict'=>true}
        else;@api.request('mutate',space:sp,body:{'entity'=>'note','op'=>'upsert','item'=>sent['item'],'expectedNote'=>NoteJournal.fields(remote)});end
      },on_error:->(error){
        @note_journal.release(sp,id);@note_autosave_inflight=nil;@note_retry_at=Time.now+5
        if error.is_a?(WorkspaceApi::Error)&&[401,403].include?(error.status);handle_poll_error(error)
        elsif error.is_a?(WorkspaceApi::Error)&&error.status==409;@note_conflicts[[sp,id]]=NoteJournal.digest(sent['item']);note_status('⚠ Conflito · rascunho protegido. Use Salvar agora para criar uma cópia.',id)
        elsif error.is_a?(WorkspaceApi::Error)&&error.status>0;note_status('● Rascunho protegido · servidor recusou',id)
        else;handle_poll_error(error);note_status('● Rascunho protegido · offline',id);end
      }) do |result|
        @note_journal.release(sp,id);@note_autosave_inflight=nil
        if result['conflict']
          @note_conflicts[[sp,id]]=NoteJournal.digest(sent['item']);note_status('⚠ Conflito · rascunho protegido. Use Salvar agora para criar uma cópia.',id);set_status_text('A nota mudou no servidor. O rascunho foi preservado.')
        else
          @note_journal.ack(sent);@note_conflicts.delete([sp,id]);remaining=@note_journal.read(sp,id)
          if @space==sp&&@selected_note==id
            @notes_dirty=!!remaining
            @note_draft_controls[:base]=NoteJournal.digest(sent['item']) if @note_draft_controls&&@note_draft_controls[:id]==id
            note_status(remaining ? note_idle_status : (force ? '✓ Salvo' : '✓ Salvo automaticamente'),id)
          end
          if @space==sp&&result['item'].is_a?(Hash)
            r=result['item'];list=(@state['notes']||=[]);idx=list.index{|x|x['id']==id};idx ? list[idx]=r : list<<r
            ctl=@note_draft_controls
            if ctl&&ctl[:id]==id&&native_window_alive?(ctl[:title])
              ctl[:refresh_note_row]&.call
              tb=ctl[:trash_button];tb.set_label('Lixeira') if native_window_alive?(tb)
            end
          end
          set_status_text('● Nota salva')
        end
      end
    rescue StandardError=>e
      @note_journal.release(sent['space'],sent['id']) if sent;@note_autosave_inflight=nil;@note_retry_at=Time.now+5;set_status_text('Rascunho preservado. '+e.message)
    end
    def save_note_now
      return unless note_can_edit?&&@note_draft_controls&&@note_draft_controls[:editable]&&persist_current_note
      return note_status('● Rascunho protegido · offline. Reconecte para salvar.') if @offline
      return unless @write
      sp=@space;id=@selected_note;sent=@note_journal.read(sp,id)
      return unless sent
      if @note_conflicts&&@note_conflicts[[sp,id]]==NoteJournal.digest(sent['item'])
        return unless @write&&confirm('A nota original mudou em outro dispositivo. Salvar seu texto como uma nova nota, preservando ambas?')
        copy=sent['item'].merge('id'=>uid,'title'=>('Cópia recuperada · '+sent['item']['title'])[0,220])
        async('Salvando cópia…',-> {@api.request('mutate',space:sp,body:{'entity'=>'note','op'=>'upsert','item'=>copy,'expectedNoteAbsent'=>true})}) do |r|
          @note_journal.ack(sent);@note_conflicts.delete([sp,id]);@notes_dirty=!!@note_journal.read(sp,id);@selected_note=r.dig('item','id')||copy['id'] unless @notes_dirty;refresh_state(true)
        end
      else
        @note_manual_save_request={space:sp,id:id,digest:NoteJournal.digest(sent['item'])}
        note_status('● Rascunho protegido · envio solicitado.',id)
        flush_note_autosave(true,target_id:id)
      end
    end
  end
end
