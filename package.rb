#!/usr/bin/env ruby
# frozen_string_literal: true
# Deterministic ZIP using Ruby's standard Zlib. No gem dependency.
require 'zlib'
require 'digest'
require_relative 'build'

module CompatFont
  # Keep packaging independent of hidden/local files created after GitHub setup.
  SOURCE_FILES = %w[README.md CREDITS.md LICENSE CHANGELOG.md VERSION rom-versions.json inputs.lock.json
                    build.rb package.rb release.rb .gitattributes .gitignore].freeze
  SOURCE_DIRS = %w[lib/ data/ inputs/ licenses/ test/ docs/ .github/ out/].freeze

  def self.source_member?(name)
    return false if name.split('/').any? { |part| part.start_with?('.') && part != '.github' && !SOURCE_FILES.include?(part) }
    return false if name.start_with?('out/stages/') || name.end_with?('.zip','.ppm')
    SOURCE_FILES.include?(name) || SOURCE_DIRS.any? { |dir| name.start_with?(dir) }
  end

  def self.source_files
    Dir.glob('**/*',File::FNM_DOTMATCH,base:ROOT).sort.select do |name|
      source_member?(name) && File.file?(File.join(ROOT,name)) && !File.symlink?(File.join(ROOT,name))
    end.to_h { |name| [name,File.join(ROOT,name)] }
  end

  def self.write_zip(path, files)
    archive=''.b
    central=''.b
    files.sort.each do |relative,full_path|
      check(!relative.start_with?('/') && !relative.split('/').include?('..'), 'ZIP member path')
      name="mz-compat-font/#{relative}".encode('UTF-8').b
      raw=File.binread(full_path)
      compressor=Zlib::Deflate.new(9,-Zlib::MAX_WBITS)
      compressed=compressor.deflate(raw,Zlib::FINISH)
      compressor.close
      crc=Zlib.crc32(raw)
      offset=archive.bytesize
      archive << [0x04034b50,20,0x800,8,0,33,crc,compressed.bytesize,raw.bytesize,name.bytesize,0].pack('VvvvvvVVVvv') << name << compressed
      central << [0x02014b50,20,20,0x800,8,0,33,crc,compressed.bytesize,raw.bytesize,name.bytesize,0,0,0,0,0,offset].pack('VvvvvvvVVVvvvvvVV') << name
    end
    start=archive.bytesize
    archive << central << [0x06054b50,0,0,files.size,files.size,central.bytesize,start,0].pack('VvvvvVVv')
    File.binwrite(path,archive)
    puts "#{Digest::SHA256.hexdigest(archive)}  #{path}"
  end
end

if $PROGRAM_NAME == __FILE__
  stages,report=CompatFont.pipeline
  CompatFont.write_output(File.join(CompatFont::ROOT,'out'),stages,report)
  path=ARGV.shift || File.join(CompatFont::ROOT,'dist','mz-compat-font-source.zip')
  raise ArgumentError,'Unexpected arguments' unless ARGV.empty?
  FileUtils.mkdir_p(File.dirname(path))
  CompatFont.write_zip(path,CompatFont.source_files)
end
