# normal-03 2026.07.28.1 baseHue・帯修正候補

公開済み `2026.07.27.3` を上書きせず作成したimmutable successor。

- normal-03の主要青色 `#6EA0D4`、`#5184C3`、`#96B8E0` の実測に基づき、
  `base_hue` の候補値を96度から211.4度へ修正する。
- normal-03固有契約の `optionalCapabilities.bandOverride` を有効化し、
  選択済み帯を既存の `帯` レイヤーへ配置可能にする。
- QR能力は無効のまま維持する。
- `base_templete.ai`、共有API、Worker、Illustrator runtime、
  gracevista-01、demo-standardは変更しない。
- DEV VM、300dpi色相・帯目視、公開経路、有効化は未実施。
