# frozen_string_literal: true
require_relative 'core'

module CompatFont
  MAP16 = (1..17).to_h { |n| [n, 0x8e+n] }.merge((18..21).to_h { |n| [n, 0xe0+n-18] }).freeze
  MAP8 = (1..13).to_h { |n| [n, 0x92+n] }.merge((14..21).to_h { |n| [n, 0x89+n-14] }).freeze

  def self.editor_json(path, height)
    data = JSON.parse(File.read(path, encoding: 'bom|utf-8'))
    check(data['Machine'] == 'mz2500' && data['MaskEnabled'] == false, 'Editor machine/mask')
    patterns = data.fetch('Patterns')
    check(patterns.size == 21, 'Expected 21 editor patterns')
    result = {}
    patterns.each do |p|
      name = p.fetch('Name')
      check(name.match?(/\APATTERN_\d{3}\z/), 'Pattern name')
      number = name.split('_').last.to_i
      check(!result.key?(number) && p['Width'] == 8 && p['Height'] == height, "Pattern shape #{name}")
      pixels = p.fetch('Pixels')
      check(pixels.size == 8*height && pixels.all? { |v| [0,15].include?(v) }, "Black/white pixels #{name}")
      result[number] = pixels.each_slice(8).map { |row| row.each_with_index.sum { |v,x| v.zero? ? 0 : 128 >> x } }
    end
    check(result.keys.sort == (1..21).to_a, 'Pattern numbers')
    result
  end

  def self.keisen(rom)
    p16 = editor_json(File.join(ROOT, 'inputs/keisen_16x8.json'), 16)
    p8 = editor_json(File.join(ROOT, 'inputs/keisen_8x8.json'), 8)
    front = rom.dup
    MAP16.each { |n,c| front[0x6000+c*32,16] = p16.fetch(n) }
    MAP8.each { |n,c| front[0x6018+c*32,8] = p8.fetch(n) }
    final = front.dup
    MAP16.each { |n,c| final[0x6010+c*32,8] = reduce_rows(p16.fetch(n)) }
    [front, final]
  end

  def self.fix_mid8(rom)
    out = rom.dup
    lost = []
    kana, = misaki
    # MZ-2000 uses inverse letters at these codes; MZ-2500 uses JIS kana.
    model_specific = {0xa0 => Array.new(8, 0)}.merge(kana.slice(0xa4, 0xa5, 0xb0))
    ([*0x20..0x7e]+[*0xa0..0xdf]).each do |c|
      rows = model_specific.fetch(c) { rom[0x6018+c*32,8] }
      lost << format('%02X',c) if rows.any?(&:odd?)
      out[0x6010+c*32,8] = rows.map { |v| v >> 1 }
    end
    [out, lost]
  end
end
