# gracevista-3 2026.08.09.2

状態: STATIC_PASS / VM PENDING / RELEASE BLOCKED

- `2026.08.09.1`を上書きせず、DEV VMの正規データに含まれる物件種別の単一改行を扱うsuccessorとして作成しました。
- 対象文字列は「新規リノベーション\n物件」で、不正入力ではありません。
- `renovation_summary_inline`のtemplate-local normalizationだけをv2へ変更し、許可された単一改行を除去して一行表示にします。
- AI SHAは先行versionと同一の`e2764aa6b586e351433b92b80538e8469b9c49bc89cf2d80c7498a12a9a6783e`で、`point1`のfit修正を継承します。
- 実 renovation summary fixtureは8.7pt・1行・`fits=true`・overflow 0でPASSしました。
- Gate 1はsource SHA不変、Gate 2はAPI 125件を含めPASS、Gate 3は16 process-fresh casesとrepeat AE=0でPASSしました。
- 直前versionとの共通15ケースは、許可したnormalization policy/証跡メタデータ差以外のJSON・ログが同一で、AI/PDFの300dpi AE合計0です。
- 共通API、Worker、Illustrator runtime、他テンプレートは変更していません。
- DEV Windows VM、normal-03 strict、gracevista-01 strict、demo-standard legacy回帰とユーザー目視承認は未実施です。
- このversionのBlob、DB、activation、PROD、goldenは変更していません。
