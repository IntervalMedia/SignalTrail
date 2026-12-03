import SwiftUI
import UIKit

final class SessionsHostingController: UIHostingController<AnyView> {
    private let environment: AppEnvironment
    private let model = SessionsScreenModel()

    init(environment: AppEnvironment) {
        self.environment = environment
        super.init(rootView: AnyView(EmptyView()))
        rootView = AnyView(SessionsScreen(
            model: model,
            open: { [weak self] in self?.open($0) },
            delete: { [weak self] in self?.delete($0) },
            save: { [weak self] in self?.save($0) },
            deleteOlderThan: { [weak self] in self?.deleteOlderThan($0) },
            deleteAll: { [weak self] in self?.deleteAllSessions() },
            clearDiagnostics: { [weak self] in self?.clearDiagnostics() }
        ))
        title = "Sessions"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reload()
    }

    private func reload() {
        do {
            model.sessions = try environment.store.loadSessions()
            model.storageDiagnostics = environment.store.storageDiagnostics()
        } catch {
            presentError("Unable to load sessions: \(error.localizedDescription)")
        }
    }

    private func open(_ session: ScanSession) {
        navigationController?.pushViewController(
            SessionDetailViewController(session: session, environment: environment), animated: true
        )
    }

    private func delete(_ session: ScanSession) {
        do {
            try environment.store.deleteSession(session)
            reload()
        } catch {
            presentError("Unable to delete session: \(error.localizedDescription)")
        }
    }

    private func save(_ session: ScanSession) {
        do {
            try environment.store.updateSession(session)
            reload()
        } catch {
            presentError("Unable to save session details: \(error.localizedDescription)")
        }
    }

    private func deleteOlderThan(_ age: TimeInterval) {
        do {
            let cutoff = Date().addingTimeInterval(-age)
            let deletedCount = try environment.store.deleteSessions(olderThan: cutoff)
            reload()
            if deletedCount == 0 {
                presentError("No completed sessions are older than the selected period.")
            }
        } catch {
            presentError("Unable to apply retention cleanup: \(error.localizedDescription)")
        }
    }

    private func deleteAllSessions() {
        do {
            try environment.store.deleteSessions(model.sessions)
            reload()
        } catch {
            presentError("Unable to delete sessions: \(error.localizedDescription)")
        }
    }

    private func clearDiagnostics() {
        do {
            try environment.store.clearStorageDiagnostics()
            reload()
        } catch {
            presentError("Unable to clear storage diagnostics: \(error.localizedDescription)")
        }
    }
}

private final class SessionsScreenModel: ObservableObject {
    @Published var sessions: [ScanSession] = []
    @Published var storageDiagnostics: [LocalStore.StorageDiagnostic] = []
}

