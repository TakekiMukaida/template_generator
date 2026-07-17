# normal-03-v1 2026.07.18.1 Illustrator 実行前の準備記録

## 担当範囲

この作業は `normal-03-v1` だけを対象に、既存 `2026.07.17.1` を不変の入力として
`2026.07.18.1` の再現可能な生成手順を準備する。`residential-flyer` の本番runtimeには
テンプレート名で分岐を加えず、`adjusted_text_bounds.json` などの生成物は直接変更しない。

失敗の正本は
`/Users/takekimukaida/Documents/Internship/AITech/auto-flyer/templete_generator/output/residential_validation/normal-03-v1-recheck-20260717-2305/qa/runtime-validation.json`
である。そこでは canonical 18キー中12キーのみが一致し、`property_type` が物件名領域に
重なり、`property_type`、`point2`、`point3`、`room_type`、`price` が `fits=false` だった。

## 準備した修正

- `property_type` の固定アウトラインを削除し、`walk_route` の書式を複製した専用TextFrameを作成する。物件名TextFrameは再利用しない。
- `completion_date`/`is_it_done`、`railway`/`line`、Life Informationの名称/距離を独立したTextFrameに分ける。
- `room_type` は数値本体と既存suffixを連動させ、suffixの縦横scaleをfont sizeへ正規化する。
- `property_type`、`point2`、`point3`、`room_type`、`price` のlogical boundsとpolicyを明示する。価格は上端基準にし、ポイントの固定bulletは汎用のprefix policyで付与する。
- `property_version` の既存アウトラインは、既存runtimeの汎用 `RENOVATION` 保持ロジックを使う。opacity 0のsource sentinelは18キーTextFrame検査用であり、runtime固有分岐ではない。
- 4写真ルール、間取りレイヤー、固定要素は変更しない。

実装は [illustrator patch](../scripts/20260718_patch_normal_03_release_v2.jsx)、
[patch config](../config/normal-03-v1/2026.07.18.1/illustrator_patch.config.json)、
[policy](../config/normal-03-v1/2026.07.18.1/text_layout_policy.config.json) に分離している。

## Gate 1 / Gate 2

| Gate | 現在の判定 | 証跡 | 未解決事項 |
| --- | --- | --- | --- |
| Gate 1 静的bundle preflight | PASS | 元versionのmanifest/SHA、18件のTextFrame・logical bounds・policy、4写真rule、候補manifest | 新AIのSHA、抽出metadata、最終manifestはIllustrator後にだけ確定可能 |
| Gate 2 canonical契約 | PASS | 実residential resolverから再生成してfixtureとの差分なし、18キー・全行hashを保存 | Illustrator差し込み後の文字列との比較はGate 3/4で実施 |

Gate 2のfixtureは [fixture provenance](../test/fixtures/normal-03-v1/2026.07.18.1/fixture-provenance.json) と、
同ディレクトリ内の `resolver-input-*.json` / `canonical-*.json` で追跡する。
`normal-adream` はAPIのgolden payloadと同一SHA-256である。`source-reference`、通常、長文/6行、空値を含む4ケースを用意した。

`demo-standard` はAPI→Worker→Illustrator→4成果物の経路goldenとcanonical契約baselineに限って使う。
既知の `room_size`、`property_type`、`detail` の品質failおよびsource-frame/band WARNは品質基準へコピーせず、レポートの `processBaseline` と `qualityGate` を分離する。

## Gate 3 の固定手順（Illustrator後）

source-referenceのcanonical payloadを新AIへ流し、元ネタと最終PDFを**同じページ寸法・DPI・色空間**でラスタライズする。位置合わせ後、アンチエイリアスと圧縮ノイズを閾値で除外して絶対差分を作る。差分なしは黒、差分ありは白で表示する。

各caseに次の4成果物を保存する。

- 元ネタraster
- 最終PDF r​​aster
- 50%重ね合わせ
- 白黒の絶対diff

文字領域と画像領域の差分率を別々に記録する。frame/bounds/fits、font、size、scale、baseline、座標は補助判定として残し、主判定を置き換えない。自動検査後も、司令塔ユーザーの明示的なPDF目視承認があるまで有効化・DEV active化・PROD操作を行わない。

## USER_VISUAL_REVIEW_READY

2026-07-18にIllustrator実機でGate 1〜4を実行した。確定候補は
`normal-03-v1-2026.07.18.1-true-source-candidate-r11`、実経路の証跡は
`normal-03-v1-2026.07.18.1-runtime-r11` である。実経路は通常時間内に
AI/PDF/JSON/logを生成し、canonical 18キー一致、`fits=false` なし、
`source frame not found` なしで完走した。

元AIと最終PDFを144 DPI・sRGBで比較した全体差分率は0.3314147%である。
`completion_date`、`is_it_done`、`line`、`point1`〜`point3`、`price`、
`property_version`、`railway`、`room_size`、`room_type`、`station_name`、`walking_time` は
領域差分ゼロ、`detail` は0.08786%だった。画像領域は差分ゼロである。

残差の主因は次の2点である。

- 元AIのLife Informationは名称・リーダー・距離が1つのpoint TextFrameだが、動的差し替えでは名称と距離を独立canonical frameにする必要がある。距離の右揃えと元のリーダー書式を維持し、領域差分は名称2.23087%、距離12.5268%まで縮小した。
- 元AIの`property_type`はアウトライン済みgroupだが、任意入力を扱う候補はlive TextFrameである。文字列固有の静的差し替えを導入せず、領域差分16.4113%を残す。

共通runtimeの直前コミットとの`demo-standard`回帰は、items JSON一致かつ
144 DPI画像差分ゼロである。有効化、DEV active化、PROD操作は、以下の元AI／修正後／白黒差分に対するユーザー目視承認後に行う。
