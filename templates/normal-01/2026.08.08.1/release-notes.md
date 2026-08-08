# normal-01 2026.08.08.1 住所長文対応候補

`2026.08.06.1`を上書きせず、軽量化を維持したまま長い住所へ対応する。

- `address`の論理枠を右へ20pt拡張し、左上位置と高さは変更しない。
- `address`だけの最小文字サイズを8ptから7ptへ変更する。
- AIは3740206 bytesで、20MiB以下の軽量化条件を維持する。
- 埋め込み画像は最大303ppi、置換画像の前処理は300dpiを維持する。
- 保存後の再オープン監査、strict・equipment・property-version監査はすべて合格した。
- 変更前後の300dpi比較はnormalized RMSE 0.000658819だった。
- 共通API、Worker、Illustrator runtimeは変更しない。
- 実物件PDF 5件と設備回帰のWindows VM実行、Web E2E、視覚承認、DEV有効化は未実施。
