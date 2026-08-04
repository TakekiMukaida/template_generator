# normal-01 2026.08.04.1 QR復旧候補

`2026.07.31.1` のAI・文字・写真枠・設備・レイアウト・帯機能を維持し、
選択した帯のQR枠へQRコードを配置できるようにする。

- AI SHA-256は`7b5d50b7bcb0bde5d484df9040925fa2277308ebba369773615c27d668603f00`で前版と同一。
- `optionalCapabilities.bandOverride=true`を維持する。
- `optionalCapabilities.qr=true`を宣言する。
- 帯とQRが選択された場合は帯の`qr_slot_meta`へQRを配置する。
- 帯が選択されていない場合は帯とQRをWARNなしで正常にスキップする。
- 共通runtimeは変更せず、検証済み`427e061e3f2c34cf07fe2d693c2d40b0da69f6e3`を使用する。
- 前版、Blob、DEV DB公開行を上書きしない。
- Blob upload、DEV DB登録、Windows VM E2E、有効化は未実施。
