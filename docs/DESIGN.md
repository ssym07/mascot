# DeskPal 設計書（MVP / v0.1）

README.md が「何を作るか」をまとめた文書なのに対し、この文書は「Swiftでどう作るか」をまとめたものです。
MVPでは **キャラクターを1体表示し、複数のキャラクターから切り替えられる** ことを対象にします。ただし、内部の設計は複数体を同時に表示できるように作っておきます（後述の「拡張性」を参照）。

---

## 1. 技術スタック

| 項目 | 採用するもの | 理由 |
|------|--------------|------|
| 言語 | Swift 5.9 | — |
| 最小OS | macOS 13 Ventura | `MenuBarExtra` と `SMAppService` が使える |
| アプリの外枠 | SwiftUI の `App` と `MenuBarExtra` | メニューバーのUIを簡単に書ける |
| キャラ用のウィンドウ | AppKit の `NSWindow` / `NSView` | 透明・最前面・全Spacesといった細かな制御はAppKitでしかできない |
| 描画 | `CALayer.contents` に `CGImage` を差し込む | `NSImageView` より軽く、左右反転も `transform` だけで済む |
| 更新ループ | `Timer`（30fps、`tolerance` を設定）→ v0.2で `CVDisplayLink` に移行 | MVPではシンプルさを優先する |
| 設定の保存 | `UserDefaults`（`@AppStorage`） | 保存する項目が少ないため |
| 外部ライブラリ | なし | MVPでは依存を増やさない |

`Info.plist` では次の2つを設定します。
- `LSUIElement = YES`（Dockとアプリ切り替えにアイコンを出さない）
- `NSHighResolutionCapable = YES`

---

## 2. 全体の構成

```
┌──────────────────────── DeskPalApp (SwiftUI) ────────────────────────┐
│  MenuBarExtra ── CharacterMenu（一覧・選択・再読み込み・終了）         │
│        │                                                             │
│        ▼                                                             │
│  AppModel (@MainActor, ObservableObject)                             │
│    ├─ selectedCharacterID  ←→ UserDefaults                           │
│    ├─ CharacterRepository  ── 同梱キャラ / ユーザーが追加したキャラ    │
│    └─ PetManager ── [PetController]（MVPでは1つ）                      │
└───────────────────────────────────────────────────────────────────────┘
                                   │
          ┌────────────────────────┼─────────────────────────┐
          ▼                        ▼                         ▼
   PetController             BehaviorEngine              Physics
   （1体分のまとめ役）        （状態遷移・純粋関数）       （重力・床・壁）
          │
          ├─ PetSurfaces → PetWindow（NSWindow、ディスプレイごとに1枚）
          ├─ PetView（NSView + CALayer、マウス入力）
          └─ SpriteAnimator（フレームの選択）── SpriteAtlas（画像のキャッシュ）
```

### 責務の分け方

| 型 | 責務 | 依存してよいもの |
|----|------|------------------|
| `AppModel` | アプリ全体の状態、キャラ選択、永続化 | Repository, PetManager |
| `CharacterRepository` | キャラパッケージの探索・検証・読み込み | FileManager |
| `CharacterManifest` | `character.json` の `Codable` 型 | なし |
| `SpriteAtlas` | 全アニメーションの `CGImage` を保持（左右反転は描画側で行う） | ImageIO |
| `PetManager` | `PetController` の生成と破棄、画面変化の通知を配る | — |
| `PetController` | 1体分の tick 処理、状態、位置 | 下の4つ |
| `BehaviorEngine` | `(状態, 経過時間, 乱数) → 次の状態` | **AppKitに依存しない**（テスト可能にするため） |
| `Physics` | 速度・重力・床と壁との衝突 | **AppKitに依存しない** |
| `SpriteAnimator` | 状態と経過時間から表示するフレームを決める | SpriteAtlas |
| `PetWindow` / `PetView` | 表示とマウスイベントの受け取り | AppKit |

ロジック（`BehaviorEngine` / `Physics`）をAppKitから切り離しておくのが一番大事な点です。こうしておけば、状態機械のテストを画面なしで実行できます。

---

## 3. キャラクターパッケージ

### 3.1 置き場所

