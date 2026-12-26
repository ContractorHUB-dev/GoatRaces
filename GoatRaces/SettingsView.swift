import SwiftUI

/// Staff settings. Opened with Play/Pause on the Ready screen; Menu/Back closes it.
struct SettingsView: View {
    @Bindable var store: SettingsStore
    @Environment(\.dismiss) private var dismiss
    @State private var showPhone = ProcessInfo.processInfo.arguments.contains("-settingsPhone")
    /// `-settingsCharacter <id>` opens one character's page (for checking it from the command line).
    @State private var deepLink = UserDefaults.standard.string(forKey: "settingsCharacter")
    @State private var showVenue = ProcessInfo.processInfo.arguments.contains("-settingsVenue")
    @State private var showPrize = ProcessInfo.processInfo.arguments.contains("-settingsPrize")
    @State private var showCaller = ProcessInfo.processInfo.arguments.contains("-settingsCaller")
    /// Debug: `-settingsPlace <spot id>` opens the Back Office on that spot of the course.
    @State private var showPlace = UserDefaults.standard.string(forKey: "settingsPlace").flatMap(Scenery.spot) != nil

    var body: some View {
        ZStack {
            // tvOS presents a cover see-through; the Ready screen must not show behind the settings.
            SettingsBackdrop()
            content
        }
    }

