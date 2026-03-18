import Foundation
import Combine
import AppKit

struct TrackInfo: Equatable {
    let name: String
    let artist: String
    let album: String
    let duration: TimeInterval
    let position: TimeInterval
    let isPlaying: Bool

    var cacheKey: String {
        "\(artist.lowercased())::\(name.lowercased())"
    }
}

struct TimedLine: Equatable {
    let time: TimeInterval
    let text: String
}

struct LyricsPayload: Equatable {
    let synced: [TimedLine]
    let plainText: String
    let sourceDescription: String
}

@MainActor
final class LyricsController: NSObject, ObservableObject {
    @Published var previousLine: String = ""
    @Published var displayLine: String = "打开 Music 开始播放在线歌曲"
    @Published var nextLine: String = ""
    @Published var subheadline: String = "会自动按 歌名 + 艺人 搜索歌词"
    @Published var isAlwaysOnTop: Bool = true
    @Published var isPositionLocked: Bool = false
    @Published var touchBarVersion: UUID = UUID()

    private(set) var currentTrack: TrackInfo?
    private(set) var currentLyrics: LyricsPayload?
    private var timer: Timer?
    private var manualOffset: Int = 0
    private let lyricService = LyricService()
    private let scriptBridge = MusicScriptBridge()
    private var lastFetchKey: String?

    var currentLineIndex: Int {
        guard let track = currentTrack else { return 0 }
        let baseIndex = currentLyrics?.synced.lastIndex(where: { $0.time <= track.position }) ?? 0
        let shifted = max(0, baseIndex + manualOffset)
        let maxIndex = max(0, (currentLyrics?.synced.count ?? 1) - 1)
        return min(shifted, maxIndex)
    }

    override init() {
        super.init()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.poll()
            }
        }
        poll()
    }

    deinit {
        timer?.invalidate()
    }

    func refreshNow() {
        lastFetchKey = nil
        Task { await fetchLyricsIfNeeded(force: true) }
    }

    func stepLine(delta: Int) {
        manualOffset += delta
        updateDisplayLine()
        touchBarVersion = UUID()
    }

    func resetManualOffset() {
        manualOffset = 0
        updateDisplayLine()
        touchBarVersion = UUID()
    }

    func toggleAlwaysOnTop() {
        guard let panel = lyricsPanel else { return }
        isAlwaysOnTop.toggle()
        panel.isFloatingPanel = isAlwaysOnTop
        panel.level = isAlwaysOnTop ? .statusBar : .normal
        panel.orderFrontRegardless()
    }

    func togglePositionLocked() {
        guard let panel = lyricsPanel else { return }
        isPositionLocked.toggle()
        panel.isMovable = !isPositionLocked
        panel.isMovableByWindowBackground = !isPositionLocked
    }

    func minimizeWindow() {
        guard let panel = lyricsPanel else { return }
        panel.miniaturize(nil)
    }

    func quitApp() {
        NSApp.terminate(nil)
    }

    private func poll() {
        guard let track = scriptBridge.currentTrack() else {
            currentTrack = nil
            currentLyrics = nil
            previousLine = ""
            displayLine = "未检测到 Music 正在播放"
            nextLine = ""
            subheadline = "请先打开 Music 并开始播放歌曲"
            touchBarVersion = UUID()
            return
        }

        let changedTrack = currentTrack?.cacheKey != track.cacheKey
        currentTrack = track

        if changedTrack {
            manualOffset = 0
            previousLine = ""
            displayLine = "正在搜索歌词：\(track.name)"
            nextLine = ""
            subheadline = "\(track.artist)"
            touchBarVersion = UUID()
            Task { await fetchLyricsIfNeeded(force: true) }
        } else {
            updateDisplayLine()
        }
    }

    private func fetchLyricsIfNeeded(force: Bool) async {
        guard let track = currentTrack else { return }
        if !force, lastFetchKey == track.cacheKey { return }
        lastFetchKey = track.cacheKey

        do {
            let payload = try await lyricService.fetchLyrics(title: track.name, artist: track.artist, album: track.album, duration: track.duration)
            currentLyrics = payload
            manualOffset = 0
            updateDisplayLine()
        } catch {
            currentLyrics = nil
            previousLine = ""
            displayLine = "没搜到歌词：\(track.name)"
            nextLine = ""
            subheadline = "\(track.artist) · 可点右上角刷新重试"
            touchBarVersion = UUID()
        }
    }

    private func updateDisplayLine() {
        guard let track = currentTrack else { return }

        if let lyrics = currentLyrics, !lyrics.synced.isEmpty {
            let index = currentLineIndex
            if lyrics.synced.indices.contains(index) {
                previousLine = lineText(at: index - 1, in: lyrics.synced)
                displayLine = lyrics.synced[index].text
                nextLine = lineText(at: index + 1, in: lyrics.synced)
            } else {
                previousLine = ""
                displayLine = track.name
                nextLine = ""
            }
            subheadline = "\(track.artist) · \(timeString(track.position)) / \(timeString(track.duration)) · \(lyrics.sourceDescription)"
        } else if let lyrics = currentLyrics, !lyrics.plainText.isEmpty {
            let firstUseful = lyrics.plainText
                .components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .first(where: { !$0.isEmpty }) ?? track.name
            previousLine = ""
            displayLine = firstUseful
            nextLine = ""
            subheadline = "\(track.artist) · 无时间轴歌词"
        } else {
            previousLine = ""
            displayLine = track.name
            nextLine = ""
            subheadline = "\(track.artist)"
        }
        touchBarVersion = UUID()
    }

    private func timeString(_ value: TimeInterval) -> String {
        guard value.isFinite else { return "0:00" }
        let total = max(0, Int(value))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    private func lineText(at index: Int, in lines: [TimedLine]) -> String {
        guard lines.indices.contains(index) else { return "" }
        return lines[index].text
    }

    private var lyricsPanel: LyricsPanel? {
        NSApp.windows.first(where: { $0 is LyricsPanel }) as? LyricsPanel
    }
}
