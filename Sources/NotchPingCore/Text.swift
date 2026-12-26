import Foundation

extension String {
    /// The string without invisible format characters (bidi marks, zero-width spaces…) and trimmed.
    ///
    /// Some apps (WhatsApp) put U+200E and friends in the banner text but not in the database record,
    /// so every comparison between both sources goes through this.
    public var cleanedInvisibles: String {
        let scalars = unicodeScalars.filter { $0.properties.generalCategory != .format }
        return String(String.UnicodeScalarView(scalars)).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
