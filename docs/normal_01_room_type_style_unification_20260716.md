# normal_01 間取り表記の全面修正と再評価

## 結論

正式評価は`pass`。

`normal_01`の`room_type`を数字と接尾辞の独立TextFrameへ分割し、
全文字を`baselineShift: 0pt`、縦横倍率100%で再構成した。
未改変runtimeで生成したsource-referenceは、元AIとの180dpi・全画素比較で
差分`0 / 3,134,345px`だった。

元AIの接尾辞`LDK`は22.741pt・縦横50%・baselineShift -3.527ptだった。
単純に11.370pt・縦横100%・baselineShift 0ptへ変換するだけでは、
字面サイズは近くても縦位置を再現できない。以前の`pass`判定は、
全ページ差分率が局所的なずれを希釈していたため誤りだった。

## 修正内容

### base_templete.ai

- 元の`3LDK` TextFrameを次の2フレームへ分割した。
  - `room_type`: `3`、22.741pt、縦横100%、baselineShift 0pt
  - `room_type_suffix`: `LDK`、11.370pt、縦横100%、baselineShift 0pt
- 接尾辞は元AIの字面位置へ一致するよう、独立フレームを4.8pt上へ配置した。
- 数字末尾と接尾辞先頭の間隔は`-0.112pt`の宣言値で連動させた。

### テンプレート設定

- `prepare_base_template.config.json`に`number_and_suffix`分割を宣言した。
- `text_layout_policy.config.json`に既存runtimeの`linkedSuffix`を指定した。
- `LDK`より短い`DK`等でも合成文字列全体の中心を維持するため、
  接尾辞のIllustrator実測幅を宣言した。
- 対応幅は`LDK`、`DK`、`K`、`R`、`SLDK`、`SDK`、`SK`、`SR`、`L`、`D`。

### 表示overlay

- 分割テンプレートでは、旧単一フレーム用の`room_type` runを除外する。
- `room_type`へは数字だけ、`room_type_suffix`へは接尾辞だけを渡す。
- 接尾辞幅に応じて数字・接尾辞を同量移動し、原本`3LDK`の合成中心を維持する。

### 再発防止

- 非ゼロ`baselineShift`を持つ文字へ`normalize_scale_to_font_size`を直接適用した場合、
  準備スクリプトはエラーにする。
- 全ページ差分率だけで合否を決めず、白色の完全一致差分マスクと局所bboxを記録する。

## runtime

生成に使ったruntimeは次の固定スナップショットで、変更していない。

`local_illustrator/runtime-evaluated-3ef583e8`

SHA-256:
`3ef583e8a809557bdb40eb1eaa05147e259b90a20da87ec0ef96be62a2e3afea`

baselineShift対応や`normal_01`専用分岐はruntimeへ追加していない。

## 再評価結果

| ケース | 表示 | 数字 | 接尾辞 | 縦横倍率 | baselineShift | fit |
|---|---|---:|---:|---:|---:|---|
| source-reference | `3LDK` | 22.741pt | 11.370pt | 100% | 0pt | pass |
| adream | `4LDK` | 22.741pt | 11.370pt | 100% | 0pt | pass |
| chisan | `2LDK` | 22.741pt | 11.370pt | 100% | 0pt | pass |
| hoya | `3DK` | 22.741pt | 11.370pt | 100% | 0pt | pass |

- source-reference: 元AIとの差分0px、差分bboxなし
- 各追加物件: 15テキストすべて`validation.fits: true`
- 各追加物件: 画像4点すべて置換成功
- 各追加物件: 間取り配置・埋め込み成功
- `3DK`: 旧出力と同じ合成中心を維持

旧誤出力との差分は接尾辞の縦位置だけに限定された。

| ケース | 変更画素 | 差分bbox（2105×1488） |
|---|---:|---|
| adream | 416px | 56×30px at (1166, 607) |
| chisan | 416px | 56×30px at (1166, 607) |
| hoya | 316px | 39×30px at (1174, 607) |

## 証跡

- `output/template_batch_20260716/normal_01/qa/source-reference/side-by-side-preview.png`
- `output/template_batch_20260716/normal_01/qa/source-reference/difference-white-exact.png`
- `output/template_batch_20260716/normal_01/qa/source-reference/room-type-difference-white-exact.png`
- `output/template_batch_20260716/normal_01/qa/room-type-character-audit.json`
- `output/template_batch_20260716/normal_01/qa/room-type-validation.json`
- `output/template_batch_20260716/normal_01/qa/runtime-validation.json`
