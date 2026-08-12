# normal-04 2026.08.13.1 immutable source candidate

Status: `TEMPLATE_SPECIFIC_STATIC_REPAIR / STATIC_AUDIT_PENDING`

- 正本 `2026.07.20.4` のAI SHA-256は `4ee7504a1b70669aac0387750eccab376b6b7768caf1ca4c32e64bcb8aff0a1e`。
- 候補AIは1回だけ保存し、SHA-256を `4453f9e7136412ca93f69aa344c89b79d348c897919405c5b5ec7c996a0bbcb1` へ固定した。
- 修復範囲はdebug 2層のhidden/non-printing化、写真4枠の内側Raster重複名除去、Kitchenの単一Raster階層平坦化だけ。
- 写真枠とRasterのvisible boundsは修復前後で不変、canonical意味・共通runtime・API・schemaは変更していない。
- fresh static audit、canonical fixture、300dpi視覚比較、DEV VM Gate、normal-03 strict回帰、同一versionのユーザー承認が終わるまで有効化しない。
