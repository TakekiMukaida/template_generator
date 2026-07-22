# gracevista-1-v1 2026.07.22.1 source candidate

- `life_information_name` と `life_information_distance` の最大サイズを7.25ptへ制限し、学校名と距離の衝突を防ぎます。

- `life_information_name` はsource frameの右端を基準にせず、論理枠の左端へ固定します。
- `life_information_distance` の右揃えとsource frame配置は変更しません。
- canonical AIは親候補とbyte-identicalです。
- 必須フォント証跡のrelease identityをsource candidateと一致させました。
- このディレクトリは生成前のsource candidateです。派生JSONとmanifestは含めません。
