# normal-01 2026.07.30.2 表示修正候補

`2026.07.30.1` のDEV視覚確認で、動的テキストの上に旧
`property_type__renovation_outline` が残る問題を検出したため、
その固定アウトライングループを除去した後継release unit。

- `背景/property_type__renovation_outline` を1グループ除去した。
- `base_templete.ai` はDEV VMのIllustratorで再保存し、旧AIとSHA-256が異なる。
- `2026.07.30.1` は不合格の非公開候補として維持し、上書き・昇格しない。
- normal-01が明示した `property.address` だけを2行の住所概要へ変換する。
- `completion_date` と `is_it_done` を改行結合し、日付の下へ「完了予定」を描画する。
- フルリフォームも `REFORM`／`新規リフォーム物件` として解決する。
- `point1`〜`point3` はすべてsource frameの左端を維持する。
- canonical contractの任意写真・図面cleanup方針は変更していない。
- template ID／表示名／座標による共通runtime分岐は追加していない。
- 共通runtime commit:
  `05eb8fbd07c93f6ed065a64f48a86d00daadef5b`
- Blob upload、DEV DB登録、Windows VM実行、有効化は未実施。
