import Foundation

// MARK: - Tipos básicos

enum Role: String, Codable, CaseIterable, Identifiable {
    case owner, guest
    var id: String { rawValue }
    var other: Role { self == .owner ? .guest : .owner }
}

/// Lo que hizo cada uno en un día, más los objetivos vigentes ese día.
struct DayInput: Equatable {
    var owner: Int
    var guest: Int
    var ownerTarget: Int
    var guestTarget: Int
    var rest: Bool = false

    func count(_ r: Role) -> Int { r == .owner ? owner : guest }
    func target(_ r: Role) -> Int { r == .owner ? ownerTarget : guestTarget }
    func done(_ r: Role) -> Bool { count(r) >= target(r) }

    /// Mínimo entre los dos para ganar por penales: 75% de la suma de objetivos.
    var penaltyNeed: Int { Int((Double(ownerTarget + guestTarget) * 0.75).rounded(.up)) }
    var penaltyCount: Int { min(owner, ownerTarget) + min(guest, guestTarget) }
    var clubGoals: Int { (done(.owner) ? 1 : 0) + (done(.guest) ? 1 : 0) }
}

enum Competition: String, Codable {
    case liga, ligaPlayoff, copaGroup, copaKnockout, copaFinal, friendly
}

struct Match {
    var comp: Competition
    var opponent: String
    var home: Bool
    var label: String
    var short: String
    var leg: Int? = nil
    var firstLeg: [Int]? = nil
    var winText: String? = nil
    var isClassic: Bool = false

    var isCopa: Bool { comp == .copaGroup || comp == .copaKnockout || comp == .copaFinal }
    var isKnockout: Bool { comp == .ligaPlayoff || comp == .copaKnockout || comp == .copaFinal }
}

enum Outcome { case win, draw, loss, rest }

enum Title { case liga, copa }

struct DayRecord {
    var day: Int
    var match: Match?
    var input: DayInput
    var goalsFor: Int
    var goalsAgainst: Int
    var outcome: Outcome
    var lines: [String]
    var title: Title?
    var unbeaten: Int
}

struct TableRow: Codable, Equatable {
    var pj = 0, g = 0, e = 0, p = 0, gf = 0, gc = 0, pts = 0
    var dg: Int { gf - gc }
}

struct Standings {
    private(set) var rows: [String: TableRow] = [:]

    init(_ ids: [String]) {
        for id in ids { rows[id] = TableRow() }
    }

    mutating func add(_ a: String, _ b: String, _ x: Int, _ y: Int) {
        var ra = rows[a] ?? TableRow()
        var rb = rows[b] ?? TableRow()
        ra.pj += 1; rb.pj += 1
        ra.gf += x; ra.gc += y
        rb.gf += y; rb.gc += x
        if x > y { ra.g += 1; rb.p += 1; ra.pts += 3 }
        else if x < y { rb.g += 1; ra.p += 1; rb.pts += 3 }
        else { ra.e += 1; rb.e += 1; ra.pts += 1; rb.pts += 1 }
        rows[a] = ra; rows[b] = rb
    }

    func sorted() -> [String] {
        rows.keys.sorted { a, b in
            let x = rows[a]!, y = rows[b]!
            if x.pts != y.pts { return x.pts > y.pts }
            if x.dg != y.dg { return x.dg > y.dg }
            if x.gf != y.gf { return x.gf > y.gf }
            return Teams.name(a) < Teams.name(b)
        }
    }

    func position(_ id: String) -> Int { (sorted().firstIndex(of: id) ?? 0) + 1 }
    func row(_ id: String) -> TableRow { rows[id] ?? TableRow() }
}

// MARK: - Liga

enum LigaPhase { case regular, playoffs, waiting }

enum PlayoffRound: Int, CaseIterable {
    case quarter = 0, semi, final
    var name: String { ["Cuartos de final", "Semifinal", "Final"][rawValue] }
}

struct Playoff {
    var round: PlayoffRound = .quarter
    var pairs: [[String]]
    var alive: Bool
    var opponent: String?
    var winners: [PlayoffRound: [String]] = [:]
    var champion: String?
}

struct LigaState {
    static let fechas = 16
    var torneo: Int
    var table: Standings
    var fixture: [[[String]]]
    var fecha = 0
    var phase: LigaPhase = .regular
    var playoff: Playoff?
    var nextStart = 0

