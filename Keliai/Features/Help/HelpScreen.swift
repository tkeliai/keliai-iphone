import KeliaiKit
import SwiftUI

/// „Pagalba" (veb `/m/pagalba`, iš „Daugiau"): temų sąrašas; temos pagal įjungtus modulius.
struct HelpScreen: View {
    @Environment(AppModel.self) private var app

    private var topics: [HelpTopic] {
        HelpContent.visibleTopics(features: app.mode?.features ?? [])
    }

    /// Ta pati sąlyga, kaip „Daugiau" eilutei „Piloto instrukcija".
    private var pilot: Bool { app.mode?.notice?.kind == "pilot" }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                if topics.isEmpty && !pilot {
                    ModuleEmpty(title: HelpContent.empty)
                }
                ForEach(topics) { topic in
                    NavigationLink {
                        HelpTopicScreen(topic: topic)
                    } label: {
                        HelpTopicRow(symbol: topic.symbol, title: topic.title, description: topic.description)
                    }
                    .buttonStyle(.plain)
                }
                if pilot {
                    NavigationLink {
                        PilotGuideScreen()
                    } label: {
                        HelpTopicRow(symbol: "book", title: HelpContent.pilotTitle,
                                     description: HelpContent.pilotDescription)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(12)
        }
        .background(Theme.background)
        .navigationTitle("Pagalba")
    }
}

/// Temos eilutė: piktograma, pavadinimas, vienas sakinys.
private struct HelpTopicRow: View {
    let symbol: String
    let title: String
    let description: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .foregroundStyle(Theme.primary)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(Theme.text)
                    .multilineTextAlignment(.leading)
                Text(description)
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.muted)
        }
        .moduleCard()
        .contentShape(Rectangle())
    }
}

/// Viena tema (veb `/m/pagalba/:topic`).
struct HelpTopicScreen: View {
    @Environment(AppModel.self) private var app
    let topic: HelpTopic

    /// `{url}` — DI asistento adresas šiame serveryje (vebe `window.location.origin` + `/api/mcp`).
    private var sections: [HelpSection] {
        let vars: [String: String] = [
            "url": "https://\(app.server.host)/api/mcp",
            "host": app.server.host,
        ]
        return topic.sections.map { $0.replacing(vars) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(topic.title)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Theme.text)
                    .padding(.horizontal, 4)
                ForEach(sections) { section in
                    HelpSectionCard(section: section)
                }
            }
            .padding(12)
        }
        .background(Theme.background)
        .navigationTitle("Pagalba")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Piloto instrukcija (veb `/m/pilotas`): įžanga, turinys, skyriai pagal roles, klausimai.
struct PilotGuideScreen: View {
    @Environment(AppModel.self) private var app
    @State private var reporting = false

    private var sections: [HelpSection] {
        let vars: [String: String] = ["host": app.server.host]
        return PilotGuideContent.sections.map { $0.replacing(vars) }
    }

    /// „Pranešti" — tik kai modulis įjungtas (kaip „Daugiau").
    private var feedback: (() -> Void)? {
        guard app.has("feedback") else { return nil }
        return { reporting = true }
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    PilotGuideHeader(feedback: feedback)
                    PilotGuideToc { id in
                        withAnimation {
                            proxy.scrollTo(id, anchor: .top)
                        }
                    }
                    ForEach(sections) { section in
                        HelpSectionCard(section: section, feedback: feedback)
                            .id(section.id)
                    }
                }
                .padding(12)
            }
        }
        .background(Theme.background)
        .navigationTitle(HelpContent.pilotTitle)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $reporting) { FeedbackSheet() }
    }
}

/// Įžanga: ką rasite, datos ir objektai, kur rašyti pastabas.
private struct PilotGuideHeader: View {
    var feedback: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(PilotGuideContent.lead)
                .font(.subheadline)
                .foregroundStyle(Theme.text)
            VStack(alignment: .leading, spacing: 4) {
                ForEach(PilotGuideContent.facts.indices, id: \.self) { i in
                    HelpText(PilotGuideContent.facts[i])
                        .font(.footnote)
                        .foregroundStyle(Theme.text)
                }
            }
            Text(PilotGuideContent.feedbackNote)
                .font(.footnote)
                .foregroundStyle(Theme.muted)
            HelpBlockView(block: .feedback, feedback: feedback)
        }
        .moduleCard()
    }
}

/// Instrukcijos turinys: paspaudus — prie skyriaus.
private struct PilotGuideToc: View {
    let go: (String) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(PilotGuideContent.toc.indices, id: \.self) { i in
                    Button(PilotGuideContent.toc[i].title) {
                        go(PilotGuideContent.toc[i].id)
                    }
                    .buttonStyle(PillButtonStyle())
                }
            }
        }
        .accessibilityLabel("Instrukcijos turinys")
    }
}
