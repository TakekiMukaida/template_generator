# gracevista-3 2026.08.14.14

状態: USER VISUAL APPROVED / DEV VM待ち

- 物件名は高さ236ptの縦1列とし、元AIの20.305ptを維持しました。
- 横線の上を物件名、下を漢数字の部屋番号として維持します。
- 完了予定日は長文対応を保ったまま、元AIの高さへ3.25pt上げました。
- おすすめポイント3項目は元AIと同じ横一続きの1行へ結合し、11.265ptを基準にしました。
- 実物5物件では4件が11.265pt、最長の高品ハイツが11.1ptです。
- 設備「その他」は「新規貼替」と同じ全高のラベル帯・中央配置にしました。
- Local Gate 1〜3は合格（19 process-fresh cases、WARN / ERROR / fallback / overflow=0）です。
- 実物5物件は全件合格しました。
- AI SHA `f52434c566e618ca7eda9634b06efe8cff14658b084622fb07845ccb6e88a1b2` はユーザー承認済みです。
- 14.12とAI・文字配置・画像設定はバイト一致です。
- Azure DEVの既存写真種別列、Illustratorジョブ個別path・lease列、旧子テーブル入力を論理属性へ適合するruntime `42d924d64878098556e3fb503e5ff530443af396`を含みます。
- DB schema、Illustrator runtime、demo-standard資産は変更していません。Worker変更はDEV旧列profileへの状態遷移互換に限定します。
- `normal-03`、`gracevista-01`、`demo-standard`の同一入力VM回帰を必須とします。
- Blob upload、DEV検証DB、Windows VM Gate、activate、pushは未実施です。
