import AppKit
import ScreenSaver

struct Settings {
    // Turned-off effects are saved (not turned-on ones), so effects added later start turned on.
    var disabled: [String]
    var seconds: Int
    var shuffle: Bool

    private static var store: UserDefaults {
        return ScreenSaverDefaults(forModuleWithName: "io.github.neckfors.wallpaperfx") ?? .standard
    }

    static func load() -> Settings {
        let seconds = store.object(forKey: "Seconds") as? Int ?? 45
        return Settings(disabled: store.stringArray(forKey: "Disabled") ?? [],
                        seconds: max(10, min(600, seconds)), shuffle: store.bool(forKey: "Shuffle"))
    }

    func save() {
        let store = Settings.store
        store.set(disabled, forKey: "Disabled")
        store.set(seconds, forKey: "Seconds")
        store.set(shuffle, forKey: "Shuffle")
        store.synchronize()
    }

    func playlist(_ all: [Effect]) -> Playlist {
        let chosen = all.filter { !disabled.contains($0.id) }
        return Playlist(chosen.isEmpty ? all : chosen, secondsEach: seconds, shuffle: shuffle)
    }
}

// The window behind the Options button in the macOS screen saver settings.
final class SettingsSheet: NSObject {
    let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 340, height: 300), styleMask: [.titled], backing: .buffered, defer: true)
    private let effects: [Effect]
    private var boxes: [NSButton] = []
    private var settings = Settings.load()
    private let seconds = NSTextField()
    private let shuffle = NSButton(checkboxWithTitle: "Random order", target: nil, action: nil)

    init(effects: [Effect]) {
        self.effects = effects
        super.init()
        window.isReleasedWhenClosed = false
        var rows: [NSView] = [NSTextField(labelWithString: "Effects")]
        boxes = effects.map { effect in
            let box = NSButton(checkboxWithTitle: effect.name, target: nil, action: nil)
            box.state = settings.disabled.contains(effect.id) ? .off : .on
            return box
        }
        rows += boxes

        let numbers = NumberFormatter()
        numbers.allowsFloats = false
        numbers.minimum = 10
        numbers.maximum = 600
        seconds.formatter = numbers
        seconds.integerValue = settings.seconds
        seconds.widthAnchor.constraint(equalToConstant: 60).isActive = true
        rows.append(NSStackView(views: [NSTextField(labelWithString: "Seconds per effect (10 to 600)"), seconds]))

        shuffle.state = settings.shuffle ? .on : .off
        rows.append(shuffle)
        rows.append(NSTextField(labelWithString: "Uses your current desktop picture."))
        rows.append(NSButton(title: "\u{2665} Support the author", target: self, action: #selector(support)))

        let ok = NSButton(title: "OK", target: self, action: #selector(accept))
        ok.keyEquivalent = "\r"
        let cancel = NSButton(title: "Cancel", target: self, action: #selector(dismiss))
        cancel.keyEquivalent = "\u{1b}"
        rows.append(NSStackView(views: [cancel, ok]))

        let stack = NSStackView(views: rows)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        stack.widthAnchor.constraint(greaterThanOrEqualToConstant: 340).isActive = true
        window.contentView = stack
        window.setContentSize(stack.fittingSize)
    }

    // Shows the saved choices again, dropping anything that was cancelled.
    func refresh() {
        settings = Settings.load()
        for (effect, box) in zip(effects, boxes) {
            box.state = settings.disabled.contains(effect.id) ? .off : .on
        }
        seconds.integerValue = settings.seconds
        shuffle.state = settings.shuffle ? .on : .off
    }

    @objc private func support() {
        NSWorkspace.shared.open(URL(string: "https://paypal.me/neckfors")!)
    }

    @objc private func accept() {
        if !boxes.isEmpty && boxes.allSatisfy({ $0.state == .off }) {
            NSSound.beep() // at least one effect must stay on
            return
        }
        for (effect, box) in zip(effects, boxes) {
            settings.disabled.removeAll { $0 == effect.id }
            if box.state == .off { settings.disabled.append(effect.id) }
        }
        settings.seconds = max(10, min(600, seconds.integerValue))
        settings.shuffle = shuffle.state == .on
        settings.save()
        dismiss()
    }

    @objc private func dismiss() {
        if let parent = window.sheetParent {
            parent.endSheet(window)
        } else {
            window.close()
        }
    }
}
