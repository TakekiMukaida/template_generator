# gracevista-5 2026.07.29.6

状態: STATIC_PASS / VM DEFERRED / RELEASE BLOCKED

- failed immutable `2026.07.29.1`〜`.5`を上書きせず、次の未使用successorとして作成しました。
- `.5`の修正を継承し、`new_replace.layout.1.item.01`だけを1pt上へ移動して、toilet/flooringの単一slot containmentを解消しました。
- generic strict opt-in `bus_access_v1` と `additional_selling_points_v1` をruntime `1de6fa2cf5ca0d801dbcd871ead2a0d577bc1d38` へ固定しました。template名分岐と位置fallbackはありません。
- Gate 1はexact text/bounds 18/18、photo 1、plan 1、equipment 13 components/35 slots、font unresolved 0、embedded/clean 300dpi AE=0でPASSしました。
- Gate 2はactual API 140 tests、adapter 8、bus 9、selling point 14、declaration 6、filter 2、photo 4、plan 3、equipment 7をPASSしました。
- Gate 3はlocal Illustrator process-fresh 45/45、bus/selling/equipment repeat AE=0・residual=0、予期しない警告・エラー等0でPASSしました。
- 300dpiのcanonical/bus/selling/life/equipment/media contact sheetとfocused cropsを目視し、欠落、クリップ、重なり、overflow、説明不能差分0を確認しました。
- runtime変更後のgracevista-02 v297、gracevista-03 v2913、gracevista-04 v298、normal-03 strict、demo-standard pre-profile回帰を5/5 PASSしました。
- source predecessor、gracevista-02〜04/06〜16、Blob、DB、upload、activation、DEV、PROD、golden、pushは変更していません。
- Windows VM Gate 4はgracevista-02〜16のlocal STATIC_PASS完了後まで意図的に保留です。
