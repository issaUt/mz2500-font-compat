# frozen_string_literal: true
require 'zlib'
require_relative 'core'

module CompatFont
  def self.punctuation_preview(rom, path)
    width, height = 480, 548
    pixels = Array.new(height) { Array.new(width,0) }
    text = lambda do |x,y,string|
      string.bytes.each_with_index do |c,n|
        rom[0x6018+c*32,8].each_with_index do |row,j|
          8.times do |i|
            next if (row&(128>>i)).zero?
            2.times { |dy| 2.times { |dx| pixels[y+j*2+dy][x+n*16+i*2+dx]=2 } }
          end
        end
      end
    end
    text[16,12,'CODE']
    text[176,12,'BEFORE']
    text[336,12,'AFTER']
    labels={0xb5=>['comma',0x3001],0xb8=>['circle',0x309c],0xb9=>['dot',0x30fb],
            0xbc=>['marks',0x309b],0xbd=>['stop',0x3002]}
    noto=read_json('data/noto8.json').fetch('glyphs')
    labels.each_with_index do |(code,(name,u)),n|
      y=44+n*96
      text[16,y+12,format('%02X',code)]
      text[16,y+36,name]
      before=noto.fetch([u].pack('U'))
      after=rom[0x5c00+(code-128)*8,8]
      [[176,before],[336,after]].each do |x,rows|
        9.times do |i|
          65.times { |d| pixels[y+i*8][x+d]=3; pixels[y+d][x+i*8]=3 }
        end
        rows.each_with_index do |row,j|
          8.times do |i|
            next if (row&(128>>i)).zero?
            7.times { |dy| 7.times { |dx| pixels[y+j*8+dy+1][x+i*8+dx+1]=1 } }
          end
        end
      end
    end
    text[16,528,'bit7=LEFT  bit0=RIGHT']
    data=pixels.map { |row| "\0".b+row.pack('C*') }.join
    png="\x89PNG\r\n\x1a\n".b
    png << png_chunk('IHDR',[width,height,8,3,0,0,0].pack('NNC5'))
    png << png_chunk('PLTE',['101925e8eff35ce0c0394b59'].pack('H*'))
    png << png_chunk('IDAT',Zlib::Deflate.deflate(data,9)) << png_chunk('IEND',''.b)
    File.binwrite(path,png)
  end

  def self.png_chunk(tag, data)
    [data.bytesize].pack('N') + tag.b + data.b + [Zlib.crc32(tag.b + data.b)].pack('N')
  end

  def self.preview(rom, glyphs, h, path)
    width = 194
    height = 12 + 16*(h+3)
    pixels = Array.new(height) { Array.new(width, 0) }
    put = lambda do |x,y,rows,color|
      rows.each_with_index do |row,j|
        8.times { |i| pixels[y+j][x+i] = color if (row & (128>>i))>0 }
      end
    end
    labels = '0123456789ABCDEF'.bytes.map { |c| rom[0x6018+c*32,8] }
    16.times do |n|
      put[14+n*11,1,labels[n],2]
      put[1,12+n*(h+3),labels[n],2]
    end
    glyphs.each_with_index { |rows,c| put[14+(c%16)*11,12+(c/16)*(h+3),rows,1] }
    scale = 4
    data = pixels.map { |row| ("\0".b + row.flat_map { |v| [v]*scale }.pack('C*'))*scale }.join
    png = "\x89PNG\r\n\x1a\n".b
    png << png_chunk('IHDR',[width*scale,height*scale,8,3,0,0,0].pack('NNC5'))
    png << png_chunk('PLTE',['101925e8eff35ce0c0'].pack('H*'))
    png << png_chunk('IDAT',Zlib::Deflate.deflate(data,9))
    png << png_chunk('IEND',''.b)
    File.binwrite(path,png)
  end
end
