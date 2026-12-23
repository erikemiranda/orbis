require_relative '../src/pdf_reader_native'
layout=WorkspaceNative::PdfPageLayout
single=layout.new(pages:5000,columns:1,width:720,height:600,aspect:0.707,mode:'fit-width')
raise 'width fit' unless single.slot_width<=720&&single.virtual_height>1_000_000
raise 'visible window' unless single.visible(0,600)==[1]&&single.visible(single.y_for_page(50),600).first==50
spread=layout.new(pages:5000,columns:2,width:740,height:600,aspect:0.707,mode:'fit-height')
raise 'fit height' unless spread.slot_height==568&&spread.rect(1)[1]==spread.rect(2)[1]&&spread.rect(1)[0]<spread.rect(2)[0]
raise 'spread mapping' unless spread.page_for_y(spread.y_for_page(49))==49&&spread.visible(spread.y_for_page(49),600).include?(50)
raise 'near-cache request bound' unless spread.visible(spread.y_for_page(49),600,1).length<=8
raise 'page cap' unless layout.new(pages:200000,columns:1,width:800,height:600,aspect:0.7,mode:200).pages==100000
puts 'PASS virtual layout fit-height/width, paired rows, long document positions and bounded discovery'