    private var content: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        showPhone = true
                    } label: {
                        LabeledContent("Change settings from a phone", value: store.webEnabled ? "On" : "Off")
                    }
                } footer: {
                    Text("Everything on this screen, as a web page on the bar's Wi-Fi. Easier for typing names and lines, and where coupons are redeemed.")
                }

                Section {
                    NavigationLink {
                        VenueView(store: store)
                    } label: {
                        LabeledContent("Venue", value: store.settings.venue.name)
                    }
                } footer: {
                    Text("Whose place this is: the name, logo and colours on every screen, how rough the jokes are, and setting the app up for a different venue.")
                }

                Section {
                    Picker("Who can pick a goat", selection: rule(\.entry)) {
                        ForEach(HouseRules.Entry.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.navigationLink)
                    if store.settings.rules.entry.takesCode {
                        LabeledContent("The code servers hand out", value: store.settings.rules.entryCode)
                        Button("Make a new code") {
                            store.settings.rules.entryCode = HouseRules.newEntryCode()
                        }
                    }
                    Picker("Who gets the prize", selection: rule(\.prizesPerRace)) {
                        ForEach(HouseRules.prizeChoices, id: \.self) { Text(HouseRules.prizeLabel($0)).tag($0) }
                    }
                    .pickerStyle(.navigationLink)
                    Picker("Coupons are good for", selection: rule(\.couponHours)) {
                        ForEach(HouseRules.couponHourChoices, id: \.self) { Text(HouseRules.couponLabel($0)).tag($0) }
                    }
                    .pickerStyle(.navigationLink)
                    Picker("Before picking, guests", selection: rule(\.signup)) {
                        ForEach(HouseRules.Signup.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.navigationLink)
                    LabeledContent("Guests signed up", value: "\(GuestList.shared.contacts.count)")
                    Picker("Goats in a race", selection: rule(\.goats)) {
                        ForEach(HouseRules.goatChoices, id: \.self) { Text("\($0)").tag($0) }
                    }
                    .pickerStyle(.navigationLink)
                    Picker("A race lasts", selection: rule(\.raceSeconds)) {
                        ForEach(HouseRules.lengthChoices, id: \.self) { Text(HouseRules.lengthLabel($0)).tag($0) }
                    }
                    .pickerStyle(.navigationLink)
                    Picker("Races start", selection: rule(\.raceEveryMinutes)) {
                        ForEach(HouseRules.scheduleChoices, id: \.self) { Text(HouseRules.scheduleLabel($0)).tag($0) }
                    }
                    .pickerStyle(.navigationLink)
                    if store.settings.rules.raceEveryMinutes == 0 {
                        Picker("Once called, guests pick for", selection: rule(\.pickMinutes)) {
                            ForEach(HouseRules.pickChoices, id: \.self) { Text(HouseRules.pickLabel($0)).tag($0) }
                        }
                        .pickerStyle(.navigationLink)
                    }
                } header: {
                    Text("House rules")
                } footer: {
                    Text("How this place runs the game. With a code, guests type it once before they can pick, so staff decide who is in (say, with a purchase). On a schedule, the start screen counts down and the race goes on its own; Start still works. Signing up means an email or mobile number and a ticked box agreeing to hear from you; the list is downloaded from the phone page.")
                }

                Section {
                    ForEach(store.settings.everyone) { character in
                        Picker(character.name, selection: odds(character.id)) {
                            ForEach(RaceSettings.Odds.allCases) { option in
                                Text(option.label).tag(option)
                            }
                        }
                        .pickerStyle(.navigationLink)   // the default on tvOS is a bar of choices with no name on it
                    }
                } header: {
                    Text("Rig the goats")
                } footer: {
                    Text("The rig follows the character, not the ticket number. While anything here is not Fair, numbers are dealt to the goats when the race starts, so every ticket still has the same one-in-eight chance.")
                }

                Section {
                    Picker("Winner by the picks", selection: $store.settings.byPicks) {
                        ForEach(RaceSettings.PickFix.allCases) { option in
                            Text(option.label).tag(option)
                        }
                    }
                    .pickerStyle(.navigationLink)
                } footer: {
                    Text("Decides the race by how many phones picked each goat, counted when the race goes off: the goat with the fewest picks, the most, or the one in the middle. Only goats somebody picked are in it, so somebody always wins; a tie is split by chance, and with no picks the dice decide. It outranks the odds above, and guests are not shown the counts while it is on.")
                }

                Section {
                    ForEach(store.settings.everyone) { character in
                        NavigationLink {
                            CharacterView(store: store, id: character.id)
                        } label: {
                            LabeledContent(character.name, value: "\(character.names.count) goat names")
                        }
                    }
                    if store.settings.cast.count < RaceSettings.maxCast {
                        Button("Add a character") { store.addCharacter() }
                    }
                } header: {
                    Text("The cast")
                } footer: {
                    Text("Every character gets a goat in each race; the randoms fill the other lanes. With more characters than goats in a race, they are drawn for each race.")
                }

                Section {
                    ForEach(Scenery.spots) { spot in
                        NavigationLink {
                            PlaceView(store: store, spot: spot)
                        } label: {
                            LabeledContent(spot.label, value: Scenery.summary(of: spot, in: store.settings))
                        }
                    }
                } header: {
                    Text("Scenery")
                } footer: {
                    Text("The eight spots the goats run past, from the start to the finish. Choose what kind of building stands on each, or leave it empty, and put your own lettering on its sign.")
                }

                Section {
                    NavigationLink {
                        CouponsView(room: .shared)
                    } label: {
                        LabeledContent("Coupons to redeem", value: "\(PickRoom.shared.unredeemed.count)")
                    }
                    TextField("Wi-Fi name to show by the QR code", text: $store.settings.wifiName)
                    Toggle("One pick per phone", isOn: $store.settings.onePickPerAddress)
                } header: {
                    Text("Picking goats")
                } footer: {
                    Text("Guests scan the code on the start screen and pick a goat; winners get a coupon for the prize on their phone. \"One pick per phone\" goes by network address, so nobody can back every goat from one phone. Turn it off if only one guest at a time is able to pick.")
                }

                Section("The show") {
                    Toggle("Jokes and roasts during the race", isOn: $store.settings.heckling)
                    Toggle("Show the dice rolls", isOn: $store.settings.showDice)
                    Toggle("Tight race: down to the wire", isOn: $store.settings.tightRace)
                    NavigationLink {
                        CallerView(store: store)
                    } label: {
                        LabeledContent("Race caller and sound", value: store.settings.call.voice.label)
                    }
                    NavigationLink {
                        PrizeView(store: store)
                    } label: {
                        LabeledContent(store.settings.pickKind == .win ? "Prize" : "Prize: all \(store.settings.pickKind.places) right, in order",
                                       value: store.settings.prizeHeadline)
                    }
                    Picker("Guests pick", selection: $store.settings.pickKind) {
                        ForEach(RaceSettings.PickKind.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.navigationLink)
                    // Past a single pick: what getting only the front of it right wins.
                    ForEach(Array(stride(from: store.settings.pickKind.places - 1, through: 1, by: -1)), id: \.self) { right in
                        Picker(right == 1 ? "Only the winner right" : right == 2 ? "Only the first two right" : "Only the first three right",
                               selection: lesserPrize(right)) {
                            Text("No prize").tag("")
                            ForEach(store.settings.prizeChoices, id: \.self) { Text($0).tag($0) }
                        }
                        .pickerStyle(.navigationLink)
                    }
                }

                Section {
                    Button("Reset everything to \(Venue.houseName)'s cast and settings", role: .destructive) {
                        store.settings = RaceSettings()
                    }
                    Button("Done") { dismiss() }
                }
            }
            .navigationTitle("Back Office")
            .navigationDestination(isPresented: $showPhone) {
                PhoneControlView(store: store, server: .shared)
            }
            .navigationDestination(isPresented: $showPlace) {
                if let spot = UserDefaults.standard.string(forKey: "settingsPlace").flatMap(Scenery.spot) {
                    PlaceView(store: store, spot: spot)
                }
            }
            .navigationDestination(isPresented: $showPrize) {
                PrizeView(store: store)
            }
            .navigationDestination(isPresented: $showCaller) {
                CallerView(store: store)
            }
            .navigationDestination(isPresented: $showVenue) {
                VenueView(store: store)
            }
            .navigationDestination(item: $deepLink) { id in
                CharacterView(store: store, id: id)
            }
        }
    }

    private func odds(_ id: String) -> Binding<RaceSettings.Odds> {
        Binding {
            store.settings.odds(for: id)
        } set: { value in
            store.change(id) { $0.odds = value }
        }
    }

    /// What getting only the first `right` of an exacta, trifecta or superfecta wins: a saved prize, or "" for nothing.
    private func lesserPrize(_ right: Int) -> Binding<String> {
        Binding {
            let held = right <= store.settings.lesserPrizes.count ? store.settings.lesserPrizes[right - 1] : ""
            return store.settings.prizeChoices.first { $0.caseInsensitiveCompare(held) == .orderedSame } ?? ""
        } set: { value in
            var next = store.settings
            while next.lesserPrizes.count < 3 { next.lesserPrizes.append("") }
            next.lesserPrizes[right - 1] = value
            store.settings = next.sanitized()
        }
    }

    /// A house rule, cleaned up as it is set (choosing "code" makes one if there is none).
    private func rule<Value>(_ keyPath: WritableKeyPath<HouseRules, Value>) -> Binding<Value> {
        Binding {
            store.settings.rules[keyPath: keyPath]
        } set: { value in
            var next = store.settings
            next.rules[keyPath: keyPath] = value
            store.settings = next.sanitized()
        }
    }
}

