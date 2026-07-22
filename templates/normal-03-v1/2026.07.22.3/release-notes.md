# normal-03-v1 2026.07.22.3 candidate

`2026.07.22.2` を上書きせず、4つの物件写真を非破壊配置へ戻す
新しい immutable candidate として作成した。

- `base_templete.ai` と画像以外の設定は `2026.07.22.2` と byte-identical である。
- living、bathroom、powderroom、kitchen で `preserveFullSource=true` を有効化する。
- APIはcrop済み画像を生成せず、元画像と初期表示用の `fullSourcePlacement` をWorkerへ渡す。
- Illustratorは元画像を埋め込み、クリッピングマスク外の画素も保持する。
- 共通API、Worker、Illustratorコードとlegacy profileは変更しない。

Candidate作成時点では normal-03 strict 実機回帰と人間目視Gateが未完了である。

- releaseReady=false
- VM validation pending
