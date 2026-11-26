import Foundation

/// Generador pseudoaleatorio con semilla de texto.
/// La misma semilla da siempre la misma secuencia, en cualquier iPhone.
/// Es el mismo algoritmo que usa el prototipo web (hash cyrb + mulberry32).
struct SeededRandom {
    private var state: UInt32

    init(_ key: String) {
        var h: UInt32 = 1_779_033_703 ^ UInt32(truncatingIfNeeded: key.utf16.count)
        for c in key.utf16 {
            h = (h ^ UInt32(c)) &* 3_432_918_353
            h = (h << 13) | (h >> 19)
        }
        state = h
    }

    mutating func next() -> Double {
        state = state &+ 0x6D2B_79F5
        var a = state
        a = (a ^ (a >> 15)) &* (a | 1)
        a ^= a &+ ((a ^ (a >> 7)) &* (a | 61))
        return Double(a ^ (a >> 14)) / 4_294_967_296.0
    }
}

/// Resultado de un partido simulado. `winner` se usa en cruces y finales.
struct SimResult: Codable, Equatable {
    var home: Int
    var away: Int
    var winner: String?
}

enum Sim {
    static func poisson(_ lambda: Double, _ r: inout SeededRandom) -> Int {
        let limit = exp(-lambda)
        var k = 0
        var p = 1.0
        repeat {
            k += 1
            p *= r.next()
        } while p > limit
        return k - 1
    }

    /// Goles de un partido entre dos equipos, según su fuerza. El primero es local.
    static func match(_ a: String, _ b: String, seed: String) -> (Int, Int) {
        var r = SeededRandom(seed)
        let sa = pow(Teams.strength(a), 5)
        let sb = pow(Teams.strength(b), 5)
        let pa = sa / (sa + sb)
        let ga = poisson(0.45 + 1.9 * pa + 0.12, &r)
        let gb = poisson(0.45 + 1.9 * (1 - pa), &r)
        return (ga, gb)
    }

    private static func penalties(_ a: String, _ b: String, seed: String) -> String {
        var r = SeededRandom(seed + "p")
        let sa = Teams.strength(a)
        let sb = Teams.strength(b)
        return r.next() < sa / (sa + sb) ? a : b
    }

    /// Partido único con penales si hay empate.
    static func single(_ a: String, _ b: String, seed: String) -> SimResult {
        let (x, y) = match(a, b, seed: seed)
        let w = x != y ? (x > y ? a : b) : penalties(a, b, seed: seed)
        return SimResult(home: x, away: y, winner: w)
    }

    /// Serie de ida y vuelta (global) con penales si hay empate.
    static func tie(_ a: String, _ b: String, seed: String) -> SimResult {
        let (x1, y1) = match(a, b, seed: seed + "i")
        let (y2, x2) = match(b, a, seed: seed + "v")
        let ga = x1 + x2
        let gb = y1 + y2
        let w = ga != gb ? (ga > gb ? a : b) : penalties(a, b, seed: seed)
        return SimResult(home: ga, away: gb, winner: w)
    }

    static func shuffled<T>(_ items: [T], seed: String) -> [T] {
        var r = SeededRandom(seed)
        var a = items
        if a.count < 2 { return a }
        for i in stride(from: a.count - 1, to: 0, by: -1) {
            let j = Int(r.next() * Double(i + 1))
            a.swapAt(i, j)
        }
        return a
    }
}
