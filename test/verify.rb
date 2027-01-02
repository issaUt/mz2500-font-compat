#!/usr/bin/env ruby
# frozen_string_literal: true
require 'tmpdir'
require 'open3'
require_relative '../build'
require_relative '../package'

checks = 0
verify = lambda do |name, &test|
  test.call
  checks += 1
  puts "OK #{name}"
end
assert = ->(v, message) { raise message unless v }
stages, report = CompatFont.pipeline
rom = stages.fetch('final')

verify.call('five reference hashes and region boundaries') do
  CompatFont::EXPECTED.each { |name, hash| assert.call(CompatFont.sha(stages.fetch(name))==hash,name) }
end
verify.call('JIS table, ANK F8-FD and 256 KiB') do
  assert.call(rom.size==262144,'size')
  _,normal = CompatFont.shinonome
  '〒市区町村人'.chars.each_with_index do |_ch,i|
    c=0xf8+i
    assert.call(rom[0x6000+c*32,16]==normal.fetch(c),format('F%X',8+i))
  end
end
verify.call('all 42 JSON patterns are placed without horizontal reversal') do
  [[16,CompatFont::MAP16,0],[8,CompatFont::MAP8,24]].each do |h,mapping,add|
    path=File.join(CompatFont::ROOT,"inputs/keisen_#{h==16 ? '16x8' : '8x8'}.json")
    patterns=JSON.parse(File.read(path,encoding:'bom|utf-8')).fetch('Patterns')
    mapping.each do |n,c|
      p=patterns.find { |item| item['Name']==format('PATTERN_%03d',n) }
      h.times do |y|
        8.times do |x|
          bit=rom[0x6000+c*32+add+y]&(128>>x)
          assert.call((bit>0)==(p['Pixels'][y*8+x]>0),"JSON pixel #{h}/#{n}/#{x}/#{y}")
        end
      end
    end
  end
end
verify.call('editor rejects duplicate names, wrong dimensions, and non-monochrome pixels') do
  source=CompatFont.read_json('inputs/keisen_8x8.json')
  [lambda { |j| j['Patterns'][1]['Name']=j['Patterns'][0]['Name'] },
   lambda { |j| j['Patterns'][0]['Width']=16 },
   lambda { |j| j['Patterns'][0]['Pixels'][0]=8 }].each do |mutation|
    data=Marshal.load(Marshal.dump(source))
    mutation.call(data)
    Dir.mktmpdir do |dir|
      path=File.join(dir,'pattern.json')
      File.write(path,JSON.generate(data))
      rejected=false
      begin
        CompatFont.editor_json(path,8)
      rescue ArgumentError
        rejected=true
      end
      assert.call(rejected,'malformed editor input accepted')
    end
  end
end
verify.call('MZ-2000 inverse digits and scattered inverse alphabet') do
  back=->(c) { rom[0x6018+c*32,8] }
  10.times { |i| assert.call(back[0xf0+i]==back[48+i].map { |v|v^255 },'inverse digit') }
  {0xe0=>90,0x92=>85,0xa0=>86,0xa4=>87,0xa5=>88,0xb0=>89}.each do |c,src|
    assert.call(back[c]==back[src].map { |v|v^255 },'inverse letter')
  end
end
verify.call('MZ-2500 kana codes stay separate from MZ-2000 inverse letters') do
  kana, = CompatFont.misaki
  {0xa0=>Array.new(8,0),0xa4=>kana.fetch(0xa4),0xa5=>kana.fetch(0xa5),0xb0=>kana.fetch(0xb0)}.each do |c,rows|
    assert.call(rom[0x6010+c*32,8]==rows.map { |v| v >> 1 },'model kana mapping')
  end
  assert.call(rom[0x7610,8]==[0,0,64,63,0,0,0,0],'long vowel')
end
verify.call('MZ700 alphabet, Noto bitmaps, double diagonals and full coverage') do
  cg=stages.fetch('mz700')
  26.times { |i| assert.call(cg[0x4400+(1+i)*8,8]==cg[0x6018+(65+i)*32,8],'CG alphabet') }
  noto=CompatFont.read_json('data/noto8.json').fetch('glyphs')
  assert.call(noto.size==76 && noto.values.all? { |g|g.size==8 && g.all? { |v|(0..255).cover?(v) } },'Noto bitmap format')
  assert.call(cg[0x5c08,8]==noto.fetch('ち'),'CG hiragana')
  [0x66,0x67].zip(['/','\\']).each { |c,s| assert.call(cg[0x4400+c*8,8]==CompatFont.diagonal(true,s),'double diagonal') }
