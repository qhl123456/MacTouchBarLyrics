import Foundation

struct LRCLibCandidate: Decodable {
    let id: Int?
    let name: String?
    let trackName: String?
    let artistName: String?
    let albumName: String?
    let duration: Double?
    let instrumental: Bool?
    let plainLyrics: String?
    let syncedLyrics: String?
}

final class LyricService {
    func fetchLyrics(title: String, artist: String, album: String, duration: TimeInterval) async throws -> LyricsPayload {
        let query = [artist, title].filter { !$0.isEmpty }.joined(separator: " ")
        var components = URLComponents(string: "https://lrclib.net/api/search")!
        components.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: artist),
            URLQueryItem(name: "album_name", value: album)
        ]
        let requestURL = components.url!

        var request = URLRequest(url: requestURL)
        request.timeoutInterval = 15
        request.setValue("MacTouchBarLyrics/1.0", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw NSError(domain: "LyricService", code: 1)
        }

        let decoder = JSONDecoder()
        let results = try decoder.decode([LRCLibCandidate].self, from: data)
        guard let best = chooseBest(results: results, title: title, artist: artist, duration: duration) else {
            throw NSError(domain: "LyricService", code: 2)
        }

        let synced = parseLRC(best.syncedLyrics ?? "").map { line in
            TimedLine(time: line.time, text: convertToSimplifiedChinese(line.text))
        }
        let plain = convertToSimplifiedChinese(
            best.plainLyrics?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        )
        return LyricsPayload(
            synced: synced,
            plainText: plain,
            sourceDescription: "LRCLIB"
        )
    }

    private func chooseBest(results: [LRCLibCandidate], title: String, artist: String, duration: TimeInterval) -> LRCLibCandidate? {
        let normalizedTitle = normalize(title)
        let normalizedArtist = normalize(artist)

        return results
            .sorted { lhs, rhs in
                score(lhs, normalizedTitle: normalizedTitle, normalizedArtist: normalizedArtist, duration: duration)
                > score(rhs, normalizedTitle: normalizedTitle, normalizedArtist: normalizedArtist, duration: duration)
            }
            .first(where: { candidate in
                !(candidate.instrumental ?? false)
            })
    }

    private func score(_ candidate: LRCLibCandidate, normalizedTitle: String, normalizedArtist: String, duration: TimeInterval) -> Int {
        var value = 0
        let title = normalize(candidate.trackName ?? candidate.name ?? "")
        let artist = normalize(candidate.artistName ?? "")
        if title == normalizedTitle { value += 60 }
        if title.contains(normalizedTitle) || normalizedTitle.contains(title) { value += 20 }
        if artist == normalizedArtist { value += 60 }
        if artist.contains(normalizedArtist) || normalizedArtist.contains(artist) { value += 20 }
        if let d = candidate.duration, abs(d - duration) < 3 { value += 20 }
        if let synced = candidate.syncedLyrics, !synced.isEmpty { value += 20 }
        if let plain = candidate.plainLyrics, !plain.isEmpty { value += 10 }
        return value
    }

    private func normalize(_ text: String) -> String {
        text.lowercased()
            .replacingOccurrences(of: "（", with: "(")
            .replacingOccurrences(of: "）", with: ")")
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    private func parseLRC(_ lrc: String) -> [TimedLine] {
        let pattern = #"\[(\d{2}):(\d{2})(?:\.(\d{1,3}))?\](.*)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }

        var lines: [TimedLine] = []
        for rawLine in lrc.components(separatedBy: .newlines) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { continue }
            let nsrange = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
            let matches = regex.matches(in: trimmed, options: [], range: nsrange)
            for match in matches {
                guard match.numberOfRanges >= 5,
                      let minRange = Range(match.range(at: 1), in: trimmed),
                      let secRange = Range(match.range(at: 2), in: trimmed),
                      let textRange = Range(match.range(at: 4), in: trimmed) else { continue }
                let minValue = Double(trimmed[minRange]) ?? 0
                let secValue = Double(trimmed[secRange]) ?? 0
                var fractionValue = 0.0
                if let fractionRange = Range(match.range(at: 3), in: trimmed) {
                    let fractionText = String(trimmed[fractionRange])
                    if fractionText.count == 1 {
                        fractionValue = (Double(fractionText) ?? 0) / 10.0
                    } else if fractionText.count == 2 {
                        fractionValue = (Double(fractionText) ?? 0) / 100.0
                    } else {
                        fractionValue = (Double(fractionText) ?? 0) / 1000.0
                    }
                }
                let text = String(trimmed[textRange]).trimmingCharacters(in: .whitespaces)
                if !text.isEmpty {
                    let time = minValue * 60 + secValue + fractionValue
                    lines.append(TimedLine(time: time, text: text))
                }
            }
        }
        return lines.sorted { $0.time < $1.time }
    }

    private func convertToSimplifiedChinese(_ text: String) -> String {
        guard !text.isEmpty else { return text }
        return text.applyingTransform(StringTransform("Traditional-Simplified"), reverse: false) ?? text
    }
}
