import SwiftUI
import CaptureCore

@MainActor
struct StorageSettingsView: View {
    @AppStorage("storageMode") private var mode = "local"
    @State private var refresh = 0
    @State private var errorMessage: String?
    var body: some View {
        Form {
            Section("Export destination") {
                Picker("Save exports to", selection: $mode) {
                    ForEach(CaptureCore.StorageMode.allCases, id: \.self) { item in Text(item.title).tag(item.rawValue) }
                }
                folderRow("On this Mac", slot: .local)
                if mode != "local" { folderRow("Google Drive folder", slot: .drive) }
            }
            Section {
                Text("Originals and editable annotations stay in ClearCapture’s local library. Only flattened exports are delivered to the chosen folders.")
                if mode != "local" {
                    Text("Choose a folder managed by Google Drive for desktop. ClearCapture checks the local save; Google Drive manages cloud synchronization and sharing.")
                    Link("Get Google Drive for desktop", destination: URL(string: "https://www.google.com/drive/download/")!)
                }
            }.font(.callout).foregroundStyle(.secondary)
        }
        .formStyle(.grouped).frame(width: 530, height: 380)
        .alert("Destination needs attention", isPresented: Binding(
            get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(errorMessage ?? "") }
    }
    private func folderRow(_ title: String, slot: DestinationSlot) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                Text(slot == .local && DestinationBookmarks.label(slot) == "No folder selected"
                     ? "ClearCapture library / Exports" : DestinationBookmarks.label(slot))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).id(refresh)
            }
            Spacer()
            Button("Choose…") {
                do { if try DestinationBookmarks.choose(slot) { refresh += 1 } }
                catch { errorMessage = error.localizedDescription }
            }
        }
    }
}
