# frozen_string_literal: true
# QR Code byte mode, L error correction, fixed mask 0. Pattern placement and
# Reed-Solomon block tables adapted from QRCode for JavaScript (Kazuhiko Arase,
# 2009), distributed under the license in QRCode-LICENSE.txt.
module WorkspaceNative
  module PairingQR
    VERSIONS=[
      [8,[[2,121,97]],[6,24,42]],
      [10,[[2,86,68],[2,87,69]],[6,28,50]],
      [15,[[5,109,87],[1,110,88]],[6,26,48,70]]
    ].freeze
    module_function
    def multiply(a,b)
      result=0
      while b>0
        result^=a if b.odd?
        b>>=1;a<<=1;a^=0x11d if a>=256
      end
      result
    end
    def generator(n)
      poly=[1];root=1
      n.times do
        out=Array.new(poly.length+1,0)
        poly.each_with_index{|v,i|out[i]^=v;out[i+1]^=multiply(v,root)}
        poly=out;root=multiply(root,2)
      end
      poly
    end
    def parity(bytes,n)
      gen=generator(n);poly=bytes+Array.new(n,0)
      bytes.size.times do |i|
        f=poly[i];next if f==0
        gen.each_with_index{|v,j|poly[i+j]^=multiply(v,f)}
      end
      poly.last(n)
    end
    def bch(data,shift,poly)
      d=data<<shift
      d^=poly<<(d.bit_length-poly.bit_length) while d.bit_length>=poly.bit_length
      (data<<shift)|d
    end
    def encode(value)
      bytes=value.to_s.b.bytes
      choice=VERSIONS.find{|v,groups,_|4+(v<10 ? 8 : 16)+bytes.size*8<=groups.sum{|count,_,data|count*data}*8}
      raise ArgumentError,'Código grande demais para QR' unless choice
      version,groups,centres=choice
      blocks=groups.flat_map{|count,total,data|Array.new(count){[total,data]}}
      capacity=blocks.sum{|_,data|data};bits=[]
      push=->(num,count){(count-1).downto(0){|i|bits<<((num>>i)&1)}}
      push.call(4,4);push.call(bytes.size,version<10 ? 8 : 16);bytes.each{|v|push.call(v,8)}
      [4,capacity*8-bits.size].min.times{bits<<0};bits<<0 until (bits.size%8).zero?
      data=bits.each_slice(8).map{|arr|arr.reduce(0){|v,b|(v<<1)|b}}
      until data.size==capacity;data<<0xec;data<<0x11 if data.size<capacity;end
      dc=[];ec=[];offset=0
      blocks.each{|total,count|d=data[offset,count];offset+=count;dc<<d;ec<<parity(d,total-count)}
      stream=[];[dc,ec].each{|arr|arr.map(&:length).max.times{|i|arr.each{|block|stream<<block[i] if i<block.length}}}
      n=version*4+17;m=Array.new(n){Array.new(n)}
      [[0,0],[n-7,0],[0,n-7]].each do |row,col|
        (-1..7).each do |r|
          (-1..7).each do |c|
            next unless (row+r).between?(0,n-1)&&(col+c).between?(0,n-1)
            m[row+r][col+c]=((0..6).include?(r)&&[0,6].include?(c))||((0..6).include?(c)&&[0,6].include?(r))||((2..4).include?(r)&&(2..4).include?(c))
          end
        end
      end
      centres.each{|r|centres.each{|c|next unless m[r][c].nil?;(-2..2).each{|i|(-2..2).each{|j|m[r+i][c+j]=i.abs==2||j.abs==2||(i==0&&j==0)}}}}
      (8...n-8).each{|i|m[i][6]=i.even? if m[i][6].nil?;m[6][i]=i.even? if m[6][i].nil?}
      vbits=bch(version,12,0x1f25)
      18.times{|i|v=(vbits>>i)&1==1;m[i/3][i%3+n-11]=v;m[i%3+n-11][i/3]=v}
      format=bch(8,10,0x537)^0x5412
      15.times do |i|
        bit=((format>>i)&1)==1
        r=i<6 ? i : (i<8 ? i+1 : n-15+i);m[r][8]=bit
        c=i<8 ? n-i-1 : (i==8 ? 7 : 14-i);m[8][c]=bit
      end
      m[n-8][8]=true
      idx=0;col=n-1;up=true
      while col>0
        col-=1 if col==6
        range=up ? (n-1).downto(0) : 0.upto(n-1)
        range.each do |r|
          [col,col-1].each do |c|
            next unless m[r][c].nil?
            dark=idx<stream.length*8&&((stream[idx/8]>>(7-idx%8))&1)==1
            m[r][c]=dark^((r+c).even?);idx+=1
          end
        end
        up=!up;col-=2
      end
      m
    end
  end
end
