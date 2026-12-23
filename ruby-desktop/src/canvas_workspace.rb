# frozen_string_literal: true
module WorkspaceNative
  module CanvasWorkspace
    def graph(p,s)
      toolbar(p,s,[['Voltar às notas',true,-> {navigate('notes')}]])
      @graph_zoom=(@graph_zoom||1.0).clamp(0.15,4);@graph_pan||=[30,30]
      panel=Wx::Panel.new(p,Wx::ID_ANY,style:Wx::BORDER_NONE)
      graph_bg=(@brand=='Orbis' ? orbis_tone('#20282f') : Wx::Colour.new('#080808'))
      panel.set_background_colour(graph_bg);panel.set_cursor(Wx::Cursor.new(Wx::CURSOR_HAND))
      ns=rows('notes');selected=[];world={};bounds={};down=nil;pan=false;pressed=nil;hover=nil
      @debug_graph_panel=panel if @debug_file
      redraw=-> {
        selected=ns.select{|n|n['title'].to_s.downcase.include?(@graph_search.to_s.downcase)}
        rad=[[selected.size*28,65].max,1300].min
        world=selected.each_with_index.to_h do |n,i|
          a=i.to_f/[selected.size,1].max*Math::PI*2-Math::PI/2
          [n['id'],selected.size==1 ? [200,140] : [rad+100+Math.cos(a)*rad,rad+70+Math.sin(a)*rad]]
        end
        panel.refresh
      }
      zoom=->(factor,anchor=nil) {
        old=@graph_zoom;@graph_zoom=(old*factor).clamp(0.15,4)
        if anchor;@graph_pan=anchor.each_with_index.map{|v,i|v-(v-@graph_pan[i])*@graph_zoom/old};end
        panel.refresh
      }
      bar=wrap_sizer;search=text(p,'',@graph_search.to_s);search.set_hint('Filtrar notas…')
      @debug_graph_search=search if @debug_file;search.set_min_size([[tool_width('graph')-260,120].max.clamp(120,370),36]);bar.add(search,0,Wx::RIGHT|Wx::BOTTOM,6)
      [['−',-> {zoom.call(0.8)}],['＋',-> {zoom.call(1.25)}],['Centralizar',-> {@graph_zoom=1.0;@graph_pan=[30,30];panel.refresh}]].each{|label,cb|bar.add(button(p,label,{},&cb),0,Wx::RIGHT|Wx::BOTTOM,6)}
      s.add(bar,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,26)
      screen=->(xy){xy.each_with_index.map{|v,i|(@graph_pan[i]+v*@graph_zoom).round}}
      panel.evt_paint do
        panel.paint do |dc|
          w=panel.get_client_size.width;h=panel.get_client_size.height
          dc.set_background(Wx::Brush.new(graph_bg));dc.clear
          dc.set_pen(Wx::Pen.new((@brand=='Orbis' ? orbis_tone('#3d4d56') : Wx::Colour.new('#303030')),1))
          dc.set_brush(Wx::Brush.new((@brand=='Orbis' ? orbis_tone('#3d4d56') : Wx::Colour.new('#303030'))));dc.set_pen(Wx::TRANSPARENT_PEN)
          11.step(w,22){|x|11.step(h,22){|y|dc.draw_circle(x,y,1)}}
          dc.set_brush(Wx::TRANSPARENT_BRUSH);dc.set_pen(Wx::Pen.new(@line));dc.draw_rectangle(0,0,w-1,h-1)
          dc.set_pen(Wx::Pen.new(Wx::Colour.new('#686868'),[(@graph_zoom*1.5).round,1].max))
          positions=world.transform_values{|xy|screen.call(xy)};seen={}
          selected.each do |n|
            extra=n['body'].to_s.scan(/\[\[([^\]]+)\]\]/).flatten.filter_map{|t|ns.find{|r|r['title'].to_s.casecmp?(t.strip)||r['id']==t}&.fetch('id',nil)}
            (Array(n['links'])+extra).each{|id|a=positions[n['id']];b=positions[id];key=[n['id'],id].sort;next if !b||id==n['id']||seen[key];seen[key]=true;dc.draw_line(*a,*b)}
          end
          dc.set_font(Wx::Font.new([(@graph_zoom*8.3).round,2].max,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face))
          bounds={}
          selected.each do |n|
            x,y=positions[n['id']];label=n['title'].to_s;label='Sem título' if label.empty?
            tw,th=dc.get_text_extent(label);limit=(180*@graph_zoom).round
            until tw<=limit-([(@graph_zoom*24).round,2].max)||label.length<3
              label=label.delete_suffix('…')[0...-1]+'…';tw,th=dc.get_text_extent(label)
            end
            ww=[[tw+(24*@graph_zoom).round,12].max,limit].min;hh=[th+(14*@graph_zoom).round,8].max
            rect=[x-ww/2,y-hh/2,ww,hh];bounds[n['id']]=rect
            dc.set_brush(Wx::Brush.new(hover==n['id'] ? @fg : @surface));dc.set_pen(Wx::Pen.new(Wx::Colour.new('#bbbbbb'),1))
            dc.draw_rounded_rectangle(*rect,[hh/2,20].min);dc.set_text_foreground(hover==n['id'] ? @bg : @fg);dc.draw_text(label,x-tw/2,y-th/2)
          end
          dc.set_font(Wx::Font.new(8,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face));dc.set_text_foreground(Wx::Colour.new('#aaaaaa'))
          dc.draw_text("#{ns.size} nós · #{(@graph_zoom*100).round}%",18,[h-24,0].max)
          dc.draw_text('Nenhuma nota.',20,20) if selected.empty?
          if @debug_file;@debug_graph_nodes=bounds.dup;call_after{write_debug if native_window_alive?(panel)};end
        end
      end
      hit=->(e){bounds.find{|_,(x,y,w,h)|e.x.between?(x,x+w)&&e.y.between?(y,y+h)}&.first}
      panel.evt_left_down{|e|pressed=hit.call(e);pan=pressed.nil?;down=[e.x,e.y];@canvas_drag=true;panel.capture_mouse unless panel.has_capture?}
      panel.evt_motion{|e|if pan&&down&&e.left_is_down;@graph_pan[0]+=e.x-down[0];@graph_pan[1]+=e.y-down[1];down=[e.x,e.y];panel.refresh;else;new_hover=hit.call(e);if new_hover!=hover;hover=new_hover;panel.refresh;end;end}
      panel.evt_left_up{|e|id=pressed;pressed=nil;pan=false;down=nil;@canvas_drag=false;panel.release_mouse if panel.has_capture?;if id&&hit.call(e)==id&&allowed_to_change?;@selected_note=id;call_after do;already=@layout_model.leaves.include?('notes');navigate('notes');@tool_refreshers['notes'].call if already;end;end}
      panel.evt_mousewheel{|e|zoom.call(e.get_wheel_rotation>0 ? 1.12 : 0.89,[e.x,e.y])}
      panel.evt_mouse_capture_lost{|_|pressed=nil;pan=false;down=nil;@canvas_drag=false} if panel.respond_to?(:evt_mouse_capture_lost)
      search.evt_text(search.get_id){|_|@graph_search=search.get_value;redraw.call}
      panel.set_min_size([-1,300]);s.add(panel,1,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,26);redraw.call
    end
    def boards(p,s)
      bs=rows('boards');@board=bs.first&.fetch('id',nil) unless bs.any?{|b|b['id']==@board}
      @board_pan||=[40,40];@board_zoom||=1.0
      new_board=-> {f=form('Novo quadro',[['title','Título','','']]);if f;@board=uid;@board_selected=nil;@board_pan=[40,40];@board_zoom=1.0;mutate('board',f.merge('id'=>@board));end}
      toolbar(p,s,[['＋ Novo quadro',@write,new_board]])
      board=bs.find{|b|b['id']==@board}
      layout=Wx::BoxSizer.new(tool_width('boards')<600 ? Wx::VERTICAL : Wx::HORIZONTAL)
      side=Wx::Panel.new(p);side.set_background_colour(@bg)
      ls=Wx::BoxSizer.new(tool_width('boards')<600 ? Wx::HORIZONTAL : Wx::VERTICAL)
      bs.each do |b|
        active=b['id']==@board
        choice=Wx::Panel.new(side);choice.set_background_colour(active ? @surface : @bg);choice.set_cursor(Wx::Cursor.new(Wx::CURSOR_HAND));cv=Wx::BoxSizer.new(Wx::VERTICAL);choice.set_sizer(cv)
        title=colored_label(choice,b['title'].to_s);title.wrap(166);cv.add(title,0,Wx::EXPAND|Wx::ALL,11);choice.set_min_size([175,-1])
        select=-> {@board=b['id'];@board_selected=nil;@board_pan=[40,40];@board_zoom=1.0;@tool_refreshers['boards'].call}
        [choice,title].each{|w|w.evt_left_up{|_|call_after{select.call}}}
        ls.add(choice,0,Wx::EXPAND|Wx::BOTTOM,4)
      end
      side.set_sizer(ls);side.set_min_size(tool_width('boards')<600 ? [-1,44] : [190,-1]);layout.add(side,0,Wx::EXPAND|Wx::RIGHT,12)
      unless board
        layout.add(colored_label(p,'Crie um quadro. Monte o design de cidades, mapas e moodboards num canvas livre.'),1,Wx::EXPAND|Wx::ALL,12)
        s.add(layout,1,Wx::EXPAND|Wx::ALL,26);return
      end
      items=rows('boardItems').select{|i|i['boardId']==@board}.sort_by{|i|i['z'].to_i}
      @board_selected=nil unless items.any?{|i|i['id']==@board_selected}
      canvas=Wx::Panel.new(p,Wx::ID_ANY,style:Wx::BORDER_NONE)
      canvas_bg=(@brand=='Orbis' ? orbis_tone('#20282f') : Wx::Colour.new('#080808'))
      canvas.set_background_colour(canvas_bg);canvas.set_can_focus(true)
      canvas_height=@layout_model.leaves.size>1 ? [(get_client_size.height*0.57).round,300].max : [(get_client_size.height*0.66).round,680].min.clamp(300,680)
      canvas.set_min_size([-1,canvas_height]);@debug_board_canvas=canvas if @debug_file
      pointer=[40,40]
      selected=-> {items.find{|i|i['id']==@board_selected}}
      next_z=-> {(items.map{|i|i['z'].to_i}.max||0)+1}
      zoom_text=colored_label(p,"#{(@board_zoom*100).round}%")
      zoom=-> (mult) {@board_zoom=(@board_zoom*mult).clamp(0.15,4);zoom_text.set_label("#{@board_zoom.then{|z|(z*100).round}}%");canvas.refresh}
      text_dialog=-> (i=nil) {
        f=form(i ? 'Editar anotação' : 'Adicionar texto',[['text','Texto',i ? i['text'] : '',:multi]])
        if f&&!f['text'].to_s.empty?
          mutate('boardItem',(i||{'id'=>uid,'boardId'=>@board,'kind'=>'text','x'=>pointer[0].round,'y'=>pointer[1].round,'w'=>220,'h'=>130,'z'=>next_z.call}).merge(f))
        end
      }
      edit_board=-> {
        f=form('Editar quadro',[['title','Título',board['title'],'']]);mutate('board',board.merge(f)) if f
      }
      acervo=-> {
        fs=rows('files').select{|f|f['mime'].to_s.start_with?('image/')}
        if fs.empty?;set_status_text('Nenhuma imagem no acervo.');next;end
        names=fs.map{|f|f['filename'].to_s};f=form('Escolher imagem',[['file','Arquivo',names.first,names]])
        if f
          file=fs[names.index(f['file'])||0];mutate('boardItem',{'id'=>uid,'boardId'=>@board,'kind'=>'image','fileId'=>file['id'],'x'=>pointer[0].round,'y'=>pointer[1].round,'w'=>240,'h'=>180,'z'=>next_z.call})
        end
      }
      delete_selected=-> {i=selected.call;if i&&confirm('Remover o item do quadro? O original permanece em Arquivos.');@board_selected=nil;mutate('boardItem',{'id'=>i['id']},'delete');end}
      front=button(p,'Trazer à frente',{},enabled:@write&&!!selected.call){i=selected.call;mutate('boardItem',i.merge('z'=>next_z.call)) if i}
      edit=button(p,'Editar texto',{},enabled:@write&&selected.call&.fetch('kind','')=='text'){i=selected.call;text_dialog.call(i) if i&&i['kind']=='text'}
      remove=button(p,'Remover item',{},enabled:@write&&!!selected.call,&delete_selected)
      update_selection=-> {i=selected.call;front.enable(@write&&!!i);remove.enable(@write&&!!i);edit.enable(@write&&i&.fetch('kind','')=='text');canvas.refresh}
      bar=wrap_sizer
      [['✎ '+board['title'],@write,edit_board],['＋ Imagens',@write,-> {board_upload(pick_files,position:pointer)}],['＋ Texto',@write,-> {text_dialog.call}],['Do acervo',@write,acervo],['−',true,-> {zoom.call(0.8)}]].each{|label,en,cb|bar.add(button(p,label,{primary:label=='＋ Imagens'},enabled:en,&cb),0,Wx::RIGHT|Wx::BOTTOM,6)}
      bar.add(zoom_text,0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,6)
      [['＋',true,-> {zoom.call(1.25)}],['Reset',true,-> {@board_zoom=1.0;@board_pan=[40,40];zoom_text.set_label('100%');canvas.refresh}]].each{|label,en,cb|bar.add(button(p,label,{},enabled:en,&cb),0,Wx::RIGHT|Wx::BOTTOM,6)}
      [front,edit,remove].each{|b|bar.add(b,0,Wx::RIGHT|Wx::BOTTOM,6)}
      s.add(bar,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,26)
      s.add_spacer(@brand=='Orbis' ? 20 : 16) if @layout_model.leaves.size==1 && tool_width('boards')>=850
      side.evt_right_down{|_|show_context(side,{'Mover quadro à lixeira'=>-> {if @write&&confirm('Mover o quadro à lixeira? Os arquivos originais permanecem no gerenciador.');mutate('board',{'id'=>@board},'delete');@board=nil;end}}) if @write}
      transform=->(i){[@board_pan[0]+i['x'].to_f*@board_zoom,@board_pan[1]+i['y'].to_f*@board_zoom,[i['w'].to_f*@board_zoom,12].max,[i['h'].to_f*@board_zoom,12].max].map(&:round)}
      hit=->(e){items.reverse.find{|i|x,y,w,h=transform.call(i);e.x.between?(x,x+w)&&e.y.between?(y,y+h)}}
      drag=nil;original=nil;delta=[];resize=false;pan=false;last=nil
      canvas.evt_paint do
        canvas.paint do |dc|
          dc.set_background(Wx::Brush.new(canvas_bg));dc.clear;dc.set_text_foreground(@fg);dc.set_font(get_font)
          step=22;dc.set_pen(Wx::Pen.new((@brand=='Orbis' ? orbis_tone('#3d4d56') : Wx::Colour.new('#303030')),1));w=canvas.get_client_size.width;h=canvas.get_client_size.height
          dc.set_brush(Wx::Brush.new((@brand=='Orbis' ? orbis_tone('#3d4d56') : Wx::Colour.new('#303030'))));dc.set_pen(Wx::TRANSPARENT_PEN)
          11.step(w,step){|x|11.step(h,step){|y|dc.draw_circle(x,y,1)}}
          dc.set_brush(Wx::TRANSPARENT_BRUSH);dc.set_pen(Wx::Pen.new(@line));dc.draw_rectangle(0,0,w-1,h-1)
          items.each do |i|
            x,y,ww,hh=transform.call(i);next if x+ww<0||y+hh<0||x>w||y>h
            dc.set_brush(Wx::Brush.new(@surface));dc.set_pen(Wx::Pen.new(@line));dc.draw_rectangle(x,y,ww,hh)
            f=item('files',i['fileId']);sp=@space;im=i['kind']=='image' ? @images.lookup(sp,f){schedule_image_refresh('boards',sp)} : nil
            if im;scale=[ww.to_f/im.get_width,hh.to_f/im.get_height,1600.0/im.get_width,1600.0/im.get_height].min;iw=[(im.get_width*scale).round,1].max;ih=[(im.get_height*scale).round,1].max;dc.draw_bitmap(Wx::Bitmap.new(im.scale(iw,ih)),x+(ww-iw)/2,y+(hh-ih)/2,true)
            else
              value=i['kind']=='text' ? i['text'].to_s : (f&.fetch('filename','Imagem')||'Imagem')
              pad=[(14*@board_zoom).round,4].max;dc.set_clipping_region(x+4,y+4,[ww-8,1].max,[hh-8,1].max)
              dc.set_font(Wx::Font.new([(9*@board_zoom).round,3].max,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face))
              line_height=[(19*@board_zoom).round,5].max;lines=[]
              value.split("\n",-1).each do |line|
                current='';line.split(/(\s+)/).each do |word|
                  if !current.empty?&&dc.get_text_extent(current+word)[0]>ww-pad*2;lines<<current;current='';end
                  current+=word
                  while current.size>1&&dc.get_text_extent(current)[0]>[ww-pad*2,8].max
                    n=1;n+=1 while n<current.size&&dc.get_text_extent(current[0,n+1])[0]<=[ww-pad*2,8].max
                    lines<<current.slice!(0,n)
                  end
                end
                lines<<current
              end
              lines.each_with_index{|line,j|break if pad+j*line_height>hh;dc.draw_text(line,x+pad,y+pad+j*line_height)};dc.destroy_clipping_region;dc.set_font(get_font)
            end
            if i['id']==@board_selected;dc.set_brush(Wx::TRANSPARENT_BRUSH);dc.set_pen(Wx::Pen.new(@accent,2));dc.draw_rectangle(x,y,ww,hh);end
            if @write;dc.set_pen(Wx::Pen.new(@fg,1));[5,9,13].each{|n|dc.draw_line(x+ww-n,y+hh-2,x+ww-2,y+hh-n)};end
          end
          dc.draw_text("Arraste o fundo para navegar · roda = zoom · Ctrl+V = colar imagem",12,[h-24,0].max)
          dc.draw_text("Adicione imagens ou texto.",20,20) if items.empty?
          if @debug_file;@debug_board_items=items.to_h{|i|[i["id"],transform.call(i)]};call_after{write_debug if native_window_alive?(canvas)};end
        end
      end
      canvas.evt_left_down do |e|
        canvas.set_focus;drag=hit.call(e);last=[e.x,e.y];pan=!drag
        if drag
          original=drag.slice('x','y','w','h');@board_selected=drag['id'];x,y,w,h=transform.call(drag);delta=[(e.x-x)/@board_zoom,(e.y-y)/@board_zoom];resize=e.x>=x+w-13&&e.y>=y+h-13
        else;@board_selected=nil;end
        @canvas_drag=true;canvas.capture_mouse unless canvas.has_capture?;update_selection.call
      end
      canvas.evt_motion do |e|
        pointer.replace([(e.x-@board_pan[0])/@board_zoom,(e.y-@board_pan[1])/@board_zoom])
        next unless @canvas_drag&&e.left_is_down
        if pan
          @board_pan[0]+=e.x-last[0];@board_pan[1]+=e.y-last[1];last=[e.x,e.y]
        elsif drag&&@write
          if resize;drag['w']=[(e.x-@board_pan[0])/@board_zoom-drag['x'].to_f,70].max.round;drag['h']=[(e.y-@board_pan[1])/@board_zoom-drag['y'].to_f,50].max.round
          else;drag['x']=((e.x-@board_pan[0])/@board_zoom-delta[0]).round;drag['y']=((e.y-@board_pan[1])/@board_zoom-delta[1]).round;end
        end
        canvas.refresh
      end
      canvas.evt_left_up{|_|v=drag;changed=v&&original&&v.slice('x','y','w','h')!=original;drag=nil;original=nil;pan=false;@canvas_drag=false;canvas.release_mouse if canvas.has_capture?;mutate('boardItem',v.dup) if changed&&@write}
      canvas.evt_mouse_capture_lost{|_|drag&.merge!(original) if original;drag=nil;original=nil;pan=false;@canvas_drag=false;canvas.refresh} if canvas.respond_to?(:evt_mouse_capture_lost)
      canvas.evt_mousewheel{|e|old=@board_zoom;@board_zoom=(@board_zoom*(e.get_wheel_rotation>0 ? 1.12 : 0.89)).clamp(0.15,4);zoom_text.set_label("#{(@board_zoom*100).round}%");@board_pan[0]=(e.x-(e.x-@board_pan[0])*@board_zoom/old).round;@board_pan[1]=(e.y-(e.y-@board_pan[1])*@board_zoom/old).round;canvas.refresh}
      canvas.evt_left_dclick{|e|i=hit.call(e);if i&&i['kind']=='text'&&@write;f=form('Editar referência',[['text','Texto',i['text'],:multi]]);mutate('boardItem',i.merge(f)) if f;elsif i&&i['fileId'];f=item('files',i['fileId']);save_file(f) if f;end}
      canvas.evt_right_down{|e|next unless @write;i=hit.call(e);if i;show_context(canvas,{'Trazer à frente'=>-> {mutate('boardItem',i.merge('z'=>(items.map{|x|x['z'].to_i}.max||0)+1))},'Enviar para trás'=>-> {mutate('boardItem',i.merge('z'=>(items.map{|x|x['z'].to_i}.min||0)-1))},'Remover'=>-> {mutate('boardItem',{'id'=>i['id']},'delete') if confirm('Remover esta referência?')}});else;show_context(canvas,{'Colar imagem'=>-> {paste_board(position:pointer)}});end}
      canvas.evt_key_down{|e|if e.control_down&&e.get_key_code==86&&@write;paste_board(position:pointer);elsif e.get_key_code==Wx::K_DELETE&&@write&&@board_selected;mutate('boardItem',{'id'=>@board_selected},'delete') if confirm('Remover esta referência?');else;e.skip;end}
      canvas.set_drop_target(WorkspaceFrame::FileDrop.new(->(paths){board_upload(paths,position:pointer)})) if @board&&@write
            # Match the designed canvas height while allowing an actual scroll
      # bar to expose the bottom in compact native windows.
      sc=Wx::ScrolledWindow.new(p,Wx::ID_ANY,style:Wx::VSCROLL|Wx::BORDER_NONE);sc.set_background_colour(@bg);sc.set_scroll_rate(0,14)
      host=Wx::Panel.new(sc);host.set_background_colour(@bg);side.reparent(host);canvas.reparent(host)
      layout.add(canvas,1,Wx::EXPAND);host.set_sizer(layout)
      host.set_min_size([-1,layout.get_min_size.height]);wrap=Wx::BoxSizer.new(Wx::VERTICAL);wrap.add(host,0,Wx::EXPAND);sc.set_sizer(wrap);sc.fit_inside
      margin=@layout_model.leaves.size>1 ? 16 : (@brand=='Orbis' ? 30 : 26)
      s.add(sc,1,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,margin)
    end
    def paste_board(position:[40,40])
      return unless @board&&@write
      path=File.join(Dir.tmpdir,"workspace-clipboard-#{uid}.png")
      ok=false
      Wx::Clipboard.open do |cb|
        b=Wx::BitmapDataObject.new
        if cb.get_data(b);ok=b.get_bitmap.convert_to_image.save_file(path,Wx::BITMAP_TYPE_PNG);end
      end
      unless ok;set_status_text('Nenhuma imagem na área de transferência.');return;end
      sp=@space;bid=@board;origin=position.dup
      z=(rows('boardItems').select{|i|i['boardId']==bid}.map{|i|i['z'].to_i}.max||0)+1
      image=Wx::Image.new(path);iw,ih=image.is_ok ? [image.get_width,image.get_height] : [250,250]
      w=iw.clamp(90,340);h=(w*ih.to_f/[iw,1].max).round.clamp(60,600)
      async('Importando imagem…',-> {
        begin
          f=@api.upload(sp,path);@api.request('mutate',space:sp,body:{'entity'=>'boardItem','op'=>'upsert','item'=>{'id'=>uid,'boardId'=>bid,'fileId'=>f['id'],'kind'=>'image','x'=>origin[0].round,'y'=>origin[1].round,'w'=>w,'h'=>h,'z'=>z}})
        ensure;File.delete(path) if File.file?(path);end
      }){refresh_state(true)}
    end
  end
end
WorkspaceNative::WorkspaceFrame.prepend(WorkspaceNative::CanvasWorkspace)
