# frozen_string_literal: true
require 'json'
require 'digest'

module CompatFont
  ROOT = File.expand_path('..', __dir__)
  SIZE = 0x40000
  EXPECTED = {
    'base' => 'e85c1a833d1a3c7b582ed6fc662434cd2c09c7649c4134b96f2dbcd213a03e47',
    'keisen_front' => 'a02d84c532137b743fbcbca378c1a7b1fe3340ad1d77bb683594fdc13fffb189',
    'keisen' => '1a8a237ddcab0e4eb36e0d2cb768bcbebe69f3c13bfba29529e3f42bc481c3b5',
    'mz700' => '54046c2253f2c7c6b07cd8cc6c7e3a679899126f6453ea8e138c592ba65ec8f9',
    'final' => '51e9c7967413e7d97ca6ecbdf671e608279143e42d61b0d153636fd2155ffefe'
  }.freeze

  def self.check(condition, message)
    raise ArgumentError, message unless condition
  end

  def self.sha(rows)
    Digest::SHA256.hexdigest(rows.pack('C*'))
  end

  def self.read_json(relative)
    JSON.parse(File.read(File.join(ROOT, relative), encoding: 'bom|utf-8'))
  end

  def self.verify_source(folder)
    dir = File.join(ROOT, 'inputs', folder)
    File.readlines(File.join(dir, 'SHA256SUMS'), chomp: true).each do |line|
      hash, name = line.split
      check(Digest::SHA256.file(File.join(dir, name)).hexdigest == hash, "Input hash: #{name}")
    end
  end

  def self.reverse_bits(byte)
    byte.to_s(2).rjust(8, '0').reverse.to_i(2)
  end

  def self.reduce_rows(rows)
    rows.each_slice(2).map { |a, b| a | b }
  end

  def self.shinonome_read(name, width, count)
    text = File.binread(File.join(ROOT, 'inputs/shinonome', name))
    glyphs = {}
    text.scan(/^ENCODING (\d+)\n(?:[^\n]*\n){3}BITMAP\n((?:[.@]+\n){16})ENDCHAR/) do |number, body|
      n = number.to_i
      rows = body.lines(chomp: true)
      check(!glyphs.key?(n) && rows.all? { |r| r.size == width }, "Shinonome glyph #{n}")
      glyphs[n] = rows.map { |r| r.tr('.@', '01').to_i(2) }
    end
    check(glyphs.size == count, "Shinonome count #{name}")
    glyphs
  end

  def self.shinonome
    verify_source('shinonome')
    wide = shinonome_read('font_src.bit', 16, 6879)
    half = shinonome_read('latin.bit', 8, 221).merge(shinonome_read('half.bit', 8, 97))
    normal = ([*32..126] + [*161..223]).to_h { |c| [c, half.fetch(c)] }
    '円年月日時分秒〒市区町村人'.chars.each_with_index do |char, i|
      jis = char.encode('EUC-JP').unpack1('n') - 0x8080
      normal[0xf1 + i] = wide.fetch(jis).map do |row|
        (0...8).sum { |x| (row & (3 << (2 * x))).zero? ? 0 : 1 << x }
      end
    end
    [wide, normal]
  end

  def self.misaki
    verify_source('misaki')
    text = File.read(File.join(ROOT, 'inputs/misaki/misaki_gothic.bdf'), encoding: 'UTF-8').gsub("\r\n", "\n")
    glyphs = {}
    text.scan(/STARTCHAR .*?\n(.*?)ENDCHAR/m) do |match|
      block = match[0]
      n = block[/^ENCODING (\d+)$/, 1].to_i
      w, h, x, y = block[/^BBX (.*)$/, 1].split.map(&:to_i)
      rows = block.split("BITMAP\n", 2).last.lines(chomp: true)
      check(rows.size == h && w <= 8 && !glyphs.key?(n), "Misaki BBX #{n}")
      out = Array.new(8, 0)
      rows.each_with_index do |line, j|
        row = w.zero? ? 0 : line.to_i(16) >> (8 - w)
        target = 6 - (y + h) + j
        w.times do |i|
          next if (row & (1 << (w - 1 - i))).zero?
          check((0...8).cover?(x + i) && (0...8).cover?(target), "Misaki bounds #{n}")
          out[target] |= 128 >> (x + i)
        end
      end
      glyphs[n] = out
    end
    check(glyphs.size == 7171, 'Misaki count')
    table = {32 => [0] * 8}
    (33..126).each { |c| table[c] = glyphs.fetch(c + 0xfee0) }
    (0xa1..0xdf).each do |c|
      char = [c].pack('C').force_encoding('Windows-31J').encode('UTF-8').unicode_normalize(:nfkc)
      n = c == 0xde ? 0x309b : c == 0xdf ? 0x309c : char.ord
      table[c] = glyphs.fetch(n)
    end
    [table, glyphs]
  end

  JOINS = (0x90..0x9f).zip(%w[ULR DLR UDR UDL LR LR UD UD DR DL UR UL DR DL UR UL]).to_h.freeze
  MINI = {'A'=>'25755','B'=>'65656','C'=>'34443','D'=>'65556','E'=>'74647',
          'F'=>'74644','H'=>'55755','I'=>'72227','K'=>'55655','L'=>'44447',
          'M'=>'57755','N'=>'57555','O'=>'25552','Q'=>'25573','R'=>'65655',
          'S'=>'34216','T'=>'72222','X'=>'55255','1'=>'26227','2'=>'61247',
          '3'=>'61216','4'=>'55711'}.freeze
  NAMES = %w[NL SH SX EX ET EQ AK BL BS HT LF HM CL CR SO SI DE D1 D2 D3 D4 NK SN EB CN EM SB EC].freeze

  def self.line_rule(c, h)
    arms = JOINS.fetch(c)
    x0 = c == 0x97 ? 4 : 3
    y0 = c == 0x94 ? h / 8 : (h - 2) / 2
    Array.new(h) do |y|
      (0...8).sum do |x|
        if c >= 0x9c
          dx, dy = 2 * x - 7, 2 * y - h + 1
          a = 8 - (arms.include?('R') ? dx : -dx)
          b = h - (arms.include?('D') ? dy : -dy)
          on = if [0, 7].include?(x)
                 a == 1 && dy.abs == 1
               elsif [0, h - 1].include?(y)
                 b == 1 && dx.abs == 1
               else
                 (0.62..1.50).cover?((a / 8.0)**2 + (b.to_f / h)**2)
               end
        else
          on = ((x0..x0 + 1).cover?(x) && ((arms.include?('U') && y <= y0 + 1) || (arms.include?('D') && y >= y0))) ||
               ((y0..y0 + 1).cover?(y) && ((arms.include?('L') && x <= x0 + 1) || (arms.include?('R') && x >= x0)))
        end
        on ? 128 >> x : 0
      end
    end
  end

  def self.graphics(h)
    data = read_json('data/trial2500.json').to_h { |c, r| [c.to_i(16), h == 16 ? r : r.each_slice(2).map(&:last)] }
    JOINS.each_key { |c| data[c] = line_rule(c, h) }
    data[0xfe] = [170, 85] * (h / 2)
    br = data.fetch(0xe4)
    bl = br.map { |v| reverse_bits(v) }
    data.merge!(0xe5 => bl, 0xe6 => br.reverse, 0xe7 => bl.reverse)
    if h == 8
      NAMES.each_with_index do |pair, c|
        a, b = pair.chars.map { |letter| MINI.fetch(letter).chars.map(&:to_i) }
        data[c] = [0] + a.zip(b).map { |l, r| (l << 5) | (r << 1) } + [0, 0]
      end
    end
    data
  end

  def self.outline(letter)
    strokes = {'H'=>%w[10001 10001 11111 10001 10001], 'C'=>%w[01111 10000 10000 10000 01111]}.fetch(letter)
    core = []
    strokes.each_with_index { |row, y| row.chars.each_with_index { |v, x| core << [x + 1, y + 1] if v == '1' } }
    border = core.flat_map { |x, y| [-1, 0, 1].product([-1, 0, 1]).map { |dx, dy| [x + dx, y + dy] } }.uniq - core
    Array.new(8) { |y| (0...8).sum { |x| border.include?([x, y]) ? 128 >> x : 0 } }
  end

  def self.mz2000
    table, unicode_glyphs = misaki
    table.merge!(read_json('data/trial2000.json').to_h { |c, rows| [c.to_i(16), rows] })
    table[0x91] = unicode_glyphs.fetch(0xffe5)
    table[5], table[6] = outline('H'), outline('C')
    shared = graphics(8)
    {0x89=>0x92,0x8a=>0x93,0x90=>0x95,0x95=>0x99,0x96=>0x9b,0x97=>0x98,
     0x98=>0x9a,0x9a=>0x96,0x9b=>0x95,0x9c=>0x90,0x9d=>0x91,0x9e=>0x93,0x9f=>0x92}.each { |dst, src| table[dst] = shared.fetch(src) }
    table[0x8c] = [0,0,0,0,0,0x24,0x24,0xff]
    table[0x90] = [0,0,0xff,0xff,0,0,0,0]
    table[0x9b] = [0,0,0,0xff,0,0,0,0]
    inverse = {0xe0=>90,0x92=>85,0xa0=>86,0xa4=>87,0xa5=>88,0xb0=>89}
    15.times { |i| inverse[0xe1+i] = 65+i }
    10.times { |i| inverse[0xf0+i] = 48+i }
    5.times { |i| inverse[0xfa+i] = 80+i }
    inverse.each { |c, src| table[c] = table.fetch(src).map { |v| v ^ 255 } }
    table
  end

  def self.base_rom
    wide, normal = shinonome
    rom = Array.new(SIZE, 0)
    wide.each do |jis, rows|
      row, col = jis.divmod(256)
      first, addr = case row
                    when 0x21..0x28 then [0x21, 0]
                    when 0x30..0x4f then [0x30, 0x8000]
                    when 0x50..0x74 then [0x50, 0x20000]
                    else raise ArgumentError, 'JIS row'
                    end
      offset = addr + ((row-first)*96 + col-32)*32
      check((33..126).cover?(col) && offset + 32 <= SIZE, 'JIS offset')
      rom[offset, 32] = rows.map { |v| v >> 8 } + rows.map { |v| v & 255 }
    end
    [8,16].each do |h|
      table = normal.transform_values { |rows| h == 16 ? rows : reduce_rows(rows) }
      table[59] = table.fetch(59)[0,6] + [8,16] if h == 8
      table.merge!(graphics(h))
      table.each { |c, rows| rom[0x6000+c*32+(h == 8 ? 16 : 0), h] = rows }
    end
    mz2000.each { |c, rows| rom[0x6018+c*32,8] = rows }
    rom
  end
end
