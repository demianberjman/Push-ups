import SwiftUI

struct CopaView: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        ZStack {
            Theme.background(copa: true)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let s = store.season {
                        HStack(alignment: .firstTextBaseline) {
                            Text("LIBERTADORES").font(Theme.display(32)).foregroundStyle(Theme.gold)
                            Spacer()
                            Text("Edición \(s.copa.edition)").foregroundStyle(Theme.mute)
                        }
                        .padding(.top, 8)
                        banner(s)
                        groupCard(s.copa)
                        ladder(s.copa)
                        vitrina(s)
                        Text("Penales: en un empate de eliminación directa ganan si entre los dos llegaron al 75% de la suma de los objetivos del día.")
                            .font(.system(size: 12)).foregroundStyle(Theme.mute)
                    }
                }
                .padding(14)
            }
        }
        .foregroundStyle(Theme.text)
    }

    @ViewBuilder
    private func banner(_ s: Season) -> some View {
        let c = s.copa
        if c.champion {
            VStack(alignment: .leading, spacing: 4) {
                Text("¡CAMPEONES DE AMÉRICA!").font(Theme.display(26)).foregroundStyle(Theme.gold)
                Text("La próxima edición arranca el \(DayFormat.long.string(from: store.date(of: c.nextStart))).").foregroundStyle(Theme.mute)
            }
            .card(copa: true)
        } else if c.finished {
            VStack(alignment: .leading, spacing: 4) {
                Text(c.eliminatedIn == "la final" ? "Subcampeones" : "Afuera de la Copa").font(.system(size: 17, weight: .bold))
                Text((c.eliminatedIn == "la final" ? "Perdieron la final." : "Quedaron eliminados en \(c.eliminatedIn ?? "la Copa").")
                     + " La próxima edición arranca el \(DayFormat.long.string(from: store.date(of: c.nextStart))). Mientras tanto, los martes y jueves son días de Liga.")
                    .foregroundStyle(Theme.mute).font(.system(size: 14))
            }
            .card(copa: true)
        } else if store.today < c.start {
            Text("Arranca el \(DayFormat.long.string(from: store.date(of: c.start))). Se juega los martes y jueves.")
                .foregroundStyle(Theme.mute).card(copa: true)
        }
    }

    private func groupCard(_ c: CopaState) -> some View {
        let order = c.table.sorted()
        return VStack(spacing: 0) {
            TableHeader(title: "Grupo")
            ForEach(Array(order.enumerated()), id: \.element) { i, id in
                TableLine(pos: i + 1, team: id, row: c.table.row(id), highlight: id == store.club)
            }
        }
        .card(copa: true)
    }

    private func ladder(_ c: CopaState) -> some View {
        let groupDone = c.stage >= 6 || (c.finished && c.eliminatedIn == "la fase de grupos")
        let pos = c.table.position(store.club)
        return VStack(alignment: .leading, spacing: 0) {
            StepRow(state: groupDone ? (pos <= 2 ? .done : .out) : .now,
                    title: "Grupos", sub: groupDone ? "\(pos)° con \(c.table.row(store.club).pts)" : "en juego", right: "")
            ForEach(["o", "q", "s", "f"], id: \.self) { r in
                knockoutRow(c, r)
            }
        }
        .card(copa: true)
    }

    private func knockoutRow(_ c: CopaState, _ r: String) -> some View {
        let name = CopaState.roundNames[r] ?? ""
        let rival = c.opp[r]
        let lg = c.log[r]
        if let lg, let won = lg.won {
            let score = lg.global ?? lg.first ?? [0, 0]
            return StepRow(state: won ? .done : .out, title: name, sub: rival.map { Teams.name($0) } ?? "",
                           right: "\(score[0])–\(score[1]) " + (won ? "✓" : "✗"))
        }
        if let lg, let f = lg.first {
            return StepRow(state: .now, title: name, sub: rival.map { Teams.name($0) } ?? "", right: "ida \(f[0])–\(f[1])")
        }
        if c.finished || !c.alive { return StepRow(state: .pending, title: name, sub: "", right: "") }
        return StepRow(state: rival != nil ? .now : .pending, title: name,
                       sub: rival.map { Teams.name($0) } ?? "a definir", right: r == "f" ? "sábado" : "")
    }

    private func vitrina(_ s: Season) -> some View {
        HStack(spacing: 14) {
            Image(systemName: "trophy.fill").font(.system(size: 28)).foregroundStyle(Theme.gold)
            VStack(alignment: .leading) {
                Text("Vitrina").font(.system(size: 15, weight: .bold))
                Text("Libertadores \(s.titles.copa) · Ligas \(s.titles.liga)").foregroundStyle(Theme.mute)
            }
        }
        .card(copa: true)
    }
}

struct StepRow: View {
    enum State { case done, out, now, pending }
    let state: State
    let title: String
    let sub: String
    let right: String

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(fill)
                .overlay(Circle().stroke(stroke, lineWidth: 2))
                .frame(width: 14, height: 14)
            Text(title).font(.system(size: 15, weight: .bold)).foregroundStyle(state == .now ? Theme.gold : Theme.text)
            if !sub.isEmpty { Text("· \(sub)").foregroundStyle(Theme.mute).font(.system(size: 14)).lineLimit(1) }
            Spacer()
            Text(right).font(Theme.mono(12))
        }
        .padding(.vertical, 8)
    }

    private var fill: Color {
        switch state {
        case .done: return Theme.gold
        case .out: return Theme.loss
        default: return Theme.night
        }
    }

    private var stroke: Color {
        switch state {
        case .done: return Theme.gold
        case .out: return Theme.loss
        case .now: return Theme.gold
        case .pending: return Color(hex: "#4A3A10")
        }
    }
}
