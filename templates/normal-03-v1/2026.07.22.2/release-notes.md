# normal-03-v1 2026.07.22.2 candidate

`2026.07.22.1` を上書きせず、API品質ゲートで検出した `point1` の配置不適合を修正する
新しい immutable candidate として作成した。

- `base_templete.ai` は `2026.07.19.6` と byte-identical である。
- `room_name`、`room_size`、`point1` だけ `preserveSourceFramePlacement=false` とし、logical bounds への配置と検証を維持する。
- その他の template policy と sidecar は `2026.07.19.6` を変更せず継承する。
- 共通 runtime は全後処理後の確定 fit 結果だけを各 target につき 1 回ログへ出す。
- `2026.07.22.1` は API E2E で `point1` の右 overflow 9.298pt を検出したため不合格とする。

Candidate作成時点では normal-03 strict 回帰、demo-standard legacy 回帰、人間目視Gateが未完了である。

- releaseReady=false
- VM validation pending
