# gracevista-1-v1 2026.07.22.2 source candidate

- ベースAIから既存の`伊波_帯`レイヤーを削除し、帯未選択時の完成版に帯を残しません。
- 帯を選択した場合は外部の帯AIを実行時に配置する前提とし、ベースAIへ固定帯を持たせません。

- `life_information_name` と `life_information_distance` の最大サイズを7.25ptへ制限し、学校名と距離の衝突を防ぎます。

- `life_information_name` はsource frameの右端を基準にせず、論理枠の左端へ固定します。
- `life_information_distance` の右揃えとsource frame配置は変更しません。
- canonical AIは`伊波_帯`の削除だけを意図した新しいimmutable assetです。
- 必須フォント証跡のrelease identityをsource candidateと一致させました。
- このディレクトリは生成前のsource candidateです。派生JSONとmanifestは含めません。
