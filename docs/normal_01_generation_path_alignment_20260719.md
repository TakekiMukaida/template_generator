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

generator source commitは`bba8226706a18e32504f8dd9e81ef546145ce2e2`へ固定し、
`git cat-file -e bba8226706a18e32504f8dd9e81ef546145ce2e2^{commit}`で実在を確認した。

## residential-flyer local intake / E2E

正本AIから派生資産を再生成し、次のversion付きdirectoryへ取り込んだ。

```text
storage/blob-assets/templates/normal-01-2026.07.19.1
```

共通runtimeの`property_version`処理は、対象枠が`propertyVersionOutlineVariants`を宣言する場合だけ
outline経路を使い、それ以外は通常のTextFrame経路を使う汎用contractへ修正した。
normal-01またはnormal-03というテンプレート名による分岐はない。

受理した実行は`local-e2e-r6`だけであり、4 kindすべてが合格した。

| kind | payload | 結果 |
| --- | --- | --- |
| `source-reference` | AI正本文字 | pass |
| `normal` | エクレール小松島 301号室 | pass |
| `long-text-empty` | チサンマンション一乗寺 307号室 | pass |
| `empty` | 全19論理項目を空にした入力 | pass |

別物件として、API content resolutionでアドリーム石切山手 410号室も解決した。
全caseで19/19 itemsが`fits: true`かつ`warning: null`、runtime diagnostics、fallback、missing、
cleanup失敗は0である。写真は4/4、planは151×314ptの明示枠へ置換し、旧図面1件を削除、
注意書き1件を保持した。図面fixtureは800×1200pxで、外周alpha=0、閉領域内alpha=255を確認した。

300dpiのsource/output/overlay/absolute diffは各3508×2481px、runtime contact sheetは
2480×2667pxである。

主要証跡:

- `outputs/normal-01-2026.07.19.1/local-e2e-r6/run-report.json`
- `outputs/normal-01-2026.07.19.1/local-e2e-r6/visual/normal-01-runtime-contact-sheet.png`

## common runtime regression

旧runtime `aac51c2974b3b00668829795b224015605d4f3e3ba3cb62a1df11badaca1bf18`と、
候補runtime `d1317b4f101c07d3e19019f390ee8342e710b00356ede79161ee94ae37ecb92f`を
同一AI・同一画像資産で比較した。

- demo-standard: items同値、144dpi absolute error `0 (0)`、1684×1191px
- standard-1: 両runtimeともdiagnostics 0、fits失敗0。意図した差分は`property_version`見出しのみ
- regression report: `outputs/normal-01-2026.07.19.1/property-version-regression-r6/regression-report.json`

ただし、demo-standardの正本入力にはbaseline/candidate共通で2件の既知WARNと`detail` fit失敗があり、
standard-1の両PDFにはPopplerの`Invalid Font Weight`警告がある。今回のruntime変更が追加した回帰では
ないが、「警告が1件でもあればREADYにしない」という条件に従い、外部有効化READYとはしない。
Blob、DB、Worker、DEV/PROD、pushは変更していない。
