# DeskPal（仮）

macOSのデスクトップ上を歩き回ったり、ポーズを取ったりするキャラクターアプリです。Swiftで作ります。
このリポジトリは **MVP（v0.1）** で、「透明ウィンドウ上のスプライトキャラが、状態機械に従って自律的に動き、マウスで掴める。キャラは複数の中から選べる」ところまでを対象にしています。

実装の詳細は [DESIGN.md](DESIGN.md) を参照してください。

---

## MVPのゴール

> デスクトップの下端（Dockの上）を、キャラクターが自律的に歩き、ときどき立ち止まってポーズを取る。マウスで掴んで放すと落下して着地する。メニューバーからキャラクターを切り替えられる。

### 対象とする機能

| # | 機能 | 内容 |
|---|------|------|
| 1 | 透明・最前面の表示 | 枠のない透明なウィンドウにキャラを表示し、常に手前に置く。フォーカスは奪わない |
| 2 | 全デスクトップへの表示 | すべてのSpacesとフルスクリーンのアプリの上に表示する |
| 3 | 歩行 | 画面の下端を左右に歩き、端に着いたら折り返す |
| 4 | 待機・ポーズ | ランダムに立ち止まり、キャラごとに登録したポーズを重み付きで抽選して取る |
| 5 | ドラッグ・投げ | キャラを掴んで移動できる。放したときの勢いで投げられる |
| 6 | 落下・着地 | 重力で落下し、床に着地する（着地のアニメーションは任意） |
| 7 | **キャラクター選択** | 同梱キャラとユーザーが追加したキャラの一覧から選ぶ。選択は再起動しても保持される。実行中に切り替えられる |
| 8 | キャラの追加 | 所定のフォルダに `.deskpal` パッケージを置き、「再読み込み」で一覧に反映する |
| 9 | 一時停止・終了 | メニューバーのアイコンと、キャラの右クリックメニューから操作できる |
| 10 | カーソルで半透明 | カーソルを近づけるとキャラが半透明になり、後ろのウィンドウが読める |
| 11 | 複数ディスプレイ | 左右に並べたディスプレイへ歩いて移動する。床が低い画面へは降り、少し高い画面へは跳んで上る。ドラッグで別の画面へ運べる |
| 12 | 吹き出し | 登場・待機・ポーズ・掴む・クリック・投げたときに、キャラの台詞を頭の上の吹き出しに出す。台詞はパッケージの `speech.json` に書く。メニューの「おしゃべり」でオフにできる |

### MVPに含めないもの（Non-goals）

- 複数のキャラの同時表示（設計上はできるように作っておく）
- 他アプリのウィンドウの上を歩く／壁を登る
- 透明部分のピクセル単位のクリック透過
- Live2D・Spine・3Dなどのリッチな描画
- 設定画面、ログイン時の自動起動
- キャラのドラッグ&ドロップによるインポート

---

## 動作環境

- macOS 13 Ventura 以降
- Xcode 15 以降 / Swift 5.9 以降
- 追加の権限は不要です

---

## セットアップ

Swift Package として構成しています（`.xcodeproj` はありません）。

```bash
git clone <repo-url>
cd DeskPal
open Package.swift        # Xcode で開く
```

1. Xcodeでスキーム `DeskPal` を選び、`⌘R` で実行します（ターミナルなら `swift run DeskPal`）
2. メニューバーにくまのアイコンが出て、画面の下端にキャラが降ってくれば成功です
3. くま → 「キャラクター」から、キャラを切り替えられます

| コマンド | 内容 |
|----------|------|
| `swift test` | `DeskPalCore` のテストを実行する |
| `./scripts/build_app.sh` | `build/DeskPal.app` を組み立てる（Ad-hoc 署名） |
| `./scripts/generate_sprites.sh neko` | くろねこ（ベクター）のスプライトを作り直す（`penguin` でペンギン） |
| `./scripts/generate_sprites.sh inu build/komugi-preview.png` | こむぎちゃん（チワワ）の透過イラストからスプライトを作り直す |
| `./scripts/generate_sprites.sh kitsune build/kitsune-preview.png` | きつねのイラスト原画からスプライトを作り直し、一覧画像を保存する |
| `./scripts/generate_app_icon.sh` | アプリのアイコン（`DeskPal/Resources/AppIcon.icns`）を作り直す |

---

## キャラクターの追加

白猫「ルナ」は歩行・走行・座り・丸まって寝る・前足の毛繕い・伸び・あくびに対応しています。
`./scripts/generate_sprites.sh luna build/luna-preview.png` で再生成できます。
素材と生成プロンプトは [assets/luna/README.md](../assets/luna/README.md) を参照してください。

「こむぎちゃん」はクリーム色のチワワです。歩く・走る・座る・尻尾を振って喜ぶ・舌を出しておねだり・寝る動きに対応します。
原画と生成方法は [assets/komugi/README.md](../assets/komugi/README.md) を参照してください。