| 種類 | パス | 書き込み |
|------|------|----------|
| 同梱 | `DeskPal.app/Contents/Resources/Characters/` | 不可 |
| ユーザーが追加 | `~/Library/Application Support/DeskPal/Characters/` | 可 |

同じ `id` のキャラが両方にある場合は、**ユーザー側を優先**します（同梱キャラの上書きやカスタマイズができるようにするため）。

### 3.2 フォルダ構成

```
neko.deskpal/                 ← 拡張子が .deskpal のフォルダを1キャラとして扱う
├── character.json            ← マニフェスト（必須）
├── thumbnail.png             ← メニューに出すアイコン（任意、64×64）
└── sprites/
    ├── idle/  idle_00.png, idle_01.png ...
    ├── walk/  walk_00.png ...
    ├── drag/  drag_00.png ...
    ├── fall/  fall_00.png ...
    ├── land/  land_00.png ...          ← 任意
    └── pose/
        ├── wave/ wave_00.png ...
        └── sit/  sit_00.png ...
```

v0.2以降で、拡張子を `.deskpal` にしたパッケージ（Finder上では1つのファイルとして見える）にし、ダブルクリックでインポートできるようにすることを想定しています。

### 3.3 `character.json`

```json
{
  "formatVersion": 1,
  "id": "jp.sasayama.neko",
  "name": "ねこ",
  "version": "1.0.0",
  "author": "ささやま",

  "spriteSize": { "width": 128, "height": 128 },
  "displayScale": 1.0,
  "anchor": { "x": 64, "y": 2 },
  "facing": "right",
  "hitInset": { "top": 10, "left": 20, "bottom": 0, "right": 20 },

  "animations": {
    "idle": { "path": "sprites/idle", "fps": 6,  "loop": true },
    "walk": { "path": "sprites/walk", "fps": 10, "loop": true },
    "drag": { "path": "sprites/drag", "fps": 8,  "loop": true },
    "fall": { "path": "sprites/fall", "fps": 8,  "loop": true },
    "land": { "path": "sprites/land", "fps": 12, "loop": false }
  },

  "poses": [
    { "name": "wave", "path": "sprites/pose/wave", "fps": 8, "loop": false, "weight": 3 },
    { "name": "sit",  "path": "sprites/pose/sit",  "fps": 4, "loop": true,  "duration": [3, 8], "weight": 1 }
  ],

  "behavior": {
    "walkSpeed": 60,
    "idleDuration": [2, 6],
    "walkDistance": [100, 400],
    "poseProbability": 0.3
  }
}
```

| キー | 必須 | 説明 |
|------|------|------|
| `formatVersion` | ○ | マニフェスト形式の版。互換性の判定に使う |
| `id` | ○ | 逆DNS形式の一意なID。選択状態の保存に使う |
| `name` | ○ | メニューに出す表示名 |
| `spriteSize` | ○ | 1フレームのピクセルサイズ。全フレームで同じにする |
| `displayScale` | — | 表示の倍率（既定は1.0）。表示サイズ（pt）は `spriteSize × displayScale ÷ backingScaleFactor` で決まる。`@2x` の素材なら `spriteSize` に2倍の値を書く |
| `anchor` | ○ | 足元の点（画像左下を原点としたピクセル座標）。この点を床に合わせる |
| `facing` | — | 素材が向いている方向（`right` / `left`、既定は `right`） |
| `hitInset` | — | 当たり判定の矩形を画像の矩形から内側に縮める量 |
| `pixelArt` | — | `true` なら拡大時に補間しない（ドット絵向け、既定は `false`） |
| `animations` | ○ | `idle` `walk` `drag` `fall` は必須、`land` `run` は任意（`run` があるキャラだけ走る） |
| `poses` | — | ポーズの一覧。空なら待機と歩行だけになる |
| `poses[].weight` | — | ポーズを抽選するときの重み（既定は1） |
| `poses[].duration` | — | `loop: true` のポーズを続ける秒数の範囲。`loop: false` なら1回再生して終わる |
| `behavior` | — | アプリ側の既定値をキャラごとに上書きする。単位は **pt/s と秒**（tickに依存しない）。キーは `walkSpeed` `idleDuration` `walkDistance` `poseProbability` `runSpeed` `runDistance` `runProbability` |

