import SwiftUI
import TimeBiteCore

#if os(iOS)
import EventKit

@MainActor
private final class CalendarActivityController: ObservableObject {
    @Published private(set) var entries: [TodayActivityEntry] = []
    @Published private(set) var isConnected = false
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?

    private let store = EKEventStore()

    init() {
        let status = EKEventStore.authorizationStatus(for: .event)
        if #available(iOS 17.0, *) {
            isConnected = status == .fullAccess
        } else {
            isConnected = status == .authorized
        }
    }

    func refreshIfConnected() async {
        guard isConnected else { return }
        await refresh()
    }

    func connect() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let granted: Bool
            if #available(iOS 17.0, *) {
                granted = try await store.requestFullAccessToEvents()
            } else {
                granted = try await withCheckedThrowingContinuation { continuation in
                    store.requestAccess(to: .event) { allowed, error in
                        if let error { continuation.resume(throwing: error) }
                        else { continuation.resume(returning: allowed) }
                    }
                }
            }
            isConnected = granted
            if granted { await refresh() }
            else { errorMessage = "Calendar access was not granted." }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func refresh() async {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: Date())
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400)
        let selectedProviders = TimeBiteCalendarProvider.selected
        guard !selectedProviders.isEmpty else {
            entries = []
            return
        }
        let calendars = store.calendars(for: .event).filter { calendar in
            selectedProviders.contains { $0.matches(calendar) }
        }
        let events = store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: calendars))
        entries = events.filter { !$0.isAllDay }.map { event in
            TodayActivityEntry(
                id: "calendar:\(event.eventIdentifier ?? UUID().uuidString)",
                title: event.title?.isEmpty == false ? event.title! : "Calendar event",
                source: .calendar,
                startDate: event.startDate,
                endDate: event.endDate,
                duration: max(0, event.endDate.timeIntervalSince(event.startDate))
            )
        }
    }
}

public struct TimeBiteTodayView: View {
    @ObservedObject private var activity: ActivityLoopController
    @StateObject private var calendar = CalendarActivityController()
    @StateObject private var capture = HandwrittenPlanCaptureController()
    @StateObject private var voiceCapture = VoicePlanCaptureController()
    @State private var title = ""
    @State private var durationHours = 0
    @State private var durationMinutes = 30
    @FocusState private var actionFieldFocused: Bool
    private var minutes: Int { durationHours * 60 + durationMinutes }
    private var canCreate: Bool { !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && minutes > 0 }
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme

    public init() { self.activity = ActivityLoopController() }

