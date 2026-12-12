import KeliaiKit
import SwiftUI
import UIKit

// Pagalbos turinio blokų rodymas (veb `features/help/parts.tsx`, `pilot-guide.css`).

/// Tekstas su ženklinimu: pusjuodis, mygtuko pavadinimas, kodas, kursyvas.
struct HelpText: View {
    let source: String

    init(_ source: String) {
        self.source = source
    }

    var body: some View {
        Text(HelpText.attributed(source))
    }

    static func attributed(_ source: String) -> AttributedString {
        var out = AttributedString()
        for span in HelpMarkup.parse(source) {
            var part = AttributedString(span.text)
            switch span.style {
            case .plain:
                break
            case .bold:
                part.inlinePresentationIntent = .stronglyEmphasized
            case .italic:
                part.inlinePresentationIntent = .emphasized
            case .code:
                part.inlinePresentationIntent = .code
            case .ui:
                part.inlinePresentationIntent = .stronglyEmphasized
                part[AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute.self] = Theme.primary
            }
            out.append(part)
        }
        return out
    }
}

/// Blokų stulpelis.
struct HelpBlocks: View {
    let blocks: [HelpBlock]
    /// Atidaro „Pranešti"; `nil` — mygtukas nerodomas.
    var feedback: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(blocks.indices, id: \.self) { i in
                HelpBlockView(block: blocks[i], feedback: feedback)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Vienas blokas.
struct HelpBlockView: View {
    let block: HelpBlock
    var feedback: (() -> Void)?

    var body: some View {
        switch block {
        case .subheading(let text):
            HelpText(text)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Theme.text)
                .padding(.top, 4)
        case .paragraph(let text):
            HelpText(text)
                .font(.subheadline)
                .foregroundStyle(Theme.text)
        case .muted(let text):
            HelpText(text)
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        case .bullets(let items):
            HelpList(items: items, numbered: false)
        case .numbers(let items):
            HelpList(items: items, numbered: true)
        case .box(let inner):
            HelpBlocks(blocks: inner, feedback: feedback)
                .padding(10)
                .background(Theme.highlight, in: RoundedRectangle(cornerRadius: 10))
        case .note(let text):
            HelpText(text)
                .font(.footnote)
                .foregroundStyle(Theme.submitted)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.submittedBackground, in: RoundedRectangle(cornerRadius: 10))
        case .info(let text):
            HelpText(text)
                .font(.footnote)
                .foregroundStyle(Theme.text)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.highlight, in: RoundedRectangle(cornerRadius: 10))
        case .table(let head, let rows):
            HelpTable(head: head, rows: rows)
        case .code(let text):
            HelpCode(text: text)
        case .cards(let cards):
            HelpCards(cards: cards)
        case .timeline(let items):
            HelpTimeline(items: items)
        case .role(let who, let title, let tags):
            HelpRole(who: who, title: title, tags: tags)
        case .step(let n, let title, let inner):
            HelpStep(n: n, title: title, blocks: inner, feedback: feedback)
        case .faq(let items):
            HelpFaqList(items: items)
        case .feedback:
            HelpFeedbackButton(action: feedback)
        }
    }
}

/// Sąrašas su taškais arba numeriais.
private struct HelpList: View {
    let items: [String]
    let numbered: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(items.indices, id: \.self) { i in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(numbered ? "\(i + 1)." : "•")
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.muted)
                        .frame(width: 20, alignment: .trailing)
                    HelpText(items[i])
                        .font(.subheadline)
                        .foregroundStyle(Theme.text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}

/// Lentelė telefone — eilutės viena po kitos: pirmas stulpelis paryškintas, kiti po juo.
private struct HelpTable: View {
    let head: [String]
    let rows: [[String]]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(head.joined(separator: " · "))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.muted)
                .padding(.bottom, 6)
            ForEach(rows.indices, id: \.self) { i in
                Divider()
                HelpTableRow(head: head, cells: rows[i])
                    .padding(.vertical, 8)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.border))
    }
}

private struct HelpTableRow: View {
    let head: [String]
    let cells: [String]