### 3.4 Swiftの型

```swift
struct CharacterManifest: Codable, Equatable {
    var formatVersion: Int
    var id: String
    var name: String
    var version: String?
    var author: String?
    var spriteSize: Size
    var displayScale: Double?
    var anchor: Point
    var facing: Facing?
    var hitInset: Insets?
    var animations: [String: AnimationSpec]   // "idle", "walk", ...
    var poses: [PoseSpec]?
    var behavior: BehaviorOverrides?
}

struct AnimationSpec: Codable, Equatable {
    var path: String
    var fps: Double
    var loop: Bool
}

struct PoseSpec: Codable, Equatable {
    var name: String
    var path: String
    var fps: Double
    var loop: Bool
    var weight: Double?
    var duration: ClosedRange<Double>?   // JSONの配列 [min, max] からカスタムデコードする
}

/// メニューに表示するための軽い情報（起動時に全キャラ分だけ読む）
struct CharacterSummary: Identifiable, Hashable {
    let id: String
    let name: String
    let thumbnail: CGImage?
    let source: Source          // .bundled / .user
    let packageURL: URL
}

/// 実際に表示するための重い情報（選択されたキャラだけ読む）
struct LoadedCharacter {
    let manifest: CharacterManifest
    let atlas: SpriteAtlas
}
```

### 3.5 読み込みと検証

読み込みは2段階に分けます。

1. **起動時のスキャン**：`character.json` と `thumbnail.png` だけを読み、`[CharacterSummary]` を作る。キャラが数十体あっても速く終わる。
2. **選択時のロード**：選ばれたキャラの全フレームを `CGImageSource` でデコードし、`SpriteAtlas` を作る。メインスレッドを止めないように、`Task.detached` などバックグラウンドで実行する。

検証のルールは次のとおりです。どれかに違反したキャラは**一覧から除外し、理由をログに出します**。

| ルール | 違反したときの扱い |
|--------|--------------------|
| `formatVersion` が対応する範囲内か | 除外 |
| 必須のアニメーション（`idle` `walk` `drag` `fall`）がそろっているか | 除外 |
| 各 `path` にフレームが1枚以上あるか | 除外 |
| 全フレームのピクセルサイズが `spriteSize` と一致するか | 除外 |
| `anchor` が `spriteSize` の範囲内か | 除外 |
| `fps` が0より大きいか | 除外 |
| `id` が重複していないか | ユーザー側を優先し、同梱側を除外 |
| `thumbnail.png` があるか | なくてもよい（`idle_00` を縮小して代わりに使う） |

```swift
enum CharacterLoadError: Error {
    case manifestMissing(URL)
    case manifestDecodeFailed(URL, underlying: Error)
    case unsupportedFormatVersion(Int)
    case missingAnimation(String)
    case noFrames(path: String)
    case frameSizeMismatch(path: String, expected: Size, actual: Size)
    case anchorOutOfBounds
}
```

v0.1ではログ（`os.Logger`）に出すだけにします。v0.2で、メニューに「読み込めなかったキャラ」と理由を表示する予定です。

---

## 4. キャラクター選択

### 4.1 メニューバーの構成

```
くま（メニューバーのアイコン）
├─ キャラクター
│   ├─ ✓ ねこ
│   ├─   いぬ
│   ├─   ロボ           （ユーザー追加）
│   ├─ ─────────
│   ├─ キャラフォルダを開く…
│   └─ 再読み込み
├─ ─────────
├─ 一時停止 / 再開
├─ ログイン時に起動      （v0.2）
└─ 終了                  ⌘Q
```

- 各キャラの行にはサムネイルと名前を表示します。
- 「キャラフォルダを開く…」では、`Application Support/DeskPal/Characters` を（なければ作ってから）Finderで開きます。
- 「再読み込み」では、ディレクトリをスキャンし直します。v0.2で `DispatchSource` を使った自動監視に置き換える予定です。

### 4.2 永続化

