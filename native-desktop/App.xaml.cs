using System.Diagnostics;
using System.IO;
using System.Net.Http;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json.Nodes;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Threading;
namespace MirandaDesk.Native;

public partial class App : Application
{
#if MIRANDESK
    const string Product="Mirandesk";
#else
    const string Product="Orbis";
#endif
    static readonly Uri LocalBase=new("http://127.0.0.1:39370/");
    static string Profile=>Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),Product);
    static string UiProfile=>Path.Combine(Profile,"NativeUI");
    static string SavedTokenPath=>Path.Combine(UiProfile,"session.bin");
    static WorkspaceApi? api;
    static Mutex? mutex;
    protected override async void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);
        mutex=new Mutex(true,"Local\\"+Product+"-NativeDesktop",out var created);
        if(!created){MessageBox.Show(Product+" já está aberto. Confira a barra de tarefas.",Product,MessageBoxButton.OK,MessageBoxImage.Information);Shutdown();return;}
        Window boot=new(){Title=Product,Width=460,Height=180,ResizeMode=ResizeMode.NoResize,WindowStartupLocation=WindowStartupLocation.CenterScreen,WindowStyle=WindowStyle.ToolWindow,Background=new SolidColorBrush(Color.FromRgb(24,27,31)),Foreground=Brushes.White};
        boot.Content=new StackPanel{Margin=new Thickness(24),Children={new TextBlock{Text=Product,FontSize=25,FontWeight=FontWeights.SemiBold},new TextBlock{Text="Abrindo o workspace…",Margin=new Thickness(0,12,0,8)},new ProgressBar{IsIndeterminate=true,Height=4}}};
        boot.Show();
        try{
#if MIRANDESK
            boot.Hide();api=await SignInMirandesk();if(api==null){boot.Close();Shutdown();return;}
#else
            api=await StartLocalAsync();
#endif
            var win=new MainWindow(api);
            MainWindow=win;ShutdownMode=ShutdownMode.OnMainWindowClose;win.Show();boot.Close();
            // Never downgrade or mix the native preview with the legacy release channel.
            _=CheckUpdatesAsync(win, false);
        }catch(Exception ex){
            boot.Close();MessageBox.Show(ex.Message,Product,MessageBoxButton.OK,MessageBoxImage.Error);Shutdown();
        }
    }
    protected override void OnExit(ExitEventArgs e){api?.Dispose();mutex?.Dispose();base.OnExit(e);}
    static async Task<JsonObject?> ProbeAsync(Uri root,CancellationToken ct)
    {
        using var client=new HttpClient(new SocketsHttpHandler{UseProxy=false,AllowAutoRedirect=false,ConnectTimeout=TimeSpan.FromMilliseconds(800)}){Timeout=TimeSpan.FromSeconds(2)};
        using var req=new HttpRequestMessage(HttpMethod.Get,new Uri(root,"orbis/local"));req.Headers.Add("X-Orbis-Local","1");
        try{using var response=await client.SendAsync(req,ct);if(!response.IsSuccessStatusCode)return null;return JsonNode.Parse(await response.Content.ReadAsStringAsync(ct)) as JsonObject;}
        catch(HttpRequestException){return null;}catch(TaskCanceledException) when(!ct.IsCancellationRequested){return null;}
    }
    static string TokenFromProfile()
    {
        string p=Path.Combine(Profile,"identity.json");
        if(!File.Exists(p))return "";
        return (JsonNode.Parse(File.ReadAllText(p)) as JsonObject)?["Token"]?.ToString()??"";
    }
    static bool Match(string a,string b)=>a.Length>0&&b.Length>0&&CryptographicOperations.FixedTimeEquals(Encoding.UTF8.GetBytes(a),Encoding.UTF8.GetBytes(b));
    static async Task<WorkspaceApi> StartLocalAsync()
    {
        using var timeout=new CancellationTokenSource(TimeSpan.FromSeconds(35));
        var root=LocalBase;JsonObject? response=await ProbeAsync(root,timeout.Token);
        if(response==null){
            var exe=Path.Combine(AppContext.BaseDirectory,"OrbisHost.exe");
            if(!File.Exists(exe))throw new InvalidOperationException("Componente local ausente. Reinstale o Orbis com o instalador completo.");
            using var process=Process.Start(new ProcessStartInfo(exe,"--headless"){UseShellExecute=false,CreateNoWindow=true,WorkingDirectory=AppContext.BaseDirectory});
            for(int i=0;i<50&&response==null;i++){
                await Task.Delay(300,timeout.Token);
                response=await ProbeAsync(root,timeout.Token);
                if(process?.HasExited==true&&response==null&&i>4)break;
            }
        }
        if(response==null)throw new InvalidOperationException("O serviço de sincronização local não iniciou. Verifique se outra edição do Orbis está aberta e se o Visual C++ Redistributable x64 está instalado. Não apague sua pasta de dados.");
        var token=response["token"]?.ToString()??"";
        if(!Match(token,TokenFromProfile()))throw new InvalidOperationException("O serviço na porta local não pertence a este perfil. Nenhuma credencial foi compartilhada.");
        if(response["nativeHost"]?.GetValue<bool>()!=true||response["version"]?.ToString()!="1.1.2")throw new InvalidOperationException("Outra edição do Orbis ainda está rodando. Salve seus dados, encerre o servidor pelo menu Configurações do aplicativo anterior e abra a edição nativa novamente.");
        var team=response["teamUrl"]?.ToString()??"";
        if(!string.IsNullOrEmpty(team)){
            if(!Uri.TryCreate(team,UriKind.Absolute,out var teamRoot)||teamRoot.Scheme!="http"||teamRoot.Host!="127.0.0.1"||teamRoot.Port==39370||teamRoot.UserInfo.Length>0||teamRoot.AbsolutePath!="/"||teamRoot.Query.Length>0||teamRoot.Fragment.Length>0)throw new InvalidOperationException("Endereço de equipe inválido.");
            var remote=await ProbeAsync(teamRoot,timeout.Token);
            if(remote?["team"]?.GetValue<bool>()!=true)throw new InvalidOperationException("Equipe indisponível. O anfitrião precisa estar na rede local.");
            root=teamRoot;token=remote["token"]?.ToString()??"";
        }
        var result=new WorkspaceApi(Product,root,token,root==LocalBase,true);
        await result.RequestAsync("session",ct:timeout.Token);
        return result;
    }
