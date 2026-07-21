# normal-03-v1 2026.07.22.1 candidate

`2026.07.19.6` を変更せず、配置互換性を確認する新しい immutable candidate として作成した。

- `base_templete.ai` は `2026.07.19.6` と byte-identical である。
- `room_name` と `room_size` だけ `preserveSourceFramePlacement=false` とし、logical bounds への配置と検証を維持する。
- その他の template policy と sidecar は `2026.07.19.6` を変更せず継承する。
- 共通 runtime は全後処理後の確定 fit 結果だけを各 target につき 1 回ログへ出す。

Candidate作成時点では normal-03 strict 回帰、demo-standard legacy 回帰、人間目視Gateが未完了である。

- releaseReady=false
- VM validation pending
