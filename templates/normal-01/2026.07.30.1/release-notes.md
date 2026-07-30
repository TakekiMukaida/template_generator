# normal-01 2026.07.30.1 表示修正候補

`2026.07.29.2` のAIをbyte-identicalで継承し、ユーザー確認で検出した
住所、完成予定、リフォーム種別、Pickup左端の4点を修正する後継release unit。

- `base_templete.ai` は `2026.07.29.2` とSHA-256同一で、再保存していない。
- normal-01が明示した `property.address` だけを2行の住所概要へ変換する。
- `completion_date` と `is_it_done` を改行結合し、日付の下へ「完了予定」を描画する。
- フルリフォームも `REFORM`／`新規リフォーム物件` として解決する。
- `point1`〜`point3` はすべてsource frameの左端を維持する。
- canonical contractの任意写真・図面cleanup方針は変更していない。
- template ID／表示名／座標による共通runtime分岐は追加していない。
- 共通runtime commit:
  `05eb8fbd07c93f6ed065a64f48a86d00daadef5b`
- Blob upload、DEV DB登録、Windows VM実行、有効化は未実施。
