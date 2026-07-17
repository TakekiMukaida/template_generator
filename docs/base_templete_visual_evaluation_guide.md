# `base_templete.ai` 視覚評価ガイド

更新日: 2026-07-16  
対象: 原本デザインから生成した `base_templete.ai` と、その最終PDF

## 1. 目的

`base_templete.ai` の評価では、PDFが生成できることや文字が枠内に収まることだけを合格条件にしない。原本と比較して、フォント、文字サイズ、文字色、座標、字間、行送り、改行、数字と単位の大小関係まで再現できているかを確認する。

今回の `normal_02_release_v3` では、次の5層を組み合わせて評価した。

1. AI構造とランタイム契約の検査
2. 原本と同じ情報を差し込む `source-reference` 検査
3. 透過重ね、強調差分、白色二値差分による画素検査
4. TextFrameのフォント・サイズ・座標などの数値検査
5. 他物件を流した可変長・欠落・衝突の検査

画素検査だけ、または数値検査だけでは不十分である。文字の外接矩形が一致してもフォント形状が異なる場合があり、逆に同じデザインでもレンダリング条件の差による微小なアンチエイリアス差が発生するため、両方を併用する。

## 2. 比較ケースを分ける

### 2.1 原本と同じ情報を差し込むケース

文字輪郭そのものを評価する最重要ケースである。原本と生成物に同じ文字列、写真、間取りを使い、意図的な内容差をなくす。

`normal_02` では、次を入力の正本とする。

- `fixtures/normal_02/source-reference/expected_display_text_map.json`
- `output/normal_02_release_v3/source_original_without_debug.png`
- `output/normal_02_release_v3/qa/source-reference/output/final_output.pdf`

このケースで白色差分が出た場合、基本的にはテンプレート、ランタイム、レンダリング条件のいずれかに差がある。

### 2.2 他物件を差し込むケース

可変長への耐性を評価するケースである。物件名、駅名、徒歩分数、訴求文、生活情報、物件概要などが原本と異なるため、ページ全体の画素差分率を合否には使わない。

他物件では次を確認する。

- 原本ポイント数と基準Y座標を維持しているか
- 長い文字列が隣接要素へ衝突していないか
- 入力行が切り捨てられていないか
- 数字と単位の大小比・間隔が維持されているか
- 許可した範囲内の横倍率だけで収まっているか
- 写真や間取り以外の固定骨格が動いていないか

原本と異なる情報を直接白色差分化すると、正しく変更された文字まで白くなる。したがって、画素単位の厳密な合否は同一情報ケースで行い、他物件は領域別拡大、透過重ね、数値契約、入力と最終文字列の比較に使う。

## 3. 比較画像の前提条件

比較前に次を一致させる。

- 同じページ寸法
- 同じ画素寸法
- 同じdpi
- 同じPDFレンダラー
- 同じ色空間
- 同じ背景色
- 同じページ回転
- 同じクロップ範囲

`normal_02` はPDFをPopplerで144dpi、`1684 × 1191 px`へレンダリングした。生成PNGに透明部分がある場合は、先に白背景へ統合する。

```bash
magick final_output.png \
  -background white -alpha remove -alpha off \
  final_output_on_white.png
```

比較前に片方だけリサイズしたり、異なるdpiの画像を強制的に同じ寸法へ合わせたりしてはならない。補間処理自体が文字輪郭の差を作るためである。

## 4. 基本の比較画像

以下では、原本を `source.png`、白背景へ統合した生成物を `final.png` とする。

### 4.1 Side-by-side

全体構成、欠落、明らかな位置ずれを確認する。

```bash
magick source.png final.png +append side-by-side.png
```

### 4.2 50%透過重ね

2枚を同じ比率で平均する。輪郭が一致すれば1本に見え、位置・サイズ・フォントが異なると二重像になる。

```bash
magick source.png final.png \
  -evaluate-sequence mean \
  overlay-50.png
```

50%重ねは人が差の性質を理解するのに向いているが、近い色の差や小さいずれを見落としやすい。合否は後述の差分マスクと数値検査も使う。

### 4.3 複数物件の重ね合わせ

原本と3つの生成物を各25%で重ねる場合は、4枚の平均を取る。

```bash
magick source.png property-a.png property-b.png property-c.png \
  -evaluate-sequence mean \
  source-plus-three-properties-equal-25.png
```

