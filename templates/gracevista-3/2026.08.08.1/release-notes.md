# gracevista-3 2026.08.08.1

状態: STATIC_PASS / VM PENDING / RELEASE BLOCKED

- `2026.07.29.13`を上書きせず、設備10件対応のsuccessorとして作成しました。
- current DEV equipment masterの`pipe_update`をtemplate-local libraryへ埋め込みました。
- 新規交換7件では70%の既存generic compact variantとexact 7-slot layoutを使います。
- 共通APIは設備選択をstrict boolean mapとして検証し、不正なDB値もジョブ生成前に拒否します。
- WorkerとIllustrator runtimeは変更していません。runtime JSX SHAは`cdda47442f9076e38bb553db4513c5b2523a7db55526ac752e8112865cbaac02`です。
- Gate 1はsource SHA不変、Gate 2はAPI 125件を含めPASS、Gate 3は14 process-fresh casesとrepeat AE=0でPASSしました。
- API変更前後11成功ケースは入力JSON byte同一、時刻除外後の出力JSON・ログ同一、AI/PDF各300dpi AE合計0です。
- DEV Windows VM、normal-03 strict、gracevista-01 strict、demo-standard legacy回帰とユーザー目視承認は未実施です。
- Blob、DB、activation、PROD、golden、既存テンプレートは変更していません。
