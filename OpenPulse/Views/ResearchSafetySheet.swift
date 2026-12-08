import SwiftUI

/// One finding, then what the app does because of it.
struct ResearchUseRow: View {
    let use: ResearchUse

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(use.finding)
                .font(.callout)
                .foregroundStyle(Theme.textSecondary)
            Text("→ \(use.action)")
                .font(.callout.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(use.finding) So: \(use.action)")
    }
}

/// "Why this pattern": the rows and the honest note for one mode.
struct ModeResearchCard: View {
    let research: ModeResearch

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ResearchSectionLabel(text: "WHY THIS PATTERN")
            ForEach(research.uses, id: \.finding) { ResearchUseRow(use: $0) }
            if let note = research.note {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(Theme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .wellnessContentSurface(in: .rect(cornerRadius: Theme.cornerCard))
    }
}

struct ResearchSectionLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(Theme.sectionLabel)
            .foregroundStyle(Theme.textTertiary)
            .tracking(1.5)
            .accessibilityAddTraits(.isHeader)
    }
}

/// App-wide: how research and user reports shaped the safety rules.
struct ResearchSafetySheet: View {
    @Environment(\.dismiss) private var dismiss
    @ScaledMetric(relativeTo: .callout) private var ruleIconWidth: CGFloat = 22

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(ResearchSafety.intro)
                        .font(.body)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    card {
                        ResearchSectionLabel(text: "SAFETY")
                        ForEach(ResearchSafety.rules, id: \.text) { rule in
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                Image(systemName: rule.icon)
                                    .font(.callout)
                                    .foregroundStyle(Theme.accentTeal)
                                    .frame(width: ruleIconWidth)
                                    .accessibilityHidden(true)
                                Text(rule.text)
                                    .font(.callout)
                                    .foregroundStyle(Theme.textPrimary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }

                    card {
                        ResearchSectionLabel(text: "FROM USERS OF SIMILAR APPS")
                        Text(ResearchSafety.usersFinding)
                            .font(.callout)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        ForEach(ResearchSafety.usersActions, id: \.self) { action in
                            Text("→ \(action)")
                                .font(.callout.weight(.semibold))
                                .foregroundStyle(Theme.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityLabel(action)
                        }
                    }

                    card {
                        ResearchSectionLabel(text: "TAPPER")
                        ResearchUseRow(use: ResearchSafety.tapper)
                    }

                    Text(ResearchSafety.disclaimer)
                        .font(.caption)
                        .foregroundStyle(Theme.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(20)
            }
            .background(Theme.backgroundGradient.ignoresSafeArea())
            .navigationTitle("Research and safety")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func card(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 12, content: content)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .wellnessContentSurface(in: .rect(cornerRadius: Theme.cornerCard))
    }
}
