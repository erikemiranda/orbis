# frozen_string_literal: true
module WorkspaceNative
  module CanvasWorkspace
    def graph(p,s)
      toolbar(p,s,[['Voltar às notas',true,-> {navigate('notes')}],['−',true,-> {@graph_zoom=(@graph_zoom||1)*0.8;@tool_refreshers['graph'].call}],['100%',true,-> {@graph_zoom=1;@graph_pan=[0,0];@tool_refreshers['graph'].call}],['+',true,-> {@graph_zoom=(@graph_zoom||1)*1.25;@tool_refreshers['graph'].call}]])
      search=text(p,'',@graph_search.to_s);search.set_hint('Filtrar notas…');s.add(search,0,Wx::EXPAND|Wx::ALL,12)
      panel=Wx::Panel.new(p,Wx::ID_ANY,style:Wx::BORDER_SIMPLE);panel.set_background_colour(@bg)
      @graph_zoom=(@graph_zoom||1).clamp(0.25,4);@graph_pan||=[0,0];@graph_positions||={}
      ns=rows('notes');selected=ns;positions={};drag=nil;down=nil
      redraw=-> {
        selected=ns.select{|n|n['title'].to_s.downcase.include?(@graph_search.to_s.downcase)}
        rad=[[selected.size*28,85].max,1300].min
        selected.each_with_index do |n,i|
          a=i.to_f/[selected.size,1].max*Math::PI*2-Math::PI/2
          @graph_positions[n['id']]||=[Math.cos(a)*rad,Math.sin(a)*rad]
        end
        panel.refresh
      }
      screen=->(xy){[panel.get_client_size.width/2+@graph_pan[0]+xy[0]*@graph_zoom,panel.get_client_size.height/2+@graph_pan[1]+xy[1]*@graph_zoom].map(&:round)}
      panel.evt_paint do
        panel.paint do |dc|
          dc.set_background(Wx::Brush.new(@bg));dc.clear;dc.set_font(get_font);dc.set_text_foreground(@fg)
          dc.set_pen(Wx::Pen.new(@line,1));positions=selected.to_h{|n|[n['id'],screen.call(@graph_positions[n['id']])]}
          seen={}
          selected.each do |n|
            extra=n['body'].to_s.scan(/\[\[([^\]]+)\]\]/).flatten.filter_map{|t|ns.find{|r|r['title'].to_s.casecmp?(t.strip)||r['id']==t}&.fetch('id',nil)}
            (Array(n['links'])+extra).each{|id|a=positions[n['id']];b=positions[id];key=[n['id'],id].sort;next if !b||seen[key];seen[key]=true;dc.draw_line(*a,*b)}
          end
          dc.set_brush(Wx::Brush.new(@accent));dc.set_pen(Wx::TRANSPARENT_PEN)
          selected.each{|n|x,y=positions[n['id']];dc.draw_circle(x,y,7);tw,_=dc.get_text_extent(n['title'].to_s);dc.draw_text(n['title'].to_s,x-tw/2,y+11)}
          dc.draw_text("#{selected.size} nós · #{(@graph_zoom*100).round}%",8,8)
        end
      end
      hit=->(e){positions.find{|_,xy|(xy[0]-e.x)**2+(xy[1]-e.y)**2<150}&.first}
      panel.evt_left_down{|e|drag=hit.call(e)||:pan;down=[e.x,e.y];@canvas_drag=true;panel.capture_mouse unless panel.has_capture?}
      panel.evt_motion{|e|if drag&&e.left_is_down;dx=e.x-down[0];dy=e.y-down[1];down=[e.x,e.y];if drag==:pan;@graph_pan[0]+=dx;@graph_pan[1]+=dy;else;xy=@graph_positions[drag];xy[0]+=dx/@graph_zoom;xy[1]+=dy/@graph_zoom;end;panel.refresh;end}
      panel.evt_left_up{|_|drag=nil;@canvas_drag=false;panel.release_mouse if panel.has_capture?}
      panel.evt_left_dclick{|e|id=hit.call(e);if id&&allowed_to_change?;@selected_note=id;navigate('notes');end}
      panel.evt_right_down{|e|id=hit.call(e);n=item('notes',id);show_context(panel,{'Abrir nota'=>-> {@selected_note=id;navigate('notes')},'Vincular nota'=>-> {link_note(n)}}) if n}
      panel.evt_mousewheel{|e|@graph_zoom=(@graph_zoom*(e.get_wheel_rotation>0 ? 1.12 : 0.89)).clamp(0.25,4);panel.refresh}
      panel.evt_mouse_capture_lost{|_|drag=nil;@canvas_drag=false} if panel.respond_to?(:evt_mouse_capture_lost)
      search.evt_text(search.get_id){|_|@graph_search=search.get_value;redraw.call}
      s.add(panel,1,Wx::EXPAND|Wx::ALL,10);redraw.call
    end
    def boards(p,s)
      bs=rows('boards');@board=bs.first&.fetch('id',nil) unless bs.any?{|b|b['id']==@board}
      @board_pan||=[40,40];@board_zoom||=1.0
      selector=Wx::Choice.new(p,Wx::ID_ANY,choices:bs.map{|b|b['title']});selector.set_selection(bs.index{|b|b['id']==@board}||0) unless bs.empty?
      selector.evt_choice(selector.get_id){|_|@board=bs[selector.get_selection]['id'];@board_pan=[40,40];@board_zoom=1.0;@tool_refreshers['boards'].call}
      s.add(selector,0,Wx::EXPAND|Wx::ALL,10)
      toolbar(p,s,[['+ Quadro',@write,-> {f=form('Novo quadro',[['title','Nome','','']]);mutate('board',f.merge('id'=>uid)) if f}],['+ Texto',@write&&!!@board,-> {f=form('Referência de texto',[['text','Texto','',:multi]]);mutate('boardItem',f.merge('id'=>uid,'boardId'=>@board,'kind'=>'text','x'=>20,'y'=>20,'w'=>200,'h'=>120,'z'=>0)) if f}],['+ Imagens',@write&&!!@board,-> {board_upload(pick_files)}],['Colar imagem',@write&&!!@board,-> {paste_board}],['Ajustar',true,-> {@board_zoom=1.0;@board_pan=[40,40];@tool_refreshers['boards'].call}]])
      canvas=Wx::Panel.new(p,Wx::ID_ANY,style:Wx::BORDER_SIMPLE);canvas.set_background_colour(@bg);items=rows('boardItems').select{|i|i['boardId']==@board}.sort_by{|i|i['z'].to_i}
      transform=->(i){[@board_pan[0]+i['x'].to_f*@board_zoom,@board_pan[1]+i['y'].to_f*@board_zoom,[i['w'].to_f*@board_zoom,12].max,[i['h'].to_f*@board_zoom,12].max].map(&:round)}
      hit=->(e){items.reverse.find{|i|x,y,w,h=transform.call(i);e.x.between?(x,x+w)&&e.y.between?(y,y+h)}}
      drag=nil;delta=[];resize=false;pan=false;last=nil
      canvas.evt_paint do
        canvas.paint do |dc|
          dc.set_background(Wx::Brush.new(@bg));dc.clear;dc.set_text_foreground(@fg);dc.set_font(get_font)
          # Sparse native grid: uncluttered infinite canvas.
          step=[(28*@board_zoom).round,12].max;dc.set_pen(Wx::Pen.new(@line,1));w=canvas.get_client_size.width;h=canvas.get_client_size.height
          (@board_pan[0]%step).step(w,step){|x|(@board_pan[1]%step).step(h,step){|y|dc.draw_point(x,y)}}
          items.each do |i|
            x,y,ww,hh=transform.call(i);next if x+ww<0||y+hh<0||x>w||y>h
            dc.set_brush(Wx::Brush.new(@surface));dc.set_pen(Wx::Pen.new(@line));dc.draw_rectangle(x,y,ww,hh)
            f=item('files',i['fileId']);im=i['kind']=='image' ? @images.lookup(@space,f){canvas.refresh unless canvas.being_deleted?} : nil
            if im;dc.draw_bitmap(Wx::Bitmap.new(im.scale(ww.clamp(1,1600),hh.clamp(1,1600))),x,y,true)
            else
              value=i['kind']=='text' ? i['text'].to_s : (f&.fetch('filename','Imagem')||'Imagem')
              dc.set_clipping_region(x+4,y+4,[ww-8,1].max,[hh-8,1].max);value.lines.each_with_index{|line,j|dc.draw_text(line.chomp,x+7,y+7+j*16)};dc.destroy_clipping_region
            end
            if i['id']==@board_selected;dc.set_brush(Wx::TRANSPARENT_BRUSH);dc.set_pen(Wx::Pen.new(@accent,2));dc.draw_rectangle(x,y,ww,hh);dc.set_brush(Wx::Brush.new(@accent));dc.draw_rectangle(x+ww-8,y+hh-8,8,8);end
          end
          dc.draw_text("#{(@board_zoom*100).round}% · Arraste o fundo para navegar",8,8)
        end
      end
      canvas.evt_left_down do |e|
        canvas.set_focus;drag=hit.call(e);last=[e.x,e.y];pan=!drag
        if drag
          @board_selected=drag['id'];x,y,w,h=transform.call(drag);delta=[(e.x-x)/@board_zoom,(e.y-y)/@board_zoom];resize=e.x>=x+w-13&&e.y>=y+h-13
        else;@board_selected=nil;end
        @canvas_drag=true;canvas.capture_mouse unless canvas.has_capture?;canvas.refresh
      end
      canvas.evt_motion do |e|
        next unless @canvas_drag&&e.left_is_down
        if pan
          @board_pan[0]+=e.x-last[0];@board_pan[1]+=e.y-last[1];last=[e.x,e.y]
        elsif drag&&@write
          if resize;drag['w']=[(e.x-@board_pan[0])/@board_zoom-drag['x'].to_f,40].max.round;drag['h']=[(e.y-@board_pan[1])/@board_zoom-drag['y'].to_f,40].max.round
          else;drag['x']=((e.x-@board_pan[0])/@board_zoom-delta[0]).round;drag['y']=((e.y-@board_pan[1])/@board_zoom-delta[1]).round;end
        end
        canvas.refresh
      end
      canvas.evt_left_up{|_|v=drag;drag=nil;pan=false;@canvas_drag=false;canvas.release_mouse if canvas.has_capture?;mutate('boardItem',v) if v&&@write}
      canvas.evt_mouse_capture_lost{|_|drag=nil;pan=false;@canvas_drag=false} if canvas.respond_to?(:evt_mouse_capture_lost)
      canvas.evt_mousewheel{|e|old=@board_zoom;@board_zoom=(@board_zoom*(e.get_wheel_rotation>0 ? 1.12 : 0.89)).clamp(0.25,4);@board_pan[0]=(e.x-(e.x-@board_pan[0])*@board_zoom/old).round;@board_pan[1]=(e.y-(e.y-@board_pan[1])*@board_zoom/old).round;canvas.refresh}
      canvas.evt_left_dclick{|e|i=hit.call(e);if i&&i['kind']=='text'&&@write;f=form('Editar referência',[['text','Texto',i['text'],:multi]]);mutate('boardItem',i.merge(f)) if f;elsif i&&i['fileId'];f=item('files',i['fileId']);save_file(f) if f;end}
      canvas.evt_right_down{|e|i=hit.call(e);next unless i&&@write;show_context(canvas,{'Trazer à frente'=>-> {mutate('boardItem',i.merge('z'=>(items.map{|x|x['z'].to_i}.max||0)+1))},'Enviar para trás'=>-> {mutate('boardItem',i.merge('z'=>(items.map{|x|x['z'].to_i}.min||0)-1))},'Remover'=>-> {mutate('boardItem',{'id'=>i['id']},'delete') if confirm('Remover esta referência?')}})}
      canvas.evt_key_down{|e|if e.control_down&&e.get_key_code==86&&@write;paste_board;elsif e.get_key_code==Wx::K_DELETE&&@write&&@board_selected;mutate('boardItem',{'id'=>@board_selected},'delete') if confirm('Remover esta referência?');else;e.skip;end}
      canvas.set_drop_target(WorkspaceFrame::FileDrop.new(->(paths){board_upload(paths)})) if @board&&@write
      s.add(canvas,1,Wx::EXPAND|Wx::ALL,10)
    end
    def paste_board
      return unless @board&&@write
      path=File.join(Dir.tmpdir,"workspace-clipboard-#{uid}.png")
      ok=false
      Wx::Clipboard.open do |cb|
        b=Wx::BitmapDataObject.new
        if cb.get_data(b);ok=b.get_bitmap.convert_to_image.save_file(path,Wx::BITMAP_TYPE_PNG);end
      end
      unless ok;set_status_text('Nenhuma imagem na área de transferência.');return;end
      sp=@space;bid=@board
      async('Importando imagem…',-> {
        begin
          f=@api.upload(sp,path);@api.request('mutate',space:sp,body:{'entity'=>'boardItem','op'=>'upsert','item'=>{'id'=>uid,'boardId'=>bid,'fileId'=>f['id'],'kind'=>'image','x'=>20,'y'=>20,'w'=>240,'h'=>180,'z'=>Time.now.to_i}})
        ensure;File.delete(path) if File.file?(path);end
      }){refresh_state(true)}
    end
  end
end
WorkspaceNative::WorkspaceFrame.prepend(WorkspaceNative::CanvasWorkspace)