| キー | 型 | 既定値 |
|------|----|--------|
| `selectedCharacterID` | `String` | 同梱キャラの先頭（`Characters/` 内を名前順に並べた最初のもの） |
| `isPaused` | `Bool` | `false` |

起動時に `selectedCharacterID` のキャラが見つからなければ（削除された場合など）、既定のキャラに戻し、保存されている値も上書きします。

### 4.3 実行中に切り替えるときの流れ

```
ユーザーがメニューで「いぬ」を選ぶ
   │
   ▼
AppModel.select(id:)
   ├─ 1. selectedCharacterID を保存する
   ├─ 2. バックグラウンドで LoadedCharacter を作る（失敗したら元のキャラのまま、ログを出す）
   └─ 3. メインスレッドで PetController.swapCharacter(_:) を呼ぶ
            ├─ 今の足元の位置（anchorの世界座標）を保存する
            ├─ atlas と behavior を差し替える
            ├─ 新しい spriteSize と displayScale でウィンドウのサイズを変える
            ├─ 足元の位置が変わらないようにウィンドウの原点を計算し直す
            └─ 状態を fall にする（空中から登場し、着地 → idle）
```

足元の位置を基準にして入れ替えるので、サイズが違うキャラに切り替えても、地面に埋まったり浮いたりしません。

---

## 5. 座標系と位置の管理

- AppKitのスクリーン座標（**左下が原点、y軸は上向き**）で統一します。
- `PetController` は「足元の位置 `footPosition: CGPoint`」を正とし、ウィンドウの原点はそこから計算します。

```swift
// ウィンドウの原点 = 足元 − アンカー（pt換算）
let scale = displayScale / backingScaleFactor
var originX = foot.x - anchor.x * scale
// 左を向いているときは画像が左右反転するので、アンカーのx座標も反転させる
if facing != manifest.facing { originX = foot.x - (spriteSize.width - anchor.x) * scale }
let originY = foot.y - anchor.y * scale
```

| 境界 | 値 |
|------|-----|
| 床 | `screen.visibleFrame.minY`（Dockとメニューバーを除いた領域の下端） |
| 左右の壁 | `visibleFrame.minX` / `visibleFrame.maxX`（キャラの幅の半分だけ内側） |
| 天井 | `visibleFrame.maxY`（ドラッグ中はこの上限を超えないように制限する） |

### 5.1 複数ディスプレイ

キャラは「今いる画面」を1つ持ちます（足元の位置を含む画面。`ScreenLayout.screenIndex`）。境界は、今いる画面と、そこから歩いて入れる左右の隣の画面までを1つの `WorldBounds` にまとめたものです（`ScreenLayout.bounds`）。足元が隣の画面に入ったら、その画面を基準にして組み直します。

- **歩いて入れる隣の画面**: `frame` の端が接していて（ずれは2pt以内）、床の高さが今の床より `maxStepUp`（240pt）以内で、キャラが立てる高さがあるもの
- 床は画面ごとに `visibleFrame.minY` の足場（`Platform`）を置きます。隣とつながっている側では、足場を `frame` の端まで伸ばします
- 歩いた先の足場を `Physics.footing` で判定します。床が低ければ `fall` で降り、高ければ `stepJumpVelocity` の初速で `fall` に移って跳び上がります。Dockのあるメイン画面と外部ディスプレイの間で床がずれていても往復できます
- 落下中に段差の側面へぶつかったら、横には進めません
- ドラッグ中は、カーソルのある画面を今いる画面にします。上下に並べた画面へは、ドラッグでだけ移れます
- キャラの大きさ（`SpriteGeometry.backingScale`）はメインディスプレイの倍率で決め、`backingScaleFactor` の違う画面に移っても変えません
- ウィンドウはディスプレイごとに1枚ずつ持ち（`PetSurfaces`）、キャラのうちその画面に入っている部分だけを表示します。1枚のウィンドウが画面をまたぐと、「ディスプレイごとに個別の操作スペース」が有効なとき（macOSの既定）に片方の画面にしか表示されず、境目でちらつくためです。ドラッグ中のウィンドウは、閉じるとマウスのイベントが届かなくなるので、中身を消すだけにします

