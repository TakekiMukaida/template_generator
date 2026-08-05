# normal-01 2026.08.05.3 通常版設備の安全域修正候補

`2026.08.05.1`を上書きせず、4〜6項目配置で通常版設備が
`equipment_embedded_region_overflow`になる組み合わせをまとめて修正する。

- `system_kitchen`、`unit_bath`、`washstand`、`toilet`、`fittings`、`dishwasher`、
  `pipe_update`を
  中心位置を維持したまま90%へ事前縮小する。
- 7項目用のcompact variant 7種は変更しない。
- runtimeでの拡大縮小や共通API・Worker・Illustrator runtime変更は行わない。
- Windows DEV VMで保存後に再オープンし、未変更8設備のbounds一致と空outputを確認済み。
- v310との空テンプレート300dpi比較は8%閾値で変更0画素。
- v310実機matrixでは元のWeb失敗入力、7項目、全設備、pipeなし回帰は成功したが、
  5項目の`fittings`が領域外となったためv310を最終候補にしない。
- v311のruntime E2E、Blob upload、DEV DB登録、視覚承認、有効化は未実施。
