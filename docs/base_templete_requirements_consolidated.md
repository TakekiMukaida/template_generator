# 現行 `residential-flyer` から見た `base_templete.ai` 要件

更新日: 2026-07-24
対象: 新規・改版する residential flyer 用 Illustrator テンプレート

## 1. この文書の基準点

この文書は、2026-07-24 時点の `residential-flyer` の実装から、
`base_templete.ai` が満たすべき契約を逆算したものである。

- `residential-flyer` HEAD: `b41ac872c58a63ced3be5fa00ca5eea0d7dde1a0`
- Worker bundle SHA-256:
  `458b61569f2c56afe03a0b487dc12c2fb7ae22a048c61bb750a68cfe0e1ef5c5`
- Illustrator JSX SHA-256:
  `7d3c497b9a38f579d5f23b63ad8b982ddf69d2261a179620f7d896baa1345a9a`
- VM runner SHA-256:
  `0722f1479b3d86e3b87a4bfc17118e5123fe227eec5518613ed3d918cbc0f05a`
- runtime config SHA-256:
  `71fa9a2cd9e9649692165054eecb56bed07052a033e3910bcd4fb526ad723619`
- `named-contract-v2` exporter SHA-256:
  `8a01159d03ecdce8fc0d87576a5553f7030f418194f698a8c1ecc781f1d4e935`
- 共通API、Worker、Illustrator runtimeはcommit済みのDEV確定版を基準とする。

ここでは要件を次の3段階に分ける。

| 区分 | 意味 |
| --- | --- |
| runtime必須 | 満たさないとファイル欠落、対象欠落、重複、cleanup失敗などでジョブが失敗する |
| strict受入必須 | 現行コードがfallbackやWARNで継続できても、新規・改版テンプレートでは合格にしない |
| capability使用時必須 | 写真、間取り、帯、QR、設備、`property_version` vectorなどを使う場合だけ必要 |

## 2. 結論

`base_templete.ai` に必要なのは、単純な「18個のTextFrame」ではない。

APIが生成する18個のcanonical logical fieldを、次のいずれかへ宣言的かつ一意にbindingできることが本質である。

1. 同名のTextFrameへ直接描画する。
2. 複数のcanonical fieldを1つの物理TextFrameへ`join_nonempty`で結合する。
3. 表示しない制御値を`non_rendered_control`にする。
4. `property_version`のように、TextFrameではなく宣言済みの埋め込みvectorへ描画する。

したがって、logical field数と物理TextFrame数は一致しなくてもよい。ただし、全logical fieldについて、描画先または非描画理由が一意でなければならない。

新規strictテンプレートの最小原則は次のとおりである。

- `base_templete.ai`を正本とする。
- `adjusted_text_bounds.json`へ`runtimeProfile = "strict-named-contract-v1"`を明示し、
  profile未指定のlegacy互換処理へ暗黙fallbackさせない。
- 1つのcanonical targetに対し、論理境界と物理rendererをそれぞれ1つだけ持つ。
- 名前・レイヤーの完全一致を使い、座標、内容、collection indexによるfallbackへ依存しない。
- 写真、間取り、設備、vectorの個数と名前をsidecarで明示する。
- debug、library、slot、制作参照用オブジェクトを最終PDFへ残さない。
- AI内のフォント、リンク、文字run、クリッピング、重なり順をVM Illustratorで再現できるようにする。

## 3. 現行の処理フロー

```text
Template.base_ai_file_path
        │
        ▼
Workerが base_templete.ai をダウンロード
        │
        ├─ ジョブごとに final_templete.ai へコピー
        ├─ adjusted_text_bounds.json を配置
        ├─ image_replace.config.json、写真、plan、帯、QR、設備を配置
        ▼
Illustrator runtime
        │
        ├─ テキスト差し込み
        ├─ 写真差し替え
        ├─ 間取り配置
        ├─ 帯・QR・設備・property_version配置
        ├─ 色相変更
        ├─ 全PlacedItemの埋め込み
        ▼
final_output.ai / final_output.pdf / adjusted_text_bounds.json / log
```

`final_templete.ai`と`final_output.ai`はジョブ成果物であり、テンプレート正本ではない。

## 4. ファイル・ドキュメント要件

### 4.1 runtime必須

- ファイル名は誤記を含む既存契約どおり`base_templete.ai`とする。
- 新規・改版strict bundleは`adjusted_text_bounds.json`へ
  `"runtimeProfile": "strict-named-contract-v1"`を持たせる。未知profileはhard error、
  profile未指定は既存releaseのlegacy互換だけに限定する。
- Adobe Illustratorで正常にopen、save、PDF exportできるAIであること。
- 暗号化、パスワード、ユーザー操作を要求する警告、Workerにないplugin依存を持たないこと。
- 静的PlacedItemを使う場合は、VMからリンク先を解決できること。実運用では静的画像を埋め込み、作成者PC固有のリンクを残さないこと。
- runtimeは最後に全PlacedItemを埋め込み、1件でも埋め込みに失敗するとジョブを失敗させる。リンク切れを許容しない。

### 4.2 strict受入必須

