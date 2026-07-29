# gracevista-4 2026.07.29.5

状態: LOCAL GATE IN PROGRESS / VM DEFERRED / RELEASE BLOCKED

- failed immutable `2026.07.29.1`〜`.4`を上書きせず、次の未使用successorとして作成しました。
- source/candidate read-only auditでbodyのsource baselineShift `0pt`に対し、split frameがbulletの`2.2737500667572pt`を継承していたことを確認しました。
- `.4`の契約・色・scale・leading・position・boundsを保持し、name/distance baselineShiftだけをsource bodyへ合わせました。
- source AI、failed `.1`〜`.4`、shared runtime、gracevista-02/03/05〜16、Blob、DB、activation、PROD、goldenは変更していません。
- Windows VM Gate 4はgracevista-02〜16のlocal Gate 1〜3完了後まで意図的に保留です。
