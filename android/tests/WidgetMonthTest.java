package com.orbisdesk.workspace;
import java.time.*;
public final class WidgetMonthTest {
 static void ok(boolean value,String what){if(!value)throw new AssertionError(what);System.out.println("PASS "+what);}
 static WidgetTask task(String start,String due,String status){return new WidgetTask("a".repeat(32),"Synthetic",due,start,"","",status,"normal","",0);}
 public static void main(String[] args){
  WidgetMonth dec=new WidgetMonth(LocalDate.of(2026,12,23));ok(dec.offset()==2&&dec.rows()==5&&dec.dayAt(2).equals(LocalDate.of(2026,12,1)),"December month Sunday-first geometry");
  ok(dec.dayAt(0).equals(LocalDate.of(2026,11,29))&&!dec.inMonth(dec.dayAt(0)),"leading date outside month");
  WidgetMonth leap=new WidgetMonth(LocalDate.of(2024,2,29));ok(leap.counts.length==29&&leap.dayAt(leap.offset()+28).equals(LocalDate.of(2024,2,29)),"leap February");
  WidgetMonth six=new WidgetMonth(LocalDate.of(2026,8,31));ok(six.offset()==6&&six.rows()==6,"six week month");
  dec.task(task("2026-12-06","2026-12-08","todo"));dec.task(task("2026-12-08","2026-12-08","doing"));dec.task(task("2026-12-10","2026-12-10","done"));
  ok(dec.count(LocalDate.of(2026,12,6))==1&&dec.count(LocalDate.of(2026,12,8))==2&&dec.count(LocalDate.of(2026,12,10))==0,"pending starts and dates including past, same-day no double count");
  dec.event("2026-12-22T23:00:00Z","2026-12-24T03:00:00Z",ZoneId.of("America/Sao_Paulo"));ok(dec.count(LocalDate.of(2026,12,22))==1&&dec.count(LocalDate.of(2026,12,23))==1&&dec.count(LocalDate.of(2026,12,24))==0,"multi-day event and midnight-exclusive local interval");
  dec.event("2026-11-28T12:00:00Z","2027-01-03T12:00:00Z",ZoneId.of("America/Sao_Paulo"));ok(dec.marked()==31,"long event safely clamped to month");
  dec.event("invalid","2027-01-03T12:00:00Z",ZoneId.of("America/Sao_Paulo"));ok(dec.count(LocalDate.of(2026,12,1))==1,"invalid event safely ignored");
  ok(dec.title().equals("DEZEMBRO 2026"),"month heading in Portuguese");
 }
}
