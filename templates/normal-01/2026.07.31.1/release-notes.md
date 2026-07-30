# normal-01 2026.07.31.1 帯override復旧候補

`2026.07.30.6` のAI・文字・写真枠・設備・レイアウトを維持し、
選択した帯AIを最終出力へ配置できるようにする。

- AI SHA-256は`7b5d50b7bcb0bde5d484df9040925fa2277308ebba369773615c27d668603f00`で前版と同一。
- `optionalCapabilities.bandOverride=true`を宣言する。
- 帯AIが選択されていない場合はWARNなしで正常にスキップする。
- 帯AIが選択された場合は既存の`帯`レイヤーへ配置する。
- 共通runtimeは`972f92308047d710f9bd5177b26145d2f2467fe4`へ更新する。
- 前版、Blob、DEV DB公開行を上書きしない。
- Blob upload、DEV DB登録、Windows VM E2E、有効化は未実施。