- 通常チラシはアートボード1面、A4横、`841.89 × 595.276 pt`、回転0とする。
- 「PDF互換ファイルを作成」を有効にし、AI private dataとPDF互換ページの両方を保持する。
- 重要要素をアートボード外へ置かない。例外は非印刷の埋め込みlibraryだけとする。
- ベースAIをPDFとして直接開いても、debug、slot、library、制作メモ、差し替え候補が印刷されないこと。
- 不要な非表示要素、重複候補、`copy`や日付付きの類似レイヤーを残さないこと。

アートボード1面・A4横・PDF互換は現行JSXがすべてを強制検査しているわけではないが、帯の位置合わせ、QR座標、設備・vectorのcontainment、最終PDFの1ページ契約を安定させるための受入要件である。

### 4.3 レイヤー管理の推奨標準

新規・改版テンプレートでは、見た目だけでレイヤーを分けるのではなく、runtimeでの役割、置換単位、cleanup境界を基準に分離する。推奨root構造は次のとおりである。未使用capabilityのレイヤーは作らない。

```text
__property_version_output__     # runtime出力。base AIでは空
__property_version_slots__      # named slot。非表示・非印刷
__property_version_library__    # 埋め込み原本。非表示・非印刷
__equipment_output__            # runtime出力。base AIでは空
__equipment_slots__             # named slot。非表示・非印刷
__equipment_library__           # component原本。非表示・非印刷、原則artboard外
__plan_bounds_debug__           # plan境界のみ。非表示・非印刷
__text_bounds_debug__           # canonical text境界のみ。非表示・非印刷
帯                              # 帯差し替え対象だけ
図面                            # plan cleanup対象と保持対象注記だけ
テキスト                        # dynamic TextFrameと固定文字
パーツ                          # 固定vector装飾
画像キャプション                # 写真に重ねる固定文字・前景装飾
画像                            # 差し替え写真のclipped groupだけ
背景                            # cleanupしない固定背景
```

- root名、child名、用途はsidecarと完全一致させ、同名rootを複数作らない。
- 差し替え写真は`画像`へ集約し、固定画像、固定vector、制作参照を混在させない。
- 差し替え写真に重ねる固定キャプションや前景装飾は、画像slot groupへ混在させず`画像キャプション`などの固定前景レイヤーへ分離する。
- z-orderは上から`画像キャプション`（または固定前景）、`画像`、`背景`を基本とする。レイヤー移動後も、原稿の重なり順、キャプション表示、クリップ結果が変わらないことを同一DPI差分で確認する。
- 固定RasterItemは、固定要素だけの`固定画像`または対応する固定装飾レイヤーへ置き、`fixed_<role>`で一意に命名する。runtimeのcleanup対象へ置かない。
- plan、帯、設備、vectorは、それぞれのdestination/cleanup/library/slot/output境界を共有しない。固定デザインをcleanup対象へ混在させない。
- debug、library、slot、制作参照は非表示・非印刷とする。outputは表示・印刷可能でも、base AIでは空にする。
- 動的オブジェクト名はdocument全体で一意にし、ancestorとdescendantへ同じ名前を付けない。
- レイヤー順、表示、印刷、lock、object数、cleanup ownerはstrict監査対象とし、座標だけで用途を推定しない。

`image_layer_contract.json`をstrict QA用sidecarとして用意する場合は、写真root、各slot group、clip、placeholder、固定キャプション、固定画像、想定z-orderを宣言する。現行runtimeの必須入力ではないため、これだけを根拠に置換処理を変更せず、`image_replace.config.json`とAI実数の一致を同時に検査する。

runtimeの`PlacedItem` / `RasterItem`走査へ入る固定画像は、`fixed_raster_contract.json`で`replaceable=false`と宣言するだけでなく、`image_replace.config.json`の`protectedCandidates`へobject名を完全一致で列挙する。`protectedCandidates`は「警告を隠すだけ」の設定ではなく、該当candidateを置換禁止として画像rule照合前に除外する契約とする。runtimeは該当項目を`[IMG][FIXED]`として記録し、`[IMG][UNMATCHED]`や置換件数へ含めない。`protectedCandidates`に存在しない固定RasterItem、存在しない名前、重複名、写真slot名との衝突はstrict不合格とする。

## 5. canonical text契約

### 5.1 canonical logical field

現行resolverは次の18項目を生成する。

```text
property_version
property_type
is_it_done
completion_date
price
room_size
room_type
life_information_distance
life_information_name
walking_time
station_name
line
railway
detail
point3
point2
point1
room_name
```

新規テンプレートの価格名は`price`とする。`prise`などは既存テンプレート互換aliasであり、新規命名に使わない。

### 5.2 physical renderer数

- 18はlogical field数であり、TextFrame数ではない。
- direct bindingでは、logical field名と同名の境界PathItem、同名のTextFrameを1つずつ用意する。
- 1つの物理TextFrameへ複数値を入れる場合、`canonical_render_contract.json`のderived bindingとして宣言する。
- 現行APIがcanonical結合で実行できるoperationは`join_nonempty`だけである。
- 非描画値は`non_rendered_control`として宣言する。
- 一般的なsplit、fan-out、任意の計算式は現行canonical adapterの標準機能ではない。既存runtimeに個別policyがあっても、新規テンプレートで暗黙利用しない。
- TextFrameとvectorの二重描画、同じlogical fieldへの複数write、未宣言の物理targetを禁止する。

