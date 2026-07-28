# normal-01 2026.07.28.2 VM投入前候補

`2026.07.21.5` を上書きせず、VM投入前のローカル品質ゲートを満たす
immutable successorとして作成した。未コミットの `.28.1` 候補で検出した
offboard helperを除去した後継である。

- 文字境界19件と間取り境界1件を非表示・非印刷へ戻した。
- 文字境界の処理順を、Illustratorのlive DOMで参照切れを起こさない順序へ固定した。
- `property_version` の重複TextFrameを除去し、RENOVATION／REFORMの
  埋め込みアウトライン契約へ一本化した。
- アートボード外の旧helper TextFrame `リフォームver` を除去し、
  offboard TextFrameを0件にした。
- 写真4枠のGroupItem、clip、placeholderを一意名へ正規化した。
- VMで未導入の可能性がある固定間取り注記フォント2種をアウトライン化した。
  動的TextFrameは変更していない。
- canonical logical fields 18件、派生address 1件、物理文字枠18件、
  vector property version 1件を宣言した。
- 現行named-contract exporterで境界19/19、スタイル19/19を確認した。
- 代表5物件と写真・間取り・REFORM・設備9種のフル構成を
  strict runtimeで実行し、114/114文字fit、WARN／ERROR／fallback 0件を確認した。
- PDF-compatible sourceと生成PDF 6枚を再レンダリングし、目視合格とした。
- 旧helper除去前後のアートボード内visual diffは0 pixelだった。
- 共有API、Worker、Illustrator runtimeは変更していない。
- Blob upload、DEV DB登録、Windows VM実行、有効化は未実施。
