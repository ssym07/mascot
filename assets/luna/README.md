# ルナ（白猫）

参考画像「白猫のポーズ集イラストシート.png」から内蔵image_genで生成。ユーザーの修正指示で尻尾を細くしています。

- atlas.png：4×4。待機・歩行・走行・座り／掴まれ／落下／着地。
- emotes.png：4×4。丸まって寝る・前足の毛繕い・伸び・あくび。
- 再生成：`./scripts/generate_sprites.sh luna build/luna-preview.png`
- 新規ID：jp.sasayama.luna。既存キャラとは独立したluna.deskpalパッケージ。
- 各320×288px、足元y=12、右向き、透過PNG。歩行・走行は4コマの簡易アニメーション。
- 睡眠約9.8秒、毛繕い約4.2秒、伸び2秒、あくび2.25秒。待機終了時40%でポーズ抽選。

## 生成プロンプト

### lunaBase

Transparent sprite atlas EXACT 4 columns x4 rows of equal square cells. Reference is character/style guide: Luna, elegant adult fluffy WHITE CAT with pale mint green eyes, pink nose and inner ears, long fluffy white tail, natural feline proportions, painterly fur with subtle warm gray shading, NO collar. Match reference, not chibi. All cats face RIGHT in side profile, same scale. Each whole cat ONLY occupies central 65% cell width and height, at least 15% TRANSPARENT margin on ALL sides of EACH cell. Never cross grid boundaries. Row1 four idle standing frames subtle breathing, third blinking. Row2 four distinct consecutive walk cycle poses: near front paw forward, passing, backwards/opposite contact, lifted returning; coordinate hind legs naturally. Row3 four running cycle poses extended flight, front landing, tucked flight, hind pushing. Row4 sitting, gently dangling with bent paws (dragged), falling reaching paws down, landing crouch. True transparent background, no shadows floor text symbols grid. Entire ears and tail inside each cell.

### lunaRepair

Repair layout of this 4x4 sprite atlas. Preserve exact white cat appearance and 16 poses and ordering. Square image, EXACT regular 4 columns 4 rows. SHRINK each cat to 65% current size centered within its own cell, with huge empty transparent gutters between cats. Every whole tail and paw entirely inside its own cell, at least 15% padding each side. No clipping. Preserve true alpha transparency, remove any background, no text or lines. All right facing.

### lunaTail

Edit ONLY the tails in every cat in this 4x4 atlas: make tail thickness about 55-60% of current thickness, elegant slender natural cat tail with lightly fluffy edges and tapered tip, not a bushy fox plume. Preserve tail length, poses, body, face, white fur, mint eyes, camera, scale and exact 4x4 grid spacing. Keep all cats wholly inside cells with transparent gutters. True transparent background. No other changes.

### lunaEmote

Create transparent 4x4 animation atlas EXACT 16 equal cells. Match reference cat Luna exactly: elegant adult white fur, mint eyes, pink ears/nose, SLENDER lightly fluffy tapered tail (not bushy), painterly natural feline proportions. Every complete cat inside CENTRAL 60% cell with huge transparent gutters, equal body scale, RIGHT-facing. Row1 SLEEP four stages: lying head raised; head down eyes closing; curled in round ball asleep nose tucked toward tail; same curled sleeping subtle breathing. Row2 PAW GROOMING four stages: sitting with near front paw raised; tongue visibly licking raised paw; paw wiping face; licking paw again. Row3 STRETCH four stages: beginning lean forward; front paws reach far forward chest near ground hindquarters HIGH and rear legs straight; deepest same stretch eyes closed tail curled up; return toward standing. Row4 YAWN four stages: sitting mouth opening; head tipped up eyes closed mouth WIDE OPEN pink tongue; same full yawn; mouth closing. Preserve exact white fur and slender tail from reference. No shadows, ground, text, symbols or grid. True transparent background. All limbs fit inside each cell.

### lunaEmoteRepair

Repair layout of this 4x4 sprite atlas. Preserve exact white cat appearance and 16 poses and ordering. Square image, EXACT regular 4 columns 4 rows. SHRINK each cat to 65% current size centered within its own cell, with huge empty transparent gutters between cats. Every whole tail and paw entirely inside its own cell, at least 15% padding each side. No clipping. Preserve true alpha transparency, remove any background, no text or lines. All right facing. IMPORTANT keep tail SLENDER, reduce tail thickness in stretch poses to 60%, lightly fluffy tapered natural cat tail. All poses retain same physical body scale.