`NSApplication.didChangeScreenParametersNotification` を受け取ったら、境界を計算し直し、範囲外に出ていれば `fall` 状態で床まで戻します（Dockの位置を変えたときや解像度を変えたときなど）。

---

## 6. 状態機械

### 6.1 状態の定義

```swift
enum PetState: Equatable {
    case idle(remaining: TimeInterval)
    case walk(direction: Direction, remainingDistance: CGFloat, gait: Gait = .walk)   // gait: .walk / .run
    case pose(name: String, remaining: TimeInterval?)   // nilなら1回再生して終わる
    case dragged(grabOffset: CGVector)
    case fall(velocity: CGVector)
    case land                                            // 着地アニメーション。なければ飛ばす
}
```

### 6.2 遷移

| 現在の状態 | イベント・条件 | 次の状態 |
|------------|----------------|----------|
| `idle` | 残り時間が0になった | 確率 `poseProbability` で `pose`（重み付き抽選）、それ以外は `walk`（方向はランダム）。`run` アニメーションがあるキャラは、さらに確率 `runProbability` で走り（`gait: .run`、速さ `runSpeed`、距離 `runDistance`） |
| `walk` | 残りの距離が0になった | `idle` |
| `walk` | 壁に当たった | 向きを反転して `walk` を続ける |
| `pose` | 時間切れ、またはループしないアニメーションの再生が終わった | `idle` |
| どの状態でも | キャラの上で `mouseDown` | `dragged` |
| `dragged` | `mouseUp` | `fall(velocity: 放した瞬間の速度)` |
| `fall` | 床に着いた | `land` があれば `land`、なければ `idle` |
| `land` | 再生が終わった | `idle` |

### 6.3 BehaviorEngine

```swift
protocol RandomSource { mutating func next(in range: ClosedRange<Double>) -> Double }

struct BehaviorEngine {
    var params: BehaviorParams          // アプリの既定値にキャラの上書きを重ねたもの
    var poses: [PoseSpec]

    /// 時間経過による遷移だけを扱う。マウスのイベントは PetController が直接状態を書き換える
    func step(_ state: PetState, dt: TimeInterval,
              animationFinished: Bool, rng: inout some RandomSource) -> PetState
}
```

- 乱数を外から渡すようにしているので、テストではシード固定の乱数を使って遷移を再現できます。
- `dt` を使う方式にしているので、Timerが遅れても移動速度が変わりません。

---

## 7. 物理

| 値 | 既定値 | 単位 |
|----|--------|------|
| `gravity` | 1800 | pt/s² |
| `maxFallSpeed` | 2400 | pt/s |
| `throwVelocityScale` | 1.0 | 放した瞬間の速度にかける倍率 |
| `bounceDamping` | 0.0 | 床で跳ね返るときの係数（MVPでは跳ねない） |
| `airFriction` | 0.98 | 1秒あたりに水平方向の速度に残す割合 |

- 放した瞬間の速度は、ドラッグ中の直近100msのマウス位置から求めます。こうすると「投げる」動きが自然になります。
- `dt` が0.1秒より大きい場合は、0.1秒に切り詰めます（スリープから復帰したときに、すり抜けたり瞬間移動したりするのを防ぐため）。

---

## 8. 描画とアニメーション

### 8.1 SpriteAtlas

```swift
final class SpriteAtlas {
    let frames: [String: [CGImage]]     // "idle", "walk", "pose.wave", ...
    let specs:  [String: AnimationSpec]
}
```

- 画像は `CGImageSourceCreateImageAtIndex` に `kCGImageSourceShouldCacheImmediately: true` を指定してデコードし、表示中にデコードが走らないようにします。
- メモリの目安は、128×128 px × RGBA で1フレームあたり約64KBです。全部で100フレームなら約6.4MBになります。

### 8.2 SpriteAnimator

```swift
struct SpriteAnimator {
    var key: String
    var elapsed: TimeInterval
    mutating func update(dt: TimeInterval, spec: AnimationSpec, frameCount: Int)
        -> (frameIndex: Int, finished: Bool)
}
```

- 状態が変わり、アニメーションのキーも変わったら、`elapsed` を0に戻します。
- `walk` から `walk` への遷移（方向を反転したときなど）では、`elapsed` を0に戻しません（動きが途切れないようにするため）。