    init(torneo: Int, club: String) {
        self.torneo = torneo
        table = Standings(Teams.ligaIds)
        fixture = LigaState.makeFixture(torneo: torneo, club: club)
    }

    /// Todos contra todos (método del círculo). Se usan 16 fechas y el clásico va en la fecha 15.
    static func makeFixture(torneo: Int, club: String) -> [[[String]]] {
        var arr = Sim.shuffled(Teams.ligaIds, seed: "torneo-\(torneo)")
        let n = arr.count
        var rounds: [[[String]]] = []
        for r in 0..<(n - 1) {
            var pairs: [[String]] = []
            for i in 0..<(n / 2) {
                var a = arr[i], b = arr[n - 1 - i]
                if (r + i) % 2 == 1 { swap(&a, &b) }
                pairs.append([a, b])
            }
            rounds.append(pairs)
            let last = arr.removeLast()
            arr.insert(last, at: 1)
        }
        if let rival = Teams.classic(of: club),
           let k = rounds.firstIndex(where: { $0.contains(where: { $0.contains(club) && $0.contains(rival) }) }) {
            let classicRound = rounds[k]
            var others = rounds
            others.remove(at: k)
            var out = Array(others.prefix(fechas - 2))
            out.append(classicRound)
            out.append(others[fechas - 2])
            return out
        }
        return Array(rounds.prefix(fechas))
    }
}

// MARK: - Libertadores

struct KnockoutLog {
    var first: [Int]?
    var second: [Int]?
    var global: [Int]?
    var won: Bool?
}

struct CopaState {
    /// Fechas de grupo: el club siempre es el índice 0 y su partido va primero.
    static let groupPairs: [[(Int, Int)]] = [
        [(0, 1), (2, 3)], [(2, 0), (3, 1)], [(0, 3), (1, 2)],
        [(3, 0), (2, 1)], [(1, 0), (3, 2)], [(0, 2), (1, 3)],
    ]
    static let roundNames = ["o": "Octavos", "q": "Cuartos", "s": "Semifinal", "f": "Final"]

    var edition: Int
    var start: Int
    var group: [String]
    var table: Standings
    var bracket: [String]
    /// 0-5 grupos, 6-7 octavos, 8-9 cuartos, 10-11 semis, 12 final, 13 terminada.
    var stage = 0
    var alive = true
    var finished = false
    var champion = false
    var firstLeg: [Int]?
    var winners: [String: [String]] = [:]
    var opp: [String: String] = [:]
    var log: [String: KnockoutLog] = [:]
    var eliminatedIn: String?
    var nextStart = 0

    init(edition: Int, start: Int, club: String) {
        self.edition = edition
        self.start = start
        // Como en la Copa real, en el grupo no hay otros equipos argentinos; recién aparecen en los cruces.
        let foreign = Sim.shuffled(Teams.foreign.map { $0.id }, seed: "copa-\(edition)")
        group = [club] + Array(foreign[0..<3])
        table = Standings(group)
        let rest = Sim.shuffled(Array(foreign[3...]) + Teams.argentineCopa.filter { $0 != club }, seed: "copa-\(edition)-llave")
        bracket = [club] + Array(rest[0..<15])
        opp["o"] = bracket[1]
    }

    static func roundKey(_ stage: Int) -> String {
        switch stage {
        case 6, 7: return "o"
        case 8, 9: return "q"
        case 10, 11: return "s"
        default: return "f"
        }
    }

    func pairs(for round: String) -> [[String]] {
        let src: [String]
        switch round {
        case "o": src = bracket
        case "q": src = winners["o"] ?? []
        case "s": src = winners["q"] ?? []
        default: src = winners["s"] ?? []
        }
        return stride(from: 0, to: src.count - 1, by: 2).map { [src[$0], src[$0 + 1]] }
    }
}

struct Titles { var liga = 0; var copa = 0 }

// MARK: - Temporada

/// Reconstruye todo el juego (Liga y Copa) día por día a partir de lo que cargaron.
/// Es determinístico: con los mismos datos da el mismo resultado en los dos iPhone.
struct Season {
    let club: String
    /// Día de la semana del día 0, como `Calendar` (1 = domingo … 7 = sábado).
    let weekday0: Int

