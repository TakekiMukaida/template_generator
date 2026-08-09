# gracevista-3 2026.08.09.1

状態: STATIC_PASS / VM PENDING / RELEASE BLOCKED

- `2026.08.08.1`を上書きせず、DEV VMの正規データで判明した`point1`のfit不足を修正するsuccessorとして作成しました。
- 対象文字列は「7階部分眺望良好」で、不正入力ではありません。
- `point1.minSize`のみ9ptから6ptへ変更し、AI SHAは先行versionと同一の`e2764aa6b586e351433b92b80538e8469b9c49bc89cf2d80c7498a12a9a6783e`です。
- 実データfixtureは8.4pt・1行・`fits=true`・overflow 0でPASSしました。
- Gate 1はsource SHA不変、Gate 2はAPI 125件を含めPASS、Gate 3は15 process-fresh casesとrepeat AE=0でPASSしました。
- 先行versionとの共通14ケースは、許可したpolicy/証跡メタデータ差以外のJSON・ログが同一で、AI/PDFの300dpi AE合計0です。
- 共通API、Worker、Illustrator runtime、他テンプレートは変更していません。
- DEV Windows VM、normal-03 strict、gracevista-01 strict、demo-standard legacy回帰とユーザー目視承認は未実施です。
- このversionのBlob、DB、activation、PROD、goldenは変更していません。