例:

```json
{
  "schemaVersion": 1,
  "derivedBindings": [
    {
      "target": "completion_display",
      "sources": ["completion_date", "is_it_done"],
      "operation": "join_nonempty",
      "separator": " "
    }
  ]
}
```

`point3`を任意入力にする場合、`text_bounds`を枠外へ逃がしてはならない。枠外配置は
空値処理ではなく、印刷物外への残存、不要なcleanup、座標fallbackの原因になる。
`point2`と`point3`を同じ行に表示するデザインでは、次を標準とする。

- 物理TextFrameと境界は`point2_point3_display`の各1個だけにする。
- `point2`と`point3`は`derived_input`として同じtargetへbindingする。
- `operation = join_nonempty`、`separator = "・"`、`emptyBehavior = clear`を宣言する。
- `point3`が空なら`point2`だけを表示し、区切り記号を表示しない。
- `point2`が空なら`point3`だけを表示し、両方が空なら物理TextFrameと境界をclearする。
- 固定区切り文字のTextFrameやoutlineをAIへ残さない。
- `point3`あり、`point3`なし、両方なしの3fixtureを検証する。

### 5.2.1 元ネタの文字組みを保つ複合表示

元ネタが1つのTextFrameと複数の文字runで組まれている表示を、canonical field数に合わせて
複数の物理TextFrameへ分割してはならない。分割すると、同じ値を流してもtracking、
kerning、baseline、文字間、cleanup境界が変わり、白色差分が残る。

- `completion_date`と`is_it_done`が元ネタで連続する1枠なら、
  `completion_date_and_is_it_done`へ`join_nonempty`し、元TextFrameの文字runを保持する。
- `railway`と`line`が元ネタで連続する1枠なら、`route_display`へ`join_nonempty`する。
- `walking_time`や`room_size`の単位・接尾辞が固定デザインなら、動的TextFrameは数値部分だけにし、
  固定部分をoutline化するか、動的境界と重ならない固定vectorとしてcleanup対象外へ置く。
  入力側の単位はlayout policyで除去する。固定接尾辞をTextFrameのまま動的境界へ重ねてはならない。
- 結合順、separator、空値処理、最終ownerを`canonical_render_contract.json`へ明示する。
- 元ネタと同一値を流した300dpi出力について、黒=一致・白=差分の二値maskを作り、
  複合表示の白差分が増えた場合はTextFrame分割ではなく元の文字組みへ戻す。

### 5.3 論理境界

テキストの論理境界は次の構造にする。

```text
__text_bounds_debug__
├── property_type
├── price
├── room_name
└── ...
```

各target境界は次を満たす。

- `__text_bounds_debug__`配下にあるPathItemである。
- `closed = true`、`guides = false`、`clipping = false`である。
- path pointが4個の軸平行長方形である。
- 幅、高さがともに0より大きい。
- target名が空でなく、同じ名前が1個だけ存在する。
- 実際に使用できる文字表示領域を表し、隣の動的targetや固定文字を不用意に含まない。
- 境界は現在のサンプル文字のglyph幅ではなく、そのtargetへ許容する入力領域全体を表す。左右寄せの向き、固定separator、隣接targetとの間隔まで含めて設計する。
- fixed decorationや印刷対象をdebugレイヤーに置かない。

builderの`requireName`は`true`であり、無名PathItemはtargetとして扱えない。

### 5.4 元TextFrame

direct bindingの元TextFrameは次を満たす。

- アウトラインではなく編集可能なTextFrameである。
- target名とTextFrame名が完全一致する。
- 宣言・抽出された`sourceTextFrame.layerPath`上に、同名TextFrameが正確に1個存在する。
- `__text_bounds_debug__`配下には置かない。
- 本番で使うfont、サイズ、tracking、kerning、leading、横倍率、縦倍率、baseline shift、塗り、線、線幅、文字runを保持する。
- 空のダミーではなく、意図する文字組みとrunを抽出できるサンプル文字を持つ。
- dynamic target同士の領域を重ねない。runtimeはtarget境界と重なるTextFrameを削除対象として収集するため、固定文字との重なりも避ける。
- canonical値の間にある固定separatorはdynamic TextFrameへ混在させない。変更しないseparatorはoutline化した固定vectorなど、text cleanupの所有外へ置く。
- `背景`配下のTextFrameは保護される特殊挙動がある。これを通常のdynamic target解決に利用しない。

strictテンプレートでは`text_layout_policy.config.json`の既定または各itemに、次を明示する。

```json
{
  "requireExactSourceFrameName": true
}
```

この指定がある場合、runtimeはtarget名とsource layer pathが一致するTextFrameを正確に1個要求し、0個または複数なら失敗する。

### 5.5 fallbackの扱い

現行コードには既存テンプレート用の互換fallbackが残っている。

- exporter: 完全一致の次にoverlap area、center distanceを使用できる。
- runtime: 名前が無い場合に内容、座標、collection indexから元TextFrameを推定できる。
- API: `price`、生活情報キーなど一部aliasを変換できる。

