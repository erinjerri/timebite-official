import SwiftUI
import TimeBiteCore

#if os(iOS)
struct ActionKanbanBoard: View {
    let actions: [Action]
    @Environment(\.colorScheme) private var scheme
    private let lanes: [(String, [ActionStatus], Color)] = [
        ("Inbox", [.inbox], TimeBitePalette.violet),
        ("Planned", [.planned], TimeBitePalette.blue),
        ("Active", [.active], TimeBitePalette.teal),
        ("Done", [.completed], TimeBitePalette.green)
    ]
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(lanes.indices, id: \.self) { index in
                    let lane = lanes[index], cards = actions.filter { lane.1.contains($0.status) }
                    VStack(alignment: .leading, spacing: 12) {
                        HStack { Text(lane.0).font(TimeBiteTypography.font(.headline)); Spacer(); Text("\(cards.count)").foregroundStyle(lane.2) }
                        Rectangle().fill(lane.2).frame(height: 3)
                        if cards.isEmpty { Text("Nothing here yet").foregroundStyle(TimeBitePalette.secondaryText(for: scheme)) }
                        ForEach(cards) { action in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(action.title).font(TimeBiteTypography.font(.body, weight: .semibold))
                                Text(action.plannedDuration.map { "\(Int($0 / 60)) min" } ?? "No duration")
                                    .font(TimeBiteTypography.font(.caption)).foregroundStyle(TimeBitePalette.secondaryText(for: scheme))
                            }
                            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                            .background(TimeBitePalette.elevatedSurface(for: scheme), in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                    .padding(14).frame(width: 264, alignment: .topLeading)
                    .background(TimeBitePalette.surface(for: scheme), in: RoundedRectangle(cornerRadius: 12))
                }
            }.padding(.vertical, 2)
        }
    }
}
#endif
