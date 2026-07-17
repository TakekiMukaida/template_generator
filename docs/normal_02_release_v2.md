# normal_02 release_v2

## 目的

`テンプレート/通常/【通常】作成イメージ②.ai` の意匠を維持しながら、
residential-flyer の現行18項目契約と実データを処理できる
`base_templete.ai` を生成する。

## 原因

旧 release_v1 は、実データの収まりを優先する過程で次の元意匠を変更していた。

- 斜めの筆記体 `Renovation` を、横組み明朝の `RENOVATION` へ置換
- 物件種別、物件名、訴求欄の書体、サイズ、座標を変更
- 元の2つの訴求枠を3分割した配置へ変更

元意匠版を単純に戻すだけでは、実行時に次の問題が発生した。

- 物件名の元TextFrameと訴求欄の論理境界が交差し、処理順によって物件名が削除される
- 路線欄が徒歩分数を削除する
- `property_type`、`completion_date`、`room_type`、`room_size` の固定シェルが実データに対して小さい
- 大見出しの領域が間取り内の固定ラベルを削除する
- 特色を新規PointTextへ適用すると実行環境で黒化する

## 方針

表面の元意匠と、実行時の論理契約を分離した。

- AI上のTextFrameは元の書体、サイズ、位置を保持する
- 非表示の論理境界だけを、互いの元TextFrameと交差しないよう調整する
- 実行用 `base_text_bounds.json` だけに、2行入力や固定シェル向けのサイズ・行間を設定する
- 元意匠の検証値は `visual_source_text_bounds.json` に保存する
- 新規生成される動的文字の青は特色ではなくプロセスCMYKにする
- `room_type` と `room_size` は最大幅プレースホルダーを持たせる
- 大見出しと重なる間取り固定ラベルはアウトライン化して保護する

## 生成物

- `output/normal_02_release_v2/base_templete.ai`
- `output/normal_02_release_v2/base_text_bounds.json`
- `output/normal_02_release_v2/visual_source_text_bounds.json`
- `output/normal_02_release_v2/base_templete_text_frame_metadata.json`
- `output/normal_02_release_v2/text_layout_policy.config.json`
- `output/normal_02_release_v2/preview_without_debug.png`
- `output/normal_02_release_v2/SHA256SUMS.txt`

## コマンド

```bash
ruby scripts/20260714194000_build_normal_02_release_v2.rb

NORMAL_02_ARTIFACT=output/normal_02_release_v2/base_text_bounds.json \
NORMAL_02_SOURCE_ARTIFACT=output/normal_02_release_v2/visual_source_text_bounds.json \
ruby test/normal_02_visual_contract_test.rb

ruby scripts/20260714200000_validate_normal_02_release_v2.rb
```

Illustrator実行ブリッジのJSXはRubyビルダーから生成する。生成処理と検証処理の正本は
このディレクトリのRubyコードであり、residential-flyer 側へテンプレート専用コードを
追加しない。

実データ検証の入力と実行バンドルは `fixtures/normal_02` に保存している。検証スクリプトは
residential-flyer の `output` を参照しない。

## 検証結果

2026-07-14 に次の3ケースを実行し、すべて合格した。

| ケース | 18項目 | 収まり失敗 | 写真 | 間取り | 埋め込み失敗 | 物件名の元スタイル |
| --- | ---: | ---: | ---: | ---: | ---: | --- |
| adream | 18/18 | 0 | 4/4 | 成功 | 0 | 保持 |
| hoya | 18/18 | 0 | 4/4 | 成功 | 0 | 保持 |
| chisan | 18/18 | 0 | 4/4 | 成功 | 0 | 保持 |

機械判定は `output/normal_02_release_v2/qa/runtime-validation.json`、元画像と3つの
生成PDFを各25%で重ねた結果は
`output/normal_02_release_v2/qa/source-plus-three-pdfs-overlay-equal-25.png` に保存した。
検証完了後は再生成可能な入力AIと最終AIを削除し、PDF、PNG、ログ、判定JSONだけを残す。

## 入力データに由来する差

AIだけでは変更できない差がある。

- 入力の `property_version` が `RENOVATION` または空欄なら、元画像の
  `Renovation` と字形・有無が異なる
- 入力の `property_type`、`room_name` に明示的な改行があれば2行になる
- 写真、間取り、物件情報はケースごとに異なる

これらを元画像と同一にする場合は、テンプレートではなく入力データの表示値を変更する。
