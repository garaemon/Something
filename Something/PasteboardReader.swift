import AppKit

/// Reads text from a pasteboard for the launcher to show and send.
enum PasteboardReader {
    // Password managers and one-time code fillers mark what they copy with
    // these types, from http://nspasteboard.org, so that other apps leave it
    // alone.
    private static let privateMarkerTypes: Set<NSPasteboard.PasteboardType> = [
        NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"),
        NSPasteboard.PasteboardType("org.nspasteboard.TransientType"),
    ]

    /// The plain text of `pasteboard`, or nil without one or when the
    /// pasteboard marks its contents as concealed or transient, such as a
    /// password that a password manager copied.
    static func readShareableText(from pasteboard: NSPasteboard) -> String? {
        let types = Set(pasteboard.types ?? [])
        guard types.isDisjoint(with: privateMarkerTypes) else { return nil }
        return pasteboard.string(forType: .string)
    }
}
