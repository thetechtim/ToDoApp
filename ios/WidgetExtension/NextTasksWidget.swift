import SwiftUI
import WidgetKit

private let appGroup = "group.com.todoapp.shared"
private let widgetKind = "NextTasksWidget"

struct NextTasksEntry: TimelineEntry {
    let date: Date
    let titles: [String]
    let openCount: Int
}

struct NextTasksProvider: TimelineProvider {
    func placeholder(in context: Context) -> NextTasksEntry {
        NextTasksEntry(date: .now, titles: ["Einkauf planen", "E-Mail beantworten"], openCount: 4)
    }

    func getSnapshot(in context: Context, completion: @escaping (NextTasksEntry) -> Void) {
        completion(loadEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NextTasksEntry>) -> Void) {
        let entry = loadEntry()
        completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(60 * 30))))
    }

    private func loadEntry() -> NextTasksEntry {
        let defaults = UserDefaults(suiteName: appGroup)
        let titles = defaults?.stringArray(forKey: "next_tasks") ?? []
        let count = defaults?.integer(forKey: "open_count") ?? titles.count
        return NextTasksEntry(date: .now, titles: titles, openCount: count)
    }
}

struct NextTasksWidgetView: View {
    let entry: NextTasksEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.tint)
                Text("Meine Todos")
                    .font(.headline)
                Spacer(minLength: 4)
                Text("\(entry.openCount)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            if entry.titles.isEmpty {
                Text("Alles erledigt. Zeit für eine Pause!")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ForEach(Array(entry.titles.prefix(3).enumerated()), id: \.offset) { item in
                    let title = item.element
                    HStack(spacing: 7) {
                        Circle()
                            .fill(.tint)
                            .frame(width: 6, height: 6)
                        Text(title)
                            .font(.subheadline)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding()
        .containerBackground(.background, for: .widget)
    }
}

@main
struct NextTasksWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: widgetKind, provider: NextTasksProvider()) { entry in
            NextTasksWidgetView(entry: entry)
        }
        .configurationDisplayName("Nächste Todos")
        .description("Zeigt deine nächsten drei offenen Aufgaben.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}
