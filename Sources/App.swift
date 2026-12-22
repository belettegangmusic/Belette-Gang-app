import SwiftUI
import PhotosUI
import Charts

struct Sortie: Identifiable, Codable {
    var id = UUID()
    var titre = "", type = "Album", statut = "Sorti", notes = ""
    var date = Date()
    var titres = 1
    var pochette: Data?
}
struct Revenu: Identifiable, Codable {
    var id = UUID()
    var source = ""
    var montant = 0.0
    var date = Date()
}
struct Tache: Identifiable, Codable {
    var id = UUID()
    var texte = ""
    var faite = false
}
struct Base: Codable {
    var sorties: [Sortie] = []
    var revenus: [Revenu] = []
    var taches: [Tache] = []
}

func jour(_ j: Int, _ m: Int) -> Date {
    Calendar.current.date(from: DateComponents(year: 2026, month: m, day: j)) ?? .now
}

@Observable final class Store {
    let url = URL.documentsDirectory.appending(path: "belettegang.json")
    var base = Base() {
        didSet { try? JSONEncoder().encode(base).write(to: url, options: .atomic) }
    }
    init() {
        if let d = try? Data(contentsOf: url), let b = try? JSONDecoder().decode(Base.self, from: d) {
            base = b
        } else {
            let depart = [("KYMI VACATION", 19, 14, 8), ("NIGHT DRIVE", 11, 28, 8),
                          ("LITTLE QUEEN OF DARKNESS", 10, 17, 9), ("BELETTE TRAIN", 8, 9, 10),
                          ("WEASEL SYMPHONY", 11, 10, 10), ("WEASELVERSE", 10, 30, 10)]
            base.sorties = depart.map { Sortie(titre: $0.0, date: jour($0.2, $0.3), titres: $0.1) }
        }
    }
}

@main struct BeletteApp: App {
    @State private var store = Store()
    var body: some Scene {
        WindowGroup {
            TabView {
                Tab("Sorties", systemImage: "square.stack.fill") { SortiesView() }
                Tab("Revenus", systemImage: "eurosign.circle.fill") { RevenusView() }
                Tab("À faire", systemImage: "checklist") { TachesView() }
                Tab("Le groupe", systemImage: "music.mic") { GroupeView() }
            }
            .tint(.purple)
            .preferredColorScheme(.dark)
            .environment(store)
        }
    }
}

struct SortiesView: View {
    @Environment(Store.self) private var store
    @State private var edit: Sortie?
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 16)], spacing: 20) {
                    ForEach(store.base.sorties.sorted { $0.date > $1.date }) { s in
                        Button { edit = s } label: {
                            VStack(alignment: .leading) {
                                Color.purple.opacity(0.3).aspectRatio(1, contentMode: .fit)
                                    .overlay {
                                        if let d = s.pochette, let i = UIImage(data: d) {
                                            Image(uiImage: i).resizable().scaledToFill()
                                        } else {
                                            Image(systemName: "music.note").font(.largeTitle)
                                        }
                                    }
                                    .clipShape(.rect(cornerRadius: 24))
                                Text(s.titre).font(.headline).lineLimit(1)
                                Text("\(s.type), \(s.titres) titres, \(s.statut)")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                        .scrollTransition { v, p in v.scaleEffect(p.isIdentity ? 1 : 0.9) }
                    }
                }.padding()
            }
            .navigationTitle("Sorties")
            .toolbar { Button("Ajouter", systemImage: "plus") { edit = Sortie(statut: "Prévu") } }
            .sheet(item: $edit) { SortieForm(s: $0) }
        }
    }
}

