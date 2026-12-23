# frozen_string_literal: true
require_relative 'native_i18n'
require_relative 'canvas_renderer'
require_relative 'scaled_bitmap_cache'
module WorkspaceNative
  module BoardGeometry
    CORNERS={'nw'=>[-1,-1],'ne'=>[1,-1],'sw'=>[-1,1],'se'=>[1,1]}.freeze
    POSITION_LIMIT=1_000_000
    SIZE_LIMIT=100_000
    def self.handles(rect)
      x,y,w,h=rect
      {'nw'=>[x,y],'ne'=>[x+w,y],'sw'=>[x,y+h],'se'=>[x+w,y+h]}
    end
    # Keep the opposite corner fixed in world coordinates. Proportional
    # resizing is based on the stored rectangle, avoiding an initial jump
    # even for existing letterboxed images.
    def self.resize(original,corner,dx,dy,proportional:)
      sx,sy=CORNERS.fetch(corner);x,y,w,h=original.values_at('x','y','w','h').map(&:to_f)
      w=w.clamp(1,SIZE_LIMIT);h=h.clamp(1,SIZE_LIMIT)
      fixed_x=sx<0 ? x+w : x;fixed_y=sy<0 ? y+h : y
      min_w=[70.0,w].min;min_h=[50.0,h].min
      min_w=[min_w,fixed_x-POSITION_LIMIT].max if sx<0
      min_h=[min_h,fixed_y-POSITION_LIMIT].max if sy<0
      max_w=sx<0 ? [SIZE_LIMIT,fixed_x+POSITION_LIMIT].min : SIZE_LIMIT
      max_h=sy<0 ? [SIZE_LIMIT,fixed_y+POSITION_LIMIT].min : SIZE_LIMIT
      desired_w=w+sx*dx;desired_h=h+sy*dy
      if proportional
        scale=(desired_w*w+desired_h*h)/(w*w+h*h)
        low=[min_w/w,min_h/h].max;high=[max_w/w,max_h/h].min
        scale=scale.clamp([low,high].min,high);nw=w*scale;nh=h*scale
      else
        nw=desired_w.clamp(min_w,max_w);nh=desired_h.clamp(min_h,max_h)
      end
      nw=nw.round.clamp(1,SIZE_LIMIT);nh=nh.round.clamp(1,SIZE_LIMIT)
      {'x'=>(sx<0 ? fixed_x-nw : fixed_x).round.clamp(-POSITION_LIMIT,POSITION_LIMIT),'y'=>(sy<0 ? fixed_y-nh : fixed_y).round.clamp(-POSITION_LIMIT,POSITION_LIMIT),'w'=>nw,'h'=>nh}
    end
    def self.move(original,dx,dy)
      {'x'=>(original['x'].to_f+dx).round.clamp(-POSITION_LIMIT,POSITION_LIMIT),'y'=>(original['y'].to_f+dy).round.clamp(-POSITION_LIMIT,POSITION_LIMIT)}
    end
  end

  module CanvasWorkspace
    def graph(p,s)
      toolbar(p,s,[[WorkspaceNative::I18n.mark('Voltar às notas',"Voltar às notas"),true,-> {navigate('notes')}]])
      @graph_zoom=(@graph_zoom||1.0).clamp(0.15,4);@graph_pan||=[30,30]
      panel=Wx::Panel.new(p,Wx::ID_ANY,style:Wx::BORDER_NONE);panel.set_background_style(Wx::BG_STYLE_PAINT)
      graph_bg=(@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? orbis_tone('#20282f') : Wx::Colour.new('#080808'))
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
      bar=wrap_sizer;search=text(p,'',@graph_search.to_s);search.set_hint(WorkspaceNative::I18n.mark('Filtrar notas…',"Filtrar notas…"))
      @debug_graph_search=search if @debug_file;search.set_min_size([[tool_width('graph')-260,120].max.clamp(120,370),36]);bar.add(search,0,Wx::RIGHT|Wx::BOTTOM,6)
      [['−',-> {zoom.call(0.8)}],['＋',-> {zoom.call(1.25)}],[WorkspaceNative::I18n.mark('Centralizar',"Centralizar"),-> {@graph_zoom=1.0;@graph_pan=[30,30];panel.refresh}]].each{|label,cb|bar.add(button(p,label,{},&cb),0,Wx::RIGHT|Wx::BOTTOM,6)}
      s.add(bar,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,26)
      screen=->(xy){xy.each_with_index.map{|v,i|(@graph_pan[i]+v*@graph_zoom).round}}
      panel.evt_paint do
        CanvasRenderer.paint(panel) do |dc|
          w=panel.get_client_size.width;h=panel.get_client_size.height
          dc.set_background(Wx::Brush.new(graph_bg));dc.clear
          dc.set_pen(Wx::Pen.new((@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? orbis_tone('#3d4d56') : Wx::Colour.new('#303030')),1))
          dc.set_brush(Wx::Brush.new((@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? orbis_tone('#3d4d56') : Wx::Colour.new('#303030'))));dc.set_pen(Wx::TRANSPARENT_PEN)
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
            x,y=positions[n['id']];label=n['title'].to_s;label=WorkspaceNative::I18n.mark('Sem título',"Sem título") if label.empty?
            tw,th=dc.get_text_extent(label);limit=(180*@graph_zoom).round
            until tw<=limit-([(@graph_zoom*24).round,2].max)||label.length<3
              label=label.delete_suffix('…')[0...-1]+'…';tw,th=dc.get_text_extent(label)
            end
            ww=[[tw+(24*@graph_zoom).round,12].max,limit].min;hh=[th+(14*@graph_zoom).round,8].max
            rect=[x-ww/2,y-hh/2,ww,hh];bounds[n['id']]=rect
            dc.set_brush(Wx::Brush.new(hover==n['id'] ? @fg : @surface));dc.set_pen(Wx::Pen.new(Wx::Colour.new(WorkspaceNative::I18n.mark('#bbbbbb',"#bbbbbb")),1))
            dc.draw_rounded_rectangle(*rect,[hh/2,20].min);dc.set_text_foreground(hover==n['id'] ? @bg : @fg);dc.draw_text(label,x-tw/2,y-th/2)
          end
          dc.set_font(Wx::Font.new(8,Wx::FONTFAMILY_MODERN,Wx::FONTSTYLE_NORMAL,Wx::FONTWEIGHT_NORMAL,false,@font_face));dc.set_text_foreground(Wx::Colour.new(WorkspaceNative::I18n.mark('#aaaaaa',"#aaaaaa")))
          dc.draw_text(WorkspaceNative::I18n.mark("#{ns.size} nós · #{(@graph_zoom*100).round}%","{0} nós · {1}%"),18,[h-24,0].max)
          dc.draw_text(WorkspaceNative::I18n.mark('Nenhuma nota.',"Nenhuma nota."),20,20) if selected.empty?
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
      panel.set_min_size([-1,100]);panel.set_background_style(Wx::BG_STYLE_PAINT);panel.evt_size{|e|panel.refresh(true);e.skip};s.add(panel,1,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,26);redraw.call
    end
    def board_sidebar_collapsed?
      @board_sidebar_collapsed_by_space||=begin
        value=JSON.parse(File.read(@pref_file))['board_sidebar_collapsed'] rescue {}
        value.is_a?(Hash) ? value.select{|_,v|v==true||v==false} : {}
      end
      @board_sidebar_collapsed_by_space[@space]==true
    end
    def boards(p,s)
      bs=rows('boards');@board=bs.first&.fetch('id',nil) unless bs.any?{|b|b['id']==@board}
      @board_pan||=[40,40];@board_zoom||=1.0
      new_board=-> {f=form(WorkspaceNative::I18n.mark('Novo quadro',"Novo quadro"),[['title',WorkspaceNative::I18n.mark('Título',"Título"),'','']]);if f;@board=uid;@board_selected=nil;@board_pan=[40,40];@board_zoom=1.0;mutate('board',f.merge('id'=>@board));end}
      toolbar(p,s,[[WorkspaceNative::I18n.mark('＋ Novo quadro',"＋ Novo quadro"),@write,new_board]])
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
      collapsed=board_sidebar_collapsed?
      side.show(!collapsed||!board)
      toggle_label=-> {board_sidebar_collapsed? ? I18n.mark('Mostrar quadros') : I18n.mark('Ocultar quadros')}
      unless board
        if @api.orbis?
          empty=bordered_card(p,orbis_tone('#20282f'));es=Wx::BoxSizer.new(Wx::VERTICAL);empty.set_sizer(es);es.add_spacer(20)
          title=colored_label(empty,I18n.mark('Crie um quadro.'));font=title.get_font;font.set_weight(Wx::FONTWEIGHT_SEMIBOLD);title.set_font(font);es.add(title,0,Wx::ALIGN_CENTER_HORIZONTAL|Wx::ALL,4)
          hint=small_label(empty,I18n.mark('Monte o design de cidades, mapas e moodboards num canvas livre.'));hint.wrap([tool_width('boards')-260,160].max);es.add(hint,0,Wx::ALIGN_CENTER_HORIZONTAL|Wx::ALL,4)
          es.add(button(empty,I18n.mark('＋ Novo quadro'),{primary:true},enabled:@write,&new_board),0,Wx::ALIGN_CENTER_HORIZONTAL|Wx::ALL,8)
          es.add_stretch_spacer;layout.add(empty,1,Wx::EXPAND|Wx::ALL,8)
        else
          layout.add(colored_label(p,I18n.mark('Crie um quadro. Monte o design de cidades, mapas e moodboards num canvas livre.')),1,Wx::EXPAND|Wx::ALL,12)
        end
        s.add(layout,1,Wx::EXPAND|Wx::ALL,26);return
      end
      items=rows('boardItems').select{|i|i['boardId']==@board}.sort_by{|i|i['z'].to_i}.map(&:dup)
      @board_selected=nil unless items.any?{|i|i['id']==@board_selected}
      canvas=Wx::Panel.new(p,Wx::ID_ANY,style:Wx::BORDER_NONE);canvas.set_background_style(Wx::BG_STYLE_PAINT);scaled_bitmaps=ScaledBitmapCache.new
      canvas.evt_window_destroy{|e|scaled_bitmaps.clear if e.get_event_object.equal?(canvas);e.skip}
      canvas_bg=(@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? orbis_tone('#20282f') : Wx::Colour.new('#080808'))
      canvas.set_background_colour(canvas_bg);canvas.set_can_focus(true)
      canvas.set_min_size([-1,100]);canvas.set_background_style(Wx::BG_STYLE_PAINT);canvas.evt_size{|e|canvas.refresh(true);e.skip};@debug_board_canvas=canvas if @debug_file
      pointer=[40,40]
      selected=-> {items.find{|i|i['id']==@board_selected}}
      next_z=-> {(items.map{|i|i['z'].to_i}.max||0)+1}
      zoom_text=colored_label(p,"#{(@board_zoom*100).round}%")
      zoom=->(mult,anchor=nil) do
        next if @canvas_drag
        old=@board_zoom;@board_zoom=(old*mult).clamp(0.15,4)
        size=canvas.get_client_size;anchor||=[size.width/2.0,size.height/2.0]
        @board_pan=anchor.each_with_index.map{|v,i|v-(v-@board_pan[i])*@board_zoom/old}
        zoom_text.set_label("#{(@board_zoom*100).round}%");canvas.refresh
      end
      text_dialog=-> (i=nil) {
        f=form(i ? WorkspaceNative::I18n.mark('Editar anotação',"Editar anotação") : WorkspaceNative::I18n.mark('Adicionar texto',"Adicionar texto"),[['text',WorkspaceNative::I18n.mark('Texto',"Texto"),i ? i['text'] : '',:multi]])
        if f&&!f['text'].to_s.empty?
          mutate('boardItem',(i||{'id'=>uid,'boardId'=>@board,'kind'=>'text','x'=>pointer[0].round,'y'=>pointer[1].round,'w'=>220,'h'=>130,'z'=>next_z.call}).merge(f))
        end
      }
      edit_board=-> {
        f=form(WorkspaceNative::I18n.mark('Editar quadro',"Editar quadro"),[['title',WorkspaceNative::I18n.mark('Título',"Título"),board['title'],'']]);mutate('board',board.merge(f)) if f
      }
      acervo=-> {
        fs=rows('files').select{|f|f['mime'].to_s.start_with?('image/')}
        if fs.empty?;set_status_text(WorkspaceNative::I18n.mark('Nenhuma imagem no acervo.',"Nenhuma imagem no acervo."));next;end
        names=fs.map{|f|f['filename'].to_s};f=form(WorkspaceNative::I18n.mark('Escolher imagem',"Escolher imagem"),[['file',WorkspaceNative::I18n.mark('Arquivo',"Arquivo"),names.first,names]])
        if f
          file=fs[names.index(f['file'])||0];mutate('boardItem',{'id'=>uid,'boardId'=>@board,'kind'=>'image','fileId'=>file['id'],'x'=>pointer[0].round,'y'=>pointer[1].round,'w'=>240,'h'=>180,'z'=>next_z.call})
        end
      }
      delete_selected=-> {i=selected.call;if i&&confirm(WorkspaceNative::I18n.mark('Remover o item do quadro? O original permanece em Arquivos.',"Remover o item do quadro? O original permanece em Arquivos."));@board_selected=nil;mutate('boardItem',{'id'=>i['id']},'delete');end}
      front=button(p,WorkspaceNative::I18n.mark('Trazer à frente',"Trazer à frente"),{},enabled:@write&&!!selected.call){i=selected.call;mutate('boardItem',i.merge('z'=>next_z.call)) if i}
      edit=button(p,WorkspaceNative::I18n.mark('Editar texto',"Editar texto"),{},enabled:@write&&selected.call&.fetch('kind','')=='text'){i=selected.call;text_dialog.call(i) if i&&i['kind']=='text'}
      remove=button(p,WorkspaceNative::I18n.mark('Remover item',"Remover item"),{},enabled:@write&&!!selected.call,&delete_selected)
      update_selection=-> {i=selected.call;front.enable(@write&&!!i);remove.enable(@write&&!!i);edit.enable(@write&&i&.fetch('kind','')=='text');canvas.refresh}
      bar=wrap_sizer
      sidebar_button=button(p,toggle_label.call,{subtle:true}) do
        next if @canvas_drag
        @board_sidebar_collapsed_by_space||={}
        @board_sidebar_collapsed_by_space[@space]=!board_sidebar_collapsed?
        side.show(!board_sidebar_collapsed?)
        sidebar_button.set_label(toggle_label.call);sidebar_button.set_name(toggle_label.call);sidebar_button.set_tool_tip(toggle_label.call)
        p.layout;canvas.refresh;save_layout;write_debug if @debug_file
      end
      bar.add(sidebar_button,0,Wx::RIGHT|Wx::BOTTOM,6)
      [['✎ '+board['title'],@write,edit_board],[WorkspaceNative::I18n.mark('＋ Imagens',"＋ Imagens"),@write,-> {board_upload(pick_files,position:pointer)}],[WorkspaceNative::I18n.mark('＋ Texto',"＋ Texto"),@write,-> {text_dialog.call}],[WorkspaceNative::I18n.mark('Do acervo',"Do acervo"),@write,acervo],['−',true,-> {zoom.call(0.8)}]].each{|label,en,cb|bar.add(button(p,label,{primary:label==WorkspaceNative::I18n.mark('＋ Imagens',"＋ Imagens")},enabled:en,&cb),0,Wx::RIGHT|Wx::BOTTOM,6)}
      bar.add(zoom_text,0,Wx::ALIGN_CENTER_VERTICAL|Wx::RIGHT,6)
      [['＋',true,-> {zoom.call(1.25)}],[WorkspaceNative::I18n.mark('Reset',"Reset"),true,-> {@board_zoom=1.0;@board_pan=[40,40];zoom_text.set_label('100%');canvas.refresh}]].each{|label,en,cb|bar.add(button(p,label,{},enabled:en,&cb),0,Wx::RIGHT|Wx::BOTTOM,6)}
      [front,edit,remove].each{|b|bar.add(b,0,Wx::RIGHT|Wx::BOTTOM,6)}
      s.add(bar,0,Wx::EXPAND|Wx::LEFT|Wx::RIGHT,26)
      s.add_spacer(@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 20 : 16) if @layout_model.leaves.size==1 && tool_width('boards')>=850
      side.evt_right_down{|_|show_context(side,{WorkspaceNative::I18n.mark('Mover quadro à lixeira',"Mover quadro à lixeira")=>-> {if @write&&confirm(WorkspaceNative::I18n.mark('Mover o quadro à lixeira? Os arquivos originais permanecem no gerenciador.',"Mover o quadro à lixeira? Os arquivos originais permanecem no gerenciador."));mutate('board',{'id'=>@board},'delete');@board=nil;end}}) if @write}
      transform=->(i){[@board_pan[0]+i['x'].to_f*@board_zoom,@board_pan[1]+i['y'].to_f*@board_zoom,[i['w'].to_f*@board_zoom,12].max,[i['h'].to_f*@board_zoom,12].max].map(&:round)}
      hit=->(e){items.reverse.find{|i|x,y,w,h=transform.call(i);e.x.between?(x,x+w)&&e.y.between?(y,y+h)}}
      drag=nil;original=nil;resize_corner=nil;pan=false;last=nil;start_world=nil;hover=nil;space_held=false;current_cursor=nil
      can_edit=-> {@write&&!@offline&&!@session_revoked}
      space_down=-> {space_held||(Wx.get_key_state(Wx::K_SPACE) rescue false)}
      handle_at=->(e) do
        next nil unless can_edit.call
        # Selected handle takes precedence over overlapping items.
        target=selected.call
        candidates=[target,*items.reverse].compact.uniq
        found=nil
        candidates.each do |i|
          corners=BoardGeometry.handles(transform.call(i))
          nearest=corners.min_by{|_,(x,y)|(e.x-x)**2+(e.y-y)**2}
          name,(x,y)=nearest
          if (e.x-x).abs<=10&&(e.y-y).abs<=10;found=[i,name];break;end
          # Do not resize a hidden corner under a higher layer's body.
          rx,ry,rw,rh=transform.call(i)
          break if i!=target&&e.x.between?(rx,rx+rw)&&e.y.between?(ry,ry+rh)
        end
        found
      end
      cursor_for=->(e=nil) do
        c=if pan||space_down.call
          Wx::CURSOR_HAND
        elsif resize_corner
          %w[nw se].include?(resize_corner) ? Wx::CURSOR_SIZENWSE : Wx::CURSOR_SIZENESW
        elsif e&&(pair=handle_at.call(e)).is_a?(Array)&&pair[1].is_a?(String)
          %w[nw se].include?(pair[1]) ? Wx::CURSOR_SIZENWSE : Wx::CURSOR_SIZENESW
        elsif can_edit.call&&e&&hit.call(e)
          Wx::CURSOR_SIZING
        else
          Wx::CURSOR_ARROW
        end
        if current_cursor!=c;current_cursor=c;canvas.set_cursor(Wx::Cursor.new(c));end
      end
      canvas.evt_paint do
        CanvasRenderer.paint(canvas) do |dc|
          dc.set_background(Wx::Brush.new(canvas_bg));dc.clear;dc.set_text_foreground(@fg);dc.set_font(get_font)
          step=22;dc.set_pen(Wx::Pen.new((@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? orbis_tone('#3d4d56') : Wx::Colour.new('#303030')),1));w=canvas.get_client_size.width;h=canvas.get_client_size.height
          dc.set_brush(Wx::Brush.new((@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? orbis_tone('#3d4d56') : Wx::Colour.new('#303030'))));dc.set_pen(Wx::TRANSPARENT_PEN)
          11.step(w,step){|x|11.step(h,step){|y|dc.draw_circle(x,y,1)}}
          dc.set_brush(Wx::TRANSPARENT_BRUSH);dc.set_pen(Wx::Pen.new(@line));dc.draw_rectangle(0,0,w-1,h-1)
          items.each do |i|
            x,y,ww,hh=transform.call(i);next if x+ww<0||y+hh<0||x>w||y>h
            dc.set_brush(Wx::Brush.new(@surface));dc.set_pen(Wx::Pen.new(@line));dc.draw_rectangle(x,y,ww,hh)
            f=item('files',i['fileId']);sp=@space;im=i['kind']=='image' ? @images.lookup(sp,f){schedule_image_refresh('boards',sp)} : nil
            if im;scale=[ww.to_f/im.get_width,hh.to_f/im.get_height,1600.0/im.get_width,1600.0/im.get_height].min;iw=[(im.get_width*scale).round,1].max;ih=[(im.get_height*scale).round,1].max;dc.draw_bitmap(scaled_bitmaps.fetch(im,iw,ih),x+(ww-iw)/2,y+(hh-ih)/2,true)
            else
              value=i['kind']=='text' ? i['text'].to_s : (f&.fetch('filename',WorkspaceNative::I18n.mark('Imagem',"Imagem"))||WorkspaceNative::I18n.mark('Imagem',"Imagem"))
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
          end
          if can_edit.call
            # Render handles above all card content; hit areas are stable
            # screen pixels at every zoom and don't deform with the canvas.
            [hover,selected.call].compact.uniq.each do |i|
              color=i['id']==@board_selected ? @accent : @fg
              dc.set_pen(Wx::Pen.new(color,1));dc.set_brush(Wx::Brush.new(@bg))
              BoardGeometry.handles(transform.call(i)).each_value{|hx,hy|dc.draw_rectangle(hx-4,hy-4,9,9)}
            end
          end
          dc.set_font(get_font);dc.set_text_foreground(@fg)
          dc.draw_text(WorkspaceNative::I18n.mark("Espaço + arrastar = navegar · Ctrl +/− ou roda = zoom · Ctrl+V = colar imagem","Espaço + arrastar = navegar · Ctrl +/− ou roda = zoom · Ctrl+V = colar imagem"),12,[h-24,0].max)
          dc.draw_text(WorkspaceNative::I18n.mark("Adicione imagens ou texto.","Adicione imagens ou texto."),20,20) if items.empty?
          if @debug_file
            @debug_board_items=items.to_h{|i|[i['id'],transform.call(i)]}
            @debug_board_handles=can_edit.call&&selected.call ? BoardGeometry.handles(transform.call(selected.call)) : {}
            @debug_board_selected=@board_selected
            call_after{write_debug if native_window_alive?(canvas)}
          end
        end
      end
      finish_drag=->(commit,e=nil) do
        v=drag;changed=v&&original&&v.slice('x','y','w','h')!=original
        authorized=commit&&can_edit.call
        v.merge!(original) if v&&original&&!authorized
        drag=nil;original=nil;resize_corner=nil;pan=false;last=nil;start_world=nil;@canvas_drag=false
        canvas.release_mouse if canvas.has_capture?
        cursor_for.call(e);canvas.refresh
        mutate('boardItem',v.dup) if changed&&authorized
      end
      canvas.evt_left_down do |e|
        canvas.set_focus;last=[e.x,e.y];start_world=[(e.x-@board_pan[0])/@board_zoom,(e.y-@board_pan[1])/@board_zoom]
        forced_pan=space_down.call;pair=forced_pan ? nil : handle_at.call(e)
        drag=forced_pan ? nil : (pair&.first||hit.call(e));resize_corner=pair&.last
        pan=forced_pan||!drag
        if drag
          @board_selected=drag['id'];original=drag.slice('x','y','w','h')
        elsif !forced_pan
          @board_selected=nil
        end
        @canvas_drag=true;canvas.capture_mouse unless canvas.has_capture?;cursor_for.call(e);update_selection.call
      end
      canvas.evt_motion do |e|
        pointer.replace([(e.x-@board_pan[0])/@board_zoom,(e.y-@board_pan[1])/@board_zoom])
        if !@canvas_drag
          pair=handle_at.call(e);new_hover=pair&.first||hit.call(e)
          if hover!=new_hover;hover=new_hover;canvas.refresh;end
          cursor_for.call(e);next
        end
        unless e.left_is_down
          finish_drag.call(false,e);next
        end
        if pan
          @board_pan[0]+=e.x-last[0];@board_pan[1]+=e.y-last[1];last=[e.x,e.y]
        elsif drag&&can_edit.call
          dx=pointer[0]-start_world[0];dy=pointer[1]-start_world[1]
          if resize_corner
            keep_aspect=(drag['kind']=='image') ^ e.shift_down
            drag.merge!(BoardGeometry.resize(original,resize_corner,dx,dy,proportional:keep_aspect))
          else
            drag.merge!(BoardGeometry.move(original,dx,dy))
          end
        end
        canvas.refresh
      end
      canvas.evt_left_up{|e|finish_drag.call(true,e) if @canvas_drag}
      canvas.evt_mouse_capture_lost{|_|finish_drag.call(false) if @canvas_drag} if canvas.respond_to?(:evt_mouse_capture_lost)
      canvas.evt_leave_window{|e|unless @canvas_drag;hover=nil;canvas.refresh;end;e.skip}
      canvas.evt_kill_focus{|e|space_held=false;cursor_for.call unless @canvas_drag;e.skip}
      canvas.evt_window_destroy{|e|if e.get_event_object==canvas;space_held=false;@canvas_drag=false if last;end;e.skip}
      canvas.evt_mousewheel{|e|zoom.call(e.get_wheel_rotation>0 ? 1.12 : 0.89,[e.x,e.y])}
      canvas.evt_left_dclick{|e|next if space_down.call||handle_at.call(e);i=hit.call(e);if i&&i['kind']=='text'&&@write;f=form(WorkspaceNative::I18n.mark('Editar referência',"Editar referência"),[['text',WorkspaceNative::I18n.mark('Texto',"Texto"),i['text'],:multi]]);mutate('boardItem',i.merge(f)) if f;elsif i&&i['fileId'];f=item('files',i['fileId']);save_file(f) if f;end}
      canvas.evt_right_down{|e|next unless @write;i=hit.call(e);if i;show_context(canvas,{WorkspaceNative::I18n.mark('Trazer à frente',"Trazer à frente")=>-> {mutate('boardItem',i.merge('z'=>(items.map{|x|x['z'].to_i}.max||0)+1))},WorkspaceNative::I18n.mark('Enviar para trás',"Enviar para trás")=>-> {mutate('boardItem',i.merge('z'=>(items.map{|x|x['z'].to_i}.min||0)-1))},WorkspaceNative::I18n.mark('Remover',"Remover")=>-> {mutate('boardItem',{'id'=>i['id']},'delete') if confirm(WorkspaceNative::I18n.mark('Remover esta referência?',"Remover esta referência?"))}});else;show_context(canvas,{WorkspaceNative::I18n.mark('Colar imagem',"Colar imagem")=>-> {paste_board(position:pointer)}});end}
      canvas.evt_key_down do |e|
        code=e.get_key_code.to_i
        if code==Wx::K_SPACE.to_i
          space_held=true;cursor_for.call
        elsif e.control_down&&[43,61,Wx::K_ADD.to_i,Wx::K_NUMPAD_ADD.to_i].include?(code)
          zoom.call(1.25)
        elsif e.control_down&&[45,95,Wx::K_SUBTRACT.to_i,Wx::K_NUMPAD_SUBTRACT.to_i].include?(code)
          zoom.call(0.8)
        elsif e.control_down&&code==86&&@write
          paste_board(position:pointer)
        elsif code==Wx::K_DELETE.to_i&&@write&&@board_selected
          mutate('boardItem',{'id'=>@board_selected},'delete') if confirm(WorkspaceNative::I18n.mark('Remover esta referência?',"Remover esta referência?"))
        else;e.skip;end
      end
      canvas.evt_key_up{|e|if e.get_key_code==Wx::K_SPACE;space_held=false;cursor_for.call unless @canvas_drag;else;e.skip;end}

      canvas.set_drop_target(WorkspaceFrame::FileDrop.new(->(paths){board_upload(paths,position:pointer)})) if @board&&@write
      # A canvas is a viewport, not a fixed-height document. Keep toolbar
      # and board list reserved; the actual canvas takes all remaining space.
      layout.add(canvas,1,Wx::EXPAND)
      margin=@layout_model.leaves.size>1 ? 16 : (@brand==WorkspaceNative::I18n.mark('Orbis',"Orbis") ? 30 : 26)
      s.add(layout,1,Wx::EXPAND|Wx::LEFT|Wx::RIGHT|Wx::BOTTOM,margin)
    end
    def paste_board(position:[40,40])
      return unless @board&&@write
      path=File.join(Dir.tmpdir,WorkspaceNative::I18n.mark("workspace-clipboard-#{uid}.png","workspace-clipboard-{0}.png"))
      ok=false
      Wx::Clipboard.open do |cb|
        b=Wx::BitmapDataObject.new
        if cb.get_data(b);ok=b.get_bitmap.convert_to_image.save_file(path,Wx::BITMAP_TYPE_PNG);end
      end
      unless ok;set_status_text(WorkspaceNative::I18n.mark('Nenhuma imagem na área de transferência.',"Nenhuma imagem na área de transferência."));return;end
      sp=@space;bid=@board;origin=position.dup
      z=(rows('boardItems').select{|i|i['boardId']==bid}.map{|i|i['z'].to_i}.max||0)+1
      image=Wx::Image.new(path);iw,ih=image.is_ok ? [image.get_width,image.get_height] : [250,250]
      w=iw.clamp(90,340);h=(w*ih.to_f/[iw,1].max).round.clamp(60,600)
      async(WorkspaceNative::I18n.mark('Importando imagem…',"Importando imagem…"),-> {
        begin
          f=@api.upload(sp,path);@api.request('mutate',space:sp,body:{'entity'=>'boardItem','op'=>'upsert','item'=>{'id'=>uid,'boardId'=>bid,'fileId'=>f['id'],'kind'=>'image','x'=>origin[0].round,'y'=>origin[1].round,'w'=>w,'h'=>h,'z'=>z}})
        ensure;File.delete(path) if File.file?(path);end
      }){refresh_state(true)}
    end
  end
end
WorkspaceNative::WorkspaceFrame.prepend(WorkspaceNative::CanvasWorkspace)
