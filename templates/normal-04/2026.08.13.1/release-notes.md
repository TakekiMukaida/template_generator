# normal-04 2026.08.13.1 immutable source candidate

Status: `STATIC_PASS / CURRENT_RUNTIME_FIXTURES_PENDING`

- 正本 `2026.07.20.4` から、監査で特定したtemplate固有の構造だけを1回の保存で修復した。
- 候補AI SHA-256は `4453f9e7136412ca93f69aa344c89b79d348c897919405c5b5ec7c996a0bbcb1`、source release commitは `f08c035c3f827a64ed5a7fab6e0639a088e60125`。
- strict、equipment、property-versionのfresh static auditはすべて0 issueで合格した。
- 長文fixtureでpoint2_point3_displayの1行fitを保つため、template固有の最小サイズを4.5ptに設定した。
- canonical意味・写真枠geometry・共通runtime・API・schemaは変更していない。
- current-runtime fixture、300dpi視覚比較、DEV VM Gate、normal-03 strict回帰、同一versionのユーザー承認が終わるまで有効化しない。
