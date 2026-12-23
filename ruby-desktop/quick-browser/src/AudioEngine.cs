using System;
using System.IO;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;
using System.Drawing;

internal static class Program {
 [STAThread] static void Main(string[] args) {
  var stdout=new StreamWriter(Console.OpenStandardOutput(),new UTF8Encoding(false)){AutoFlush=true}; Console.SetOut(stdout);
  if(args.Length!=1 || !File.Exists(args[0])){Console.WriteLine("{\"error\":\"Arquivo local indisponível.\"}");return;}
  string path=Path.GetFullPath(args[0]);
  string folder=Path.GetDirectoryName(path);
  if(!Path.GetFileName(folder).StartsWith("workspace-audio-",StringComparison.Ordinal) || !System.Text.RegularExpressions.Regex.IsMatch(Path.GetFileName(path),@"^audio\.(wav|mp3|m4a|webm|ogg|opus|aac|flac)$")){Console.WriteLine("{\"error\":\"Arquivo inválido.\"}");return;}
  Application.EnableVisualStyles(); Application.SetCompatibleTextRenderingDefault(false);
  using(var form=new AudioHost(folder,Path.GetFileName(path))) Application.Run(form);
 }
}
internal sealed class AudioHost:Form {
 readonly WebView2 view=new WebView2();
 readonly string folder,media,profile;
 volatile bool closing;
 const string Origin="https://workspace-audio.invalid/";
 public AudioHost(string directory,string filename) {
  folder=directory;media=filename;profile=Path.Combine(folder,"profile");
  ShowInTaskbar=false; FormBorderStyle=FormBorderStyle.None; Size=new Size(16,16); StartPosition=FormStartPosition.Manual;Location=new Point(-32000,-32000);Opacity=0;
  view.Dock=DockStyle.Fill; Controls.Add(view);
  Shown+=async(s,e)=>await Initialize(); FormClosing+=(s,e)=>closing=true;
 }
 async Task Initialize() {
  try {
   var options=new CoreWebView2EnvironmentOptions("--autoplay-policy=no-user-gesture-required");
   options.AllowSingleSignOnUsingOSPrimaryAccount=false; options.ExclusiveUserDataFolderAccess=true;
   var env=await CoreWebView2Environment.CreateAsync(null,profile,options);
   var opts=env.CreateCoreWebView2ControllerOptions();opts.IsInPrivateModeEnabled=true;opts.ProfileName="AudioOnly";
   await view.EnsureCoreWebView2Async(env,opts);
   var core=view.CoreWebView2;
   if(!core.Profile.IsInPrivateModeEnabled || !String.Equals(Path.GetFullPath(env.UserDataFolder).TrimEnd('\\'),Path.GetFullPath(profile).TrimEnd('\\'),StringComparison.OrdinalIgnoreCase))throw new Exception();
   core.Settings.AreHostObjectsAllowed=false;core.Settings.IsWebMessageEnabled=true;core.Settings.AreDevToolsEnabled=false;core.Settings.AreDefaultContextMenusEnabled=false;core.Settings.AreDefaultScriptDialogsEnabled=false;core.Settings.IsPasswordAutosaveEnabled=false;core.Settings.IsGeneralAutofillEnabled=false;
   core.PermissionRequested+=(s,e)=>{e.State=CoreWebView2PermissionState.Deny;e.Handled=true;e.SavesInProfile=false;};
   core.DownloadStarting+=(s,e)=>{e.Cancel=true;e.Handled=true;};
   core.NewWindowRequested+=(s,e)=>{e.Handled=true;};
   core.LaunchingExternalUriScheme+=(s,e)=>e.Cancel=true;
   core.NavigationStarting+=(s,e)=>{if(e.Uri!=Origin+"index.html")e.Cancel=true;};
   core.FrameNavigationStarting+=(s,e)=>e.Cancel=true;
   core.AddWebResourceRequestedFilter("*",CoreWebView2WebResourceContext.All,CoreWebView2WebResourceRequestSourceKinds.All);
   core.WebResourceRequested+=(s,e)=>{
    if(e.Request.Method!="GET" || (e.Request.Uri!=Origin+"index.html" && e.Request.Uri!=Origin+media))
       e.Response=env.CreateWebResourceResponse(null,403,"Blocked","Cache-Control: no-store\r\n");
   };
   core.SetVirtualHostNameToFolderMapping("workspace-audio.invalid",folder,CoreWebView2HostResourceAccessKind.DenyCors);
   // Trusted HTML is supplied at build time, independently of received media.
   File.WriteAllText(Path.Combine(folder,"index.html"),Html.Replace("__MEDIA__",media),new UTF8Encoding(false));
   core.WebMessageReceived+=(s,e)=>{if(e.Source==Origin+"index.html")Console.WriteLine(e.WebMessageAsJson);};
   core.ProcessFailed+=(s,e)=>Fail();
   core.Navigate(Origin+"index.html");
   var input=new Thread(CommandLoop){IsBackground=true};input.Start();
  } catch {Fail();}
 }
 void Fail(){if(!closing){Console.WriteLine("{\"error\":\"Não foi possível iniciar o decodificador WebView2.\"}");Close();}}
 void CommandLoop(){
  try{
   string line;
   while((line=Console.ReadLine())!=null){
    if(closing)return;
    if(line=="close"){BeginInvoke(new Action(Close));return;}
    string command=line;
    if(command=="play" || command=="pause" || command.StartsWith("seek:")){
      // Only the fixed commands are accepted by the trusted page; no eval.
      BeginInvoke(new Action(()=>{if(!closing)view.CoreWebView2.PostWebMessageAsString(command);}));
    }
   }
  }catch{}
  if(!closing)try{BeginInvoke(new Action(Close));}catch{}
 }
 const string Html=@"<!doctype html><meta charset='utf-8'><meta http-equiv='Content-Security-Policy' content=""default-src 'none'; script-src 'unsafe-inline'; connect-src 'self'; media-src 'self' blob:""><script>
 let ac,buf,src=null,offset=0,started=0,playing=false;
 const emit=x=>window.chrome.webview.postMessage(x);
 const pos=()=>buf?Math.min(buf.duration,offset+(playing?ac.currentTime-started:0)):0;
 function report(){if(buf) emit({position:pos(),duration:buf.duration,playing:playing});}
 function halt(){if(src){src.onended=null;try{src.stop()}catch(e){}src.disconnect();src=null;}playing=false;}
 async function play(){if(!buf||playing)return;if(offset>=buf.duration)offset=0;await ac.resume();src=ac.createBufferSource();src.buffer=buf;src.connect(ac.destination);started=ac.currentTime;playing=true;src.onended=()=>{halt();offset=buf.duration;report()};src.start(0,offset);report();}
 function pause(){offset=pos();halt();report();}
 async function seek(value){if(!buf||!Number.isFinite(value))return;const was=playing;halt();offset=Math.max(0,Math.min(buf.duration,value));if(was&&offset<buf.duration)await play();report();}
 window.chrome.webview.addEventListener('message',async e=>{try{const cmd=e.data;if(cmd==='play')await play();else if(cmd==='pause')pause();else if(/^seek:[0-9.]+$/.test(cmd))await seek(Number(cmd.slice(5)));}catch(err){emit({error:'Falha ao reproduzir o áudio.'})}});
 async function load(){try{ac=new AudioContext({sampleRate:24000});const data=await (await fetch('__MEDIA__')).arrayBuffer();buf=await ac.decodeAudioData(data);if(!Number.isFinite(buf.duration)||buf.duration>900||buf.duration<=0)throw Error();let peaks=[],frames=64,n=buf.length;for(let i=0;i<frames;i++){let peak=0,a=Math.floor(i*n/frames),b=Math.max(a+1,Math.floor((i+1)*n/frames));for(let c=0;c<buf.numberOfChannels;c++){let s=buf.getChannelData(c);for(let j=a;j<b;j++)peak=Math.max(peak,Math.abs(s[j]||0));}peaks.push(Math.min(1,peak));}emit({ready:true,duration:buf.duration,wave:peaks});setInterval(report,250);await play();}catch(e){emit({error:'Formato de áudio não suportado, corrompido ou acima do limite.'});}}
 load();
 </script>";
}