private struct SettingsBackdrop: View {
    var body: some View {
        Color(red: 0.07, green: 0.07, blue: 0.09).ignoresSafeArea()
    }
}

/// Whose place this is, and starting again for a different one.
private struct VenueView: View {
    @Bindable var store: SettingsStore
    @Environment(\.dismiss) private var dismiss
    @State private var newName = ""

    /// A line of the venue's text, clipped as it is typed. A name can't be left blank.
    private func text(_ keyPath: WritableKeyPath<Venue, String>, limit: Int, required: Bool = false) -> Binding<String> {
        Binding {
            store.settings.venue[keyPath: keyPath]
        } set: { value in
            let clipped = RaceSettings.clip(value, to: limit)
            if clipped == nil, required { return }
            var next = store.settings
            next.venue[keyPath: keyPath] = clipped ?? ""
            store.settings = next.sanitized()
        }
    }

    private var palette: Binding<String> {
        Binding {
            store.settings.venue.palette?.id ?? "custom"
        } set: { id in
            guard let chosen = Venue.palettes.first(where: { $0.id == id }) else { return }
            store.settings.venue.accent = chosen.accent
            store.settings.venue.accentSoft = chosen.accentSoft
        }
    }

    var body: some View {
        List {
            Section {
                TextField("Name", text: text(\.name, limit: Venue.maxNameLength, required: true))
                TextField("Line under the name (kind of place, town)", text: text(\.tagline, limit: Venue.maxTaglineLength))
                TextField("What the game is called", text: text(\.event, limit: Venue.maxEventLength, required: true))
            } header: {
                Text("Name")
            }

            Section {
                Picker("Colours", selection: palette) {
                    ForEach(Venue.palettes) { Text($0.name).tag($0.id) }
                    if store.settings.venue.palette == nil { Text("Custom (set from a phone)").tag("custom") }
                }
                .pickerStyle(.navigationLink)
                Picker("Logo", selection: $store.settings.venue.logo) {
                    ForEach(store.settings.venue.logoChoices) { Text($0.label).tag($0) }
                }
                .pickerStyle(.navigationLink)
                HStack(spacing: 40) {
                    BrandLogo(size: 150)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(store.settings.venue.event.uppercased())
                            .font(Theme.brand(70))
                            .foregroundStyle(Theme.accent)
                        Text(store.settings.venue.tagline)
                            .foregroundStyle(Theme.accentSoft)
                    }
                }
                .padding(.vertical, 10)
            } header: {
                Text("Look")
            } footer: {
                Text("To use your own logo, open the Back Office on a phone (\"Change settings from a phone\") and upload it there.")
            }

            Section {
                Picker("Jokes", selection: $store.settings.venue.tone) {
                    ForEach(Venue.Tone.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.navigationLink)
            } footer: {
                Text("\"Keep it clean\" leaves out the names and lines with swearing or drinking jokes in them. Nothing is deleted; switch back and they return.")
            }

            Section {
                TextField("The new venue's name", text: $newName)
                Button("Start over as \(RaceSettings.clip(newName, to: Venue.maxNameLength) ?? "…")", role: .destructive) {
                    guard let name = RaceSettings.clip(newName, to: Venue.maxNameLength) else { return }
                    store.settings = RaceSettings.newVenue(named: name)
                    newName = ""
                }
                .disabled(RaceSettings.clip(newName, to: Venue.maxNameLength) == nil)
            } header: {
                Text("Set up for a different venue")
            } footer: {
                Text("Replaces everything with a clean slate under the new name: no cast yet (generic goats fill the lanes until you add your own people), generic signs on the course, a sign-style logo made from the name, jokes kept clean. Coupons already won are not touched.")
            }
        }
        .navigationTitle("Venue")
    }
}

/// One of the buildings along the course: on or off, and what its sign says.
/// Tonight's prize: pick one from the list, or type a new one.
private struct PrizeView: View {
    @Bindable var store: SettingsStore
    @State private var typed = ""

    private func isCurrent(_ prize: String) -> Bool {
        prize.caseInsensitiveCompare(store.settings.prizeHeadline) == .orderedSame
    }

    private func add() {
        guard RaceSettings.clip(typed, to: RaceSettings.maxPrizeLength) != nil else { return }
        var next = store.settings
        next.choosePrize(typed, keep: true)
        store.settings = next.sanitized()
        typed = ""
    }

