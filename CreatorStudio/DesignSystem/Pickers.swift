import SwiftUI

/// Curated SF Symbols with German search keywords.
enum SymbolCatalog {
    static let entries: [(name: String, keywords: String)] = [
        ("person.crop.circle", "person account profil"), ("person.2", "team personen gruppe"), ("person.3", "community gruppe"),
        ("star", "stern favorit"), ("heart", "herz like liebe"), ("bolt", "blitz schnell energie"), ("flame", "feuer trend hot"),
        ("sparkles", "ki ai magie funkeln"), ("wand.and.stars", "ki magie zauber"), ("brain", "ki denken gehirn"),
        ("cpu", "ki technik chip"), ("film", "video film clip"), ("video", "video kamera clip"), ("video.badge.plus", "video neu"),
        ("play.rectangle", "youtube play video"), ("play.circle", "play abspielen"), ("camera", "kamera foto instagram"),
        ("camera.aperture", "kamera blende"), ("photo", "bild foto"), ("photo.stack", "slideshow karussell bilder"),
        ("photo.on.rectangle", "thumbnail bild"), ("rectangle.stack", "stapel karussell"), ("square.stack.3d.up", "serie stapel"),
        ("music.note", "musik tiktok sound"), ("music.mic", "mikrofon gesang"), ("mic", "mikrofon sprecher voiceover"),
        ("waveform", "audio ton welle"), ("speaker.wave.2", "lautsprecher ton"), ("headphones", "kopfhörer podcast"),
        ("newspaper", "news nachrichten zeitung"), ("doc.text", "text dokument"), ("text.quote", "zitat prompt"),
        ("text.bubble", "kommentar sprechblase"), ("quote.bubble", "zitat sprechblase"), ("bubble.left.and.bubble.right", "dialog chat"),
        ("megaphone", "werbung ankündigung marketing"), ("tag", "tag kategorie label"), ("number", "hashtag nummer"),
        ("building.2", "stadt gebäude frankfurt"), ("building.columns", "geschichte museum bank"), ("map", "karte stadt ort"),
        ("mappin.and.ellipse", "ort standort pin"), ("globe", "welt international web"), ("globe.europe.africa", "europa welt"),
        ("tram", "bahn verkehr tram"), ("car", "auto verkehr"), ("airplane", "flug reise"), ("fork.knife", "essen restaurant food"),
        ("cup.and.saucer", "kaffee café"), ("cart", "shopping einkauf"), ("bag", "shopping tasche"), ("gift", "geschenk"),
        ("sportscourt", "sport fußball"), ("figure.run", "sport laufen fitness"), ("dumbbell", "fitness training"),
        ("gamecontroller", "gaming spiele"), ("tv", "tv fernsehen"), ("theatermasks", "kultur theater"), ("paintpalette", "kunst design"),
        ("paintbrush", "design gestaltung"), ("pencil", "bearbeiten schreiben"), ("scissors", "schnitt schneiden"),
        ("crop", "zuschneiden crop"), ("slider.horizontal.3", "einstellungen regler"), ("wrench.and.screwdriver", "tools werkzeug"),
        ("hammer", "werkzeug bauen"), ("lightbulb", "idee lampe"), ("magnifyingglass", "suche recherche"), ("book", "buch wissen"),
        ("graduationcap", "bildung lernen erklärt"), ("questionmark.circle", "frage faq"), ("exclamationmark.triangle", "warnung achtung"),
        ("checkmark.seal", "qualität geprüft"), ("checkmark.circle", "erledigt fertig"), ("xmark.octagon", "gestoppt eingeschränkt"),
        ("clock", "zeit uhr"), ("calendar", "kalender datum"), ("calendar.badge.clock", "planung termin"), ("alarm", "wecker erinnerung"),
        ("bell", "glocke benachrichtigung"), ("paperplane", "senden veröffentlicht"), ("square.and.arrow.up", "teilen upload"),
        ("arrow.down.circle", "download"), ("tray.full", "eingang archiv"), ("archivebox", "archiv"), ("folder", "ordner"),
        ("chart.bar", "statistik balken"), ("chart.line.uptrend.xyaxis", "wachstum trend analytics"), ("chart.pie", "anteil diagramm"),
        ("eurosign.circle", "geld euro werbung"), ("dollarsign.circle", "geld umsatz"), ("crown", "premium krone"),
        ("trophy", "erfolg pokal"), ("rosette", "auszeichnung"), ("flag", "flagge ziel"), ("target", "ziel"), ("leaf", "natur umwelt"),
        ("sun.max", "sonne tag sommer"), ("moon", "nacht mond"), ("cloud.rain", "wetter regen"), ("snowflake", "winter schnee"),
        ("pawprint", "tiere haustier"), ("hare", "schnell tiere"), ("house", "zuhause haus"), ("bed.double", "lifestyle schlafen"),
        ("cross.case", "gesundheit"), ("stethoscope", "medizin gesundheit"), ("briefcase", "business arbeit"), ("person.badge.key", "zugang login"),
        ("lock", "privat schloss"), ("eye", "views ansehen"), ("hand.thumbsup", "like daumen"), ("face.smiling", "humor lustig"),
        ("theatermask.and.paintbrush", "kreativ"), ("circle.hexagongrid", "muster"), ("square.grid.2x2", "raster übersicht"),
        ("rectangle.split.3x1", "kanban spalten"), ("list.bullet", "liste"), ("checklist", "checkliste"), ("link", "link url"),
        ("at", "erwähnung at"), ("envelope", "mail"), ("phone", "telefon"), ("iphone", "handy smartphone"), ("laptopcomputer", "laptop mac")
    ]