これは固定骨格の安定性を確認するための目視資料であり、文字内容が異なる領域の画素一致を要求するものではない。

## 5. 差がある部分だけを白色で表す方法

### 5.1 原理

ImageMagickの `difference` 合成は、各画素・各色チャンネルについて原本と生成物の絶対差を求める。

```text
difference(x, y) = abs(source(x, y) - final(x, y))
```

完全に一致する画素は黒になる。異なる画素ほど明るくなる。その差分をグレースケール化し、一定以上の差だけを白へ二値化する。

同じ文字が少し移動した場合は、元の位置と移動後の位置の両方が白い輪郭として現れる。フォントサイズ、字形、色、線幅、座標の差も白くなる。

### 5.2 生の絶対差分

```bash
magick source.png final.png \
  -compose difference -composite \
  difference.png
```

生の差分は暗く見えることがある。目視用には階調を自動拡張する。

```bash
magick difference.png \
  -colorspace Gray -auto-level \
  difference-enhanced.png
```

`-auto-level` は差を見つけやすくする表示処理であり、定量判定には使わない。画像ごとに強調倍率が変わるためである。

### 5.3 白黒の二値差分マスク

`normal_02` では、2%以下の微小差を黒、2%を超える差を白とした。

```bash
magick difference.png \
  -colorspace Gray \
  -threshold 2% \
  -type bilevel \
  difference-mask-white.png
```

結果の意味は次のとおりである。

- 黒: 一致、または2%以下の微小差
- 白: 2%を超える差

2%閾値は、同一レンダラー・同一dpiでも起きる微小なアンチエイリアス差を抑えつつ、文字輪郭のずれを残すための現在値である。別テンプレートや別レンダラーへそのまま流用せず、差のない基準ケースで妥当性を確認する。

### 5.4 白い差だけを透過画像にする

黒背景を透明にして、差がある白画素だけを残す。

```bash
magick difference-mask-white.png \
  -alpha copy \
  -channel RGB \
  -fill white -colorize 100 \
  +channel \
  difference-mask-white-transparent.png
```

二値マスク自身の明度をアルファチャンネルへコピーするため、黒画素は透明、白画素は不透明になる。これを原本へ重ねれば、どこが異なるかを直接確認できる。

```bash
magick source.png difference-mask-white-transparent.png \
  -compose over -composite \
  source-with-white-differences.png
```

### 5.5 白画素率を測る

二値画像では黒が0、白が1なので、全画素の平均値がそのまま白画素率になる。

```bash
magick difference-mask-white.png \
  -format '%[fx:mean]' \
  info:
```

たとえば `0.0015` は、全画素の0.15%が白いことを表す。

## 6. 評価対象外の領域を除外する

写真、間取り、意図的に保留した装飾など、原本と一致させない領域を全ページ差分へ含めると、文字が一致していても不合格になる。除外対象は比較結果を見てから都合よく広げず、評価前に理由と座標を宣言する。

`normal_02` では144dpi・`1684 × 1191 px`の画像に対して次を除外した。

| 領域 | 矩形 `[left, top, right, bottom]` | 理由 |
| --- | --- | --- |
| 間取り | `[990, 150, 1330, 840]` | 原本と生成物で内容差がある |
| Renovation | `[690, 0, 1470, 300]` | 枠外の `Reform` オブジェクト活用を別途検証するため保留 |

白色差分マスク上で除外領域を黒く塗る。

```bash
magick difference-mask-white.png \
  -fill black \
  -draw 'rectangle 990,150 1330,840 rectangle 690,0 1470,300' \
  difference-mask-non-plan-white.png
```

評価対象面積を計算するため、全体を白、除外領域を黒にした評価マスクも作る。

```bash
magick difference-mask-white.png \
  -fill white -colorize 100 \
  -fill black \
  -draw 'rectangle 990,150 1330,840 rectangle 690,0 1470,300' \
  evaluation-mask-non-plan.png
```

次の3値を求める。

```text
whole_page_white_fraction = 除外後差分マスクの全ページ平均
included_fraction         = 評価マスクの全ページ平均
evaluated_white_fraction  = whole_page_white_fraction / included_fraction
```

分母を評価対象面積にすることで、除外領域の面積が大きくても白差分率を過小評価しない。

