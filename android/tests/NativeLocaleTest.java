package com.orbisdesk.workspace;

import java.time.LocalDate;
import java.util.Locale;

public final class NativeLocaleTest {
 static void check(boolean pass,String name){if(!pass)throw new AssertionError(name);System.out.println("PASS "+name);}
 public static void main(String[] args){
  check(NativeStrings.valid("en")&&NativeStrings.valid("pt")&&NativeStrings.valid("fr")&&NativeStrings.valid("es")&&!NativeStrings.valid("EN")&&!NativeStrings.valid("de")&&!NativeStrings.valid(null),"strict four language codes");
  check("Tasks".equals(NativeStrings.text("en","Tarefas"))&&"Tarefas".equals(NativeStrings.text("pt","Tarefas"))&&"Tâches".equals(NativeStrings.text("fr","Tarefas"))&&"Tareas".equals(NativeStrings.text("es","Tarefas")),"all four UI language labels");
  check("A fazer".equals(NativeStrings.text("pt","A fazer"))&&"To do".equals(NativeStrings.text("en","A fazer"))&&"À faire".equals(NativeStrings.text("fr","A fazer"))&&"Por hacer".equals(NativeStrings.text("es","A fazer")),"four task status labels");
  check("Paste the orbis1|… code".equals(NativeStrings.text("en","Cole o código orbis1|…")),"pairing syntax remains intact");
  check(NativeStrings.text("en","O endereço deve ser HTTPS de uma rede local (10.x, 172.16–31.x ou 192.168.x).").contains("192.168.x"),"network error retains precise address range");
  check("Inventário do Erike".equals(NativeStrings.text("en","Inventário do Erike")),"unknown literal is not modified");
  LocalDate date=LocalDate.of(2026,12,23);
  WidgetTask t=new WidgetTask("aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","Notas",date.toString(),"","09:30","","todo","normal","Tarefas",1);
  String en=t.detail(date,Locale.US,v->NativeStrings.text("en",v));
  String fr=t.detail(date,Locale.FRANCE,v->NativeStrings.text("fr",v));
  check("Today 09:30 · Tarefas".equals(en)&&"Aujourd’hui 09:30 · Tarefas".replace('’','\'').equals(fr),"localized date metadata leaves exact user project title intact");
  check("DECEMBER 2026".equals(new WidgetMonth(date).title(Locale.US))&&"DÉCEMBRE 2026".equals(new WidgetMonth(date).title(Locale.FRANCE))&&"DICIEMBRE 2026".equals(new WidgetMonth(date).title(new Locale("es","ES")))&&"DEZEMBRO 2026".equals(new WidgetMonth(date).title()),"locale-aware month heading and prior PT behavior");
 }
}
