
import AVFoundation
import MusicUnderstanding
import SwiftUI

struct ContentView: View {
    @State private var result: MusicUnderstandingSession.SessionResult?
    @State private var url: URL?
    @State private var showImporter: Bool = false
    @State private var processing: Bool = false
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(spacing: 32) {
                Text("Understand Some Music!")
                    .font(.title3.bold())

                Button(
                    action: {
                        showImporter = true
                    },
                    label: {
                        Text("Import And Analyze")
                    }
                )
                .disabled(self.processing)
            }

            if processing {
                ProgressView()
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {

                    if let result {
                        if let rhythm = result.rhythm,
                            let bpm = rhythm.beatsPerMinute
                        {
                            Text("Rhythm: \(bpm.formatted()) BPM")
                                .font(.headline)
                        }

                        if let key = result.key {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Keys")
                                    .font(.headline)
                                ForEach(key.notes, id: \.self) { note in
                                    Text(note)
                                        .padding(.leading, 4)
                                }
                            }
                        }

                        if let pace = result.pace {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Pace")
                                    .font(.headline)
                                ForEach(pace.paces, id: \.self) { pace in
                                    Text(pace)
                                        .padding(.leading, 4)
                                }
                            }
                        }

                        if let instrumentActivity = result.instrumentActivity {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Instruments Used")
                                    .font(.headline)
                                Text(
                                    instrumentActivity.instrumentUsed.joined(
                                        separator: ", "
                                    )
                                )
                                .padding(.leading, 4)
                            }
                        }
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
        .padding()
        .frame(width: 480, height: 360, alignment: .topLeading)
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.audio],
            onCompletion: {
                switch $0 {
                case .success(let url):
                    Task {
                        self.processing = true
                        let _ = url.startAccessingSecurityScopedResource()
                        defer {
                            url.stopAccessingSecurityScopedResource()
                            self.processing = false
                        }
                        do {
                            let result = try await MusicAnalyzer.analyze(
                                url,
                                for: [
                                    .key, .pace, .rhythm, .instrumentActivity,
                                ]
                            )
                            self.result = result
                        } catch (let error) {
                            print(error)
                        }
                    }
                case .failure(let error):
                    print(error)
                }
            }
        )

    }

}

extension InstrumentActivityResult {
    var instrumentUsed: [String] {
        Array(self.activity.filter({ !$0.value.isEmpty }).keys.map(\.rawValue))
    }
}

extension PaceResult {
    var paces: [String] {
        return self.ranges.map({
            "\($0.range.formatted): \($0.value)"
        })
    }
}

extension CMTimeRange {
    var formatted: String {
        return "\(self.start.formatted) - \(self.end.formatted)"
    }
}
extension KeyResult {
    var notes: [String] {
        return self.ranges.map({
            "\($0.range.formatted): \($0.value.tonic.displayName)(\($0.value.mode.displayName))"
        })
    }
}

extension KeyResult.Tonic {
    /// The human-readable name for this tonic (e.g. "C#", "Bb").
    var displayName: String {
        switch self {
        case .a: "A"
        case .aFlat: "A♭"
        case .aSharp: "A♯"
        case .b: "B"
        case .bFlat: "B♭"
        case .c: "C"
        case .cSharp: "C♯"
        case .d: "D"
        case .dFlat: "D♭"
        case .dSharp: "D♯"
        case .e: "E"
        case .eFlat: "E♭"
        case .f: "F"
        case .fSharp: "F♯"
        case .g: "G"
        case .gFlat: "G♭"
        case .gSharp: "G♯"
        }
    }
}

extension KeyResult.Mode {
    /// The human-readable name for this mode (e.g. "Major", "Minor").
    var displayName: String {
        switch self {
        case .major: "Major"
        case .minor: "Minor"
        @unknown default: ""
        }
    }
}

extension CMTime {
    var formatted: String {
        let totalSeconds = CMTimeGetSeconds(self)
        let totalMilliseconds = Int(totalSeconds * 1000)

        let hours = totalMilliseconds / 3_600_000
        let minutes = totalMilliseconds / 60_000
        let seconds = (totalMilliseconds / 1000) % 60
        let milliseconds = totalMilliseconds % 1000

        if hours > 0 {
            return String(
                format: "%d:%02d:%02d.%03d",
                hours,
                minutes,
                seconds,
                milliseconds
            )
        } else {
            return String(
                format: "%02d:%02d.%03d",
                minutes,
                seconds,
                milliseconds
            )
        }
    }
}

class MusicAnalyzer {
    private init() {}

    static func analyze(_ url: URL, for type: Set<AnalysisType>)
        async throws
        -> MusicUnderstandingSession.SessionResult
    {
        let asset = AVURLAsset(url: url)
        // DRM-protected assets can't be decoded for analysis.
        let isProtected = try await asset.load(.hasProtectedContent)
        guard !isProtected else { throw AudioError.protectedContent }

        let session = try await MusicUnderstandingSession(asset: asset)
        // This method can only be called once per session instance.
        // Create a new session to run additional analyses.
        let result = try await session.analyze(for: type)
        return result
    }
}

enum AudioError: LocalizedError {
    // The asset is DRM-protected (for example, an Apple Music download) and can't be decoded.
    case protectedContent

    var errorDescription: String? {
        switch self {
        case .protectedContent:
            "The selected song is using a protected or unsupported format. Please choose a different song to analyze."
        }
    }
}