`normal_02_release_v3` の現在値は次のとおりである。

| 指標 | 値 |
| --- | ---: |
| 評価対象面積 | 79.0979% |
| 評価対象内の2%超白差分率 | 0.0000% |
| 合格上限 | 0.1500% |

## 7. 領域別に拡大する

全ページ画像だけでは数ptのずれを見落とす。文字密度や重要度に応じて固定クロップを作り、side-by-side、50%重ね、強調差分を保存する。

`normal_02` の144dpi画像では次を使用した。

| 名称 | ImageMagick geometry | 主な確認対象 |
| --- | --- | --- |
| top | `1050x190+220+35` | 完成予定、物件種別、Renovation周辺 |
| middle | `900x150+380+680` | 物件名、訴求ポイント |
| bottom | `1280x190+0+830` | Access、Life Information、価格、間取り表記 |
| right | `360x420+1320+610` | 物件概要 |

```bash
magick source.png -crop '1280x190+0+830' +repage bottom-source.png
magick final.png  -crop '1280x190+0+830' +repage bottom-final.png
magick bottom-source.png bottom-final.png \
  -evaluate-sequence mean bottom-overlay-50.png
```

クロップ座標は画像の画素寸法に依存する。dpiを変更した場合は同じ倍率で座標を変える。

## 8. TextFrameの数値評価

白色差分が少なくても、たまたま似た輪郭になっている可能性がある。Illustratorから取得したTextFrame情報も比較する。

最低限、各動的文字について次を記録する。

- 最終文字列と行数
- PostScriptフォント名
- フォントサイズと文字runごとのサイズ
- X/Y座標
- 可視境界の四辺
- tracking、kerning、leading、baseline shift
- 横倍率・縦倍率と文字runごとの倍率
- 揃え
- 実効塗り色
- `fits` とoverflow

`normal_02` の同一情報ケースでは次を許容値とした。

| 項目 | 許容値 |
| --- | ---: |
| フォントサイズ | ±0.01pt |
| X/Y座標 | ±0.2pt |
| Area Text可視境界 | ±0.05pt |
| 横・縦倍率 | ±0.01% |
| 塗り色 | 色モデルと実効チャンネル値の完全一致 |

文字列は正規化後の行数だけでなく、入力の全行と最終TextFrameの全行を比較する。`fits = true`でも、最大4行への切り捨てが先に発生していれば情報欠落を検出できないためである。

## 9. 可変値の専用評価

原本にない桁数・長さは、実データで個別の契約を作る。

今回の徒歩分数では次を評価した。

| ケース | 数字 | tracking | 数字と `分` の重なり | `分` の右端 |
| --- | ---: | ---: | ---: | ---: |
| 元ネタ | 8 | 300 | 3.648pt | 125.897pt |
| エクレール小松島 | 12 | 0 | 3.648pt | 135.598pt |
| 高品ハイツ | 19 | 0 | 3.648pt | 136.041pt |

合格条件は、フォントサイズ23.847pt、原本上端Y、重なり3.648pt±0.2pt、接尾辞右端140.2pt以内、`fits = true`である。

比較画像:

- `output/normal_02_release_v3/qa/walking-time-audit/walking-time-8-12-19-after.png`

## 10. 合否判定

次をすべて満たして合格とする。

- AI構造と必須キーが正しい
- 元ネタ同一情報ケースの文字列・フォント・サイズ・色・座標・倍率が許容値内
- 宣言した除外領域外の白色差分率が上限以下
- 重要領域の50%重ねと強調差分を目視承認
- 他物件で入力欠落、衝突、欠け、意図しない改行、極小化がない
- 1桁・2桁、短文・長文、複数行などの可変値ケースが通る
- `fits = true`だけを根拠にしていない

2026-07-15時点では、元ネタ同一情報ケースは白色差分率0%で合格した一方、他物件検証でLife Informationの5行目以降の欠落と長い訴求文の縮小が残っていた。その後の修正では、5行・6行の入力保持、原本ポイント数、`fits`、最終TextFrame全文を再検査し、`source-reference`と追加5物件を合格へ更新した。過去の画素一致だけで総合合格にせず、可変データの再評価結果まで確認する。

## 11. よくある誤判定

