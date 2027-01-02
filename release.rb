#!/usr/bin/env ruby
# frozen_string_literal: true
require_relative 'package'

root=CompatFont::ROOT
version=File.read(File.join(root,'VERSION')).strip
CompatFont.check(version.match?(/\A\d+\.\d+\.\d+\z/),'Version format')
directory=ARGV.shift || File.join(root,'dist','release')
raise ArgumentError,'Unexpected arguments' unless ARGV.empty?
FileUtils.mkdir_p(directory)
stages,report=CompatFont.pipeline
CompatFont.write_output(File.join(root,'out'),stages,report)
source="mz-compat-font-v#{version}-source.zip"
rom="mz-compat-font-v#{version}-rom.zip"
CompatFont.write_zip(File.join(directory,source),CompatFont.source_files)
files={'rom-versions.json'=>File.join(root,'rom-versions.json'),
       'README.md'=>File.join(root,'docs/USING_ROM.md'),
       'KANJI_COMPAT.ROM'=>File.join(root,'out/KANJI_COMPAT.ROM'),
       'SHA256SUMS'=>File.join(root,'out/SHA256SUMS'),
       'CREDITS.md'=>File.join(root,'CREDITS.md'),'LICENSE'=>File.join(root,'LICENSE'),
       'docs/VALIDATION.md'=>File.join(root,'docs/VALIDATION.md'),
       'docs/PROVENANCE.md'=>File.join(root,'docs/PROVENANCE.md')}
Dir.glob('licenses/*',base:root).sort.each { |p| files[p]=File.join(root,p) }
%w[inputs/shinonome/shinonome-AUTHORS.txt inputs/shinonome/shinonome-LICENSE.txt
   inputs/misaki/misaki.txt inputs/misaki/readme.txt].each { |p| files[p]=File.join(root,p) }
CompatFont.write_zip(File.join(directory,rom),files)
hashes=[source,rom].map { |n| "#{Digest::SHA256.file(File.join(directory,n)).hexdigest}  #{n}" }
File.binwrite(File.join(directory,'SHA256SUMS'),hashes.join("\n")+"\n")
FileUtils.cp(File.join(root,'docs/RELEASE_NOTES_v'+version+'.md'),File.join(directory,'RELEASE_NOTES.md'))