    var liga: LigaState
    var copa: CopaState
    var history: [DayRecord] = []
    var unbeaten = 0
    var bestUnbeaten = 0
    var titles = Titles()
    /// Actas calculadas en esta reconstrucción para días que no tenían una guardada.
    var newActas: [Int: [String: SimResult]] = [:]

    private var acta: [String: SimResult] = [:]
    private var stored: [String: SimResult]?

    init(club: String, weekday0: Int) {
        self.club = club
        self.weekday0 = weekday0
        liga = LigaState(torneo: 1, club: club)
        let tuesday = Season.firstWeekday(3, onOrAfter: 0, weekday0: weekday0)
        copa = CopaState(edition: 1, start: tuesday, club: club)
    }

    static func build(club: String, weekday0: Int, days: [DayInput], actas: [Int: [String: SimResult]]) -> Season {
        var s = Season(club: club, weekday0: weekday0)
        for (d, input) in days.enumerated() {
            s.play(d, input, stored: actas[d])
        }
        return s
    }

    // MARK: Calendario

    static func weekday(_ d: Int, weekday0: Int) -> Int { ((weekday0 - 1 + d) % 7 + 7) % 7 + 1 }
    func weekday(_ d: Int) -> Int { Season.weekday(d, weekday0: weekday0) }

    static func firstWeekday(_ wd: Int, onOrAfter d: Int, weekday0: Int) -> Int {
        var x = d
        while weekday(x, weekday0: weekday0) != wd { x += 1 }
        return x
    }

    func isCopaDay(_ d: Int) -> Bool {
        guard !copa.finished, copa.alive, d >= copa.start else { return false }
        let wd = weekday(d)
        if copa.stage < 12 { return wd == 3 || wd == 5 }   // martes y jueves
        return copa.stage == 12 && wd == 7                  // la final, un sábado
    }

    mutating func prepare(_ d: Int) {
        if copa.finished && d >= copa.nextStart {
            copa = CopaState(edition: copa.edition + 1, start: copa.nextStart, club: club)
        }
        if liga.phase == .waiting && d >= liga.nextStart && !isCopaDay(d) {
            liga = LigaState(torneo: liga.torneo + 1, club: club)
        }
    }

    // MARK: Partido del día

    func match(for d: Int) -> Match {
        let classic = Teams.classic(of: club)
        if isCopaDay(d) {
            let st = copa.stage
            if st < 6 {
                let (i, j) = CopaState.groupPairs[st][0]
                let rival = copa.group[i == 0 ? j : i]
                return Match(comp: .copaGroup, opponent: rival, home: i == 0,
                             label: "Libertadores · Grupo · Fecha \(st + 1)", short: "Grupo · fecha \(st + 1)",
                             isClassic: rival == classic)
            }
            if st == 12 {
                let rival = copa.opp["f"] ?? ""
                return Match(comp: .copaFinal, opponent: rival, home: false,
                             label: "Libertadores · Final", short: "Final",
                             winText: "campeones de América", isClassic: rival == classic)
            }
            let r = CopaState.roundKey(st)
            let leg = st % 2 == 0 ? 1 : 2
            let rival = copa.opp[r] ?? ""
            let name = CopaState.roundNames[r] ?? ""
            let win = ["o": "pasan a cuartos", "q": "pasan a la semi", "s": "pasan a la final"][r]
            return Match(comp: .copaKnockout, opponent: rival, home: leg == 2,
                         label: "Libertadores · \(name) · \(leg == 1 ? "ida" : "vuelta")",
                         short: "\(name) · \(leg == 1 ? "ida" : "vuelta")",
                         leg: leg, firstLeg: leg == 2 ? copa.firstLeg : nil, winText: win,
                         isClassic: rival == classic)
        }
        switch liga.phase {
        case .regular:
            let pair = liga.fixture[liga.fecha].first { $0.contains(club) } ?? [club, club]
            let rival = pair[0] == club ? pair[1] : pair[0]
            return Match(comp: .liga, opponent: rival, home: pair[0] == club,
                         label: "Liga · Fecha \(liga.fecha + 1) de \(LigaState.fechas)",
                         short: "Fecha \(liga.fecha + 1)", isClassic: rival == classic)
        case .playoffs:
            if let po = liga.playoff, po.alive, let rival = po.opponent {
                let win = ["pasan a la semi", "pasan a la final", "campeones de la Liga"][po.round.rawValue]
                return Match(comp: .ligaPlayoff, opponent: rival, home: true,
                             label: "Liga · \(po.round.name)", short: po.round.name,
                             winText: win, isClassic: rival == classic)
            }
            fallthrough
        case .waiting:
            let pool = Teams.ligaIds.filter { $0 != club }
            let rival = pool[(d * 11) % pool.count]
            return Match(comp: .friendly, opponent: rival, home: true, label: "Amistoso", short: "Amistoso")
        }
    }

