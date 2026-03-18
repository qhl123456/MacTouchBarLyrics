import AppKit
import Combine
#if canImport(TouchBarHelper)
import TouchBarHelper
#endif

@MainActor
final class LyricsTouchBarController: TouchBarSystemModalController {
    private let controller: LyricsController
    private let lyricsItem: LyricsLineTouchBarItem
    private var cancellables: Set<AnyCancellable> = []

    init(controller: LyricsController) {
        self.controller = controller
        self.lyricsItem = LyricsLineTouchBarItem(identifier: .lyricsLabel, controller: controller)
        super.init()
        bindLifecycle()
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(250)) { [weak self] in
            self?.present()
        }
    }

    override func touchBarDidLoad() {
        touchBar?.defaultItemIdentifiers = [
            .lyricsLabel,
            .flexibleSpace,
            .refresh
        ]
        touchBar?.principalItemIdentifier = .lyricsLabel

        let item = NSCustomTouchBarItem(identifier: .systemTrayItem)
        let image = NSImage(systemSymbolName: "music.note", accessibilityDescription: "Lyrics")
        let button = NSButton(image: image ?? NSImage(), target: self, action: #selector(present))
        button.bezelColor = .clear
        item.view = button
        systemTrayItem = item
    }

    func touchBar(_ touchBar: NSTouchBar, makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        switch identifier {
        case .lyricsLabel:
            return lyricsItem
        case .refresh:
            let item = NSCustomTouchBarItem(identifier: identifier)
            let button = NSButton(title: "刷新", target: self, action: #selector(refreshTapped))
            button.contentTintColor = NSColor(calibratedRed: 1.0, green: 0.46, blue: 0.42, alpha: 1.0)
            item.view = button
            return item

        default:
            return nil
        }
    }

    private func bindLifecycle() {
        controller.$displayLine
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.present()
            }
            .store(in: &cancellables)

        DispatchQueue.main.async { [weak self] in
            self?.present()
        }
    }

    @objc private func refreshTapped() {
        Task { @MainActor in
            controller.refreshNow()
        }
    }
}

@MainActor
final class LyricsLineTouchBarItem: NSCustomTouchBarItem {
    private let controller: LyricsController
    private let label = NSTextField(labelWithString: "")
    private var cancellables: Set<AnyCancellable> = []
    private let lyricColor = NSColor(calibratedRed: 0.35, green: 0.86, blue: 1.0, alpha: 1.0)
    private let sideColor = NSColor(calibratedRed: 0.75, green: 0.84, blue: 0.96, alpha: 0.72)

    init(identifier: NSTouchBarItem.Identifier, controller: LyricsController) {
        self.controller = controller
        super.init(identifier: identifier)
        configure()
        bind()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func configure() {
        label.attributedStringValue = attributedLyrics(
            previous: controller.previousLine,
            current: controller.displayLine,
            next: controller.nextLine
        )
        label.alignment = .center
        label.lineBreakMode = .byTruncatingMiddle
        label.maximumNumberOfLines = 1
        label.font = .systemFont(ofSize: 14, weight: .semibold)
        label.backgroundColor = .clear
        label.drawsBackground = false
        label.isBezeled = false
        label.frame = NSRect(x: 0, y: 0, width: 900, height: 30)
        view = label
    }

    private func bind() {
        Publishers.CombineLatest3(
            controller.$previousLine,
            controller.$displayLine,
            controller.$nextLine
        )
            .receive(on: RunLoop.main)
            .sink { [weak self] previous, current, next in
                self?.label.attributedStringValue = self?.attributedLyrics(
                    previous: previous,
                    current: current,
                    next: next
                ) ?? NSAttributedString(string: current)
            }
            .store(in: &cancellables)
    }

    private func attributedLyrics(previous: String, current: String, next: String) -> NSAttributedString {
        let result = NSMutableAttributedString()
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byTruncatingMiddle

        func append(_ text: String, color: NSColor, font: NSFont) {
            guard !text.isEmpty else { return }
            result.append(
                NSAttributedString(
                    string: text,
                    attributes: [
                        .foregroundColor: color,
                        .font: font,
                        .paragraphStyle: paragraph
                    ]
                )
            )
        }

        append(previous, color: sideColor, font: .systemFont(ofSize: 12, weight: .medium))
        if !previous.isEmpty && (!current.isEmpty || !next.isEmpty) {
            append("    ", color: sideColor, font: .systemFont(ofSize: 12, weight: .medium))
        }
        append(current, color: lyricColor, font: .systemFont(ofSize: 14, weight: .semibold))
        if !next.isEmpty && (!current.isEmpty || !previous.isEmpty) {
            append("    ", color: sideColor, font: .systemFont(ofSize: 12, weight: .medium))
        }
        append(next, color: sideColor, font: .systemFont(ofSize: 12, weight: .medium))

        if result.length == 0 {
            append(current, color: lyricColor, font: .systemFont(ofSize: 14, weight: .semibold))
        }
        return result
    }
}

extension NSTouchBarItem.Identifier {
    static let lyricsLabel = NSTouchBarItem.Identifier("lyricsLabel")
    static let refresh = NSTouchBarItem.Identifier("refresh")
    static let systemTrayItem = NSTouchBarItem.Identifier("systemTrayItem")
}
