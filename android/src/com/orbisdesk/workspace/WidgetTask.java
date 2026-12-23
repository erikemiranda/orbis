package com.orbisdesk.workspace;
import java.time.LocalDate;
import java.time.format.DateTimeFormatter;
import java.util.Comparator;
final class WidgetTask {
 final String id,title,due,start,dueTime,startTime,status,priority,project; final double order;
 WidgetTask(String id,String title,String due,String start,String dueTime,String startTime,String status,String priority,String project,double order){
  this.id=id;this.title=title;this.due=validDate(due);this.start=validDate(start);this.dueTime=validTime(dueTime);this.startTime=validTime(startTime);this.status=status;this.priority=priority;this.project=project;this.order=order;
 }
 static String validDate(String value){try{return LocalDate.parse(value).toString();}catch(Exception e){return "";}}
 static String validTime(String t){return t!=null&&t.matches("(?:[01][0-9]|2[0-3]):[0-5][0-9]")?t:"";}
 boolean pending(){return OriginPolicy.id(id)&&("todo".equals(status)||"doing".equals(status));}
 String date(){return due.isEmpty()?start:due;}
 String time(){return due.isEmpty()?startTime:dueTime;}
 int bucket(LocalDate today){String d=date();if(d.isEmpty())return 3;int c=d.compareTo(today.toString());return c<0?0:c==0?1:2;}
 String detail(LocalDate today){return detail(today,new java.util.Locale("pt","BR"),v->v);}
 String detail(LocalDate today,java.util.Locale locale,java.util.function.Function<String,String> tr){String d=date();int b=bucket(today);String label=b==0?tr.apply("Atrasada"):b==1?tr.apply("Hoje"):b==2?LocalDate.parse(d).format(DateTimeFormatter.ofPattern("en".equals(locale.getLanguage())?"MM/dd":"dd/MM",locale)):tr.apply("Sem prazo");return label+(time().isEmpty()?"":" "+time())+(project.isEmpty()?"":" · "+project);}
 static Comparator<WidgetTask> sorter(LocalDate today){return Comparator.comparingInt((WidgetTask t)->t.bucket(today)).thenComparing(WidgetTask::date).thenComparing(t->t.time().isEmpty()?"24:00":t.time()).thenComparingInt(t->"high".equals(t.priority)?0:1).thenComparingDouble(t->t.order).thenComparing(t->t.id);}
 static String deepLink(String space,String task,boolean add){
  return deepLink("tasks",space,task,add);
 }
 static String deepLink(String kind,String space,String task,boolean add){
  String section="calendar".equals(kind)?"calendar":"chat".equals(kind)?"chat":"tasks";
  String q=OriginPolicy.base()+"?widget="+section;
  if(OriginPolicy.id(space))q+="&space="+space;
  if("tasks".equals(section)&&OriginPolicy.id(task)&&!add)q+="&task="+task;
  if("tasks".equals(section)&&add)q+="&new=1";
  return q;
 }
}
