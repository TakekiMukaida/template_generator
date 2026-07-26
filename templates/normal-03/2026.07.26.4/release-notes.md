# normal-03 2026.07.26.4 Access駅名・徒歩表記修正候補

`2026.07.26.3`を基準に、Access欄の駅名と徒歩分数を修正した
未リリースの不変版候補。

- `station_name`の論理枠を
  `{left: 41.815, top: -474.110, right: 93.165, bottom: -501.355}` ptへ
  変更し、3・4・5文字駅名の光学下端を元ネタ「澄川駅」に合わせた。
- `walking_time`は1桁の`23.847pt`を維持し、10・12・19・99分も
  同じ文字サイズで配置できる横幅を確保した。
- 2桁時は「分」を数字の右へ移動し、数字と「分」の光学下端差を
  0.75pt以内へ揃えた。
- `__text_bounds_debug__`などの制作・機能ライブラリ層を
  非表示・非印刷へ戻した。
- normal-03のpolicyで明示した場合だけAccess縦揃えを尊重する
  runtime opt-inを使用し、未指定テンプレートの従来TOP揃えは維持した。

ローカルIllustratorでは徒歩8・10・12・19・99分と駅名3・4・5文字、
実物件のエクレール小松島301・チサンマンション一乗寺307を再生成した。
全ケースで`fits=true`、WARN・ERROR・fallback・overflowは0、
駅名の光学下端差は0.4pt以内だった。

Gate 1、strict audit、300dpi全体比較、Access crop、50% overlay、
absolute diff、Illustrator packageの335テストはすべて合格した。
Windows DEV VM、Blob、DB、API E2E、有効化は未実施のため、
`releaseReady`と`releaseEligibility`はfalseのままとする。
