import SwiftUI

struct LoadTarget: Identifiable {
    let id = UUID()
    let day: Int
    let entry: Entry?
}

struct HoyView: View {
    @EnvironmentObject var store: AppStore
    @State private var loading: LoadTarget?
    @State private var showSettings = false
    @State private var confirmComodin = false
    private static var demoSheetShown = false

    var body: some View {
        let match = store.todayMatch
        let copa = match?.isCopa ?? false
        ZStack {
            Theme.background(copa: copa)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    header
                    if store.today < 0 {
                        countdown
                    } else if store.isRest(store.today) {
                        restCard(copa: copa)
                    } else if let m = match {
                        matchSection(m)
                    }
                    if let err = store.errorText {
                        Text(err).font(.system(size: 13)).foregroundStyle(Theme.mute).card()
                    }
                    if store.today >= 0 { statusCard(copa: copa) }
                    upcomingCard(copa: copa)
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 24)
            }
            .refreshable { await store.refresh() }
        }
        .foregroundStyle(Theme.text)
        .onAppear {
            guard AppStore.isDemo, !HoyView.demoSheetShown else { return }
            HoyView.demoSheetShown = true
            switch UserDefaults.standard.string(forKey: "sheet") {
            case "load": loading = LoadTarget(day: store.today, entry: nil)
            case "settings": showSettings = true
            default: break
            }
        }
        .sheet(item: $loading) { t in
            LoadSheet(day: t.day, entry: t.entry).presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .confirmationDialog("¿Usar el comodín de este mes?", isPresented: $confirmComodin, titleVisibility: .visible) {
            Button("Usar comodín hoy") { store.useComodin() }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Hoy no se juega y no cuenta como derrota. Hay uno por mes para los dos.")
        }
    }

    // MARK: Partes

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text("HOY").font(Theme.display(32))
                Text(DayFormat.capitalized(DayFormat.long.string(from: store.now))).foregroundStyle(Theme.mute)
            }
            Spacer()
            Button { showSettings = true } label: {
                Image(systemName: "gearshape").frame(width: 36, height: 36).background(Theme.card2).clipShape(Circle())
            }
            .accessibilityLabel("Ajustes")
            HStack(spacing: 7) {
                Text(String(store.name(store.me).prefix(1)).uppercased())
                    .font(.system(size: 12, weight: .heavy))
                    .frame(width: 24, height: 24).background(Theme.gold).foregroundStyle(Theme.goldInk).clipShape(Circle())
                Text(store.name(store.me)).font(.system(size: 13, weight: .semibold))
            }
            .padding(.leading, 5).padding(.trailing, 10).padding(.vertical, 5)
            .background(Theme.card2).clipShape(Capsule())
        }
        .padding(.top, 8)
    }

    private var countdown: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                CrestView(team: store.club, size: 44)
                VStack(alignment: .leading) {
                    Text(store.clubName).font(Theme.display(26))
                    Text("Arranca el \(DayFormat.long.string(from: store.startDate ?? Date()))").foregroundStyle(Theme.mute)
                }
            }
            if store.guestJoined {
                Text("\(store.name(.owner)) y \(store.name(.guest)) ya están en el equipo.").foregroundStyle(Theme.mute)
            } else {
                Text("Todavía falta que se una el otro jugador.").foregroundStyle(Theme.mute)
                if store.me == .owner { InviteButton() }
            }
        }
        .card()
    }

    private func restCard(copa: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("DÍA DE DESCANSO").font(Theme.display(24))
            Text("Hoy se usó el comodín: no se juega y no cuenta como derrota. El partido pasa al próximo día.")
                .foregroundStyle(Theme.mute)
        }
        .card(copa: copa)
    }

    @ViewBuilder
    private func matchSection(_ m: Match) -> some View {
        let d = store.today
        let inp = store.input(d)
        let g = inp.clubGoals
        HStack {
            Chip(text: m.label, copa: m.isCopa)
            if m.isClassic { Chip(text: "Clásico", copa: true) }
        }
        scoreCard(m, goals: g)
        playersCard(inp, copa: m.isCopa, day: d)
        scenarioCard(m, inp, copa: m.isCopa)
        if store.canEdit(d) {
            PrimaryButton(title: "Cargar push-ups") { loading = LoadTarget(day: d, entry: nil) }
        }
        myEntries(day: d, copa: m.isCopa, title: "Lo que cargaste hoy")
        yesterdayCard(copa: m.isCopa)
        if store.comodinAvailable && store.canEdit(d) {
            Button { confirmComodin = true } label: {
                Text("¿Enfermo o de viaje? Usar el comodín del mes").font(.system(size: 13)).underline()
            }
            .foregroundStyle(Theme.mute)
            .frame(maxWidth: .infinity)
        }
    }

    private func scoreCard(_ m: Match, goals g: Int) -> some View {
        VStack(spacing: 12) {
            HStack {
                Badge(text: g == 2 ? "GANADO" : "EN JUEGO", color: g == 2 ? Theme.win : Theme.loss)
                Text("cierra a las 00:00").font(.system(size: 11)).foregroundStyle(Theme.mute)
                Spacer()
                Text(m.home ? "Local" : "Visitante").font(.system(size: 11)).foregroundStyle(Theme.mute)
            }
            HStack {
                TeamColumn(team: store.club)
                Text("\(g)–0").font(Theme.mono(46)).monospacedDigit()
                TeamColumn(team: m.opponent)
            }
            if m.leg == 2, let f = m.firstLeg {
                HStack(spacing: 14) {
                    Text("Ida \(f[0])–\(f[1])").foregroundStyle(Theme.mute)
                    Text("Global \(f[0] + g)–\(f[1])").foregroundStyle(Theme.gold)
                }
                .font(Theme.mono(12))
            }
        }
        .card(copa: m.isCopa)
    }

    private func playersCard(_ inp: DayInput, copa: Bool, day: Int) -> some View {
        VStack(spacing: 10) {
            ForEach([Role.owner, Role.guest]) { r in
                let v = inp.count(r), t = inp.target(r), ok = v >= t
                VStack(spacing: 6) {
                    HStack {
                        Text(store.name(r)).font(.system(size: 15, weight: .bold))
                        if r == store.me { Text("VOS").font(Theme.mono(10)).foregroundStyle(Theme.gold) }
                        if let next = store.member(r)?.pendingTarget(after: day) {
                            Text("· desde mañana \(next.value)").font(.system(size: 11)).foregroundStyle(Theme.mute)
                        }
                        Spacer()
                        Text("\(v)").font(Theme.mono(15)).foregroundColor(ok ? Theme.win : Theme.text)
                        + Text("/\(t)").font(Theme.mono(15)).foregroundColor(Theme.mute)
                        + Text(ok ? " · gol" : "").font(Theme.mono(15)).foregroundColor(Theme.win)
                    }
                    ProgressLine(value: Double(v) / Double(max(t, 1)), color: ok ? Theme.win : Theme.gold)
                }
            }
        }
        .card(copa: copa)
    }

    private func scenarioCard(_ m: Match, _ inp: DayInput, copa: Bool) -> some View {
        let me = store.me, other = me.other
        var lines: [(String, String)] = []
        if inp.done(me) && inp.done(other) {
            lines = [("Resultado", "Ganado · " + Season.scenario(m, goals: 2, input: inp))]
        } else if inp.done(me) {
            lines = [("Si \(store.name(other)) completa", Season.scenario(m, goals: 2, input: inp)),
                     ("Si no", Season.scenario(m, goals: 1, input: inp))]
        } else if inp.done(other) {
            lines = [("Si completás", Season.scenario(m, goals: 2, input: inp)),
                     ("Si no", Season.scenario(m, goals: 1, input: inp))]
        } else {
            lines = [("Completan los dos", Season.scenario(m, goals: 2, input: inp)),
                     ("Completa uno", Season.scenario(m, goals: 1, input: inp)),
                     ("Ninguno", Season.scenario(m, goals: 0, input: inp))]
        }
        return VStack(spacing: 7) {
            ForEach(lines.indices, id: \.self) { i in
                HStack(alignment: .top) {
                    Text(lines[i].0).foregroundStyle(Theme.mute)
                    Spacer()
                    Text(lines[i].1).font(.system(size: 14, weight: .semibold)).multilineTextAlignment(.trailing)
                }
                .font(.system(size: 14))
            }
        }
        .card(copa: copa)
    }

    private func myEntries(day: Int, copa: Bool, title: String) -> some View {
        let list = store.entries(store.me, day)
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(title).font(.system(size: 15, weight: .bold))
                Spacer()
                Text("\(store.total(store.me, day))").font(Theme.mono(15))
            }
            .padding(.bottom, 6)
            if list.isEmpty {
                Text("Todavía no cargaste nada.").foregroundStyle(Theme.mute).font(.system(size: 14))
            }
            ForEach(list) { e in
                Button {
                    if store.canEdit(day) { loading = LoadTarget(day: day, entry: e) }
                } label: {
                    HStack {
                        Text(DayFormat.time.string(from: e.createdAt)).font(Theme.mono(13)).foregroundStyle(Theme.mute).frame(width: 54, alignment: .leading)
                        Text("\(e.count)").font(Theme.mono(15)) + Text(" push-ups").font(.system(size: 14))
                        Spacer()
                        if store.canEdit(day) {
                            Text("Editar").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.gold)
                                .padding(.horizontal, 10).padding(.vertical, 4).background(Theme.card2).clipShape(Capsule())
                        }
                    }
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Divider().overlay(Theme.rule)
            }
        }
        .card(copa: copa)
    }

    @ViewBuilder
    private func yesterdayCard(copa: Bool) -> some View {
        let y = store.today - 1
        if y >= 0 && store.canEdit(y) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Hasta las 10:00 podés corregir lo de ayer").font(.system(size: 15, weight: .bold))
                Text("Ayer cargaste \(store.total(store.me, y)) de \(store.target(store.me, y)).").foregroundStyle(Theme.mute).font(.system(size: 14))
                SecondaryButton(title: "Cargar en ayer") { loading = LoadTarget(day: y, entry: nil) }
                if !store.entries(store.me, y).isEmpty {
                    myEntries(day: y, copa: copa, title: "Lo que cargaste ayer")
                }
            }
            .card(copa: copa)
        }
    }

    private func statusCard(copa: Bool) -> some View {
        let s = store.season
        var liga = "–", cup = "–"
        if let s {
            switch s.liga.phase {
            case .regular:
                liga = "\(s.liga.table.position(store.club))° · \(s.liga.table.row(store.club).pts) pts"
            case .playoffs:
                liga = (s.liga.playoff?.alive ?? false) ? "Playoffs · \(s.liga.playoff?.round.name ?? "")" : "Afuera de los playoffs"
            case .waiting:
                liga = "Nuevo torneo el lunes"
            }
            if s.copa.finished {
                cup = s.copa.champion ? "Campeón" : "Próxima edición: \(DayFormat.short.string(from: store.date(of: s.copa.nextStart)))"
            } else if store.today < s.copa.start {
                cup = "Arranca el \(DayFormat.short.string(from: store.date(of: s.copa.start)))"
            } else {
                cup = s.copa.stage < 6 ? "Fase de grupos" : (CopaState.roundNames[CopaState.roundKey(s.copa.stage)] ?? "")
            }
        }
        return VStack(spacing: 6) {
            HStack { Text("Cómo vienen").font(.system(size: 15, weight: .bold)); Spacer() }
            row("Liga", liga)
            row("Libertadores", cup)
            row("Invicto", "\(s?.unbeaten ?? 0) días")
        }
        .card(copa: copa)
    }

    private func row(_ a: String, _ b: String) -> some View {
        HStack { Text(a).foregroundStyle(Theme.mute); Spacer(); Text(b) }.font(.system(size: 14))
    }

    private func upcomingCard(copa: Bool) -> some View {
        let start = max(store.today, -1)
        let items: [(day: Int, match: Match)] = {
            guard let s = store.season else { return [] }
            if store.today < 0 {
                return (0..<3).map { d -> (day: Int, match: Match) in (day: d, match: s.preview(d)) }
            }
            return s.upcoming(after: start, count: 3, today: store.input(store.today))
        }()
        return VStack(alignment: .leading, spacing: 0) {
            Text("Próximos días").font(.system(size: 15, weight: .bold)).padding(.bottom, 6)
            ForEach(items, id: \.day) { it in
                HStack(spacing: 8) {
                    Text(DayFormat.capitalized(DayFormat.short.string(from: store.date(of: it.day))))
                        .font(.system(size: 12)).foregroundStyle(Theme.mute).frame(width: 52, alignment: .leading)
                    Text(it.match.isCopa ? "COPA" : (it.match.comp == .friendly ? "AMIST." : "LIGA"))
                        .font(Theme.mono(9))
                        .frame(width: 46).padding(.vertical, 2)
                        .background(it.match.isCopa ? Color(hex: "#3A2A05") : Theme.card2)
                        .foregroundStyle(it.match.isCopa ? Theme.gold : Color(hex: "#AFC4F5"))
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                    CrestView(team: it.match.opponent, size: 16)
                    Text(it.match.isClassic ? "Clásico" : Teams.name(it.match.opponent))
                        .font(.system(size: 14, weight: it.match.isClassic ? .bold : .regular))
                        .foregroundStyle(it.match.isClassic ? Theme.gold : Theme.text)
                        .lineLimit(1)
                    Spacer()
                    Text(it.match.short).font(.system(size: 11)).foregroundStyle(Theme.mute).lineLimit(1)
                }
                .padding(.vertical, 7)
            }
        }
        .card(copa: copa)
    }
}

struct TeamColumn: View {
    let team: String
    var body: some View {
        VStack(spacing: 6) {
            CrestView(team: team, size: 46)
            Text(Teams.name(team)).font(.system(size: 14, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }
}

struct InviteButton: View {
    @EnvironmentObject var store: AppStore
    @State private var url: URL?
    @State private var failed = false
    var body: some View {
        Group {
            if failed {
                Text("No se pudo traer el link de invitación. Revisá la conexión y volvé a entrar.")
                    .font(.system(size: 13)).foregroundStyle(Theme.mute)
            } else if let url {
                ShareLink(item: url, message: Text("Sumate a nuestro equipo en Club de las 100:")) {
                    Text("Mandar la invitación de nuevo").font(.system(size: 15, weight: .semibold))
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                        .background(Theme.card2).clipShape(RoundedRectangle(cornerRadius: 12))
                }
            } else {
                ProgressView().tint(Theme.gold)
            }
        }
        .task {
            url = await store.shareURL()
            failed = url == nil
        }
    }
}