    /// El partido de un día que todavía no se jugó (por ejemplo, hoy).
    func preview(_ d: Int) -> Match {
        var c = self
        c.prepare(d)
        return c.match(for: d)
    }

    /// Próximos partidos, suponiendo que ganan hasta entonces.
    func upcoming(after d: Int, count: Int, today: DayInput) -> [(day: Int, match: Match)] {
        var c = self
        var out: [(day: Int, match: Match)] = []
        var assume = today
        assume.owner = assume.ownerTarget
        assume.guest = assume.guestTarget
        assume.rest = false
        for x in d...(d + count) {
            c.prepare(x)
            let m = c.match(for: x)
            if x > d { out.append((x, m)) }
            c.play(x, assume, stored: nil)
        }
        return out
    }

    // MARK: Simulaciones con acta

    private mutating func simMatch(_ key: String, _ a: String, _ b: String) -> (Int, Int) {
        if let s = stored?[key] {
            acta[key] = s
            return (s.home, s.away)
        }
        let (x, y) = Sim.match(a, b, seed: key)
        acta[key] = SimResult(home: x, away: y, winner: nil)
        return (x, y)
    }

    private mutating func simWinner(_ key: String, _ a: String, _ b: String, tie: Bool) -> String {
        if let s = stored?[key], let w = s.winner {
            acta[key] = s
            return w
        }
        let r = tie ? Sim.tie(a, b, seed: key) : Sim.single(a, b, seed: key)
        acta[key] = r
        return r.winner ?? a
    }

    // MARK: Jugar un día

    mutating func play(_ d: Int, _ input: DayInput, stored storedActa: [String: SimResult]?) {
        prepare(d)
        acta = [:]
        stored = storedActa

        if input.rest {
            history.append(DayRecord(day: d, match: nil, input: input, goalsFor: 0, goalsAgainst: 0,
                                     outcome: .rest, lines: ["Día de descanso: se usó el comodín."],
                                     title: nil, unbeaten: unbeaten))
            if storedActa == nil { newActas[d] = [:] }
            return
        }

        let m = match(for: d)
        var gf = input.clubGoals
        var gc = 2 - gf
        var penWon = input.penaltyCount >= input.penaltyNeed
        var penDetail = " Llegaron a \(input.penaltyCount) entre los dos (necesitaban \(input.penaltyNeed))."
        if let c = storedActa?["club"] {
            gf = c.home
            gc = c.away
            penWon = c.winner == club
            penDetail = ""
        }
        acta["club"] = SimResult(home: gf, away: gc, winner: penWon ? club : m.opponent)
        var lines: [String] = []
        var title: Title?

        switch m.comp {
        case .liga:
            playFecha(gf, gc, &lines)
        case .ligaPlayoff:
            let won = gf > gc || (gf == gc && penWon)
            if gf == gc { lines.append((penWon ? "Ganan por penales." : "Pierden por penales.") + penDetail) }
            let wasFinal = liga.playoff?.round == .final
            playPlayoffRound(clubWon: won, d, &lines)
            if !won { lines.append("Quedaron afuera de los playoffs. Hasta el próximo torneo, los días de Liga son amistosos.") }
            if won && wasFinal { lines.insert("¡Campeones de la Liga!", at: 0); title = .liga }
        case .copaGroup:
            playGroup(gf, gc, d, &lines)
        case .copaKnockout:
            playKnockout(m, gf, gc, penWon, penDetail, d, &lines)
        case .copaFinal:
            let won = gf > gc || (gf == gc && penWon)
            if gf == gc { lines.append((penWon ? "Ganan por penales." : "Pierden por penales.") + penDetail) }
            var lg = KnockoutLog()
            lg.first = [gf, gc]; lg.won = won
            copa.log["f"] = lg
            if won {
                copa.champion = true
                titles.copa += 1
                title = .copa
                lines.insert("¡Campeones de la Libertadores!", at: 0)
            } else {
                copa.eliminatedIn = "la final"
                lines.append("Subcampeones de América.")
            }
            finishCopa(d)
        case .friendly:
            lines.append("Amistoso: no suma para ninguna tabla, pero cuenta para el invicto.")
            if liga.phase == .playoffs, let po = liga.playoff, !po.alive {
                playPlayoffRound(clubWon: nil, d, &lines)
            }
        }

        let outcome: Outcome = gf > gc ? .win : (gf == gc ? .draw : .loss)
        unbeaten = outcome == .loss ? 0 : unbeaten + 1
        bestUnbeaten = max(bestUnbeaten, unbeaten)
        history.append(DayRecord(day: d, match: m, input: input, goalsFor: gf, goalsAgainst: gc,
                                 outcome: outcome, lines: lines, title: title, unbeaten: unbeaten))
        if storedActa == nil { newActas[d] = acta }
    }

