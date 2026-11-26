import XCTest
@testable import ClubDeLas100

final class EngineTests: XCTestCase {
    private let win = DayInput(owner: 100, guest: 50, ownerTarget: 100, guestTarget: 50)
    private let draw = DayInput(owner: 70, guest: 50, ownerTarget: 100, guestTarget: 50)
    private let loss = DayInput(owner: 30, guest: 20, ownerTarget: 100, guestTarget: 50)
    /// Un lunes como día 0.
    private let monday = 2

    // MARK: Mismos números que el prototipo web (así los dos iPhone coinciden)

    func testRandomMatchesPrototype() {
        var r = SeededRandom("L1-0-3")
        XCTAssertEqual(r.next(), 0.7531749051995575, accuracy: 1e-12)
        XCTAssertEqual(r.next(), 0.8582041913177818, accuracy: 1e-12)
        XCTAssertEqual(r.next(), 0.23765977029688656, accuracy: 1e-12)
        var r2 = SeededRandom("Club de las 100 ñ")
        XCTAssertEqual(r2.next(), 0.8820825819857419, accuracy: 1e-12)
        XCTAssertEqual(r2.next(), 0.8669745619408786, accuracy: 1e-12)
    }

    func testSimulationMatchesPrototype() {
        XCTAssertTrue(Sim.match("riv", "rac", seed: "L1-0-1") == (3, 1))
        XCTAssertTrue(Sim.match("boc", "smj", seed: "G1-2") == (4, 0))
        XCTAssertTrue(Sim.match("pal", "fla", seed: "K1-o-1i") == (0, 3))
        XCTAssertTrue(Sim.match("rac", "riv", seed: "x") == (1, 1))
    }

    // MARK: Reglas del partido

    func testGoalRule() {
        XCTAssertEqual(win.clubGoals, 2)
        XCTAssertEqual(draw.clubGoals, 1)
        XCTAssertEqual(loss.clubGoals, 0)
        XCTAssertEqual(win.penaltyNeed, 113)
        XCTAssertEqual(DayInput(owner: 55, guest: 50, ownerTarget: 100, guestTarget: 50).penaltyCount, 105)
    }

    func testFixtureHasSixteenRoundsAndClassicOnFifteen() {
        let f = LigaState.makeFixture(torneo: 1, club: "boc")
        XCTAssertEqual(f.count, 16)
        XCTAssertTrue(f[14].contains { $0.contains("boc") && $0.contains("riv") })
        for round in f {
            let teams = round.flatMap { $0 }
            XCTAssertEqual(Set(teams).count, 30, "cada equipo juega una vez por fecha")
        }
    }

    // MARK: Temporada

    func testDeterministic() {
        let days = (0..<60).map { $0 % 5 == 0 ? draw : win }
        let a = Season.build(club: "boc", weekday0: monday, days: days, actas: [:])
        let b = Season.build(club: "boc", weekday0: monday, days: days, actas: [:])
        XCTAssertEqual(a.liga.table.sorted(), b.liga.table.sorted())
        XCTAssertEqual(a.history.map { $0.goalsFor }, b.history.map { $0.goalsFor })
        XCTAssertEqual(a.copa.stage, b.copa.stage)
    }

    func testCopaOnTuesdaysAndThursdays() {
        let s = Season.build(club: "boc", weekday0: monday, days: Array(repeating: win, count: 7), actas: [:])
        let comps = s.history.map { $0.match?.comp }
        XCTAssertEqual(comps[0], .liga)        // lunes
        XCTAssertEqual(comps[1], .copaGroup)   // martes
        XCTAssertEqual(comps[2], .liga)        // miércoles
        XCTAssertEqual(comps[3], .copaGroup)   // jueves
        XCTAssertEqual(comps[4], .liga)
    }

