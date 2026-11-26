import Foundation

/// Una carga de push-ups. Cada uno solo crea y edita las suyas.
struct Entry: Codable, Identifiable, Equatable {
    var id: String
    var role: Role
    var day: Int
    var count: Int
    var createdAt: Date
}

/// Objetivo diario vigente desde un día. Un cambio arranca al día siguiente.
struct TargetStep: Codable, Equatable {
    var from: Int
    var value: Int
}

struct Member: Codable, Equatable {
    var role: Role
    var name: String
    var targets: [TargetStep]

    func target(on day: Int) -> Int {
        let steps = targets.sorted { $0.from < $1.from }
        return steps.last(where: { $0.from <= day })?.value ?? steps.first?.value ?? 100
    }

    /// El objetivo que entra en vigencia más adelante, si hay uno programado.
    func pendingTarget(after day: Int) -> TargetStep? {
        targets.filter { $0.from > day }.min { $0.from < $1.from }
    }

    var targetsString: String { targets.map { "\($0.from):\($0.value)" }.joined(separator: ",") }

    static func parseTargets(_ s: String) -> [TargetStep] {
        s.split(separator: ",").compactMap { part in
            let p = part.split(separator: ":")
            guard p.count == 2, let f = Int(p[0]), let v = Int(p[1]) else { return nil }
            return TargetStep(from: f, value: v)
        }
    }
}

struct TeamConfig: Codable, Equatable {
    var club: String
    /// Día 0 del torneo, en formato yyyy-MM-dd (hora local).
    var startDate: String
}

struct Comodin: Codable, Equatable {
    var day: Int
    var role: Role
}

/// Cambios hechos sin conexión, para mandar a iCloud cuando vuelva.
enum PendingOp: Codable, Equatable {
    case saveEntry(Entry)
    case deleteEntry(String)
    case saveMember(Member)
    case saveTeam(TeamConfig)
    case saveComodin(Comodin)
}

/// Todo lo que la app guarda en el iPhone.
struct LocalState: Codable {
    var role: Role?
    var onboarded = false
    var zoneName: String?
    var zoneOwner: String?
    var shareURL: String?
    var team: TeamConfig?
    var members: [String: Member] = [:]
    var entries: [Entry] = []
    var actas: [String: [String: SimResult]] = [:]
    var comodines: [Comodin] = []
    var outbox: [PendingOp] = []
    var changeToken: Data?
    var lastResultSeen = -1
    var notifiedGoals: [String] = []
    /// Horarios de recordatorio, en minutos desde medianoche.
    var reminders: [Int] = [20 * 60, 23 * 60]

    func acta(_ day: Int) -> [String: SimResult]? { actas[String(day)] }
}

enum DayFormat {
    static let iso: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static let long: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_AR")
        f.dateFormat = "EEEE d 'de' MMMM"
        return f
    }()

    static let short: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_AR")
        f.dateFormat = "EEE d"
        return f
    }()

    static let time: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_AR")
        f.dateFormat = "HH:mm"
        return f
    }()

    static func capitalized(_ s: String) -> String { s.prefix(1).uppercased() + String(s.dropFirst()) }
}
