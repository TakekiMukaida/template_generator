# gracevista-3 2026.08.14.3

状態: LOCAL GATE PENDING / RELEASE BLOCKED

- 縦組みの物件名と部屋番号を、元デザインの横線を挟む2つの物理TextFrameへ分離しました。
- 部屋番号は、このテンプレートが明示したAPI表示変換で数字を`○一二三四五六七八九`へ置換します。
- 「新規リノベーション」は11.803pt、完了日は7.869ptの元デザインの大小へ分離しました。
- Life Informationは各施設名に`■ `を付け、距離をx=590ptから左揃えにしました。施設名のSBと22.672ptの行送りを維持します。
- 埋込済み改修設備のlibrary / slots / output / fixed frameは維持しています。
- 共通APIには宣言がある物理枠だけに働く表示変換を追加しました。Worker、Illustrator runtime、DBは変更していません。
- Local Gate、`normal-03` / `demo-standard`回帰、Windows VM Gate、アップロード、DB参照変更、activate、pushは未実施です。
