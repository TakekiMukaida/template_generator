# normal-01 18キー版 base template 修正記録

## 結論

`normal-01` の新バージョン `2026.07.18.1` を、`demo-standard` / `normal-03-v1`
と同じ18 canonical key契約で再構築した。

- canonical TextFrame: 18個
- logical bounds: 18個
- TextFrameとlogical bounds: 名前・source identityとも一対一
- true-source: AI / PDF / adjusted JSON / logまで完走
- 別物件 `adream`: 18項目すべて `fits: true`
- 別物件PDF `エクレール小松島301号室`: 抽出警告0件、18項目すべて `fits: true`
- 写真4枚: 置換成功
- 間取り: 配置・埋め込み成功
- `demo-standard`: 作業開始HEAD比で144 DPI画像差分0 px、18 items JSON一致

## 時間短縮策

以前180dpiで元AI一致を確認済みのprepared AIを、毎回変更しない隔離入力として利用した。
先にJSON・ポリシー・TextFrame構造を静的検査し、Illustratorは候補生成と最終確認に限定した。

- base AI patch + bounds export: 約8〜15秒
- true-source最終実行: 約24秒
- 写真・間取りを含むadream実行: 約32秒

## 実装

- `railway` / `line` は、旧 `walk_route` の座標順で左右を決める。各canonical値を処理した後、
  テンプレート宣言に従い元AIと同じ1フレームへ結合する。文字列では判定しない。
- `station_name` は可変部分を `「...」` に正規化し、明示されたlinked suffixの `駅` を
  元AIの8.152pt・tracking 70・baseline shift -2.001ptで1つの最終TextFrameへ統合する。
- `walking_time` は数値を抽出し、`徒歩...分` をテンプレート接辞として再構成する。
  元AIの `徒歩` / `分` 12.421ptと数字14.332pt・縦横200%を、桁数に依存せず維持する。
- `railway` / `line` の最終結合フレームは、結合用論理枠の中央へ配置する。
- `room_size` は数値を抽出し、元AIの固定アウトライン `㎡` を保持する。
- `point2` / `point3` は固定の `■ ` と可変本文を再構成する。
- `room_type` は単一TextFrame内の混在文字runとして再構成し、数字と接尾辞のサイズ・倍率を保持する。
- Life Informationは名称・距離を2 canonical frameとして処理し、共通フォントサイズと右揃えを適用する。
  最終描画時は元AIと同じ1フレームへ戻し、本文tracking 40と行別リーダーtracking
  `35/35/48/54/40/40` を構造的に再生成する。
- `completion_date` / `is_it_done` はAPIのテンプレート宣言で2行表示へ結合する。
  自動fitによる「完了予定」の7.5pt縮小を止め、元AIの11.465ptを維持する。
- 左上住所は `property.address` からテンプレート宣言済みの表示用住所を派生する。
- 同一文字列時だけTextFrameや全文字runを保存する分岐は使用しない。元ネタと同じ入力でも、
  他の入力と同じ注入・スタイル適用経路を通る。

## 実機結果

true-sourceと、API表示変換を通したadreamの両方で、次を確認した。

- `source frame not found`: 0件
- `preserved duplicated source appearance`: 0件
- `preserved source leader fillers`: 0件
- 18項目のfit失敗: 0件
- `railway` / `line` / `station_name` / `walking_time` の消失: 0件

adreamでは `近鉄` + `奈良線`、`「石切」駅`、`徒歩11分`、`4LDK`、`81.90㎡`
が同時に正常表示された。

ユーザー目視承認後、`エクレール小松島301号室.pdf`をPDF抽出から再投入した。
抽出必須項目の欠落・警告は0件で、`JR` + `仙山線`、`「東照宮」駅`、`徒歩12分`、
`4LDK`、`73.18㎡`、Life Information 5行、`令和9年1月 / 下旬完了予定`が
同時に正常表示され、18 canonical項目はすべて`fits: true`だった。元PDFに販売価格欄はなく、
間取り提供素材は「間取り図準備中」のため、提供素材をそのまま使用した。その後のアクセス表記
再調整では、`JR仙山線`を論理枠中央へ移動し、`「東照宮」駅`と`徒歩12分`へ元AIの文字runを適用し、
販売価格を`1,919万円`として再出力した。19出力項目はすべて`fits: true`だった。

demo-standardは作業開始HEADからビルドしたruntimeと修正後runtimeへ同じ入力を与え、
アクセス表記再調整後のr14でも144 DPI画像のAEが0、`adjusted_text_bounds.json`のitemsが完全一致した。

## 元AIとの視覚差分

元AIとtrue-source最終PDFを144 DPI・同一ページ寸法・同一レンダラで比較した。

- 画像寸法: 1684 x 1191 px
- exact changed pixels: 6,984 px（0.3482%）
- 5%ノイズ閾値後 changed pixels: 212 px（0.0106%）
- 領域別5%差分: Access 0 px / Life Information 163 px / detail 49 px

Life Informationは真の元AIと修正後AIで、本文、座標、geometric/visible bounds、
全196文字のフォントサイズ・tracking・kerning方式・leadingが一致した。
残る212 pxはPDFラスタライズ時のアンチエイリアス差で、文字DOMの不一致ではない。

比較画像:

- `output/pdf/normal-01-20260718-rigor-r12/original.png`
- `output/pdf/normal-01-20260718-rigor-r12/final.png`
- `output/pdf/normal-01-20260718-rigor-r12/difference-white-exact.png`

## リリース状態

normal-01の構造テスト、true-source、別物件実機テスト、APIテスト、runtime全185テスト、
demo-standard回帰は通過している。アクセス表記を目視承認後に再調整したため、最新r14に対する
ユーザー確認が済むまでは `releaseApproved: false` / `userVisualReviewApproved: false` とする。
