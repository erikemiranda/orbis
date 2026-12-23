# frozen_string_literal: true
require 'rbconfig'
require 'base64'
require 'tmpdir'
require 'timeout'
require 'fileutils'
module WorkspaceNative
  # Page-at-a-time, verified local reader. Windows supplies its own PDF
  # renderer (Windows.Data.Pdf); there is no WebView, external upload or
  # bundled browser runtime. Linux runs the same viewer with installed Poppler.
  class NativePdfRasterizer
    WINDOWS_RENDER=<<~'PS'
      $ErrorActionPreference='Stop'
      $ProgressPreference='SilentlyContinue'
      Add-Type -AssemblyName System.Runtime.WindowsRuntime
      [void][Windows.Storage.StorageFile,Windows.Storage,ContentType=WindowsRuntime]
      [void][Windows.Data.Pdf.PdfDocument,Windows.Data.Pdf,ContentType=WindowsRuntime]
      [void][Windows.Data.Pdf.PdfPageRenderOptions,Windows.Data.Pdf,ContentType=WindowsRuntime]
      [void][Windows.Storage.Streams.InMemoryRandomAccessStream,Windows.Storage.Streams,ContentType=WindowsRuntime]
      [void][Windows.Storage.Streams.DataReader,Windows.Storage.Streams,ContentType=WindowsRuntime]
      [void][Windows.Graphics.Imaging.BitmapEncoder,Windows.Graphics.Imaging,ContentType=WindowsRuntime]
      $methods=[System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {$_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1}
      $operation=$methods | Where-Object {$_.IsGenericMethod -and $_.GetGenericArguments().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'} | Select-Object -First 1
      $action=$methods | Where-Object {!$_.IsGenericMethod -and $_.GetParameters()[0].ParameterType.FullName -eq 'Windows.Foundation.IAsyncAction'} | Select-Object -First 1
      function Wait-Operation($op,[type]$resultType) {
        $task=$operation.MakeGenericMethod($resultType).Invoke($null,@($op))
        $task.Wait()
        return $task.Result
      }
      $file=Wait-Operation ([Windows.Storage.StorageFile]::GetFileFromPathAsync($env:WORKSPACE_PDF_FILE)) ([Windows.Storage.StorageFile])
      $doc=Wait-Operation ([Windows.Data.Pdf.PdfDocument]::LoadFromFileAsync($file)) ([Windows.Data.Pdf.PdfDocument])
      $n=[int]$env:WORKSPACE_PDF_PAGE
      if ($n -lt 1 -or $n -gt $doc.PageCount) {throw 'Invalid page'}
      $page=$doc.GetPage([uint32]($n-1))
      $stream=$null; $reader=$null
      try {
        $stream=[Windows.Storage.Streams.InMemoryRandomAccessStream]::new()
        $opt=[Windows.Data.Pdf.PdfPageRenderOptions]::new()
        $opt.BitmapEncoderId=[Windows.Graphics.Imaging.BitmapEncoder]::PngEncoderId
        $w=[double]$page.Size.Width
        $h=[double]$page.Size.Height
        if ($w -le 0 -or $h -le 0) {throw 'Invalid dimensions'}
        $scale=[double]$env:WORKSPACE_PDF_SIZE / [Math]::Max($w,$h)
        $opt.DestinationWidth=[uint32][Math]::Max(1,[Math]::Round($w*$scale))
        $opt.DestinationHeight=[uint32][Math]::Max(1,[Math]::Round($h*$scale))
        $task=$action.Invoke($null,@($page.RenderToStreamAsync($stream,$opt)))
        $task.Wait()
        if ($stream.Size -le 0 -or $stream.Size -gt 32000000) {throw 'Invalid rendered size'}
        $reader=[Windows.Storage.Streams.DataReader]::new($stream.GetInputStreamAt(0))
        $length=[uint32]$stream.Size
        $loaded=Wait-Operation ($reader.LoadAsync($length)) ([uint32])
        if ($loaded -ne $length) {throw 'Incomplete rendering'}
        $bytes=New-Object byte[] ([int]$length)
        $reader.ReadBytes($bytes)
        [IO.File]::WriteAllBytes($env:WORKSPACE_PDF_IMAGE,$bytes)
        [Console]::WriteLine([int]$doc.PageCount)
      } finally {
        if ($null -ne $reader) {$reader.Dispose()}
        if ($null -ne $stream) {$stream.Dispose()}
        $page.Dispose()
      }
    PS
    def initialize(dir)
      @dir=dir;@lock=Mutex.new;@cancelled=false;@pid=nil
    end
    def windows?;RbConfig::CONFIG['host_os'].match?(/mingw|mswin/);end
    def cancelled?;@lock.synchronize{@cancelled};end
    def cancel
      pid=@lock.synchronize{@cancelled=true;@pid}
      Process.kill('KILL',pid) if pid
    rescue Errno::ESRCH,Errno::EPERM
    end
    def run(args,env={})
      log=File.join(@dir,'renderer.log')
      pid=@lock.synchronize do
        raise 'Leitura cancelada.' if @cancelled
        @pid=Process.spawn(env,*args,in:File::NULL,out:log,err:[:child,:out],close_others:true)
      end
      status=nil
      begin
        # Nonblocking wait keeps the worker cooperative when wx is inside a
        # native modal message loop, and allows immediate cancellation.
        deadline=Process.clock_gettime(Process::CLOCK_MONOTONIC)+45
        loop do
          result=Process.waitpid2(pid,Process::WNOHANG)
          if result;status=result.last;break;end
          if cancelled?||Process.clock_gettime(Process::CLOCK_MONOTONIC)>=deadline
            Process.kill('KILL',pid) rescue nil;Process.wait(pid) rescue nil
            raise 'O renderizador foi cancelado ou excedeu o tempo limite.'
          end
          sleep(0.04)
        end
      ensure
        @lock.synchronize{@pid=nil}
      end
      raise 'Não foi possível renderizar a página. O PDF pode estar protegido, danificado ou o leitor indisponível.' unless status&.success?&&!cancelled?
      (File.binread(log,64*1024)||''.b).force_encoding('UTF-8').scrub
    ensure
      File.delete(log) if log&&File.file?(log)
    end
    def search(file,query)
      query=query.to_s.strip.downcase
      return [] if query.empty?||cancelled?
      # PDF::Reader is already bundled for document text extraction. Page
      # content is decoded one at a time, with no remote query or upload.
      require 'pdf/reader'
      reader=PDF::Reader.new(file);hits=[]
      reader.page_count.times do |i|
        break if cancelled?
        page=reader.page(i+1)
        text=page.text.to_s.gsub(/\s+/, ' ').strip
        at=text.downcase.index(query);next unless at
        start=[at-24,0].max;snippet=text[start,110].to_s
        hits<<{'page'=>i+1,'text'=>snippet};break if hits.length>=500
      end
      hits
    end
    def render(file,page,max_side)
      raise 'Leitura cancelada.' if cancelled?
      raise 'Arquivo não é um PDF válido.' unless File.file?(file)&&File.binread(file,1024).include?('%PDF-')
      page=page.to_i;max_side=max_side.to_i.clamp(400,2400);image=File.join(@dir,'page.png')
      File.delete(image) if File.file?(image)
      if windows?
        ps=File.join(ENV.fetch('SystemRoot','C:/Windows'),'System32','WindowsPowerShell','v1.0','powershell.exe')
        raise 'Leitor nativo do Windows indisponível.' unless File.file?(ps)
        code=Base64.strict_encode64(WINDOWS_RENDER.encode('UTF-16LE'))
        result=run([ps,'-NoLogo','-NoProfile','-NonInteractive','-WindowStyle','Hidden','-EncodedCommand',code],{
          'WORKSPACE_PDF_FILE'=>File.expand_path(file).tr('/',92.chr),'WORKSPACE_PDF_PAGE'=>page.to_s,
          'WORKSPACE_PDF_SIZE'=>max_side.to_s,'WORKSPACE_PDF_IMAGE'=>File.expand_path(image).tr('/',92.chr)})
        count=result.lines.map(&:strip).reverse.find{|line|line.match?(/\A[1-9][0-9]*\z/)}.to_i
      else
        # Development/Linux desktop: local Poppler executable, no shell.
        unless @pdf_page_count
          info=run(['pdfinfo',file],{'LC_ALL'=>'C'});@pdf_page_count=info[/^Pages:\s+(\d+)/,1].to_i
        end
        count=@pdf_page_count
        raise 'Número de página inválido.' unless page.between?(1,count)
        run(['pdftoppm','-f',page.to_s,'-l',page.to_s,'-singlefile','-scale-to',max_side.to_s,'-png',file,image.delete_suffix('.png')],{'LC_ALL'=>'C'})
      end
      raise 'Renderização de PDF inválida.' unless count>0&&page.between?(1,count)&&File.file?(image)&&File.size(image).between?(8,32_000_000)&&File.binread(image,8)=="\x89PNG\r\n\x1a\n".b
      {path:image,pages:count}
    end
  end

  module NativePdfReader
    def pdf_file?(file)
      file['mime'].to_s.downcase=='application/pdf'||File.extname(file['filename'].to_s).downcase=='.pdf'
    end
    def open_original_file(file)
      pdf_file?(file) ? open_pdf_reader(file) : save_file(file)
    end
    def open_pdf_reader(file)
      return if @session_revoked||@trash
      entry=item('files',file['id'])
      return set_status_text('Este arquivo não está mais disponível.') unless entry&&entry['deletedAt'].to_s.empty?&&pdf_file?(entry)
      return Wx.message_box('PDF acima de 128 MiB. Baixe o original para abrir no leitor do sistema.',@brand,Wx::OK|Wx::ICON_INFORMATION,self) unless entry['bytes'].to_i.between?(1,128*1024*1024)
      begin
        require 'pdf/reader'
      rescue LoadError
        # Page viewing works without text extraction; search reports unavailable.
      end
      sp=@space;dir=Dir.mktmpdir('workspace-pdf-');local=File.join(dir,'verified.pdf')
      rasterizer=NativePdfRasterizer.new(dir);results=Queue.new;search_results=Queue.new;worker=nil;search_worker=nil;auth_worker=nil;auth_results=Queue.new;closed=false;page=1;pages=0;zoom_index=1;fit_width=true;page_image=nil;bitmap=nil;shown_width=nil;next_auth=Time.now+5
      zooms=[75,100,125,150,200];base_size=1040
      @modal_depth+=1
      d=Wx::Dialog.new(self,Wx::ID_ANY,"PDF · #{entry['filename']}",size:[920,820],style:Wx::DEFAULT_DIALOG_STYLE|Wx::RESIZE_BORDER)
      d.set_background_colour(@bg);outer=Wx::BoxSizer.new(Wx::VERTICAL);d.set_sizer(outer)
      outer.add(colored_label(d,entry['filename'].to_s,large:true),0,Wx::EXPAND|Wx::ALL,14)
      controls=wrap_sizer
      status=small_label(d,'Baixando PDF verificado…',@fg,points:10)
      previous=next_page=zoom=goto=search_button=search_box=search_list=nil
      search_hits=[]
      sc=Wx::ScrolledWindow.new(d,Wx::ID_ANY,style:Wx::HSCROLL|Wx::VSCROLL|Wx::BORDER_SIMPLE);sc.set_background_colour(@surface);sc.set_scroll_rate(12,12);canvas=Wx::BoxSizer.new(Wx::VERTICAL);sc.set_sizer(canvas)
      draw_page=-> do
        next unless page_image&&native_window_alive?(sc)
        desired=fit_width ? (sc.get_client_size.width-30).clamp(1,2400) : page_image.get_width
        next if shown_width==desired&&native_window_alive?(bitmap)
        shown_width=desired;height=[(page_image.get_height*desired.to_f/page_image.get_width).round,1].max
        display=desired==page_image.get_width ? page_image : page_image.scale(desired,height)
        canvas.clear(true);bitmap=Wx::StaticBitmap.new(sc,Wx::ID_ANY,Wx::Bitmap.new(display));canvas.add(bitmap,0,Wx::ALIGN_CENTER_HORIZONTAL|Wx::ALL,10)
        sc.layout;sc.fit_inside;sc.scroll(0,0)
      end
      sc.evt_size{|event|event.skip;call_after{draw_page.call if fit_width&&native_window_alive?(sc)}}
      render=->(target) do
        next if worker&.alive?||closed||@session_revoked
        page=target;[previous,next_page,zoom,goto].each{|b|b.enable(false) if native_window_alive?(b)}
        status.set_label(File.file?(local) ? 'Renderizando página…' : 'Baixando PDF verificado…')
        size=fit_width ? [[(sc.get_client_size.width*1.7).round,1400].max,2400].min : (base_size*zooms[zoom_index]/100.0).round
        worker=Thread.new do
          begin
            @api.download(sp,entry,local) unless File.file?(local)
            result=rasterizer.render(local,target,size)
            results<<[:ok,result,target] unless rasterizer.cancelled?
          rescue StandardError=>error
            results<<[:error,error,target] unless rasterizer.cancelled?
          end
        end
      end
      previous=button(d,'‹ Anterior',enabled:false){render.call(page-1)};controls.add(previous,0,Wx::RIGHT|Wx::BOTTOM,6)
      next_page=button(d,'Próxima ›',enabled:false){render.call(page+1)};controls.add(next_page,0,Wx::RIGHT|Wx::BOTTOM,6)
      zoom=choice_control(d,Wx::ID_ANY,choices:['Ajustar à largura']+zooms.map{|v|"#{v}%"});zoom.set_selection(0);zoom.set_min_size([156,32]);zoom.enable(false);zoom.evt_choice(zoom.get_id){fit_width=zoom.get_selection==0;zoom_index=zoom.get_selection-1 unless fit_width;render.call(page)};controls.add(zoom,0,Wx::RIGHT|Wx::BOTTOM,6)
      goto=button(d,'Ir para página',enabled:false) do
        f=form('Ir para página',[['page','Número da página (1–'+pages.to_s+')',page.to_s,'']]);next unless f
        target=f['page'].to_s.strip;render.call(target.to_i) if target.match?(/\A\d+\z/)&&target.to_i.between?(1,pages)
      end
      controls.add(goto,0,Wx::RIGHT|Wx::BOTTOM,6)
      controls.add(button(d,'↓ Baixar original'){save_file(entry)},0,Wx::RIGHT|Wx::BOTTOM,6)
      controls.add(button(d,'Fechar'){d.end_modal(Wx::ID_CANCEL)},0,Wx::BOTTOM,6)
      outer.add(controls,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,12)
      search_row=Wx::BoxSizer.new(Wx::HORIZONTAL)
      search_box=text(d,'Buscar no PDF','');search_box.set_hint('Buscar texto no PDF…');search_box.set_min_size([180,34]);search_box.enable(false)
      search_state=small_label(d,'Busca de texto local; PDFs digitalizados exigem OCR.',points:8)
      start_search=-> do
        next if search_worker&.alive?||!File.file?(local)||@session_revoked
        query=search_box.get_value.to_s.strip;next if query.empty?
        search_button.enable(false);search_state.set_label('Procurando nas páginas…')
        search_worker=Thread.new do
          begin;search_results<<[:ok,rasterizer.search(local,query)] unless rasterizer.cancelled?
          rescue StandardError,LoadError=>e;search_results<<[:error,e] unless rasterizer.cancelled?;end
        end
      end
      search_button=button(d,'Buscar',enabled:false){start_search.call};search_row.add(search_box,1,Wx::EXPAND|Wx::RIGHT,6);search_row.add(search_button,0,Wx::ALIGN_CENTER_VERTICAL)
      search_box.evt_key_down{|e|if e.get_key_code==Wx::K_RETURN&&search_button.is_enabled;start_search.call;else;e.skip;end}
      outer.add(search_row,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,12)
      outer.add(search_state,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,12)
      search_list=Wx::ListBox.new(d,Wx::ID_ANY,choices:[]);search_list.set_min_size([-1,104]);search_list.hide
      search_list.evt_listbox(search_list.get_id){|_|hit=search_hits[search_list.get_selection];render.call(hit['page']) if hit&&hit['page']!=page}
      outer.add(search_list,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,12)
      @debug_pdf_controls={'search'=>search_box,'results'=>search_list,'zoom'=>zoom,'viewport'=>sc} if @debug_file
      outer.add(status,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,14);outer.add(sc,1,Wx::EXPAND|Wx::ALL,12)
      timer=Wx::Timer.new(d);d.evt_timer(timer.get_id) do
        Thread.pass
        if @session_revoked||@space!=sp
          d.end_modal(Wx::ID_CANCEL);next
        end
        # A private room can be revoked while the reader is open, without
        # revoking the entire account. Check the authoritative scoped state.
        if Time.now>=next_auth&&!auth_worker&.alive?
          next_auth=Time.now+5
          auth_worker=Thread.new do
            begin
              state=@api.request('state',space:sp)
              found=Array(state['files']).any?{|f|f['id']==entry['id']&&f['deletedAt'].to_s.empty?&&f['sha256']==entry['sha256']}
              auth_results<<found
            rescue StandardError
              auth_results<<false
            end
          end
        end
        begin
          authorized=auth_results.pop(true)
          unless authorized;canvas.clear(true);d.end_modal(Wx::ID_CANCEL);next;end
        rescue ThreadError
        end
        begin
          kind,value=search_results.pop(true)
          search_button.enable(true)
          search_hits=kind==:ok ? value : []
          search_list.clear
          search_hits.each{|hit|search_list.append("Página #{hit['page']} · #{hit['text']}")}
          search_list.show(!search_hits.empty?)
          search_state.set_label(kind==:ok ? (search_hits.empty? ? 'Nenhum texto correspondente. PDFs digitalizados exigem OCR.' : "#{search_hits.length} página(s) encontrada(s)#{search_hits.length==500 ? ' · limite de 500 resultados' : ''}. Selecione para abrir.") : 'Busca de texto indisponível para este PDF.')
          @debug_pdf_search={'count'=>search_hits.length,'pages'=>search_hits.map{|hit|hit['page']}} if @debug_file
          d.layout;write_debug if @debug_file
        rescue ThreadError
        end
        begin
          type,result,target=results.pop(true)
        rescue ThreadError
          next
        end
        if type==:ok
          image=Wx::Image.new(result[:path])
          if image.is_ok
            pages=result[:pages];page=target;page_image=image;shown_width=nil;draw_page.call
            status.set_label("Página #{page} de #{pages} · #{fit_width ? 'Ajustar à largura' : zooms[zoom_index].to_s+'%'}")
            @debug_pdf_reader={'page'=>page,'pages'=>pages,'zoom'=>(fit_width ? 'fit-width' : zooms[zoom_index]),'width'=>image.get_width,'height'=>image.get_height} if @debug_file
            search_box.enable(true);search_button.enable(true) unless search_worker&.alive?
            previous.enable(page>1);next_page.enable(page<pages);goto.enable(pages>1);zoom.enable(true)
          else
            status.set_label('Não foi possível abrir o bitmap da página.')
          end
        else
          error=result
          if error.is_a?(WorkspaceApi::Error)&&[401,403].include?(error.status)
            canvas.clear(true);d.end_modal(Wx::ID_CANCEL);next
          end
          status.set_label(error.message.to_s[0,180]);d.layout
          previous.enable(page>1&&pages>0);next_page.enable(page<pages);goto.enable(pages>1);zoom.enable(pages>0)
        end
        d.layout;write_debug if @debug_file
      end
      timer.start(100);render.call(1);d.center_on_parent;show_workspace_modal(d)
    ensure
      closed=true
      timer&.stop;rasterizer&.cancel
      threads=[worker,search_worker].compact
      if threads.any?(&:alive?)
        # Do not block window close on a transfer or parser. Keep the private
        # temporary directory until all workers have dropped their handles.
        Thread.new do
          threads.each(&:join);FileUtils.remove_entry_secure(dir) if dir&&File.directory?(dir)
        rescue SystemCallError
        end
      elsif dir&&File.directory?(dir)
        FileUtils.remove_entry_secure(dir)
      end
      @debug_pdf_reader=nil if @debug_file;@debug_pdf_search=nil if @debug_file;@debug_pdf_controls=nil if @debug_file
      if d;d.destroy if native_window_alive?(d);@modal_depth=[@modal_depth-1,0].max;end
    end
  end
end
