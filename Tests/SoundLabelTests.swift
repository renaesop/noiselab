import Foundation
import SoundAnalysis

extension Checks {
    // Check the live system taxonomy, not just an app-maintained list of example keys.
    static func soundLabelTests() throws {
        let request = try SNClassifySoundRequest(classifierIdentifier: .version1)
        let identifiers = request.knownClassifications
        check(!identifiers.isEmpty, "Sound Analysis classifier vocabulary is available")
        for (locale, other) in [("en", "Other sound"), ("ja", "その他の音源"),
                                ("zh-Hans", "其他声源"), ("zh-Hant", "其他聲源")] {
            let url = URL(fileURLWithPath: "NoiseLab/\(locale).lproj", isDirectory: true)
            guard let resources = Bundle(url: url) else { fatalError("Missing \(url.path)") }
            let unknown = SoundLabel("future_sound_id", 0.5, bundle: resources)
            check(unknown.name == other, "\(locale) fallback for new categories")
            let missing = identifiers.filter { identifier in
                let label = SoundLabel(identifier, 0.75, bundle: resources)
                return label.id != identifier || label.confidence != 0.75 ||
                    label.name == other || label.name.isEmpty || label.name.contains("_")
            }
            if !missing.isEmpty { print("Untranslated sound identifiers: \(missing)") }
            check(missing.isEmpty, "\(locale) covers \(identifiers.count) classifier labels")
        }
    }
}
