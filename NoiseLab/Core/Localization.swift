import Foundation

/// Chinese source keys also keep the standalone DSP checks independent of resources.
func L(_ key: String) -> String {
    NSLocalizedString(key, bundle: .main, value: key, comment: "")
}
