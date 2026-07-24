# normal-03-v1 2026.07.24.2 candidate

`2026.07.24.1`を上書きせず、長文と固定文字clearanceを修正した新しい不変candidate。

- `point2_point3_display`をArea Text・最大2行・最小6ptへ拡張した。
- `point1`を最大2行・最小6ptへ拡張した。
- `room_name`をArea Text・最大2行・最小15ptとし、入力改行を保持する。
- `detail`をArea Text・最大18行・最小5ptとした。
- `room_type`を`4LDK+WIC+SIC`まで1行で収め、固定の「専有面積」およびseparatorと
  交差しない52ptの安全領域へ変更した。
- 固定要素を`fixed_room_size_label`、
  `fixed_room_type_room_size_separator`として一意命名し、
  `fixed_text_clearance_contract.json`で最小間隔を宣言した。
- canonical `textBounds`の差し込み順を固定し、Illustrator DOMのcollection indexへ
  依存しない。
- `point3`が空のときは枠外へ逃がさず、`point2_point3_display`への
  `join_nonempty`でseparatorごと省略する。
- 写真4枠は`画像`、固定キャプションは`画像キャプション`、固定RasterItemは
  `protectedCandidates`へ分離した既存契約を維持する。
- 改修済み設備はembedded library / slot / outputの3境界で管理し、
  `pipe_update`（配管更新）を交換済み設備として維持する。
- ローカルmacOS Illustrator 30.4.0でstrict、Gate 1、設備、property version、
  clean PDFの静的監査がすべてissues 0で合格した。
- ローカル長文ケースで写真4枚、plan、`RENOVATION`、`pipe_update`を含む設備を配置し、
  `room_type`、`point1`、`point2_point3_display`、`room_name`の収まりを確認した。
- Windows DEV VM Illustratorの長文ケース
  `20260724084928-7fdbb6`で、`detail`を含む最終dynamic TextFrameがtargetごとに1個、
  全target `fits=true`、WARN/ERROR/fallback/missing/cleanup失敗0件で合格した。
- macOS Illustratorでは長文`detail`の測定用Area Text再取得にプラットフォーム差が
  見られたため、最終描画の合否は実運用と同じWindows VM Illustratorを正とする。

このcandidateはまだDEV Blob/DB/APIの4ケースE2Eと、同一versionへの人間承認前である。
登録時は`is_active=false`を維持し、承認前に有効化しない。
