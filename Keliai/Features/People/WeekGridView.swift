import KeliaiKit
import Observation
import SwiftUI

/// Savaitės lentelė (`GET /api/field/week`): žmonės × Pr…Sk, sumos; langelis → valandos.
@MainActor
@Observable
final class WeekModel {
    var week: FieldWeek?
    var loadError: String?
    var actionError: String?
    var busy = false
    private(set) var siteId = ""
    private(set) var from = LocalDate.today().weekStart

    func load(_ app: AppModel, siteId: String, from: LocalDate) async {
        if self.siteId != siteId || self.from != from {
            self.siteId = siteId
            self.from = from
            week = nil
            actionError = nil
        }
        do {
            let next: FieldWeek = try await app.api.get("/api/field/week",
                                                         query: ["siteId": siteId, "from": from.description])
            guard self.siteId == siteId, self.from == from else { return }
            week = next
            loadError = nil
        } catch {
            if Task.isCancelled { return }
            app.handle(error)
            loadError = PeopleDayModel.message(error)
        }
    }

    func canEdit(_ p: FieldWeek.Person, _ index: Int, oneSitePerDay: Bool) -> Bool {
        guard let week, index < p.cells.count, index < week.locked.count else { return false }
        let cell = p.cells[index]
        if week.locked[index] || Rules.isLocked(cell.status) { return false }
        if !p.isSelf && oneSitePerDay && cell.elsewhereMinutes > 0 { return false }
        return true
    }

    func setHours(_ app: AppModel, _ employeeId: String, _ index: Int, _ minutes: Int) async {
        guard var w = week, let pi = w.people.firstIndex(where: { $0.employeeId == employeeId }),
              index < w.people[pi].cells.count
        else { return }
        let before = week
        let date = w.people[pi].cells[index].date
        w.people[pi].cells[index].minutes = minutes
        week = w
        busy = true
        actionError = nil
        defer { busy = false }
        do {
            let _: CellResult = try await app.api.send(
                "PUT", "/api/timesheet/cell",
                body: CellInput(employeeId: employeeId, siteId: siteId, workDate: date, durationMinutes: minutes))
            app.changed()
        } catch {
            week = before
            app.handle(error)
            actionError = PeopleDayModel.message(error)
        }
    }
}

struct WeekGridView: View {
    @Environment(AppModel.self) private var app
    @Environment(PeopleRouter.self) private var router
    let siteId: String
    @State private var model = WeekModel()

    private let nameWidth: CGFloat = 116
    private let cellWidth: CGFloat = 40
    private let rowHeight: CGFloat = 40

    private var from: LocalDate { app.date.weekStart }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                if let error = model.loadError, model.week == nil {
                    ErrorBanner(message: error) { Task { await model.load(app, siteId: siteId, from: from) } }
                }
                if let error = model.actionError { ErrorBanner(message: error) }
                if let week = model.week {
                    grid(week)
                    Text("Palieskite langelį, kad pakeistumėte valandas.").font(.caption).foregroundStyle(Theme.muted)
                } else if model.loadError == nil {
                    ProgressView().frame(maxWidth: .infinity).padding(24)
                }
            }
            .padding(12)
        }
        .refreshable { await model.load(app, siteId: siteId, from: from) }
        .task(id: "\(siteId)|\(from)|\(app.revision)") { await model.load(app, siteId: siteId, from: from) }
    }

    private func grid(_ week: FieldWeek) -> some View {
        let oneSite = app.mode?.oneSitePerDay ?? false
        let people = week.people
        let dayTotals = (0..<week.days.count).map { i in people.reduce(0) { $0 + ($1.cells.indices.contains(i) ? $1.cells[i].minutes : 0) } }
        let today = LocalDate.today().description
        return HStack(alignment: .top, spacing: 0) {
            // Vardai — nejuda slenkant į šonus.
            VStack(alignment: .leading, spacing: 0) {
                Text("").frame(width: nameWidth, height: 34)
                ForEach(people) { p in
                    Text(p.isSelf ? "Jūs" : p.name)
                        .font(.footnote.weight(.medium))
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                        .frame(width: nameWidth, height: rowHeight, alignment: .leading)
                        .padding(.leading, 6)
                    Divider()
                }
                Text("Viso: \(people.count) žm.").font(.caption.bold())
                    .frame(width: nameWidth, height: rowHeight, alignment: .leading).padding(.leading, 6)
            }
            .background(Color.white)
            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 0) {
                        ForEach(Array(week.days.enumerated()), id: \.offset) { i, day in
                            VStack(spacing: 0) {
                                Text(LocalDate.dayNames[i % 7]).font(.caption2.bold())
                                Text(String(day.dropFirst(8).prefix(2))).font(.caption2)
                            }
                            .frame(width: cellWidth, height: 34)
                            .foregroundStyle(day == today ? Theme.primary : (week.locked.indices.contains(i) && week.locked[i] ? Theme.muted : Theme.text))
                        }
                        Text("Σ").font(.caption.bold()).frame(width: 48, height: 34)
                    }
                    ForEach(people) { p in
                        HStack(spacing: 0) {
                            ForEach(Array(p.cells.enumerated()), id: \.offset) { i, cell in
                                let editable = model.canEdit(p, i, oneSitePerDay: oneSite)
                                Button {
                                    router.sheet = .weekCell(model, p, i)
                                } label: {
                                    Text(cell.minutes > 0 ? Format.hours(cell.minutes) : (cell.elsewhereMinutes > 0 ? "k" : "·"))
                                        .font(.footnote.weight(cell.minutes > 0 ? .semibold : .regular))
                                        .monospacedDigit()
                                        .frame(width: cellWidth - 4, height: rowHeight - 6)
                                        .foregroundStyle(Rules.isLocked(cell.status) ? Theme.submitted : Theme.text)
                                        .background(cell.minutes > 0 ? Theme.highlight : Color.clear,
                                                    in: RoundedRectangle(cornerRadius: 6))
                                }
                                .buttonStyle(.plain)
                                .disabled(!editable || model.busy)
                                .frame(width: cellWidth, height: rowHeight)
                                .opacity(editable ? 1 : 0.55)
                            }
                            Text(Format.hours(p.cells.reduce(0) { $0 + $1.minutes }))
                                .font(.footnote.bold()).monospacedDigit()
                                .frame(width: 48, height: rowHeight)
                        }
                        Divider()
                    }
                    HStack(spacing: 0) {
                        ForEach(Array(dayTotals.enumerated()), id: \.offset) { _, total in
                            Text(total > 0 ? Format.hours(total) : "")
                                .font(.caption.bold()).monospacedDigit()
                                .frame(width: cellWidth, height: rowHeight)
                        }
                        Text(Format.hours(dayTotals.reduce(0, +))).font(.caption.bold()).monospacedDigit()
                            .frame(width: 48, height: rowHeight)
                    }
                }
            }
            .background(Color.white)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.border))
    }
}
