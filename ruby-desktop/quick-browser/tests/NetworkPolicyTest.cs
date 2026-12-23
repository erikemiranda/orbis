using System;
using System.Net;
using WorkspaceQuickBrowser;
class Test {
 static int Count=0;
 static void Check(bool b, string n) {Count++;if(!b)throw new Exception("FAIL: "+n);Console.WriteLine("PASS "+n);}
 static void Main() {
  Uri uri;
  foreach(var input in new[]{"example.com","https://example.com/path?a=1","https://www.microsoft.com:443/","https://bücher.de/"})
   Check(NetworkPolicy.TryAddress(input,out uri)&&uri.Scheme=="https","allow "+input);
  foreach(var input in new[]{"http://example.com","file:///C:/secret","data:text/html,hello","javascript:alert(1)","https://a:b@example.com","https://localhost","https://host.local","https://foo.internal","https://example.com:8443","https://10.0.0.1","https://127.0.0.1","https://2130706433","https://0x7f000001","https://[::1]","https://example.com\r\n","https://192.168.1.1","https://8.8.8.8","//foo","https://host","https://example.com\\@127.0.0.1"})
   Check(!NetworkPolicy.TryAddress(input,out uri),"deny "+input);
  foreach(var item in new[]{"GET","HEAD","get"})Check(NetworkPolicy.IsSafeMethod(item),"allow method "+item);
  foreach(var item in new[]{"POST","PUT","PATCH","DELETE","OPTIONS","CONNECT","TRACE",""})Check(!NetworkPolicy.IsSafeMethod(item),"deny method "+item);
  foreach(var item in new[]{"8.8.8.8","1.1.1.1","2606:4700:4700::1111"})Check(NetworkPolicy.IsPublicAddress(IPAddress.Parse(item)),"public "+item);
  foreach(var item in new[]{"0.0.0.0","10.0.0.1","100.64.128.1","127.0.0.1","169.254.1.1","172.16.1.1","192.168.1.1","192.0.2.1","198.18.0.1","198.51.100.1","203.0.113.1","224.0.1.1","::1","::","fc00::1","fe80::1","::ffff:127.0.0.1","2001:db8::1","2002::1"})Check(!NetworkPolicy.IsPublicAddress(IPAddress.Parse(item)),"deny network "+item);
  Console.WriteLine("Total: "+Count);
 }
}
