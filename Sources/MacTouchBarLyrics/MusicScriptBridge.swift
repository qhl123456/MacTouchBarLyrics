import Foundation

final class MusicScriptBridge {
    func currentTrack() -> TrackInfo? {
        let source = #"""
tell application "Music"
    if not running then
        return "NOT_RUNNING"
    end if

    set currentState to (player state as text)
    if currentState is not "playing" and currentState is not "paused" then
        return "IDLE"
    end if

    set t to current track
    set trackName to name of t
    set trackArtist to artist of t
    set trackAlbum to album of t
    set trackDuration to duration of t
    set trackPosition to player position

    return trackName & "|||" & trackArtist & "|||" & trackAlbum & "|||" & (trackDuration as text) & "|||" & (trackPosition as text) & "|||" & currentState
end tell
"""#

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", source]

        let outputPipe = Pipe()
        let errorPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError = errorPipe

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return nil
        }

        guard process.terminationStatus == 0 else {
            return nil
        }

        let data = outputPipe.fileHandleForReading.readDataToEndOfFile()
        guard let output = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines), !output.isEmpty else {
            return nil
        }

        if output == "NOT_RUNNING" || output == "IDLE" {
            return nil
        }

        let parts = output.components(separatedBy: "|||")
        guard parts.count == 6 else {
            return nil
        }

        let name = parts[0]
        let artist = parts[1]
        let album = parts[2]
        let duration = Self.parseNumber(parts[3])
        let position = Self.parseNumber(parts[4])
        let isPlaying = parts[5].localizedCaseInsensitiveContains("playing")

        return TrackInfo(
            name: name,
            artist: artist,
            album: album,
            duration: duration,
            position: position,
            isPlaying: isPlaying
        )
    }

    private static func parseNumber(_ text: String) -> Double {
        let normalized = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        return Double(normalized) ?? 0
    }
}
