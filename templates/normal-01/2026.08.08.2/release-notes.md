# normal-01 2026.08.08.2 住所配置修正候補

`2026.08.08.1`を上書きせず、拡張済み住所枠をruntime配置にも使用する。

- `address.preserveSourceFramePlacement`を`true`から`false`へ変更する。
- 91.659ptの論理枠と7ptの最小文字サイズは変更しない。
- AIはSHA-256 `f8f7f304640714480d71f6f3ace88228ca8f67623c1eb6e0e491236e569fe215`のまま変更しない。
- Windows実験`20260808045732-25226b`で京都の長住所が7.75pt、overflow 0、`fits=true`になった。
- 共通API、Worker、Illustrator runtimeは変更しない。
- 実物件PDF 5件、設備matrix、Web E2E、視覚承認、DEV有効化は未実施。
