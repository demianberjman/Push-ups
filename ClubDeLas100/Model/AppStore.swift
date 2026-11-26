import CloudKit
import Foundation
import SwiftUI
import UIKit

struct Celebration: Identifiable, Equatable {
    let id = UUID()
    let who: String
    let line: String
}

struct ResultItem: Identifiable {
    let id: Int
    let record: DayRecord
}

/// Estado de la app: datos locales, reconstrucción del juego y sincronización.
@MainActor
final class AppStore: ObservableObject {
    static let shared = AppStore()

    @Published private(set) var local: LocalState
    @Published private(set) var season: Season?
    @Published var celebration: Celebration?
    @Published var banner: String?
    @Published var resultToShow: ResultItem?
    @Published var errorText: String?
    @Published var busy = false
    @Published private(set) var now = Date()

    private let sync = CloudSync()
    private let fileURL: URL
    private var refreshing = false
    private var flushing = false

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("estado.json")
        if AppStore.isDemo {
            local = AppStore.demoState()
        } else if let data = try? Data(contentsOf: fileURL), let s = try? JSONDecoder().decode(LocalState.self, from: data) {
            local = s
        } else {
            local = LocalState()
        }
        if let z = local.zoneName, let o = local.zoneOwner, let r = local.role {
            sync.configure(zoneName: z, ownerName: o, isOwner: r == .owner)
        }
        rebuild()
    }

    // MARK: Accesos

    var role: Role? { local.role }
    var me: Role { local.role ?? .owner }
    var team: TeamConfig? { local.team }
    var club: String { local.team?.club ?? "boc" }
    var clubName: String { Teams.name(club) }

    func member(_ r: Role) -> Member? { local.members[r.rawValue] }
    func name(_ r: Role) -> String { member(r)?.name ?? (r == .owner ? "Jugador 1" : "Jugador 2") }
    var guestJoined: Bool { member(.guest) != nil }

    private var calendar: Calendar { Calendar.current }

    var startDate: Date? {
        guard let s = local.team?.startDate else { return nil }
        return DayFormat.iso.date(from: s).map { calendar.startOfDay(for: $0) }
    }

    func dayIndex(_ date: Date) -> Int {
        guard let s = startDate else { return 0 }
        return calendar.dateComponents([.day], from: s, to: calendar.startOfDay(for: date)).day ?? 0
    }

    var today: Int { dayIndex(now) }

    func date(of day: Int) -> Date {
        calendar.date(byAdding: .day, value: day, to: startDate ?? calendar.startOfDay(for: now)) ?? now
    }

    /// Hasta cuándo se puede cargar o corregir un día: las 10 de la mañana del día siguiente.
    func cutoff(_ day: Int) -> Date {
        calendar.date(byAdding: .hour, value: 10, to: date(of: day + 1)) ?? now
    }

    func canEdit(_ day: Int) -> Bool { day >= 0 && day <= today && now < cutoff(day) && !isRest(day) }

    func isRest(_ day: Int) -> Bool { local.comodines.contains { $0.day == day } }

    func target(_ r: Role, _ day: Int) -> Int { member(r)?.target(on: day) ?? (r == .owner ? 100 : 50) }

    func entries(_ r: Role, _ day: Int) -> [Entry] {
        local.entries.filter { $0.role == r && $0.day == day }.sorted { $0.createdAt < $1.createdAt }
    }

    func total(_ r: Role, _ day: Int) -> Int { entries(r, day).reduce(0) { $0 + $1.count } }

    func input(_ day: Int) -> DayInput {
        DayInput(owner: total(.owner, day), guest: total(.guest, day),
                 ownerTarget: target(.owner, day), guestTarget: target(.guest, day), rest: isRest(day))
    }

    var todayMatch: Match? {
        guard let s = season, today >= 0 else { return nil }
        return s.preview(today)
    }

    var comodinAvailable: Bool {
        let m = calendar.component(.month, from: now), y = calendar.component(.year, from: now)
        return !local.comodines.contains { c in
            let d = date(of: c.day)
            return calendar.component(.month, from: d) == m && calendar.component(.year, from: d) == y
        }
    }

    // MARK: Juego

    func tick() {
        let old = today
        now = Date()
        if today != old { rebuild() } else { finalizeActas(); checkResult() }
    }

    func rebuild() {
        guard let team = local.team, let start = startDate else { season = nil; return }
        let wd0 = calendar.component(.weekday, from: start)
        let days = today > 0 ? (0..<today).map { input($0) } : []
        var actas: [Int: [String: SimResult]] = [:]
        for (k, v) in local.actas { if let d = Int(k) { actas[d] = v } }
        season = Season.build(club: team.club, weekday0: wd0, days: days, actas: actas)
        finalizeActas()
        checkResult()
    }

    /// Cuando un día ya no se puede corregir, el primero que lo cierra guarda el acta en iCloud y queda fija.
    private func finalizeActas() {
        guard let s = season else { return }
        var toSave: [CKRecord] = []
        for (d, acta) in s.newActas where now >= cutoff(d) && local.acta(d) == nil {
            local.actas[String(d)] = acta
            if let r = sync.actaRecord(day: d, acta: acta) { toSave.append(r) }
        }
        guard !toSave.isEmpty else { return }
        persist()
        Task {
            for r in toSave {
                try? await sync.save([r], policy: .ifServerRecordUnchanged)
            }
        }
    }

    private func checkResult() {
        guard local.onboarded, let s = season, resultToShow == nil else { return }
        let y = today - 1
        guard y >= 0, y > local.lastResultSeen, now >= cutoff(y), let rec = s.history.last(where: { $0.day == y }),
              rec.outcome != .rest else { return }
        resultToShow = ResultItem(id: y, record: rec)
    }

    func markResultSeen(_ day: Int) {
        local.lastResultSeen = max(local.lastResultSeen, day)
        resultToShow = nil
        persist()
    }

    // MARK: Cargas

    func addEntry(_ count: Int, day: Int) {
        guard count > 0, canEdit(day) else { return }
        let before = total(me, day)
        let e = Entry(id: "entry-\(UUID().uuidString)", role: me, day: day, count: count, createdAt: Date())
        local.entries.append(e)
        afterEntryChange(day: day, before: before)
        enqueue(.saveEntry(e))
    }

    func updateEntry(_ e: Entry, count: Int) {
        guard canEdit(e.day), let i = local.entries.firstIndex(where: { $0.id == e.id }) else { return }
        let before = total(me, e.day)
        local.entries[i].count = count
        afterEntryChange(day: e.day, before: before)
        enqueue(.saveEntry(local.entries[i]))
    }

    func deleteEntry(_ e: Entry) {
        guard canEdit(e.day) else { return }
        local.entries.removeAll { $0.id == e.id }
        afterEntryChange(day: e.day, before: nil)
        enqueue(.deleteEntry(e.id))
    }

    private func afterEntryChange(day: Int, before: Int?) {
        persist()
        rebuild()
        Reminders.reschedule(self)
        let t = target(me, day), after = total(me, day)
        if let b = before, b < t, after >= t, day == today, let m = todayMatch {
            let g = input(day).clubGoals
            celebration = Celebration(who: name(me), line: "\(clubName) \(g)–0 \(Teams.name(m.opponent))")
            markGoalNotified(day: day, role: me)
        }
    }

    func useComodin() {
        guard comodinAvailable, today >= 0 else { return }
        let c = Comodin(day: today, role: me)
        local.comodines.append(c)
        persist()
        rebuild()
        Reminders.reschedule(self)
        enqueue(.saveComodin(c))
    }

    // MARK: Ajustes

    func updateMyName(_ name: String) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty, var m = member(me) else { return }
        m.name = String(n.prefix(14))
        local.members[me.rawValue] = m
        persist()
        enqueue(.saveMember(m))
    }

    /// El nuevo objetivo arranca mañana, para no cambiar las reglas en medio de un partido.
    func updateMyTarget(_ value: Int) {
        guard var m = member(me) else { return }
        let from = max(0, today + 1)
        m.targets.removeAll { $0.from >= from }
        if m.target(on: from) != value { m.targets.append(TargetStep(from: from, value: value)) }
        local.members[me.rawValue] = m
        persist()
        rebuild()
        enqueue(.saveMember(m))
    }

    func updateReminders(_ minutes: [Int]) {
        local.reminders = minutes.sorted()
        persist()
        Reminders.reschedule(self)
    }

    // MARK: Armado inicial

    func createTeam(club: String, name: String, target: Int, start: Date) async -> URL? {
        busy = true
        defer { busy = false }
        do {
            let (zoneID, url) = try await sync.createTeamZone()
            local.role = .owner
            local.zoneName = zoneID.zoneName
            local.zoneOwner = zoneID.ownerName
            local.shareURL = url.absoluteString
            let team = TeamConfig(club: club, startDate: DayFormat.iso.string(from: start))
            let m = Member(role: .owner, name: String(name.prefix(14)), targets: [TargetStep(from: 0, value: target)])
            local.team = team
            local.members[Role.owner.rawValue] = m
            persist()
            rebuild()
            enqueue(.saveTeam(team))
            enqueue(.saveMember(m))
            await sync.subscribe()
            return url
        } catch {
            errorText = "No se pudo crear el equipo en iCloud. Revisá que el iPhone tenga iCloud activado. (\(error.localizedDescription))"
            return nil
        }
    }

    func shareURL() async -> URL? {
        if let s = local.shareURL, let u = URL(string: s) { return u }
        if let u = try? await sync.fetchShareURL() {
            local.shareURL = u.absoluteString
            persist()
            return u
        }
        return nil
    }

    func acceptShare(_ metadata: CKShare.Metadata) async {
        if local.role == .owner {
            errorText = "Este iPhone ya creó su propio equipo, así que no puede unirse a otro."
            return
        }
        busy = true
        defer { busy = false }
        do {
            let zoneID = try await sync.accept(metadata)
            local.role = .guest
            local.zoneName = zoneID.zoneName
            local.zoneOwner = zoneID.ownerName
            local.changeToken = nil
            persist()
            await refresh()
            await sync.subscribe()
        } catch {
            errorText = "No se pudo aceptar la invitación. Probá abrir el link de nuevo. (\(error.localizedDescription))"
        }
    }

    func saveGuest(name: String, target: Int) {
        let m = Member(role: .guest, name: String(name.prefix(14)), targets: [TargetStep(from: 0, value: target)])
        local.members[Role.guest.rawValue] = m
        persist()
        rebuild()
        enqueue(.saveMember(m))
    }

    func finishOnboarding() {
        local.onboarded = true
        persist()
        Reminders.reschedule(self)
    }

    // MARK: Sincronización

    private func enqueue(_ op: PendingOp) {
        local.outbox.append(op)
        persist()
        Task { await flush() }
    }

    func flush() async {
        guard !flushing else { return }
        flushing = true
        defer { flushing = false }
        while let op = local.outbox.first {
            do {
                switch op {
                case .saveEntry(let e):
                    if let r = sync.entryRecord(e) { try await sync.save([r]) }
                case .deleteEntry(let id):
                    try await sync.delete([id])
                case .saveMember(let m):
                    if let r = sync.memberRecord(m) { try await sync.save([r]) }
                case .saveTeam(let t):
                    if let r = sync.teamRecord(t) { try await sync.save([r]) }
                case .saveComodin(let c):
                    if let r = sync.comodinRecord(c) { try await sync.save([r], policy: .ifServerRecordUnchanged) }
                }
                if local.outbox.first == op { local.outbox.removeFirst() }
                persist()
            } catch let e as CKError where e.code == .serverRecordChanged {
                if local.outbox.first == op { local.outbox.removeFirst() }
                persist()
            } catch {
                return
            }
        }
    }

    func refresh() async {
        guard local.zoneName != nil, !refreshing else { return }
        refreshing = true
        defer { refreshing = false }
        await flush()
        do {
            try await fetch(fullReset: local.changeToken == nil)
        } catch let e as CKError where e.code == .changeTokenExpired {
            local.changeToken = nil
            try? await fetch(fullReset: true)
        } catch {
            errorText = "Sin conexión con iCloud. Lo que cargues se guarda y se sincroniza cuando vuelva."
            return
        }
        errorText = nil
        now = Date()
        rebuild()
        Reminders.reschedule(self)
        detectGoals()
    }

    private func fetch(fullReset: Bool) async throws {
        let res = try await sync.fetchChanges(since: CloudSync.decode(local.changeToken))
        if fullReset {
            let pending = Set(local.outbox.compactMap { op -> String? in
                if case .saveEntry(let e) = op { return e.id }
                return nil
            })
            local.entries.removeAll { !pending.contains($0.id) }
        }
        apply(res.changed, deleted: res.deleted)
        local.changeToken = CloudSync.encode(res.token)
        persist()
    }

    private func apply(_ records: [CKRecord], deleted: [CKRecord.ID]) {
        let pendingDeletes = Set(local.outbox.compactMap { op -> String? in
            if case .deleteEntry(let id) = op { return id }
            return nil
        })
        for r in records {
            switch r.recordType {
            case "Team":
                if let club = r["club"] as? String, let start = r["startDate"] as? String {
                    local.team = TeamConfig(club: club, startDate: start)
                }
            case "Member":
                if let roleRaw = r["role"] as? String, let role = Role(rawValue: roleRaw),
                   let name = r["name"] as? String, let t = r["targets"] as? String {
                    // Lo mío manda lo que tengo en el iPhone si hay cambios sin subir.
                    let hasPending = local.outbox.contains { if case .saveMember(let m) = $0 { return m.role == role }; return false }
                    if !(role == me && hasPending) {
                        local.members[role.rawValue] = Member(role: role, name: name, targets: Member.parseTargets(t))
                    }
                }
            case "Entry":
                guard !pendingDeletes.contains(r.recordID.recordName),
                      let roleRaw = r["role"] as? String, let role = Role(rawValue: roleRaw),
                      let day = r["day"] as? Int, let count = r["count"] as? Int else { continue }
                let e = Entry(id: r.recordID.recordName, role: role, day: day, count: count,
                              createdAt: (r["createdAt"] as? Date) ?? Date())
                if let i = local.entries.firstIndex(where: { $0.id == e.id }) { local.entries[i] = e } else { local.entries.append(e) }
            case "Acta":
                if let day = r["day"] as? Int, let p = r["payload"] as? String, let data = p.data(using: .utf8),
                   let acta = try? JSONDecoder().decode([String: SimResult].self, from: data) {
                    local.actas[String(day)] = acta
                }
            case "Comodin":
                if let day = r["day"] as? Int, let roleRaw = r["role"] as? String, let role = Role(rawValue: roleRaw),
                   !local.comodines.contains(where: { $0.day == day }) {
                    local.comodines.append(Comodin(day: day, role: role))
                }
            default:
                break
            }
        }
        for id in deleted {
            local.entries.removeAll { $0.id == id.recordName }
            if id.recordName.hasPrefix("comodin-"), let d = Int(id.recordName.dropFirst(8)) {
                local.comodines.removeAll { $0.day == d }
            }
        }
    }

    // MARK: Goles del otro

    private func markGoalNotified(day: Int, role: Role) {
        let key = "\(day)-\(role.rawValue)"
        if !local.notifiedGoals.contains(key) {
            local.notifiedGoals.append(key)
            local.notifiedGoals = Array(local.notifiedGoals.suffix(60))
            persist()
        }
    }

    private func detectGoals() {
        guard local.onboarded, today >= 0, let m = todayMatch else { return }
        let other = me.other
        let key = "\(today)-\(other.rawValue)"
        guard total(other, today) >= target(other, today), !local.notifiedGoals.contains(key) else { return }
        markGoalNotified(day: today, role: other)
        let g = input(today).clubGoals
        let text = "Gol de \(name(other)). \(clubName) \(g)–0 \(Teams.name(m.opponent))." + (g < 2 ? " Te toca." : " Partido ganado.")
        if UIApplication.shared.applicationState == .active {
            banner = text
        } else {
            Reminders.notifyNow(title: "Club de las 100", body: text)
        }
    }

    // MARK: Modo demo

    /// Se abre con el argumento `-demo`: datos de ejemplo y nada de iCloud. Sirve para las capturas automáticas.
    static var isDemo: Bool { ProcessInfo.processInfo.arguments.contains("-demo") }

    static func demoState() -> LocalState {
        var s = LocalState()
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let start = cal.date(byAdding: .day, value: -24, to: today) ?? today
        s.role = .owner
        s.onboarded = true
        s.team = TeamConfig(club: "boc", startDate: DayFormat.iso.string(from: start))
        s.members = [
            Role.owner.rawValue: Member(role: .owner, name: "Papá", targets: [TargetStep(from: 0, value: 100)]),
            Role.guest.rawValue: Member(role: .guest, name: "Lucas", targets: [TargetStep(from: 0, value: 50)]),
        ]
        let misses: [Int: (Int, Int)] = [2: (80, 50), 8: (30, 20), 11: (75, 50), 17: (60, 50), 20: (85, 50), 22: (65, 50)]
        func at(_ day: Int, _ hour: Int, _ minute: Int) -> Date {
            let d = cal.date(byAdding: .day, value: day, to: start) ?? start
            return cal.date(bySettingHour: hour, minute: minute, second: 0, of: d) ?? d
        }
        for d in 0..<24 {
            let (p, l) = misses[d] ?? (100, 50)
            s.entries.append(Entry(id: "demo-p-\(d)", role: .owner, day: d, count: p, createdAt: at(d, 19, 10)))
            s.entries.append(Entry(id: "demo-l-\(d)", role: .guest, day: d, count: l, createdAt: at(d, 17, 40)))
        }
        s.entries.append(Entry(id: "demo-p-24a", role: .owner, day: 24, count: 25, createdAt: at(24, 8, 5)))
        s.entries.append(Entry(id: "demo-p-24b", role: .owner, day: 24, count: 30, createdAt: at(24, 13, 20)))
        s.entries.append(Entry(id: "demo-l-24", role: .guest, day: 24, count: 50, createdAt: at(24, 17, 10)))
        s.lastResultSeen = 23
        return s
    }

    // MARK: Disco

    private func persist() {
        if AppStore.isDemo { return }
        if let data = try? JSONEncoder().encode(local) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}
