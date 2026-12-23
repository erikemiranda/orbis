require 'tmpdir'
require_relative '../src/note_journal'
include WorkspaceNative
Dir.mktmpdir do |root|
 a=NoteJournal.new(root,'orbis','a'*40);b=NoteJournal.new(root,'orbis','b'*40)
 base={'id'=>'x','title'=>'Old','body'=>'old','links'=>[]}
 sent=a.save('s','x',base.merge('body'=>'first edit'),NoteJournal.digest(base))
 raise unless a.read('s','x')['item']['body']=='first edit'&&b.read('s','x').nil?
 raise if Dir.glob(root+'/**/*draft').any?{|p|File.binread(p).include?('first edit')}
 a.save('s','x',base.merge('body'=>'newer text'),NoteJournal.digest(base))
 a.ack(sent);p=a.read('s','x');raise unless p['item']['body']=='newer text'&&p['base']==NoteJournal.digest(sent['item'])
 c=NoteJournal.new(root,'orbis','a'*40);raise unless c.read('s','x')['item']['body']=='newer text'
 c.ack(c.read('s','x'));raise if c.read('s','x')
 raise unless a.autosave_enabled?('s')&&a.autosave_enabled?('other')&&b.autosave_enabled?('s')
 a.set_autosave_enabled('s',false);raise if c.autosave_enabled?('s');raise unless b.autosave_enabled?('s')&&a.autosave_enabled?('other')
 a.save('s','new',{'title'=>'Local only','body'=>'private new draft','links'=>[]},NoteJournal::NEW_BASE)
 raise unless c.local_notes('s').first['title']=='Local only'&&c.local_notes('s').first['localDraft']
 raise unless b.local_notes('s').empty?&&a.local_notes('other').empty?
 a.set_autosave_enabled('s',true);raise unless c.autosave_enabled?('s')
 puts 'PASS per-account and space preference, local-only new-note recovery'
 puts 'PASS encrypted scope, durable reload, newer keystrokes survive acknowledgment, only exact saved draft removed'
end
