import SwiftUI
import CaptureCore

@MainActor
struct LibraryView: View {
    let store: AppStore
    @SceneStorage("selectedCapture") private var selection: String?
    @State private var query = ""
    @State private var windowContext = WindowContext()
    private var selected: CaptureRecord? { store.records.first { $0.id.uuidString == selection } }

    var body: some View {
        NavigationSplitView {
            SidebarView(records: store.records.filter { $0.matches(query) }, selection: $selection)
                .searchable(text: $query, prompt: "Find captures and labels")
                .navigationTitle("Library")
                .navigationSplitViewColumnWidth(min: 210, ideal: 250, max: 340)
        } detail: {
            if let selected {
                EditorView(record: selected, store: store).id(selected.id)
            } else {
                ContentUnavailableView {
                    Label("Make room for a clear idea", systemImage: "viewfinder")
                } description: {
                    Text("Capture an area or window, or import an image to start. Your originals stay on this Mac.")
                } actions: {
                    Button("Capture Area") { Task { await store.capture(.area) } }
                        .buttonStyle(.borderedProminent).disabled(store.busy || store.library == nil)
                        .accessibilityLabel("Capture Area").accessibilityIdentifier("library.empty.capture")
                    Button("Import Image…") { store.importImage() }.disabled(store.busy || store.library == nil)
                        .accessibilityLabel("Import Image").accessibilityIdentifier("library.empty.import")
                }
            }
        }
        .background(WindowAttachment(context: windowContext).frame(width: 0, height: 0))
        .frame(minWidth: 850, minHeight: 580)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Menu {
                    ForEach(CaptureMode.allCases, id: \.self) { mode in
                        Button(mode.rawValue) { Task { await store.capture(mode) } }
                    }
                } label: { Label("Capture", systemImage: "viewfinder") }
                .disabled(store.busy || store.library == nil)
                .accessibilityLabel("Capture").accessibilityIdentifier("library.capture")
                Button(action: store.importImage) { Label("Import", systemImage: "square.and.arrow.down") }
                    .disabled(store.busy || store.library == nil)
                    .accessibilityLabel("Import Image").accessibilityIdentifier("library.import")
                SettingsLink { Label("Settings", systemImage: "gearshape") }
                    .accessibilityLabel("Settings").accessibilityIdentifier("library.settings")
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack(spacing: 8) {
                if store.busy { ProgressView().controlSize(.small) }
                Text(store.status).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text("\(store.records.count) captures").font(.caption).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16).padding(.vertical, 8).background(.bar)
        }
        .alert("ClearCapture needs attention", isPresented: Binding(
            get: { store.errorMessage != nil }, set: { if !$0 { store.errorMessage = nil } })) {
            Button("OK", role: .cancel) { store.errorMessage = nil }
        } message: { Text(store.errorMessage ?? "") }
        .onAppear {
            if selected == nil { selection = (store.latestCaptureID ?? store.records.first?.id)?.uuidString }
        }
        .onChange(of: store.latestCaptureID) { _, id in
            if windowContext.window?.isKeyWindow == true { selection = id?.uuidString }
        }
    }
}
