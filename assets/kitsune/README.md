# きつねの原画

`atlas.png` は内蔵 image_gen で生成した透過PNG（4列×4行）です。
ユーザー提供の「赤目の狐たち.png」を絵柄・キャラクターの参考にしています。
外部APIやAPIキーは使用していません。アプリの実行・再生成時に画像生成サービスは不要です。

## 配置

左から右、上から下へ：

- 1行目：待機4コマ
- 2行目：歩行4コマ
- 3行目：走行4コマ
- 4行目：掴まれ、落下、着地、おすわり

`../../scripts/generate_kitsune_sprites.swift` が原画を等分して切り出し、
共通倍率で384×288pxのキャンバスへ配置します。左下原点の接地位置はy=12です。
アルファチャンネルは維持し、不透明部分の境界を位置合わせに使います。

```sh
./scripts/generate_sprites.sh kitsune build/kitsune-preview.png
```

原画の顔・毛束にはコマ間で小さな差があります。歩行・走行は4コマの簡易アニメーションです。
掴まれ・落下・座りは静止ポーズで、旧ベクター版のpounce/stretchは未登録です。
滑らかさを高める場合は、原画に中間コマを追加してから切り出し定義を更新してください。
旧版は作業時に `build/kitsune-original/` へ退避しています（buildはGit管理外）。

## 生成プロンプト（built-in image_gen）

初回は参考画像を添付して次のプロンプトを使用しました。

> Use case: stylized-concept. Create a production 2D animation sprite atlas for a desktop fox mascot, based on the supplied reference image (style and character reference only). Transparent background with true alpha, no grid lines, labels, shadows or text. Exactly 4 columns by 4 rows, 16 equal cells, image square. Each cell contains exactly one complete SAME fox, facing RIGHT in strict side profile, same scale, same body proportions and baseline, fully contained with generous padding. Elegant adult orange fox, long slender black lower legs, long narrow muzzle, golden eyes with vivid red kabuki eye markings, cream fluffy chest, huge flowing white-tipped tail extending left. Painterly fur tufts and delicate colored edges, no heavy cartoon outline; closely match reference artistry. Character occupies about 84% cell width, 80% cell height. Row 1: four idle frames, relaxed standing, subtle breathing, blink in cell 3. Row 2: four successive WALK cycle keyframes (contact, passing, opposite contact, opposite passing), feet visibly distinct, grounded paws same baseline. Row 3: four successive RUN cycle keyframes (extended, gathering, tucked flight, extending), same scale and registration. Row 4: first cell dangling lifted fox legs loosely bent (dragged); second cell airborne falling fox legs down; third cell landing crouch; fourth cell sitting fox tail curled around paws. Never change camera direction, fur colors or character identity across cells. Tail and ears must fit in every cell. Output high resolution sprite sheet.

初回のシートを添付し、次の修正プロンプトで最終原画を作成しました。

> Repair this sprite atlas. Preserve exactly the same beautiful fox design, painterly fur, colors, poses, 4 columns 4 rows ordering and right facing. CRITICAL: shrink EACH individual fox to 72% of its current size around the CENTER of its own cell, giving large TRANSPARENT gutters on ALL sides of EACH fox. Every whole fox including its tail and nose must fit entirely inside its own quarter-width quarter-height cell, with at least 10% of cell width padding left and right. No character may cross cell boundaries or touch another. Exactly regular 4x4 grid of equal square cells, square image. Keep true transparent background, no shadow, no colored speckles, no grid or text. Clean isolated alpha silhouettes.

## 狐火・あくび（v0.3）

- `fox-fire.png`：独立した赤い狐火。3つを各フレームに重ね、位置・傾き・大きさ・透明度を周期的に変えます。
- `yawn-atlas.png`：2×2のあくび原画。開き始め、大きなあくび2コマ、閉じ終わり。
- 出力は24fps。狐本体のキー画像を保持したまま炎を動かします。あくびは2秒、非ループ、抽選重み14（座りは7）。
- 当たり判定の矩形は狐本体から計算し、炎のためには拡大しません。
- この2素材も内蔵image_genで生成。あくびは既存 `atlas.png` を参照し、狐火は新規生成しています。

あくびの生成プロンプト：

> Create transparent 2x2 equal square cell sprite sheet showing FOUR stages of one gentle YAWN animation of EXACT same fox as reference. Preserve adult slender orange fox, red eye markings, white fluffy chest, black long lower legs, huge white-tipped tail, painterly illustration. Strict RIGHT facing side profile, STANDING on four feet in identical placement and scale in every cell. Top left sleepy eyes mouth starting open; top right head slightly raised eyes closed mouth WIDE OPEN in clear yawn with small pink tongue and visible lower jaw; bottom left same big yawn; bottom right closing mouth relaxed eyes. No fire. Each complete fox occupies 75% cell width, ample transparent padding, no overlaps or cutoffs. Match reference standing anatomy, colors, fur. No text, grid, shadows, background. True alpha.

狐火の生成プロンプト：

> Use case: stylized-concept. Single isolated Japanese kitsunebi spirit flame sprite, upright tapering dancing red flame with three curling pointed licks, deep crimson outer silhouette, vermilion red main flame and small dark burgundy core with a tiny warm peach ember. Painterly elegant colored edges and subtle brush texture to accompany a painted orange fox mascot. Red dominant, NOT blue, not yellow fire. Compact floating teardrop shape, no ground, no smoke, no particles, no face, no text or border. True transparent background, generous padding, one single flame centered. Readable at 25 pixels tall.

## 白い煙の瞬間移動（v0.4）

`smoke.png` は内蔵image_genで作成した白い煙です。
消失 `pose.teleport` と出現 `teleportIn` は各36コマ・24fpsで合計約3秒。
狐と狐火を煙に隠し、消失末尾と出現先頭の完全透明なコマの間だけ移動します。
ポーズ抽選の重みは3（座り7・あくび14）。待機終了ごとの確率は40% × 3/24 = 5%です。同じディスプレイの床上から別の位置を選びます。
ドラッグ、一時停止、画面構成の変更、キャラ切り替えで中断します。

`teleport` は位置移動を伴う予約ポーズ名です。対応する非ループの `teleportIn` が必要で、
出現側がないキャラクターでは抽選対象から除外します。両側の接続フレームは透明にしてください。
再生成時には `build/kitsune-teleport-preview.png` に演出一覧も書き出します。

生成プロンプト：

> Use case: stylized-concept. Single isolated wide oval magical WHITE SMOKE PUFF for a painted fox mascot teleport animation. Dense opaque ivory-white central cloud fully obscuring anything behind it, many soft curling billows around edge, delicate pale gray-blue internal shading, hand-painted storybook texture. Width to height about 4:3. True transparent background outside cloud. No fox, no character, no fire, no ground, no shadow, no text. Entire puff contained with 12% transparent margin. White smoke, not dark smoke.