これらはlegacy互換であり、新規・改版strictテンプレートの設計手段ではない。受入時は次を要求する。

- 全targetが名前とlayerで解決される。
- spatial、contents、collection index fallbackが0件である。
- missing、duplicate、multi-write、unknown target、fallback WARNが0件である。

### 5.6 レイアウトと文字収まり

AIは、sidecarのlayout policyが成立するだけの物理構造を持たなければならない。

- 1行項目はPoint Text、複数行本文はArea Textを基本とする。
- `detail`などArea Textは、実glyph composition、全文字保持、overset、実行数で判定できる面積を持つ。
- `maxLines`は表示可能行数、`maxInputLines`は入力切り捨て上限であり、同じ意味ではない。
- 入力を切り捨てる仕様は明示し、施設名と距離など対になる列で行数を一致させる。
- `fitToLogicalBounds`や`validateToLogicalBounds`を使う場合、論理枠を実デザイン上の安全領域に合わせる。
- validation用の論理枠を元TextFrameの配置anchorとして暗黙利用しない。元位置を保持するか、論理枠へ再配置するかをpolicyで明示し、右寄せ・中央寄せを含むsource-referenceで確認する。
- 数字と単位、prefix/suffix、路線ペアなど複数styleが必要な場合は、TextFrame内の文字runまたは宣言済み`templateValuePattern`、`linkedSuffix`、`combinedLinePair`を使う。
- 固定prefix/suffixをcanonical値と二重表示しない。
- 空値では元文字とtarget境界が除去される。空値後に固定サンプル文字を残さない。
- 最終的に各dynamic TextFrame名は1個だけでなければならない。

#### 5.6.1 `normal-03` の文字容量・固定文字clearance

`normal-03`では、source-referenceだけでなく実運用の長文入力を収めるため、次を
AIと`text_layout_policy.config.json`の両方の契約とする。

- `point2_point3_display`: Area Text、最大2行、最小6pt。`point2`と`point3`は
  `join_nonempty`し、入力の一方が空ならseparatorを出さない。Area Textの
  MIDDLE再配置で文字送りが変形するIllustrator環境では、TOP基準の論理枠を白背景内の
  中央域へ配置し、2行時の行送りを明示して1行・2行の双方を検証する。
- `point1`: 最大2行、最小6pt。
- `room_name`: Area Text、最大2行、最小15pt。入力中の意図した改行を保持する。
- `detail`: Area Text、最大18行、最小5pt。全文字保持、oversetなしを要求する。
- `room_type`: `4LDK+WIC+SIC`を含む最大1行、最小8pt。中央寄せとし、必要なら
  宣言済み範囲で横倍率を縮小する。
- `room_type`の論理枠は固定の「専有面積」とseparatorを含めない。
  固定要素は`fixed_room_size_label`、`fixed_room_type_room_size_separator`のように
  一意命名し、`fixed_text_clearance_contract.json`で最小間隔を宣言する。
- 動的文字のvisible boundsと固定文字・固定separatorのvisible boundsが交差したら、
  `fits=true`でも不合格とする。
- pointなど固定背景枠を持つ可変文字は、最終文字のvisible boundsが固定背景枠内に
  収まることを別途検査する。論理TextFrameだけに収まっていても、文字が白枠などの
  固定装飾から出た場合は不合格とする。
- 固定背景枠と直後の色帯・写真・別セクションとの間隔も
  `fixed_text_clearance_contract.json`へ宣言し、背景枠を拡張した結果の二次衝突を
  検査する。`normal-03`のpoint背景は`fixed_point1_background`、
  `fixed_point2_point3_background`として一意命名する。

canonical targetの差し込み順は、派生JSONの`textBounds`配列で安定させる。
`normal-03`の順序は次を正とし、Illustrator DOMのcollection indexやpage item順は
契約に使わない。

```text
room_size
walking_time
route_display
completion_date_and_is_it_done
point2_point3_display
property_type
detail
property_version
room_name
point1
station_name
life_information_name
life_information_distance
room_type
price
```

### 5.7 フォント

- dynamic TextFrameの全PostScript名をDEV/PROD VMのIllustratorで解決できること。
- MacとWindowsで異なるPostScript名、`Pro`と`Pr6N`、類似familyを同一視しないこと。
- 不足フォントの自動置換を合格にしないこと。
- 複数文字run、横・縦倍率、特色のtintとbase colorまでmetadataと最終PDFで照合すること。
- 固定文言をアウトラインにする場合、今後動的変更しないものに限る。canonical fieldの代用品として無名outlineを置かないこと。

## 6. 写真枠

写真を使うテンプレートは、枠数とslot keyをテンプレートごとに宣言する。4枠固定とは限らない。

推奨構造:

```text
画像キャプション                # 写真に重ねる固定文字・前景装飾
└── img_living__caption_en      # slot group外の固定TextFrame
画像                            # 差し替え写真専用root layer
└── img_living                 # clipped=trueのGroupItem
    ├── clipping mask         # clipping=trueのPathItem 1個
    └── placeholder           # RasterItemまたはPlacedItem 1個
```

要件:

