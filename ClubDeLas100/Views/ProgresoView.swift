import Charts
import SwiftUI

/// Progreso personal: días cumpliendo, push-ups por día, el mes y el total.
struct ProgresoView: View {
    @EnvironmentObject var store: AppStore
    @State private var who: Role?

    struct DayStat: Identifiable {
        let day: Int
        let total: Int
        let target: Int
        let isToday: Bool
        let label: String
        var id: Int { day }
        var met: Bool { total >= target }
    }

    var body: some View {
        let r = who ?? store.me
        let days = stats(r)
        let closed = days.filter { !$0.isToday }
        ZStack {
            Theme.background(copa: false)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("PROGRESO").font(Theme.display(32))
                        Spacer()
                        Picker("Jugador", selection: Binding(get: { who ?? store.me }, set: { who = $0 })) {
                            Text(store.name(.owner)).tag(Role.owner)
                            Text(store.name(.guest)).tag(Role.guest)
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 180)
                    }
                    .padding(.top, 8)
                    if days.isEmpty {
                        Text("Cuando arranque el torneo vas a ver acá tus días cumplidos y tus push-ups.")
                            .foregroundStyle(Theme.mute).card()
                    } else {
                        streakCard(r, days: days, closed: closed)
                        chartCard(days: days, target: store.target(r, max(0, store.today)))
                        monthCards(days: days)
                        totalCard(r, days: days)
                    }
                }
                .padding(14)
            }
        }
        .foregroundStyle(Theme.text)
    }

    private func stats(_ r: Role) -> [DayStat] {
        guard store.today >= 0 else { return [] }
        return (0...store.today).filter { !store.isRest($0) }.map {
            DayStat(day: $0, total: store.total(r, $0), target: store.target(r, $0), isToday: $0 == store.today,
                    label: $0 == store.today ? "hoy" : String(Calendar.current.component(.day, from: store.date(of: $0))))
        }
    }

    private func streakCard(_ r: Role, days: [DayStat], closed: [DayStat]) -> some View {
        var run = 0, best = 0
        for d in closed { run = d.met ? run + 1 : 0; best = max(best, run) }
        let todayStat = days.last(where: { $0.isToday })
        let current = run + ((todayStat?.met ?? false) ? 1 : 0)
        best = max(best, current)
        let pct = closed.isEmpty ? 0 : Int((Double(closed.filter { $0.met }.count) / Double(closed.count) * 100).rounded())
        let note: String = {
            if let t = todayStat, !t.met { return "Hoy todavía no cuenta: faltan \(t.target - t.total)." }
            return "Hoy ya está."
        }()
        return VStack(alignment: .leading, spacing: 6) {
            Text("DÍAS SEGUIDOS CUMPLIENDO · \(store.name(r).uppercased())").font(Theme.mono(11, .medium)).foregroundStyle(Theme.mute)
            HStack(alignment: .firstTextBaseline) {
                Text("\(current)").font(Theme.mono(48))
                Spacer()
                Text("mejor racha: \(best)").foregroundStyle(Theme.mute)
            }
            Text("\(note) Cumplió el \(pct)% de los días desde que empezaron.").font(.system(size: 12)).foregroundStyle(Theme.mute)
        }
        .card()
    }

    private func chartCard(days: [DayStat], target: Int) -> some View {
        let last = Array(days.suffix(14))
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Push-ups por día").font(.system(size: 15, weight: .bold))
                Spacer()
                Text("objetivo \(target)").font(Theme.mono(10)).foregroundStyle(Theme.mute)
            }
            Chart {
                ForEach(last) { d in
                    BarMark(x: .value("Día", d.label), y: .value("Push-ups", d.total))
                        .foregroundStyle(d.met ? Theme.gold : Theme.unmet)
                        .opacity(d.isToday ? 0.6 : 1)
                        .cornerRadius(4)
                }
                RuleMark(y: .value("Objetivo", target))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                    .foregroundStyle(Theme.text.opacity(0.5))
            }
            .chartYAxis(.hidden)
            .chartXAxis {
                AxisMarks { _ in
                    AxisValueLabel().font(Theme.mono(9, .medium)).foregroundStyle(Theme.mute)
                }
            }
            .frame(height: 130)
        }
        .card()
    }

    private func monthCards(days: [DayStat]) -> some View {
        let cal = Calendar.current
        let ref = store.date(of: max(0, store.today))
        let inMonth = days.filter { cal.isDate(store.date(of: $0.day), equalTo: ref, toGranularity: .month) }
        let closed = inMonth.filter { !$0.isToday }
        let total = inMonth.reduce(0) { $0 + $1.total }
        let met = closed.filter { $0.met }.count
        let month = DayFormat.capitalized(ref.formatted(.dateTime.month(.wide).locale(Locale(identifier: "es_AR"))))
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(month).font(.system(size: 12)).foregroundStyle(Theme.mute)
                Text(total.formatted()).font(Theme.mono(22))
                Text("push-ups").font(.system(size: 12)).foregroundStyle(Theme.mute)
            }
            .card()
            VStack(alignment: .leading, spacing: 2) {
                Text("Días cumplidos").font(.system(size: 12)).foregroundStyle(Theme.mute)
                Text("\(met)").font(Theme.mono(22)) + Text("/\(closed.count)").font(Theme.mono(14)).foregroundColor(Theme.mute)
                Text(closed.isEmpty ? "–" : "\(Int((Double(met) / Double(closed.count) * 100).rounded()))% del mes")
                    .font(.system(size: 12)).foregroundStyle(Theme.mute)
            }
            .card()
        }
    }

    private func totalCard(_ r: Role, days: [DayStat]) -> some View {
        let total = days.reduce(0) { $0 + $1.total }
        let base = store.target(r, max(0, store.today))
        let marks = [1000, 2500, 5000, 10000, 20000, 36500].map { max(100, Int((Double($0) * Double(base) / 100 / 50).rounded()) * 50) }
        let next = marks.first { $0 > total } ?? marks.last!
        let prev = ([0] + marks).filter { $0 <= total }.last ?? 0
        let span = max(1, next - prev)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Desde que empezaron").font(.system(size: 15, weight: .bold))
                Spacer()
                Text(total.formatted()).font(Theme.mono(15))
            }
            ProgressLine(value: Double(total - prev) / Double(span))
            Text("Próximo hito: \(next.formatted()) push-ups. Faltan \(max(0, next - total).formatted()).")
                .font(.system(size: 12)).foregroundStyle(Theme.mute)
        }
        .card()
    }
}