#if MIRANDESK
    static async Task<WorkspaceApi?> SignInMirandesk()
    {
        string stored="";
        try{if(File.Exists(SavedTokenPath))stored=SecretStore.Decrypt(File.ReadAllBytes(SavedTokenPath));}catch{}
        if(stored.Length>0){
            var existing=new WorkspaceApi(Product,PrivateFlavor.Endpoint,stored,false,false);
            try{await existing.RequestAsync("session");return existing;}catch(WorkspaceException ex)when(ex.Status==401){existing.Dispose();}catch{existing.Dispose();}
        }
        var dialog=new Window{Title="Mirandesk • Acesso privado",Width=455,Height=290,ResizeMode=ResizeMode.NoResize,WindowStartupLocation=WindowStartupLocation.CenterScreen,Background=new SolidColorBrush(Color.FromRgb(15,15,15)),Foreground=Brushes.White};
        var password=new PasswordBox{Margin=new Thickness(0,8,0,12),Height=32,FontSize=15};
        var remember=new CheckBox{Content="Lembrar acesso neste Windows (criptografado)",IsChecked=true,Foreground=Brushes.White,Margin=new Thickness(0,0,0,12)};
        var status=new TextBlock{TextWrapping=TextWrapping.Wrap,Foreground=Brushes.Salmon};
        var enter=new Button{Content="Entrar",Height=34,IsDefault=true};
        var panel=new StackPanel{Margin=new Thickness(24),Children={new TextBlock{Text="Mirandesk",FontSize=25,FontWeight=FontWeights.SemiBold},new TextBlock{Text="Use o código de acesso do seu workspace."},password,remember,enter,status}};
        dialog.Content=panel;WorkspaceApi? result=null;
        enter.Click+=async (_,_)=>{
            enter.IsEnabled=false;WorkspaceApi? candidate=null;
            try{
                candidate=new WorkspaceApi(Product,PrivateFlavor.Endpoint,password.Password.Trim(),false,false);await candidate.RequestAsync("session");
                if(remember.IsChecked==true){Directory.CreateDirectory(UiProfile);File.WriteAllBytes(SavedTokenPath,SecretStore.Encrypt(candidate.Token));}
                else if(File.Exists(SavedTokenPath))File.Delete(SavedTokenPath);
                result=candidate;candidate=null;dialog.DialogResult=true;
            }catch(Exception ex){status.Text=ex.Message;}finally{candidate?.Dispose();enter.IsEnabled=true;}
        };
        dialog.Loaded+=(_,_)=>password.Focus();dialog.ShowDialog();return result;
    }
