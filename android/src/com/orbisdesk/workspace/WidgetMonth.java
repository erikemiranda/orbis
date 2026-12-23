package com.orbisdesk.workspace;
import java.time.*;
import java.time.format.DateTimeFormatter;
import java.util.*;
/** Calendar geometry and date-only marker counts; no appointment titles cached. */
final class WidgetMonth {
 final YearMonth month; final int[] counts; final LocalDate first;
 WidgetMonth(LocalDate today){month=YearMonth.from(today);first=month.atDay(1);counts=new int[month.lengthOfMonth()];}
 int offset(){return first.getDayOfWeek().getValue()%7;}
 int rows(){return (offset()+month.lengthOfMonth()+6)/7;}
 LocalDate dayAt(int position){return first.plusDays(position-offset());}
 boolean inMonth(LocalDate d){return YearMonth.from(d).equals(month);}
 int count(LocalDate d){return inMonth(d)?counts[d.getDayOfMonth()-1]:0;}
 int total(){int n=0;for(int x:counts)n+=x;return n;}
 int marked(){int n=0;for(int x:counts)if(x>0)n++;return n;}
 void add(LocalDate d){if(inMonth(d)){int i=d.getDayOfMonth()-1;counts[i]=Math.min(9999,counts[i]+1);}}
 void task(WidgetTask t){if(!t.pending())return;try{if(!t.start.isEmpty())add(LocalDate.parse(t.start));if(!t.due.isEmpty()&&!t.due.equals(t.start))add(LocalDate.parse(t.due));}catch(DateTimeException ignored){}}
 void event(String start,String end,ZoneId zone){try{
  Instant a=Instant.parse(start),b=Instant.parse(end);if(b.isBefore(a))return;
  LocalDate from=a.atZone(zone).toLocalDate(),to=(b.equals(a)?b:b.minusNanos(1)).atZone(zone).toLocalDate();
  if(from.isBefore(first))from=first;LocalDate last=month.atEndOfMonth();if(to.isAfter(last))to=last;
  for(LocalDate d=from;!d.isAfter(to);d=d.plusDays(1))add(d);
 }catch(DateTimeException ignored){}}
 String title(){return title(new Locale("pt","BR"));}
 String title(Locale locale){return first.format(DateTimeFormatter.ofPattern("MMMM yyyy",locale)).toUpperCase(locale);}
}
