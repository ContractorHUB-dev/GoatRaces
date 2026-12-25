import Foundation
import Observation

/// A guest who signed up on their phone: how to reach them, and exactly what they agreed to.
///
/// An email or a mobile number is kept only if the guest ticked the box for that kind of message,
/// so everything in a record is something the venue may use. The words on the box are kept with
/// the record, because what was agreed to is whatever the phone showed at the time.
struct Contact: Codable, Equatable, Identifiable {
    var id: String
    var name = ""
    /// "" when the guest did not agree to emails.
    var email = ""
    /// "+" and digits, e.g. "+14015550123". "" when the guest did not agree to texts.
    var phone = ""
    var emailConsentAt: Date?
    var textConsentAt: Date?
    var emailConsentText = ""
    var textConsentText = ""
    /// The venue the guest was signing up to hear from.
    var venue = ""
    var signedUpAt: Date
    /// The phones (the random ids their browsers keep) that signed up with these details.
    var players: [String] = []

    /// For the guest's own phone: enough to recognise, not enough to read off a stranger's screen.
    var hint: String {
        var parts: [String] = []
        if let at = email.firstIndex(of: "@") {
            parts.append(String(email.prefix(1)) + "•••" + email[at...])
        }
        if phone.count >= 4 { parts.append("•••" + phone.suffix(4)) }
        return parts.joined(separator: " and ")
    }
}

/// Everyone who has signed up, kept on this Apple TV until staff download or delete the list.
/// Main thread only.
@Observable
final class GuestList {
    static let shared = GuestList(file: GuestList.contactFile)

    static let maxContacts = 20_000
    static let maxNameLength = 60
    static let maxEmailLength = 120

    /// What a guest typed and ticked.
    struct Form: Decodable, Equatable {
        var name = ""
        var email = ""
        var phone = ""
        var emailOK = false
        var textOK = false

        init(name: String = "", email: String = "", phone: String = "", emailOK: Bool = false, textOK: Bool = false) {
            self.name = name; self.email = email; self.phone = phone; self.emailOK = emailOK; self.textOK = textOK
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
            email = try c.decodeIfPresent(String.self, forKey: .email) ?? ""
            phone = try c.decodeIfPresent(String.self, forKey: .phone) ?? ""
            emailOK = try c.decodeIfPresent(Bool.self, forKey: .emailOK) ?? false
            textOK = try c.decodeIfPresent(Bool.self, forKey: .textOK) ?? false
        }

        private enum CodingKeys: String, CodingKey { case name, email, phone, emailOK, textOK }
    }

    enum Refusal: Equatable {
        case badPlayer, nothingGiven, badEmail, badPhone, emailNotAgreed, textNotAgreed, full

        var message: String {
            switch self {
            case .badPlayer: return "Reload the page and try again."
            case .nothingGiven: return "Add an email or a mobile number."
            case .badEmail: return "That email doesn't look right."
            case .badPhone: return "That mobile number doesn't look right. Use all ten digits."
            case .emailNotAgreed: return "Tick the box under your email, or clear the email."
            case .textNotAgreed: return "Tick the box under your mobile number, or clear the number."
            case .full: return "Sign-ups are full for now. Ask your server."
            }
        }
    }

    private(set) var contacts: [Contact] = []

    @ObservationIgnored private let file: URL?

    static var contactFile: URL? {
        let folder = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        return folder?.appendingPathComponent("contacts.json")
    }

    /// `file` is where the list is kept between launches; nil keeps it in memory only.
    init(file: URL? = nil) {
        self.file = file
        if let file, let data = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode([Contact].self, from: data) {
            contacts = saved
        }
    }

    // MARK: What guests are asked to agree to

    /// The words beside each box. Shown on the phone and stored with the sign-up, word for word.
    static func emailConsent(venue: String) -> String {
        "Email me news and offers from \(venue). I can unsubscribe at any time."
    }

    static func textConsent(venue: String) -> String {
        "Text me offers from \(venue) at this number. I agree to receive recurring marketing texts, which may be sent "
            + "by an automated system. Consent is not a condition of any purchase. Message frequency varies. "
            + "Message and data rates may apply. Reply STOP to stop, HELP for help."
    }

    // MARK: Guests

    func contact(for player: String) -> Contact? {
        contacts.first { $0.players.contains(player) }
    }

    func isSignedUp(_ player: String) -> Bool {
        contact(for: player) != nil
    }

