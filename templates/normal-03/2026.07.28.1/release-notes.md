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
- DEV公開経路の有効化と公開後smokeは、同版300dpi目視のユーザー承認待ち。
