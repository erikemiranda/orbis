using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json.Nodes;
using System.IO;
namespace MirandaDesk.Native;
public interface IWorkspaceApi
{
    string Brand { get; }
    string Version { get; }
    bool IsLocalHost { get; }
    bool IsOrbis { get; }
    Uri BaseUri { get; }
    string Token { get; }
    Task<JsonObject> RequestAsync(string action, string? space=null, JsonObject? body=null, IDictionary<string,string>? query=null, CancellationToken ct=default);
    Task<JsonObject> LocalAsync(string path, JsonObject? body=null, CancellationToken ct=default);
    Task<JsonObject> UploadAsync(string space,string filePath,string folder="",string? channelId=null,IProgress<double>? progress=null,CancellationToken ct=default);
    Task DownloadAsync(string space,string fileId,string path,CancellationToken ct=default);
}
public sealed class WorkspaceApi : IWorkspaceApi, IDisposable
{
    readonly HttpClient http;
    public string Brand {get;}
    public string Version => "2.0.0-preview.1";
    public bool IsLocalHost {get;}
    public bool IsOrbis {get;}
    public Uri BaseUri {get;}
    public string Token {get;}
    public WorkspaceApi(string brand, Uri baseUri, string token,bool local,bool orbis)
    {
        if (!baseUri.IsAbsoluteUri || baseUri.UserInfo.Length>0 || baseUri.Query.Length>0 || baseUri.Fragment.Length>0 ||
            !(baseUri.Scheme=="https" || (orbis && baseUri.Scheme=="http" && baseUri.Host=="127.0.0.1"))) throw new ArgumentException("Endereço inválido");
        if(token.Length<16||token.Length>256||token.Any(c=>char.IsControl(c)||char.IsWhiteSpace(c)))throw new ArgumentException("Código inválido.");
        Brand=brand;BaseUri=baseUri;Token=token;IsLocalHost=local;IsOrbis=orbis;
        http=new HttpClient(new SocketsHttpHandler{AllowAutoRedirect=false,UseProxy=!orbis,ConnectTimeout=TimeSpan.FromSeconds(7)}) {Timeout=TimeSpan.FromMinutes(3)};
    }
    public void Dispose()=>http.Dispose();
    Uri Api(string action,string? space,IDictionary<string,string>? query)
    {
        if(string.IsNullOrWhiteSpace(action)||action.Any(c=>!char.IsAsciiLetterOrDigit(c)&&c!='_'))throw new ArgumentException("Ação inválida");
        var q=new List<KeyValuePair<string,string>>{new("action",action)};
        if(!string.IsNullOrWhiteSpace(space))q.Add(new("space",space));
        if(query!=null)foreach(var kv in query)if(kv.Key!="action"&&kv.Key!="space")q.Add(kv);
        var u=new UriBuilder(new Uri(BaseUri,"api.php")){Query=string.Join("&",q.Select(x=>Uri.EscapeDataString(x.Key)+"="+Uri.EscapeDataString(x.Value)))};
        return u.Uri;
    }
    HttpRequestMessage Make(HttpMethod method,Uri url,JsonObject? json=null)
    {
        if(url.GetLeftPart(UriPartial.Authority)!=BaseUri.GetLeftPart(UriPartial.Authority))throw new InvalidOperationException("Destino recusado.");
        var req=new HttpRequestMessage(method,url);
        req.Headers.Authorization=new AuthenticationHeaderValue("Bearer",Token);
        req.Headers.CacheControl=new CacheControlHeaderValue{NoStore=true};
        if(json!=null)req.Content=new StringContent(json.ToJsonString(),Encoding.UTF8,"application/json");
        return req;
    }
    async Task<JsonObject> JsonAsync(HttpRequestMessage request,CancellationToken ct)
    {
        using var response=await http.SendAsync(request,HttpCompletionOption.ResponseHeadersRead,ct);
        string text=await response.Content.ReadAsStringAsync(ct);
        JsonNode? parsed=null;
        try{parsed=JsonNode.Parse(text);}catch{}
        if(!response.IsSuccessStatusCode)throw new WorkspaceException((int)response.StatusCode,(parsed as JsonObject)?["error"]?.ToString()??$"Servidor respondeu HTTP {(int)response.StatusCode}");
        if(parsed is not JsonObject obj)throw new InvalidOperationException("Resposta inválida do servidor.");
        if(obj["error"] is JsonValue err)throw new InvalidOperationException(err.ToString());
        return obj;
    }
    public async Task<JsonObject> RequestAsync(string action,string? space=null,JsonObject? body=null,IDictionary<string,string>? query=null,CancellationToken ct=default)
    {
        using var req=Make(body==null?HttpMethod.Get:HttpMethod.Post,Api(action,space,query),body);return await JsonAsync(req,ct);
    }
    public async Task<JsonObject> LocalAsync(string path,JsonObject? body=null,CancellationToken ct=default)
    {
        if(!IsOrbis||BaseUri.Host!="127.0.0.1"||!path.StartsWith("/orbis/",StringComparison.Ordinal)||path.Contains("..")||path.Contains('\\'))throw new InvalidOperationException("Operação exclusiva do Orbis local.");
        using var req=Make(body==null?HttpMethod.Get:HttpMethod.Post,new Uri(BaseUri,path),body);
        req.Headers.Add("X-Orbis-Local","1");
        return await JsonAsync(req,ct);
    }
    static string Mime(string p)=>Path.GetExtension(p).ToLowerInvariant() switch {
        ".png"=>"image/png",".jpg" or ".jpeg"=>"image/jpeg",".webp"=>"image/webp",".gif"=>"image/gif",".mp3"=>"audio/mpeg",".wav"=>"audio/wav",".m4a"=>"audio/mp4",".ogg"=>"audio/ogg",".mp4"=>"video/mp4",".pdf"=>"application/pdf",".txt"=>"text/plain",".md"=>"text/markdown",".zip"=>"application/zip",".csv"=>"text/csv",_=>"application/octet-stream"};
    static string Hex(byte[] b)=>Convert.ToHexString(b).ToLowerInvariant();
    public async Task<JsonObject> UploadAsync(string space,string filePath,string folder="",string? channelId=null,IProgress<double>? progress=null,CancellationToken ct=default)
    {
        await using var fs=new FileStream(filePath,FileMode.Open,FileAccess.Read,FileShare.Read,1024*1024,FileOptions.Asynchronous|FileOptions.SequentialScan);
        long bytes=fs.Length; if(bytes<0)throw new InvalidOperationException("Arquivo inválido.");
        string hash=Hex(await SHA256.HashDataAsync(fs,ct));fs.Position=0;const int nominal=4*1024*1024;
        int total=checked((int)Math.Max(1,(bytes+nominal-1)/nominal));
        var meta=new JsonObject{["filename"]=Path.GetFileName(filePath),["mime"]=Mime(filePath),["bytes"]=bytes,["sha256"]=hash,["chunkSize"]=nominal,["totalChunks"]=total,["folderId"]=folder};
        if(IsOrbis&&!string.IsNullOrEmpty(channelId))meta["channelId"]=channelId;
        var start=await RequestAsync("upload_start",space,meta,ct:ct);
        if(start["file"] is JsonObject existing){VerifyFile(existing,bytes,hash);return (JsonObject)existing.DeepClone();}
        var id=start["uploadId"]?.GetValue<string>()??throw new InvalidOperationException("Envio sem identificador.");
        int chunk=start["chunkSize"]?.GetValue<int>()??nominal;
        if(chunk<=0||chunk>nominal)throw new InvalidOperationException("Tamanho de bloco inválido.");
        var received=(start["received"] as JsonArray)?.Select(x=>x!.GetValue<int>()).ToHashSet()??new HashSet<int>();
        total=checked((int)Math.Max(1,(bytes+chunk-1)/chunk));
        byte[] buffer=new byte[chunk];
        for(int i=0;i<total;i++){
            ct.ThrowIfCancellationRequested();int n=(int)Math.Min(chunk,Math.Max(0,bytes-(long)i*chunk));
            if(!received.Contains(i)){
                fs.Position=(long)i*chunk;await fs.ReadExactlyAsync(buffer.AsMemory(0,n),ct);
                using var rq=Make(HttpMethod.Post,Api("upload_chunk",space,new Dictionary<string,string>{{"uploadId",id},{"index",i.ToString(System.Globalization.CultureInfo.InvariantCulture)}}));
                rq.Content=new ByteArrayContent(buffer,0,n);rq.Content.Headers.ContentType=new MediaTypeHeaderValue("application/octet-stream");rq.Headers.Add("X-Content-SHA256",Hex(SHA256.HashData(buffer.AsSpan(0,n))));
                await JsonAsync(rq,ct);
            }
            progress?.Report((i+1d)/total);
        }
        var done=await RequestAsync("upload_finish",space,new JsonObject{["uploadId"]=id},ct:ct);
        var f=done["file"] as JsonObject??throw new InvalidOperationException("Arquivo não confirmado.");
        VerifyFile(f,bytes,hash);return (JsonObject)f.DeepClone();
    }
    static void VerifyFile(JsonObject f,long bytes,string hash){
        if(f["bytes"]?.GetValue<long>()!=bytes||!string.Equals(f["sha256"]?.ToString(),hash,StringComparison.OrdinalIgnoreCase))throw new InvalidOperationException("Integridade do arquivo divergente.");
    }
    public async Task DownloadAsync(string space,string fileId,string path,CancellationToken ct=default)
    {
        var state=await RequestAsync("state",space,ct:ct);
        var meta=(state["files"] as JsonArray)?.OfType<JsonObject>().FirstOrDefault(f=>f["id"]?.ToString()==fileId && string.IsNullOrEmpty(f["deletedAt"]?.ToString()))??throw new InvalidOperationException("Arquivo não disponível neste espaço.");
        long expected=meta["bytes"]?.GetValue<long>()??throw new InvalidOperationException("Tamanho ausente.");
        string hash=meta["sha256"]?.ToString()??throw new InvalidOperationException("Verificação ausente.");
        var full=Path.GetFullPath(path);string tmp=full+".orbis-"+Guid.NewGuid().ToString("N")+".part";
        try{
            using var rq=Make(HttpMethod.Get,Api("download",space,new Dictionary<string,string>{{"id",fileId}}));
            using var resp=await http.SendAsync(rq,HttpCompletionOption.ResponseHeadersRead,ct);resp.EnsureSuccessStatusCode();
            using var incr=IncrementalHash.CreateHash(HashAlgorithmName.SHA256);long got=0;
            await using(var source=await resp.Content.ReadAsStreamAsync(ct))
            await using(var target=new FileStream(tmp,FileMode.CreateNew,FileAccess.Write,FileShare.None,1024*1024,true)){
                byte[] buf=new byte[128*1024];int n;
                while((n=await source.ReadAsync(buf,ct))>0){got+=n;if(got>expected)throw new IOException("Tamanho divergente.");incr.AppendData(buf,0,n);await target.WriteAsync(buf.AsMemory(0,n),ct);}
            }
            if(got!=expected||!string.Equals(Hex(incr.GetHashAndReset()),hash,StringComparison.OrdinalIgnoreCase))throw new IOException("Download incompleto ou SHA-256 divergente.");
            File.Move(tmp,full,true);
        }finally{if(File.Exists(tmp))File.Delete(tmp);}
    }
}
public sealed class WorkspaceException(int status,string message):Exception(message){public int Status{get;}=status;}
