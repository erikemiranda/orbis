package com.orbisdesk.workspace;
import org.json.*;
import java.nio.charset.StandardCharsets;
final class NoteDraftPayload {
 static final int MAX=2300000;
 static boolean valid(String space,String id,String json){
  if(!OriginPolicy.id(space)||!OriginPolicy.id(id)||json==null||json.length()>MAX||json.getBytes(StandardCharsets.UTF_8).length>MAX)return false;
  try{
   JSONObject root=new JSONObject(json);if(root.length()!=6||!(root.opt("schema") instanceof Number)||root.optInt("schema")!=1||!space.equals(root.opt("space"))||!id.equals(root.opt("id"))||!(root.opt("at") instanceof Number)||root.optDouble("at")<=0||!Double.isFinite(root.optDouble("at")))return false;
   for(String key:new String[]{"base","value"}){
    JSONObject o=root.optJSONObject(key);if(o==null||o.length()!=3||!(o.opt("title") instanceof String)||!(o.opt("body") instanceof String)||o.optString("title").length()>240||o.optString("body").length()>262144)return false;
    JSONArray links=o.optJSONArray("links");if(links==null||links.length()>300)return false;for(int i=0;i<links.length();i++)if(!(links.opt(i) instanceof String)||!OriginPolicy.id(links.optString(i)))return false;
   }
   return true;
  }catch(Exception e){return false;}
 }
}
