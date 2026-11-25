import SwiftUI
import UniformTypeIdentifiers

struct ProgramView: View {
    @Environment(Store.self) private var store
    @Environment(GistSync.self) private var sync
    @State private var editing: EditTarget?
    @State private var token = ""
    @State private var importing = false
    @State private var confirmReset = false
    @State private var confirmImport: SyncPayload?
    @State private var message: String?

    struct EditTarget: Identifiable {
        let dayId: String
        let exercise: Exercise?
        var id: String { dayId + (exercise?.id ?? "new") }
    }

    var body: some View {
        NavigationStack {
            List {
                daysSection
                restSection
                syncSection
                dataSection
            }
            .scrollContentBackground(.hidden)
            .tracksBarCollapse()
            .background(ThemedBackground())
            .navigationTitle("Программа")
            .toolbar { EditButton() }
            .sheet(item: $editing) { ExerciseEditor(dayId: $0.dayId, original: $0.exercise) }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                guard case .success(let url) = result else { return }
                let ok = url.startAccessingSecurityScopedResource()
                defer { if ok { url.stopAccessingSecurityScopedResource() } }
                if let raw = try? Data(contentsOf: url), let p = try? JSON.decoder.decode(SyncPayload.self, from: raw), !p.program.days.isEmpty {
                    confirmImport = p
                } else { message = "Не удалось прочитать файл" }
            }
            .confirmationDialog("Вернуть исходную программу? История тренировок сохранится.", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Сбросить", role: .destructive) { store.resetProgram() }
            }
            .confirmationDialog("В копии \(confirmImport?.sessions.count ?? 0) тренировок. Заменить текущие данные?",
                                isPresented: Binding(get: { confirmImport != nil }, set: { if !$0 { confirmImport = nil } }), titleVisibility: .visible) {
                Button("Заменить", role: .destructive) { if let p = confirmImport { store.importBackup(p); message = "Данные восстановлены" } }
            }
            .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) { Button("OK") {} }
        }
    }

    @ViewBuilder private var daysSection: some View {
                ForEach(store.data.program.days) { day in
                    Section(day.name) {
                        ForEach(day.exercises) { ex in
                            Button { editing = EditTarget(dayId: day.id, exercise: ex) } label: {
                                HStack(spacing: 12) {
                                    ExerciseThumb(media: ExerciseLibrary.media(for: ex.id, equipment: ex.equipment), size: 40, radius: 9)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(ex.name).fontWeight(.semibold).foregroundStyle(Theme.text)
                                        Text(desc(ex)).font(.footnote).foregroundStyle(Theme.muted)
                                    }
                                }
                            }
                        }
                        .onMove { store.moveExercise(day.id, from: $0, to: $1) }
                        .onDelete { idx in for i in idx { store.deleteExercise(day.id, day.exercises[i].id) } }
                        Button("+ Добавить упражнение") { editing = EditTarget(dayId: day.id, exercise: nil) }.foregroundStyle(Theme.accent)
                    }
                    .listRowBackground(Theme.panel.opacity(0.9))
                }

    }

    @ViewBuilder private var restSection: some View {
                Section {
                    Picker("Отдых по умолчанию", selection: Binding(get: { store.restDefault }, set: { store.setRestDefault($0) })) {
                        Text("Выключен").tag(0)
                        Text("1 мин").tag(60)
                        Text("1,5 мин").tag(90)
                        Text("2 мин").tag(120)
                        Text("3 мин").tag(180)
                    }
                    Toggle("Звуковой сигнал", isOn: Binding(get: { store.soundOn }, set: { store.setSound($0) }))
                } header: { Text("Отдых между подходами") } footer: {
                    Text("Свой отдых для упражнения задаётся в его настройках. По окончании отдыха придёт уведомление — оно же появится на часах.")
                }
                .listRowBackground(Theme.panel.opacity(0.9))

    }

    @ViewBuilder private var syncSection: some View {
                Section {
                    if sync.connected {
                        HStack {
                            Text(sync.error ?? "Включена").foregroundStyle(sync.error == nil ? Theme.text : Theme.danger)
                            Spacer()
                            if let at = sync.syncedAt { Text(Format.date(at, "dMMMMHHmm")).foregroundStyle(Theme.muted).font(.footnote) }
                        }
                        Button(sync.busy ? "Синхронизирую…" : "Синхронизировать сейчас") { Task { await sync.sync(manual: true) } }.disabled(sync.busy)
                        Button("Отключить на этом устройстве", role: .destructive) { sync.disconnect() }
                    } else {
                        SecureField("Токен GitHub", text: $token).textInputAutocapitalization(.never).autocorrectionDisabled()
                        Button("Подключить") { Task { await sync.connect(token: token.trimmingCharacters(in: .whitespaces)); token = "" } }
                            .disabled(token.trimmingCharacters(in: .whitespaces).isEmpty || sync.busy)
                        SwiftUI.Link("Создать токен (доступ «gist»)", destination: URL(string: "https://github.com/settings/tokens/new?scopes=gist&description=gym-sync")!)
                    }
                } header: { Text("Синхронизация устройств") } footer: {
                    Text(sync.connected
                         ? "История, программа и настройки отдыха общие с сайтом и другими устройствами с этим токеном."
                         : "Вставьте тот же токен GitHub, что и на сайте, — история и программа станут общими. Токен хранится в связке ключей этого iPhone.")
                }
                .listRowBackground(Theme.panel.opacity(0.9))

    }

    @ViewBuilder private var dataSection: some View {
                Section {
                    ShareLink(item: BackupFile(store: store), preview: SharePreview("Резервная копия тренировок")) { Text("Сохранить резервную копию") }
                    Button("Восстановить из копии") { importing = true }
                    Button("Сбросить программу к исходной", role: .destructive) { confirmReset = true }
                } header: { Text("Данные") } footer: {
                    if let b = store.data.lastBackup { Text("Последняя копия: \(Format.date(Date(timeIntervalSince1970: Double(b) / 1000), "dMMMMy"))") }
                }
                .listRowBackground(Theme.panel.opacity(0.9))
    }

    private func desc(_ ex: Exercise) -> String {
        var s = "\(ex.sets)×\(ex.reps) · "
        s += ex.options.map { $0.map { Format.eqLabel(ex.kind, $0).lowercased() }.joined(separator: " / ") } ?? Format.kindLabel(ex.kind).lowercased()
        if let r = ex.rest { s += " · отдых \(Format.dur(Double(r)))" }
        if ex.superset != nil { s += " · суперсет" }
        return s
    }
}

