import KeliaiKit
import SwiftUI

/// Valandų lapas (`HoursSheet`): žmonėms — „Laikas | Tik valandos", mašinoms — tik valandos.
struct HoursSheet: View {
    let title: String
    let minutes: Int
    let elsewhereMinutes: Int
    var limit = Rules.maxDayMinutes
    var disabled = false
    /// Žmonėms — darbo laikas (nuo–iki); mašinoms — `nil` (laiko režimo nėra).
    var withTimes = false
    var startTime: String?
    var endTime: String?
    let onSave: (Int, TimePatch) -> Void

    @Environment(\.dismiss) private var dismiss
    @AppStorage("field.hoursMode") private var hoursMode = "time"

    private var max: Int { Swift.max(0, limit - elsewhereMinutes) }
    private var timeFirst: Bool { withTimes && hoursMode == "time" }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(Format.hours(minutes)).font(.system(size: 40, weight: .bold)).monospacedDigit()
                        Text("val.").foregroundStyle(Theme.muted)
                        if let startTime, let endTime {
                            Text("\(startTime)–\(endTime)").font(.headline).foregroundStyle(Theme.muted).padding(.leading, 8)
                        }
                    }
                    if withTimes {
                        Segmented(options: [("time", "Laikas"), ("hours", "Tik valandos")], selection: $hoursMode)
                    }
                    Text(hint).font(.footnote).foregroundStyle(Theme.muted)
                    if disabled { NoticeText(text: "Keisti negalima.") }

                    if timeFirst {
                        TimeRangePicker(startTime: startTime, endTime: endTime, minutes: minutes, max: max,
                                        disabled: disabled,
                                        onSave: { m, start, end in save(m, .set(start: start, end: end)) },
                                        onClear: startTime != nil ? { save(minutes, .clear) } : nil)
                    } else {
                        presets
                        rail
                    }
                }
                .padding(16)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Uždaryti") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var hint: String {
        if elsewhereMinutes > 0 {
            return "Kitur \(Format.hours(elsewhereMinutes)) val. · šiame objekte iki \(Format.hours(max)) val."
        }
        return timeFirst ? "Nuo kada iki kada dirbo — valandos apskaičiuojamos" : "Pasirinkite valandas"
    }

    private var presets: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            ForEach([6, 7, 8, 9, 10, 0], id: \.self) { h in
                let selected = minutes == h * 60
                Button {
                    save(h * 60, .keep)
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text("\(h)").font(.title2.bold())
                        Text("val.").font(.caption)
                    }
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .foregroundStyle(selected ? .white : Theme.text)
                    .background(selected ? Theme.primary : Color.white, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.border))
                }
                .disabled(disabled || h * 60 > max)
            }
        }
    }

    private var rail: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Slinkite ir pasirinkite · kas pusvalandį").font(.caption).foregroundStyle(Theme.muted)
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Array(stride(from: 0, through: limit, by: 30)), id: \.self) { m in
                            let selected = m == minutes
                            Button {
                                save(m, .keep)
                            } label: {
                                Text(Format.hours(m))
                                    .font(.headline)
                                    .monospacedDigit()
                                    .frame(width: 54, height: 44)
                                    .foregroundStyle(selected ? .white : Theme.text)
                                    .background(selected ? Theme.primary : Color.white, in: RoundedRectangle(cornerRadius: 10))
                                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.border))
                            }
                            .disabled(disabled || m > max)
                            .id(m)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .onAppear { proxy.scrollTo(minutes - minutes % 30, anchor: .center) }
            }
        }
    }

    private func save(_ m: Int, _ times: TimePatch) {
        guard !disabled, m >= 0, m <= max else { return }
        onSave(m, times)
        dismiss()
    }
}

/// Darbo laikas „nuo → iki" ir pertrauka → valandos (`TimeRangePicker`, v38).
struct TimeRangePicker: View {
    let minutes: Int
    let max: Int
    let disabled: Bool
    var saveLabel = "Įrašyti"
    let onSave: (Int, String, String) -> Void
    var onClear: (() -> Void)?

    @State private var start: Int
    @State private var end: Int
    @State private var pause: Int
    @State private var active = 0
    private let pauses: [Int]

    private static let startChips = [6 * 60, 7 * 60, 8 * 60]
    private static let endChips = [15 * 60 + 30, 16 * 60, 16 * 60 + 30, 17 * 60]

