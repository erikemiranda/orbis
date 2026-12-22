# frozen_string_literal: true
require 'rbconfig'
require 'fiddle'
require 'securerandom'
require 'tmpdir'
class NativeVoice
  LIMIT=300
  attr_reader :started
  def self.windows?;RbConfig::CONFIG['host_os'].match?(/mingw|mswin/);end
  def initialize
    raise 'Gravação pelo microfone disponível na edição Windows.' unless self.class.windows?
    @winmm=Fiddle.dlopen('winmm.dll')
    @mci=Fiddle::Function.new(@winmm['mciSendStringW'],[Fiddle::TYPE_VOIDP,Fiddle::TYPE_VOIDP,Fiddle::TYPE_INT,Fiddle::TYPE_VOIDP],Fiddle::TYPE_INT)
    @error=Fiddle::Function.new(@winmm['mciGetErrorStringW'],[Fiddle::TYPE_INT,Fiddle::TYPE_VOIDP,Fiddle::TYPE_INT],Fiddle::TYPE_INT)
    @alias="rubyvoice#{SecureRandom.hex(8)}";@path=File.join(Dir.tmpdir,"Audio-#{Time.now.strftime('%Y%m%d-%H%M%S')}-#{SecureRandom.hex(4)}.wav")
  end
  def send_mci(command)
    wide=command.encode('UTF-16LE').b+"\0\0";buffer="\0".b*1024
    err=@mci.call(Fiddle::Pointer[wide],Fiddle::Pointer[buffer],512,0)
    if err!=0
      @error.call(err,Fiddle::Pointer[buffer],512)
      msg=buffer.force_encoding('UTF-16LE').encode('UTF-8').split("\0").first
      raise "Microfone/áudio: #{msg} (#{err})"
    end
  end
  def start
    send_mci("open new type waveaudio alias #{@alias}")
    begin
      send_mci("set #{@alias} time format milliseconds")
      send_mci("set #{@alias} channels 1 samplespersec 44100 bitspersample 16 alignment 2 bytespersec 88200")
      send_mci("record #{@alias}")
      @started=Process.clock_gettime(Process::CLOCK_MONOTONIC)
    rescue StandardError
      cancel;raise
    end
  end
  def elapsed
    @started ? Process.clock_gettime(Process::CLOCK_MONOTONIC)-@started : 0
  end
  def finish
    raise 'Segure um pouco mais para gravar.' if elapsed<0.2
    send_mci("stop #{@alias}")
    send_mci("save #{@alias} \"#{@path.tr('/','\\')}\"")
    send_mci("close #{@alias}")
    @started=nil
    raise 'Gravação vazia' unless File.file?(@path)&&File.size(@path)>44
    @path
  rescue StandardError
    cancel;raise
  end
  def cancel
    begin;send_mci("stop #{@alias}");rescue;end
    begin;send_mci("close #{@alias}");rescue;end
    File.delete(@path) if File.exist?(@path);@started=nil
  end
end
class NativeAudio
  def initialize(path)
    @voice=NativeVoice.new;@alias="rubyplay#{SecureRandom.hex(8)}";@path=path
    @voice.send_mci("open \"#{path.tr('/','\\')}\" alias #{@alias}")
  end
  def play;@voice.send_mci("play #{@alias}");end
  def pause;@voice.send_mci("pause #{@alias}");end
  def stop;@voice.send_mci("stop #{@alias}");@voice.send_mci("seek #{@alias} to start");end
  def close
    begin;@voice.send_mci("close #{@alias}");rescue StandardError;end
    File.delete(@path) if File.file?(@path)
  end
end
