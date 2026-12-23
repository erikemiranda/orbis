package com.orbisdesk.workspace;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.Context;
import android.content.SharedPreferences;
import java.time.DayOfWeek;
import java.time.format.TextStyle;
import java.util.Locale;

/** An explicit app-wide language choice. Never stores or translates workspace data. */
final class AppLocale {
 static final String EXTRA="orbis_ui_locale";
 private static SharedPreferences prefs(Context c){return c.getApplicationContext().getSharedPreferences("orbis_app_locale_v1",Context.MODE_PRIVATE);}
 /** Empty means the user has not explicitly chosen a language on this device. */
 static String saved(Context c){try{String value=prefs(c).getString("locale","");return NativeStrings.valid(value)?value:"";}catch(ClassCastException invalid){return "";}}
 static String get(Context c){String explicit=saved(c);return explicit.isEmpty()?"en":explicit;}
 static synchronized boolean set(Context c,String value){
  if(!NativeStrings.valid(value))return false;SharedPreferences p=prefs(c);String previous=saved(c);
  if(value.equals(previous))return true;
  try{if(p.edit().putString("locale",value).commit())return true;}catch(RuntimeException ignored){}
  // SharedPreferences commits can update the process-memory map before disk
  // write fails. Restore the prior choice so an unsuccessful save cannot
  // silently take effect after a reload in the same process.
  try{SharedPreferences.Editor restore=p.edit();if(previous.isEmpty())restore.remove("locale");else restore.putString("locale",previous);restore.commit();}catch(RuntimeException ignored){}
  return false;
 }
 static String text(Context c,String value){return NativeStrings.text(get(c),value);}
 static Locale locale(Context c){switch(get(c)){case "pt":return new Locale("pt","BR");case "fr":return Locale.FRANCE;case "es":return new Locale("es","ES");default:return Locale.US;}}
 static String[] weekdays(Context c,boolean narrow){
  Locale locale=locale(c);String[] days=new String[7];for(int n=0;n<7;n++){String text=DayOfWeek.of(n==0?7:n).getDisplayName(narrow?TextStyle.NARROW:TextStyle.SHORT,locale);days[n]=text.replace(".","").toUpperCase(locale);}return days;
 }
 private static final String[] CODES={"en","pt","fr","es"};
 private static final String[] NAMES={"English","Português","Français","Español"};
 static String displayName(Context c){String selected=get(c);for(int i=0;i<CODES.length;i++)if(CODES[i].equals(selected))return NAMES[i];return NAMES[0];}
 static void choose(Activity host,Runnable applied){
  String selected=get(host);int checked=0;for(int i=0;i<CODES.length;i++)if(CODES[i].equals(selected))checked=i;
  new AlertDialog.Builder(host).setTitle(text(host,"Escolher idioma")).setSingleChoiceItems(NAMES,checked,(dialog,index)->{if(set(host,CODES[index])){dialog.dismiss();applied.run();}}).setNegativeButton(text(host,"Cancelar"),null).show();
 }
 static void refreshWidgets(Context c){for(int id:TaskWidget.widgets(c))TaskWidget.render(c,id,null,false);}
}