    var body: some View {
        List {
            Section {
                ForEach(store.settings.prizeChoices, id: \.self) { prize in
                    Button {
                        store.settings.choosePrize(prize)
                    } label: {
                        HStack {
                            Text(prize)
                            Spacer()
                            if isCurrent(prize) { Image(systemName: "checkmark") }
                        }
                    }
                }
            } header: {
                Text("What the next race is for")
            } footer: {
                Text("On the start screen, on guests' phones and on the coupon. A change made during a race counts from the next race.")
            }
            Section {
                TextField("Type a new prize", text: $typed)
                    .onSubmit(add)
                if RaceSettings.clip(typed, to: RaceSettings.maxPrizeLength) != nil {
                    Button("Use \"\(RaceSettings.clip(typed, to: RaceSettings.maxPrizeLength) ?? "")\" and keep it on the list", action: add)
                }
            } header: {
                Text("A different prize")
            }
            if !store.settings.prizes.isEmpty {
                Section("Take off the list") {
                    ForEach(store.settings.prizes, id: \.self) { prize in
                        Button("Remove \(prize)", role: .destructive) {
                            store.settings.removePrize(prize)
                        }
                    }
                }
            }
        }
        .navigationTitle("Prize")
    }
}

/// One spot on the course: what stands there, and what its sign says.
private struct PlaceView: View {
    @Bindable var store: SettingsStore
    let spot: Scenery.Spot

    private var kind: Scenery.Kind? { Scenery.kind(at: spot, in: store.settings) }

    /// "" is an empty lot.
    private var building: Binding<String> {
        Binding {
            kind?.id ?? ""
        } set: { id in
            var next = store.settings
            Scenery.stand(id.isEmpty ? nil : id, on: spot, in: &next)
            store.settings = next.sanitized()
        }
    }

    private func sign(_ keyPath: WritableKeyPath<Venue.Sign, String>, limit: Int) -> Binding<String> {
        Binding {
            store.settings.venue.signs[spot.id]?[keyPath: keyPath] ?? ""
        } set: { value in
            var sign = store.settings.venue.signs[spot.id] ?? Venue.Sign()
            sign[keyPath: keyPath] = RaceSettings.clip(value, to: limit) ?? ""
            store.settings.venue.signs[spot.id] = sign.title.isEmpty && sign.subtitle.isEmpty ? nil : sign
        }
    }

    var body: some View {
        List {
            Section {
                Picker("Building", selection: building) {
                    ForEach(Scenery.choices(for: spot)) { Text($0.label).tag($0.id) }
                    Text("Nothing (an empty lot)").tag("")
                }
                .pickerStyle(.navigationLink)
            } footer: {
                Text(spot.ground == .water ? "Anything but the beach bar gets a deck on pilings to stand on."
                     : spot.ground == .finish ? "The market hall carries your logo and name. Any other building here gets your name on its sign."
                     : "Any kind of building can stand here.")
            }
            if let kind, kind.hasSign {
                let standing = Scenery.standingLettering(for: kind, at: spot, in: store.settings)
                Section {
                    TextField("Sign (blank for \(standing.title))", text: sign(\.title, limit: Venue.maxSignTitle))
                    TextField("Small print (blank for \(standing.subtitle))", text: sign(\.subtitle, limit: Venue.maxSignSubtitle))
                } header: {
                    Text("What the sign says")
                } footer: {
                    Text("A neighbour, a sister restaurant, a sponsor, a joke.")
                }
            }
        }
        .navigationTitle(spot.label)
    }
}

/// One member of the cast: who they are, how their goat looks and moves, and what is said about them.
private struct CharacterView: View {
    @Bindable var store: SettingsStore
    let id: String
    @Environment(\.dismiss) private var dismiss
    @State private var draftName = ""

    private var character: GoatCharacter {
        store.settings.character(id) ?? GoatCharacter(id: id, name: "")
    }

    private func bind<Value>(_ keyPath: WritableKeyPath<GoatCharacter, Value>) -> Binding<Value> {
        Binding {
            character[keyPath: keyPath]
        } set: { value in
            store.change(id) { $0[keyPath: keyPath] = value }
        }
    }

    private func lines(_ moment: RaceCommentary.Moment) -> Binding<[String]> {
        Binding {
            character.lines[moment.rawValue] ?? []
        } set: { value in
            store.change(id) { $0.lines[moment.rawValue] = value }
        }
    }

