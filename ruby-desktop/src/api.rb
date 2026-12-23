# frozen_string_literal: true
require 'net/http'
require 'uri'
require 'json'
require 'digest'
require 'openssl'
require 'securerandom'
require 'fileutils'
require_relative 'session_preference'
class WorkspaceApi
  class Error < StandardError
    attr_reader :status
    def initialize(message,status=0);super(message);@status=status;end
  end
  attr_reader :flavor,:token,:base,:owner_host,:startup_notice
  TOKEN=/\A[A-Za-z0-9_-]{32,160}\z/
  def initialize(base:,token:,flavor:,owner_host:false,test_mode:false)
    @base=URI(base);@token=token;@flavor=flavor;@owner_host=owner_host
    raise Error,'Endereço de serviço inválido' unless (@base.scheme=='https'||((flavor=='orbis'||test_mode)&&@base.scheme=='http'&&@base.host=='127.0.0.1'))&&@base.userinfo.nil?&&@base.query.nil?&&@base.fragment.nil?
    raise Error,'Código inválido' unless TOKEN.match?(token)
  end
  def orbis?;flavor=='orbis';end
  def self.http(uri,local: false)
    h=Net::HTTP.new(uri.host,uri.port,local ? nil : :ENV);h.use_ssl=uri.scheme=='https';h.verify_mode=OpenSSL::SSL::VERIFY_PEER if h.use_ssl?;h.open_timeout=5;h.read_timeout=90;h.write_timeout=90 if h.respond_to?(:write_timeout=);h
  end
  def request(action,space:nil,body:nil,query:{},raw:nil,headers:{},stream:false,&block)
    raise Error,'Ação inválida' unless /\A[a-z_]+\z/.match?(action)
    uri=URI.join(base.to_s,'api.php');uri.query=URI.encode_www_form({'action'=>action}.merge(space ? {'space'=>space}:{}).merge(query.reject{|k,_|%w[action space].include?(k.to_s)}))
    send_request(uri,body:body,raw:raw,headers:headers,stream:stream,&block)
  end
  def local(path,body:nil)
    raise Error,'Ação exclusiva do host local' unless orbis?&&base.host=='127.0.0.1'&&path.start_with?('/orbis/')&&!path.include?('..')
    send_request(URI.join(base.to_s,path),body:body,headers:{'X-Orbis-Local'=>'1'})
  end
  def send_request(uri,body:nil,raw:nil,headers:{},stream:false)
    raise Error,'Destino inválido' unless uri.scheme==base.scheme&&uri.host==base.host&&uri.port==base.port
    req=(body||raw) ? Net::HTTP::Post.new(uri.request_uri) : Net::HTTP::Get.new(uri.request_uri)
    req['Authorization']="Bearer #{token}";req['Cache-Control']='no-store'
    headers.each{|k,v|req[k]=v}
    if body;req['Content-Type']='application/json';req.body=JSON.generate(body)
    elsif raw;req['Content-Type']='application/octet-stream';req.body=raw
    end
    self.class.http(uri,local:orbis?).start do |h|
      h.request(req) do |r|
        code=r.code.to_i
        if code<200||code>=300
          detail=JSON.parse(r.body.to_s) rescue {}
          raise Error.new(detail['error']||"Servidor HTTP #{code}",code)
        end
        if stream;yield r;return
        end
        decoded=JSON.parse(r.body.to_s)
        raise Error,'Resposta inválida' unless decoded.is_a?(Hash)
        raise Error,decoded['error'] if decoded['error'];return decoded
      end
    end
  rescue JSON::ParserError;raise Error,'Resposta inválida do servidor'
  rescue Net::OpenTimeout,Net::ReadTimeout,EOFError,Errno::ECONNREFUSED,Errno::ECONNRESET,SocketError=>e
    raise Error,'Servidor indisponível. Verifique a conexão.'
  end
  def self.bootstrap_local(root='http://127.0.0.1:39370/')
    uri=URI.join(root,'orbis/local');req=Net::HTTP::Get.new(uri.request_uri);req['X-Orbis-Local']='1'
    r=http(uri,local:true).request(req)
    raise Error,'Servidor local indisponível' unless r.is_a?(Net::HTTPSuccess)
    JSON.parse(r.body)
  end
  def self.connect_orbis(profile)
    local=bootstrap_local
    id=JSON.parse(File.read(File.join(profile,'identity.json')))
    secret=id.fetch('Token');actual=local.fetch('token')
    raise Error,'Host local incorreto' unless TOKEN.match?(secret)&&secret.bytesize==actual.bytesize&&OpenSSL.fixed_length_secure_compare(secret,actual)
    raise Error,'Encerre a edição antiga do Orbis antes de abrir esta.' unless local['nativeHost']==true&&local['version']=='1.1.2'
    team=local['teamUrl']
    if team && team!=''&&WorkspaceNative::SessionPreference.team_mode(profile)!='local'
      u=URI(team);raise Error,'Endereço de equipe inválido' unless u.scheme=='http'&&u.host=='127.0.0.1'&&u.port!=39370&&u.userinfo.nil?&&u.path=='/'&&u.query.nil?&&u.fragment.nil?
      begin
        peer=bootstrap_local(team);raise Error,'Equipe indisponível' unless peer['team']==true
        new(base:team,token:peer.fetch('token'),flavor:'orbis')
      rescue Error,KeyError,JSON::ParserError,Net::OpenTimeout,Net::ReadTimeout,Errno::ECONNREFUSED,SocketError
        api=new(base:'http://127.0.0.1:39370/',token:secret,flavor:'orbis',owner_host:true)
        api.instance_variable_set(:@startup_notice,'Equipe remota indisponível. Workspace local aberto; o vínculo salvo foi preservado.')
        api
      end
    else
      new(base:'http://127.0.0.1:39370/',token:secret,flavor:'orbis',owner_host:true)
    end
  rescue KeyError,JSON::ParserError,Errno::ENOENT,URI::InvalidURIError
    raise Error,'Não foi possível verificar a identidade local.'
  end
  def mime(path)
    {'.png'=>'image/png','.jpg'=>'image/jpeg','.jpeg'=>'image/jpeg','.webp'=>'image/webp','.gif'=>'image/gif','.mp3'=>'audio/mpeg','.wav'=>'audio/wav','.m4a'=>'audio/mp4','.ogg'=>'audio/ogg','.webm'=>'audio/webm','.pdf'=>'application/pdf','.txt'=>'text/plain','.md'=>'text/markdown','.zip'=>'application/zip','.mp4'=>'video/mp4','.csv'=>'text/csv'}[File.extname(path).downcase]||'application/octet-stream'
  end
  def upload(space,path,folder:'',channel:nil)
    bytes=File.size(path);sha=Digest::SHA256.file(path).hexdigest;chunk=4*1024*1024;total=[(bytes+chunk-1)/chunk,1].max
    info={'filename'=>File.basename(path),'mime'=>mime(path),'bytes'=>bytes,'chunkSize'=>chunk,'totalChunks'=>total,'sha256'=>sha,'folderId'=>folder}
    info['channelId']=channel if orbis?&&channel
    start=request('upload_start',space:space,body:info)
    return verify_file(start['file'],bytes,sha) if start['file']
    up=start.fetch('uploadId');chunk=start.fetch('chunkSize',chunk)
    raise Error,'Tamanho de bloco recusado' unless chunk.is_a?(Integer)&&chunk.between?(1,4*1024*1024)
    received=start.fetch('received',[]);total=[(bytes+chunk-1)/chunk,1].max
    File.open(path,'rb') do |f|
      total.times do |i|
        if !received.include?(i)
          f.seek(i*chunk);piece=f.read(chunk)||''.b
          request('upload_chunk',space:space,query:{'uploadId'=>up,'index'=>i},raw:piece,headers:{'X-Content-SHA256'=>Digest::SHA256.hexdigest(piece)})
        end
        yield((i+1).to_f/total) if block_given?
      end
    end
    verify_file(request('upload_finish',space:space,body:{'uploadId'=>up}).fetch('file'),bytes,sha)
  end
  def verify_file(f,bytes,sha)
    raise Error,'Integridade do arquivo divergente' unless f['bytes']==bytes&&f['sha256']==sha
    f
  end
  def download(space,f,path)
    bytes=f.fetch('bytes');sha=f.fetch('sha256');tmp=path+'.partial-'+SecureRandom.hex(6)
    digest=Digest::SHA256.new;count=0
    begin
      File.open(tmp,'wb',0o600) do |out|
        request('download',space:space,query:{'id'=>f.fetch('id')},stream:true) do |r|
          r.read_body do |part|
            count+=part.bytesize;raise Error,'Tamanho excedido' if count>bytes
            digest.update(part);out.write(part)
          end
        end
      end
      raise Error,'Arquivo incompleto/alterado' unless count==bytes&&digest.hexdigest==sha
      File.rename(tmp,path)
    ensure
      File.delete(tmp) if File.exist?(tmp)
    end
  end
end
