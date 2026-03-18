import SwiftUI
import AppKit
import Combine

@main
struct MacTouchBarLyricsApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var panelController: FloatingPanelController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let controller = LyricsController()
        let panelController = FloatingPanelController(controller: controller)
        self.panelController = panelController

        panelController.showWindow(nil)
        panelController.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

final class LyricsPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

final class FloatingPanelController: NSWindowController {
    private let touchBarController: LyricsTouchBarController

    init(controller: LyricsController) {
        touchBarController = LyricsTouchBarController(controller: controller)
        let contentView = FloatingLyricsRootView(controller: controller)
        let hosting = NSHostingView(rootView: contentView)

        let panel = LyricsPanel(
            contentRect: NSRect(x: 240, y: 140, width: 980, height: 96),
            styleMask: [.titled, .fullSizeContentView, .miniaturizable],
            backing: .buffered,
            defer: false
        )

        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.hidesOnDeactivate = false
        panel.worksWhenModal = true
        panel.isMovableByWindowBackground = true
        panel.ignoresMouseEvents = false
        panel.isReleasedWhenClosed = false

        panel.standardWindowButton(.closeButton)?.isHidden = true
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true

        panel.contentView = hosting

        super.init(window: panel)
        shouldCascadeWindows = false

        DispatchQueue.main.async {
            panel.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

struct FloatingLyricsRootView: View {
    @ObservedObject var controller: LyricsController
    private let lyricGradient = LinearGradient(
        colors: [
            Color(red: 1.0, green: 0.36, blue: 0.35),
            Color(red: 0.32, green: 0.95, blue: 0.62),
            Color(red: 0.34, green: 0.62, blue: 1.0)
        ],
        startPoint: .leading,
        endPoint: .trailing
    )
    private let sideLyricColor = Color(red: 0.76, green: 0.9, blue: 1.0).opacity(0.72)

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color.black.opacity(0.28))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                )
                .overlay(
                    LinearGradient(
                        colors: [
                            Color(red: 1.0, green: 0.18, blue: 0.22).opacity(0.16),
                            Color(red: 0.14, green: 0.82, blue: 0.52).opacity(0.12),
                            Color(red: 0.18, green: 0.48, blue: 1.0).opacity(0.18)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                )
                .shadow(radius: 12)

            VStack(spacing: 0) {
                Spacer(minLength: 0)

                VStack(spacing: 6) {
                    HStack(spacing: 18) {
                        sideLyricView(controller.previousLine, alignment: .leading)

                        Text(controller.displayLine)
                            .font(.system(size: 28, weight: .semibold, design: .rounded))
                            .foregroundStyle(lyricGradient)
                            .shadow(color: Color(red: 1.0, green: 0.22, blue: 0.26).opacity(0.28), radius: 10)
                            .lineLimit(1)
                            .minimumScaleFactor(0.55)
                            .frame(maxWidth: .infinity)
                            .multilineTextAlignment(.center)

                        sideLyricView(controller.nextLine, alignment: .trailing)
                    }
                    .padding(.horizontal, 26)
                    .padding(.top, 12)

                    Text(controller.subheadline)
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundColor(Color(red: 0.76, green: 0.9, blue: 1.0).opacity(0.9))
                        .lineLimit(1)
                        .padding(.horizontal, 30)
                        .padding(.bottom, 12)
                }

                Spacer(minLength: 0)
            }

            VStack {
                HStack {
                    Button(action: { controller.quitApp() }) {
                        Image(systemName: "xmark")
                    }
                    .help("退出")

                    Spacer()
                }
                Spacer()
            }
            .buttonStyle(.plain)
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(Color(red: 0.84, green: 0.93, blue: 1.0).opacity(0.9))
            .padding(12)

            HStack(spacing: 10) {
                Button(action: { controller.minimizeWindow() }) {
                    Image(systemName: "minus")
                }
                .help("最小化")

                Button(action: { controller.toggleAlwaysOnTop() }) {
                    Image(systemName: controller.isAlwaysOnTop ? "rectangle.topthird.inset.filled" : "rectangle")
                }
                .help(controller.isAlwaysOnTop ? "取消置顶" : "置顶到最上层")

                Button(action: { controller.togglePositionLocked() }) {
                    Image(systemName: controller.isPositionLocked ? "pin.fill" : "pin.slash")
                }
                .help(controller.isPositionLocked ? "取消固定位置" : "固定位置，禁止拖动")

                Button(action: { controller.refreshNow() }) {
                    Image(systemName: "arrow.clockwise")
                }
                .help("刷新歌词")
            }
            .buttonStyle(.plain)
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(Color(red: 0.84, green: 0.93, blue: 1.0).opacity(0.9))
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        }
        .frame(width: 980, height: 96)
    }

    private func sideLyricView(_ text: String, alignment: Alignment) -> some View {
        Text(text.isEmpty ? " " : text)
            .font(.system(size: 18, weight: .medium, design: .rounded))
            .foregroundColor(sideLyricColor)
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .frame(maxWidth: .infinity, alignment: alignment)
            .multilineTextAlignment(alignment == .leading ? .leading : .trailing)
    }
}
