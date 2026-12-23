# frozen_string_literal: true
require_relative 'native_i18n'
require 'rbconfig'
require 'base64'
require 'tmpdir'
require 'timeout'
require 'fileutils'
require_relative 'viewer_zoom'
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
        raise WorkspaceNative::I18n.mark('Leitura cancelada.',"Leitura cancelada.") if @cancelled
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
            raise WorkspaceNative::I18n.mark('O renderizador foi cancelado ou excedeu o tempo limite.',"O renderizador foi cancelado ou excedeu o tempo limite.")
          end
          sleep(0.04)
        end
      ensure
        @lock.synchronize{@pid=nil}
      end
      raise WorkspaceNative::I18n.mark('Não foi possível renderizar a página. O PDF pode estar protegido, danificado ou o leitor indisponível.',"Não foi possível renderizar a página. O PDF pode estar protegido, danificado ou o leitor indisponível.") unless status&.success?&&!cancelled?
      (File.binread(log,64*1024)||''.b).force_encoding(WorkspaceNative::I18n.mark('UTF-8',"UTF-8")).scrub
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
      raise WorkspaceNative::I18n.mark('Leitura cancelada.',"Leitura cancelada.") if cancelled?
      raise WorkspaceNative::I18n.mark('Arquivo não é um PDF válido.',"Arquivo não é um PDF válido.") unless File.file?(file)&&File.binread(file,1024).include?(WorkspaceNative::I18n.mark('%PDF-',"%PDF-"))
      page=page.to_i;max_side=max_side.to_i.clamp(400,2400);image=File.join(@dir,'page.png')
      File.delete(image) if File.file?(image)
      if windows?
        ps=File.join(ENV.fetch('SystemRoot',WorkspaceNative::I18n.mark('C:/Windows',"C:/Windows")),WorkspaceNative::I18n.mark('System32',"System32"),'WindowsPowerShell','v1.0','powershell.exe')
        raise WorkspaceNative::I18n.mark('Leitor nativo do Windows indisponível.',"Leitor nativo do Windows indisponível.") unless File.file?(ps)
        code=Base64.strict_encode64(WINDOWS_RENDER.encode(WorkspaceNative::I18n.mark('UTF-16LE',"UTF-16LE")))
        result=run([ps,WorkspaceNative::I18n.mark('-NoLogo',"-NoLogo"),WorkspaceNative::I18n.mark('-NoProfile',"-NoProfile"),WorkspaceNative::I18n.mark('-NonInteractive',"-NonInteractive"),WorkspaceNative::I18n.mark('-WindowStyle',"-WindowStyle"),WorkspaceNative::I18n.mark('Hidden',"Hidden"),WorkspaceNative::I18n.mark('-EncodedCommand',"-EncodedCommand"),code],{
          'WORKSPACE_PDF_FILE'=>File.expand_path(file).tr('/',92.chr),'WORKSPACE_PDF_PAGE'=>page.to_s,
          'WORKSPACE_PDF_SIZE'=>max_side.to_s,'WORKSPACE_PDF_IMAGE'=>File.expand_path(image).tr('/',92.chr)})
        count=result.lines.map(&:strip).reverse.find{|line|line.match?(/\A[1-9][0-9]*\z/)}.to_i
      else
        # Development/Linux desktop: local Poppler executable, no shell.
        unless @pdf_page_count
          info=run(['pdfinfo',file],{'LC_ALL'=>'C'});@pdf_page_count=info[/^Pages:\s+(\d+)/,1].to_i
        end
        count=@pdf_page_count
        raise WorkspaceNative::I18n.mark('Número de página inválido.',"Número de página inválido.") unless page.between?(1,count)
        run(['pdftoppm','-f',page.to_s,'-l',page.to_s,'-singlefile','-scale-to',max_side.to_s,'-png',file,image.delete_suffix('.png')],{'LC_ALL'=>'C'})
      end
      raise WorkspaceNative::I18n.mark('Renderização de PDF inválida.',"Renderização de PDF inválida.") unless count>0&&page.between?(1,count)&&File.file?(image)&&File.size(image).between?(8,32_000_000)&&File.binread(image,8)==WorkspaceNative::I18n.mark("\x89PNG\r\n\x1a\n","\\x89PNG\\r\n\\x1a\n").b
      {path:image,pages:count}
    end
  end

  # Virtual page slots; only screen-visible and near-screen pages have
  # bitmaps. Slots use the first page's aspect ratio, while each actual
  # bitmap is centered and preserves its own aspect ratio (mixed sizes).
  class PdfPageLayout
    GAP=16
    RATE=12
    MAX_PAGES=100_000
    attr_reader :columns,:pages,:slot_width,:slot_height,:row_height,:virtual_width,:virtual_height,:mode
    def initialize(pages:,columns:,width:,height:,aspect:,mode:)
      @pages=pages.to_i.clamp(1,MAX_PAGES);@columns=columns.to_i.clamp(1,2)
      @width=[width.to_i,1].max;@height=[height.to_i,1].max;@mode=mode
      aspect=aspect.to_f.clamp(0.15,6.0)
      if mode=='fit-width'
        w=[(@width-(@columns+1)*GAP)/@columns,64].max;h=w/aspect
      elsif mode=='fit-height'
        h=[@height-2*GAP,64].max;w=h*aspect
      else
        side=1040*mode.to_i/100.0
        w=aspect>=1 ? side : side*aspect;h=aspect>=1 ? side/aspect : side
      end
      ratio=[1.0,2400.0/[w,h].max].min
      @slot_width=[(w*ratio).round,64].max;@slot_height=[(h*ratio).round,64].max
      @row_height=@slot_height+GAP;@rows=(@pages.to_f/@columns).ceil
      @virtual_width=[@width,@columns*@slot_width+(@columns+1)*GAP].max
      # Last page can reach the top even in fit-height or small zoom mode.
      @virtual_height=[@rows*@row_height+GAP+[@height-@row_height,0].max,@height].max
    end
    def row(page);(page.to_i.clamp(1,@pages)-1)/@columns;end
    def page_for_y(y);((y.to_i+RATE)/@row_height*@columns+1).clamp(1,@pages);end
    def y_for_page(page);row(page)*@row_height;end
    def rect(page)
      i=page-1;left=(@virtual_width-(@columns*@slot_width+(@columns-1)*GAP))/2
      [left+(i%@columns)*(@slot_width+GAP),GAP+(i/@columns)*@row_height,@slot_width,@slot_height]
    end
    def visible(y,height,overscan=0)
      lower=[(y.to_i/@row_height)-overscan,0].max
      upper=[((y.to_i+[height.to_i,1].max-1)/@row_height)+overscan,@rows-1].min
      first=lower*@columns+1;last=[(upper+1)*@columns,@pages].min
      first<=last ? (first..last).to_a : []
    end
    def key;[@pages,@columns,@slot_width,@slot_height,@virtual_width,@virtual_height,@mode];end
    def render_size
      mode.is_a?(Integer) ? (1040*mode/100.0).round.clamp(400,2400) : ([[slot_width,slot_height].max*1.4,900].max.round).clamp(400,2400)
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
      return if @session_revoked
      entry=item('files',file['id'])
      return set_status_text(WorkspaceNative::I18n.mark('Este arquivo não está mais disponível.',"Este arquivo não está mais disponível.")) unless entry&&entry['deletedAt'].to_s.empty?&&pdf_file?(entry)
      return Wx.message_box(WorkspaceNative::I18n.mark('PDF acima de 128 MiB. Baixe o original para abrir no leitor do sistema.',"PDF acima de 128 MiB. Baixe o original para abrir no leitor do sistema."),@brand,Wx::OK|Wx::ICON_INFORMATION,self) unless entry['bytes'].to_i.between?(1,128*1024*1024)
      begin
        require 'pdf/reader'
      rescue LoadError
      end
      sp=@space;dir=Dir.mktmpdir('workspace-pdf-');local=File.join(dir,'verified.pdf')
      rasterizer=NativePdfRasterizer.new(dir);results=Queue.new;search_results=Queue.new;worker=nil;search_worker=nil;auth_worker=nil;auth_results=Queue.new;closed=false;page=1;pages=0;aspect=0.707;mode='fit-width';columns=1;layout=nil;cache={};failed={};pending=nil;thumb_cache={};thumb_failed={};thumb_visible=true;next_auth=Time.now+5;generation=0;last_scroll=nil;focus_page=1
      zooms=[25,50,75,100,125,150,200];modes=['fit-width','fit-height']+zooms;mode_labels=[WorkspaceNative::I18n.mark('Ajustar à largura',"Ajustar à largura"),WorkspaceNative::I18n.mark('Ajustar à altura',"Ajustar à altura")]+zooms.map{|z|"#{z}%"};cache_limit=12;cache_bytes_limit=80*1024*1024;thumb_limit=32;thumb_h=132
      @modal_depth+=1
      d=Wx::Dialog.new(self,Wx::ID_ANY,WorkspaceNative::I18n.mark("PDF · #{entry['filename']}","PDF · {0}"),size:[920,820],style:Wx::DEFAULT_DIALOG_STYLE|Wx::RESIZE_BORDER)
      d.set_background_colour(@bg);outer=Wx::BoxSizer.new(Wx::VERTICAL);d.set_sizer(outer)
      outer.add(colored_label(d,entry['filename'].to_s,large:true),0,Wx::EXPAND|Wx::ALL,14)
      controls=wrap_sizer;status=small_label(d,WorkspaceNative::I18n.mark('Baixando PDF verificado…',"Baixando PDF verificado…"),@fg,points:10)
      previous=next_page=zoom=spread=goto=search_button=search_box=search_list=nil
      search_hits=[]
      sc=Wx::ScrolledWindow.new(d,Wx::ID_ANY,style:Wx::HSCROLL|Wx::VSCROLL|Wx::BORDER_SIMPLE);sc.set_background_colour(@surface);sc.set_scroll_rate(PdfPageLayout::RATE,PdfPageLayout::RATE)
      thumb=Wx::ScrolledWindow.new(d,Wx::ID_ANY,style:Wx::VSCROLL|Wx::BORDER_SIMPLE);thumb.set_background_colour(@bg);thumb.set_min_size([138,-1]);thumb.set_scroll_rate(0,PdfPageLayout::RATE)
      thumb_y=-> do
        pos=thumb.get_view_start_pixels;pos.respond_to?(:y) ? pos.y : pos[1]
      end
      thumb_pages=-> do
        next [] unless thumb_visible&&pages>0
        first=[thumb_y.call/thumb_h+1,1].max;last=[((thumb_y.call+thumb.get_client_size.height)/thumb_h)+1,pages].min
        first<=last ? (first..last).to_a : []
      end
      make_thumb=->(number,image) do
        iw,ih=image.get_width,image.get_height;factor=[94.0/iw,100.0/ih].min
        tw,th=[(iw*factor).round,1].max,[(ih*factor).round,1].max
        thumb_cache.delete(number);thumb_cache[number]=Wx::Bitmap.new(image.scale(tw,th))
        while thumb_cache.size>thumb_limit
          old=thumb_cache.keys.find{|n|!thumb_pages.call.include?(n)}||thumb_cache.keys.first;thumb_cache.delete(old)
        end
        thumb.refresh if thumb_visible
      end
      thumb.evt_paint do
        thumb.paint do |dc|
          thumb.prepare_dc(dc);dc.set_background(Wx::Brush.new(@bg));dc.clear;dc.set_font(get_font)
          thumb_pages.call.each do |n|
            y=(n-1)*thumb_h;selected=n==page;dc.set_pen(Wx::Pen.new(selected ? @accent : @line));dc.set_brush(Wx::Brush.new(@surface));dc.draw_rectangle(10,y+6,106,110)
            if (bmp=thumb_cache[n]);dc.draw_bitmap(bmp,10+(106-bmp.get_width)/2,y+8+(100-bmp.get_height)/2,true);end
            dc.set_text_foreground(selected ? @accent : @fg);label=n.to_s;w,h=dc.get_text_extent(label);dc.draw_text(label,63-w/2,y+116)
          end
        end
      end
      thumb.evt_scrollwin{|event|event.skip;call_after{thumb.refresh if native_window_alive?(thumb)&&!closed}}
      thumb.evt_mousewheel{|event|event.skip;call_after{thumb.refresh if native_window_alive?(thumb)&&!closed}}
      xy=-> do
        p=sc.get_view_start_pixels
        p.respond_to?(:x) ? [p.x,p.y] : p
      end
      visible=->(extra=0){layout ? layout.visible(xy.call[1],sc.get_client_size.height,extra) : [1]}
      draw_status=-> do
        next unless layout&&pages>0
        y=xy.call[1];first=layout.page_for_y(y)
        previous_page=page;page=(focus_page&&layout.row(focus_page)==layout.row(first)) ? focus_page : first
        focus_page=page
        last=[first+columns-1,pages].min
        descr=first==last ? WorkspaceNative::I18n.mark("Página #{first} de #{pages}","Página {0} de {1}") : WorkspaceNative::I18n.mark("Páginas #{first}–#{last} de #{pages}","Páginas {0}–{1} de {2}")
        status.set_label(WorkspaceNative::I18n.mark("#{descr} · #{mode_labels[modes.index(mode)]} · Rolagem contínua","{0} · {1} · Rolagem contínua"))
        if thumb_visible&&native_window_alive?(thumb)
          ty=(page-1)*thumb_h;th=thumb.get_client_size.height
          thumb.scroll(0,(ty/PdfPageLayout::RATE.to_f).floor) if page!=previous_page&&(ty<thumb_y.call||ty+thumb_h>thumb_y.call+th)
          thumb.refresh
        end
        previous.enable(first>1);next_page.enable(last<pages);goto.enable(pages>1)
        if @debug_file
          shown=cache[page]||cache[first]||cache[visible.call.first]
          @debug_pdf_reader={'page'=>page,'pages'=>pages,'zoom'=>mode,'columns'=>columns,'visible'=>visible.call,'cached'=>cache.keys.sort,'cacheCount'=>cache.size,'thumbnailCount'=>thumb_cache.size,'thumbnailVisible'=>thumb_visible,'thumbnailPages'=>thumb_pages.call,'thumbnailCached'=>thumb_cache.keys.sort,'cacheBytes'=>cache.values.sum{|v|v[:bytes]},'scroll'=>xy.call,'slotWidth'=>layout.slot_width,'slotHeight'=>layout.slot_height,'viewport'=>[sc.get_client_size.width,sc.get_client_size.height],'width'=>shown ? shown[:source_width] : 0,'height'=>shown ? shown[:source_height] : 0}
          write_debug
        end
      end
      reflow=->(target=nil) do
        next unless pages>0&&native_window_alive?(sc)
        old=layout;old_x,old_y=xy.call;anchor=target||focus_page||(old&&old.page_for_y(old_y))||1
        size=sc.get_client_size
        fresh=PdfPageLayout.new(pages:pages,columns:columns,width:size.width,height:size.height,aspect:aspect,mode:mode)
        next if old&&old.key==fresh.key&&target.nil?
        if !old||[old.slot_width,old.slot_height,old.render_size]!=[fresh.slot_width,fresh.slot_height,fresh.render_size]
          generation+=1;cache.clear;failed.clear
        end
        layout=fresh;focus_page=anchor
        offset=target||!old ? 0 : ((old_y-old.y_for_page(anchor)).to_f/old.row_height*layout.row_height).round.clamp(0,layout.row_height-1)
        sc.set_virtual_size([layout.virtual_width,layout.virtual_height])
        horizontal=target||!old ? 0 : (old_x.to_f/[old.slot_width,1].max*layout.slot_width/PdfPageLayout::RATE).round
        sc.scroll(horizontal,((layout.y_for_page(anchor)+offset)/PdfPageLayout::RATE.to_f).ceil)
        sc.refresh;draw_status.call
      end
      jump=->(target) do
        next unless layout&&target.to_i.between?(1,pages)
        focus_page=target;sc.scroll(0,(layout.y_for_page(target)/PdfPageLayout::RATE.to_f).ceil);sc.refresh;draw_status.call
      end
      thumb.evt_left_up do |e|
        number=(thumb_y.call+e.y)/thumb_h+1;jump.call(number) if number.between?(1,pages)
      end
      sc.evt_paint do
        sc.paint do |dc|
          sc.prepare_dc(dc);dc.set_background(Wx::Brush.new(@surface));dc.clear;dc.set_font(get_font);dc.set_text_foreground(@fg)
          if layout
            visible.call.each do |n|
              x,y,w,h=layout.rect(n);dc.set_pen(Wx::Pen.new(@line));dc.set_brush(Wx::Brush.new(@bg));dc.draw_rectangle(x,y,w,h)
              if (item=cache[n])
                bmp=item[:bitmap];dc.draw_bitmap(bmp,x+(w-bmp.get_width)/2,y+(h-bmp.get_height)/2,true)
              else
                label=failed[n] ? WorkspaceNative::I18n.mark("Página #{n} · falha ao renderizar","Página {0} · falha ao renderizar") : WorkspaceNative::I18n.mark("Página #{n} · carregando…","Página {0} · carregando…")
                dc.draw_text(label,x+12,y+12)
              end
            end
          else
            dc.draw_text(WorkspaceNative::I18n.mark('Baixando PDF verificado…',"Baixando PDF verificado…"),20,20)
          end
        end
      end
      sc.evt_size{|event|event.skip;call_after{reflow.call if native_window_alive?(sc)&&!closed}}
      sc.evt_scrollwin{|event|event.skip;call_after{if native_window_alive?(sc)&&!closed;focus_page=nil;sc.refresh;draw_status.call;end}}
      sc.evt_mousewheel{|event|event.skip;call_after{if native_window_alive?(sc)&&!closed;focus_page=nil;sc.refresh;draw_status.call;end}}
      render=->(target,size,gen,lane=:page) do
        next if worker&.alive?||closed||@session_revoked
        pending=[target,lane]
        worker=Thread.new do
          begin
            @api.download(sp,entry,local) unless File.file?(local)
            result=rasterizer.render(local,target,size)
            results<<[:ok,result,target,gen,lane] unless rasterizer.cancelled?
          rescue StandardError=>error
            results<<[:error,error,target,gen,lane] unless rasterizer.cancelled?
          end
        end
      end
      previous=button(d,WorkspaceNative::I18n.mark('‹ Anterior',"‹ Anterior"),enabled:false){jump.call([layout.page_for_y(xy.call[1])-columns,1].max)};controls.add(previous,0,Wx::RIGHT|Wx::BOTTOM,6)
      next_page=button(d,WorkspaceNative::I18n.mark('Próxima ›',"Próxima ›"),enabled:false){jump.call([layout.page_for_y(xy.call[1])+columns,pages].min)};controls.add(next_page,0,Wx::RIGHT|Wx::BOTTOM,6)
      zoom=choice_control(d,Wx::ID_ANY,choices:mode_labels);zoom.set_selection(0);zoom.set_min_size([156,32]);zoom.enable(false);zoom.evt_choice(zoom.get_id){mode=modes[zoom.get_selection];reflow.call};controls.add(zoom,0,Wx::RIGHT|Wx::BOTTOM,6)
      zoom.set_tool_tip(WorkspaceNative::I18n.mark('Ctrl + / Ctrl - · Ctrl 0 ajusta à largura',"Ctrl + / Ctrl - · Ctrl 0 ajusta à largura"))
      d.evt_char_hook do |event|
        command=ViewerZoom.command(event)
        if command&&layout&&zoom.is_enabled
          current=mode.is_a?(Integer) ? mode : [layout.slot_width,layout.slot_height].max/1040.0*100
          target=command==:reset ? 'fit-width' : ViewerZoom.adjacent(zooms,current,command)
          if target;mode=target;zoom.set_selection(modes.index(target));reflow.call;end
        else;event.skip;end
      end
      spread=choice_control(d,Wx::ID_ANY,choices:[WorkspaceNative::I18n.mark('Uma página por linha',"Uma página por linha"),WorkspaceNative::I18n.mark('Duas páginas lado a lado',"Duas páginas lado a lado")]);spread.set_selection(0);spread.set_min_size([196,32]);spread.enable(false);spread.evt_choice(spread.get_id){columns=spread.get_selection+1;reflow.call(focus_page||page)};controls.add(spread,0,Wx::RIGHT|Wx::BOTTOM,6)
      goto=button(d,WorkspaceNative::I18n.mark('Ir para página',"Ir para página"),enabled:false) do
        f=form(WorkspaceNative::I18n.mark('Ir para página',"Ir para página"),[['page',WorkspaceNative::I18n.mark('Número da página (1–',"Número da página (1–")+pages.to_s+')',page.to_s,'']]);next unless f
        target=f['page'].to_s.strip;jump.call(target.to_i) if target.match?(/\A\d+\z/)&&target.to_i.between?(1,pages)
      end
      controls.add(goto,0,Wx::RIGHT|Wx::BOTTOM,6)
      toggle_thumb=button(d,WorkspaceNative::I18n.mark('Miniaturas ▾',"Miniaturas ▾")) do
        thumb_visible=!thumb_visible;thumb.show(thumb_visible);toggle_thumb.set_label(thumb_visible ? WorkspaceNative::I18n.mark('Miniaturas ▾',"Miniaturas ▾") : WorkspaceNative::I18n.mark('Miniaturas ▸',"Miniaturas ▸"));d.layout;reflow.call(focus_page||page);draw_status.call
      end
      controls.add(toggle_thumb,0,Wx::RIGHT|Wx::BOTTOM,6);controls.add(button(d,WorkspaceNative::I18n.mark('↓ Baixar original',"↓ Baixar original")){save_file(entry)},0,Wx::RIGHT|Wx::BOTTOM,6);controls.add(viewer_expand_button(d),0,Wx::RIGHT|Wx::BOTTOM,6);controls.add(button(d,WorkspaceNative::I18n.mark('Fechar',"Fechar")){d.end_modal(Wx::ID_CANCEL)},0,Wx::BOTTOM,6)
      outer.add(controls,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,12)
      search_row=Wx::BoxSizer.new(Wx::HORIZONTAL);search_box=text(d,WorkspaceNative::I18n.mark('Buscar no PDF',"Buscar no PDF"),'');search_box.set_hint(WorkspaceNative::I18n.mark('Buscar texto no PDF…',"Buscar texto no PDF…"));search_box.set_min_size([180,34]);search_box.enable(false)
      search_state=small_label(d,WorkspaceNative::I18n.mark('Busca de texto local; PDFs digitalizados exigem OCR.',"Busca de texto local; PDFs digitalizados exigem OCR."),points:8)
      start_search=-> do
        next if search_worker&.alive?||!File.file?(local)||@session_revoked
        query=search_box.get_value.to_s.strip;next if query.empty?
        search_button.enable(false);search_state.set_label(WorkspaceNative::I18n.mark('Procurando nas páginas…',"Procurando nas páginas…"))
        search_worker=Thread.new do
          begin;search_results<<[:ok,rasterizer.search(local,query)] unless rasterizer.cancelled?
          rescue StandardError,LoadError=>e;search_results<<[:error,e] unless rasterizer.cancelled?;end
        end
      end
      search_button=button(d,WorkspaceNative::I18n.mark('Buscar',"Buscar"),enabled:false){start_search.call};search_row.add(search_box,1,Wx::EXPAND|Wx::RIGHT,6);search_row.add(search_button,0,Wx::ALIGN_CENTER_VERTICAL)
      search_box.evt_key_down{|e|if e.get_key_code==Wx::K_RETURN&&search_button.is_enabled;start_search.call;else;e.skip;end}
      outer.add(search_row,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,12);outer.add(search_state,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,12)
      search_list=Wx::ListBox.new(d,Wx::ID_ANY,choices:[]);search_list.set_min_size([-1,104]);search_list.hide
      search_list.evt_listbox(search_list.get_id){|_|hit=search_hits[search_list.get_selection];jump.call(hit['page']) if hit}
      outer.add(search_list,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,12)
      @debug_pdf_controls={'search'=>search_box,'results'=>search_list,'zoom'=>zoom,'spread'=>spread,'viewport'=>sc,'thumbnails'=>thumb} if @debug_file
      outer.add(status,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,14);body=Wx::BoxSizer.new(Wx::HORIZONTAL);body.add(thumb,0,Wx::EXPAND|Wx::RIGHT,8);body.add(sc,1,Wx::EXPAND);outer.add(body,1,Wx::EXPAND|Wx::ALL,12)
      timer=Wx::Timer.new(d);d.evt_timer(timer.get_id) do
        Thread.pass
        if @session_revoked||@space!=sp;d.end_modal(Wx::ID_CANCEL);next;end
        if Time.now>=next_auth&&!auth_worker&.alive?
          next_auth=Time.now+5
          auth_worker=Thread.new do
            begin
              state=@api.request('state',space:sp)
              auth_results<<Array(state['files']).any?{|f|f['id']==entry['id']&&f['deletedAt'].to_s.empty?&&f['sha256']==entry['sha256']}
            rescue StandardError;auth_results<<false;end
          end
        end
        begin
          unless auth_results.pop(true);cache.clear;d.end_modal(Wx::ID_CANCEL);next;end
        rescue ThreadError;end
        begin
          kind,value=search_results.pop(true);search_button.enable(true);search_hits=kind==:ok ? value : [];search_list.clear
          search_hits.each{|hit|search_list.append(WorkspaceNative::I18n.mark("Página #{hit['page']} · #{hit['text']}","Página {0} · {1}"))};search_list.show(!search_hits.empty?)
          search_state.set_label(kind==:ok ? (search_hits.empty? ? WorkspaceNative::I18n.mark('Nenhum texto correspondente. PDFs digitalizados exigem OCR.',"Nenhum texto correspondente. PDFs digitalizados exigem OCR.") : WorkspaceNative::I18n.mark("#{search_hits.length} página(s) encontrada(s)#{search_hits.length==500 ? WorkspaceNative::I18n.mark(' · limite de 500 resultados'," · limite de 500 resultados") : ''}. Selecione para abrir.","{0} página(s) encontrada(s){1}. Selecione para abrir.")) : WorkspaceNative::I18n.mark('Busca de texto indisponível para este PDF.',"Busca de texto indisponível para este PDF."))
          @debug_pdf_search={'count'=>search_hits.length,'pages'=>search_hits.map{|hit|hit['page']}} if @debug_file
          d.layout;write_debug if @debug_file
        rescue ThreadError;end
        begin
          type,result,target,gen,lane=results.pop(true);pending=nil
          if type==:ok
            image=Wx::Image.new(result[:path])
            if image.is_ok
              if pages==0
                if result[:pages]>PdfPageLayout::MAX_PAGES
                  status.set_label(WorkspaceNative::I18n.mark('PDF acima de 100.000 páginas. Baixe o original para abrir no leitor do sistema.',"PDF acima de 100.000 páginas. Baixe o original para abrir no leitor do sistema."))
                  next
                end
                pages=result[:pages];aspect=image.get_width.to_f/image.get_height;thumb.set_virtual_size([138,pages*thumb_h]);reflow.call(1);gen=generation
                search_box.enable(true);search_button.enable(true);zoom.enable(true);spread.enable(true)
              end
              make_thumb.call(target,image)
              if lane==:page&&gen==generation
                sw,sh=image.get_width,image.get_height
                factor=[layout.slot_width.to_f/sw,layout.slot_height.to_f/sh].min;dw,dh=[(sw*factor).round,1].max,[(sh*factor).round,1].max
                bitmap=Wx::Bitmap.new(dw==sw&&dh==sh ? image : image.scale(dw,dh))
                cache.delete(target);cache[target]={bitmap:bitmap,bytes:dw*dh*4,source_width:sw,source_height:sh}
                shown=visible.call
                while cache.size>cache_limit||cache.values.sum{|v|v[:bytes]}>cache_bytes_limit
                  victim=cache.keys.find{|n|!shown.include?(n)}||cache.keys.first
                  cache.delete(victim)
                end
              end
            else
              lane==:thumb ? thumb_failed[target]=true : failed[target]=true
              status.set_label(WorkspaceNative::I18n.mark('Não foi possível abrir o bitmap da página.',"Não foi possível abrir o bitmap da página.")) if pages==0
            end
          else
            if result.is_a?(WorkspaceApi::Error)&&[401,403].include?(result.status);cache.clear;d.end_modal(Wx::ID_CANCEL);next;end
            if lane==:thumb;thumb_failed[target]=true;elsif gen==generation;failed[target]=true;end
            status.set_label(result.message.to_s[0,180]) if pages==0
          end
          sc.refresh;draw_status.call
        rescue ThreadError;end
        if layout
          y=xy.call[1]
          if last_scroll!=y;last_scroll=y;sc.refresh;draw_status.call;end
          shown=visible.call;near=visible.call(1)
          if !pending&&!worker&.alive?
            target=shown.find{|n|!cache.key?(n)&&!failed[n]}
            if target
              render.call(target,layout.render_size,generation)
            elsif (target=thumb_pages.call.find{|n|!thumb_cache.key?(n)&&!thumb_failed[n]})
              render.call(target,180,generation,:thumb)
            elsif cache.size<cache_limit&&(target=near.find{|n|!cache.key?(n)&&!failed[n]})
              render.call(target,layout.render_size,generation)
            end
          end
        end
      end
      timer.start(100);render.call(1,1400,generation);d.center_on_parent;show_workspace_modal(d)
    ensure
      closed=true;timer&.stop;rasterizer&.cancel;cache&.clear;thumb_cache&.clear
      threads=[worker,search_worker].compact
      if threads.any?(&:alive?)
        Thread.new do
          threads.each(&:join);FileUtils.remove_entry_secure(dir) if dir&&File.directory?(dir)
        rescue SystemCallError;end
      elsif dir&&File.directory?(dir)
        FileUtils.remove_entry_secure(dir)
      end
      @debug_pdf_reader=nil if @debug_file;@debug_pdf_search=nil if @debug_file;@debug_pdf_controls=nil if @debug_file
      if d;d.destroy if native_window_alive?(d);@modal_depth=[@modal_depth-1,0].max;write_debug if @debug_file;end
    end
  end
end
