# frozen_string_literal: true
require 'fiddle'
require 'rbconfig'
module SecretStore
  def self.available?;RbConfig::CONFIG['host_os'].match?(/mingw|mswin/) && Fiddle::SIZEOF_VOIDP==8;end
  def self.convert(data,encrypt)
    raise 'Credenciais persistentes são protegidas pelo Windows.' unless available?
    raise 'Credencial inválida' unless data.bytesize.between?(1,65536)
    crypt=Fiddle.dlopen('crypt32.dll');kernel=Fiddle.dlopen('kernel32.dll')
    fn=Fiddle::Function.new(crypt[encrypt ? 'CryptProtectData' : 'CryptUnprotectData'],[Fiddle::TYPE_VOIDP,Fiddle::TYPE_VOIDP,Fiddle::TYPE_VOIDP,Fiddle::TYPE_VOIDP,Fiddle::TYPE_VOIDP,Fiddle::TYPE_INT,Fiddle::TYPE_VOIDP],Fiddle::TYPE_INT)
    free=Fiddle::Function.new(kernel['LocalFree'],[Fiddle::TYPE_VOIDP],Fiddle::TYPE_VOIDP)
    memory=Fiddle::Pointer.malloc(data.bytesize);memory[0,data.bytesize]=data
    input=Fiddle::Pointer.malloc(16);input[0,16]=[data.bytesize,memory.to_i].pack('L<x4Q<')
    output=Fiddle::Pointer.malloc(16);output[0,16]="\0"*16
    ok=fn.call(input,0,0,0,0,1,output)
    size,ptr=output[0,16].unpack('L<x4Q<')
    raise 'Não foi possível proteger a sessão do Windows.' unless ok!=0&&size.between?(1,65536)&&ptr!=0
    Fiddle::Pointer.new(ptr)[0,size]
  ensure
    memory[0,data.bytesize]="\0"*data.bytesize if memory
    free.call(ptr) if ptr&&ptr!=0&&free
  end
  def self.encrypt(value);convert(value.b,true);end
  def self.decrypt(value);convert(value,false).force_encoding('UTF-8');end
end