- 枠の祖先GroupItemを`img_<slot-key>`と命名する。
- strict新規・改版では、差し替え写真のGroupItemを`画像`root layerへ集約する。
- clipping maskを`img_<slot-key>__clip`、placeholderを`img_<slot-key>__placeholder`と命名し、各1個にする。
- slot keyは`image_replace.config.json`のruleの`to`ファイル名stem、およびDBのproperty photo type keyと一致させる。
- 同じslot名をancestor/descendantへ重複付与しない。
- clipping maskは1個、置換対象画像は1個を基本とし、両方のboundsを正にする。
- placeholderをクリッピング階層内へ置き、置換後のPlacedItemが同じ親と重なり順へ戻れる構造にする。
- 写真上の固定キャプションや前景装飾はslot groupの外へ出し、`img_<slot-key>__caption[_<role>]`のように一意命名して固定前景レイヤーへ置く。写真差し替えcleanupへ巻き込まないこと。
- 写真を`PlacedItem`または`RasterItem`としてruntimeが探索できること。
- portrait、landscape、missing写真、連続ジョブでcropとclipを検証すること。
- `preserveFullSource`を使う場合、source size、crop box、visible windowをmetadataから再現できる構造にすること。
- 新規・改版で後からトリミング調整する可能性がある写真枠は、`preserveFullSource=true`を推奨する。元画像全体を埋め込み、見える範囲はclipping maskと`visibleWindow`で管理し、事前cropした画素だけに破壊的置換しない。
- `画像`root layerへ固定ロゴ、人物の固定写真、背景RasterItem、plan、帯、QR、制作参照を置かないこと。
- runtimeの画像探索対象に入る固定RasterItemは、画像置換candidateから明示除外できる名前・layer contractを持たせる。固定画像が`[IMG][UNMATCHED]`として残る構造はstrict不合格とする。
- 固定RasterItemのobject名を`image_replace.config.json.protectedCandidates`へ完全一致で列挙し、`fixed_raster_contract.json`の`replaceable=false`項目と相互一致させる。protected項目は置換ruleより先に除外し、`[IMG][FIXED]`として監査可能にする。
- `画像`root layerと固定キャプションのz-orderをsidecarまたはmanifestへ記録し、背景より前、固定キャプション・前景装飾・文字より後ろであることを監査すること。

現行runtimeはobject名、file名、layer名、layer path、祖先名、英字label位置からもruleを探せる。しかしstrict受入では、`img_<slot-key>`の一意な名前によるmatchを正とし、label位置や元file名だけに依存しない。

## 7. 間取り

現行runtime configは次を使用する。

```text
targetLayer      = __plan_bounds_debug__
targetName       = plan
cleanupLayer     = 図面
destinationLayer = 図面
fitMode          = cover
alignAnchor      = CENTER
```

AI要件:

```text
__plan_bounds_debug__
└── plan                       # 閉じた4点PathItem 1個

図面                            # 置換前図面と、必要なら保持注記
```

- `plan`は名前付き、非guide、非clipping、正の幅・高さを持つ長方形PathItemとする。
- `plan`を正確に1個だけ置く。
- `図面`レイヤーを1個だけ用意し、置換時に消してよい旧図面をまとめる。
- 保持する注記は現在、次の完全な文言を含むTextFrameだけがcleanup時に保持される。

```text
※図面と現況が相違する場合は現況を優先致します。
※設置されているインテリア家具はディスプレイ用になります。
```

- 上記以外の固定要素を`図面`cleanup対象へ混在させない。
- portrait、landscapeのplan AI、clip、回転、重なり順、連続ジョブを検証する。

現行configは`requireName=false`で、対象名が見つからなければ先頭guideへfallbackできる。これは互換挙動であり、strict受入では`plan`の完全一致1件を要求する。

## 8. 帯とQR

### 8.1 帯

`supports_band_override=true`のテンプレートでは、runtimeは`帯`レイヤーの内容をすべて消してから帯AIを読み込む。

- `帯`へ消してはいけない固定ロゴ、本文、背景を置かない。
- 帯と一緒に差し替える要素だけを`帯`へ置く。
- root layer名に`帯`を含む別レイヤーは、帯差し替え成功後に非表示化される。類似名を残さない。
- 帯のartboardとテンプレートのactive artboardで位置合わせできるよう、用紙サイズと原点を一致させる。
- 帯非対応テンプレートはDBで`supports_band_override=false`を明示する。

### 8.2 QR

QR位置はAI内のslotではなく、選択した帯の`qrSlotMeta`から決まる。

- `supports_qr=true`の場合、`qrSlotMeta`が示すartboard左上基準の矩形を空ける。
- QRは`帯`または`qrSlotMeta.destinationLayer`へ配置される。
- QRの下に白背景が作成されることを前提にデザインする。
- QR領域に既存RasterItemを置く場合、runtimeの占有率判定で削除される可能性がある。
- QR非対応テンプレートはDBで`supports_qr=false`を明示する。

## 9. `property_version` vector capability

`property_version_slot_contract.json`を使う場合、`property_version`はTextFrameではなく埋め込みoutlineを描画できる。

必須構造:

