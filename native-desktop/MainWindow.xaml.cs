using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text.Json.Nodes;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Threading;
using Microsoft.Win32;

namespace MirandaDesk.Native;

public partial class MainWindow : Window
{
    private readonly IWorkspaceApi api;
    private JsonObject session = new(), state = new();
    private JsonArray members = new();
    private string space = "", focused = "home", channel = "general";
    private bool busy, settingSpace, refreshing, editorDirty;
    private int actionDepth;
    private int revision = -1;
    private readonly DispatcherTimer timer = new() { Interval = TimeSpan.FromSeconds(4) };
    private readonly Dictionary<string, FrameworkElement> contents = new();
    private sealed class DockNode { public string? View; public DockNode? First, Second; public bool Horizontal; public double Ratio=.5; }
    private DockNode dock = new(){View="home"};
    private readonly (string Id,string Label)[] tools = {("home","⌂  Visão geral"),("notes","▤  Notas"),("tasks","☑  Tarefas"),("kanban","▥  Kanban"),("calendar","▦  Calendário"),("timeline","≋  Cronograma"),("chat","◫  Chat"),("files","▱  Arquivos"),("graph","◎  Rede de notas"),("boards","▧  Referências"),("team","◎  Equipes"),("manager","▥  Gestão"),("ai","◇  IA opcional")};
    private Brush panel = new SolidColorBrush(Color.FromRgb(41,48,57)), line = new SolidColorBrush(Color.FromRgb(69,81,91)), accent = new SolidColorBrush(Color.FromRgb(143,219,200));
    public MainWindow(IWorkspaceApi api)
    {
        this.api=api; InitializeComponent(); Title=api.Brand+" · "+api.Version; BrandText.Text=api.Brand;
        if (!api.IsOrbis) { ApplyNativeTheme("black"); FontFamily=new FontFamily(new Uri("pack://application:,,,/"), "./Assets/#JetBrains Mono"); }
        NewSpaceButton.Click+=async(_,_)=>await Run(NewSpace);
        SettingsButton.Click+=async(_,_)=>await Run(Settings);
        RefreshButton.Click+=async(_,_)=>await Run(()=>Refresh(true));
        SpacePicker.SelectionChanged+=async(_,_)=>{if(!settingSpace && SpacePicker.SelectedValue is string id && id!=space) await Run(()=>ChangeSpace(id));};
        ResetDockButton.Click+=(_,_)=>{if(!Discard())return;dock=new(){View=focused};contents.Clear();RenderDock();};
        RestoreUiPreference();Loaded+=async(_,_)=>{await Run(Initialize);await Run(FirstOpen);timer.Start();};
        timer.Tick+=async(_,_)=>{if(!busy&&!refreshing&&!editorDirty&&IsActive&&Keyboard.FocusedElement is not TextBox)await Run(()=>Refresh(false),false);};
        Closed+=(_,_)=>timer.Stop();
    }
    private string NativePrefsDir=>Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),api.Brand,"NativeUI");
    private void ApplyNativeTheme(string theme){
        bool black=theme=="black";Background=black?Brushes.Black:new SolidColorBrush(Color.FromRgb(32,37,43));
        panel=black?new SolidColorBrush(Color.FromRgb(12,12,12)):new SolidColorBrush(Color.FromRgb(41,48,57));
        line=black?new SolidColorBrush(Color.FromRgb(62,62,62)):new SolidColorBrush(Color.FromRgb(69,81,91));
        accent=black?Brushes.White:new SolidColorBrush(Color.FromRgb(143,219,200));Resources["Panel"]=panel;Resources["BorderBrush"]=line;Resources["Accent"]=accent;
        foreach(Type type in new[]{typeof(Button),typeof(TextBox),typeof(ListBox),typeof(ContextMenu),typeof(MenuItem)}){var original=Resources[type] as Style;var style=new Style(type,original);style.Setters.Add(new Setter(Control.BackgroundProperty,panel));style.Setters.Add(new Setter(Control.BorderBrushProperty,line));Resources[type]=style;}
    }
    private void SaveUiPreference(string theme){try{Directory.CreateDirectory(NativePrefsDir);File.WriteAllText(Path.Combine(NativePrefsDir,"appearance.txt"),theme);}catch{}}
    private void RestoreUiPreference(){try{var value=File.ReadAllText(Path.Combine(NativePrefsDir,"appearance.txt"));if(value is "black" or "graphite")ApplyNativeTheme(value);}catch{}}
    private bool setupStarted;
    private async Task FirstOpen(){
        if(setupStarted)return;setupStarted=true;
        if(api.IsOrbis&&session["profile"] is JsonObject &&string.IsNullOrWhiteSpace(Str(session["profile"],"name")))await EditProfile();
        if(!api.IsLocalHost||!api.IsOrbis||!IsOwner)return;
        string marker=Path.Combine(NativePrefsDir,"storage-choice.txt");if(File.Exists(marker))return;
        JsonObject info;try{info=await api.LocalAsync("/orbis/storage");}catch{return;}
        if(Bool(info,"external")){Directory.CreateDirectory(NativePrefsDir);File.WriteAllText(marker,"chosen");return;}
        var answer=MessageBox.Show(this,"Onde deseja salvar os dados do Orbis?\n\nPasta padrão:\n"+Str(info,"path")+"\n\nSim: manter esta pasta. Não: escolher outra pasta. Cancelar: decidir depois.",api.Brand,MessageBoxButton.YesNoCancel,MessageBoxImage.Question);
        if(answer==MessageBoxResult.Yes){Directory.CreateDirectory(NativePrefsDir);File.WriteAllText(marker,"chosen");}
        else if(answer==MessageBoxResult.No){var path=Form("Pasta central",("Pasta existente e vazia",""));if(path!=null&&!string.IsNullOrWhiteSpace(path[0])&&Confirm("Copiar e verificar os dados nesta pasta? Os originais serão mantidos e o Orbis precisa reiniciar.")){await api.LocalAsync("/orbis/storage",new(){["folder"]=path[0],["confirm"]=true});Directory.CreateDirectory(NativePrefsDir);File.WriteAllText(marker,"chosen");MessageBox.Show(this,"Migração concluída. Reabra o Orbis.");Application.Current.Shutdown();}}
    }
    private static string Str(JsonNode? n,string key,string fallback="") { try{return n?[key]?.GetValue<string>()??fallback;}catch{return n?[key]?.ToString()??fallback;} }
    private static int Int(JsonNode? n,string key,int fallback=0) {try{return n?[key]?.GetValue<int>()??fallback;}catch{return fallback;}}
    private static double Num(JsonNode? n,string key,double fallback=0) {try{return n?[key]?.GetValue<double>()??fallback;}catch{return double.TryParse(n?[key]?.ToString(),NumberStyles.Float,CultureInfo.InvariantCulture,out var v)?v:fallback;}}
    private static bool Bool(JsonNode? n,string key,bool fallback=false){try{return n?[key]?.GetValue<bool>()??fallback;}catch{return fallback;}}
    private static JsonObject Copy(JsonNode? n)=>n?.DeepClone() as JsonObject??new();
    private static JsonArray Arr(JsonNode? n,string key)=>n?[key] as JsonArray??new();
    private static IEnumerable<JsonObject> Objects(JsonArray a)=>a.OfType<JsonObject>();
    private IEnumerable<JsonObject> Rows(string key,bool trash=false)=>Objects(Arr(state,key)).Where(n=>trash?!string.IsNullOrEmpty(Str(n,"deletedAt")):string.IsNullOrEmpty(Str(n,"deletedAt")));
    private JsonObject? Find(string key,string id)=>Objects(Arr(state,key)).FirstOrDefault(n=>Str(n,"id")==id);
    private static JsonArray Strings(IEnumerable<string> ids)=>new(ids.Select(x=>(JsonNode?)JsonValue.Create(x)).ToArray());
    private static string Id()=>Guid.NewGuid().ToString("N");
    private bool IsOwner=>Str(session,"role")=="owner";
    private bool Write=>Str(session,"role") is "owner" or "write";
    private bool Allowed(string view)=>view!="manager"||IsOwner;
    private static string Size(double bytes)=>bytes>=1073741824?$"{bytes/1073741824:0.0} GiB":bytes>=1048576?$"{bytes/1048576:0.0} MiB":$"{bytes/1024:0.0} KiB";
    private void Status(string text)=>StatusText.Text=text;
    private async Task Run(Func<Task> action,bool show=true){actionDepth++;busy=true;try{await action();}catch(Exception e){SyncText.Text="Não sincronizado";Status(e.Message);if(show)MessageBox.Show(this,e.Message,api.Brand,MessageBoxButton.OK,MessageBoxImage.Warning);}finally{actionDepth--;busy=actionDepth>0;}}
    private bool Confirm(string message)=>MessageBox.Show(this,message,api.Brand,MessageBoxButton.YesNo,MessageBoxImage.Question)==MessageBoxResult.Yes;
    private bool Discard(){if(!editorDirty)return true;if(!Confirm("Há uma nota não salva. Descartar as alterações?"))return false;editorDirty=false;return true;}
    private async Task Initialize(){
        session=await api.RequestAsync("session"); members=new(); NewSpaceButton.IsEnabled=IsOwner;
        var profile=session["profile"];ProfileText.Text=Str(profile,"name","Meu perfil");
        BuildNavigation();var spaces=Objects(Arr(session,"spaces")).Select(n=>new Choice(Str(n,"id"),Str(n,"name"))).ToList();
        settingSpace=true;SpacePicker.ItemsSource=spaces;SpacePicker.SelectedIndex=spaces.Count>0?0:-1;settingSpace=false;
        if(spaces.Count>0)await ChangeSpace(spaces[0].Id);else RenderDock();
        Status("Sessão conectada · "+Str(session,"role"));
    }
    private async Task ChangeSpace(string id){
        if(!Discard()){settingSpace=true;SpacePicker.SelectedValue=space;settingSpace=false;return;}
        space=id;channel="general";folder="";noteSelected="";boardSelected="";revision=-1;state=new();contents.Clear();
        HeaderText.Text=Objects(Arr(session,"spaces")).FirstOrDefault(x=>Str(x,"id")==id)?["name"]?.ToString()??api.Brand;
        await Refresh(true);
    }
    private async Task Refresh(bool force){
        if(string.IsNullOrEmpty(space)){RenderDock();return;} if(refreshing)return;refreshing=true;
        try{var next=await api.RequestAsync("state",space);int rev=Int(next,"revision",-1);
            if(force||rev!=revision){state=next;revision=rev;try{members=Arr(await api.RequestAsync("team_members",space),"members");}catch{members=new();}
                if(!editorDirty){contents.Clear();RenderDock();}}
            SyncText.Text="● Sincronizado";StorageText.Text=Size(Num(session["storage"],"usedBytes"))+" em uso";
        }finally{refreshing=false;}
    }
    private async Task Mutate(string entity,JsonObject item,string op="upsert"){await api.RequestAsync("mutate",space,new(){["entity"]=entity,["op"]=op,["item"]=item});editorDirty=false;await Refresh(true);}
    private async Task SaveTask(JsonObject item,string oldStatus=""){if(Str(item,"status")=="done"&&oldStatus!="done")await api.RequestAsync("task_complete",space,new(){["id"]=Str(item,"id"),["item"]=item});else await api.RequestAsync("mutate",space,new(){["entity"]="task",["op"]="upsert",["item"]=item});await Refresh(true);}
    private async Task NewSpace(){var result=Form("Criar espaço",("Nome",""),("Tipo (personal / work / project / team)","project"));if(result==null)return;await api.RequestAsync("space_create",null,new(){["name"]=result[0],["kind"]=result[1]});await Initialize();}
    private record Choice(string Id,string Label);
    private string Label(string id)=>tools.FirstOrDefault(x=>x.Id==id).Label??id;
    private Button Button(string title,Func<Task> action,bool enabled=true){var b=new Button{Content=title,IsEnabled=enabled};b.Click+=async(_,_)=>await Run(action);return b;}
    private Button Action(string title,Action action,bool enabled=true){var b=new Button{Content=title,IsEnabled=enabled};b.Click+=(_,_)=>action();return b;}
    private TextBlock Text(string value,double size=13,bool bold=false)=>new(){Text=value,FontSize=size,FontWeight=bold?FontWeights.SemiBold:FontWeights.Normal,Margin=new Thickness(4),TextWrapping=TextWrapping.Wrap};
    private StackPanel Stack(params UIElement[] children){var p=new StackPanel();foreach(var child in children)p.Children.Add(child);return p;}
    private WrapPanel Bar(params UIElement[] children){var p=new WrapPanel(){Margin=new Thickness(0,4,0,8)};foreach(var child in children)p.Children.Add(child);return p;}
    private Border Card(UIElement child)=>new(){Child=child,Background=panel,BorderBrush=line,BorderThickness=new Thickness(1),CornerRadius=new CornerRadius(5),Padding=new Thickness(10),Margin=new Thickness(3)};
    private ScrollViewer Scroll(UIElement child)=>new(){Content=child,VerticalScrollBarVisibility=ScrollBarVisibility.Auto,HorizontalScrollBarVisibility=ScrollBarVisibility.Disabled};
    private void BuildNavigation(){Navigation.Children.Clear();foreach(var t in tools.Where(x=>Allowed(x.Id))){var b=Action(t.Label,()=>Navigate(t.Id));b.HorizontalContentAlignment=HorizontalAlignment.Left;b.Margin=new Thickness(1,2,1,2);b.Tag=t.Id;Point start=new();b.PreviewMouseLeftButtonDown+=(_,e)=>start=e.GetPosition(b);b.PreviewMouseMove+=(_,e)=>{if(e.LeftButton==MouseButtonState.Pressed&&Math.Abs(e.GetPosition(b).X-start.X)+Math.Abs(e.GetPosition(b).Y-start.Y)>7)DragDrop.DoDragDrop(b,new DataObject("WorkspaceTool",t.Id),DragDropEffects.Move);};Navigation.Children.Add(b);}}
    private IEnumerable<DockNode> Leaves(DockNode n){if(n.View!=null){yield return n;yield break;}foreach(var x in Leaves(n.First!))yield return x;foreach(var x in Leaves(n.Second!))yield return x;}
    private DockNode Remove(DockNode n,DockNode target){if(n.First==target)return n.Second!;if(n.Second==target)return n.First!;if(n.First!=null)n.First=Remove(n.First,target);if(n.Second!=null)n.Second=Remove(n.Second,target);return n;}
    private void Navigate(string view){if(!Allowed(view))return;var found=Leaves(dock).FirstOrDefault(x=>x.View==view);if(found!=null){focused=view;Status(Label(view));return;}if(!Discard())return;var current=Leaves(dock).FirstOrDefault(x=>x.View==focused)??Leaves(dock).First();contents.Remove(current.View!);current.View=view;focused=view;RenderDock();}
    private void Split(DockNode target,string view,string side){if(!Allowed(view)||target.View==view||Leaves(dock).Any(x=>x.View==view))return;if(Leaves(dock).Count()>=4){Status("Máximo de quatro painéis.");return;}string old=target.View!;target.View=null;target.Horizontal=side is "left" or "right";bool first=side is "left" or "top";target.First=new(){View=first?view:old};target.Second=new(){View=first?old:view};focused=view;RenderDock();}
    private void RenderDock(){DockRoot.Children.Clear();DockRoot.Children.Add(BuildNode(dock));}
    private FrameworkElement BuildNode(DockNode n){
        if(n.View==null){var g=new Grid();var split=new GridSplitter{Background=line,ShowsPreview=true,ResizeBehavior=GridResizeBehavior.PreviousAndNext};
          if(n.Horizontal){g.ColumnDefinitions.Add(new(){Width=new GridLength(n.Ratio,GridUnitType.Star),MinWidth=130});g.ColumnDefinitions.Add(new(){Width=new GridLength(6)});g.ColumnDefinitions.Add(new(){Width=new GridLength(1-n.Ratio,GridUnitType.Star),MinWidth=130});split.HorizontalAlignment=HorizontalAlignment.Stretch;split.VerticalAlignment=VerticalAlignment.Stretch;Grid.SetColumn(split,1);var a=BuildNode(n.First!);var b=BuildNode(n.Second!);Grid.SetColumn(b,2);g.Children.Add(a);g.Children.Add(split);g.Children.Add(b);}
          else{g.RowDefinitions.Add(new(){Height=new GridLength(n.Ratio,GridUnitType.Star),MinHeight=100});g.RowDefinitions.Add(new(){Height=new GridLength(6)});g.RowDefinitions.Add(new(){Height=new GridLength(1-n.Ratio,GridUnitType.Star),MinHeight=100});split.HorizontalAlignment=HorizontalAlignment.Stretch;split.VerticalAlignment=VerticalAlignment.Stretch;Grid.SetRow(split,1);var a=BuildNode(n.First!);var b=BuildNode(n.Second!);Grid.SetRow(b,2);g.Children.Add(a);g.Children.Add(split);g.Children.Add(b);}split.DragCompleted+=(_,_)=>{var total=n.Horizontal?g.ColumnDefinitions[0].ActualWidth+g.ColumnDefinitions[2].ActualWidth:g.RowDefinitions[0].ActualHeight+g.RowDefinitions[2].ActualHeight;if(total>0)n.Ratio=Math.Clamp((n.Horizontal?g.ColumnDefinitions[0].ActualWidth:g.RowDefinitions[0].ActualHeight)/total,.1,.9);};return g;}
        var v=n.View;var border=new Border{BorderBrush=line,BorderThickness=new Thickness(1),CornerRadius=new CornerRadius(5),Margin=new Thickness(2),AllowDrop=true};
        border.DragOver+=(_,e)=>{e.Effects=e.Data.GetDataPresent("WorkspaceTool")?DragDropEffects.Move:DragDropEffects.None;e.Handled=e.Effects!=DragDropEffects.None;};
        border.Drop+=(_,e)=>{if(e.Data.GetData("WorkspaceTool") is not string tool)return;Point pt=e.GetPosition(border);double x=pt.X/Math.Max(1,border.ActualWidth),y=pt.Y/Math.Max(1,border.ActualHeight);var side=new[]{(x,"left"),(1-x,"right"),(y,"top"),(1-y,"bottom")}.OrderBy(z=>z.Item1).First().Item2;Split(n,tool,side);e.Handled=true;};
        var dp=new DockPanel();var h=new DockPanel{Background=panel,Height=36};DockPanel.SetDock(h,Dock.Top);
        var close=Action("×",()=>{if(Leaves(dock).Count()>1&&Discard()){dock=Remove(dock,n);contents.Remove(v);focused=Leaves(dock).First().View!;RenderDock();}},Leaves(dock).Count()>1);DockPanel.SetDock(close,Dock.Right);h.Children.Add(close);
        var add=new Button{Content="＋"};DockPanel.SetDock(add,Dock.Right);h.Children.Add(add);var cm=new ContextMenu();foreach(var t in tools.Where(t=>Allowed(t.Id)&&!Leaves(dock).Any(x=>x.View==t.Id))){var mi=new MenuItem{Header=t.Label};foreach(var side in new[]{"left","right","top","bottom"}){var item=new MenuItem{Header=side switch{"left"=>"À esquerda","right"=>"À direita","top"=>"Acima",_=>"Abaixo"}};item.Click+=(_,_)=>Split(n,t.Id,side);mi.Items.Add(item);}cm.Items.Add(mi);}add.ContextMenu=cm;add.Click+=(_,_)=>cm.IsOpen=true;h.Children.Add(Text(Label(v),13,true));dp.Children.Add(h);
        if(!contents.TryGetValue(v,out var body)){body=BuildView(v);contents[v]=body;}if(body.Parent is DockPanel previous)previous.Children.Remove(body);dp.Children.Add(body);border.Child=dp;border.PreviewMouseDown+=(_,_)=>focused=v;return border;
    }
    private FrameworkElement BuildView(string v){if(string.IsNullOrEmpty(space))return Scroll(Stack(Text("Crie ou selecione um espaço.",20,true),Button("Criar espaço",NewSpace,IsOwner)));return v switch{"home"=>Home(),"notes"=>Notes(),"tasks"=>Tasks(),"kanban"=>Kanban(),"calendar"=>Calendar(),"timeline"=>Timeline(),"chat"=>Chat(),"files"=>Files(),"graph"=>Graph(),"boards"=>Boards(),"team"=>Team(),"manager"=>Manager(),"ai"=>AI(),_=>Home()};}
    private string[]? Form(string title,params (string Label,string Value)[] fields){var w=new Window{Title=title,Owner=this,Width=520,SizeToContent=SizeToContent.Height,MaxHeight=Math.Max(400,ActualHeight-80),WindowStartupLocation=WindowStartupLocation.CenterOwner,Background=Background,Foreground=Foreground};var p=new StackPanel{Margin=new Thickness(20)};var boxes=new List<TextBox>();foreach(var f in fields){p.Children.Add(Text(f.Label));var box=new TextBox{Text=f.Value,AcceptsReturn=f.Label.Contains("Descrição")||f.Label.Contains("Texto"),MinHeight=f.Label.Contains("Descrição")?70:28};boxes.Add(box);p.Children.Add(box);}var ok=new Button{Content="Salvar",IsDefault=true,MinWidth=95};var cancel=new Button{Content="Cancelar",IsCancel=true};ok.Click+=(_,_)=>w.DialogResult=true;p.Children.Add(Bar(cancel,ok));w.Resources.MergedDictionaries.Add(Resources);w.Content=Scroll(p);return w.ShowDialog()==true?boxes.Select(x=>x.Text).ToArray():null;}
    private FrameworkElement Home(){var p=Stack(Text("Seu espaço de trabalho.",26,true),Text("Notas, tarefas, calendário e arquivos em um único espaço."));var tiles=new WrapPanel();foreach(var x in new[]{("tasks","Tarefas",Rows("tasks").Count()),("notes","Notas",Rows("notes").Count()),("calendar","Eventos",Rows("events").Count()),("files","Arquivos",Rows("files").Count()),("chat","Mensagens",Rows("messages").Count()),("boards","Referências",Rows("boards").Count())}){var b=Action(x.Item2+"\n"+x.Item3,()=>Navigate(x.Item1));b.MinWidth=125;b.MinHeight=90;tiles.Children.Add(b);}p.Children.Add(tiles);p.Children.Add(Text("Tarefas abertas",17,true));foreach(var t in Rows("tasks").Where(t=>Str(t,"status")!="done").Take(12))p.Children.Add(TaskCard(t));return Scroll(p);}
}
