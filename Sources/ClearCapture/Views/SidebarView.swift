import SwiftUI
import CaptureCore

@MainActor
struct SidebarView: View {
    let records: [CaptureRecord]
    @Binding var selection: String?
    var body: some View {
        List(selection: $selection) {
            ForEach(records) { record in
                HStack(spacing: 10) {
                    Image(systemName: "photo").foregroundStyle(.secondary).frame(width: 18)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(record.title).lineLimit(1)
                        Text(record.createdAt.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                .tag(record.id.uuidString)
            }
        }
        .listStyle(.sidebar)
        .overlay {
            if records.isEmpty { Text("No matching captures").foregroundStyle(.secondary).font(.callout) }
        }
    }
}