```text
__property_version_library__    # variant原本
__property_version_slots__      # named slot
__property_version_output__     # base AIでは空
```

要件:

- 3レイヤーを互いに異なる名前のroot layerとして各1個だけ置く。
- contractの`sourceMode`を`embedded_outline_slots_v1`とする。
- `targetName`に対応するlogical boundを`__text_bounds_debug__`に1個持つ。
- source reference、各variant、slotをcontractどおりの名前で各1個だけ置く。
- slotのvisible boundsをcontractの`boundsPt`と0.02pt以内で一致させる。
- variantはruntimeで拡大縮小せず、slot中心へ平行移動するだけで収まる寸法にする。
- output layerを空にする。
- libraryとslotはbase PDFに印刷されない状態にする。
- variant出力をactive artboard内へ収める。
- `RENOVATION`、`REFORM`、空値を検証し、未知値はerrorにする。
- 実行後にsource reference、library、slotがすべて除去され、outputだけが残ること。

vectorを使わず、`property_type`だけで見出しを表現するテンプレートでは、`property_version`を`non_rendered_control`として宣言する。意味の異なる固定見出しへ誤bindingしない。

## 10. 設備 capability

設備はテンプレートごとに、DB asset配置方式またはAI内embedded library方式のどちらを使うか宣言する。

### 10.1 embedded library方式

`equipment_slot_contract.json`の`sourceMode = embedded_library_slots_v1`を使う場合、次が必要である。

```text
__equipment_library__           # component原本
__equipment_slots__             # count別named slot
__equipment_output__            # base AIでは空
```

- 3レイヤーを異なる名前のroot layerとして各1個だけ置く。
- library内のgroup layer、component layer、slot group、slot itemをcontractどおりの名前で一意にする。
- componentに実描画itemを1個以上含める。
- outputを完全に空にする。
- libraryとslotを非表示・非印刷とし、library artworkはartboard外へ置く。
- runtimeは拡大縮小せず、componentのvisible bounds中心をslot中心へ移動するだけで配置できるようにする。
- count別slot数と選択component数を一致させる。
- すべての出力をcontractのregionとactive artboard内へ収める。
- 許可したpair以外を重ねない。
- 空グループのlabelを出さない。
- 未知component、capacity不足、duplicate、collision、overflowをerrorにする。
- 実行後にlibraryとslotが完全に削除されること。

改修済み設備を紙面上のグループとして持つ場合も、固定outlineの寄せ集めではなく
embedded componentとしてレイヤー管理する。normal-03の標準groupは次のとおりである。

- `new_exchange`: システムキッチン、ユニットバス、洗面化粧台、トイレ、建具、食洗機、`pipe_update`
- `new_replace`: 全室クロス、フローリング
- `other`: ハウスクリーニング
- `pipe_update`の表示名は「配管更新」とし、他の交換済み設備と同じpalette、slot、count別配置規則を使う。
- 各groupのlabel、component原本、count別slotを一意名のchild layerで管理し、選択されていない設備や空group labelを出力しない。

### 10.2 DB asset方式

外部設備AIを使う場合は、AI内に最大件数を収める領域と、設定が参照するdestination/cleanup layerを用意する。固定デザインをcleanup対象に置かない。座標、順序、最大数、row、pitchはDBまたは配置profileと同じversionで検証する。

設備は0件、1件、部分選択、最大件数、未知ID、連続ジョブを検証する。

## 11. 色相変更と固定要素

`templateHueShiftDeg`が0以外の場合、runtimeはAI内のvector色を広く変更する。既定で除外されるlayer prefixは次だけである。

```text
__text_bounds_debug__
__plan_bounds_debug__
帯
図面
```

- 色相変更するテンプレートは、基準色とDBの`base_hue`を一致させる。
- ロゴ、認証マーク、ブランド色、人物写真、色変更不可の装飾を色相変更対象へ混在させない。
- 現行runtimeにはテンプレート別の追加除外layer sidecarがないため、上記4prefix以外のvectorは変更され得る。
- 特色、gradient、pattern、text runを含む代表fixtureで色相変更後の見た目を確認する。

## 12. AIと一緒に必要なsource bundle

`base_templete.ai`単体では本番挙動を決定できない。source bundleの基本形は次とする。

```text
base_templete.ai
text_layout_policy.config.json
image_replace.config.json
thumbnail.jpg
manifest.json
canonical_render_contract.json       # 1対1以外のbindingを使う場合
image_layer_contract.json            # strict QAで画像root・slot・固定画像を宣言する場合
fixed_text_clearance_contract.json   # dynamic文字と固定文字・separatorの間隔を宣言する場合
property_version_slot_contract.json  # vectorを使う場合
equipment_slot_contract.json         # embedded設備を使う場合
```

- `manifest.json`へtemplate ID、version、source commit、各fileのSHA-256を記録する。
- AIまたはsidecarを変更したら新しい不変versionにする。
- source bundleへ次の派生物を入れない。

```text
base_text_bounds.json
base_templete_text_frame_metadata.json
adjusted_text_bounds.json
inspection.json
final_templete.ai
final_output.ai
```

これらは`residential-flyer`のtemplate-build/VM laneで、凍結したAIから再生成する。