    private mutating func playFecha(_ gf: Int, _ gc: Int, _ lines: inout [String]) {
        let f = liga.fecha
        for (i, pair) in liga.fixture[f].enumerated() {
            if pair.contains(club) {
                if pair[0] == club { liga.table.add(club, pair[1], gf, gc) } else { liga.table.add(pair[0], club, gc, gf) }
            } else {
                let (x, y) = simMatch("L\(liga.torneo)-\(f)-\(i)", pair[0], pair[1])
                liga.table.add(pair[0], pair[1], x, y)
            }
        }
        liga.fecha += 1
        let pos = liga.table.position(club)
        let pts = gf > gc ? "+3 puntos" : (gf == gc ? "+1 punto" : "Sin puntos")
        lines.append("\(pts). \(Teams.name(club)) \(pos)° con \(liga.table.row(club).pts).")
        if liga.fecha == LigaState.fechas { setupPlayoff(&lines) }
    }

    private mutating func setupPlayoff(_ lines: inout [String]) {
        let s = liga.table.sorted()
        let t = Array(s.prefix(8))
        let pairs = [[t[0], t[7]], [t[3], t[4]], [t[1], t[6]], [t[2], t[5]]]
        let mine = pairs.first { $0.contains(club) }
        let rival = mine.map { $0[0] == club ? $0[1] : $0[0] }
        liga.playoff = Playoff(pairs: pairs, alive: mine != nil, opponent: rival)
        liga.phase = .playoffs
        lines.append("Terminó la fase regular: \(Teams.name(club)) \((s.firstIndex(of: club) ?? 0) + 1)°.")
        if let r = rival { lines.append("Playoffs: cuartos contra \(Teams.name(r)).") } else { lines.append("Quedaron afuera de los playoffs.") }
    }

    private mutating func playPlayoffRound(clubWon: Bool?, _ d: Int, _ lines: inout [String]) {
        guard var po = liga.playoff else { return }
        var w: [String] = []
        for (i, p) in po.pairs.enumerated() {
            if let won = clubWon, p.contains(club) {
                let rival = p[0] == club ? p[1] : p[0]
                w.append(won ? club : rival)
                if !won { po.alive = false }
            } else {
                w.append(simWinner("PO\(liga.torneo)-\(po.round.rawValue)-\(i)", p[0], p[1], tie: false))
            }
        }
        po.winners[po.round] = w
        switch po.round {
        case .quarter:
            po.round = .semi
            po.pairs = [[w[0], w[1]], [w[2], w[3]]]
        case .semi:
            po.round = .final
            po.pairs = [[w[0], w[1]]]
        case .final:
            po.champion = w[0]
            po.alive = false
            if w[0] == club { titles.liga += 1 }
            liga.phase = .waiting
            liga.nextStart = Season.firstWeekday(2, onOrAfter: d + 1, weekday0: weekday0)
            if clubWon == nil { lines.append("Campeón de la Liga: \(Teams.name(w[0])).") }
        }
        if po.alive, let mine = po.pairs.first(where: { $0.contains(club) }) {
            po.opponent = mine[0] == club ? mine[1] : mine[0]
            if clubWon != nil { lines.append("\(po.round.name) contra \(Teams.name(po.opponent!)).") }
        }
        liga.playoff = po
    }