end
verify.call('MZ700 all sixteen mosaic combinations and isolated change range') do
  16.times do |mask|
    8.times do |y|
      8.times do |x|
        quadrant = (y >= 5 ? 2 : 0) + (x >= 5 ? 1 : 0)
        on = [1,2,3,5,6,7].include?(x) && [1,2,3,5,6,7].include?(y) && (mask & (1 << quadrant)) != 0
        assert.call(((rom[0x5f80+mask*8+y] & (128 >> x)) != 0) == on,'mosaic pixel')
      end
    end
  end
  previous=rom.dup
  previous[0x5f88,120]=CompatFont.read_json('data/legacy-mosaic-0.1.1.json').fetch('bytes')
  assert.call(CompatFont.sha(previous)=='73a21c3c17ca012e8618722f831c9632f0ee1ceb6fcbdf5e9ddeff8960029c7b','unrelated bytes changed since 0.1.1')
end
verify.call('PCG expansion input stays within an 8-bit value') do
  ([*0x20..0x7e]+[*0xa0..0xdf]).each do |c|
    rom[0x6010+c*32,8].each do |v|
      assert.call(v<128 && (v|(v*2)|(v/2))<=255,'PCG overflow')
    end
  end
  assert.call(report['mid8_right_edge_lost_codes'].empty?,'documented truncation')
end
verify.call('five small punctuation glyphs have blank outer columns; all other bytes are unchanged') do
  expected={0xb5=>[0,0,0,0,0,64,32,0],0xb8=>[32,80,32,0,0,0,0,0],
            0xb9=>[0,0,0,16,0,0,0,0],0xbc=>[80,40,0,0,0,0,0,0],
            0xbd=>[0,0,0,0,32,80,32,0]}
  expected.each do |code, rows|
    assert.call(rom[0x5c00+(code-128)*8,8]==rows,'punctuation shape')
    assert.call(rows.all? { |v| (v&0x81).zero? },'outer column used')
  end
  original=rom.dup
  legacy=CompatFont.read_json('data/legacy-mosaic-0.1.1.json')
  original[0x5f88,120]=legacy.fetch('bytes')
  [0xa0,0xa4,0xa5,0xb0].each do |c|
    original[0x6010+c*32,8]=rom[0x6018+c*32,8].map { |v| v >> 1 }
  end
  noto=CompatFont.read_json('data/noto8.json').fetch('glyphs')
  {0xb5=>0x3001,0xb8=>0x309c,0xb9=>0x30fb,0xbc=>0x309b,0xbd=>0x3002}.each do |code, u|
    original[0x5c00+(code-128)*8,8]=noto.fetch([u].pack('U'))
  end
  assert.call(CompatFont.sha(original)=='5aa58369eaf7e0be528101ee22695f2dd519e840aa5b23607bdfcd538c127ffd','unrelated bytes changed')
end
verify.call('fresh output from a different working directory is identical') do
  Dir.mktmpdir do |dir|
    command=[RbConfig.ruby,File.join(CompatFont::ROOT,'build.rb'),'--output',File.join(dir,'out')]
    output,status=Open3.capture2e(*command,chdir:dir)
    assert.call(status.success?,output)
    assert.call(File.binread(File.join(dir,'out/KANJI_COMPAT.ROM'))==rom.pack('C*'),'clean build bytes')
  end
end
verify.call('source ZIP excludes Git metadata and local-only paths') do
  %w[.git/config .git/objects/secret tmp/private.txt .env out/stages/base.ROM dist/private.ROM local-archive/HANDOVER_mz700cg.md MIGRATION.md].each do |name|
    assert.call(!CompatFont.source_member?(name),"local file included: #{name}")
  end
  files=CompatFont.source_files
  %w[LICENSE CREDITS.md README.md VERSION inputs.lock.json build.rb release.rb
     .github/workflows/verify.yml data/mz700-overrides.json out/KANJI_COMPAT.ROM].each do |name|
    assert.call(files.key?(name),"source file missing: #{name}")
  end
  assert.call(files.keys.none? { |name| name.include?('HANDOVER') || name.start_with?('.git/') },'private source file')
  Dir.mktmpdir do |dir|
    paths=[File.join(dir,'a.zip'),File.join(dir,'b.zip')]
    paths.each { |path| CompatFont.write_zip(path,{'VERSION'=>File.join(CompatFont::ROOT,'VERSION')}) }
    assert.call(File.binread(paths[0])==File.binread(paths[1]),'ZIP timestamps differ')
  end
end
puts "#{checks} checks passed"
