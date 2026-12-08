import SwiftUI

/// Full local history — private habit log, no accounts.
struct SessionHistorySheet: View {
    let sessions: [SessionRecord]
    /// Required wipe callback — parent owns UserDefaults suite (no silent no-op clear).
    var onCleared: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var confirmClear = false
    @ScaledMetric(relativeTo: .body) private var rowIconWidth: CGFloat = 28

    private var totalCompleted: Int {
        sessions.filter(\.completed).count
    }

    private var totalMinutes: Int {
        sessions.reduce(0) { $0 + max(0, $1.durationSeconds) } / 60
    }

    private var weekCompleted: Int {
        SessionHistory.completedThisWeek(from: sessions)
    }

    private var weekMinutes: Int {
        SessionHistory.minutesThisWeek(from: sessions)
    }

    private var streak: Int {
        SessionHistory.streak(from: sessions)
    }

    var body: some View {
        NavigationStack {
            Group {
                if sessions.isEmpty {
                    ContentUnavailableView {
                        Label("No sessions yet", systemImage: "clock.arrow.circlepath")
                    } description: {
                        Text("Finish a session and it will show up here — stored only on this device, never in the cloud.")
                    }
                } else {
                    List {
                        Section {
                            let streakSpoken = streak == 1 ? "1 day" : "\(streak) days"
                            VStack(spacing: 14) {
                                HStack {
                                    stat(title: "Sessions", value: "\(sessions.count)")
                                    Spacer()
                                    stat(title: "Completed", value: "\(totalCompleted)")
                                    Spacer()
                                    stat(title: "Minutes", value: "\(totalMinutes)")
                                }

                                Divider().overlay(Theme.surfaceDivider)

                                HStack {
                                    stat(title: "This week", value: "\(weekCompleted)")
                                    Spacer()
                                    stat(title: "Week min", value: "\(weekMinutes)")
                                    Spacer()
                                    stat(title: "Streak", value: streak > 0 ? "\(streak)d" : "—")
                                }
                                .accessibilityElement(children: .combine)
                                .accessibilityLabel("This week \(weekCompleted) completed, \(weekMinutes) minutes, streak \(streakSpoken)")
                            }
                            .padding(.vertical, 14)
                            .padding(.horizontal, 16)
                            .wellnessContentSurface(in: RoundedRectangle(cornerRadius: Theme.cornerCard))
                            .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                        }

                        Section("History") {
                            ForEach(sessions) { record in
                                historyRow(record)
                            }
                        }
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .background(Theme.backgroundGradient.ignoresSafeArea())
            .navigationTitle("Your sessions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if !sessions.isEmpty {
                        Button("Clear", role: .destructive) {
                            confirmClear = true
                        }
                        .accessibilityLabel("Clear session history")
                        .accessibilityHint("Removes all sessions stored on this device")
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .confirmationDialog(
                "Clear session history?",
                isPresented: $confirmClear,
                titleVisibility: .visible
            ) {
                Button("Clear all", role: .destructive) {
                    // VM owns wipe (correct UserDefaults suite)
                    onCleared()
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Removes the local session log on this device. Nothing is stored in the cloud.")
            }
        }
        .preferredColorScheme(.dark)
    }

    private func stat(title: String, value: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.title3.weight(.semibold).monospacedDigit())
                .foregroundStyle(Theme.textPrimary)
            Text(title)
                .font(.caption2)
                .foregroundStyle(Theme.textTertiary)
        }
        .accessibilityElement(children: .combine)
    }

    private func historyRow(_ record: SessionRecord) -> some View {
        let mins = max(0, record.durationSeconds / 60)
        let secs = max(0, record.durationSeconds % 60)
        let timeText = mins > 0 ? "\(mins)m \(secs)s" : "\(secs)s"
        let spokenDuration: String = {
            if mins > 0 && secs > 0 {
                return "\(mins) \(mins == 1 ? "minute" : "minutes") \(secs) \(secs == 1 ? "second" : "seconds")"
            } else if mins > 0 {
                return "\(mins) \(mins == 1 ? "minute" : "minutes")"
            } else {
                return "\(secs) \(secs == 1 ? "second" : "seconds")"
            }
        }()
        let dateText = record.endedAt.formatted(date: .abbreviated, time: .shortened)
        let statusText = record.completed ? "Done" : "Stopped"
        let mode = StimulationMode(rawValue: record.modeRaw)
        let modeAccent = mode?.accentColor ?? Theme.textSecondary
        return HStack(spacing: 12) {
            Image(systemName: mode?.icon ?? "circle")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(modeAccent)
                .frame(width: rowIconWidth + 6, height: rowIconWidth + 6)
                .background(modeAccent.opacity(0.15), in: .circle)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(record.modeName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text(dateText)
                    .font(.caption2)
                    .foregroundStyle(Theme.textTertiary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text(timeText)
                    .font(.caption.monospacedDigit().weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
                Text(statusText)
                    .font(.caption2)
                    .foregroundStyle(record.completed ? Theme.connectedGreen : Theme.textTertiary)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(record.modeName), \(dateText), \(spokenDuration), \(statusText)")
        .listRowBackground(Color.white.opacity(0.04))
    }
}