    init(activity: ActivityLoopController) { self.activity = activity }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                activeSession
                createAction
                progressSection
                plannedActions
                capturedToday
            }
            .frame(maxWidth: 720)
            .padding(.horizontal, 24)
            .padding(.top, 24)
            // Keep the final controls clear of the tab bar and home indicator.
            .padding(.bottom, 112)
            .frame(maxWidth: .infinity)
        }
        .background {
            TimeBitePalette.background(for: colorScheme)

                .ignoresSafeArea()
        }
        .tint(accent)
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { actionFieldFocused = false }
            }
        }
        .task {
            if UserDefaults.standard.bool(forKey: "timebite.health.authorizationRequested.v1") {
                await activity.refreshHealth()
            }
            await calendar.refreshIfConnected()
            activity.updateCalendarEntries(calendar.entries)
        }
        .onChange(of: calendar.entries) { entries in
            activity.updateCalendarEntries(entries)
        }
        .onChange(of: scenePhase) { phase in
            guard phase == .active else { return }
            activity.refresh()
            Task {
                await activity.refreshHealth()
                await calendar.refreshIfConnected()
            }
        }
        .refreshable {
            await activity.refreshHealth()
            await calendar.refreshIfConnected()
            activity.updateCalendarEntries(calendar.entries)
        }
        .alert("TimeBite", isPresented: errorIsPresented) {
            Button("OK") {
                activity.errorMessage = nil
                calendar.errorMessage = nil
                capture.errorMessage = nil
                voiceCapture.errorMessage = nil
            }
        } message: {
            Text(activity.errorMessage ?? calendar.errorMessage ?? capture.errorMessage ?? voiceCapture.errorMessage ?? "")
        }
    }

    private var summary: TodayActivitySummary { activity.todaySummary() }

    private var header: some View {
        Masthead(title: "Make time count.", subtitle: "TODAY / TIMEBITE")
    }

    private var progressSection: some View {
        VStack(spacing: 18) {
            TimelineView(.periodic(from: .now, by: 30)) { context in
                HalfDayActivityRings(summary: activity.todaySummary(at: context.date))
            }
            healthCaptureStatus

            AdaptiveRow {
                metric(value: durationLabel(summary.trackedDuration), label: "Captured")
                metric(value: durationLabel(summary.dayInterval.duration), label: "Day budget")
            }
        }
    }

    private var healthCaptureStatus: some View {
        VStack(alignment: .leading, spacing: 8) {
            AdaptiveRow {
                Label("Apple Health", systemImage: "heart.fill")
                    .foregroundStyle(TimeBitePalette.violet)
                Spacer(minLength: 0)
                Button("Refresh") { Task { await activity.refreshHealth() } }
                    .frame(minWidth: 44, minHeight: 44)
                    .disabled(activity.healthState == .loading || activity.healthState == .requesting)
            }
            switch activity.healthState {
            case .loading, .requesting:
                ProgressView("Loading Health activity…")
            case .loaded(let date):
                if activity.healthRecords.isEmpty {
                    Text("No readable sleep, workout or mindfulness records for today. Check today's data and TimeBite's read access in Apple Health.")
                    #if targetEnvironment(simulator)
                    Text("Simulator uses its own Health store. Add today's sample data in the simulator's Health app to test the rings.")
                    #endif
                } else {
                    ForEach([HealthActivityType.sleep, .workout, .mindfulness], id: \.rawValue) { type in
                        let records = activity.healthRecords.filter { $0.type == type }
                        let intervals = records.map { DateInterval(start: $0.startDate, end: $0.endDate).clamped(to: summary.dayInterval) }
                        Text("\(type.rawValue.capitalized): \(durationLabel(IntervalAggregation.mergedDuration(intervals)))")
                            .monospacedDigit()
                    }
                }
                Text("Updated \(date.formatted(date: .omitted, time: .shortened))")
            case .failed(let message):
                Text("Health could not refresh: \(message)")
            case .unavailable:
                Text("Apple Health is unavailable on this device.")
            case .notRequested:
                Text("Health setup has not been completed.")
            case .authorized:
                Text("Waiting for today's Health records.")
            }
        }
        .font(TimeBiteTypography.font(.caption))
        .foregroundStyle(secondaryText)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var activeSession: some View {
        if let session = activity.currentSession,
           let action = activity.currentAction {
            TimelineView(.periodic(from: .now, by: 1)) { timeline in
                sectionCard {
                    sectionTitle("Live Action")
                    VStack(spacing: 14) {
                        Text(action.title)
                            .font(TimeBiteTypography.font(.title3, weight: .semibold))
                            .foregroundStyle(primaryText)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        ActivityRingControl(
                            progress: session.ringProgress(at: timeline.date),
                            label: formatted(session.elapsed(at: timeline.date)),
                            detail: session.status == .running ? "TAP TO PAUSE" : "TAP TO RESUME",
                            systemImage: session.status == .running ? "pause.fill" : "play.fill",
                            accentColor: accent
                        ) { session.status == .running ? activity.pause() : activity.resume() }
                        .frame(width: 248, height: 248)
                        Text("\(durationLabel(session.elapsed(at: timeline.date))) elapsed")
                            .font(TimeBiteTypography.font(.caption))
                            .foregroundStyle(secondaryText)
                        Button("Complete action") { activity.complete() }
                            .buttonStyle(.bordered)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        } else {
            sectionCard {
                sectionTitle("Live Action")
                VStack(spacing: 14) {
                    if let action = nextAction {
                        Text(action.title)
                            .font(TimeBiteTypography.font(.title3, weight: .semibold))
                            .foregroundStyle(primaryText)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        ActivityRingControl(progress: 0, label: "00:00",
                                            detail: "TAP TO START", systemImage: "play.fill", accentColor: accent) {
                            activity.start(action)
                        }
                        .frame(width: 248, height: 248)
                    } else {
                        ActivityRingControl(progress: 0, label: "00:00", detail: "NO ACTION SELECTED",
                                            systemImage: "play.fill", accentColor: accent, action: nil)
                        .frame(width: 248, height: 248)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var createAction: some View {
        sectionCard {
            HStack {
                sectionTitle("Create Action")
                Spacer()
            }
            TextField("Add an action to your goal or project.", text: $title, axis: .vertical)
                .textFieldStyle(.plain)
                .lineLimit(1...4)
                .focused($actionFieldFocused)
                .textInputAutocapitalization(.sentences)
                .font(TimeBiteTypography.font(.body))
                .foregroundStyle(primaryText)
                .tint(accent)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .padding(16)
                .background(elevatedSurface, in: Rectangle())
                .contentShape(Rectangle())
                .onTapGesture { actionFieldFocused = true }
                .accessibilityLabel("Action title")
            AdaptiveRow {
                HandwrittenPlanCaptureButton(capture: capture, onSave: { draft in
                    activity.importCaptureDraft(draft)
                }, iconOnly: true)
                Button {
                    voiceCapture.toggle { transcript in
                        capture.review(rawText: transcript, source: "voice")
                    }
                } label: {
                    Image(systemName: voiceCapture.isRecording ? "stop.fill" : "mic.fill")
                        .frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel(voiceCapture.isRecording ? "Stop voice capture" : "Start voice capture")
                Button("Submit") { submitAction() }
                    .font(TimeBiteTypography.font(.body, weight: .semibold))
                    .frame(minWidth: 88, minHeight: 44)
                    .foregroundStyle(.white)
                    .background(TimeBitePalette.accentFill, in: Rectangle())
                    .disabled(!canCreate)
                    .opacity(canCreate ? 1 : 0.55)
            }
            Text("Duration").font(TimeBiteTypography.font(.body, weight: .semibold))
            AdaptiveRow {
                Picker("Hours", selection: $durationHours) {
                    ForEach(0...24, id: \.self) { Text("\($0) hours").tag($0) }
                }
                Picker("Minutes", selection: $durationMinutes) {
                    ForEach(0...60, id: \.self) { Text("\($0) min").tag($0) }
                }
            }
            .pickerStyle(.menu)
            .font(TimeBiteTypography.font(.body))
            .frame(minHeight: 44)
            .foregroundStyle(primaryText)
            Text("\(durationLabel(Double(minutes) * 60)) total")
                .font(TimeBiteTypography.font(.caption))
                .foregroundStyle(secondaryText)
        }
    }

    private func submitAction() {
        activity.create(title: title, minutes: minutes)
        if activity.errorMessage == nil {
            title = ""
            actionFieldFocused = false
        }
    }

    private var plannedActions: some View {
        sectionCard {
            sectionTitle("TimeBite actions")
            let actions = activity.snapshot.actions
                .filter { $0.executionState != .completed }
                .sorted { $0.createdAt > $1.createdAt }

            if actions.isEmpty {
                Text("No actions yet. Add one or scan a paper plan.")
                    .font(TimeBiteTypography.font(.body))
                    .foregroundStyle(secondaryText)
            } else {
                ForEach(actions) { action in
                    TimeBlockRow(action: action, activity: activity)
                }
            }
        }
    }

    private var capturedToday: some View {
        sectionCard {
            sectionTitle("Captured today")
            if summary.entries.isEmpty {
                Text("No activity captured yet.")
                    .font(TimeBiteTypography.font(.body))
                    .foregroundStyle(secondaryText)
            } else {
                ForEach(summary.entries) { entry in entryRow(entry) }
            }
        }
    }

    private func metric(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(TimeBiteTypography.font(.title3, weight: .bold))
                .foregroundStyle(primaryText)
            Text(label)
                .font(TimeBiteTypography.font(.caption, weight: .semibold))
                .foregroundStyle(secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(elevatedSurface.opacity(0.74), in: Rectangle())
    }

    private func entryRow(_ entry: TodayActivityEntry) -> some View {
        AdaptiveRow {
            Image(systemName: entry.source == .calendar ? "calendar" : entry.source == .health ? "heart.fill" : "timer")
                .foregroundStyle(accent)
                .frame(minWidth: 44, minHeight: 44)
                .background(accent.opacity(0.13), in: Rectangle())
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.title)
                    .font(TimeBiteTypography.font(.body, weight: .semibold))
                    .foregroundStyle(primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Text("\(entry.source.rawValue) · \(durationLabel(entry.duration))")
                    .font(TimeBiteTypography.font(.caption))
                    .foregroundStyle(secondaryText)
            }
            Spacer()
        }
        .padding(12)
        .background(elevatedSurface.opacity(0.82), in: Rectangle())
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title.uppercased())
            .font(TimeBiteTypography.font(.caption, weight: .semibold))
            .tracking(2)
            .foregroundStyle(primaryText)
    }

    private func sectionCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            content()
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(surface)
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(TimeBitePalette.border(for: colorScheme), lineWidth: 1)
                )

        )
    }

    private var errorIsPresented: Binding<Bool> {
        Binding(
            get: { activity.errorMessage != nil || calendar.errorMessage != nil || capture.errorMessage != nil || voiceCapture.errorMessage != nil },
            set: { shown in
                if !shown {
                    activity.errorMessage = nil
                    calendar.errorMessage = nil
                    capture.errorMessage = nil
                    voiceCapture.errorMessage = nil
                }
            }
        )
    }

    private var accent: Color { TimeBitePalette.teal }
    private var nextAction: Action? {
        activity.snapshot.actions
            .filter { $0.executionState == .notStarted }
            .sorted { $0.createdAt < $1.createdAt }
            .first
    }
    private var surface: Color { TimeBitePalette.surface(for: colorScheme) }
    private var elevatedSurface: Color { TimeBitePalette.elevatedSurface(for: colorScheme) }
    private var primaryText: Color { TimeBitePalette.primaryText(for: colorScheme) }
    private var secondaryText: Color { TimeBitePalette.secondaryText(for: colorScheme) }

    private func durationLabel(_ seconds: TimeInterval) -> String {
        let totalMinutes = max(0, Int(seconds.rounded() / 60))
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours > 0 { return minutes == 0 ? "\(hours)h" : "\(hours)h \(minutes)m" }
        return "\(minutes)m"
    }

    private func formatted(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}

/// The dark, two-window activity presentation. It intentionally uses only
/// opaque CYRA colors: duration and position carry the information, never a
/// gradient or a glow.
private struct HalfDayActivityRings: View {
    let summary: TodayActivitySummary
    @Environment(\.colorScheme) private var colorScheme

    private var midday: Date {
        Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: summary.dayInterval.start)
            ?? summary.dayInterval.start.addingTimeInterval(summary.dayInterval.duration / 2)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text("HALF-DAY RINGS")
                    .font(TimeBiteTypography.font(.headline, weight: .semibold))
                Text("Captured activity by 12-hour window")
                    .font(TimeBiteTypography.font(.body))
                    .foregroundStyle(TimeBitePalette.secondaryText(for: colorScheme))
            }
            HalfDayRingCard(title: "12:00 AM–12:00 PM", shortTitle: "AM",
                            interval: DateInterval(start: summary.dayInterval.start, end: midday), entries: summary.entries)
            HalfDayRingCard(title: "12:00 PM–12:00 AM", shortTitle: "PM",
                            interval: DateInterval(start: midday, end: summary.dayInterval.end), entries: summary.entries)
            HStack(spacing: 14) {
                Label("Planned", systemImage: "circle")
                Label("Captured", systemImage: "circle.fill")
            }
            .font(TimeBiteTypography.font(.caption, weight: .semibold))
            .foregroundStyle(TimeBitePalette.secondaryText(for: colorScheme))
            .frame(maxWidth: .infinity)
        }
        .padding(16)
        .background(TimeBitePalette.surface(for: colorScheme), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(TimeBitePalette.border(for: colorScheme), lineWidth: 1))
    }
}

private struct HalfDayRingCard: View {
    let title: String
    let shortTitle: String
    let interval: DateInterval
    let entries: [TodayActivityEntry]
    @Environment(\.colorScheme) private var colorScheme

    private var segments: [(TodayActivityEntry, DateInterval)] {
        entries.compactMap { entry in
            guard let occupied = entry.occupiedInterval else { return nil }
            let clipped = occupied.clamped(to: interval)
            return clipped.duration > 0 ? (entry, clipped) : nil
        }
    }
    private var captured: TimeInterval { IntervalAggregation.mergedDuration(segments.map(\.1)) }
    private var progress: Double { interval.duration > 0 ? min(1, captured / interval.duration) : 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(TimeBiteTypography.font(.body, weight: .semibold))
                    Text("\(duration(captured)) captured of \(duration(interval.duration))")
                        .font(TimeBiteTypography.font(.caption))
                        .foregroundStyle(TimeBitePalette.secondaryText(for: colorScheme))
                }
                Spacer()
                Text("\(Int((progress * 100).rounded()))%")
                    .font(TimeBiteTypography.font(.body, weight: .semibold))
                    .foregroundStyle(TimeBitePalette.teal)
            }
            HStack(spacing: 16) {
                ZStack {
                    Circle().stroke(TimeBitePalette.elevatedSurface(for: colorScheme), lineWidth: 16)
                    ForEach(segments.indices, id: \.self) { index in
                        let segment = segments[index]
                        Circle().trim(from: fraction(segment.1.start), to: fraction(segment.1.end))
                            .stroke(color(for: segment.0.source), style: StrokeStyle(lineWidth: 16, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                    VStack(spacing: 3) {
                        Text(shortTitle).font(TimeBiteTypography.font(.title2, weight: .semibold))
                        Text(duration(captured)).font(TimeBiteTypography.font(.caption, weight: .semibold))
                            .foregroundStyle(TimeBitePalette.teal)
                    }
                }
                .frame(width: 142, height: 142)
                VStack(alignment: .leading, spacing: 8) {
                    if segments.isEmpty {
                        Text("No activity captured in this window.")
                            .foregroundStyle(TimeBitePalette.secondaryText(for: colorScheme))
                    } else {
                        ForEach(segments.prefix(4).indices, id: \.self) { index in
                            let segment = segments[index]
                            HStack(spacing: 7) {
                                Circle().fill(color(for: segment.0.source)).frame(width: 8, height: 8)
                                Text(segment.0.title).lineLimit(1)
                                Spacer(minLength: 0)
                                Text(duration(segment.1.duration))
                                    .foregroundStyle(TimeBitePalette.secondaryText(for: colorScheme))
                            }
                        }
                    }
                }
                .font(TimeBiteTypography.font(.caption, weight: .semibold))
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(14)
        .background(TimeBitePalette.elevatedSurface(for: colorScheme).opacity(0.72), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(TimeBitePalette.border(for: colorScheme), lineWidth: 1))
    }

    private func fraction(_ date: Date) -> Double { min(1, max(0, date.timeIntervalSince(interval.start) / interval.duration)) }
    private func color(for source: TodayActivitySource) -> Color {
        switch source { case .timeBite: return TimeBitePalette.teal; case .calendar: return TimeBitePalette.blue; case .health: return TimeBitePalette.green }
    }
    private func duration(_ seconds: TimeInterval) -> String {
        let minutes = max(0, Int(seconds / 60))
        return minutes >= 60 ? "\(minutes / 60) hr \(minutes % 60) min" : "\(minutes) min"
    }
}

private struct ActivityRingControl: View {
    let progress: Double
    let label: String
    let detail: String
    let systemImage: String
    let accentColor: Color
    let action: (() -> Void)?

    init(progress: Double, label: String, detail: String, systemImage: String,
         accentColor: Color, action: (() -> Void)? = nil) {
        self.progress = progress
        self.label = label
        self.detail = detail
        self.systemImage = systemImage
        self.accentColor = accentColor
        self.action = action
    }

    var body: some View {
        ZStack {
            Circle().stroke(accentColor.opacity(0.22), style: StrokeStyle(lineWidth: 18, lineCap: .round))
            Circle().trim(from: 0, to: min(1, max(0, progress)))
                .stroke(accentColor, style: StrokeStyle(lineWidth: 18, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 9) {
                Text(label).font(TimeBiteTypography.font(.title, weight: .semibold)).monospacedDigit()
                if let action {
                    Button(action: action) {
                        Image(systemName: systemImage).font(.system(size: 22, weight: .bold))
                            .foregroundStyle(Color.black).frame(width: 56, height: 56)
                            .background(accentColor, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(detail.lowercased())
                } else {
                    Image(systemName: systemImage).font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(accentColor).frame(width: 56, height: 56)
                        .overlay(Circle().stroke(accentColor.opacity(0.45), lineWidth: 1))
                }
                Text(detail).font(TimeBiteTypography.font(.caption, weight: .semibold)).tracking(1.4)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .contain)
    }
}
#endif
