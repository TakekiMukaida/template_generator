# normal-01 2026.07.30.6 物件種別fits判定修正候補

`2026.07.30.5` の字形・フォント・AIをそのまま維持し、
`property_type` のruntime fits判定だけを元ライブ文字フレーム外形へ合わせる。

- AI SHA-256は`7b5d50b7bcb0bde5d484df9040925fa2277308ebba369773615c27d668603f00`で前版と同一。
- `GenWanMin2JP-SB`の編集可能なライブ文字と元アウトライン白色差分合格を維持。
- `validateToLogicalBounds=false`により、保存済み元文字フレーム外形を検証枠に使う。
- 共通API・Worker・Illustrator runtimeは変更しない。
- 前版、Blob、DEV DB候補を上書きしない。
- Blob upload、DEV DB登録、Windows VM E2E、有効化は未実施。