#endif
    public static async Task CheckUpdatesAsync(Window owner,bool manual=true)
    {
        try{
            JsonObject? data;
#if MIRANDESK
            if(api==null)return;
            data=await api.RequestAsync("native_desktop_update");
#else
            using var c=new HttpClient(new SocketsHttpHandler{AllowAutoRedirect=false,ConnectTimeout=TimeSpan.FromSeconds(4)}){Timeout=TimeSpan.FromSeconds(8)};
            using var r=await c.GetAsync("https://raw.githubusercontent.com/erikemiranda/orbis/main/releases/native-latest.json");
            r.EnsureSuccessStatusCode();data=JsonNode.Parse(await r.Content.ReadAsStringAsync()) as JsonObject;
#endif
            if(data==null||data["schema"]?.GetValue<int>()!=1)throw new InvalidOperationException("Manifesto nativo indisponível");
            string version=data["versionName"]?.ToString()??"";
            int code=data["versionCode"]?.GetValue<int>()??0;
            const int current=2000001;
            if(code<=current){if(manual)MessageBox.Show(owner,"A edição nativa instalada está atualizada.",Product);return;}
            if(!System.Text.RegularExpressions.Regex.IsMatch(version,@"^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}(?:-preview\.[0-9]{1,3})?$"))throw new InvalidOperationException("Versão inválida");
            long size=data["bytes"]?.GetValue<long>()??0;string hash=data["sha256"]?.ToString()??"";
            if(size<1||size>300L*1024*1024||!System.Text.RegularExpressions.Regex.IsMatch(hash,@"^[0-9a-f]{64}$"))throw new InvalidOperationException("Pacote inválido");
            string filename=Product+"-Setup.exe";if(data["file"]?.ToString()!=filename)throw new InvalidOperationException("Nome do instalador inválido");
            if(!owner.IsLoaded)return;
            if(MessageBox.Show(owner,"Nova edição nativa "+version+" disponível. Baixar instalador verificado? Nenhuma instalação será iniciada automaticamente.",Product,MessageBoxButton.YesNo,MessageBoxImage.Information)!=MessageBoxResult.Yes)return;
            var picker=new Microsoft.Win32.SaveFileDialog{FileName=filename,Filter="Instalador Windows|*.exe",OverwritePrompt=true};
            if(picker.ShowDialog(owner)!=true)return;
            using var client=new HttpClient(new SocketsHttpHandler{AllowAutoRedirect=false,ConnectTimeout=TimeSpan.FromSeconds(8)}){Timeout=TimeSpan.FromMinutes(5)};
            Uri url;
#if MIRANDESK
            url=new Uri(api!.BaseUri,"api.php?action=native_desktop_exe");
#else
            url=new Uri("https://github.com/erikemiranda/orbis/releases/download/v"+version+"/"+filename);
            if(data["url"]?.ToString()!=url.AbsoluteUri)throw new InvalidOperationException("Endereço de atualização inválido");
#endif
            string dest=picker.FileName,temp=dest+".partial-"+Guid.NewGuid().ToString("N");
            try{
                HttpResponseMessage? response=null;
                for(int i=0;i<4;i++){
                    using var request=new HttpRequestMessage(HttpMethod.Get,url);
#if MIRANDESK
                    request.Headers.Authorization=new System.Net.Http.Headers.AuthenticationHeaderValue("Bearer",api!.Token);
#endif
                    response=await client.SendAsync(request,HttpCompletionOption.ResponseHeadersRead);
#if !MIRANDESK
                    if((int)response.StatusCode is >=300 and <400){
                        Uri? next=response.Headers.Location;response.Dispose();response=null;
                        if(next==null||!next.IsAbsoluteUri||next.Scheme!="https"||next.Port!=443||next.UserInfo.Length>0||next.Host is not ("release-assets.githubusercontent.com" or "objects.githubusercontent.com" or "github-releases.githubusercontent.com"))throw new InvalidOperationException("Redirecionamento recusado");
                        url=next;continue;
                    }
#endif
                    break;
                }
                using(response){
                    if(response==null)throw new IOException("Download indisponível.");
                    response.EnsureSuccessStatusCode();if(response.Content.Headers.ContentLength is long length&&length!=size)throw new IOException("Tamanho inválido.");
                    using var digest=IncrementalHash.CreateHash(HashAlgorithmName.SHA256);long received=0;
                    await using var stream=await response.Content.ReadAsStreamAsync();
                    await using(var file=new FileStream(temp,FileMode.CreateNew,FileAccess.Write,FileShare.None,131072,true)){
                        byte[] buffer=new byte[131072];int n;
                        while((n=await stream.ReadAsync(buffer))>0){received+=n;if(received>size)throw new IOException("Tamanho inválido.");digest.AppendData(buffer,0,n);await file.WriteAsync(buffer.AsMemory(0,n));}
                    }
                    if(received!=size||Convert.ToHexString(digest.GetHashAndReset()).ToLowerInvariant()!=hash)throw new IOException("Integridade do instalador divergente.");
                    File.Move(temp,dest,true);
                    MessageBox.Show(owner,"Instalador verificado e salvo em:\n"+dest+"\nSalve seu trabalho e execute o instalador quando estiver pronto.",Product);
                }
            }finally{if(File.Exists(temp))File.Delete(temp);}
        }catch(Exception ex){if(manual)MessageBox.Show(owner,"Não foi possível verificar ou baixar a atualização nativa. "+ex.Message,Product);}
    }
}
