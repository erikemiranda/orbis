# frozen_string_literal: true
require 'base64'
require 'tmpdir'
module WorkspaceNative
  # Local, bounded raster-only avatar processing. No remote URLs or user metadata.
  module AvatarPhoto
    MAX_INPUT = 20 * 1024 * 1024
    MAX_ENCODED = 48 * 1024
    SIZE = 128
    SOF = [0xc0,0xc1,0xc2,0xc3,0xc5,0xc6,0xc7,0xc9,0xca,0xcb,0xcd,0xce,0xcf].freeze
    def self.dimensions(data)
      if data.start_with?("\x89PNG\r\n\x1a\n".b) && data.bytesize>=24 && data.byteslice(12,4)=='IHDR'
        return [:png,*data.byteslice(16,8).unpack('NN')]
      end
      return nil unless data.start_with?("\xff\xd8".b)
      i=2
      while i+4<=data.bytesize
        return nil unless data.getbyte(i)==255
        i+=1 while data.getbyte(i)==255
        marker=data.getbyte(i);i+=1
        return nil if marker.nil?||marker==0xda||marker==0xd9
        next if marker==0x01||marker.between?(0xd0,0xd7)
        length=data.byteslice(i,2)&.unpack1('n')
        return nil unless length&&length>=2&&i+length<=data.bytesize
        if SOF.include?(marker)&&length>=8
          h,w=data.byteslice(i+3,4).unpack('nn');return [:jpeg,w,h]
        end
        i+=length
      end
      nil
    end
    def self.valid_encoded?(encoded)
      return false unless encoded.is_a?(String)&&!encoded.empty?&&encoded.bytesize<=MAX_ENCODED
      raw=Base64.strict_decode64(encoded);type,w,h=dimensions(raw)
      type==:jpeg&&w.between?(1,SIZE)&&h.between?(1,SIZE)
    rescue ArgumentError
      false
    end
    def self.encode_file(path)
      raise 'Escolha uma imagem JPEG ou PNG de até 20 MiB.' unless File.file?(path)&&File.size(path).between?(1,MAX_INPUT)
      raw=File.binread(path,MAX_INPUT+1);type,w,h=dimensions(raw)
      raise 'Imagem inválida ou grande demais (máximo de 16 megapixels).' unless type&&w.between?(1,8192)&&h.between?(1,8192)&&w*h<=16_000_000
      Dir.mktmpdir('orbis-avatar-') do |dir|
        input=File.join(dir,type==:jpeg ? 'input.jpg' : 'input.png');File.binwrite(input,raw)
        src=Wx::Image.new(input,type==:jpeg ? Wx::BITMAP_TYPE_JPEG : Wx::BITMAP_TYPE_PNG)
        raise 'Não foi possível carregar a imagem.' unless src.is_ok&&src.get_width==w&&src.get_height==h
        side=[w,h].min;crop=src.get_sub_image(Wx::Rect.new((w-side)/2,(h-side)/2,side,side)).scale(SIZE,SIZE)
        # New RGB-only object drops metadata, EXIF, color profiles and alpha.
        clean=Wx::Image.new(SIZE,SIZE);clean.set_data(crop.get_data)
        jpeg=File.join(dir,'avatar.jpg')
        [86,72,55,40].each do |quality|
          clean.set_option(Wx::IMAGE_OPTION_QUALITY,quality)
          raise 'Não foi possível converter a foto.' unless clean.save_file(jpeg,Wx::BITMAP_TYPE_JPEG)
          encoded=Base64.strict_encode64(File.binread(jpeg))
          return encoded if valid_encoded?(encoded)
        end
      end
      raise 'Não foi possível reduzir o tamanho da foto.'
    end
    def self.bitmap(encoded,size)
      return nil unless valid_encoded?(encoded)
      Dir.mktmpdir('orbis-avatar-preview-') do |dir|
        path=File.join(dir,'avatar.jpg');File.binwrite(path,Base64.strict_decode64(encoded));image=Wx::Image.new(path,Wx::BITMAP_TYPE_JPEG)
        if image.is_ok
          # A circular alpha mask at display time preserves the compatible
          # JPEG thumbnail on disk/in the profile, including older photos.
          side=[image.get_width,image.get_height].min
          scaled=image.get_sub_image(Wx::Rect.new((image.get_width-side)/2,(image.get_height-side)/2,side,side)).scale(size,size)
          scaled.init_alpha unless scaled.has_alpha?
          radius=size/2.0;center=(size-1)/2.0
          alpha=Array.new(size*size) do |i|
            dx=i%size-center;dy=i/size-center
            ((radius+0.5-Math.sqrt(dx*dx+dy*dy)).clamp(0.0,1.0)*255).round
          end.pack('C*')
          scaled.set_alpha_data(alpha)
          return Wx::Bitmap.new(scaled)
        end
      end
      nil
    rescue StandardError
      nil
    end
  end
end
