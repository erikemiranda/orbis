package com.orbisdesk.workspace;
import java.time.*;
import java.time.format.DateTimeFormatter;
import java.util.*;
final class WidgetAgenda {
 final String title,date,time,kind;
 WidgetAgenda(String title,String date,String time,String kind){this.title=title;this.date=WidgetTask.validDate(date);this.time=WidgetTask.validTime(time);this.kind=kind;}
 static List<WidgetAgenda> task(WidgetTask t,LocalDate today){
  ArrayList<WidgetAgenda> entries=new ArrayList<>();
  if(!t.pending())return entries;
  if(!t.start.isEmpty()&&!t.start.equals(t.due)&&t.start.compareTo(today.toString())>=0)entries.add(new WidgetAgenda(t.title,t.start,t.startTime,"Início"));
  if(!t.due.isEmpty()&&t.due.compareTo(today.toString())>=0)entries.add(new WidgetAgenda(t.title,t.due,t.dueTime.isEmpty()&&t.due.equals(t.start)?t.startTime:t.dueTime,"Tarefa"));
  return entries;
 }
 static WidgetAgenda event(String title,String start,String end,ZoneId zone,LocalDate today){
  try{
   ZonedDateTime s=Instant.parse(start).atZone(zone),e=Instant.parse(end).atZone(zone);
   if(e.toLocalDate().isBefore(today)||e.isBefore(s))return null;
   boolean ongoing=s.toLocalDate().isBefore(today);
   return new WidgetAgenda(title,ongoing?today.toString():s.toLocalDate().toString(),ongoing?"":s.format(DateTimeFormatter.ofPattern("HH:mm")),"Evento");
  }catch(Exception x){return null;}
 }
 static Comparator<WidgetAgenda> sorter(){return Comparator.comparing((WidgetAgenda a)->a.date).thenComparing(a->a.time.isEmpty()?"00:00":a.time).thenComparing(a->a.title);}
 String detail(LocalDate today){
  if(date.isEmpty())return kind;
  String d=date.equals(today.toString())?"Hoje":date.equals(today.plusDays(1).toString())?"Amanhã":LocalDate.parse(date).format(DateTimeFormatter.ofPattern("dd/MM"));
  return d+(time.isEmpty()?"":" "+time)+" · "+kind;
 }
}
