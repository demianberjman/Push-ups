import SwiftUI

struct LigaView: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        ZStack {
            Theme.background(copa: false)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let s = store.season {
                        header(s)
                        if let po = s.liga.playoff { playoffCard(po, phase: s.liga.phase) }
                        tableCard(s)
                        Text("Los partidos entre los otros equipos se simulan según la fuerza de cada uno. El de \(store.clubName) depende solo de ustedes.")
                            .font(.system(size: 12)).foregroundStyle(Theme.mute)
                    }
                }
                .padding(14)
            }
        }
        .foregroundStyle(Theme.text)
    }

    private func header(_ s: Season) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text("LIGA").font(Theme.display(32))
            Spacer()
            Group {
                switch s.liga.phase {
                case .regular: Text("Torneo \(s.liga.torneo) · Fecha \(s.liga.fecha + 1) de \(LigaState.fechas)")
                case .playoffs: Text("Torneo \(s.liga.torneo) · Playoffs")
                case .waiting: Text("Nuevo torneo el \(DayFormat.short.string(from: store.date(of: s.liga.nextStart)))")
                }
            }
            .foregroundStyle(Theme.mute)
        }
        .padding(.top, 8)
    }

    private func playoffCard(_ po: Playoff, phase: LigaPhase) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Playoffs").font(.system(size: 15, weight: .bold))
            if let champ = po.champion {
                HStack { Text("Campeón").foregroundStyle(Theme.mute); Spacer(); CrestView(team: champ, size: 18); Text(Teams.name(champ)).foregroundStyle(Theme.gold).bold() }
            } else {
                Text(po.round.name).foregroundStyle(Theme.mute).font(.system(size: 13))
                ForEach(po.pairs.indices, id: \.self) { i in
                    let p = po.pairs[i]
                    HStack(spacing: 8) {
                        CrestView(team: p[0], size: 16); Text(Teams.name(p[0]))
                        Text("vs").foregroundStyle(Theme.mute)
                        CrestView(team: p[1], size: 16); Text(Teams.name(p[1]))
                    }
                    .font(.system(size: 14, weight: p.contains(store.club) ? .bold : .regular))
                }
                if !po.alive {
                    Text("\(store.clubName) quedó afuera. Hasta el próximo torneo, los días de Liga son amistosos.")
                        .font(.system(size: 12)).foregroundStyle(Theme.mute)
                }
            }
        }
        .card()
    }

    private func tableCard(_ s: Season) -> some View {
        let order = s.liga.table.sorted()
        return VStack(spacing: 0) {
            TableHeader(title: "Equipo")
            ForEach(Array(order.enumerated()), id: \.element) { i, id in
                if i == 8 {
                    Text("ARRIBA: JUEGAN LOS PLAYOFFS").font(Theme.mono(9)).foregroundStyle(Theme.mute)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 5)
                }
                TableLine(pos: i + 1, team: id, row: s.liga.table.row(id), highlight: id == store.club)
            }
        }
        .card()
    }
}

struct TableHeader: View {
    let title: String
    var body: some View {
        HStack(spacing: 6) {
            Text("#").frame(width: 22, alignment: .leading)
            Text(title)
            Spacer()
            Text("PJ").frame(width: 28, alignment: .trailing)
            Text("DG").frame(width: 34, alignment: .trailing)
            Text("PTS").frame(width: 34, alignment: .trailing)
        }
        .font(Theme.mono(10))
        .foregroundStyle(Theme.mute)
        .padding(.bottom, 6)
    }
}

struct TableLine: View {
    let pos: Int
    let team: String
    let row: TableRow
    let highlight: Bool
    var body: some View {
        HStack(spacing: 6) {
            Text("\(pos)").font(Theme.mono(12)).foregroundStyle(highlight ? Theme.gold : Theme.mute).frame(width: 22, alignment: .leading)
            CrestView(team: team, size: 16)
            Text(Teams.name(team)).font(.system(size: 14, weight: highlight ? .bold : .regular)).lineLimit(1)
            Spacer()
            Text("\(row.pj)").frame(width: 28, alignment: .trailing)
            Text(row.dg > 0 ? "+\(row.dg)" : "\(row.dg)").frame(width: 34, alignment: .trailing)
            Text("\(row.pts)").foregroundStyle(highlight ? Theme.gold : Theme.text).frame(width: 34, alignment: .trailing)
        }
        .font(Theme.mono(12))
        .padding(.vertical, 6)
        .padding(.horizontal, highlight ? 6 : 0)
        .background(highlight ? Theme.gold.opacity(0.15) : .clear)
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}
