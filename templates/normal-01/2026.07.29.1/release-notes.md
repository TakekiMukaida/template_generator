# normal-01 2026.07.29.1 runtime opt-in候補

`2026.07.28.2` のAIをbyte-identicalで継承し、VM Gate 4で検出した
strict profile未伝搬と未指定写真・図面の残留を修正する後継release unit。

- `base_templete.ai` は `2026.07.28.2` とSHA-256同一で、再保存していない。
- manifestの `capabilities.runtimeProfile` をnamed-contract builderが
  `adjusted_text_bounds.json` 直下へmaterializeする。
- canonical contractで、未指定写真は一致したsource placeholderだけを削除する。
- canonical contractで、未指定図面は既定図面とdebug target layerをcleanupする。
- cleanupはstrict profileかつ明示opt-inされたbundleだけで動作する。
- template ID／表示名／座標による共通runtime分岐は追加していない。
- API、Worker、schema、goldenは変更していない。
- 共通runtime commit:
  `12882467722a93f8e3da011f2c4d62d200dfedd6`
- Blob upload、DEV DB登録、Windows VM実行、有効化は未実施。
