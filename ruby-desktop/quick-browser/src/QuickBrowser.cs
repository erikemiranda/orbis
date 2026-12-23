using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Net;
using System.Runtime.InteropServices;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;
using static WorkspaceQuickBrowser.NetworkPolicy;

[assembly: System.Reflection.AssemblyTitle("Workspace Quick Browser")]
[assembly: System.Reflection.AssemblyDescription("Visualizador HTTPS privado e separado do workspace")]
[assembly: System.Reflection.AssemblyCompany("Erike Miranda")]
[assembly: System.Reflection.AssemblyVersion("1.0.0.0")]
namespace WorkspaceQuickBrowser {
    internal static class Program {
        [DllImport("user32.dll")] private static extern bool SetProcessDpiAwarenessContext(IntPtr value);
        [STAThread] private static void Main(string[] args) {
            // Only a product label is accepted. Never accept URLs, private
            // workspace paths, cookies, credentials, or debugging flags via argv.
            string brand = args.Length == 1 && args[0] == "Orbis" ? "Orbis" : "Mirandesk";
            string data = Path.Combine(Path.GetTempPath(), "WorkspaceQuickBrowser-" + Guid.NewGuid().ToString("N"));
            try {
                try { SetProcessDpiAwarenessContext(new IntPtr(-4)); } catch (EntryPointNotFoundException) {}
                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                using (var form = new BrowserForm(brand, data)) Application.Run(form);
            } catch (Exception) {
                MessageBox.Show("Não foi possível abrir o navegador. Verifique o Microsoft Edge WebView2 Runtime.", brand, MessageBoxButtons.OK, MessageBoxIcon.Warning);
            } finally {
                // Only the randomly created directory owned by this invocation.
                // No shared system browser profile or workspace directory is touched.
                for (int i=0; i<8; i++) {
                    try { if (Directory.Exists(data)) Directory.Delete(data, true); break; }
                    catch (IOException) { Thread.Sleep(300); }
                    catch (UnauthorizedAccessException) { Thread.Sleep(300); }
                }
            }
        }
    }

    internal sealed class BrowserForm : Form {
        private readonly string userData;
        private readonly WebView2 browser = new WebView2();
        private readonly TextBox address = new TextBox();
        private readonly Button back, forward, reload, go, stop;
        private readonly Label status = new Label();
        private readonly Label landing = new Label();
        private readonly Color foreground = Color.FromArgb(230,235,235);
        private readonly Color surface = Color.FromArgb(33,42,48);
        private readonly Color background = Color.FromArgb(22,29,34);
        private CoreWebView2Environment environment;
        private bool started, closing;
        private readonly Dictionary<string, Tuple<DateTime,Task<bool>>> dns = new Dictionary<string, Tuple<DateTime,Task<bool>>>(StringComparer.OrdinalIgnoreCase);