    /// Records a sign-up, or says why not. A guest must give at least one way to reach them, and
    /// must have ticked the box for each one they give. Signing up again with an email or number
    /// already on the list adds to that record instead of making a second one.
    @discardableResult
    func signUp(player: String, form: Form, venue: String, now: Date = Date()) -> Refusal? {
        guard PickRoom.isValid(player: player) else { return .badPlayer }
        let typedEmail = form.email.trimmingCharacters(in: .whitespacesAndNewlines)
        let typedPhone = form.phone.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typedEmail.isEmpty || !typedPhone.isEmpty else { return .nothingGiven }

        var email = "", phone = ""
        if !typedEmail.isEmpty {
            guard let clean = Self.cleanEmail(typedEmail) else { return .badEmail }
            guard form.emailOK else { return .emailNotAgreed }
            email = clean
        }
        if !typedPhone.isEmpty {
            guard let clean = Self.cleanPhone(typedPhone) else { return .badPhone }
            guard form.textOK else { return .textNotAgreed }
            phone = clean
        }
        let name = Self.cleanName(form.name)

        let index = contacts.firstIndex { $0.players.contains(player) }
            ?? contacts.firstIndex { (!email.isEmpty && $0.email.lowercased() == email.lowercased()) || (!phone.isEmpty && $0.phone == phone) }
        var record: Contact
        if let index {
            record = contacts[index]
        } else {
            guard contacts.count < Self.maxContacts else { return .full }
            record = Contact(id: UUID().uuidString, signedUpAt: now)
        }
        if !name.isEmpty { record.name = name }
        record.venue = venue
        if !email.isEmpty, record.email.lowercased() != email.lowercased() || record.emailConsentAt == nil {
            record.email = email
            record.emailConsentAt = now
            record.emailConsentText = Self.emailConsent(venue: venue)
        }
        if !phone.isEmpty, record.phone != phone || record.textConsentAt == nil {
            record.phone = phone
            record.textConsentAt = now
            record.textConsentText = Self.textConsent(venue: venue)
        }
        if !record.players.contains(player) { record.players.append(player) }
        if let index { contacts[index] = record } else { contacts.append(record) }
        save()
        return nil
    }

    /// The guest asked for their details back: the whole record goes.
    @discardableResult
    func forget(player: String) -> Bool {
        let before = contacts.count
        contacts.removeAll { $0.players.contains(player) }
        guard contacts.count != before else { return false }
        save()
        return true
    }

    // MARK: Staff

    @discardableResult
    func remove(id: String) -> Bool {
        let before = contacts.count
        contacts.removeAll { $0.id == id }
        guard contacts.count != before else { return false }
        save()
        return true
    }

    func removeAll() {
        contacts = []
        save()
    }

    /// The list as a spreadsheet: one row per guest, newest first, with what each agreed to and when.
    func csv() -> String {
        let stamp = ISO8601DateFormatter()
        let header = ["name", "email", "email_consent_at", "mobile", "text_consent_at", "signed_up_at", "venue",
                      "email_consent_wording", "text_consent_wording"]
        var lines = [header.joined(separator: ",")]
        for contact in contacts.sorted(by: { $0.signedUpAt > $1.signedUpAt }) {
            let fields = [contact.name, contact.email, contact.emailConsentAt.map(stamp.string) ?? "", contact.phone,
                          contact.textConsentAt.map(stamp.string) ?? "", stamp.string(from: contact.signedUpAt), contact.venue,
                          contact.emailConsentText, contact.textConsentText]
            lines.append(fields.map(Self.csvField).joined(separator: ","))
        }
        return lines.joined(separator: "\r\n") + "\r\n"
    }

    // MARK: Cleaning what was typed

    /// One address, with something either side of the @ and a dot in the domain. Nil if not.
    static func cleanEmail(_ raw: String) -> String? {
        let email = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard email.count <= maxEmailLength, email.unicodeScalars.allSatisfy({ $0.value > 32 && $0.value != 127 && !",;<>\"".unicodeScalars.contains($0) }) else { return nil }
        let parts = email.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty else { return nil }
        let labels = parts[1].split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2, labels.allSatisfy({ !$0.isEmpty }), (labels.last?.count ?? 0) >= 2 else { return nil }
        return email
    }

    /// A mobile number as "+" and digits. Ten digits are taken as a US or Canadian number; anything
    /// else must be typed with its country code. Nil if it can't be a phone number.
    static func cleanPhone(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.allSatisfy({ $0.isASCII && ($0.isNumber || " -().+".contains($0)) }) else { return nil }
        let digits = String(trimmed.filter(\.isNumber))
        if trimmed.hasPrefix("+") {
            return (8...15).contains(digits.count) ? "+" + digits : nil
        }
        switch digits.count {
        case 10: return digits.first == "0" || digits.first == "1" ? nil : "+1" + digits
        case 11 where digits.first == "1": return "+" + digits
        default: return nil
        }
    }

    static func cleanName(_ raw: String) -> String {
        // Tabs, line breaks and other control characters become spaces, so words stay apart.
        let kept = String(String.UnicodeScalarView(raw.unicodeScalars.map { CharacterSet.controlCharacters.contains($0) ? " " : $0 }))
        let words = kept.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return String(words.prefix(maxNameLength))
    }

    /// Quoted for a spreadsheet. A value that a spreadsheet would run as a formula (guests type
    /// these, so one could try) gets an apostrophe in front, which makes it plain text.
    static func csvField(_ value: String) -> String {
        var text = value.replacingOccurrences(of: "\r", with: " ").replacingOccurrences(of: "\n", with: " ")
        if let first = text.first, "=+-@\t".contains(first), !isPhone(text) { text = "'" + text }
        return "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    private static func isPhone(_ text: String) -> Bool {
        text.hasPrefix("+") && text.dropFirst().allSatisfy(\.isNumber) && text.count > 8
    }

    private func save() {
        guard let file, let data = try? JSONEncoder().encode(contacts) else { return }
        try? data.write(to: file, options: .atomic)
    }
}