struct SortieForm: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var s: Sortie
    @State private var photo: PhotosPickerItem?
    var body: some View {
        NavigationStack {
            Form {
                PhotosPicker("Choisir la pochette", selection: $photo, matching: .images)
                TextField("Titre", text: $s.titre)
                Picker("Type", selection: $s.type) { ForEach(["Album", "EP", "Single"], id: \.self) { Text($0) } }
                Picker("Statut", selection: $s.statut) { ForEach(["Idée", "En cours", "Prévu", "Sorti"], id: \.self) { Text($0) } }
                DatePicker("Date", selection: $s.date, displayedComponents: .date)
                Stepper("Titres : \(s.titres)", value: $s.titres, in: 1...99)
                TextField("Notes", text: $s.notes, axis: .vertical)
                Button("Supprimer", role: .destructive) {
                    store.base.sorties.removeAll { $0.id == s.id }
                    dismiss()
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") {
                        if let i = store.base.sorties.firstIndex(where: { $0.id == s.id }) { store.base.sorties[i] = s }
                        else { store.base.sorties.append(s) }
                        dismiss()
                    }
                }
            }
            .task(id: photo) {
                guard let d = try? await photo?.loadTransferable(type: Data.self), let i = UIImage(data: d) else { return }
                s.pochette = i.preparingThumbnail(of: CGSize(width: 800, height: 800 * i.size.height / i.size.width))?
                    .jpegData(compressionQuality: 0.8)
            }
        }
    }
}

struct RevenusView: View {
    @Environment(Store.self) private var store
    @State private var source = ""
    @State private var montant = ""
    @State private var date = Date()
    var body: some View {
        NavigationStack {
            List {
                Section("Total") {
                    Text(store.base.revenus.reduce(0) { $0 + $1.montant }, format: .currency(code: "EUR"))
                        .font(.largeTitle.bold())
                    Chart(store.base.revenus) { r in
                        BarMark(x: .value("Mois", r.date, unit: .month), y: .value("Euros", r.montant))
                    }.frame(height: 180)
                }
                Section("Ajouter") {
                    TextField("Source (Spotify, YouTube…)", text: $source)
                    TextField("Montant en euros", text: $montant).keyboardType(.decimalPad)
                    DatePicker("Date", selection: $date, displayedComponents: .date)
                    Button("Enregistrer") {
                        guard let m = Double(montant.replacingOccurrences(of: ",", with: ".")) else { return }
                        store.base.revenus.insert(Revenu(source: source, montant: m, date: date), at: 0)
                        source = ""; montant = ""
                    }
                }
                Section("Historique") {
                    ForEach(store.base.revenus) { r in
                        LabeledContent("\(r.source), \(r.date.formatted(date: .abbreviated, time: .omitted))") {
                            Text(r.montant, format: .currency(code: "EUR"))
                        }
                    }.onDelete { store.base.revenus.remove(atOffsets: $0) }
                }
            }.navigationTitle("Revenus")
        }
    }
}

struct TachesView: View {
    @Environment(Store.self) private var store
    @State private var texte = ""
    var body: some View {
        @Bindable var store = store
        NavigationStack {
            List {
                TextField("Nouvelle tâche (puis Entrée)", text: $texte).onSubmit {
                    if !texte.isEmpty { store.base.taches.append(Tache(texte: texte)); texte = "" }
                }
                ForEach($store.base.taches) { $t in
                    Toggle(t.texte, isOn: $t.faite)
                }.onDelete { store.base.taches.remove(atOffsets: $0) }
            }.navigationTitle("À faire")
        }
    }
}

struct GroupeView: View {
    @Environment(Store.self) private var store
    @AppStorage("ecoutes") private var ecoutes = "95 000"
    @AppStorage("auditeurs") private var auditeurs = "7 090"
    @State private var importer = false
    var body: some View {
        NavigationStack {
            Form {
                Section("Chiffres") {
                    LabeledContent("Écoutes") { TextField("", text: $ecoutes).multilineTextAlignment(.trailing) }
                    LabeledContent("Auditeurs") { TextField("", text: $auditeurs).multilineTextAlignment(.trailing) }
                }
                Section("Liens") {
                    Link("Site officiel", destination: URL(string: "https://official.belettegang-music.workers.dev/")!)
                    Link("belettegang.music@gmail.com", destination: URL(string: "mailto:belettegang.music@gmail.com")!)
                }
                Section("Sauvegarde") {
                    ShareLink("Exporter les données", item: store.url)
                    Button("Importer une sauvegarde") { importer = true }
                }
            }
            .navigationTitle("BELETTE GANG")
            .fileImporter(isPresented: $importer, allowedContentTypes: [.json]) { result in
                guard let u = try? result.get(), u.startAccessingSecurityScopedResource() else { return }
                defer { u.stopAccessingSecurityScopedResource() }
                if let d = try? Data(contentsOf: u), let b = try? JSONDecoder().decode(Base.self, from: d) { store.base = b }
            }
        }
    }
}
