require_relative '../src/layout'
def ok(x,label);raise label unless x;puts "PASS #{label}";end
l=WorkspaceLayout.new
ok(l.split('tasks','home','right'),'right split')
ok(l.split('notes','home','top'),'top split')
ok(l.split('calendar','tasks','bottom'),'bottom split')
ok(l.leaves.size==4,'four panes')
ok(!l.split('files','home','left'),'fifth refused')
ok(l.split('calendar','home','left'),'move existing pane while four open')
ok(l.leaves.sort==%w[calendar home notes tasks],'unique existing pane preserved')
ok(l.close('notes')&&l.leaves.size==3,'collapse split')
ok(l.select('tasks')&&l.focused=='tasks','focus existing without duplicate')
ok(l.select('files')&&l.leaves.include?('files')&&!l.leaves.include?('tasks'),'replace focused')
ok(WorkspaceLayout.new(l.tree,l.focused).to_h==l.to_h,'layout roundtrip')
bad={'axis'=>'x','ratio'=>0.33,'first'=>{'view'=>'notes'},'second'=>{'view'=>'notes'}}
ok(WorkspaceLayout.new(bad).leaves==['home'],'reject duplicate invalid persisted layout')
ok(l.direction(2,90,300,180)=='left' && l.direction(150,2,300,180)=='top'&&l.direction(298,90,300,180)=='right'&&l.direction(150,178,300,180)=='bottom','all drop edges')
puts 'Ruby layout invariants passed'
