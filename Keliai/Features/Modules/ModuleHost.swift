import KeliaiKit
import SwiftUI

/// Ekranai, atidaromi iš „Pradžios" plytelių ir „Daugiau" (veb `/m/...`).
enum ModuleScreen: String, Identifiable {
    case journal, orders, materials, waybills, ivaz, myHours, reminders, tasks, myActions, help, pilot

    var id: String { rawValue }
}

/// Modulio ekrano karkasas: navigacija ir mygtukas „Pradžia" (uždaro ekraną).
struct ModuleHost: View {
    let screen: ModuleScreen
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            content
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "square.grid.2x2")
                        }
                        .accessibilityLabel("Pradžia")
                    }
                }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch screen {
        case .journal: JournalScreen()
        case .orders: OrdersScreen()
        case .materials: MaterialsScreen()
        case .waybills: WaybillsScreen()
        case .ivaz: IvazScreen()
        case .myHours: MyHoursScreen()
        case .reminders: RemindersScreen()
        case .tasks: TasksScreen()
        case .myActions: MyActionsScreen()
        case .help: HelpScreen()
        case .pilot: PilotGuideScreen()
        }
    }
}

/// Klaidos tekstas rodymui (serverio lietuviškas tekstas — kaip yra).
func moduleMessage(_ error: Error) -> String {
    (error as? APIError)?.message ?? APIError.generic
}

/// Dienos juosta ‹ diena ›: keičia bendrą programėlės dieną. `untilToday` — į ateitį neleidžia.
struct ModuleDayBar: View {
    @Environment(AppModel.self) private var app
    var untilToday = false

    private var today: LocalDate { LocalDate.today() }

    var body: some View {
        HStack(spacing: 8) {
            Button {
                app.date = app.date.adding(days: -1)
            } label: {
                Image(systemName: "chevron.left").frame(width: 44, height: 40)
            }
            .accessibilityLabel("Ankstesnė diena")
            Button {
                app.date = today
            } label: {
                VStack(spacing: 0) {
                    Text(app.date.headerTitle).font(.headline).monospacedDigit()
                    if app.date != today {
                        Text("į šiandien").font(.caption2)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 40)
            }
            Button {
                app.date = app.date.adding(days: 1)
            } label: {
                Image(systemName: "chevron.right").frame(width: 44, height: 40)
            }
            .disabled(untilToday && app.date >= today)
            .accessibilityLabel("Kita diena")
        }
        .buttonStyle(.borderless)
        .foregroundStyle(Theme.primary)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 12))
    }
}

/// Objekto mygtukas: rodo pasirinktą objektą ir atidaro parinkiklį.
struct ModuleSiteButton: View {
    @Environment(AppModel.self) private var app
    @State private var picking = false

    var body: some View {
        Button {
            picking = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "mappin.and.ellipse").font(.footnote)
                Text(app.site.map { "\($0.code) · \($0.name)" } ?? "Pasirinkite objektą")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .foregroundStyle(Theme.text)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $picking) { SitePicker() }
    }
}

/// Tuščio sąrašo tekstas.
struct ModuleEmpty: View {
    let title: String
    var text = ""

    var body: some View {
        VStack(spacing: 6) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
            if !text.isEmpty {
                Text(text).font(.footnote).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(20)
    }
}

/// Maža žyma (būsena, rūšis).
struct ModuleBadge: View {
    let text: String
    var color = Theme.muted

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(color.opacity(0.12), in: Capsule())
    }
}

extension View {
    /// Balta kortelė užapvalintais kampais.
    func moduleCard() -> some View {
        padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 14))
    }

    /// Teksto laukas su rėmeliu.
    func moduleField() -> some View {
        padding(.horizontal, 10)
            .frame(minHeight: 44)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.border))
    }
}

/// Datos laukas `YYYY-MM-DD` (tuščia — nepasirinkta) per sisteminį parinkiklį, Vilniaus laiku.
struct ModuleDateField: View {
    let title: String
    @Binding var value: String

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = LocalDate.vilnius
        return cal
    }

    private var date: Binding<Date> {
        Binding(
            get: {
                guard let d = LocalDate(value) else { return Date() }
                return calendar.date(from: DateComponents(year: d.year, month: d.month, day: d.day, hour: 12)) ?? Date()
            },
            set: { value = LocalDate.today(now: $0).description })
    }

    var body: some View {
        DatePicker(title, selection: date, displayedComponents: .date)
            .environment(\.timeZone, LocalDate.vilnius)
            .environment(\.locale, Locale(identifier: "lt_LT"))
    }
}
