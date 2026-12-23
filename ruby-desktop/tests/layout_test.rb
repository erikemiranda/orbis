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

full=WorkspaceLayout.new
full.split('tasks','home','right');full.split('notes','home','top');full.split('calendar','tasks','bottom')
ok(full.direction(150,90,300,180)=='center','center zone matches web')
ok(full.split('files','calendar','center')&&full.leaves.sort==%w[files home notes tasks],'center replaces pane at full capacity')
tree=full.tree.to_json
ok(full.split('notes','files','center')&&full.tree.to_json==tree&&full.focused=='notes','center existing focuses without modifying tree')

a={'tree'=>{'view'=>'notes'},'focus'=>'notes'}
b={'tree'=>{'view'=>'calendar'},'focus'=>'calendar'}
saved=b.merge('space'=>'B','space_layouts'=>{'A'=>a,'B'=>b})
ok(WorkspaceLayout.saved_for_space(saved,'A')==a,'restore independent first space')
ok(WorkspaceLayout.saved_for_space(saved,'B')==b,'restore independent second space')
ok(WorkspaceLayout.saved_for_space(saved,'C')=={},'new space begins at home')
ok(WorkspaceLayout.saved_for_space(a,'A')==a,'migrate old preview layout')

root_target=WorkspaceLayout::ROOT_TARGET
root=WorkspaceLayout.new
ok(root.split('tasks','home','right'),'root edge fixture local two panes')
root.tree['ratio']=0.37
ok(root.split('calendar',root_target,'bottom')&&root.tree['axis']=='y'&&root.tree['first']['axis']=='x'&&root.tree['first']['ratio']==0.37&&root.tree['second']=={'view'=>'calendar'},'root bottom wraps complete horizontal workspace preserving ratio')
ok(root.split('notes',root_target,'top')&&root.tree['first']=={'view'=>'notes'}&&root.leaves.size==4,'root top inserts full width pane at capacity')
tree=root.tree.to_json
ok(!root.split('files',root_target,'left')&&root.tree.to_json==tree,'root fifth pane rejected without altering layout')
ok(root.split('tasks',root_target,'left')&&root.tree['axis']=='x'&&root.tree['first']=={'view'=>'tasks'}&&root.leaves.sort==%w[calendar home notes tasks],'moving existing pane to root left at capacity')
root.tree['ratio']=0.31
tree=root.tree.to_json
ok(root.split('tasks',root_target,'left')&&root.tree.to_json==tree,'same root edge move preserves existing ratio')
ok(root.split('notes',root_target,'right')&&root.tree['second']=={'view'=>'notes'}&&root.leaves.size==4,'moving existing pane to root right')
ok(WorkspaceLayout.new(root.tree,root.focused).to_h==root.to_h,'root split layouts and ratios roundtrip')
ok(root.root_edge(5,200,900,600)=='left'&&root.root_edge(895,200,900,600)=='right'&&root.root_edge(400,4,900,600)=='top'&&root.root_edge(400,596,900,600)=='bottom','all four root perimeter directions')
ok(!root.root_edge(50,50,900,600)&&root.direction(50,50,300,300)=='left','local edge zone still available inside the root strip')
ok(!WorkspaceLayout.new.split('home',root_target,'top'),'single pane cannot split itself')