private struct SessionsScreen: View {
    @ObservedObject var model: SessionsScreenModel
    let open: (ScanSession) -> Void
    let delete: (ScanSession) -> Void
    let save: (ScanSession) -> Void
    let deleteOlderThan: (TimeInterval) -> Void
    let deleteAll: () -> Void
    let clearDiagnostics: () -> Void
    @State private var selectedSession: ScanSession?
    @State private var showsBulkDeleteConfirmation = false
    @State private var showsRetentionOptions = false
    @State private var showsStorageDiagnostics = false

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    Label("YOUR FIELD NOTES", systemImage: "point.topleft.down.to.point.bottomright.curvepath")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(TrailTheme.accent)
                    Text("Every signal.\nA place in time.")
                        .font(.largeTitle.weight(.bold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Revisit your recordings, explore the map, and follow the observations.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("\(model.sessions.count) saved recordings")
                        .font(.subheadline.weight(.semibold))
                        .padding(.top, 4)
                    if !model.storageDiagnostics.isEmpty {
                        Button {
                            showsStorageDiagnostics = true
                        } label: {
                            Label("\(model.storageDiagnostics.count) storage issue(s)", systemImage: "exclamationmark.triangle")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.orange)
                        }
                        .accessibilityHint("Shows files with recoverable storage problems")
                    }
                }
                .padding(.vertical, 12)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 8, trailing: 0))
            }

            if model.sessions.isEmpty {
                Section {
                    VStack(alignment: .leading, spacing: 16) {
                        Image(systemName: "map")
                            .font(.system(size: 36, weight: .light))
                            .foregroundStyle(TrailTheme.accent)
                        Text("Your next discovery starts here")
                            .font(.title2.weight(.bold))
                        Text("Choose Record on the Scan tab to save Bluetooth observations and your phone’s location. Your recordings will appear here.")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 20)
                }
            } else {
                Section("Recordings") {
                    ForEach(model.sessions) { session in
                        Button { open(session) } label: {
                            SessionRecordingRow(session: session)
                        }
                        .buttonStyle(.plain)
                        .swipeActions {
                            Button("Delete", role: .destructive) { delete(session) }
                            Button("Edit") { selectedSession = session }
                                .tint(TrailTheme.accent)
                        }
                        .contextMenu {
                            Button { selectedSession = session } label: {
                                Label("Edit details", systemImage: "pencil")
                            }
                            Button(role: .destructive) { delete(session) } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                        .accessibilityHint("Open recording details, map, and export options")
                    }
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Button {
                        showsRetentionOptions = true
                    } label: {
                        Label("Delete older than…", systemImage: "clock")
                    }
                    .disabled(model.sessions.isEmpty)
                    Button(role: .destructive) {
                        showsBulkDeleteConfirmation = true
                    } label: {
                        Label("Delete all sessions…", systemImage: "trash")
                    }
                    .disabled(model.sessions.isEmpty)
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("Session actions")
            }
        }
        .confirmationDialog("Delete sessions older than", isPresented: $showsRetentionOptions) {
            Button("30 days", role: .destructive) { deleteOlderThan(30 * 24 * 60 * 60) }
            Button("90 days", role: .destructive) { deleteOlderThan(90 * 24 * 60 * 60) }
            Button("1 year", role: .destructive) { deleteOlderThan(365 * 24 * 60 * 60) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Only completed sessions are eligible. Active recordings are kept.")
        }
        .confirmationDialog("Delete all sessions?", isPresented: $showsBulkDeleteConfirmation) {
            Button("Delete \(model.sessions.count) Sessions", role: .destructive) {
                deleteAll()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This permanently removes all sessions and their detection logs.")
        }
        .sheet(item: $selectedSession) { session in
            SessionMetadataEditor(session: session, save: save)
        }
        .alert("Storage issues", isPresented: $showsStorageDiagnostics) {
            Button("Clear report", role: .destructive) {
                clearDiagnostics()
            }
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.storageDiagnostics.map { "\($0.fileName): \($0.detail)" }.joined(separator: "\n\n"))
        }
        .listStyle(.insetGrouped)
        .tint(TrailTheme.accent)
    }
}

private struct SessionMetadataEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var session: ScanSession
    @State private var tagsText: String
    let save: (ScanSession) -> Void

    init(session: ScanSession, save: @escaping (ScanSession) -> Void) {
        _session = State(initialValue: session)
        _tagsText = State(initialValue: session.tags.joined(separator: ", "))
        self.save = save
    }

    var body: some View {
        NavigationView {
            Form {
                Section("Session") {
                    TextField("Name", text: $session.name)
                        .textInputAutocapitalization(.words)
                    TextField("Tags", text: $tagsText)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                Section("Notes") {
                    TextEditor(text: $session.notes)
                        .frame(minHeight: 140)
                }
            }
            .navigationTitle("Session Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        session.name = session.name.trimmingCharacters(in: .whitespacesAndNewlines)
                        session.tags = Array(Set(tagsText
                            .split(separator: ",")
                            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                            .filter { !$0.isEmpty }))
                            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
                        guard !session.name.isEmpty else { return }
                        save(session)
                        dismiss()
                    }
                    .disabled(session.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

private struct SessionRecordingRow: View {
    let session: ScanSession

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "map.fill")
                    .font(.title3)
                    .foregroundStyle(TrailTheme.accent)
                VStack(alignment: .leading, spacing: 4) {
                    Text(session.name).font(.headline).foregroundStyle(.primary)
                    Text(session.startedAt.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption).foregroundStyle(.secondary)
                    if !session.tags.isEmpty {
                        Text(session.tags.joined(separator: " · "))
                            .font(.caption2)
                            .foregroundStyle(TrailTheme.accent)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            Text("\(session.duration.clockString)  ·  \(session.uniqueDeviceCount) devices  ·  \(session.detectionCount) observations")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}