    func testWinningEverythingWinsBothTitles() {
        let s = Season.build(club: "boc", weekday0: monday, days: Array(repeating: win, count: 45), actas: [:])
        XCTAssertTrue(s.copa.champion, "ganando todo se gana la Copa")
        XCTAssertEqual(s.titles.copa, 1)
        XCTAssertGreaterThanOrEqual(s.titles.liga, 1)
        XCTAssertFalse(s.history.contains { $0.outcome == .loss })
        // La final de la Copa se juega un sábado.
        let final = s.history.first { $0.match?.comp == .copaFinal }
        XCTAssertNotNil(final)
        XCTAssertEqual(Season.weekday(final!.day, weekday0: monday), 7)
    }

    func testCopaEditionLastsAboutSixWeeks() {
        let s = Season.build(club: "boc", weekday0: monday, days: Array(repeating: win, count: 45), actas: [:])
        let copaDays = s.history.filter { $0.match?.isCopa ?? false }.map { $0.day }
        XCTAssertEqual(copaDays.count, 13)
        XCTAssertLessThanOrEqual(copaDays.last! - copaDays.first!, 42)
    }

    func testNoArgentineRivalsInGroup() {
        for edition in 1...5 {
            let c = CopaState(edition: edition, start: 1, club: "boc")
            XCTAssertTrue(c.group.dropFirst().allSatisfy { !Teams.ligaIds.contains($0) })
            XCTAssertEqual(Set(c.bracket).count, 16)
            XCTAssertTrue(Set(c.group.dropFirst()).isDisjoint(with: c.bracket))
        }
    }

    func testNextEditionWaitsFourWeeks() {
        // Pierden todo: quedan afuera en grupos y la próxima Copa arranca 4 semanas después.
        let s = Season.build(club: "boc", weekday0: monday, days: Array(repeating: loss, count: 30), actas: [:])
        XCTAssertGreaterThanOrEqual(s.copa.edition, 1)
        let lastGroup = s.history.last { $0.match?.comp == .copaGroup }!
        if s.copa.edition == 1 {
            XCTAssertTrue(s.copa.finished)
            XCTAssertGreaterThanOrEqual(s.copa.nextStart - lastGroup.day, 28)
            XCTAssertLessThan(s.copa.nextStart - lastGroup.day, 35)
        }
    }

    func testRestDayDoesNotPlayOrBreakStreak() {
        var days = Array(repeating: win, count: 5)
        days[2].rest = true
        let s = Season.build(club: "boc", weekday0: monday, days: days, actas: [:])
        XCTAssertEqual(s.history[2].outcome, .rest)
        XCTAssertEqual(s.unbeaten, 4)
        // El partido pospuesto se juega al día siguiente.
        XCTAssertEqual(s.liga.fecha + s.copa.stage, 4)
    }

    func testStoredActaWins() {
        let days = Array(repeating: win, count: 3)
        let base = Season.build(club: "boc", weekday0: monday, days: days, actas: [:])
        var acta = base.newActas[0]!
        acta["club"] = SimResult(home: 0, away: 2, winner: nil)
        let s = Season.build(club: "boc", weekday0: monday, days: days, actas: [0: acta])
        XCTAssertEqual(s.history[0].outcome, .loss, "el acta guardada manda sobre lo cargado tarde")
    }

    func testPenaltiesInKnockout() {
        // Ganan los grupos y empatan la serie de octavos: define el 75%.
        var days: [DayInput] = []
        for d in 0..<30 {
            let wd = Season.weekday(d, weekday0: monday)
            if d >= 21 && (wd == 3 || wd == 5) {
                days.append(DayInput(owner: 80, guest: 50, ownerTarget: 100, guestTarget: 50)) // 1–1, llegan a 130 ≥ 113
            } else {
                days.append(win)
            }
        }
        let s = Season.build(club: "boc", weekday0: monday, days: days, actas: [:])
        XCTAssertEqual(s.copa.log["o"]?.won, true, "con 130 de 113 ganan por penales")
    }
}
