# normal-01 生成経路整合監査

更新日: 2026-07-19  
対象テンプレート: `normal-01`  
入力version: `2026.07.18.2`  
新version: `2026.07.19.1`

## 結論

`2026.07.18.2`のAI、text policy、image config、thumbnailは変更せず、normal-03で成立した
clean source commit、exact-name-first export、immutable manifest、version付きlocal intakeの手順へ
不足していたcontractと証跡だけを追加した。

## 差分監査

| normal-03成功手順の要件 | `2026.07.18.2`監査結果 | `2026.07.19.1`での扱い |
| --- | --- | --- |
| AIを正本にする | AIと設定のSHAはgeneratorとresidential intakeで一致 | AIをバイト同一で継承 |
| clean source commit | `cf4b97c`が実在し、manifestは後続`c8fc139` | 新contract・Gate証跡を新しいclean commitへ固定 |
| exact-name-first | 19件の実matchは全件exact nameだが、生成JSONの説明だけ旧順序 | exporterの説明を実装と一致させ、先頭を`exactName`に修正 |
| canonical 1対1 | 18 canonical＋派生`address`の19 TextFrame/19 bounds、重複0 | 同じ契約を`template_contract.json`へ明記 |
| 文字装飾をキーへ含めない | `station_name_suffix`が`駅`の連結装飾 | canonical外のlinked decorationとして明記 |
| 写真4枠 | 4 replacement targetsあり | 維持 |
| 明示的plan枠 | `plan` 1枠、151×314pt | 維持 |
| 図面cleanup | `図面`の旧図面を削除し、注意書きを保持 | 維持 |
| 外周白だけ透過 | 汎用Worker前処理と実fixtureあり | contractへ意味を明記し、テンプレート名分岐なし |
| library/slot/output | 対象デザインなし | 非該当。設備libraryやvector variantを追加しない |
| font inventory | canonical周辺5書体の旧inspectionのみ | AI全体8書体をGate 1へ固定 |
| 300dpi比較 | bundle内証跡なし | before/after、overlay、absolute diff、contact sheetを保存 |
| warning-free E2E | 旧ログにband/asset/layout/property-version WARNあり | 旧結果を合格として継承せず、新versionで再検証 |
| 4 kind | 一貫したkind証跡なし | `source-reference` / `normal` / `long-text-empty` / `empty`で再検証 |

## normal-01契約

- canonical入力: 18項目
- 派生表示: `address` 1項目
- 論理枠とnamed TextFrame: 合計19組
- `property_version`: TextFrame。normal-03のoutline vector契約はコピーしない
- 写真: `img_living`、`img_bathroom`、`img_powderroom`、`img_kitchen`
- 固定raster: 3件。置換対象ではない制作済み装飾として分類
- plan: `__plan_bounds_debug__/plan`、`646,-25,797,-339`、151×314pt
- cleanup: `図面`の旧図面1件を削除し、制作済み注意書きを保持
- raster plan preprocess: 外周へ連結する白だけを透明化し、閉領域内の白を保持
- library/slot/output: 非該当

## Generator Gate 1

`2026.07.19.1`の同一AIをIllustratorから監査した。

```text
status=pass
issues=0
canonical TextFrames=18
derived TextFrames=1
named logical bounds=19
exact-name source matches=19
photo targets=4
fixed rasters=3
plan slots=1
font inventory=8
library/slot layers=0 (not applicable)
```

300dpi比較は全画像`3508×2481 px`、contact sheetは`3588×2562 px`である。

```text
absolute error=0
RMSE=0
Poppler warning=0
```

主要証跡:

- `templates/normal-01/2026.07.19.1/evidence/index.json`
- `templates/normal-01/2026.07.19.1/evidence/gate1-static-illustrator-audit.json`
- `templates/normal-01/2026.07.19.1/evidence/gate1-base-text-bounds.json`
- `templates/normal-01/2026.07.19.1/evidence/contact-sheet.png`

residential-flyerのlocal intakeと共通runtime E2Eは、generator source commit確定後に行う。
