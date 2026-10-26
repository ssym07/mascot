# こむぎちゃん（チワワ）

ユーザー提供の「チワワのポーズ集.png」を参考に、内蔵image_genで作成した透過PNGです。
- atlas.png: 4×4。待機、歩行、走行、掴まれ・落下・着地・立ち姿。
- emotes.png: 4×4。座る、尻尾を振って喜ぶ、舌を出しておねだり、寝る。

再生成: `./scripts/generate_sprites.sh inu build/komugi-preview.png`

全フレーム320×288px、足元y=12、同一倍率で配置。名前「こむぎちゃん」とID jp.sasayama.inuを維持。
歩行・走行は各4キー画像の簡易アニメーションです。喜びは約2.6秒、おねだりは約4.2秒、睡眠は約10.3秒。
座り・喜び・おねだり・睡眠の抽選重みは3・3・2・2。待機終了時40%でいずれかのポーズを選びます。
旧スクリプト・素材はbuild/komugi-original/へ退避（Git管理外）。再生成にAPIキーは不要です。

## 使用した生成プロンプト

### 基本動作（ユーザー参考画像を添付）
Use case: stylized-concept. Production transparent PNG sprite atlas, EXACTLY 4 columns x 4 rows of equal square cells. Character reference supplied: Komugi, adorable fluffy cream-and-tan long-haired CHIHUAHUA, huge upright pink-inner ears, big round dark brown eyes, short muzzle, white forehead blaze, white chest and paws, curled fluffy white-tipped tail, coral pink polka-dot collar. Match warm cute illustrated style. Every cell SAME character and body scale, strict RIGHT-facing profile with visible eye, full body completely contained in central 70% of cell with generous transparent gutters. No text, shadows, floor, hearts, symbols, grid lines or background. Row 1 four standing idle frames, subtle breathing and blink in third. Row 2 four genuinely consecutive WALK cycle frames: near foreleg forward contact; near foreleg passing under chest; near foreleg backward opposite contact; near foreleg lifted forward, corresponding opposing hindlegs. Row 3 four RUN cycle frames: stretched flight, forefeet landing, compact gathered, hindfeet push-off. Row 4: gently dangling lifted dog (dragged); falling dog legs reaching downward; landing crouch; relaxed standing. Keep head, collar, colors and proportions consistent, paws share baseline in grounded frames. True transparency.

### エモート（修正済み基本動作アトラスを添付）
Production transparent animation sprite atlas EXACT regular 4 columns x4 rows. Use supplied chihuahua atlas as EXACT character design reference. Same cream tan fluffy CHIHUAHUA, enormous pink inner ears, dark eyes, forehead white blaze, white chest, pink dotted collar, curled white tipped tail. All dogs face RIGHT, same side or gentle 3/4 right view, same body size. EACH dog fully contained in central 65% of its equal square cell, ample empty transparent gutters all sides. Row1: 4 frames sitting down: standing hindquarters lowering, half seated, fully sitting, sitting blink. Row2: four HAPPY TAIL WAG frames, identical planted standing body smiling, tail visibly sweeping between left/down, raised middle, right/up, middle; show distinctly different tail silhouettes, NOT just static tail, paws stay fixed. Row3: four BEGGING frames, sitting looking UP to right with big hopeful eyes, small PINK TONGUE clearly sticking out, front paw raised reaching, then both paws near chest, then paw lowered; sweet pleading expression. Row4: four SLEEP sequence frames: lying on tummy head raised sleepy, head resting on paws eyes closed, curled sleeping eyes closed, same curled sleeping subtle breath. No floating hearts, no motion lines, no text, no shadows, no background or grid. True alpha transparency. Keep anatomy collar fur proportions coherent.

### 両アトラスの余白修正（各生成画像を添付）
Repair sprite atlas layout only. Keep exact same chihuahua design and all 16 poses, ordering 4x4. Shrink each dog to 70% current size centered in its OWN equal square grid cell. CRITICAL all ears tail paws nose entirely inside each cell with at least 12% transparent padding all sides. Row boundaries must be exact quarters of image height; column boundaries exact quarters width. No crossing cell edges. True transparent background, no symbols or text, no grid. Preserve illustration.