- PDFが生成できたので合格にする
- `fits = true`なので合格にする
- 50%重ねだけを見て微小差を見落とす
- 全ページの強調差分を見て、意図的な写真・間取り差に引きずられる
- 異なる物件の文字内容を白色差分率で評価する
- 比較結果を見てから除外領域を広げる
- 異なるdpiやレンダラーの画像を比較する
- `-auto-level`後の画像を定量評価する
- フォントサイズだけを合わせ、PostScript名、字間、横倍率、単位との大小比を検査しない
- 入力行ではなく最終行数だけを見て、切り捨てを見逃す

## 12. 実装と成果物

評価処理の正本は次に置く。

- 実行: `scripts/20260714232500_validate_normal_02_release_v3.rb`
- 数値契約: `lib/normal_02_visual_contract.rb`
- 回帰テスト: `test/normal_02_visual_contract_test.rb`
- 総合結果: `output/normal_02_release_v3/qa/runtime-validation.json`
- タイポグラフィーと画素統計: `output/normal_02_release_v3/qa/source-reference/source-reference-typography-audit.json`
- 50%重ね: `output/normal_02_release_v3/qa/source-reference/source-reference-overlay-50.png`
- 強調差分: `output/normal_02_release_v3/qa/source-reference/source-reference-difference-enhanced.png`
- 白黒差分: `output/normal_02_release_v3/qa/source-reference/source-reference-difference-mask-white.png`
- 透過白差分: `output/normal_02_release_v3/qa/source-reference/source-reference-difference-mask-white-transparent.png`
- 除外後の透過白差分: `output/normal_02_release_v3/qa/source-reference/source-reference-difference-mask-non-plan-white-transparent.png`
- 評価マスク: `output/normal_02_release_v3/qa/source-reference/source-reference-evaluation-mask-non-plan.png`

テンプレート固有の評価コード、座標、許容値、検証fixture、知見は `templete_generator` に集約し、利用側プロジェクトへ複製しない。

## 13. 2026-07-16以降の現行バッチ手順

全テンプレートの変換では、次を現行の必須手順とする。

1. 最終出力は本プロジェクト内の `local_illustrator/runtime*` または評価時ハッシュを固定した `local_illustrator/runtime-evaluated-*` を使う。
2. 原本はIllustrator自身からPDFを書き出し、生成PDFと同じPoppler・105dpiでPNG化する。
3. 元ネタと同じ文字列を全動的枠へ入力し、absolute error、モノクロ二値差分、side-by-sideを保存する。
4. 同一内容差分率0.15%以下、全TextFrameの`fits = true`、入力全文保持を確認する。
5. `adream`、`chisan`、`hoya`の3物件を流し、文字枠数、`[IMG][OK]`数、`[PLAN][OK]`、`[ERROR]`不在をログとJSONで検査する。
6. 全体画像と重要領域クロップを目視し、黒面、透明欠落、写真枠外、間取り残骸、文字衝突がないことを確認する。
7. ケース間でIllustratorのドキュメント状態を隔離する。描画が黒化した間取りは不合格とし、不透明フラット版へ正規化して再評価する。

画像差し替えでは、入れ子クリッピング内Rasterの親構造を保持し、必要なテンプレートでは`embedAfterRelink: true`で再リンク直後に埋め込む。間取りは配置後の見た目だけでなく、元の間取りと注記が清掃され、評価した`plan.ai`が埋め込まれていることをログで確認する。

TextFrame境界の書き出しは、重なり面積より先に同名の元TextFrameを採用する。これにより、隣接・重複する文字枠で別の元TextFrameを誤ってスタイル正本にしない。

IllustratorのExtendScript `File.open` がOSエラー`-54`を返す場合は、JSONをAppleScript引数でBase64転送し、ログと実測JSONを戻り値から復元する。Documents配下そのものが拒否された場合は、画像・間取りを含む自己完結ジョブを一時領域へ複製し、同じプロジェクト内runtimeを実行して成果物だけを戻す。これは評価プログラムの変更ではなくI/O経路の退避であり、`local_run.json`に実行runtimeハッシュを残す。

バッチ成果物の正本は `output/template_batch_20260716/inventory.json`、各テンプレートの`template_manifest.json`、`qa/runtime-validation.json`、`qa/source-reference/difference-mask-monochrome.png`に置く。評価時のruntimeはマニフェストのパスとSHA-256が一致しなければならない。
