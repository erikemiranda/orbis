using MirandaDesk.Native;
using System.Text.Json.Nodes;
using System.Security.Cryptography;
var uri=new Uri(args[0]);var token=args[1];bool orbis=args[2]=="orbis";
using var api=new WorkspaceApi(orbis?"Orbis":"Mirandesk",uri,token,false,true);
int checks=0;
void Check(bool condition,string label){if(!condition)throw new Exception(label);checks++;Console.WriteLine("PASS "+label);}
var s=await api.RequestAsync("session");Check(s["role"]?.ToString()=="owner","authenticated session");
var made=await api.RequestAsync("space_create",body:new(){["name"]="Native fixture",["kind"]="personal"});var sp=made["space"]!["id"]!.ToString();
var n=await api.RequestAsync("mutate",sp,new(){["entity"]="note",["op"]="upsert",["item"]=new JsonObject{["title"]="Native fixture",["body"]="Native UI test",["links"]=new JsonArray()}});
var id=n["item"]!["id"]!.ToString();Check(id.Length>0,"note CRUD");
var t=await api.RequestAsync("mutate",sp,new(){["entity"]="task",["op"]="upsert",["item"]=new JsonObject{["title"]="Native task",["status"]="todo",["priority"]="high",["dueDate"]="2027-01-01"}});
var task=t["item"]!["id"]!.ToString();
await api.RequestAsync("task_complete",sp,new(){["id"]=task});
var state=await api.RequestAsync("state",sp);Check(((JsonArray)state["tasks"]!).Any(x=>x?["id"]?.ToString()==task&&x["status"]?.ToString()=="done"),"task completion persists");
var e=await api.RequestAsync("mutate",sp,new(){["entity"]="event",["op"]="upsert",["item"]=new JsonObject{["title"]="Native event",["start"]="2027-01-01T14:00:00Z",["end"]="2027-01-01T15:00:00Z"}});
Check(e["item"]!["id"]!=null,"calendar event persists");
var file=Path.Combine(Path.GetTempPath(),"fixture-"+Guid.NewGuid().ToString("N")+".bin");var dest=file+".download";
byte[] b=RandomNumberGenerator.GetBytes(5_300_000);File.WriteAllBytes(file,b);
try{
var f=await api.UploadAsync(sp,file);Check(f["bytes"]!.GetValue<long>()==b.Length,"chunked original upload");
await api.DownloadAsync(sp,f["id"]!.ToString(),dest);Check(File.ReadAllBytes(dest).SequenceEqual(b),"exact verified original download");
}finally{File.Delete(file);if(File.Exists(dest))File.Delete(dest);}
var message=await api.RequestAsync("mutate",sp,new(){["entity"]="message",["op"]="upsert",["item"]=new JsonObject{["text"]="Native chat",["fileIds"]=new JsonArray()}});
Check(message["item"]!["id"]!=null,"native chat persists");
var fake=new WorkspaceApi("bad",uri,Convert.ToHexString(RandomNumberGenerator.GetBytes(32)),false,true);
try{await fake.RequestAsync("session");throw new Exception("unauthenticated accepted");}catch(WorkspaceException ex){Check(ex.Status==401,"unauthenticated denied");}finally{fake.Dispose();}
Console.WriteLine($"{checks} checks passed.");
