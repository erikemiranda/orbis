package com.orbisdesk.workspace;
import org.json.*;
public final class NoteDraftPayloadTest {
 public static void main(String[] args)throws Exception{
 String s="a".repeat(32),id="b".repeat(32);
 JSONObject fields=new JSONObject().put("title","Teste").put("body","Rascunho").put("links",new JSONArray());
 JSONObject value=new JSONObject().put("schema",1).put("space",s).put("id",id).put("base",fields).put("value",fields).put("at",1000);
 if(!NoteDraftPayload.valid(s,id,value.toString()))throw new AssertionError("valid rejected");
 if(NoteDraftPayload.valid("c".repeat(32),id,value.toString()))throw new AssertionError("foreign scope");
 if(NoteDraftPayload.valid(s,id,value.put("token","secret").toString()))throw new AssertionError("extra data accepted");
 value.remove("token");value.getJSONObject("value").put("links",new JSONArray().put("not-id"));
 if(NoteDraftPayload.valid(s,id,value.toString()))throw new AssertionError("invalid link accepted");
 System.out.println("PASS scoped note payload and no credential fields");
 }
}
