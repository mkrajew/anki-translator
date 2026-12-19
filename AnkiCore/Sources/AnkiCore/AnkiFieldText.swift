import Foundation

/// Conversions between plain text and Anki field HTML (`docs/ANKIWEB.md` W8).
public enum AnkiFieldText {
    /// Escapes `&`, `<`, `>` so plain text is stored literally in a field.
    public static func escapeHTML(_ text: String) -> String {
        text
            .replacing("&", with: "&amp;")
            .replacing("<", with: "&lt;")
            .replacing(">", with: "&gt;")
    }

    /// Plain text → field HTML: escaped, line breaks as `<br>`.
    public static func fieldHTML(fromPlainText text: String) -> String {
        escapeHTML(text)
            .replacing("\r\n", with: "\n")
            .replacing("\n", with: "<br>")
    }

    /// Removes tags (each replaced by a space) and decodes common entities (`&nbsp;` → space).
    public static func plainText(fromHTML html: String) -> String {
        let withoutTags = html.replacing(#/<[^>]*>/#, with: " ")
        return withoutTags.replacing(#/&(#[0-9]{1,7}|#[xX][0-9a-fA-F]{1,6}|[a-zA-Z]{2,8});/#) { match in
            decodeEntity(String(match.output.1)) ?? String(match.output.0)
        }
    }

    private static func decodeEntity(_ name: String) -> String? {
        switch name {
        case "nbsp": return " "
        case "amp": return "&"
        case "lt": return "<"
        case "gt": return ">"
        case "quot": return "\""
        case "apos": return "'"
        default: break
        }
        let code: UInt32?
        if name.hasPrefix("#x") || name.hasPrefix("#X") {
            code = UInt32(name.dropFirst(2), radix: 16)
        } else if name.hasPrefix("#") {
            code = UInt32(name.dropFirst())
        } else {
            code = nil
        }
        return code.flatMap(Unicode.Scalar.init).map { String(Character($0)) }
    }
}