    /// Stulpelių pavadinimai rodomi tik kai stulpelių daugiau nei du.
    private var labeled: Bool { head.count > 2 }
    private var rest: [String] { Array(cells.dropFirst()) }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HelpText(cells.first ?? "")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.text)
            ForEach(rest.indices, id: \.self) { j in
                if labeled && head.indices.contains(j + 1) {
                    Text(head[j + 1])
                        .font(.caption2)
                        .foregroundStyle(Theme.muted)
                        .padding(.top, 2)
                }
                HelpText(rest[j])
                    .font(.subheadline)
                    .foregroundStyle(Theme.text)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Kodo ar adreso eilutė su „Kopijuoti".
private struct HelpCode: View {
    let text: String
    @State private var done = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(text)
                .font(.footnote.monospaced())
                .foregroundStyle(Theme.text)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                copy()
            } label: {
                Label(done ? "Nukopijuota" : "Kopijuoti", systemImage: done ? "checkmark" : "doc.on.doc")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.borderless)
        }
        .padding(10)
        .background(Theme.background, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.border))
    }

    private func copy() {
        UIPasteboard.general.string = text
        done = true
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            done = false
        }
    }
}

/// Kortelės „Ką tikriname": pavadinimas, kas, kodėl.
private struct HelpCards: View {
    let cards: [HelpCard]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(cards.indices, id: \.self) { i in
                VStack(alignment: .leading, spacing: 3) {
                    Text(cards[i].title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.text)
                    Text(cards[i].text)
                        .font(.subheadline)
                        .foregroundStyle(Theme.text)
                    Text(cards[i].why)
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.border))
            }
        }
    }
}

/// Laiko juosta: kada — kas.
private struct HelpTimeline: View {
    let items: [HelpTimelineItem]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(items.indices, id: \.self) { i in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(items[i].when)
                        .font(.footnote.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(items[i].key ? Theme.primary : Theme.muted)
                        .frame(width: 96, alignment: .leading)
                    Text(items[i].text)
                        .font(.footnote)
                        .foregroundStyle(Theme.text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}

/// Rolės antraštė: kas, pavadinimas, žymos (antra — gintarinė).
private struct HelpRole: View {
    let who: String
    let title: String
    let tags: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !who.isEmpty {
                Text(who)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.muted)
            }
            Text(title)
                .font(.headline)
                .foregroundStyle(Theme.text)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(tags.indices, id: \.self) { i in
                        ModuleBadge(text: tags[i], color: i == 1 ? Theme.submitted : Theme.primary)
                    }
                }
            }
        }
    }
}

/// Sunumeruotas žingsnis su vidiniais blokais.
private struct HelpStep: View {
    let n: Int
    let title: String
    let blocks: [HelpBlock]
    var feedback: (() -> Void)?

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Text("\(n)")
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(Color.white)
                .frame(width: 22, height: 22)
                .background(Theme.primary, in: Circle())
            VStack(alignment: .leading, spacing: 8) {
                if !title.isEmpty {
                    Text(title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.text)
                }
                HelpBlocks(blocks: blocks, feedback: feedback)
            }
        }
    }
}

/// Išskleidžiami klausimai.
private struct HelpFaqList: View {
    let items: [HelpFaq]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(items.indices, id: \.self) { i in
                HelpFaqRow(item: items[i])
                if i < items.count - 1 {
                    Divider()
                }
            }
        }
    }
}

private struct HelpFaqRow: View {
    let item: HelpFaq
    @State private var open = false

    var body: some View {
        DisclosureGroup(isExpanded: $open) {
            HelpText(item.answer)
                .font(.subheadline)
                .foregroundStyle(Theme.text)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 4)
        } label: {
            Text(item.question)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.text)
                .multilineTextAlignment(.leading)
        }
        .tint(Theme.primary)
    }
}

/// Nuoroda į programėlės „Pranešti" (tas pats langas, kaip iš „Daugiau").
private struct HelpFeedbackButton: View {
    let action: (() -> Void)?

    var body: some View {
        if let action {
            Button(action: action) {
                Label("Pranešti apie klaidą ar pageidavimą", systemImage: "plus.bubble")
            }
            .buttonStyle(PillButtonStyle())
        }
    }
}

/// Skyrius baltoje kortelėje: antraštė (jei yra) ir blokai.
struct HelpSectionCard: View {
    let section: HelpSection
    var feedback: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !section.title.isEmpty {
                Text(section.title)
                    .font(.headline)
                    .foregroundStyle(Theme.text)
            }
            HelpBlocks(blocks: section.blocks, feedback: feedback)
        }
        .moduleCard()
    }
}
