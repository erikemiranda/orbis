package com.orbisdesk.workspace;
import org.json.*;
import java.util.List;
public final class SessionJsonTest {
 static final String A="11111111111111111111111111111111",B="22222222222222222222222222222222";
 static final String pin="a".repeat(64),reader="r".repeat(43),editor="e".repeat(43);
 static Pairing pair(String token){return Pairing.parse("orbis1|https://192.168.1.44:8443|"+pin+"|"+token);}
 static JSONObject response(String role,String... ids)throws Exception{
  JSONArray list=new JSONArray();for(String id:ids)list.put(new JSONObject().put("id",id).put("name","Equipe"));
  return new JSONObject().put("role",role).put("spaces",list).put("profile",new JSONObject().put("displayName","Pessoa"));
 }
 static void test(boolean ok,String label){if(!ok)throw new AssertionError(label);System.out.println("PASS "+label);}
 public static void main(String[] args)throws Exception{
  Pairing r=pair(reader),e=pair(editor);OriginPolicy.setPairing(r);
  SessionAccess read=Api.sessionAccess(r,response("read",A));test(SessionAccess.install(read)&&SessionAccess.allows(r,A)&&!SessionAccess.canWrite(r),"actual native JSON path accepts scoped read invite");
  OriginPolicy.setPairing(e);SessionAccess write=Api.sessionAccess(e,response("write",B));test(SessionAccess.install(write)&&SessionAccess.allows(e,B)&&SessionAccess.canWrite(e)&&!SessionAccess.allows(e,A),"actual native JSON path accepts scoped editor invite and rejects other space");
  for(JSONObject malformed:new JSONObject[]{response("bridge",A),response("read"),response("write",A,B),response("write","invalid")})try{Api.sessionAccess(e,malformed);throw new AssertionError("malformed manifest accepted");}catch(Api.AuthorizationDenied expected){System.out.println("PASS native JSON rejects unauthorized role/scope");}
 }
}