    private mutating func playGroup(_ gf: Int, _ gc: Int, _ d: Int, _ lines: inout [String]) {
        let st = copa.stage
        let (i, j) = CopaState.groupPairs[st][0]
        if i == 0 { copa.table.add(club, copa.group[j], gf, gc) } else { copa.table.add(copa.group[i], club, gc, gf) }
        let (k, l) = CopaState.groupPairs[st][1]
        let (x, y) = simMatch("G\(copa.edition)-\(st)", copa.group[k], copa.group[l])
        copa.table.add(copa.group[k], copa.group[l], x, y)
        copa.stage += 1
        let pos = copa.table.position(club)
        lines.append("\(Teams.name(club)) \(pos)° del grupo con \(copa.table.row(club).pts) puntos.")
        if copa.stage == 6 {
            if pos <= 2 {
                lines.append("Clasificados a octavos como \(pos)° del grupo, contra \(Teams.name(copa.bracket[1])).")
            } else {
                copa.alive = false
                copa.eliminatedIn = "la fase de grupos"
                lines.append("Eliminados en la fase de grupos.")
                finishCopa(d)
            }
        }
    }

    private mutating func playKnockout(_ m: Match, _ gf: Int, _ gc: Int, _ penWon: Bool, _ penDetail: String,
                                       _ d: Int, _ lines: inout [String]) {
        let r = CopaState.roundKey(copa.stage)
        var lg = copa.log[r] ?? KnockoutLog()
        if m.leg == 1 {
            copa.firstLeg = [gf, gc]
            lg.first = [gf, gc]
            copa.log[r] = lg
            copa.stage += 1
            lines.append("Ida \(gf)–\(gc). La vuelta es en dos días.")
            return
        }
        let first = copa.firstLeg ?? [0, 0]
        let a = first[0] + gf, b = first[1] + gc
        let won = a > b || (a == b && penWon)
        lg.second = [gf, gc]; lg.global = [a, b]; lg.won = won
        copa.log[r] = lg
        copa.firstLeg = nil
        lines.append("Global \(a)–\(b).")
        if a == b { lines.append((penWon ? "Ganan por penales." : "Pierden por penales.") + penDetail) }

        let pairs = copa.pairs(for: r)
        var w: [String] = []
        for (i, p) in pairs.enumerated() {
            if i == 0 { w.append(won ? club : m.opponent) } else { w.append(simWinner("K\(copa.edition)-\(r)-\(i)", p[0], p[1], tie: true)) }
        }
        copa.winners[r] = w
        let nextKey = ["o": "q", "q": "s", "s": "f"][r] ?? "f"
        if w.count > 1 { copa.opp[nextKey] = w[1] }

        if won {
            copa.stage += 1
            let rival = copa.opp[nextKey] ?? ""
            let wt = m.winText ?? "pasan"
            let text = wt.prefix(1).uppercased() + String(wt.dropFirst())
            lines.append("\(text) contra \(Teams.name(rival)).")
        } else {
            copa.alive = false
            copa.eliminatedIn = (CopaState.roundNames[r] ?? "").lowercased()
            lines.append("Eliminados de la Libertadores. Los martes y jueves pasan a ser días de Liga hasta la próxima edición.")
            finishCopa(d)
        }
    }

    private mutating func finishCopa(_ d: Int) {
        copa.finished = true
        copa.stage = 13
        copa.nextStart = Season.firstWeekday(3, onOrAfter: d + 28, weekday0: weekday0)
    }

    // MARK: Textos de escenarios

    /// Qué pasa si el club termina el día con `g` goles (0, 1 o 2).
    static func scenario(_ m: Match, goals g: Int, input: DayInput) -> String {
        let sc = "\(g)–\(2 - g)"
        switch m.comp {
        case .friendly:
            return "\(sc) · amistoso"
        case .liga, .copaGroup:
            return "\(sc) · " + (g == 2 ? "+3 pts" : g == 1 ? "+1 pt" : "0 pts")
        default:
            break
        }
        if m.leg == 1 { return "Ida \(sc)" }
        var a = g, b = 2 - g
        var pre = sc
        if m.leg == 2, let f = m.firstLeg {
            a += f[0]; b += f[1]
            pre = "Global \(a)–\(b)"
        }
        if a > b { return "\(pre) · \(m.winText ?? "ganan")" }
        if a < b { return "\(pre) · eliminados" }
        return "\(pre) · penales (necesitan \(input.penaltyNeed), llevan \(input.penaltyCount))"
    }
}
