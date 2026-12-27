# SLASHからの文字一覧表示

FONTTEST.objを試験用FDへ登録し、SLASHから `./FONTTEST` を実行します。登録名が小文字なら `./fonttest` です。ロード・実行アドレスは6000h。SDCC 4.0.0 / SLASH C SDKによるABI6の外部コマンドで4036バイトです。

|キー|文字ROM領域|
|---|---|
|1|MZ-2500 8×16、6000h + コード×32|
|2|MZ-2500 8×8、6010h + コード×32|
|3|MZ-2000 8×8、6018h + コード×32|
|Q / Esc / Break|終了してSLASHへ復帰|

画面の行が上位4ビット、列が下位4ビットです。ROMを out/KANJI_COMPAT_New.ROM に指定して起動してください。MZ-700 CG領域はこのプログラムの対象外で、out/mz700-cg.pngがその一覧です。

画面は消去されます。終了時に元の文字モードと漢字入力モードを復帰します。256色グラフィックモードでは実行しません。2000ページは2500の文字回路で該当ROM領域を描くもので、機種を2000モードに切り替える試験ではありません。

既存のSLASH C SDKがあれば再コンパイルできます。フォント生成にSDCCは不要です。

```sh
slashcc test/FONTTEST.c -o test/FONTTEST.obj
ruby /path/to/mzd88.rb -add TEST.D88 test/FONTTEST.obj \
  --mode obj --load-addr 6000h --exec-addr 6000h
```
