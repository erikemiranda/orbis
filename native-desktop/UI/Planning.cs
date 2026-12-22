using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text.Json.Nodes;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Shapes;
namespace MirandaDesk.Native;
public partial class MainWindow
{
    private string noteSelected="", boardSelected="";
    private DateTime calendarMonth=new(DateTime.Today.Year,DateTime.Today.Month,1);
    private static string StatusName(string s)=>s switch{"doing"=>"Em andamento","done"=>"Concluído",_=>"A fazer"};
    private IEnumerable<JsonObject> Columns(){var rows=Objects(Arr(state,"kanbanColumns")).ToArray();return rows.Length>0?rows:new[]{new JsonObject{["id"]="todo",["kind"]="todo",["title"]="A fazer"},new JsonObject{["id"]="doing",["kind"]="doing",["title"]="Em andamento"},new JsonObject{["id"]="done",["kind"]="done",["title"]="Concluído"}};}
    private JsonObject ColumnFor(JsonObject task)=>Columns().FirstOrDefault(c=>Str(c,"id")==Str(task,"kanbanColumnId"))??Columns().FirstOrDefault(c=>Str(c,"id")==Str(task,"status"))??Columns().FirstOrDefault(c=>Str(c,"kind")==Str(task,"status"))??Columns().First();
    private JsonObject DefaultColumn(string kind)=>Columns().FirstOrDefault(c=>Str(c,"id")==kind&&Str(c,"kind")==kind)??Columns().First(c=>Str(c,"kind")==kind);
    private string MemberName(string id)=>Objects(members).FirstOrDefault(m=>Str(m,"id")==id)?["name"]?.ToString()??"Sem responsável";
    private FrameworkElement Notes(){
        var p=new DockPanel{Margin=new Thickness(10)};var top=Stack(Text("Notas",23,true),Bar(Button("＋ Nova nota",async()=>{var f=Form("Nova nota",("Título",""));if(f==null)return;noteSelected=Id();await Mutate("note",new(){["id"]=noteSelected,["title"]=f[0],["body"]="",["links"]=new JsonArray()});},Write)));
        DockPanel.SetDock(top,Dock.Top);p.Children.Add(top);
        var grid=new Grid();grid.ColumnDefinitions.Add(new(){Width=new GridLength(175)});grid.ColumnDefinitions.Add(new(){Width=new GridLength(5)});grid.ColumnDefinitions.Add(new(){Width=new GridLength(1,GridUnitType.Star)});var notes=Rows("notes").ToArray();
        var list=new ListBox{ItemsSource=notes.Select(n=>new Choice(Str(n,"id"),Str(n,"title","Sem título"))).ToArray(),DisplayMemberPath="Label",SelectedValuePath="Id"};
        if(!notes.Any(n=>Str(n,"id")==noteSelected))noteSelected=notes.FirstOrDefault()?["id"]?.ToString()??"";
        list.SelectedValue=noteSelected;grid.Children.Add(list);var splitter=new GridSplitter{Background=line,HorizontalAlignment=HorizontalAlignment.Stretch,VerticalAlignment=VerticalAlignment.Stretch,Width=5};Grid.SetColumn(splitter,1);grid.Children.Add(splitter);
        var editor=new DockPanel{Margin=new Thickness(8,0,0,0)};Grid.SetColumn(editor,2);grid.Children.Add(editor);
        void Draw(){
            editor.Children.Clear();var n=Find("notes",noteSelected);if(n==null){editor.Children.Add(Text("Escolha ou crie uma nota."));return;}
            var title=new TextBox{Text=Str(n,"title"),IsReadOnly=!Write,FontSize=20};var body=new TextBox{Text=Str(n,"body"),AcceptsReturn=true,AcceptsTab=true,IsReadOnly=!Write,FontFamily=new FontFamily("JetBrains Mono, Consolas"),TextWrapping=TextWrapping.Wrap,VerticalScrollBarVisibility=ScrollBarVisibility.Auto};
            title.TextChanged+=(_,_)=>editorDirty=true;body.TextChanged+=(_,_)=>editorDirty=true;
            var save=Button("Salvar",async()=>{var item=Copy(n);item["title"]=title.Text;item["body"]=body.Text;await Mutate("note",item);Status("Nota salva.");},Write);
            var link=Button("Conectar nota",async()=>{var other=Rows("notes").Where(x=>Str(x,"id")!=noteSelected).ToArray();if(other.Length==0)return;var picked=Choose("Conectar nota",other.Select(x=>new Choice(Str(x,"id"),Str(x,"title"))));if(picked==null)return;var item=Copy(n);item["title"]=title.Text;item["body"]=body.Text;item["links"]=Strings(Arr(n,"links").Select(x=>x?.ToString()??"").Append(picked).Distinct());await Mutate("note",item);},Write);
            var del=Button("Lixeira",async()=>{if(Confirm("Mover esta nota à lixeira?"))await Mutate("note",new(){["id"]=noteSelected},"delete");},Write);
            var header=Stack(title,Bar(save,link,del));DockPanel.SetDock(header,Dock.Top);editor.Children.Add(header);editor.Children.Add(body);
        }
        list.SelectionChanged+=(_,_)=>{if(list.SelectedValue is string id&&id!=noteSelected&&Discard()){noteSelected=id;Draw();}};
        Draw();p.Children.Add(grid);return p;
    }
    private string? Choose(string title,IEnumerable<Choice> choices,string selected=""){
        var w=new Window{Title=title,Owner=this,Width=440,SizeToContent=SizeToContent.Height,MaxHeight=500,WindowStartupLocation=WindowStartupLocation.CenterOwner,Background=Background,Foreground=Foreground};
        var combo=new ComboBox{ItemsSource=choices.ToArray(),DisplayMemberPath="Label",SelectedValuePath="Id",SelectedValue=selected};if(combo.SelectedIndex<0)combo.SelectedIndex=0;
        var ok=new Button{Content="Confirmar",IsDefault=true};ok.Click+=(_,_)=>w.DialogResult=true;var p=Stack(Text(title,17,true),combo,Bar(new Button{Content="Cancelar",IsCancel=true},ok));p.Margin=new Thickness(15);w.Resources.MergedDictionaries.Add(Resources);w.Content=p;return w.ShowDialog()==true?combo.SelectedValue as string:null;
    }
    private FrameworkElement TaskCard(JsonObject t){
        var p=Stack(Text(Str(t,"title","Sem título"),15,true),Text(string.Join(" · ",new[]{StatusName(Str(t,"status")),Str(t,"priority"),Str(t,"dueDate"),Str(t,"assigneeName")}.Where(x=>!string.IsNullOrEmpty(x)))));
        var b=Bar(Button("Editar",()=>EditTask(t)),Button(Str(t,"status")=="done"?"Reabrir":"Concluir",async()=>{var item=Copy(t);string status=Str(t,"status")=="done"?"todo":"done";item["status"]=status;if(api.IsOrbis)item["kanbanColumnId"]=Str(DefaultColumn(status),"id");await SaveTask(item,Str(t,"status"));},Write));
        p.Children.Add(b);return Card(p);
    }
    private FrameworkElement Tasks(){var p=Stack(Text("Tarefas",24,true),Bar(Button("＋ Nova tarefa",()=>EditTask(null),Write)));foreach(var t in Rows("tasks").OrderBy(t=>Str(t,"dueDate","9999")))p.Children.Add(TaskCard(t));if(!Rows("tasks").Any())p.Children.Add(Text("Nenhuma tarefa. Crie a primeira."));return Scroll(p);}
    private async Task EditTask(JsonObject? task,string? column=null){
        var t=Copy(task);var original=Str(t,"status","todo");var cols=Columns().ToArray();var initial=column??Str(ColumnFor(t),"id");
        var w=new Window{Title=task==null?"Nova tarefa":"Editar tarefa",Owner=this,Width=540,MaxHeight=ActualHeight-40,SizeToContent=SizeToContent.Height,WindowStartupLocation=WindowStartupLocation.CenterOwner,Background=Background,Foreground=Foreground};
        var p=new StackPanel{Margin=new Thickness(17)};
        var title=new TextBox{Text=Str(t,"title"),IsReadOnly=!Write};var desc=new TextBox{Text=Str(t,"description"),AcceptsReturn=true,MinHeight=75,TextWrapping=TextWrapping.Wrap,IsReadOnly=!Write};
        ComboBox Combo(IEnumerable<Choice> items,string selected){var q=new ComboBox{ItemsSource=items.ToArray(),DisplayMemberPath="Label",SelectedValuePath="Id",SelectedValue=selected,IsEnabled=Write};if(q.SelectedIndex<0)q.SelectedIndex=0;return q;}
        var stage=Combo(cols.Select(c=>new Choice(Str(c,"id"),Str(c,"title"))),initial);var priority=Combo(new[]{new Choice("low","Baixa"),new Choice("normal","Normal"),new Choice("high","Alta")},Str(t,"priority","normal"));
        var start=new DatePicker{SelectedDate=DateTime.TryParse(Str(t,"startDate"),out var startVal)?startVal:null,IsEnabled=Write};var due=new DatePicker{SelectedDate=DateTime.TryParse(Str(t,"dueDate"),out var dueVal)?dueVal:null,IsEnabled=Write};
        var startTime=new TextBox{Text=Str(t,"startTime")};var dueTime=new TextBox{Text=Str(t,"dueTime")};
        var assign=Combo(new[]{new Choice("","Sem responsável")}.Concat(Objects(members).Where(m=>Bool(m,"active",true)&&Str(m,"role") is "owner" or "write").Select(m=>new Choice(Str(m,"id"),Str(m,"name")))),Str(t,"assigneeId"));
        var recurrence=Combo(new[]{new Choice("none","Não repetir"),new Choice("daily","Diariamente"),new Choice("weekly","Semanalmente"),new Choice("monthly","Mensalmente")},Str(t,"recurrence","none"));
        var project=new TextBox{Text=Str(t,"project")};var note=Combo(new[]{new Choice("","Sem nota")}.Concat(Rows("notes").Select(n=>new Choice(Str(n,"id"),Str(n,"title")))),Str(t,"noteId"));
        foreach(var pair in new (string,UIElement)[]{("Título",title),("Descrição",desc),("Coluna do Kanban",stage),("Prioridade",priority),("Início",start),("Horário início HH:mm",startTime),("Prazo",due),("Horário prazo HH:mm",dueTime),("Projeto",project),("Recorrência",recurrence),("Nota relacionada",note),("Responsável",assign)}){p.Children.Add(Text(pair.Item1));p.Children.Add(pair.Item2);}
        var save=new Button{Content="Salvar",IsEnabled=Write,IsDefault=true};save.Click+=(_,_)=>{if(string.IsNullOrWhiteSpace(title.Text)){MessageBox.Show(w,"Informe o título.");return;}w.DialogResult=true;};p.Children.Add(Bar(new Button{Content="Fechar",IsCancel=true},save));
        if(task!=null&&Write){var remove=new Button{Content="Mover à lixeira"};remove.Click+=(_,_)=>{if(Confirm("Mover esta tarefa à lixeira?")){w.Tag="delete";w.DialogResult=true;}};p.Children.Add(remove);}
        w.Resources.MergedDictionaries.Add(Resources);w.Content=Scroll(p);if(w.ShowDialog()!=true)return;if(w.Tag as string=="delete"){await Mutate("task",new(){["id"]=Str(t,"id")},"delete");return;}
        var c=cols.First(x=>Str(x,"id")==(string)stage.SelectedValue);t["id"]=Str(t,"id",Id());t["title"]=title.Text.Trim();t["description"]=desc.Text;t["status"]=Str(c,"kind");if(api.IsOrbis)t["kanbanColumnId"]=Str(c,"id");t["priority"]=priority.SelectedValue?.ToString()??"normal";t["startDate"]=start.SelectedDate?.ToString("yyyy-MM-dd")??"";t["dueDate"]=due.SelectedDate?.ToString("yyyy-MM-dd")??"";t["startTime"]=startTime.Text.Trim();t["dueTime"]=dueTime.Text.Trim();t["project"]=project.Text.Trim();t["recurrence"]=recurrence.SelectedValue?.ToString()??"none";t["noteId"]=note.SelectedValue?.ToString()??"";if(api.IsOrbis)t["assigneeId"]=assign.SelectedValue?.ToString()??"";await SaveTask(t,original);
    }
    private FrameworkElement Kanban(){
        var p=new DockPanel();var head=Stack(Text("Kanban",23,true),Bar(Button("＋ Cartão",()=>EditTask(null),Write),Button("Configurar colunas",ConfigureColumns,api.IsOrbis&&IsOwner)));DockPanel.SetDock(head,Dock.Top);p.Children.Add(head);
        var cols=new StackPanel{Orientation=Orientation.Horizontal};foreach(var c in Columns()){string cid=Str(c,"id");var column=Stack(Text(Str(c,"title"),16,true),Text(StatusName(Str(c,"kind")),10),Button("＋ Cartão",()=>EditTask(null,cid),Write));
            var box=Card(column);box.Width=235;box.AllowDrop=Write;box.DragOver+=(_,e)=>{if(e.Data.GetDataPresent("WorkspaceTask")){e.Effects=DragDropEffects.Move;e.Handled=true;}};box.Drop+=async(_,e)=>{if(e.Data.GetData("WorkspaceTask") is string taskId){var t=Find("tasks",taskId);if(t!=null)await Run(async()=>{var item=Copy(t);item["status"]=Str(c,"kind");if(api.IsOrbis)item["kanbanColumnId"]=cid;await SaveTask(item,Str(t,"status"));});}};
            foreach(var t in Rows("tasks").Where(t=>Str(ColumnFor(t),"id")==cid)){var card=TaskCard(t);Point start=new();card.PreviewMouseLeftButtonDown+=(_,e)=>start=e.GetPosition(card);card.PreviewMouseMove+=(_,e)=>{if(Write&&e.LeftButton==MouseButtonState.Pressed&&(e.GetPosition(card)-start).Length>8)DragDrop.DoDragDrop(card,new DataObject("WorkspaceTask",Str(t,"id")),DragDropEffects.Move);};column.Children.Add(card);}cols.Children.Add(box);}
        p.Children.Add(new ScrollViewer{Content=cols,HorizontalScrollBarVisibility=ScrollBarVisibility.Auto,VerticalScrollBarVisibility=ScrollBarVisibility.Auto});return p;
    }
    private async Task ConfigureColumns(){
        var original=Columns().Select(x=>Copy(x)).ToList();var cols=original.Select(Copy).ToList();var moves=new JsonObject();
        var w=new Window{Title="Configurar colunas",Owner=this,Width=520,Height=600,WindowStartupLocation=WindowStartupLocation.CenterOwner,Background=Background,Foreground=Foreground};
        var list=new StackPanel{Margin=new Thickness(12)};var panelRoot=new DockPanel();var footer=Bar(new Button{Content="Cancelar",IsCancel=true});DockPanel.SetDock(footer,Dock.Bottom);panelRoot.Children.Add(footer);panelRoot.Children.Add(Scroll(list));
        void Redraw(){list.Children.Clear();foreach(var (c,i) in cols.Select((c,i)=>(c,i)).ToArray()){var name=new TextBox{Text=Str(c,"title")};name.TextChanged+=(_,_)=>c["title"]=name.Text;
                var up=Action("↑",()=>{(cols[i-1],cols[i])=(cols[i],cols[i-1]);Redraw();},i>0);var down=Action("↓",()=>{(cols[i],cols[i+1])=(cols[i+1],cols[i]);Redraw();},i+1<cols.Count);
                var rm=Action("Remover",()=>{var targets=cols.Where(x=>x!=c&&Str(x,"kind")==Str(c,"kind")).ToArray();if(targets.Length==0)return;var choice=Choose("Mover cartões para",targets.Select(x=>new Choice(Str(x,"id"),Str(x,"title"))));if(choice==null)return;foreach(var k in moves.Select(k=>k.Key).ToArray())if(moves[k]?.ToString()==Str(c,"id"))moves[k]=choice;if(original.Any(x=>Str(x,"id")==Str(c,"id")))moves[Str(c,"id")]=choice;cols.Remove(c);Redraw();},cols.Count(x=>Str(x,"kind")==Str(c,"kind"))>1);
                list.Children.Add(Card(Stack(Text(StatusName(Str(c,"kind")),10),name,Bar(up,down,rm))));}
            list.Children.Add(Action("＋ Nova coluna",()=>{var values=Form("Nova coluna",("Nome",""),("Categoria (todo / doing / done)","todo"));if(values==null||!new[]{"todo","doing","done"}.Contains(values[1]))return;cols.Add(new(){["id"]=Id(),["title"]=values[0],["kind"]=values[1]});Redraw();}));}
        var save=new Button{Content="Salvar",IsDefault=true};save.Click+=(_,_)=>w.DialogResult=true;footer.Children.Add(save);Redraw();w.Resources.MergedDictionaries.Add(Resources);w.Content=panelRoot;if(w.ShowDialog()!=true)return;
        await api.RequestAsync("kanban_columns",space,new(){["columns"]=new JsonArray(cols.Select(c=>(JsonNode?)c.DeepClone()).ToArray()),["moves"]=moves,["expectedColumns"]=new JsonArray(original.Select(c=>(JsonNode?)c.DeepClone()).ToArray())});await Refresh(true);
    }
    private FrameworkElement Calendar(){var root=new DockPanel();var header=Stack(Text("Calendário",23,true),Bar(Action("‹",()=>{calendarMonth=calendarMonth.AddMonths(-1);contents.Remove("calendar");RenderDock();}),Text(calendarMonth.ToString("MMMM yyyy",new CultureInfo("pt-BR")),16),Action("›",()=>{calendarMonth=calendarMonth.AddMonths(1);contents.Remove("calendar");RenderDock();}),Button("＋ Evento",()=>EditEvent(null,DateTime.Today),Write)));DockPanel.SetDock(header,Dock.Top);root.Children.Add(header);
        var grid=new Grid();for(int i=0;i<7;i++)grid.ColumnDefinitions.Add(new(){Width=new GridLength(1,GridUnitType.Star)});for(int i=0;i<7;i++)grid.RowDefinitions.Add(new(){Height=new GridLength(i==0?30:120)});for(int i=0;i<7;i++){var b=Text(new[]{"DOM","SEG","TER","QUA","QUI","SEX","SÁB"}[i],10,true);Grid.SetColumn(b,i);grid.Children.Add(b);}
        DateTime first=calendarMonth.AddDays(-(int)calendarMonth.DayOfWeek);for(int i=0;i<42;i++){var day=first.AddDays(i);var cell=new StackPanel();cell.Children.Add(Action(day.Day.ToString(),()=>{if(Write)_=Run(()=>EditEvent(null,day));}));foreach(var e in Rows("events").Where(e=>DateTime.TryParse(Str(e,"start"),out var dt)&&dt.Date==day.Date))cell.Children.Add(Button(Str(e,"title"),()=>EditEvent(e,day)));foreach(var t in Rows("tasks").Where(t=>Str(t,"dueDate")==day.ToString("yyyy-MM-dd")))cell.Children.Add(Button("☑ "+Str(t,"title"),()=>EditTask(t)));var b=new Border{BorderBrush=line,BorderThickness=new Thickness(.5),Child=Scroll(cell),Opacity=day.Month==calendarMonth.Month?1:.5};Grid.SetRow(b,i/7+1);Grid.SetColumn(b,i%7);grid.Children.Add(b);}root.Children.Add(Scroll(grid));return root;
    }
    private async Task EditEvent(JsonObject? ev,DateTime day){if(!Write)return;var f=Form(ev==null?"Novo evento":"Editar evento",("Título",Str(ev,"title")),("Início (AAAA-MM-DD HH:mm)",Str(ev,"start",day.ToString("yyyy-MM-dd")+" 09:00")),("Fim (AAAA-MM-DD HH:mm)",Str(ev,"end",day.ToString("yyyy-MM-dd")+" 10:00")),("Descrição",Str(ev,"notes")));if(f==null)return;if(!DateTimeOffset.TryParse(f[1],out var st)||!DateTimeOffset.TryParse(f[2],out var en)||en<st)throw new Exception("Intervalo inválido.");var item=Copy(ev);item["id"]=Str(item,"id",Id());item["title"]=f[0];item["start"]=st.ToUniversalTime().ToString("o");item["end"]=en.ToUniversalTime().ToString("o");item["notes"]=f[3];await Mutate("event",item);}
    private FrameworkElement Timeline(){var p=Stack(Text("Cronograma",23,true));var dated=Rows("tasks").Where(t=>DateTime.TryParse(Str(t,"startDate",Str(t,"dueDate")),out _)||DateTime.TryParse(Str(t,"dueDate"),out _)).ToArray();var dates=dated.SelectMany(t=>new[]{Str(t,"startDate"),Str(t,"dueDate")}).Select(x=>DateTime.TryParse(x,out var dt)?dt:DateTime.Today).ToArray();if(dates.Length==0){p.Children.Add(Text("Defina datas para criar o cronograma."));return Scroll(p);}var first=dates.Min();var last=dates.Max();int days=Math.Clamp((last-first).Days+1,7,366);foreach(var t in dated){var g=new Grid{Height=34,Width=days*14+175};g.ColumnDefinitions.Add(new(){Width=new GridLength(170)});g.ColumnDefinitions.Add(new(){Width=new GridLength(days*14)});g.Children.Add(Button(Str(t,"title"),()=>EditTask(t)));var bar=new Canvas{Width=days*14,Height=32,Background=panel};Grid.SetColumn(bar,1);DateTime.TryParse(Str(t,"startDate",Str(t,"dueDate")),out var a);DateTime.TryParse(Str(t,"dueDate",Str(t,"startDate")),out var b);if(a.Year<2)a=b;if(b.Year<2)b=a;var rect=new Border{Background=accent,Height=20,Width=Math.Max(14,Math.Min(days*14,((b-a).Days+1)*14)),CornerRadius=new CornerRadius(3)};Canvas.SetLeft(rect,Math.Max(0,(a-first).Days*14));Canvas.SetTop(rect,6);bar.Children.Add(rect);g.Children.Add(bar);p.Children.Add(g);}return new ScrollViewer{Content=p,HorizontalScrollBarVisibility=ScrollBarVisibility.Auto,VerticalScrollBarVisibility=ScrollBarVisibility.Auto};}
}
