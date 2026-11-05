import AppKit
import DeskPalCore
import os

enum Log {
    static let characters = Logger(subsystem: "jp.sasayama.DeskPal", category: "characters")
}

/// アプリ全体の状態、キャラ選択、永続化（DESIGN.md 4章）
@MainActor
final class AppModel: ObservableObject {
    private enum Keys {
        static let selectedCharacterID = "selectedCharacterID"
        static let isPaused = "isPaused"
        static let isSpeechEnabled = "isSpeechEnabled"
    }

    @Published private(set) var characters: [CharacterSummary] = []
    @Published private(set) var selectedCharacterID: String?
    @Published private(set) var isPaused: Bool
    @Published private(set) var isSpeechEnabled: Bool

    private let defaults = UserDefaults.standard
    private let repository: CharacterRepository
    private let petManager = PetManager()
    private var loadTask: Task<Void, Never>?

    init() {
        repository = CharacterRepository(bundledDirectory: Self.bundledCharactersURL(),
                                         userDirectory: CharacterRepository.defaultUserDirectory())
        isPaused = UserDefaults.standard.bool(forKey: Keys.isPaused)
        isSpeechEnabled = UserDefaults.standard.object(forKey: Keys.isSpeechEnabled) as? Bool ?? true
        selectedCharacterID = defaults.string(forKey: Keys.selectedCharacterID)
        petManager.contextMenuProvider = { [weak self] in self?.makeContextMenu() }
    }

    func start() {
        petManager.setPaused(isPaused)
        petManager.setSpeechEnabled(isSpeechEnabled)
        reload()
    }

    /// ディレクトリをスキャンし直し、選択中のキャラを読み込み直す
    func reload() {
        let result = repository.scan()
        for failure in result.failures {
            Log.characters.error("\(failure.packageURL.lastPathComponent, privacy: .public) を読み込めませんでした: \(failure.error.description, privacy: .public)")
        }
        characters = result.characters

        // 保存されているキャラが見つからなければ既定のキャラに戻し、保存値も上書きする
        if selectedCharacterID == nil || !characters.contains(where: { $0.id == selectedCharacterID }) {
            selectedCharacterID = CharacterRepository.defaultCharacterID(in: characters)
            defaults.set(selectedCharacterID, forKey: Keys.selectedCharacterID)
        }
        guard let id = selectedCharacterID else {
            Log.characters.error("表示できるキャラクターがありません")
            petManager.removeAll()
            return
        }
        load(id: id)
    }

    func select(id: String) {
        guard id != selectedCharacterID else { return }
        selectedCharacterID = id
        defaults.set(id, forKey: Keys.selectedCharacterID)
        load(id: id)
    }

    func togglePause() {
        isPaused.toggle()
        defaults.set(isPaused, forKey: Keys.isPaused)
        petManager.setPaused(isPaused)
    }

    func toggleSpeech() {
        isSpeechEnabled.toggle()
        defaults.set(isSpeechEnabled, forKey: Keys.isSpeechEnabled)
        petManager.setSpeechEnabled(isSpeechEnabled)
    }

    func openUserCharacterFolder() {
        let url = repository.userDirectory
        do {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        } catch {
            Log.characters.error("キャラフォルダを作れません: \(error.localizedDescription, privacy: .public)")
            return
        }
        NSWorkspace.shared.open(url)
    }

    /// バックグラウンドで全フレームをデコードし、メインスレッドで差し替える。失敗したら元のキャラのまま
    private func load(id: String) {
        guard let summary = characters.first(where: { $0.id == id }) else { return }
        loadTask?.cancel()
        let repository = repository
        loadTask = Task { [weak self] in
            let result = await Task.detached(priority: .userInitiated) {
                Result { try repository.load(summary) }
            }.value
            guard let self, !Task.isCancelled else { return }
            switch result {
            case .success(let character):
                if let speechError = character.speechError {
                    Log.characters.error("\(summary.name, privacy: .public): \(speechError, privacy: .public)")
                }
                self.petManager.show(character)
            case .failure(let error):
                Log.characters.error("\(summary.name, privacy: .public) を読み込めませんでした: \(String(describing: error), privacy: .public)")
            }
        }
    }

    // MARK: - 右クリックメニュー（メニューバーと同じ項目）

    private func makeContextMenu() -> NSMenu {
        let menu = NSMenu()

        let characterMenu = NSMenu()
        for character in characters {
            characterMenu.addItem(ClosureMenuItem(title: displayName(of: character),
                                                  state: character.id == selectedCharacterID ? .on : .off) { [weak self] in
                self?.select(id: character.id)
            })
        }
        characterMenu.addItem(.separator())
        characterMenu.addItem(ClosureMenuItem(title: "キャラフォルダを開く…") { [weak self] in self?.openUserCharacterFolder() })
        characterMenu.addItem(ClosureMenuItem(title: "再読み込み") { [weak self] in self?.reload() })

        let characterItem = NSMenuItem(title: "キャラクター", action: nil, keyEquivalent: "")
        characterItem.submenu = characterMenu
        menu.addItem(characterItem)
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem(title: "おしゃべり", state: isSpeechEnabled ? .on : .off) { [weak self] in
            self?.toggleSpeech()
        })
        menu.addItem(ClosureMenuItem(title: isPaused ? "再開" : "一時停止") { [weak self] in self?.togglePause() })
        menu.addItem(ClosureMenuItem(title: "終了") { NSApp.terminate(nil) })
        return menu
    }

    func displayName(of character: CharacterSummary) -> String {
        character.source == .user ? "\(character.name)（ユーザー追加）" : character.name
    }

    /// .app では Contents/Resources/Characters、swift run では SwiftPM のリソースバンドルを使う
    private static func bundledCharactersURL() -> URL? {
        Bundle.main.url(forResource: "Characters", withExtension: nil)
            ?? Bundle.module.url(forResource: "Characters", withExtension: nil)
    }
}

/// クロージャで動く NSMenuItem
final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(title: String, state: NSControl.StateValue = .off, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        self.target = self
        self.state = state
    }

    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func fire() { handler() }
}
