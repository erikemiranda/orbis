require 'wx'
require_relative '../src/avatar_photo'
require 'tmpdir'
Wx::App.run do
  Dir.mktmpdir('avatar-fixture-') do |dir|
    source=File.join(dir,'source.png')
    image=Wx::Image.new(300,200)
    rgb=Array.new(200){|y|Array.new(300){|x| x<50||x>=250 ? "\xff\x00\x00".b : "\x24\xc0\x80".b}.join}.join
    image.set_data(rgb)
    raise 'fixture save' unless image.save_file(source,Wx::BITMAP_TYPE_PNG)
    bytes=WorkspaceNative::AvatarPhoto.encode_file(source);a=WorkspaceNative::AvatarPhoto
    raise 'invalid avatar' unless a.valid_encoded?(bytes)&&a.dimensions(Base64.strict_decode64(bytes))==[:jpeg,128,128]
    raise 'source removed' unless File.file?(source)
    raise 'preview failed' unless a.bitmap(bytes,34)&.is_ok
    raise 'oversize encoded accepted' if a.valid_encoded?('a'*50000)
    raise 'non Jpeg accepted' if a.valid_encoded?(Base64.strict_encode64(File.binread(source)))
    png=File.binread(source);png[16,8]=[100000,100000].pack('NN');fake=File.join(dir,'bomb.png');File.binwrite(fake,png)
    begin;a.encode_file(fake);raise 'ADMITTED dimensions';rescue RuntimeError=>e;raise unless e.message.include?('megapixels');end
    puts 'PASS native avatar center-crop/jpeg/redecode/bounds/source retained'
  end
  exit_main_loop
end
