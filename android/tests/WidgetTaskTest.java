package com.orbisdesk.workspace;
import java.util.*;
import java.time.LocalDate;
public final class WidgetTaskTest {
 static int passes;
 static void expect(boolean b,String msg){if(!b)throw new AssertionError(msg);passes++;System.out.println("PASS "+msg);}
 static String id(int n){return String.format("%032x",n);}
 static WidgetTask t(int n,String date,String time,String priority,String status){return new WidgetTask(id(n),"Teste "+n,date,"",time,"",status,priority,"Projeto",n);}
 public static void main(String[] args){
  OriginPolicy.setPairing(Pairing.parse("orbis1|https://192.168.1.44:8443|"+"f".repeat(64)+"|"+"a".repeat(43)));
  LocalDate today=LocalDate.of(2026,12,22);
  WidgetTask past=t(1,"2026-12-21","14:30","normal","todo"),early=t(2,"2026-12-22","08:00","normal","doing"),late=t(3,"2026-12-22","18:00","high","todo"),noTime=t(4,"2026-12-22","","normal","todo"),tomorrow=t(5,"2026-12-23","","high","todo"),undated=t(6,"","","normal","todo");
  List<WidgetTask> rows=new ArrayList<>(Arrays.asList(undated,tomorrow,early,past,noTime,late));rows.sort(WidgetTask.sorter(today));
  expect(rows.equals(Arrays.asList(past,early,late,noTime,tomorrow,undated)),"overdue then today by time then future and undated");
  expect(past.detail(today).equals("Atrasada 14:30 · Projeto"),"overdue shows time");
  expect(early.detail(today).equals("Hoje 08:00 · Projeto"),"today shows time");
  expect(tomorrow.detail(today).equals("23/12 · Projeto"),"future date");
  expect(undated.detail(today).equals("Sem prazo · Projeto"),"undated label");
  expect(!t(8,"2026-12-22","","normal","done").pending(),"completed excluded");
  expect(early.pending(),"in progress included");
  expect(!new WidgetTask("bad","bad","","","","","todo","normal","",0).pending(),"invalid task ID excluded");
  expect(WidgetTask.validTime("24:01").isEmpty(),"invalid hours rejected");
  expect(WidgetTask.validTime("09:60").isEmpty(),"invalid minutes rejected");
  expect(WidgetTask.validTime("09:05").equals("09:05"),"local hours preserved");
  expect(WidgetTask.validDate("2026-02-31").isEmpty(),"invalid date rejected");
  WidgetTask start=new WidgetTask(id(8),"início","","2026-12-22","","10:05","todo","normal","",0);
  expect(start.detail(today).equals("Hoje 10:05"),"start date and time fallback");
  expect(WidgetTask.deepLink(id(1),id(2),false).equals(OriginPolicy.base()+"?widget=tasks&space="+id(1)+"&task="+id(2)),"task route");
  expect(WidgetTask.deepLink(id(1),id(2),true).equals(OriginPolicy.base()+"?widget=tasks&space="+id(1)+"&new=1"),"quick add route");
  expect(WidgetTask.deepLink("https://evil.test","x&token=leak",false).equals(OriginPolicy.base()+"?widget=tasks"),"invalid deep-link IDs cannot redirect or inject query");
  expect(WidgetTask.deepLink("calendar",id(1),id(2),true).equals(OriginPolicy.base()+"?widget=calendar&space="+id(1)),"calendar link ignores task/new");
  expect(WidgetTask.deepLink("chat",id(1),id(2),true).equals(OriginPolicy.base()+"?widget=chat&space="+id(1)),"chat link opens authorized space only");
  expect(WidgetTask.deepLink("https://evil.test",id(1),"",false).equals(OriginPolicy.base()+"?widget=tasks&space="+id(1)),"unknown widget kind falls back to tasks");
  expect(WidgetTask.deepLink("chat","bad&space=evil","bad",true).equals(OriginPolicy.base()+"?widget=chat"),"invalid space rejected in chat route");
  List<WidgetAgenda> day=WidgetAgenda.task(early,today);
  expect(day.size()==1&&day.get(0).detail(today).equals("Hoje 08:00 · Tarefa"),"agenda due times");
  expect(WidgetAgenda.task(past,today).isEmpty(),"past deadlines omitted from upcoming calendar");
  expect(WidgetAgenda.task(undated,today).isEmpty(),"undated tasks omitted from agenda");
  WidgetTask range=new WidgetTask(id(9),"Intervalo","2026-12-23","2026-12-22","17:30","08:00","todo","normal","",1);
  List<WidgetAgenda> two=WidgetAgenda.task(range,today);
  expect(two.size()==2&&two.get(0).detail(today).equals("Hoje 08:00 · Início")&&two.get(1).detail(today).equals("Amanhã 17:30 · Tarefa"),"agenda includes start and deadline with local hours");
  java.time.ZoneId brasil=java.time.ZoneId.of("America/Sao_Paulo");
  WidgetAgenda ev=WidgetAgenda.event("Reunião","2026-12-23T01:30:00Z","2026-12-23T02:30:00Z",brasil,today);
  expect(ev!=null&&ev.detail(today).equals("Hoje 22:30 · Evento"),"UTC event crosses midnight correctly in Brazil timezone");
  expect(WidgetAgenda.event("antigo","2026-12-20T00:00:00Z","2026-12-20T01:00:00Z",brasil,today)==null,"past event omitted");
  WidgetAgenda span=WidgetAgenda.event("Em curso","2026-12-20T00:00:00Z","2026-12-24T01:00:00Z",brasil,today);
  expect(span!=null&&span.detail(today).equals("Hoje · Evento"),"ongoing event shown today");
  expect(WidgetAgenda.event("bad","invalid","invalid",brasil,today)==null,"malformed date never crashes calendar");
  ArrayList<WidgetAgenda> agenda=new ArrayList<>(Arrays.asList(ev,two.get(1),day.get(0),span));agenda.sort(WidgetAgenda.sorter());
  expect(agenda.get(0)==span&&agenda.get(1)==day.get(0)&&agenda.get(2)==ev,"agenda chronological sort");
  System.out.println(passes+" widget tests passed");
 }
}