    var body: some View {
        List {
            if !character.isRandoms {
                Section {
                    TextField("Name", text: $draftName)
                        .onSubmit {
                            store.change(id) { $0.name = draftName }
                            draftName = character.name
                        }
                } header: {
                    Text("Who")
                } footer: {
                    Text("Their lines follow the name: wherever a line says {who}, this is what's shown.")
                }
            }

            Section("Their goat") {
                Picker("Wears", selection: bind(\.costume)) {
                    ForEach(GoatCharacter.Costume.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.navigationLink)
                Picker("Runs", selection: bind(\.gait)) {
                    ForEach(GoatCharacter.Gait.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.navigationLink)
                Picker("Gets picked on", selection: bind(\.heckle)) {
                    Text("Like anyone else").tag(1)
                    Text("Twice as much").tag(2)
                    Text("Three times as much").tag(3)
                }
                .pickerStyle(.navigationLink)
            }

            Section {
                link("Goat names", bind(\.names), limit: RaceSettings.maxNameLength,
                     note: "The names their goat can run under. One is drawn for each race.")
                link("Taglines", bind(\.taglines), limit: RaceSettings.maxTaglineLength,
                     note: "Shown under the name on the Ready screen. One is drawn for each race.")
                ForEach(RaceCommentary.Moment.allCases, id: \.self) { moment in
                    link("Lines: \(moment.label)", lines(moment), limit: RaceSettings.maxLineLength,
                         note: "{who} is the character's name; {name} is the name their goat is running under. With no lines here, the randoms' lines are used.")
                }
            } header: {
                Text("Words")
            }

            if !character.isRandoms {
                Section {
                    Button("Delete \(character.name)", role: .destructive) {
                        store.removeCharacter(id)
                        dismiss()
                    }
                }
            }
        }
        .navigationTitle(character.name)
        .onAppear { draftName = character.name }
    }

    private func link(_ title: String, _ items: Binding<[String]>, limit: Int, note: String) -> some View {
        NavigationLink {
            StringListView(title: title, note: note, limit: limit, items: items)
        } label: {
            LabeledContent(title, value: "\(items.wrappedValue.count)")
        }
    }
}

/// Coupons guests have won and not yet used. Select one to redeem it.
private struct CouponsView: View {
    let room: PickRoom

    var body: some View {
        List {
            Section {
                if room.unredeemed.isEmpty {
                    Text("Nothing to redeem.")
                }
                ForEach(room.unredeemed) { coupon in
                    Button {
                        _ = room.redeem(code: coupon.code)
                    } label: {
                        HStack(spacing: 30) {
                            Text(coupon.code)
                                .font(.system(size: 34, weight: .black, design: .monospaced))
                            VStack(alignment: .leading) {
                                Text(coupon.prize)
                                Text("#\(coupon.goatNumber) \(coupon.goatName) · \(coupon.issuedAt.formatted(date: .abbreviated, time: .shortened))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("Redeem")
                        }
                    }
                }
            } footer: {
                Text("Match the code on the guest's phone, then select it here. Their phone flips to Redeemed, so a screenshot can't be used twice. Coupons nobody claims are dropped after \(PickRoom.keepDays) days.")
            }
        }
        .navigationTitle("Coupons to redeem")
    }
}

/// A list of short texts: add one, or select one to delete it.
private struct StringListView: View {
    let title: String
    let note: String
    let limit: Int
    @Binding var items: [String]
    @State private var draft = ""

    var body: some View {
        List {
            Section {
                TextField("Add", text: $draft)
                    .onSubmit(add)
            } footer: {
                Text("\(note) Up to \(limit) characters.")
            }

            if !items.isEmpty {
                Section("Select one to delete it") {
                    ForEach(items, id: \.self) { item in
                        Button {
                            items.removeAll { $0 == item }
                        } label: {
                            HStack {
                                Text(item)
                                Spacer()
                                Image(systemName: "trash")
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(title)
    }

    private func add() {
        let text = RaceSettings.clip(draft, to: limit)
        draft = ""
        guard let text else { return }
        items.append(text)   // the store cleans up: a duplicate is dropped again
    }
}

/// Where to point a phone, and the code it needs.
private struct PhoneControlView: View {
    @Bindable var store: SettingsStore
    let server: SettingsServer

    /// Whether the public address is up, in words.
    private var relayStatus: String {
        guard !store.relayAddress.isEmpty else { return "Not used" }
        guard store.relay != nil else { return "That isn't an address" }
        guard store.webEnabled else { return "Off: phones can't connect" }
        switch server.relay.status {
        case .off: return "Off"
        case .connecting: return "Connecting"
        case .online: return "Connected"
        case .trying(let why): return why
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 70) {
            List {
                Section {
                    Toggle("Phones can connect", isOn: $store.webEnabled)
                    Button("New bartender code") { store.newStaffCode() }
                    Button("New admin code") { store.newAccessCode() }
                } footer: {
                    Text("The switch covers the guests' page and the staff page. The bartender code runs the night: next race, start, coupons. The admin code opens every setting. A new code signs out every phone that had the old one.")
                }
                Section {
                    TextField("Public address", text: $store.relayAddress)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    LabeledContent("Connection", value: relayStatus)
                    Picker("Staff page from outside", selection: $store.outsideStaff) {
                        ForEach(OutsideStaff.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.navigationLink)
                } header: {
                    Text("Guests on another network")
                } footer: {
                    Text("Phones normally have to be on this Apple TV's Wi-Fi. If guests can't join it, put a public address here and the QR code sends them there instead, from any network. One pick per address isn't applied that way.")
                }
            }

            VStack(spacing: 22) {
                if !store.webEnabled {
                    Text("Phones can't connect: no picking goats, no settings page.")
                        .multilineTextAlignment(.center)
                        .font(.title3)
                } else if case .failed(let reason) = server.status, server.publicURL == nil {
                    Text("Couldn't start: \(reason)")
                        .font(.title3)
                        .multilineTextAlignment(.center)
                } else if let bartender = server.staffURL(admin: false), let admin = server.staffURL(admin: true) {
                    Text("Scan a code, or open")
                        .foregroundStyle(.secondary)
                    Text("\(bartender)/office")
                        .font(.system(size: 34, weight: .semibold, design: .monospaced))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    HStack(alignment: .top, spacing: 50) {
                        door("Bartender", "Next race, start, coupons", code: store.staffCode, url: bartender)
                        door("Admin", admin == bartender ? "Every setting" : "Every setting, on this Wi-Fi", code: store.accessCode, url: admin)
                    }
                    .padding(.top, 10)
                } else if let only = server.publicURL {
                    Text("Guests go to \(only). The staff page needs this Apple TV's own network, and it isn't on one.")
                        .font(.title3)
                        .multilineTextAlignment(.center)
                } else {
                    Text("This Apple TV isn't on a network.")
                        .font(.title3)
                }
            }
            .frame(width: 800)
            .padding(.top, 30)
        }
        .navigationTitle("Phone control")
        .onAppear { server.sync() }
        .onChange(of: store.relayAddress) { _, _ in server.sync() }
    }

    /// One way in: who it is for, what it opens, a code to scan and the same code to type.
    private func door(_ who: String, _ what: String, code: String, url: String) -> some View {
        VStack(spacing: 12) {
            Text(who)
                .font(.system(size: 36, weight: .bold, design: .rounded))
            Text(what)
                .foregroundStyle(.secondary)
            if let image = QRCode.image(for: "\(url)/office#\(code)") {
                Image(uiImage: image)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: 250, height: 250)
                    .padding(14)
                    .background(.white, in: RoundedRectangle(cornerRadius: 18))
            }
            Text(code)
                .font(.system(size: 46, weight: .black, design: .monospaced))
                .tracking(6)
        }
        .frame(width: 360)
    }
}

/// How the race sounds, and the voice service's key.
/// Announcer voices from ElevenLabs' public voice library: hear one, then add it to the account
/// and have it call the races.
private struct VoiceLibraryView: View {
    @Bindable var store: SettingsStore
    @State private var query = "sports announcer"
    @State private var found: [LibraryVoice] = []
    /// The voice whose sample was played last: pressing it again takes it.
    @State private var heard: String?
    @State private var busy = false
    @State private var status = ""

    var body: some View {
        List {
            Section {
                TextField("Search the voice library", text: $query)
                    .onSubmit { Task { await search() } }
            } footer: {
                Text("Press a voice once to hear it. Press it again to add it to the ElevenLabs account and have it call the races. Other searches worth trying: horse racing, commentator, hype.")
            }
            Section {
                ForEach(found) { voice in
                    Button {
                        Task { await press(voice) }
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(voice.name)
                                Spacer()
                                Text(note(for: voice)).foregroundStyle(.secondary)
                            }
                            if !voice.about.isEmpty {
                                Text(voice.about).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                            }
                        }
                    }
                    .disabled(busy)
                }
            } header: {
                if !status.isEmpty { Text(status) }
            }
        }
        .navigationTitle("Find an announcer voice")
        .task {
            #if DEBUG
            // `-settingsVoicesDemo` shows the page with made-up voices, to look at it without an account.
            if ProcessInfo.processInfo.arguments.contains("-settingsVoicesDemo") {
                found = ElevenLabs.libraryVoices(from: Data(#"{"voices":[{"public_owner_id":"a","voice_id":"v1","name":"Duke - Sports Announcer","accent":"american","gender":"male","age":"middle_aged","descriptive":"hyped","use_case":"entertainment_tv","description":"High energy play by play commentator for sports, racing and big event promos."},{"public_owner_id":"b","voice_id":"v2","name":"Trackside Tom","accent":"british","gender":"male","age":"old","descriptive":"excited","use_case":"characters_animation","description":"Fast horse racing commentary.","is_added_by_user":true},{"public_owner_id":"c","voice_id":"v3","name":"Serena","descriptive":"calm","description":"A soothing narrator."}]}"#.utf8))
                heard = "v1"
                status = "Press Duke - Sports Announcer again to use it."
                return
            }
            #endif
            if found.isEmpty { await search() }
        }
        .onDisappear { RaceAudio.shared.stop() }
    }

    private func note(for voice: LibraryVoice) -> String {
        if voice.added { return "On the account" }
        return heard == voice.id ? "Press again to use" : ""
    }

    private func search() async {
        guard let key = VoiceKey.read() else { status = VoiceError.noKey.message; return }
        busy = true
        status = "Looking…"
        do {
            found = try await ElevenLabs(key: key).library(search: query)
            #if DEBUG
            for voice in found.prefix(8) { print("library voice:", voice.name, "|", voice.id, "|", voice.owner) }
            #endif
            status = found.isEmpty ? "Nothing found for that. Try another search." : ""
        } catch {
            status = (error as? VoiceError)?.message ?? "Couldn't search the voice library."
        }
        heard = nil
        busy = false
    }

    private func press(_ voice: LibraryVoice) async {
        if heard != voice.id {
            heard = voice.id
            status = "Playing \(voice.name)…"
            let problem = await RaceAudio.shared.preview(voice, volume: store.settings.call.volume)
            if voice.added {
                status = problem ?? "\(voice.name) is already on the account: choose it under Voice on the page before."
            } else {
                status = (problem.map { $0 + " " } ?? "") + "Press \(voice.name) again to use it."
            }
            return
        }
        guard !voice.added else { return }
        guard let key = VoiceKey.read() else { status = VoiceError.noKey.message; return }
        busy = true
        status = "Adding \(voice.name)…"
        do {
            let id = try await ElevenLabs(key: key).add(voice)
            store.settings.call.voiceID = id
            store.settings.call.voiceName = String(voice.name.prefix(RaceCallSettings.maxVoiceNameLength))
            // Say something with it straight away: a free account can add a library voice but not use it.
            let problem = await RaceAudio.shared.test(store.settings.call, line: "And they're off!")
            status = problem.map { "\(voice.name) is on the account, but it can't call yet. \($0)" } ?? "\(voice.name) now calls the races."
        } catch {
            status = (error as? VoiceError)?.message ?? "Couldn't add that voice."
        }
        busy = false
    }
}

private struct CallerView: View {
    @Bindable var store: SettingsStore
    @State private var typedKey = ""
    @State private var keyHint = VoiceKey.read().map(VoiceKey.hint)
    @State private var voices: [ServiceVoice] = []
    @State private var status = ""
    @State private var working = false
    #if DEBUG
    @State private var playing = ""
    #endif
    @State private var showLibrary = ProcessInfo.processInfo.arguments.contains("-settingsVoices")

    private static let sample = "And they're off! Number four is away with the lead! Number seven is second on the outside!"

    var body: some View {
        List {
            Section {
                Picker("Who calls the race", selection: $store.settings.call.voice) {
                    ForEach(RaceCallSettings.Voice.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.navigationLink)
                if store.settings.call.voice != .off {
                    Picker("Energy", selection: $store.settings.call.energy) {
                        ForEach(RaceCallSettings.Energy.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.navigationLink)
                }
                Toggle("Fanfare, bell, hooves and crowd", isOn: $store.settings.call.sounds)
                Picker("Volume", selection: $store.settings.call.volume) {
                    ForEach(RaceCallSettings.volumes, id: \.self) { Text("\($0)%").tag($0) }
                }
                .pickerStyle(.navigationLink)
            } footer: {
                Text("The caller describes the race as it happens: the break, who takes the lead, the stretch, the winner. With heckling on, the cast's lines are read out in between. Every line is also shown on screen, so it works in a loud room. Energy sets how fast and how worked up the call is: Flat out is the quickest. Whichever it is, the call builds from the off to a shouted finish.")
            }

            if store.settings.call.voice == .service {
                Section {
                    if let hint = keyHint {
                        LabeledContent("API key", value: hint)
                        if voices.isEmpty {
                            LabeledContent("Voice", value: store.settings.call.voiceName.isEmpty ? "Chosen at the first race" : store.settings.call.voiceName)
                        } else {
                            Picker("Voice", selection: voice) {
                                ForEach(voices) { Text($0.name).tag($0.id) }
                            }
                            .pickerStyle(.navigationLink)
                        }
                        if let notice = RaceAudio.shared.notice {
                            Text(notice).font(.caption).foregroundStyle(.orange)
                        }
                        Button("Find an announcer voice") { showLibrary = true }
                        LabeledContent("Sent to be voiced so far", value: "\(VoiceClips.shared.charactersVoiced) characters")
                        Button("Remove the key", role: .destructive) {
                            VoiceKey.store("")
                            keyHint = nil
                            voices = []
                            status = ""
                        }
                    } else {
                        SecureField("ElevenLabs API key", text: $typedKey)
                            .onSubmit(saveKey)
                        Button("Save the key", action: saveKey)
                            .disabled(VoiceKey.clean(typedKey) == nil)
                    }
                } header: {
                    Text("ElevenLabs")
                } footer: {
                    Text("Make the key at elevenlabs.io (Developers, API keys) and type it here; an iPhone nearby can be the keyboard. It is kept on this Apple TV only. Goat names and the cast's lines are sent to ElevenLabs to be spoken. Each new line uses that account's credit once; after that it is kept and reused, until the voice or the energy changes. Without a key the race still has its captions and sounds. Most of ElevenLabs' standard voices are narrators and sound slow calling a race: Find an announcer voice lists sports announcers from its voice library.")
                }
            }

            Section {
                Button(working ? "Asking…" : "Hear a sample") {
                    Task { await hearSample() }
                }
                .disabled(working)
                if !status.isEmpty {
                    Text(status)
                }
            }

            #if DEBUG
            Section {
                Button(working ? "Playing…" : "Compare all seven") {
                    Task { await compareTakes(ElevenLabs.takes) }
                }
                .disabled(working)
                ForEach(ElevenLabs.takes) { take in
                    Button {
                        Task { await compareTakes([take]) }
                    } label: {
                        HStack {
                            Text("Take \(take.id)").bold()
                            Text(take.what)
                            Spacer()
                            if playing == take.id { Image(systemName: "speaker.wave.3.fill") }
                        }
                    }
                    .disabled(working)
                }
            } header: {
                Text("Listening test: the same call, said seven ways")
            } footer: {
                Text(playing.isEmpty ? "Debug builds only. Each take is recorded once in the chosen voice and then kept." : "Now playing take \(playing)")
            }
            #endif
        }
        .navigationTitle("Race caller and sound")
        .navigationDestination(isPresented: $showLibrary) { VoiceLibraryView(store: store) }
        .task {
            await loadVoices()
            #if DEBUG
            // `-callSample` says the sample line on arrival and prints how it went.
            // `-makeSounds` has the service make the race's sounds and leaves them in the temporary folder.
            if ProcessInfo.processInfo.arguments.contains("-makeSounds"), let key = VoiceKey.read() {
                let folder = FileManager.default.temporaryDirectory.appendingPathComponent("made-sounds", isDirectory: true)
                try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let only = UserDefaults.standard.string(forKey: "makeSounds") ?? ""
                // `-makeSoundAs <name> -makeSoundPrompt "<what>" -makeSoundSeconds <n>` tries out one more.
                var wanted = ElevenLabs.soundsWanted.filter { only.isEmpty || only.contains($0.name) }
                if let name = UserDefaults.standard.string(forKey: "makeSoundAs"), let prompt = UserDefaults.standard.string(forKey: "makeSoundPrompt") {
                    let seconds = UserDefaults.standard.double(forKey: "makeSoundSeconds")
                    wanted = [(name, prompt, seconds > 0 ? seconds : 3, false)]
                }
                for sound in wanted {
                    do {
                        let audio = try await ElevenLabs(key: key).soundEffect(sound.prompt, seconds: sound.seconds, loop: sound.loop)
                        try audio.write(to: folder.appendingPathComponent(sound.name + ".mp3"))
                        print("made sound: \(sound.name) \(audio.count) bytes")
                    } catch {
                        print("made sound: \(sound.name) FAILED \((error as? VoiceError)?.message ?? "\(error)")")
                    }
                }
                print("made sounds: done")
            }
            if ProcessInfo.processInfo.arguments.contains("-callTakes") {
                await compareTakes(ElevenLabs.takes)
            }
            if ProcessInfo.processInfo.arguments.contains("-callSample") {
                await hearSample()
                print("call sample:", status.isEmpty ? "spoken as \(store.settings.call.energy.rawValue) by \(store.settings.call.voiceName)" : status)
            }
            #endif
        }
    }

    private var voice: Binding<String> {
        Binding {
            store.settings.call.voiceID
        } set: { id in
            store.settings.call.voiceID = id
            store.settings.call.voiceName = voices.first { $0.id == id }?.name ?? ""
        }
    }

    private func saveKey() {
        guard let kept = VoiceKey.store(typedKey) else {
            status = "That doesn't look like a key. Check it and try again."
            return
        }
        typedKey = ""
        keyHint = VoiceKey.hint(kept)
        status = ""
        Task { await loadVoices() }
    }

    /// The account's voices, for the picker. The first time, picks the one most like a race caller.
    private func loadVoices() async {
        guard store.settings.call.voice == .service, let key = VoiceKey.read() else { return }
        do {
            // The ones that sound like announcers come first in the list.
            let found = ElevenLabs.callersFirst(try await ElevenLabs(key: key).voices()) { $0.name + " " + $0.about }
            voices = found
            #if DEBUG
            for voice in found { print("account voice: \(voice.name) | \(voice.id)\(voice.premade ? " | premade" : "")") }
            #endif
            if !found.contains(where: { $0.id == store.settings.call.voiceID }),
               let starter = await ElevenLabs(key: key).startingVoice() {
                store.settings.call.voiceID = starter.id
                store.settings.call.voiceName = starter.name
                if !found.contains(where: { $0.id == starter.id }) { voices = [starter] + found }
            }
            if found.isEmpty { status = VoiceError.noVoice.message }
        } catch {
            status = (error as? VoiceError)?.message ?? "Couldn't load the voices."
        }
    }

    #if DEBUG
    private func compareTakes(_ takes: [ElevenLabs.Take]) async {
        working = true
        status = ""
        for take in takes {
            playing = take.id
            print("take \(take.id): \(take.what): \(take.text)")
            do {
                let seconds = try await RaceAudio.shared.hear(take, settings: store.settings.call)
                try? await Task.sleep(nanoseconds: UInt64((seconds + 1.5) * 1_000_000_000))
            } catch {
                status = "Take \(take.id): " + ((error as? VoiceError)?.message ?? "Something went wrong.")
                print("take \(take.id) failed: \(status)")
            }
        }
        playing = ""
        working = false
    }
    #endif

    private func hearSample() async {
        working = true
        status = ""
        let problem = await RaceAudio.shared.test(store.settings.call, line: Self.sample)
        status = problem ?? (store.settings.call.voice == .service && keyHint == nil ? VoiceError.noKey.message : "")
        working = false
    }
}