    init(startTime: String?, endTime: String?, minutes: Int, max: Int, disabled: Bool, saveLabel: String = "Įrašyti",
         onSave: @escaping (Int, String, String) -> Void, onClear: (() -> Void)? = nil) {
        self.minutes = minutes
        self.max = max
        self.disabled = disabled
        self.saveLabel = saveLabel
        self.onSave = onSave
        self.onClear = onClear
        let initial: LastTimes
        if let startTime, let endTime {
            let s = Rules.toMinute(startTime)
            let e = Rules.toMinute(endTime)
            let p = minutes > 0 ? Swift.max(0, Rules.spanMinutes(s, e) - minutes) : 60
            initial = LastTimes(start: Rules.round5(s), end: Rules.round5(e), pause: p)
        } else {
            initial = LastTimes.load()
        }
        _start = State(initialValue: initial.start)
        _end = State(initialValue: initial.end)
        _pause = State(initialValue: initial.pause)
        pauses = Array(Set([0, 30, 45, 60, initial.pause])).sorted()
    }

    private var value: Int { active == 0 ? start : end }
    private var worked: Int { Rules.spanMinutes(start, end) - pause }
    private var ok: Bool { worked > 0 && worked <= max }

    private func set(_ v: Int) {
        if active == 0 { start = v } else { end = v }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                tile(0, "Pradžia", start)
                tile(1, "Pabaiga", end)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(active == 0 ? Self.startChips : Self.endChips, id: \.self) { m in
                        Button(Rules.fromMinute(m)) {
                            set(m)
                            if active == 0 { active = 1 }
                        }
                        .buttonStyle(PillButtonStyle(filled: value == m))
                    }
                    Button("Dabar") {
                        let c = Calendar.current.dateComponents([.hour, .minute], from: Date())
                        set(Rules.round5((c.hour ?? 0) * 60 + (c.minute ?? 0)))
                    }
                    .buttonStyle(PillButtonStyle())
                }
            }
            .disabled(disabled)
            HStack(spacing: 0) {
                Picker("Valanda", selection: Binding(get: { value / 60 }, set: { set($0 * 60 + value % 60) })) {
                    ForEach(0..<24, id: \.self) { Text(String(format: "%02d", $0)).tag($0) }
                }
                .pickerStyle(.wheel)
                .frame(width: 90, height: 130)
                .clipped()
                Text(":").font(.title2.bold())
                Picker("Minutės", selection: Binding(get: { value % 60 }, set: { set((value / 60) * 60 + $0) })) {
                    ForEach(Array(stride(from: 0, to: 60, by: 5)), id: \.self) { Text(String(format: "%02d", $0)).tag($0) }
                }
                .pickerStyle(.wheel)
                .frame(width: 90, height: 130)
                .clipped()
            }
            .frame(maxWidth: .infinity)
            .disabled(disabled)
            HStack(spacing: 6) {
                Text("Pertrauka").font(.footnote).foregroundStyle(Theme.muted)
                ForEach(pauses, id: \.self) { m in
                    Button("\(m) min") { pause = m }
                        .buttonStyle(PillButtonStyle(filled: pause == m))
                }
            }
            .disabled(disabled)
            resultText
                .font(.subheadline)
                .foregroundStyle(ok ? Theme.text : Theme.error)
            HStack {
                if let onClear {
                    Button("Be laiko", action: onClear).buttonStyle(.bordered).disabled(disabled)
                }
                Spacer()
                Button {
                    LastTimes(start: start, end: end, pause: pause).save()
                    onSave(worked, Rules.fromMinute(start), Rules.fromMinute(end))
                } label: {
                    Text(saveLabel).font(.headline).frame(minWidth: 120, minHeight: 36)
                }
                .buttonStyle(.borderedProminent)
                .disabled(disabled || !ok)
            }
        }
    }

    private var resultText: Text {
        var t = Text("\(Rules.fromMinute(start)) → \(Rules.fromMinute(end))")
        if end <= start { t = t + Text(" (kitą parą)") }
        t = t + Text(" − \(pause) min = ") + Text("\(worked > 0 ? Format.hours(worked) : "0") val.").bold()
        if !ok && worked > max { t = t + Text(" · daugiau nei \(Format.hours(max)) val.") }
        return t
    }

    private func tile(_ index: Int, _ label: String, _ minute: Int) -> some View {
        Button {
            active = index
        } label: {
            VStack(spacing: 2) {
                Text(label).font(.caption).foregroundStyle(Theme.muted)
                Text(Rules.fromMinute(minute)).font(.system(size: 30, weight: .bold)).monospacedDigit()
                    .foregroundStyle(Theme.text)
            }
            .frame(maxWidth: .infinity, minHeight: 70)
            .background(active == index ? Theme.highlight : Color.white, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(active == index ? Theme.primary : Theme.border, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }
}

/// Paskutinis įrašytas laikas šiame telefone — numatytasis naujam (08:00–17:00, pietūs 60 min.).
struct LastTimes: Codable {
    let start: Int
    let end: Int
    let pause: Int

    static func load() -> LastTimes {
        if let data = UserDefaults.standard.data(forKey: "field.lastTimes"),
           let v = try? JSONDecoder().decode(LastTimes.self, from: data) {
            return v
        }
        return LastTimes(start: 8 * 60, end: 17 * 60, pause: 60)
    }

    func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: "field.lastTimes")
    }
}
