#!/usr/bin/env ruby
# frozen_string_literal: true
require 'optparse'
require 'fileutils'
require_relative 'lib/core'
require_relative 'lib/keisen'
require_relative 'lib/mz700'
require_relative 'lib/preview'

module CompatFont
  def self.verify_inputs
    manifest = read_json('inputs.lock.json')
    manifest.each do |name, expected|
      check(Digest::SHA256.file(File.join(ROOT,name)).hexdigest == expected, "Input hash: #{name}")
    end
    manifest
  end

  def self.changed(before, after)
    check(before.size == SIZE && after.size == SIZE, 'ROM size')
    before.each_index.select { |i| before[i] != after[i] }
  end

  def self.pipeline
    inputs = verify_inputs
    base = base_rom
    front, keisen_rom = keisen(base)
    cg = mz700(keisen_rom)
    final, lost = fix_mid8(cg)
    stages = {'base'=>base,'keisen_front'=>front,'keisen'=>keisen_rom,'mz700'=>cg,'final'=>final}
    stages.each do |name, rom|
      check(rom.size == SIZE && rom.all? { |b| b.is_a?(Integer) && (0..255).cover?(b) }, "Invalid ROM #{name}")
      check(sha(rom) == EXPECTED.fetch(name), "Reference hash differs at #{name}: #{sha(rom)}")
    end
    allowed = MAP16.values.flat_map { |c| (0x6000+c*32...0x6018+c*32).to_a } +
              MAP8.values.flat_map { |c| (0x6018+c*32...0x6020+c*32).to_a }
    check((changed(base,keisen_rom)-allowed).empty?, 'Keisen changed an unrelated byte')
    check(changed(keisen_rom,cg).all? { |i| (0x4400...0x4800).cover?(i)||(0x5c00...0x6000).cover?(i) }, 'CG region')
    check(changed(cg,final).all? { |i| (0x6000...0x8000).cover?(i)&&(16...24).cover?((i-0x6000)%32) }, 'Mid8 region')
    ([*0x20..0x7e]+[*0xa0..0xdf]).each do |c|
      check(final[0x6010+c*32,8].all? { |v| v<128 }, 'Mid8 left column')
    end
    check(lost.empty?, 'Unexpected shifted right-edge loss')
    catalog = read_json('rom-versions.json')
    version = File.read(File.join(ROOT,'VERSION')).strip
    matches = catalog.fetch('roms').select { |entry| entry.fetch('sha256') == sha(final) }
    check(matches.size == 1 && matches.first.fetch('version') == version && matches.first.fetch('size') == SIZE, 'ROM version catalog mismatch')
    report = {
      'version'=>version,
      'size'=>SIZE,'output'=>'KANJI_COMPAT.ROM','sha256'=>sha(final),
      'stages'=>stages.transform_values { |rom| {'sha256'=>sha(rom)} },
      'diff_bytes'=>{'keisen_front'=>changed(base,front).size,'keisen_final'=>changed(base,keisen_rom).size,
                     'mz700'=>changed(keisen_rom,cg).size,'mid8'=>changed(cg,final).size},
      'mid8_right_edge_lost_codes'=>lost,
      'noto_bitmap_source'=>'data/noto8.json: user-supplied derived glyphs, original rasterizer not rerun',
      'mz700_overrides'=>read_json('data/mz700-overrides.json'),
      'inputs'=>inputs
    }
    [stages, report]
  end

  def self.write_output(directory, stages, report, all_stages: false)
    FileUtils.mkdir_p(directory)
    rom = stages.fetch('final')
    File.binwrite(File.join(directory,'KANJI_COMPAT.ROM'),rom.pack('C*'))
    File.binwrite(File.join(directory,'report.json'),JSON.pretty_generate(report)+"\n")
    File.binwrite(File.join(directory,'SHA256SUMS'),"#{sha(rom)}  KANJI_COMPAT.ROM\n")
    {'2500-16'=>[16,0],'2500-8'=>[8,16],'2000-8'=>[8,24]}.each do |name,(h,add)|
      glyphs = Array.new(256) { |c| rom[0x6000+c*32+add,h] }
      File.binwrite(File.join(directory,"ank-#{name}.bin"),glyphs.flatten.pack('C*'))
      preview(rom,glyphs,h,File.join(directory,"ank-#{name}.png"))
    end
    glyphs = Array.new(256) { |c| rom[c<128 ? 0x4400+c*8 : 0x5c00+(c-128)*8,8] }
    File.binwrite(File.join(directory,'mz700-cg.bin'),glyphs.flatten.pack('C*'))
    preview(rom,glyphs,8,File.join(directory,'mz700-cg.png'))
    punctuation_preview(rom,File.join(directory,'punctuation.png'))
    if all_stages
      stage_dir = File.join(directory,'stages')
      FileUtils.mkdir_p(stage_dir)
      stages.each { |name,data| File.binwrite(File.join(stage_dir,"#{name}.ROM"),data.pack('C*')) }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  begin
    options = {out: File.join(CompatFont::ROOT,'out'), stages: false}
    OptionParser.new do |parser|
      parser.banner = 'ruby build.rb [--output DIR] [--compare USER_ROM] [--stages]'
      parser.on('--output DIR') { |v| options[:out] = File.expand_path(v) }
      parser.on('--compare ROM') { |v| options[:compare] = File.expand_path(v) }
      parser.on('--stages') { options[:stages] = true }
    end.parse!
    raise ArgumentError, 'Unexpected arguments' unless ARGV.empty?
    stages, report = CompatFont.pipeline
    if options[:compare]
      reference = File.binread(options[:compare])
      CompatFont.check(reference == stages.fetch('final').pack('C*'), 'Supplied ROM differs')
      puts 'Supplied ROM: byte-for-byte identical'
    end
    CompatFont.write_output(options[:out],stages,report,all_stages:options[:stages])
    puts "#{report.fetch('sha256')}  #{File.join(options[:out],'KANJI_COMPAT.ROM')}"
  rescue StandardError => error
    warn "Build failed: #{error.message}"
    exit 1
  end
end
