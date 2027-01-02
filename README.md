# mz2500-font-compat

公開リポジトリは https://github.com/issaUt/mz2500-font-compat です。

MZ-2500エミュレータ用の互換文字ROMを生成します。Ruby 3.2以降と標準ライブラリだけで、原データと自作罫線JSONから **KANJI_COMPAT.ROM** を再生成できます。

初回リリースは v0.1.0 です。ROMだけを使う場合は [利用手順](docs/USING_ROM.md) を参照してください。

出力は262,144バイト。利用者から提供された最終候補を再現した後、MZ-700側の中点・句読点・濁点・半濁点の5字を修正した版です。それ以外のバイトは提供された候補と一致します。

```text
SHA-256 51e9c7967413e7d97ca6ecbdf671e608279143e42d61b0d153636fd2155ffefe
```

## 生成と検証

```sh
ruby build.rb
ruby test/verify.rb
```

カレントディレクトリに依存せず、既定の出力先はプロジェクト内の out/ です。初回の依存ダウンロード、Python、Pillow、ImageMagick、追加gem、インストール済みフォントは不要です。

```sh
ruby build.rb --output ./result
ruby build.rb --compare /path/to/KANJI_COMPAT.ROM
ruby build.rb --stages
```

`--compare` は外部の比較用ROMを読み取り、出力との全バイト一致を検査します。生成入力には使いません。`--stages` は検証用の各段階のROMも out/stages/ に書きます。通常は完成ROMと単体ANK・CGテーブル、PNG一覧、検証レポートだけを出力します。

## 生成順序

1. 東雲・美咲・独自図形から旧ベースROMを生成。
2. RetroPcPatternEditorの21字ずつのJSONを反映し、変更した2500用16ラインから8ラインも行ペアORで生成。
3. MZ-700 CGROM相当の2領域を生成。
4. 2500用8ラインの20–7EとA0–DFを、2000用の対応字形を1ビット右シフトしたものへ変更。

この順序で引き継いだ版を再現し、data/mz700-overrides.json による明示的な字形修正をMZ-700領域の生成時に適用します。上書きはB5「、」、B8「゜」、B9「・」、BC「゛」、BD「。」の5字。中点は独自の1ドット、ほかは美咲の8×8字形を無損失で1ビット右シフトして使い、全5字のbit7（左端）とbit0（右端）を空白にします。比較画像は out/punctuation.png です。各段階の既知ハッシュも毎回検査します。罫線や上書きを編集して新しい版を作る際は、入力ロックと期待ハッシュの更新を含めて検証し直してください。

## 入力とソース

|パス|役割|
|---|---|
|inputs/shinonome/|東雲の原BITファイルと作者・配布条件|
|inputs/misaki/|美咲ゴシック原BDFと配布条件|
|inputs/keisen_16x8.json|利用者作成の2500用8×16罫線21字。ファイル名はエディタ側の名称を維持|
|inputs/keisen_8x8.json|利用者作成の2000用8×8罫線21字|
|data/trial2500.json、trial2000.json|以前の独自図形試作から移した字形定義。純正ROM由来ではありません|
|data/graphics700.json|引き継いだMZ-700用の図形定義。点・空白の8行データ|
|data/noto8.json|引き継いだNoto由来の生成済み8×8字形76字|
|data/mz700-overrides.json|独自の幾何学的パターンによるMZ-700字形の修正|
|lib/|変換、描画、機種別配置、ROM合成のRuby処理|
|inputs.lock.json|入力データと利用条件文のSHA-256|

Notoの部分は、提供された最終ROMから該当字形だけを取り出し、編集可能な入力データとして固定しています。元のTTC、バージョン、Pillow・FreeTypeの組み合わせが引き継がれていないため、アウトラインからの再ラスタライズは今回行っていません。ROM全体を入力にして差分を当てる構成ではありません。[生成元と来歴](docs/PROVENANCE.md) に詳細を記録しています。

## 配置

各ANKコードcの先頭は6000h + 32cです。

|領域|先頭からの位置|主な字形|
|---|---|---|
|2500用8×16|+0～15|東雲・独自図形・自作罫線|
|2500用8×8|+16～23|通常字は美咲由来を右シフト。図形は独自生成、罫線は16ラインからOR縮小|
|2000用8×8|+24～31|美咲・独自図形・自作罫線|
|MZ-700 set0|4400h～47FFh|ディスプレイコード00～7F|
|MZ-700 set1|5C00h～5FFFh|ディスプレイコード80～FF|

すべて1行1バイト、上から下、bit7が左端です。全角JIS字形は左半分16行、右半分16行の順です。

罫線対応は、2500側PATTERN_001–017→8F–9F、018–021→E0–E3。2000側PATTERN_001–013→93–9F、014–021→89–90です。JSONのPixelsは左上から行優先で読み、文字コード対応は lib/keisen.rb に定義しています。

## 表示と未確認の範囲

PNG一覧はROMの出力バイトを描画したものです。test/FONTTEST.obj はSLASHで1・2・3キーにより2500用16ライン・8ライン・2000用8ラインを表示します。Qで終了。FDへの登録と実行方法は test/FONTTEST.md を参照してください。

MZ-700領域には、形を未同定のままブロック・メッシュで代用したコードが残ります。また、最終版には2500側のA0/A4/A5/B0へ2000側の反転英字が流用される仕様と右端欠落があります。現在の最終候補との一致を優先して維持しています。[制限と検証記録](docs/VALIDATION.md) を確認してください。

エミュで使う際は、既存のROMを保持した試験環境に出力を置き、エミュの漢字ROM指定で out/KANJI_COMPAT.ROM を選択します。固定ファイル名のエミュでは試験用フォルダへ KANJI.ROM としてコピーしてください。IPLやFDは別途用意します。

## 利用条件と公開

独自Rubyコード、独自図形と利用者作成の罫線パターンはMIT、Copyright (c) 2026 issaUtです。東雲、美咲、Notoのデータにはそれぞれの利用条件と作者表記を保持しています。ROM全体を一律にMITと表示しないでください。[CREDITS.md](CREDITS.md) を参照してください。

純正ROM、第三者のMZ用互換フォント、IPL、FD、ゲームデータ、エミュ本体は同梱していません。

配布ZIPもRubyで作れます。

```sh
ruby package.rb
ruby release.rb
```

`package.rb` は dist/mz-compat-font-source.zip、`release.rb` は dist/release/ にバージョン付きのソースZIP・ROM配布ZIP・SHA256SUMSを生成します。公開用CIはWindowsとUbuntuのRuby 3.2/3.4で生成と検証を実行する構成です。PNGの圧縮形式はZlibの版で変わる可能性があるため、CIの一致検査はROM・単体バイナリ・JSONレポートを対象にしています。

![句読点の修正前後](out/punctuation.png)

ROMの版とSHA-256の対応は `rom-versions.json`、エミュ側の判定手順は [docs/ROM_VERSIONS.md](docs/ROM_VERSIONS.md) を参照してください。
