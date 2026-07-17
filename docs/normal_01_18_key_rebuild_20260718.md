# normal-01 18キー版 base template 修正記録

## 結論

`normal-01` の新バージョン `2026.07.18.1` を、`demo-standard` / `normal-03-v1`
と同じ18 canonical key契約で再構築した。

- canonical TextFrame: 18個
- logical bounds: 18個
- TextFrameとlogical bounds: 名前・source identityとも一対一
- true-source: AI / PDF / adjusted JSON / logまで完走
- 別物件 `adream`: 18項目すべて `fits: true`
- 写真4枚: 置換成功
- 間取り: 配置・埋め込み成功

## 時間短縮策

以前180dpiで元AI一致を確認済みのprepared AIを、毎回変更しない隔離入力として利用した。
先にJSON・ポリシー・TextFrame構造を静的検査し、Illustratorは候補生成と最終確認に限定した。

- base AI patch + bounds export: 約7〜13秒
- true-source最終実行: 約21秒
- 写真・間取りを含むadream実行: 約33秒

## 実装

- `railway` / `line` は、旧 `walk_route` の座標順で左右を決める。文字列では判定しない。
- `station_name` は可変部分を `「...」` に正規化し、固定の `駅` は背景側へ保持する。
- `walking_time` は数値を抽出し、`徒歩...分` をテンプレート接辞として再構成する。
- `room_size` は数値を抽出し、元AIの固定アウトライン `㎡` を保持する。
- `point2` / `point3` は固定の `■ ` と可変本文を再構成する。
- `room_type` は単一TextFrame内の混在文字runとして再構成し、数字と接尾辞のサイズ・倍率を保持する。
- Life Informationは名称・距離の2 canonical frameへ分け、共通フォントサイズと右揃えを適用する。
- 同一文字列時だけTextFrameや全文字runを保存する分岐は使用しない。元ネタと同じ入力でも、
  他の入力と同じ注入・スタイル適用経路を通る。

## 実機結果

true-sourceとadreamの両方で、次を確認した。

- `source frame not found`: 0件
- `preserved duplicated source appearance`: 0件
- `preserved source leader fillers`: 0件
- 18項目のfit失敗: 0件
- `railway` / `line` / `station_name` / `walking_time` の消失: 0件

adreamでは `近鉄` + `奈良線`、`「石切」駅`、`徒歩11分`、`4LDK`、`81.90㎡`
が同時に正常表示された。

## 元AIとの視覚差分

元AIとtrue-source最終PDFを180dpi・同一A4寸法で比較した。

- 画像寸法: 2105 x 1489 px
- exact changed pixels: 103,206 px
- exact changed rate: 3.29275%

差分には、canonical resolverによる物件概要・完了予定・Life Informationの表示正規化と、
18キー契約に独立した住所表示がないことが含まれる。自動fitと別物件差し替えは合格しているが、
元AI完全一致および左上住所の動的表示は未完了である。

## residential-flyer側に残る仕事

normal-01の左上住所は、標準18キーに独立した `address` がないため、base AIだけでは別物件へ
正しく差し替えられない。元住所を固定で残すと誤表示になるため、新版では空欄にしている。

residential-flyer側で、抽出済み `property.address` からテンプレート表示用の住所を派生させる
データ駆動機構が必要である。normal-01固有分岐や文字列一致分岐では実装しない。

## リリース状態

今回実行したnormal-01の構造テスト、true-source、別物件実機テストは通過している。
全4 fixtureとAPI / Worker E2E、ユーザーの目視承認、住所派生表示の方針決定までは
`releaseApproved: false` を維持する。
