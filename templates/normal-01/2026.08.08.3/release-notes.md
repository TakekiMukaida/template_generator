# normal-01 2026.08.08.3 point3配置修正候補

`2026.08.08.2`を上書きせず、point3の論理枠をruntime配置にも使用する。

- `point3.preserveSourceFramePlacement`を`true`から`false`へ変更する。
- 住所配置修正、117.881ptのpoint3論理枠、6ptの最小文字サイズは変更しない。
- AIはSHA-256 `f8f7f304640714480d71f6f3ace88228ca8f67623c1eb6e0e491236e569fe215`のまま変更しない。
- Windows実験`20260808052820-faf1e4`で「ペット飼育可(細則有り)」が8.599pt、overflow 0、`fits=true`になった。
- 共通API、Worker、Illustrator runtimeは変更しない。
- 実物件PDF 5件、設備matrix、Web E2E、視覚承認、DEV有効化は未実施。
