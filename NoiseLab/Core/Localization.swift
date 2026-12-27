import Foundation

/// Chinese source keys also keep the standalone DSP checks independent of resources.
func L(_ key: String) -> String {
    NSLocalizedString(key, bundle: .main, value: key, comment: "")
}

/// Spectra and stored readings both use fractions in the range 0...1.
func bandPercentage(_ fraction: Double) -> String {
    String(format: "%.1f%%", fraction * 100)
}