DB側では少なくとも次を同じversionとして登録する。

- `base_ai_file_path`
- `text_bounds_file_path`
- `image_replace_config_file_path`
- `thumbnail_blob_key`
- `image_slot_count`とproperty photo slot関連
- `floorplan_shape`、`life_info_slot_count`、`orientation`
- `photo_selection_mode`、`base_hue`
- `supports_band_override`、`supports_qr`
- 設備profileまたは設備placement

## 13. 受入基準

### 13.1 構造

- 1 artboard、A4横、PDF互換である。
- AI SHA-256とmanifestが一致する。
- 全logical fieldがdirect、derived、non-rendered、vectorのいずれかへ一意に解決される。
- 全direct targetで、境界PathItem 1個、同名・同layer TextFrame 1個である。
- missing、duplicate、nested duplicate、multi-write、ownership collisionが0件である。
- `__plan_bounds_debug__/plan`が1個である。
- 宣言した画像rootが1個、写真slot group、clip、placeholderが各slotにつき1個であり、固定キャプションは宣言した固定前景レイヤーに一意に存在し、固定画像とcleanup対象が混在しない。
- 宣言した写真枠、設備component/slot、property version variantの個数がAI実数と一致する。
- dynamic targetの全PostScript名をVMで解決できる。
- PDF互換ページへdebug、library、slot、制作参照が出ない。

### 13.2 runtime

- API → Worker → Illustrator → AI/PDF/adjusted JSON/logが完走する。
- 全targetで`fits=true`、全文保持、想定行数一致、overflowなしである。
- WARN、ERROR、fallback、missing target/file/layer/font、cleanup失敗が0件である。
- 最終dynamic TextFrameがtargetごとに1個である。
- 写真、plan、帯、QR、設備、vectorが宣言どおり配置・clip・cleanupされる。
- 最終AIに未埋め込みPlacedItemとリンク切れがない。
- 同一ジョブを連続実行して前jobの内容が残らない。
- ローカルmacOS Illustratorはauthoring、静的構造、元AI不変、自己収まりの確認に使い、
  DEV合否の最終描画は実運用と同じWindows VM Illustratorで判定する。
- MacとWindowsでArea Textの複製・再取得挙動が異なる場合、片方だけの成功を
  cross-platform合格にしない。Windows VM最終AIでtargetごとのTextFrameが1個、
  全文保持、想定行数、visual cropが合格することを要求する。
- source-referenceは、元ネタと同一の物件情報、写真、間取り、設備選択、`property_version`、改行、半角・全角空白を入力する。比較を通すためだけのproperty別の座標補正や0差分layout directiveをfixtureへ追加しない。
- source-referenceで元ネタの写真・間取りを維持する場合は、置換を無効化したことをconfigとreportへ記録する。置換経路の検証は別のnormal fixtureで必ず行う。

最低限、次のfixtureを含める。

- source-reference
- normal
- long text
- empty
- negative: missing/duplicate/unknown
- portrait/landscape写真
- portrait/landscape plan
- 設備0件/部分/最大/未知ID
- `property_version`: RENOVATION/REFORM/空/未知値
- sequential job

DEVへ有効化する版は、少なくとも次の状態遷移を同一version・同一AI SHAで通す。

```text
SOURCE_RECEIVED
→ MANIFEST_PASS
→ BLOB_STAGED
→ STATIC_PASS
→ CANONICAL_PASS
→ GENERATOR_VISUAL_PASS
→ DEV_STAGED (is_active=false)
→ RESIDENTIAL_E2E_PASS
→ USER_APPROVED
→ DEV_ACTIVE
```

`RESIDENTIAL_E2E_PASS`は、実際のDEV API → Worker → Windows VM Illustrator経路で
`source-reference`、`normal`、`long`、`empty`を実行した結果で判定する。
設備は最大/部分/空、`property_version`は`RENOVATION`/`REFORM`/空、写真4枠とplanを
matrix全体で網羅する。非対応の帯・QRは「未入力」ではなく、DB capabilityと結果の
両方で明示的にN/Aであることを確認する。各jobでWARN、ERROR、fallback、missing、
cleanup失敗、`fits=false`を0件にする。同一versionへの明示承認前に`is_active=true`
へ変更してはならない。

### 13.3 視覚

- base AIのPDF互換ページとruntime clean PDFを同じDPIでrenderする。
- source-referenceでは元ネタと同一データをruntimeへ流し、元ネタrenderとruntime出力を同一pixel size・同一DPI・同一color spaceで比較する。
- 元ネタAIにPDF互換ページがない場合は、ローカルIllustratorで一時PDFを書き出す。書き出し前後の元ネタAIのSHA-256が一致し、元ネタを保存しておらず、Illustratorのopen documentが0件へ戻ったことを記録する。
- source、candidate、50% overlay、absolute diff、`黒=一致・白=差分`の二値mask、文字・写真・plan・設備・固定装飾のcropを保存する。
- 二値maskは完全一致用threshold 0と、アンチエイリアス差を分離する実用thresholdの両方を保存し、threshold、差分pixel数、総pixel数、RMSEまたは同等の画像距離をreportへ記録する。
- font、字形、文字run、tracking、scale、baseline、改行、写真crop、重なり順を目視する。
- 複数行文字では文字そのものだけでなく、背景枠、罫線、角丸、下接する色帯を含む
  原寸cropを確認する。`fits=true`やoversetなしだけで固定装飾内の収まりを代替しない。