    static func search(_ query: String) -> [String] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return entries.map(\.name) }
        return entries.filter { $0.name.contains(q) || $0.keywords.contains(q) }.map(\.name)
    }
}

struct SymbolPickerView: View {
    @Binding var selection: String
    var tintHex: String = "#00674F"
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private let columns = [GridItem(.adaptive(minimum: 54), spacing: 10)]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(SymbolCatalog.search(query), id: \.self) { name in
                        Button {
                            selection = name
                            Haptics.selection()
                            dismiss()
                        } label: {
                            Image(systemName: name)
                                .font(.title3)
                                .frame(width: 54, height: 54)
                                .foregroundStyle(selection == name ? Color.white : Theme.ink)
                                .background(selection == name ? Color(hexString: tintHex) : Theme.fieldBackground,
                                            in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.fieldBorder))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(name)
                    }
                }
                .padding()
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Symbol suchen (z. B. video, ki, stadt)")
            .navigationTitle("Symbol wählen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fertig") { dismiss() } } }
            .bokettaScreen()
        }
        .presentationDetents([.medium, .large])
    }
}

/// Palette swatches + system colour picker; stores "#RRGGBB".
struct ColorHexPicker: View {
    @Binding var hex: String
    var title: String = "Farbe"

    private var colorBinding: Binding<Color> {
        Binding(get: { Color(hexString: hex) }, set: { hex = $0.hexString })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(Theme.label)
                Spacer()
                ColorPicker("Eigene Farbe", selection: colorBinding, supportsOpacity: false)
                    .labelsHidden()
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Theme.palette, id: \.self) { swatch in
                        Button {
                            hex = swatch
                            Haptics.selection()
                        } label: {
                            Circle().fill(Color(hexString: swatch))
                                .frame(width: 30, height: 30)
                                .overlay(Circle().strokeBorder(Color.white, lineWidth: hex.uppercased() == swatch ? 3 : 0))
                                .overlay(Circle().strokeBorder(Theme.ink.opacity(hex.uppercased() == swatch ? 0.5 : 0.08), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Farbe \(swatch)")
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }
}

/// Row combining symbol + colour selection for a configurable entity.
struct AppearanceEditor: View {
    @Binding var symbolName: String
    @Binding var colorHex: String
    @State private var showsSymbols = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                SymbolTile(symbol: symbolName, colorHex: colorHex, size: 52)
                Button {
                    showsSymbols = true
                } label: {
                    Label("Symbol ändern", systemImage: "square.grid.3x3")
                }
                .buttonStyle(.boketta(.secondary, compact: true))
                Spacer()
            }
            ColorHexPicker(hex: $colorHex)
        }
        .sheet(isPresented: $showsSymbols) {
            SymbolPickerView(selection: $symbolName, tintHex: colorHex)
        }
    }
}
