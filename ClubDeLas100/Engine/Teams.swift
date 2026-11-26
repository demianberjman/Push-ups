import Foundation

/// Dibujo simplificado del escudo: solo colores, sin escudos oficiales.
enum CrestPattern {
    case solid, vStripes, band, sash, half, bottom, hStripes, ring
}

struct Crest {
    let pattern: CrestPattern
    let a: String
    let b: String
}

struct TeamInfo: Identifiable {
    let id: String
    let name: String
    let crest: Crest
    /// Fuerza relativa usada para simular los partidos entre otros equipos.
    let strength: Double
}

enum Teams {
    private static func t(_ id: String, _ name: String, _ p: CrestPattern, _ a: String, _ b: String = "#FFFFFF", _ s: Double) -> TeamInfo {
        TeamInfo(id: id, name: name, crest: Crest(pattern: p, a: a, b: b), strength: s)
    }

    /// Equipos de Primera (la lista se puede actualizar cada temporada).
    static let liga: [TeamInfo] = [
        t("boc", "Boca", .band, "#0A2D6E", "#F5B800", 8.5),
        t("riv", "River", .sash, "#FFFFFF", "#D0021B", 8.6),
        t("rac", "Racing", .vStripes, "#6CB4EE", "#FFFFFF", 8.0),
        t("ind", "Independiente", .solid, "#D0021B", "#D0021B", 7.1),
        t("slo", "San Lorenzo", .vStripes, "#1B2C6B", "#B0102C", 7.0),
        t("vel", "Vélez", .ring, "#FFFFFF", "#1E4FB8", 7.5),
        t("est", "Estudiantes", .vStripes, "#D0021B", "#FFFFFF", 7.6),
        t("tal", "Talleres", .vStripes, "#0B2A6B", "#FFFFFF", 7.4),
        t("cen", "Rosario Central", .vStripes, "#0B3A8C", "#F5D000", 7.3),
        t("nob", "Newell's", .half, "#D0021B", "#111111", 6.6),
        t("arg", "Argentinos", .sash, "#D0021B", "#FFFFFF", 7.3),
        t("lan", "Lanús", .solid, "#7A1E2E", "#7A1E2E", 7.2),
        t("hur", "Huracán", .ring, "#FFFFFF", "#D0021B", 7.0),
        t("bel", "Belgrano", .solid, "#6CB4EE", "#6CB4EE", 6.6),
        t("god", "Godoy Cruz", .vStripes, "#1E4FB8", "#FFFFFF", 6.4),
        t("dyj", "Defensa y Justicia", .half, "#F5D000", "#0E8A3E", 6.7),
        t("ban", "Banfield", .vStripes, "#0E8A3E", "#FFFFFF", 6.2),
        t("tig", "Tigre", .band, "#0B2A6B", "#D0021B", 6.5),
        t("pla", "Platense", .band, "#FFFFFF", "#6B4423", 6.6),
        t("gim", "Gimnasia", .band, "#FFFFFF", "#0B2A6B", 6.3),
        t("uni", "Unión", .vStripes, "#D0021B", "#FFFFFF", 6.4),
        t("ins", "Instituto", .vStripes, "#B0102C", "#FFFFFF", 6.2),
        t("bar", "Barracas Central", .sash, "#D0021B", "#FFFFFF", 6.2),
        t("irv", "Ind. Rivadavia", .solid, "#0B3A8C", "#0B3A8C", 6.3),
        t("sar", "Sarmiento", .solid, "#0E8A3E", "#0E8A3E", 5.9),
        t("ccb", "Central Córdoba", .vStripes, "#111111", "#FFFFFF", 6.0),
        t("atu", "Atl. Tucumán", .vStripes, "#6CB4EE", "#FFFFFF", 6.1),
        t("ald", "Aldosivi", .vStripes, "#0E8A3E", "#F5D000", 5.8),
        t("rie", "Riestra", .ring, "#111111", "#FFFFFF", 5.8),
        t("smj", "San Martín SJ", .vStripes, "#0E8A3E", "#111111", 5.9),
    ]

    /// Rivales sudamericanos para la Libertadores.
    static let foreign: [TeamInfo] = [
        t("pal", "Palmeiras", .bottom, "#0B6B3A", "#FFFFFF", 8.5),
        t("fla", "Flamengo", .hStripes, "#D0021B", "#111111", 8.6),
        t("pen", "Peñarol", .vStripes, "#F5D000", "#111111", 7.3),
        t("oli", "Olimpia", .band, "#FFFFFF", "#111111", 7.0),
        t("ldu", "LDU Quito", .ring, "#FFFFFF", "#D0021B", 7.4),
        t("flu", "Fluminense", .vStripes, "#7A1E2E", "#0E8A3E", 7.8),
        t("nac", "Nacional", .bottom, "#FFFFFF", "#0B2A6B", 7.4),
        t("bot", "Botafogo", .vStripes, "#111111", "#FFFFFF", 7.9),
        t("cer", "Cerro Porteño", .vStripes, "#0B2A6B", "#D0021B", 7.0),
        t("sao", "São Paulo", .band, "#FFFFFF", "#D0021B", 7.7),
        t("idv", "Ind. del Valle", .band, "#0B2A6B", "#111111", 7.5),
        t("atn", "Atl. Nacional", .vStripes, "#0E8A3E", "#FFFFFF", 7.4),
        t("uch", "U. de Chile", .bottom, "#0B3A8C", "#D0021B", 7.0),
        t("bol", "Bolívar", .solid, "#6CB4EE", "#6CB4EE", 6.8),
        t("col", "Colo-Colo", .ring, "#FFFFFF", "#111111", 7.1),
        t("cam", "Atlético Mineiro", .vStripes, "#111111", "#FFFFFF", 7.8),
    ]

    /// Equipos argentinos que suelen jugar la Copa.
    static let argentineCopa = ["boc", "riv", "rac", "est", "vel", "tal", "cen", "arg", "lan"]

    static let byId: [String: TeamInfo] = {
        var d: [String: TeamInfo] = [:]
        for x in liga + foreign { d[x.id] = x }
        return d
    }()

    static let ligaIds: [String] = liga.map { $0.id }

    static func info(_ id: String) -> TeamInfo {
        byId[id] ?? TeamInfo(id: id, name: id, crest: Crest(pattern: .solid, a: "#888888", b: "#888888"), strength: 6)
    }

    static func name(_ id: String) -> String { info(id).name }

    static func strength(_ id: String) -> Double { info(id).strength }

    private static let classics: [String: String] = [
        "boc": "riv", "riv": "boc",
        "rac": "ind", "ind": "rac",
        "slo": "hur", "hur": "slo",
        "est": "gim", "gim": "est",
        "cen": "nob", "nob": "cen",
        "tal": "bel", "bel": "tal",
        "ban": "lan", "lan": "ban",
        "god": "irv", "irv": "god",
    ]

    /// El clásico de cada club, si tiene uno en Primera.
    static func classic(of club: String) -> String? { classics[club] }
}
