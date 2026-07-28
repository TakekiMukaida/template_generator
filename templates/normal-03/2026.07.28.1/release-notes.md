# normal-03 2026.07.28.1 baseHue・帯修正候補

公開済み `2026.07.27.3` を上書きせず作成したimmutable successor。

- normal-03の主要青色 `#6EA0D4`、`#5184C3`、`#96B8E0` の実測に基づき、
  `base_hue` の候補値を96度から211.4度へ修正する。
- normal-03固有契約の `optionalCapabilities.bandOverride` を有効化し、
  選択済み帯を既存の `帯` レイヤーへ配置可能にする。
- QR能力は無効のまま維持する。
- `base_templete.ai`、共有API、Worker、Illustrator runtime、
  gracevista-01、demo-standardは変更しない。
- DEV VMではnormal-03を2回連続実行し、指定色相4.0358526928度に対して
  期待・実値とも152.6358526928度のshiftを確認した。
- 選択帯 `bands/01-ikebukuro-aizawa/band.ai` は2回とも1 itemとして
  Illustratorへ取り込まれ、300dpi PDF下端への反映を確認した。
- normal-03再現性、gracevista-01 strict回帰、demo-standard legacy同一入力回帰は
  すべてPASS。WARN / ERROR / fallback / overflowは0。
- ユーザーによる同版300dpi目視承認
  `normal-03 2026.07.28.1 のDEV有効化を承認` を受け、
  公開UUID `019f727d-e018-7202-b321-979254b88c56` を
  `2026.07.28.1` へ有効化した。
- 公開UUIDでnormal-03、gracevista-01、demo-standardを再実行し、
  JSON・診断ログ・AI/PDF 300dpi比較を確認した。3テンプレートとも
  候補Gateに対する差分は0 pxで、WARN / ERROR / fallback / overflowは0。
- normal-03公開出力では色相shift `152.63585269282893`、
  `bandOverride=true`、選択帯1 item取込を再確認した。
- DEV公開経路smokeはPASSし、release stateは
  `DEV_ACTIVE_PUBLIC_SMOKE_PASS`。
