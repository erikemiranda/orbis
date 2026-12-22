package com.orbisdesk.workspace;
import java.util.*;
public final class SessionAccessTest {
 static final String A="11111111111111111111111111111111",B="22222222222222222222222222222222";
 static final String PIN="a".repeat(64),OWNER="o".repeat(43),READER="r".repeat(43),WRITER="w".repeat(43);
 static void test(boolean ok,String message){if(!ok)throw new AssertionError(message);System.out.println("PASS "+message);}
 static Pairing p(String token){return Pairing.parse("orbis1|https://192.168.1.44:8443|"+PIN+"|"+token);}
 static void deny(Pairing p,String role,List<String> ids,String message){try{SessionAccess.create(p,role,ids);throw new AssertionError(message);}catch(IllegalArgumentException expected){System.out.println("PASS "+message);}}
 public static void main(String[] args){
  Pairing owner=p(OWNER),reader=p(READER),writer=p(WRITER);
  OriginPolicy.setPairing(owner);SessionAccess o=SessionAccess.create(owner,"owner",Arrays.asList(A,B));
  test(SessionAccess.install(o)&&SessionAccess.allows(owner,A)&&SessionAccess.allows(owner,B)&&SessionAccess.canWrite(owner),"owner pairing can open multiple owned spaces");
  OriginPolicy.setPairing(reader);
  test(!SessionAccess.allows(owner,A)&&!SessionAccess.canWrite(owner)&&!SessionAccess.install(o),"stale profile cannot re-install scope after switching");
  SessionAccess r=SessionAccess.create(reader,"read",List.of(A));
  test(SessionAccess.install(r)&&SessionAccess.allows(reader,A)&&!SessionAccess.allows(reader,B)&&!SessionAccess.canWrite(reader),"read member gets only invited workspace and cannot record/write");
  test(OriginPolicy.session(READER)&&!OriginPolicy.session(OWNER)&&!OriginPolicy.session(WRITER),"reader bearer cannot impersonate owner/editor");
  OriginPolicy.setPairing(writer);SessionAccess w=SessionAccess.create(writer,"write",List.of(B));
  test(SessionAccess.install(w)&&SessionAccess.canWrite(writer)&&SessionAccess.allows(writer,B)&&!SessionAccess.allows(writer,A),"write member edits only invited workspace");
  test(!SessionAccess.allows(reader,A)&&!SessionAccess.install(r),"old team manifest cannot authorize new profile");
  test(!SessionAccess.fingerprint(reader).equals(SessionAccess.fingerprint(writer))&&!SessionAccess.fingerprint(owner).equals(SessionAccess.fingerprint(writer)),"member offline/widget identities differ on same host and certificate");
  Pairing other=Pairing.parse("orbis1|https://10.0.0.8:8443|"+PIN+"|"+WRITER);
  test(!SessionAccess.fingerprint(other).equals(SessionAccess.fingerprint(writer)),"same bearer on different host cannot share cached identity");
  deny(writer,"bridge",List.of(B),"bridge role is not a mobile user");
  deny(writer,"admin",List.of(B),"unknown role rejected");
  deny(writer,"write",List.of(A,B),"member with multiple spaces rejected");
  deny(writer,"read",List.of(),"empty member scope rejected");
  deny(writer,"owner",List.of(A,A),"duplicate scopes rejected");
  deny(writer,"write",List.of("not-an-id"),"invalid invitation workspace id rejected");
  test(SessionAccess.create(owner,"owner",List.of()).spaces.isEmpty(),"owner may pair before initial space creation");
  SessionAccess.reset(writer);OriginPolicy.setPairing(null);
  test(!SessionAccess.canWrite(writer)&&!SessionAccess.allows(writer,B)&&!OriginPolicy.session(WRITER),"revoked profile has no native authorization");
  test(!SessionAccess.install(w),"revoked background response cannot reauthorize");
 }
}
