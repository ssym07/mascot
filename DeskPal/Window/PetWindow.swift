import AppKit

/// 枠のない透明・最前面のウィンドウ。全Spacesとフルスクリーンのアプリの上に出し、フォーカスは奪わない（DESIGN.md 9.1）
final class PetWindow: NSWindow {
    init(contentSize: NSSize) {
        super.init(contentRect: NSRect(origin: .zero, size: contentSize),
                   styleMask: [.borderless], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        isMovable = false            // 移動は自前で制御する
        isReleasedWhenClosed = false
    }

    override var canBecomeKey: Bool { false }   // フォーカスを奪わない
    override var canBecomeMain: Bool { false }
}
