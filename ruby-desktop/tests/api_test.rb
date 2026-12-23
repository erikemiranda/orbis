require_relative '../src/api'
require 'securerandom'
api=WorkspaceApi.new(base:ARGV[0],token:ARGV[1],flavor:ARGV[2],test_mode:true)
def ok(x,msg);raise msg unless x;puts "PASS #{msg}";end
sess=api.request('session');ok(sess['role']=='owner','session')
space=api.request('space_create',body:{'name'=>'Ruby fixture','kind'=>'personal'})['space']['id']
n=api.request('mutate',space:space,body:{'entity'=>'note','op'=>'upsert','item'=>{'title'=>'Ruby note','body'=>'text','links'=>[]}})['item'];ok(n['id'],'note')
t=api.request('mutate',space:space,body:{'entity'=>'task','op'=>'upsert','item'=>{'title'=>'Ruby task','status'=>'todo','priority'=>'normal','dueDate'=>'2027-01-01'}})['item']
ok(api.request('task_complete',space:space,body:{'id'=>t['id']})['item']['status']=='done','task complete')
m=api.request('mutate',space:space,body:{'entity'=>'message','op'=>'upsert','item'=>{'text'=>'Ruby chat','fileIds'=>[]}})['item'];ok(m['id'],'chat')
e=api.request('mutate',space:space,body:{'entity'=>'event','op'=>'upsert','item'=>{'title'=>'Ruby event','start'=>'2027-01-01T09:00:00Z','end'=>'2027-01-01T10:00:00Z'}})['item'];ok(e['id'],'event')
tmp="/tmp/ruby-transfer-#{SecureRandom.hex(10)}.bin";out=tmp+'.download';File.binwrite(tmp,SecureRandom.random_bytes(5_000_000))
begin
  f=api.upload(space,tmp);ok(f['bytes']==File.size(tmp),'chunked verified upload')
  api.download(space,f,out);ok(Digest::SHA256.file(tmp).hexdigest==Digest::SHA256.file(out).hexdigest,'verified original download')
ensure
  File.unlink(tmp) if File.exist?(tmp);File.unlink(out) if File.exist?(out)
end
puts "API_REAL_OK #{space}"
# Additional fictitious UI data; never touches the live workspace.
require 'base64'
today=Date.today rescue nil
require 'date'
today=Date.today
note2=api.request('mutate',space:space,body:{'entity'=>'note','op'=>'upsert','item'=>{'title'=>'Pesquisa de mapas','body'=>"# Referências\nEstudo de atmosfera e composição.\n[[Ruby note]]",'links'=>[n['id']]}})['item']
api.request('mutate',space:space,body:{'entity'=>'note','op'=>'upsert','item'=>n.merge('title'=>'Direção de arte','body'=>"# Estudos visuais\nReferências de atmosfera para o projeto.\n\n- Organizar composição\n- Rever paleta e tipografia")})
pending=api.request('mutate',space:space,body:{'entity'=>'task','op'=>'upsert','item'=>{'title'=>'Revisar estudo visual','status'=>'doing','priority'=>'high','startDate'=>(today-1).to_s,'dueDate'=>(today+6).to_s,'project'=>'Estúdio','noteId'=>n['id']}})['item']
api.request('mutate',space:space,body:{'entity'=>'task','op'=>'upsert','item'=>{'title'=>'Organizar materiais','status'=>'todo','priority'=>'normal','startDate'=>today.to_s,'dueDate'=>(today+2).to_s,'project'=>'Estúdio'}})
api.request('mutate',space:space,body:{'entity'=>'event','op'=>'upsert','item'=>{'title'=>'Revisão semanal','start'=>today.to_s+'T10:00:00Z','end'=>today.to_s+'T11:00:00Z'}})
if ENV['TEST_GUI']=='1'
  png="/tmp/workspace-fixture-#{SecureRandom.hex(8)}.png"
  File.binwrite(png,Base64.decode64('iVBORw0KGgoAAAANSUhEUgAAAMgAAAB4CAIAAAA48Cq8AAACzElEQVR4nO3Xy23DMBBFUSZIA2pBRbkF16QW1JxayGIAJTEcU5Y45HzuWWvBxcUT5mOe5wK09jn6AYiJsKCCsKCCsKCCsKCCsKCCsKCCsKCCsKCCsKCCsKDi68hH67pqvwOObNt2v99ff3MorFLK7Xa7/B64tyxLKWWapuqXR8NCcpKUDNWRPxhhoeJ3UscRFv51LilBWHjiSlKCsPBoWZYrSQnCwo/rQ7UjLJTSNClBWNk1T0oQVl5KSQnCykg1KUFY6TQ5+qoIK5EOQ7UjrBR6JiUIK7j+SQnCCmtUUoKwAhqblCCsaPocfVWEFYeFodoRVgSmkhKE5ZvBpARheWU2KUFY/hhPShCWM0aOvirCcsPFUO0IywFfSQnCMs1jUoKwjPKblCAsc7wnJQjLFi9HXxVhWRFjqHaENV6wpARhjRQyKUFYYwROShBWb+GTEoTVVZijr4qwOkkyVDvCUpctKUFYinImJQhLReakBGE1RlKCsFrKc/RVEVYbDNUDwrqKpJ4irPNI6gXCOoOkqgjrPSR1EGG9gaPvOMI6hKF6F2FVkNQ5hPUvkrqCsJ4gqesI6w+SaoWwfnD0NURYpTBUCrKHRVJK8oZFUqoyhkVSHeQKi6S6SRQWR19PKcJiqPoLHhZJjRI2LJIaK2BYJGVBqLBIyo44YXH0mRIhLIbKIN9hkZRZXsMiKeP8hUVSLngKi6QccRMWR58vDsJiqDwyHRZJ+WU0LJLyzlxYJBWDobBIKhIrYXH0BTM+LIYqpJFhkVRgY8IiqfB6h0VSSfQLi6RS6RQWR1826mExVDkphkVSmamERVJoHBZJQTQLi6TwW5uwOPrw4GpYDBWeOh8WSeGFM2GRFKreC4ukcNDRsEgKbzkU1rZt0zSVUtZ1VX4PgviY53n0GxDQ5+gHICbCggrCggrCggrCggrCggrCggrCggrCggrCgopvBHEsiOYpV7QAAAAASUVORK5CYII='))
  begin
    image=api.upload(space,png)
    api.request('mutate',space:space,body:{'entity'=>'message','op'=>'upsert','item'=>{'text'=>'Referência de imagem sintética','fileIds'=>[image['id']]}})
    b=api.request('mutate',space:space,body:{'entity'=>'board','op'=>'upsert','item'=>{'title'=>'Quadro de referências'}})['item']
    api.request('mutate',space:space,body:{'entity'=>'boardItem','op'=>'upsert','item'=>{'boardId'=>b['id'],'kind'=>'image','fileId'=>image['id'],'x'=>20,'y'=>20,'w'=>220,'h'=>140,'z'=>0}})
    api.request('mutate',space:space,body:{'entity'=>'boardItem','op'=>'upsert','item'=>{'boardId'=>b['id'],'kind'=>'text','text'=>"Estudo de UI\nMoodboard",'x'=>270,'y'=>30,'w'=>180,'h'=>100,'z'=>1}})
    puts 'PASS synthetic chat and board attachments'
  ensure;File.unlink(png) if File.exist?(png);end
end