### 8.3 PetView

```swift
final class PetView: NSView {
    override var wantsUpdateLayer: Bool { true }
    // layer.contents = cgImage
    // layer.contentsGravity = .resizeAspect
    // layer.magnificationFilter = .nearest   ← ドット絵のキャラの場合（マニフェストに "pixelArt": true を追加して切り替える）
    // 左向き: layer.setAffineTransform(CGAffineTransform(scaleX: -1, y: 1))
}
```

- フレームを差し替えるときは、`CATransaction.setDisableActions(true)` で暗黙のアニメーションを止めます。

---

## 9. ウィンドウとマウス入力

### 9.1 PetWindow

```swift
final class PetWindow: NSWindow {
    init(contentSize: NSSize) {
        super.init(contentRect: .init(origin: .zero, size: contentSize),
                   styleMask: [.borderless], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .stationary,
                              .fullScreenAuxiliary, .ignoresCycle]
        isMovable = false            // 移動は自前で制御する
        isReleasedWhenClosed = false
    }
    override var canBecomeKey: Bool { false }   // フォーカスを奪わない
    override var canBecomeMain: Bool { false }
}
```

### 9.2 マウス

| イベント | 処理 |
|----------|------|
| `mouseDown` | `hitInset` で縮めた矩形の外なら何もしない。中なら `grabOffset` を記録して `dragged` にする |
| `mouseDragged` | `NSEvent.mouseLocation` から `grabOffset` を引いた位置を足元の位置にし、速度を計算するための履歴を残す |
| `mouseUp` | 速度を求めて `fall` にする |
| 右クリック | キャラ用のコンテキストメニュー（キャラの選択、一時停止）。v0.1でメニューバーと同じ項目を出す |

- **カーソルが近づいたら半透明にする**（`HoverFade`）：毎tick `NSEvent.mouseLocation` を見て、当たり判定の矩形から16pt以内なら0.15秒かけて不透明度0.3まで下げ、離れたら戻す。後ろのウィンドウの文字を読めるようにするため。掴んでいる間は不透明に戻す。半透明でもイベントは受け取るので、そのまま掴める。一時停止中もタイマーを止めず、この処理だけ続ける。
- `acceptsFirstMouse(for:)` で `true` を返し、ほかのアプリがアクティブなときでも1回のクリックで掴めるようにします。
- アプリを `NSApp.activate` しないので、ユーザーが作業中のアプリからフォーカスを奪いません。
- 透明な部分のクリック透過（v0.2）：`mouseMoved` を監視し、カーソルの位置にあるピクセルのアルファ値に応じて `ignoresMouseEvents` を切り替えます。

---

## 10. ライフサイクル

| イベント | 処理 |
|----------|------|
| 起動 | スキャン → 選択されたキャラをロード → 画面下端の中央付近で `fall` から登場 |
| 一時停止 | 動きを止める（ウィンドウは表示したまま、`idle` の最初のフレームで固定）。Timerはカーソルでの半透明のために動かし続ける |
| `NSWorkspace.willSleepNotification` | Timerを止める |
| `NSWorkspace.didWakeNotification` | 前回のtickの時刻を今の時刻に戻してから再開する（`dt` が大きくなりすぎないように） |
| 画面の構成が変わった | 境界を計算し直す（5章） |
| 終了 | 特に処理しない（足元の位置は保存しない。v0.2で保存するかどうか検討する） |

---

## 11. 非機能要件

| 項目 | 目標 |
|------|------|
| CPU | 待機や歩行の最中に1コアの2%未満（Apple Silicon、30fps） |
| メモリ | キャラ1体の表示中に50MB未満 |
| 起動時間 | メニューにキャラ一覧が出るまで1秒未満（キャラ20体の場合） |
| キャラの切り替え | 選んでから表示されるまで0.5秒未満 |
| フォーカス | キャラを操作しても、ほかのアプリのキーウィンドウを奪わない |

---

## 12. テスト

