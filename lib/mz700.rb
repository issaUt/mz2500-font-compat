# frozen_string_literal: true
require_relative 'core'

module CompatFont
  def self.draw(rows)
    check(rows.size == 8 && rows.all? { |r| r.match?(/\A[.#]{8}\z/) }, '8x8 drawing')
    rows.map { |r| r.tr('.#','01').to_i(2) }
  end

  def self.block(x0,y0,x1,y1)
    Array.new(8) { |y| (0...8).sum { |x| (x0..x1).cover?(x) && (y0..y1).cover?(y) ? 128 >> x : 0 } }
  end

  def self.combine(*rows)
    rows.transpose.map { |values| values.reduce(0,:|) }
  end

  def self.triangle(corner)
    Array.new(8) do |y|
      case corner
      when :tr then (1<<(8-y))-1
      when :tl then ((1<<(8-y))-1)<<y
      when :br then (1<<(y+1))-1
      when :bl then ((1<<(y+1))-1)<<(7-y)
      end
    end
  end

  def self.arc(corner)
    points = {
      tl: [[2,7],[2,6],[2,5],[3,4],[4,3],[5,2],[6,2],[7,2]],
      tr: [[5,7],[5,6],[5,5],[4,4],[3,3],[2,2],[1,2],[0,2]],
      bl: [[2,0],[2,1],[2,2],[3,3],[4,4],[5,5],[6,6],[7,6]],
      br: [[5,0],[5,1],[5,2],[4,3],[3,4],[2,5],[1,6],[0,6]]
    }.fetch(corner)
    rows = [0]*8
    points.each { |x,y| rows[y] |= 128>>x }
    rows
  end

  def self.diagonal(double, slope)
    values = slope == '/' ? (double ? [5,11] : [7]) : (double ? [-3,3] : [0])
    Array.new(8) { |y| (0...8).sum { |x| values.include?(slope == '/' ? x+y : x-y) ? 128>>x : 0 } }
  end

  def self.connection(g)
    [[0,1].any? { |y| (g[y]&0x18)>0 }, [6,7].any? { |y| (g[y]&0x18)>0 },
     [3,4].any? { |y| (g[y]&0xc0)>0 }, [3,4].any? { |y| (g[y]&3)>0 }]
  end

  def self.mz700(rom)
    back = ->(c) { rom[0x6018+c*32,8] }
    g = read_json('data/graphics700.json').transform_values { |rows| draw(rows) }
    g['ARROW_L'] = g.fetch('ARROW_R').map { |v| reverse_bits(v) }
    g['ARROW_D'] = g.fetch('ARROW_U').reverse
    mesh = g.fetch('MESH')
    hline = ->(y) { block(0,y,7,y) }
    vline = ->(x) { block(x,0,x,7) }
    blocks = {
      0x30=>hline[1],0x31=>vline[1],0x32=>combine(vline[0],hline[7]),0x33=>combine(vline[7],hline[7]),
      0x34=>hline[3],0x35=>vline[3],0x36=>block(0,0,7,1),0x37=>block(0,0,1,7),
      0x38=>vline[5],0x39=>hline[5],0x3a=>block(0,4,7,7),0x3b=>block(4,0,7,7),
      0x3c=>hline[7],0x3d=>vline[7],0x3e=>block(0,6,7,7),0x3f=>block(6,0,7,7),
      0x70=>hline[0],0x71=>vline[0],0x72=>combine(vline[0],hline[0]),0x73=>combine(vline[7],hline[0]),
      0x74=>hline[2],0x75=>vline[2],0x76=>diagonal(false,'/'),0x77=>diagonal(false,'\\'),
      0x78=>hline[4],0x79=>vline[4],0x7a=>block(0,0,7,3),0x7b=>block(0,0,3,7),
      0x7c=>hline[6],0x7d=>vline[6],0x7e=>block(0,5,7,7),0x7f=>block(5,0,7,7)
    }
    set0 = {0=>[0]*8}
    26.times { |i| set0[1+i] = back[65+i] }
    10.times { |i| set0[0x20+i] = back[48+i] }
    {0x2a=>'-',0x2b=>'=',0x2c=>';',0x2d=>'/',0x2e=>'.',0x2f=>',',0x49=>'?',0x4f=>':',
     0x51=>'<',0x52=>'[',0x54=>']',0x55=>'@',0x57=>'>',0x59=>'\\',0x61=>'!',0x62=>'"',
     0x63=>'#',0x64=>'$',0x65=>'%',0x68=>'(',0x69=>')',0x6a=>'+',0x6b=>'*'}.each { |c,ch| set0[c] = back[ch.ord] }
    set0.merge!(blocks)
    set0.merge!({
      0x40=>g.fetch('ARROW_R'),0x41=>g.fetch('SPADE'),0x42=>triangle(:tr),0x43=>[255]*8,0x44=>g.fetch('DIAMOND'),
      0x45=>g.fetch('ARROW_L'),0x46=>g.fetch('CLUB'),0x47=>g.fetch('CIRCLE_F'),0x48=>g.fetch('CIRCLE_O'),
      0x4a=>draw(%w[..####.. .#....#. #.####.# #.#..#.# #.#..#.# #.####.# .#....#. ..####..]),
      0x4b=>arc(:tl),0x4c=>arc(:tr),0x4d=>triangle(:bl),0x4e=>triangle(:br),
      0x50=>g.fetch('ARROW_U'),0x53=>g.fetch('HEART'),0x56=>triangle(:tl),
      0x58=>mesh.map { |v| v&0xf0 },0x5a=>mesh,0x5b=>combine(triangle(:tl),triangle(:br)),
      0x60=>g.fetch('PI'),0x66=>diagonal(true,'/'),0x67=>diagonal(true,'\\'),
      0x6c=>combine(triangle(:tr),triangle(:bl)),0x6d=>combine(diagonal(false,'/'),diagonal(false,'\\')),
      0x6e=>arc(:br),0x6f=>arc(:bl)
    })
    want = {'┼'=>[1,1,1,1],'└'=>[1,0,0,1],'┘'=>[1,0,1,0],'├'=>[1,1,0,1],'┴'=>[1,0,1,1],
            '┌'=>[0,1,0,1],'┐'=>[0,1,1,0],'┤'=>[1,1,1,0],'┬'=>[0,1,1,1]}
    found = {}
    ([*0x89..0x90]+[*0x93..0x9f]).each do |c|
      want.each { |name, w| found[name] ||= back[c] if connection(back[c]) == w.map { |v| v == 1 } }
    end
    check(found.size == 9, 'MZ700 line connections not found')
    {0x1b=>'┼',0x1c=>'└',0x1d=>'┘',0x1e=>'├',0x1f=>'┴',0x5c=>'┌',0x5d=>'┐',0x5e=>'┤',0x5f=>'┬'}.each { |c,name| set0[c] = found.fetch(name) }
    check(set0.keys.sort == (0..0x7f).to_a, 'MZ700 set0 coverage')
    noto = read_json('data/noto8.json').fetch('glyphs')
    chars = '↓ちこそしいはきくにまのりもみらせたすとかなひてさんつろけ「ぁゃわぬふあうえおやゆよほへれめるねむ」ぃゅを、ぅょ゜・ぇっ゛。ぉー'
    check(chars.size == 64, 'Hiragana mapping')
    set1 = chars.chars.each_with_index.to_h { |ch,i| [0x80+i, i.zero? ? g.fetch('ARROW_D') : noto.fetch(ch)] }
    boxed = lambda do |letter|
      rows = back[letter.ord]
      [255]+(1..6).map { |y| 0x80|(rows[y]&0x7e)|1 }+[255]
    end
    set1.merge!({
      0xc0=>draw(%w[...##... ...##... ...##... .######. ..####.. ...##... .######. ........]),
      0xc1=>g.fetch('ARROW_D'),0xc2=>g.fetch('ARROW_U'),0xc3=>g.fetch('ARROW_R'),0xc4=>g.fetch('ARROW_L'),
      0xc5=>boxed['H'],0xc6=>boxed['C'],0xc7=>g.fetch('UFO'),
      0xc8=>draw(%w[...##... ...##... .######. ...##... ..#..#.. .#....#. ........ ........]),
      0xc9=>draw(%w[..####.. .#....#. #.#..#.# #......# .#.##.#. ..####.. ........ ........]),0xcf=>g.fetch('FACE')
    })
    (0xca..0xce).each_with_index { |c,i| set1[c] = i.odd? ? combine(blocks.fetch(0x30+i),mesh) : blocks.fetch(0x30+i) }
    '日月火水木金土生年時分秒円'.chars.each_with_index { |ch,i| set1[0xd0+i] = noto.fetch(ch) }
    set1[0xdd] = back[0x91]
    set1[0xde] = draw(%w[...##... ..#..#.. ..#..... .#####.. ..#..... ..#..... .#####.. ........])
    set1[0xdf] = g.fetch('SNAKE')
    (0xe0..0xef).each_with_index { |c,i| set1[c] = combine(blocks.fetch(0x70+i),mesh) }
    set1[0xf0] = [0]*8
# Four independent 3x3 rectangles; bit order TL, TR, BL, BR.
(0xf1..0xff).each do |c|
  mask = c & 15
  set1[c] = Array.new(8) do |y|
    top = (1..3).cover?(y)
    bottom = (5..7).cover?(y)
    ((top && (mask & 1) != 0 || bottom && (mask & 4) != 0) ? 0x70 : 0) |
      ((top && (mask & 2) != 0 || bottom && (mask & 8) != 0) ? 0x07 : 0)
  end
end
    # Preserve the inherited Noto data while allowing explicit geometric fixes.
    misaki_glyphs = nil
    read_json('data/mz700-overrides.json').each do |code, entry|
      c = Integer(code,16)
      if entry['font'] == 'misaki'
        misaki_glyphs ||= misaki.last
        rows = misaki_glyphs.fetch(Integer(entry.fetch('unicode'),16))
        shift = entry.fetch('shift_right',0)
        check(shift.is_a?(Integer) && (0..7).cover?(shift), 'MZ700 override shift')
        check(rows.all? { |v| (v & ((1<<shift)-1)).zero? }, 'MZ700 override shift would lose pixels')
        rows = rows.map { |v| v >> shift }
      else
        check(!entry.key?('font'), 'Unknown MZ700 override font')
        rows = entry.fetch('rows')
      end
      check((0x80..0xff).cover?(c) && rows.size == 8 &&
            rows.all? { |v| v.is_a?(Integer) && (0..255).cover?(v) }, 'MZ700 override')
      set1[c] = rows
    end
    check(set1.keys.sort == (0x80..0xff).to_a, 'MZ700 set1 coverage')
    out = rom.dup
    set0.each { |c,rows| out[0x4400+c*8,8] = rows }
    set1.each { |c,rows| out[0x5c00+(c-0x80)*8,8] = rows }
    out
  end
end
