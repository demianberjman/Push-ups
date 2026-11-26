import SwiftUI

/// Resultado final del día anterior, cuando ya quedó cerrado.
struct ResultView: View {
    @EnvironmentObject var store: AppStore
    let item: ResultItem

    var body: some View {
        let rec = item.record
        let copa = (rec.match?.isCopa ?? false) || rec.title != nil
        let verdict: (String, Color) = {
            switch rec.outcome {
            case .win: return ("GANARON", Theme.win)
            case .draw: return ("EMPATARON", Theme.draw)
            case .loss: return ("PERDIERON", Theme.loss)
            case .rest: return ("DESCANSO", Theme.draw)
            }
        }()
        ZStack {
            Theme.background(copa: copa)
            ScrollView {
                VStack(spacing: 16) {
                    HStack {
                        Chip(text: rec.match?.label ?? "Descanso", copa: copa)
                        Spacer()
                        Badge(text: verdict.0, color: verdict.1)
                    }
                    if let t = rec.title {
                        Text(t == .copa ? "¡CAMPEONES DE AMÉRICA!" : "¡CAMPEONES DE LA LIGA!")
                            .font(Theme.display(34)).foregroundStyle(Theme.gold).multilineTextAlignment(.center)
                    }
                    Text("Final · \(DayFormat.capitalized(DayFormat.long.string(from: store.date(of: rec.day))))")
                        .foregroundStyle(Theme.mute)
                    if let m = rec.match {
                        HStack {
                            TeamColumn(team: store.club)
                            Text("\(rec.goalsFor)–\(rec.goalsAgainst)").font(Theme.mono(50))
                            TeamColumn(team: m.opponent)
                        }
                    }
                    VStack(spacing: 6) {
                        line(.owner, rec.input)
                        line(.guest, rec.input)
                    }
                    .card(copa: copa)
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(rec.lines, id: \.self) { Text($0) }
                        Text("Invicto: \(rec.unbeaten) \(rec.unbeaten == 1 ? "día" : "días").").foregroundStyle(Theme.mute)
                    }
                    .font(.system(size: 15))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    PrimaryButton(title: "Ir a hoy") { store.markResultSeen(item.id) }
                }
                .padding(20)
            }
        }
        .foregroundStyle(Theme.text)
        .onDisappear { store.markResultSeen(item.id) }
    }

    private func line(_ r: Role, _ inp: DayInput) -> some View {
        HStack {
            Text(store.name(r)).foregroundStyle(Theme.mute)
            Spacer()
            Text("\(inp.count(r))/\(inp.target(r))" + (inp.done(r) ? " · gol" : "")).font(Theme.mono(14))
        }
    }
}