| 対象 | 方法 |
|------|------|
| `CharacterManifest` のデコード | 正しいJSONと壊れたJSONのフィクスチャで `XCTest` |
| 検証のルール | テスト用のパッケージ（必須アニメーションなし、サイズ不一致など）を `Tests/Fixtures/` に置く |
| `BehaviorEngine` | シード固定の乱数で、遷移の列が期待どおりになるか確かめる |
| `Physics` | 床との衝突、`dt` の上限、投げたときの速度 |
| 足元の位置を基準にした座標計算 | 左右の向き、スケール、Retinaのとき |
| 手動での確認 | Spacesの切り替え、フルスクリーンのアプリの上、Dockの位置を変えたとき、外部ディスプレイの抜き差し、スリープからの復帰 |

---

### 吹き出し（speech.json）

台詞はキャラパッケージの `speech.json`（任意）に置きます。`character.json` はスプライト生成スクリプトが書き直すため、別ファイルにしています。読めないときはログに出し、台詞なしでキャラは表示します。

```json
{ "chatterProbability": 0.3, "cooldown": 20,
  "lines": { "hello": ["やっほー！"], "idle": ["ひまだなぁ"], "pose.sit": ["よいしょ"],
             "grab": ["わわっ"], "poke": ["なあに？"], "toss": ["きゃー！"],
             "morning": ["おはよう"], "noon": ["…"], "evening": ["…"], "night": ["…"] } }
```

| キー | 出すとき | 確率・制限 |
|------|----------|-----------|
| `hello` | 登場・キャラ切り替え | 必ず |
| `idle` | 待機に入ったとき | `chatterProbability`。クールダウン中は出さない。時間帯の台詞（`morning` 5–10時 / `noon` 11–14時 / `evening` 17–20時 / `night` 22–5時）が40%で混ざる |
| `pose.<名前>` | ポーズを取り始めたとき（`pose.teleport` も可） | 50%。クールダウン中は出さない |
| `grab` | 掴んで6pt以上動かしたとき | 70% |
| `poke` | 動かさずにクリックして放したとき | 必ず |
| `toss` | 900pt/s 以上で投げたとき | 必ず |

選ぶ処理は `SpeechEngine`（DeskPalCore、同じ台詞は続けない）、表示は `SpeechBubble`（クリックを素通りさせる1枚のウィンドウ。今いる画面の `visibleFrame` に収まるよう寄せ、しっぽは頭の上を指したままにする）です。

---

## 13. 拡張性（いまは実装せず、構造だけ用意しておくもの）

- **複数体の同時表示**：`PetManager` は最初から `[PetController]` として持っておきます。複数体に対応するには、選択のUIをチェックボックス式にし、`selectedCharacterIDs: [String]` に変えるだけで済む想定です。
- **描画方式の差し替え**：`SpriteAnimator` と `PetView` を `PetRenderer` プロトコルとしてまとめておけば、Live2DやRiveのレンダラーに差し替えられます。
- **ウィンドウの上を歩く**：`Physics` は床を `[CGRect]`（足場の一覧）として受け取る形にしておき、MVPでは画面の下端の1つだけを渡します。

---

## 14. 配布

- v0.1：手元でビルドして使う（署名なし、またはAd-hoc署名）
- v0.2以降：Developer IDで署名し、公証（notarization）を通してDMGで配布する
- App Sandbox：有効にしても動きます。ユーザーのキャラは、サンドボックスのコンテナ内の `Application Support` に置かれます。「キャラフォルダを開く」も問題なく使えます。

---

## 15. 未決事項

| # | 論点 | 選択肢 | 暫定の方針 |
|---|------|--------|-----------|
| 1 | 素材の形式 | 連番PNG / スプライトシートとJSON | 連番PNG（作りやすさを優先）。スプライトシートにはv0.3で対応 |
| 2 | 同梱するキャラの数 | 1体 / 2〜3体 | 2体（切り替えの動作を確かめるため） |
| 3 | キャラごとに表示倍率をユーザーが変えられるか | MVPに入れる / 入れない | 入れない（マニフェストの `displayScale` だけ） |
| 4 | キャラのインポートの方法 | フォルダに置く / ドラッグ&ドロップ / ダブルクリック | MVPではフォルダに置くだけ |
| 5 | 起動するときの位置 | 毎回中央 / 前回の位置 | 毎回中央 |