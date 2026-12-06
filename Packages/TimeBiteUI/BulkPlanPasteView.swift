import SwiftUI

#if os(iOS)
enum BulkPlanPasteParser {
    static func parse(_ text: String) -> [TimeBiteCaptureDraft] {
        let sections = text.components(separatedBy: .newlines).reduce(into: [[String]]()) { result, line in
            if line.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasPrefix("goal:") {
                result.append([line])
            } else if !result.isEmpty { result[result.count - 1].append(line) }
        }
        return sections.compactMap { section in
            let raw = section.joined(separator: "\n")
            var draft = TimeBiteCaptureParser.parse(rawText: raw)
            draft.source = "paste"
            return draft.project.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : draft
        }
    }
}

struct BulkPlanPasteView: View {
    @ObservedObject var activity: ActivityLoopController
    @Environment(\.dismiss) private var dismiss
    @State private var source = ""
    @State private var drafts: [TimeBiteCaptureDraft] = []

    var body: some View {
        NavigationStack {
            Group {
                if drafts.isEmpty {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Paste one or more goal blocks. Each block needs a Goal, Project, and dash-prefixed actions with optional durations.")
                            .foregroundStyle(.secondary)
                        TextEditor(text: $source)
                            .font(.body.monospaced())
                            .frame(minHeight: 280)
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(.secondary.opacity(0.3)))
                        Button("Review breakdown") { drafts = BulkPlanPasteParser.parse(source) }
                            .buttonStyle(.borderedProminent)
                            .disabled(source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    .padding()
                } else {
                    List {
                        ForEach(drafts.indices, id: \.self) { index in
                            Section("Goal") {
                                TextField("Goal", text: $drafts[index].goal)
                                TextField("Project", text: $drafts[index].project)
                                ForEach($drafts[index].tasks) { $task in
                                    HStack {
                                        TextField("Action", text: $task.title)
                                        TextField("Minutes", value: $task.allocatedMinutes, format: .number)
                                            .keyboardType(.numberPad).frame(width: 78)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Paste Plan")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                if !drafts.isEmpty {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Import \(drafts.count)") {
                            for draft in drafts { activity.importCaptureDraft(draft) }
                            dismiss()
                        }
                        .disabled(drafts.contains { $0.project.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || $0.tasks.allSatisfy { $0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } })
                    }
                }
            }
        }
    }
}
#endif
