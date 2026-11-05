import AppKit
import DeskPalCore
import SwiftUI

/// メニューバーの 🐾 の中身（DESIGN.md 4.1）
struct CharacterMenu: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Menu("キャラクター") {
            ForEach(model.characters) { character in
                Toggle(isOn: selectionBinding(for: character.id)) {
                    Label {
                        Text(model.displayName(of: character))
                    } icon: {
                        thumbnail(of: character)
                    }
                }
            }
            Divider()
            Button("キャラフォルダを開く…") { model.openUserCharacterFolder() }
            Button("再読み込み") { model.reload() }
        }
        Divider()
        Toggle("おしゃべり", isOn: Binding(get: { model.isSpeechEnabled }, set: { _ in model.toggleSpeech() }))
        Button(model.isPaused ? "再開" : "一時停止") { model.togglePause() }
        Divider()
        Button("終了") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }

    private func selectionBinding(for id: String) -> Binding<Bool> {
        Binding(
            get: { model.selectedCharacterID == id },
            set: { isOn in if isOn { model.select(id: id) } }
        )
    }

    @ViewBuilder
    private func thumbnail(of character: CharacterSummary) -> some View {
        if let image = character.thumbnail {
            Image(nsImage: NSImage(cgImage: image, size: NSSize(width: 16, height: 16)))
        } else {
            Image(systemName: "pawprint")
        }
    }
}