- API/Workerの完走や`fits=true`だけで視覚合格にしない。
- 白く出た領域をtargetまたは固定要素ごとに分類し、base AI、sidecar、runtime、意図した構造差のいずれに属するか記録してから修正する。
- 許容する構造差は、結合fieldの分割描画など理由・対象・cropをallowlist化する。説明されていない差分、新規WARN、fallback、欠落が1件でもあればrelease不可とする。

## 14. 実装上の「許容」とrelease要件の差

| 現行コードが継続できる状態 | 新規strictテンプレートの判定 |
| --- | --- |
| TextFrameを座標・内容・indexで推定 | 不合格。名前とlayerの完全一致を要求 |
| plan名が無く先頭guideを使用 | 不合格。`plan`を1個要求 |
| 写真を元file名や英字label位置でmatch | 不合格。`img_<slot-key>`を一意に要求 |
| 写真file欠落をWARNにして続行 | 不合格 |
| plan asset欠落をskipして続行 | plan使用テンプレートでは不合格 |
| 帯/QR asset欠落をskipして続行 | capability有効時は不合格 |
| display keyに対応するtext bounds不足をAPI warning | 不合格 |
| legacy aliasの`prise`を解決 | 既存互換のみ。新規は`price` |
| 複数artboardをIllustratorがopen/save | 通常チラシ契約では不合格 |

## 15. 制作時チェックリスト

### AI

- [ ] `base_templete.ai`、PDF互換、A4横1面
- [ ] static link切れなし、不要候補なし
- [ ] canonical 18 fieldのbinding表を作成
- [ ] `__text_bounds_debug__`のtargetが一意
- [ ] direct targetの同名TextFrameが同layerに1個
- [ ] `requireExactSourceFrameName=true`
- [ ] dynamic targetと固定文字の不要な重なりなし
- [ ] `fixed_text_clearance_contract.json`対象の動的文字・固定文字・separator間隔が合格
- [ ] 複数行dynamic文字が固定背景枠内に収まり、背景枠と隣接セクションも交差しない
- [ ] `__plan_bounds_debug__/plan`が1個
- [ ] `画像`rootが1個で、宣言どおりの写真slot、clip、placeholder
- [ ] `画像`は背景より上・`画像キャプション`等の固定前景と文字より下で、固定画像やcleanup対象の混在なし
- [ ] 写真キャプションはslot group外に一意命名され、差し替え前後で表示とz-orderが不変
- [ ] capability使用時のvector/equipment library、slot、空output
- [ ] 全PostScript名がVM解決可能
- [ ] base PDFにdebug/library/slotが出ない

### bundle・登録

- [ ] source bundleに派生JSONを混在させない
- [ ] manifestのversion、commit、SHA-256が一致
- [ ] AI/sidecar変更ごとに新version
- [ ] 写真slot、設備、capability、`base_hue`をDBと一致
- [ ] template-buildで派生資産を再生成

### QA

- [ ] source-reference、normal、long、empty、negative
- [ ] source-reference、normal、long、emptyを実DEV API → Worker → Windows VM Illustratorで実行
- [ ] 元ネタと同一の情報・写真・間取り・設備状態を流したsource-referenceを実行
- [ ] 写真・planの縦横fixture
- [ ] 設備とproperty versionの全分岐
- [ ] 全fits、全文保持、WARN/ERROR/fallback 0
- [ ] source/candidate/overlay/absolute diff/白差分mask/cropを同一DPIで目視
- [ ] 差分threshold、差分pixel数、画像距離、差分分類、allowlistをreportへ記録
- [ ] 元ネタをIllustrator書き出しした場合、AI hash不変・未保存・open document 0件を確認
- [ ] ローカルIllustratorとWindows VM Illustratorの両方で確認し、VM最終AIのtarget重複が0件
- [ ] ユーザー承認前に有効化・PROD反映しない

## 16. 実装根拠

主に次の現行実装を根拠とした。

- `packages/backend/api/app/calc_modules/content_resolution/resolver.py`
- `packages/backend/api/app/services/illustrator_jobs.py`
- `packages/backend/worker/worker/job_processor.py`
- `packages/backend/illustrator/deploy/inject_content_to_final_output.config.json`
- `packages/backend/illustrator/src/inject_content_to_final_output.ts`
- `packages/backend/illustrator/src/inject/features/text-injection/`
- `packages/backend/illustrator/src/inject/features/image-replace/`
- `packages/backend/illustrator/src/inject/features/plan-placement/`
- `packages/backend/illustrator/src/inject/features/property-version-placement/`
- `packages/backend/illustrator/src/inject/features/equipment-placement/`
- `scripts/vm_test/lib/template_asset_builder.rb`
- `scripts/vm_test/exporters/named-contract-v2/export_text_bounds.jsx`
- `documents/notes/template-intake-runtime-validation.md`
- `documents/specification/template_change_regression_rules.md`