同梱の「きつね」は、参考イラストに合わせた透過PNGを使います。待機・歩行・走行・掴まれ・落下・着地・おすわりに対応しています。
周囲に3つの赤い狐火がゆらめき、ときどき2秒のあくびエモートを取ります。
白い煙に隠れ、同じ画面の別の床上に現れる瞬間移動もランダムに行います（約3秒）。ドラッグや一時停止で中断できます。
歩行・走行は4コマ、掴まれ・落下・おすわりは静止ポーズです。原画・生成プロンプト・調整方法は [assets/kitsune/README.md](../assets/kitsune/README.md) を参照してください。
再ビルドして起動後、メニューバーの「キャラクター」から「きつね」を選択できます。

1. くま → 「キャラクター」→「キャラフォルダを開く…」を選びます
   （`~/Library/Application Support/DeskPal/Characters/` が開きます）
2. `○○.deskpal` フォルダをそこにコピーします
3. くま → 「キャラクター」→「再読み込み」を選びます

### パッケージの最小構成

```
mychara.deskpal/
├── character.json
├── thumbnail.png          （任意）
└── sprites/
    ├── idle/ idle_00.png ...
    ├── walk/ walk_00.png ...
    ├── drag/ drag_00.png ...
    ├── fall/ fall_00.png ...
    └── pose/<名前>/ ...    （任意）
```

### 素材のルール

- 背景が透過したPNGにします。1キャラの中では、全フレームを同じピクセルサイズにします
- 素材は右向きで描きます（左向きはプログラム側で左右反転します）
- 足元の位置は全フレームで揃え、その座標を `character.json` の `anchor` に書きます
- `idle` `walk` `drag` `fall` の4つは必須です

`character.json` の書き方とキーの一覧は、[DESIGN.md の3章](DESIGN.md#3-キャラクターパッケージ) にあります。
不正なパッケージは一覧に出ず、理由がログ（Console.app で `DeskPal` を検索）に出ます。

---

## ディレクトリ構成

`BehaviorEngine` や `Physics` などAppKitに依存しないロジックは、テストしやすいように `DeskPalCore` ターゲットに分けています。

```
Package.swift
DeskPal/                          # アプリ本体（AppKit / SwiftUI）
├── App/
│   ├── DeskPalApp.swift          # @main、MenuBarExtra
│   ├── AppModel.swift            # 選択状態・永続化・右クリックメニュー
│   ├── BearIcon.swift            # アイコンのくま（メニューバーと .app で共通）
│   └── CharacterMenu.swift
├── Pet/
│   ├── PetManager.swift          # 更新ループ・画面変化とスリープの通知
│   └── PetController.swift       # 1体分の tick 処理
├── Window/
│   ├── PetWindow.swift
│   └── PetView.swift
├── Resources/
│   ├── AppIcon.icns              # scripts/generate_app_icon.sh で生成
│   └── Characters/
│       ├── neko.deskpal/         # くろねこ（scripts/ で生成、以下同じ）
│       ├── penguin.deskpal/      # ゆうびんペンギン
│       └── inu.deskpal/          # いぬ
└── Info.plist                    # .app にするとき用（LSUIElement など）
DeskPalCore/                      # AppKitに依存しないロジック
├── Characters/
│   ├── CharacterManifest.swift   # character.json の Codable 型
│   ├── CharacterRepository.swift # スキャン・検証・ロード
│   ├── Geometry.swift            # 足元基準の座標計算
│   └── SpriteAtlas.swift
└── Pet/
    ├── PetState.swift
    ├── BehaviorEngine.swift      # 状態遷移
    ├── Physics.swift             # 重力・衝突・投げる速度
    ├── RandomSource.swift        # シード固定できる乱数
    └── SpriteAnimator.swift
Tests/DeskPalCoreTests/           # テスト用パッケージは一時ディレクトリに組み立てる
scripts/
├── build_app.sh
├── generate_app_icon.sh          # generate_app_icon/main.swift と BearIcon.swift をビルドして実行する
├── generate_sprites.sh           # generate_<名前>_sprites.swift をビルドして実行する
├── generate_inu_sprites.swift
├── generate_neko_sprites.swift
└── generate_penguin_sprites.swift
```

---

## 既知の制約

- 当たり判定は矩形（`hitInset` で調整）なので、矩形の中の透明な部分の下にあるアプリはクリックできません
- メインディスプレイの下端だけを床として扱います
- 更新ループが `Timer`（30fps）なので、高負荷時にカクつくことがあります

---

## ロードマップ

- [ ] **v0.1 (MVP)** — 上記の機能1〜9
- [ ] v0.2 — ピクセル単位のクリック透過、`CVDisplayLink` への移行、読み込みエラーのメニュー表示、キャラフォルダの自動監視、ログイン時の起動
- [ ] v0.3 — 複数体の同時表示、他アプリのウィンドウの上を歩く、スプライトシート形式への対応
- [ ] v0.4 — 設定画面（速度、サイズ、頻度）、`.deskpal` のダブルクリックによるインポート
- [ ] v1.0 — 描画層の差し替え（Live2D / Rive）

---

## ライセンス

未定（コードのライセンスと、同梱するキャラ素材のライセンスは、分けて決める予定です）