        internal BrowserForm(string brand, string data) {
            userData = data; Text = brand + " · Navegador rápido"; StartPosition = FormStartPosition.CenterScreen;
            Size = new Size(1050,720); MinimumSize = new Size(480,330);
            BackColor = background; ForeColor = foreground; Font = new Font("Segoe UI", 10f);
            var root = new TableLayoutPanel { Dock=DockStyle.Fill, RowCount=3, ColumnCount=1, Padding=Padding.Empty, Margin=Padding.Empty, BackColor=background };
            root.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,100));
            root.RowStyles.Add(new RowStyle(SizeType.Absolute,54));
            root.RowStyles.Add(new RowStyle(SizeType.Percent,100));
            root.RowStyles.Add(new RowStyle(SizeType.Absolute,34));
            var bar = new TableLayoutPanel { Dock=DockStyle.Fill, RowCount=1, ColumnCount=6, Padding=new Padding(8,8,8,8), Margin=Padding.Empty, BackColor=surface };
            foreach (int w in new [] {43,43,43,43}) bar.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute,w));
            bar.ColumnStyles.Add(new ColumnStyle(SizeType.Percent,100));
            bar.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute,65));
            bar.RowStyles.Add(new RowStyle(SizeType.Percent,100));
            back=CreateButton("←","Voltar",()=>{if(Ready && browser.CoreWebView2.CanGoBack) browser.CoreWebView2.GoBack();});
            forward=CreateButton("→","Avançar",()=>{if(Ready && browser.CoreWebView2.CanGoForward) browser.CoreWebView2.GoForward();});
            reload=CreateButton("↻","Recarregar",()=>{if(Ready) browser.CoreWebView2.Reload();});
            stop=CreateButton("×","Parar",()=>{if(Ready) browser.CoreWebView2.Stop();});
            go=CreateButton("Ir","Abrir endereço",OpenAddress);
            address.Dock=DockStyle.Fill; address.Margin=new Padding(5,4,5,4); address.Font=new Font("Segoe UI",11f); address.BackColor=background; address.ForeColor=foreground; address.BorderStyle=BorderStyle.FixedSingle;
            address.AccessibleName="Endereço HTTPS"; address.KeyDown += (s,e)=>{if(e.KeyCode==Keys.Enter){e.SuppressKeyPress=true;OpenAddress();}};
            bar.Controls.Add(back,0,0);bar.Controls.Add(forward,1,0);bar.Controls.Add(reload,2,0);bar.Controls.Add(stop,3,0);bar.Controls.Add(address,4,0);bar.Controls.Add(go,5,0);
            var center=new Panel { Dock=DockStyle.Fill, BackColor=background, Margin=Padding.Empty };
            browser.Dock=DockStyle.Fill; browser.Visible=false; browser.AllowExternalDrop=false;
            browser.DefaultBackgroundColor=background;
            landing.Dock=DockStyle.Fill; landing.TextAlign=ContentAlignment.MiddleCenter;landing.ForeColor=foreground;
            landing.Text="Consulta rápida e privada\n\nDigite um endereço público HTTPS para começar.\nSem acesso à sessão ou aos arquivos do workspace.";
            center.Controls.Add(browser);center.Controls.Add(landing);
            status.Dock=DockStyle.Fill; status.Padding=new Padding(13,6,6,4); status.TextAlign=ContentAlignment.MiddleLeft; status.ForeColor=foreground;
            status.Text="Carregando o mecanismo WebView2…";
            root.Controls.Add(bar,0,0);root.Controls.Add(center,0,1);root.Controls.Add(status,0,2);
            Controls.Add(root); KeyPreview=true; KeyDown+=HandleShortcut;
            Shown+=async (s,e)=>await InitializeBrowser();
            FormClosing+=(s,e)=>{closing=true;}; FormClosed+=(s,e)=>{try{browser.Dispose();}catch(ObjectDisposedException){}};
            UpdateButtons();
        }
        private bool Ready { get { return !closing && started && browser.CoreWebView2 != null; } }
        private Button CreateButton(string title,string name,Action run) {
            var b=new Button { Text=title, AccessibleName=name, Dock=DockStyle.Fill, Margin=new Padding(2), FlatStyle=FlatStyle.Flat,
                BackColor=surface, ForeColor=foreground, UseVisualStyleBackColor=false };
            b.FlatAppearance.BorderColor=Color.FromArgb(83,96,104);
            b.Click+=(s,e)=>{try{run();}catch(InvalidOperationException){ShowStatus("Navegador indisponível.");}};
            return b;
        }
        private void ShowStatus(string message) { if(!closing && !IsDisposed) status.Text=message; }

        private async Task InitializeBrowser() {
            try {
                var options=new CoreWebView2EnvironmentOptions();
                options.AllowSingleSignOnUsingOSPrimaryAccount=false;
                options.ExclusiveUserDataFolderAccess=true;
                environment=await CoreWebView2Environment.CreateAsync(null,userData,options);
                if(closing || IsDisposed) return;
                var opts=environment.CreateCoreWebView2ControllerOptions();
                opts.ProfileName="QuickPrivate"; opts.IsInPrivateModeEnabled=true;
                await browser.EnsureCoreWebView2Async(environment,opts);
                if(closing || IsDisposed) return;
                var core=browser.CoreWebView2;
                if (!core.Profile.IsInPrivateModeEnabled ||
                    !String.Equals(Path.GetFullPath(environment.UserDataFolder).TrimEnd('\\'),Path.GetFullPath(userData).TrimEnd('\\'),StringComparison.OrdinalIgnoreCase))
                    throw new InvalidOperationException("Perfil privado não confirmado.");
                var settings=core.Settings;
                settings.AreHostObjectsAllowed=false;
                settings.IsWebMessageEnabled=false;
                settings.AreDevToolsEnabled=false;
                settings.AreDefaultContextMenusEnabled=false;
                settings.AreDefaultScriptDialogsEnabled=false;
                settings.AreBrowserAcceleratorKeysEnabled=false;
                settings.IsStatusBarEnabled=false;
                settings.IsPasswordAutosaveEnabled=false;
                settings.IsGeneralAutofillEnabled=false;
                core.Profile.IsPasswordAutosaveEnabled=false;
                core.Profile.IsGeneralAutofillEnabled=false;
                core.PermissionRequested+=(s,e)=>{e.State=CoreWebView2PermissionState.Deny;e.Handled=true;e.SavesInProfile=false;};
                core.BasicAuthenticationRequested+=(s,e)=>{e.Cancel=true;};
                core.ClientCertificateRequested+=(s,e)=>{e.Cancel=true;e.Handled=true;};
                core.DownloadStarting+=(s,e)=>{e.Cancel=true;e.Handled=true;ShowStatus("Downloads bloqueados neste visualizador.");};
                core.LaunchingExternalUriScheme+=(s,e)=>{e.Cancel=true;ShowStatus("Aplicações externas bloqueadas.");};
                core.ServerCertificateErrorDetected+=(s,e)=>{e.Action=CoreWebView2ServerCertificateErrorAction.Cancel;ShowStatus("Certificado de segurança inválido.");};
                core.NavigationStarting+=NavigationStarting;
                core.FrameNavigationStarting+=(s,e)=>{ Uri uri; if (!IsPublicHttps(e.Uri,out uri) && e.Uri!="about:blank") e.Cancel=true;};
                core.NewWindowRequested+=(s,e)=>{
                    e.Handled=true; Uri uri;
                    if (Ready && e.IsUserInitiated && IsPublicHttps(e.Uri,out uri)) core.Navigate(uri.AbsoluteUri);
                    else ShowStatus("Janela externa bloqueada.");
                };
                core.AddWebResourceRequestedFilter("*",CoreWebView2WebResourceContext.All,CoreWebView2WebResourceRequestSourceKinds.All);
                core.WebResourceRequested+=ResourceRequested;
                core.NavigationCompleted+=(s,e)=>{
                    if(!Ready) return;
                    if(e.IsSuccess) { SyncAddress(); ShowStatus("Consulta privada · HTTPS público · downloads bloqueados");}
                    else ShowStatus("Página não carregada. Confira o endereço e a conexão.");
                    UpdateButtons();
                };
                core.HistoryChanged+=(s,e)=>{UpdateButtons();SyncAddress();};
                core.ProcessFailed+=(s,e)=>{ShowStatus("O mecanismo encontrou um problema. Feche e reabra o navegador.");};
                started=true;UpdateButtons();ShowStatus("Sessão isolada · somente consulta HTTPS");address.Focus();
            } catch (Exception) {
                started=false;
                if(!closing && !IsDisposed) {
                    browser.Visible=false;
                    landing.Text="Navegador indisponível\n\nInstale ou atualize o Microsoft Edge WebView2 Runtime oficial.\nNenhum navegador externo ou mecanismo antigo será aberto.";
                    ShowStatus("Não foi possível inicializar uma sessão privada.");
                    UpdateButtons();
                }
            }
        }
        private void HandleShortcut(object sender,KeyEventArgs e) {
            if(e.Control && e.KeyCode==Keys.L){address.Focus();address.SelectAll();e.SuppressKeyPress=true;}
            else if(e.KeyCode==Keys.F5){if(Ready)browser.CoreWebView2.Reload();e.SuppressKeyPress=true;}
            else if(e.Alt && e.KeyCode==Keys.Left){if(Ready&&browser.CoreWebView2.CanGoBack)browser.CoreWebView2.GoBack();e.SuppressKeyPress=true;}
            else if(e.Alt && e.KeyCode==Keys.Right){if(Ready&&browser.CoreWebView2.CanGoForward)browser.CoreWebView2.GoForward();e.SuppressKeyPress=true;}
        }
        private void OpenAddress() {
            if(!Ready) {ShowStatus("Aguarde o mecanismo de navegação.");return;}
            Uri uri;
            if(!TryAddress(address.Text,out uri)) {ShowStatus("Use um endereço público HTTPS, sem credenciais, por exemplo https://example.com.");return;}
            landing.Visible=false;browser.Visible=true;
            browser.CoreWebView2.Navigate(uri.AbsoluteUri);
            address.Text=uri.AbsoluteUri;browser.Focus();
        }
        private void NavigationStarting(object sender,CoreWebView2NavigationStartingEventArgs e) {
            Uri uri;
            if(e.Uri=="about:blank") return;
            if(!IsPublicHttps(e.Uri,out uri)) {e.Cancel=true;ShowStatus("Destino não permitido: somente HTTPS público.");return;}
            landing.Visible=false;browser.Visible=true;
            ShowStatus("Carregando "+uri.IdnHost+"…");
        }
        private void SyncAddress() {
            Uri u;
            if(Ready && !address.Focused && IsPublicHttps(browser.CoreWebView2.Source,out u)) address.Text=u.AbsoluteUri;
        }
        private void UpdateButtons() {
            bool ready=Ready;back.Enabled=ready&&browser.CoreWebView2.CanGoBack;forward.Enabled=ready&&browser.CoreWebView2.CanGoForward;
            go.Enabled=ready;reload.Enabled=ready;stop.Enabled=ready;
        }
        private Task<bool> ResolvePublic(string host) {
            Tuple<DateTime,Task<bool>> saved;
            if(dns.TryGetValue(host,out saved) && DateTime.UtcNow<saved.Item1) return saved.Item2;
            if(dns.Count>=1024) dns.Clear();
            var task=CheckResolution(host);
            dns[host]=Tuple.Create(DateTime.UtcNow.AddSeconds(15),task);
            return task;
        }
        private static async Task<bool> CheckResolution(string host) {
            try {
                var lookup=Dns.GetHostAddressesAsync(host);
                if(await Task.WhenAny(lookup,Task.Delay(2500))!=lookup) return false;
                var ips=await lookup;
                return ips.Length>0 && ips.All(IsPublicAddress);
            } catch (Exception) {return false;}
        }
        private async void ResourceRequested(object sender,CoreWebView2WebResourceRequestedEventArgs e) {
            // The event is filtered for documents, frames, service workers and
            // shared workers. Do not add authorization headers or a host bridge.
            Uri uri; var deferral=e.GetDeferral();
            try {
                bool permitted=IsSafeMethod(e.Request.Method) && IsPublicHttps(e.Request.Uri,out uri);
                if(permitted) permitted=await ResolvePublic(new Uri(e.Request.Uri).IdnHost);
                if(!permitted && !closing) e.Response=environment.CreateWebResourceResponse(null,403,"Blocked","Cache-Control: no-store\r\nContent-Type: text/plain\r\n");
            } catch(Exception) {
                if(!closing) try{e.Response=environment.CreateWebResourceResponse(null,403,"Blocked","Cache-Control: no-store\r\n");}catch(Exception){}
            } finally {try{deferral.Complete();}catch(Exception){}}
        }
    }
}