/// Файл резервной копии для «Поделиться».
struct BackupFile: Transferable {
    let store: Store
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .json) { file in
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("workouts-\(Format.date(Date(), "yyyyMMdd")).json")
            let data = await MainActor.run { () -> Data in
                file.store.data.lastBackup = nowMs()
                file.store.save()
                var p = file.store.data.payload
                p.savedAt = ISO.string()
                return (try? JSON.pretty.encode(p)) ?? Data()
            }
            try data.write(to: url)
            return SentTransferredFile(url)
        }
    }
}

extension Store {
    /// Импорт из файла: заменяет данные и считается самым свежим изменением.
    func importBackup(_ p: SyncPayload) {
        var d = AppData(program: p.program)
        d.sessions = p.sessions
        d.deleted = p.deleted
        d.settings = p.settings
        d.programUpdatedAt = nowMs()
        d.settingsUpdatedAt = nowMs()
        d.lastBackup = data.lastBackup
        d.programVersion = Logic.programVersion
        d.migrate()
        data = d
        save()
        onChange?(.program)
        onChange?(.sessions)
    }
}

struct ExerciseEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let dayId: String
    let original: Exercise?
    @State private var ex = Exercise(id: "", name: "", reps: "8-10", kind: .free)
    @State private var weight = ""
    @State private var confirmDelete = false

    /// Метки суперсетов дня и одна новая.
    private var supersets: [String] {
        let used = store.day(dayId).exercises.compactMap(\.superset)
        var out: [String] = []
        for g in used where !out.contains(g) { out.append(g) }
        out.append((1...).lazy.map { "\(dayId)-s\($0)" }.first { !out.contains($0) }!)
        if let s = ex.superset, !out.contains(s) { out.append(s) }
        return out
    }
    private func supersetTitle(_ g: String) -> String {
        let names = store.day(dayId).exercises.filter { $0.superset == g && $0.id != ex.id }.map(\.name)
        return names.isEmpty ? "Новый" : "С: " + names.joined(separator: ", ")
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Название", text: $ex.name)
                Stepper("Подходы: \(ex.sets)", value: $ex.sets, in: 1...10)
                TextField("Повторы, например 8-10", text: $ex.reps)
                Picker("Снаряд", selection: $ex.kind) {
                    ForEach(Kind.allCases, id: \.self) { Text(Format.kindLabel($0)).tag($0) }
                }
                .onChange(of: ex.kind) { _, k in
                    if let o = Logic.options[k] { if !(ex.equipment.map(o.contains) ?? false) { ex.equipment = o[0] } } else { ex.equipment = nil }
                }
                if let opts = ex.options {
                    Picker("По умолчанию", selection: Binding(get: { ex.equipment ?? opts[0] }, set: { ex.equipment = $0 })) {
                        ForEach(opts, id: \.self) { Text(Format.eqLabel(ex.kind, $0)).tag($0) }
                    }
                }
                if ex.kind != .body {
                    TextField("Стартовый вес, кг", text: $weight).keyboardType(.decimalPad)
                }
                Picker("Отдых после подхода", selection: Binding(get: { ex.rest ?? 0 }, set: { ex.rest = $0 == 0 ? nil : $0 })) {
                    Text("Как в настройках").tag(0)
                    ForEach([45, 60, 75, 90, 120, 150, 180, 240], id: \.self) { Text(Format.dur(Double($0))).tag($0) }
                }
                Picker("Суперсет", selection: $ex.superset) {
                    Text("Нет").tag(String?.none)
                    ForEach(supersets, id: \.self) { g in Text(supersetTitle(g)).tag(String?.some(g)) }
                }
                TextField("Заметка", text: $ex.note, axis: .vertical)
                if original != nil {
                    Button("Удалить упражнение", role: .destructive) { confirmDelete = true }
                }
            }
            .navigationTitle(original == nil ? "Новое упражнение" : "Упражнение")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        var e = ex
                        e.name = e.name.trimmingCharacters(in: .whitespaces)
                        e.weight = e.kind == .body ? .empty : Num(Double(weight.replacingOccurrences(of: ",", with: ".")))
                        if e.id.isEmpty { e.id = Logic.uid() }
                        store.saveExercise(dayId, e)
                        dismiss()
                    }
                    .disabled(ex.name.trimmingCharacters(in: .whitespaces).isEmpty || ex.reps.isEmpty)
                }
            }
            .confirmationDialog("Удалить упражнение из программы? История останется.", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Удалить", role: .destructive) { store.deleteExercise(dayId, ex.id); dismiss() }
            }
            .onAppear {
                if let original { ex = original; weight = original.weight.value.map(Format.num) ?? "" }
            }
        }
    }
}
