// Motor del juego: Liga y Copa Libertadores, día por día.
// Es determinístico: con los mismos datos da el mismo resultado en cualquier teléfono.
// Es la misma lógica que la versión de iPhone (Engine/Season.swift).

import { LIGA_IDS, FOREIGN, ARGENTINE_COPA, teamName, strength, classicOf } from './teams.js';

// ---------- Azar con semilla (cyrb + mulberry32) ----------

export function seeded(key) {
  let h = 1779033703 ^ key.length;
  for (let i = 0; i < key.length; i++) {
    h = Math.imul(h ^ key.charCodeAt(i), 3432918353);
    h = (h << 13) | (h >>> 19);
  }
  return function next() {
    let a = (h += 0x6D2B79F5);
    a = Math.imul(a ^ (a >>> 15), a | 1);
    a ^= a + Math.imul(a ^ (a >>> 7), a | 61);
    return ((a ^ (a >>> 14)) >>> 0) / 4294967296;
  };
}

function poisson(lambda, r) {
  const limit = Math.exp(-lambda);
  let k = 0, p = 1;
  do { k++; p *= r(); } while (p > limit);
  return k - 1;
}

export const Sim = {
  match(a, b, seed) {
    const r = seeded(seed);
    const sa = Math.pow(strength(a), 5), sb = Math.pow(strength(b), 5), pa = sa / (sa + sb);
    return [poisson(0.45 + 1.9 * pa + 0.12, r), poisson(0.45 + 1.9 * (1 - pa), r)];
  },
  penalties(a, b, seed) {
    const r = seeded(seed + 'p');
    return r() < strength(a) / (strength(a) + strength(b)) ? a : b;
  },
  single(a, b, seed) {
    const [x, y] = Sim.match(a, b, seed);
    return { home: x, away: y, winner: x !== y ? (x > y ? a : b) : Sim.penalties(a, b, seed) };
  },
  tie(a, b, seed) {
    const [x1, y1] = Sim.match(a, b, seed + 'i');
    const [y2, x2] = Sim.match(b, a, seed + 'v');
    const ga = x1 + x2, gb = y1 + y2;
    return { home: ga, away: gb, winner: ga !== gb ? (ga > gb ? a : b) : Sim.penalties(a, b, seed) };
  },
  shuffled(items, seed) {
    const r = seeded(seed);
    const a = items.slice();
    for (let i = a.length - 1; i > 0; i--) {
      const j = Math.floor(r() * (i + 1));
      [a[i], a[j]] = [a[j], a[i]];
    }
    return a;
  },
};

// ---------- Día ----------

export function dayInput(owner, guest, ownerTarget, guestTarget, rest = false) {
  return { owner, guest, ownerTarget, guestTarget, rest };
}
export const countOf = (inp, r) => (r === 'owner' ? inp.owner : inp.guest);
export const targetOf = (inp, r) => (r === 'owner' ? inp.ownerTarget : inp.guestTarget);
export const doneOf = (inp, r) => countOf(inp, r) >= targetOf(inp, r);
export const clubGoals = inp => (doneOf(inp, 'owner') ? 1 : 0) + (doneOf(inp, 'guest') ? 1 : 0);
/** Mínimo entre los dos para ganar por penales: 75% de la suma de objetivos. */
export const penaltyNeed = inp => Math.ceil((inp.ownerTarget + inp.guestTarget) * 0.75);
export const penaltyCount = inp => Math.min(inp.owner, inp.ownerTarget) + Math.min(inp.guest, inp.guestTarget);

// ---------- Tablas ----------

function blankTable(ids) {
  const t = {};
  for (const id of ids) t[id] = { pj: 0, g: 0, e: 0, p: 0, gf: 0, gc: 0, pts: 0 };
  return t;
}
function addResult(t, a, b, x, y) {
  const A = t[a], B = t[b];
  A.pj++; B.pj++; A.gf += x; A.gc += y; B.gf += y; B.gc += x;
  if (x > y) { A.g++; B.p++; A.pts += 3; } else if (x < y) { B.g++; A.p++; B.pts += 3; } else { A.e++; B.e++; A.pts++; B.pts++; }
}
export function sortTable(t) {
  return Object.keys(t).sort((a, b) => {
    const x = t[a], y = t[b];
    if (x.pts !== y.pts) return y.pts - x.pts;
    if (x.gf - x.gc !== y.gf - y.gc) return (y.gf - y.gc) - (x.gf - x.gc);
    if (x.gf !== y.gf) return y.gf - x.gf;
    return teamName(a) < teamName(b) ? -1 : teamName(a) > teamName(b) ? 1 : 0;
  });
}
export const position = (t, id) => sortTable(t).indexOf(id) + 1;

// ---------- Liga ----------

export const FECHAS = 16;
export const PO_NAMES = ['Cuartos de final', 'Semifinal', 'Final'];

/** Todos contra todos (método del círculo). 16 fechas y el clásico en la fecha 15. */
export function makeFixture(torneo, club) {
  const arr = Sim.shuffled(LIGA_IDS, `torneo-${torneo}`);
  const n = arr.length, rounds = [];
  for (let r = 0; r < n - 1; r++) {
    const pairs = [];
    for (let i = 0; i < n / 2; i++) {
      let a = arr[i], b = arr[n - 1 - i];
      if ((r + i) % 2 === 1) [a, b] = [b, a];
      pairs.push([a, b]);
    }
    rounds.push(pairs);
    arr.splice(1, 0, arr.pop());
  }
  const rival = classicOf(club);
  const k = rival ? rounds.findIndex(rd => rd.some(p => p.includes(club) && p.includes(rival))) : -1;
  if (k >= 0) {
    const classic = rounds[k];
    const others = rounds.filter((_, i) => i !== k);
    return [...others.slice(0, FECHAS - 2), classic, others[FECHAS - 2]];
  }
  return rounds.slice(0, FECHAS);
}

function newLiga(torneo, club) {
  return { torneo, table: blankTable(LIGA_IDS), fixture: makeFixture(torneo, club), fecha: 0, phase: 'regular', playoff: null, nextStart: 0 };
}

// ---------- Libertadores ----------

export const GROUP_PAIRS = [
  [[0, 1], [2, 3]], [[2, 0], [3, 1]], [[0, 3], [1, 2]],
  [[3, 0], [2, 1]], [[1, 0], [3, 2]], [[0, 2], [1, 3]],
];
export const ROUND_NAMES = { o: 'Octavos', q: 'Cuartos', s: 'Semifinal', f: 'Final' };
export const roundKey = stage => (stage <= 7 ? 'o' : stage <= 9 ? 'q' : stage <= 11 ? 's' : 'f');

export function newCopa(edition, start, club) {
  // Como en la Copa real, en el grupo no hay otros argentinos: aparecen en los cruces.
  const foreign = Sim.shuffled(FOREIGN.map(x => x.id), `copa-${edition}`);
  const group = [club, ...foreign.slice(0, 3)];
  const rest = Sim.shuffled([...foreign.slice(3), ...ARGENTINE_COPA.filter(x => x !== club)], `copa-${edition}-llave`);
  return {
    edition, start, group, table: blankTable(group), bracket: [club, ...rest.slice(0, 15)],
    stage: 0, alive: true, finished: false, champion: false, firstLeg: null,
    winners: {}, opp: { o: rest[0] }, log: {}, eliminatedIn: null, nextStart: 0,
  };
}

function copaPairs(c, round) {
  const src = round === 'o' ? c.bracket : round === 'q' ? (c.winners.o || []) : round === 's' ? (c.winners.q || []) : (c.winners.s || []);
  const out = [];
  for (let i = 0; i + 1 < src.length; i += 2) out.push([src[i], src[i + 1]]);
  return out;
}

// ---------- Temporada ----------

export const weekdayOf = (d, weekday0) => ((((weekday0 - 1 + d) % 7) + 7) % 7) + 1; // 1 = domingo … 7 = sábado
export function firstWeekday(wd, onOrAfter, weekday0) {
  let x = onOrAfter;
  while (weekdayOf(x, weekday0) !== wd) x++;
  return x;
}

export function newSeason(club, weekday0) {
  return {
    club, weekday0,
    liga: newLiga(1, club),
    copa: newCopa(1, firstWeekday(3, 0, weekday0), club),
    history: [], unbeaten: 0, bestUnbeaten: 0, titles: { liga: 0, copa: 0 }, newActas: {},
  };
}

/** Reconstruye la temporada. `days[d]` es el input de cada día; `actas[d]` las actas guardadas. */
export function buildSeason(club, weekday0, days, actas = {}) {
  const s = newSeason(club, weekday0);
  days.forEach((inp, d) => play(s, d, inp, actas[d] || null));
  return s;
}

export function isCopaDay(s, d) {
  const c = s.copa;
  if (c.finished || !c.alive || d < c.start) return false;
  const wd = weekdayOf(d, s.weekday0);
  if (c.stage < 12) return wd === 3 || wd === 5; // martes y jueves
  return c.stage === 12 && wd === 7; // la final, un sábado
}

export function prepare(s, d) {
  if (s.copa.finished && d >= s.copa.nextStart) s.copa = newCopa(s.copa.edition + 1, s.copa.nextStart, s.club);
  if (s.liga.phase === 'waiting' && d >= s.liga.nextStart && !isCopaDay(s, d)) s.liga = newLiga(s.liga.torneo + 1, s.club);
}

export function matchFor(s, d) {
  const club = s.club, classic = classicOf(club);
  if (isCopaDay(s, d)) {
    const c = s.copa, st = c.stage;
    if (st < 6) {
      const [i, j] = GROUP_PAIRS[st][0];
      const rival = c.group[i === 0 ? j : i];
      return { comp: 'copaGroup', opponent: rival, home: i === 0, label: `Libertadores · Grupo · Fecha ${st + 1}`, short: `Grupo · fecha ${st + 1}`, isClassic: rival === classic };
    }
    if (st === 12) {
      const rival = c.opp.f;
      return { comp: 'copaFinal', opponent: rival, home: false, label: 'Libertadores · Final', short: 'Final', winText: 'campeones de América', isClassic: rival === classic };
    }
    const r = roundKey(st), leg = st % 2 === 0 ? 1 : 2, rival = c.opp[r], name = ROUND_NAMES[r];
    const win = { o: 'pasan a cuartos', q: 'pasan a la semi', s: 'pasan a la final' }[r];
    return {
      comp: 'copaKnockout', opponent: rival, home: leg === 2, label: `Libertadores · ${name} · ${leg === 1 ? 'ida' : 'vuelta'}`,
      short: `${name} · ${leg === 1 ? 'ida' : 'vuelta'}`, leg, firstLeg: leg === 2 ? c.firstLeg : null, winText: win, isClassic: rival === classic,
    };
  }
  const L = s.liga;
  if (L.phase === 'regular') {
    const pair = L.fixture[L.fecha].find(p => p.includes(club));
    const rival = pair[0] === club ? pair[1] : pair[0];
    return { comp: 'liga', opponent: rival, home: pair[0] === club, label: `Liga · Fecha ${L.fecha + 1} de ${FECHAS}`, short: `Fecha ${L.fecha + 1}`, isClassic: rival === classic };
  }
  if (L.phase === 'playoffs' && L.playoff && L.playoff.alive && L.playoff.opponent) {
    const po = L.playoff, rival = po.opponent;
    return {
      comp: 'ligaPlayoff', opponent: rival, home: true, label: `Liga · ${PO_NAMES[po.round]}`, short: PO_NAMES[po.round],
      winText: ['pasan a la semi', 'pasan a la final', 'campeones de la Liga'][po.round], isClassic: rival === classic,
    };
  }
  const pool = LIGA_IDS.filter(x => x !== club);
  return { comp: 'friendly', opponent: pool[(d * 11) % pool.length], home: true, label: 'Amistoso', short: 'Amistoso', isClassic: false };
}

export const isCopaMatch = m => m.comp === 'copaGroup' || m.comp === 'copaKnockout' || m.comp === 'copaFinal';

/** El partido de un día que todavía no se jugó (por ejemplo, hoy). */
export function preview(s, d) {
  const c = structuredClone(s);
  prepare(c, d);
  return matchFor(c, d);
}

/** Próximos partidos, suponiendo que ganan hasta entonces. */
export function upcoming(s, d, count, today) {
  const c = structuredClone(s), out = [];
  const assume = { ...today, owner: today.ownerTarget, guest: today.guestTarget, rest: false };
  for (let x = d; x <= d + count; x++) {
    prepare(c, x);
    const m = matchFor(c, x);
    if (x > d) out.push({ day: x, match: m });
    play(c, x, assume, null);
  }
  return out;
}

// ---------- Jugar un día ----------

export function play(s, d, inp, stored) {
  prepare(s, d);
  const acta = {};
  const simMatch = (key, a, b) => {
    if (stored && stored[key]) { acta[key] = stored[key]; return [stored[key].home, stored[key].away]; }
    const [x, y] = Sim.match(a, b, key);
    acta[key] = { home: x, away: y, winner: null };
    return [x, y];
  };
  const simWinner = (key, a, b, tie) => {
    if (stored && stored[key] && stored[key].winner) { acta[key] = stored[key]; return stored[key].winner; }
    const r = tie ? Sim.tie(a, b, key) : Sim.single(a, b, key);
    acta[key] = r;
    return r.winner;
  };

  if (inp.rest) {
    s.history.push({ day: d, match: null, input: inp, goalsFor: 0, goalsAgainst: 0, outcome: 'rest', lines: ['Día de descanso: se usó el comodín.'], title: null, unbeaten: s.unbeaten });
    if (!stored) s.newActas[d] = {};
    return;
  }

  const club = s.club, m = matchFor(s, d);
  let gf = clubGoals(inp), gc = 2 - gf;
  let penWon = penaltyCount(inp) >= penaltyNeed(inp);
  let penDetail = ` Llegaron a ${penaltyCount(inp)} entre los dos (necesitaban ${penaltyNeed(inp)}).`;
  if (stored && stored.club) {
    gf = stored.club.home; gc = stored.club.away; penWon = stored.club.winner === club; penDetail = '';
  }
  acta.club = { home: gf, away: gc, winner: penWon ? club : m.opponent };
  const lines = [];
  let title = null;
  const penLine = () => lines.push((penWon ? 'Ganan por penales.' : 'Pierden por penales.') + penDetail);

  if (m.comp === 'liga') {
    const L = s.liga, f = L.fecha;
    L.fixture[f].forEach((pair, i) => {
      if (pair.includes(club)) {
        if (pair[0] === club) addResult(L.table, club, pair[1], gf, gc); else addResult(L.table, pair[0], club, gc, gf);
      } else {
        const [x, y] = simMatch(`L${L.torneo}-${f}-${i}`, pair[0], pair[1]);
        addResult(L.table, pair[0], pair[1], x, y);
      }
    });
    L.fecha++;
    const pts = gf > gc ? '+3 puntos' : gf === gc ? '+1 punto' : 'Sin puntos';
    lines.push(`${pts}. ${teamName(club)} ${position(L.table, club)}° con ${L.table[club].pts}.`);
    if (L.fecha === FECHAS) setupPlayoff(s, lines);
  } else if (m.comp === 'ligaPlayoff') {
    const won = gf > gc || (gf === gc && penWon);
    if (gf === gc) penLine();
    const wasFinal = s.liga.playoff.round === 2;
    playPlayoffRound(s, won, d, lines, simWinner);
    if (!won) lines.push('Quedaron afuera de los playoffs. Hasta el próximo torneo, los días de Liga son amistosos.');
    if (won && wasFinal) { lines.unshift('¡Campeones de la Liga!'); title = 'liga'; }
  } else if (m.comp === 'copaGroup') {
    const c = s.copa, st = c.stage;
    const [i, j] = GROUP_PAIRS[st][0];
    if (i === 0) addResult(c.table, club, c.group[j], gf, gc); else addResult(c.table, c.group[i], club, gc, gf);
    const [k, l] = GROUP_PAIRS[st][1];
    const [x, y] = simMatch(`G${c.edition}-${st}`, c.group[k], c.group[l]);
    addResult(c.table, c.group[k], c.group[l], x, y);
    c.stage++;
    const pos = position(c.table, club);
    lines.push(`${teamName(club)} ${pos}° del grupo con ${c.table[club].pts} puntos.`);
    if (c.stage === 6) {
      if (pos <= 2) lines.push(`Clasificados a octavos como ${pos}° del grupo, contra ${teamName(c.bracket[1])}.`);
      else { c.alive = false; c.eliminatedIn = 'la fase de grupos'; lines.push('Eliminados en la fase de grupos.'); finishCopa(s, d); }
    }
  } else if (m.comp === 'copaKnockout') {
    const c = s.copa, r = roundKey(c.stage), lg = c.log[r] || {};
    if (m.leg === 1) {
      c.firstLeg = [gf, gc]; lg.first = [gf, gc]; c.log[r] = lg; c.stage++;
      lines.push(`Ida ${gf}–${gc}. La vuelta es en dos días.`);
    } else {
      const first = c.firstLeg || [0, 0], a = first[0] + gf, b = first[1] + gc;
      const won = a > b || (a === b && penWon);
      lg.second = [gf, gc]; lg.global = [a, b]; lg.won = won; c.log[r] = lg; c.firstLeg = null;
      lines.push(`Global ${a}–${b}.`);
      if (a === b) penLine();
      const w = copaPairs(c, r).map((p, i) => (i === 0 ? (won ? club : m.opponent) : simWinner(`K${c.edition}-${r}-${i}`, p[0], p[1], true)));
      c.winners[r] = w;
      const nextKey = { o: 'q', q: 's', s: 'f' }[r];
      if (w.length > 1) c.opp[nextKey] = w[1];
      if (won) {
        c.stage++;
        const wt = m.winText || 'pasan';
        lines.push(`${wt[0].toUpperCase()}${wt.slice(1)} contra ${teamName(c.opp[nextKey])}.`);
      } else {
        c.alive = false; c.eliminatedIn = ROUND_NAMES[r].toLowerCase();
        lines.push('Eliminados de la Libertadores. Los martes y jueves pasan a ser días de Liga hasta la próxima edición.');
        finishCopa(s, d);
      }
    }
  } else if (m.comp === 'copaFinal') {
    const c = s.copa, won = gf > gc || (gf === gc && penWon);
    if (gf === gc) penLine();
    c.log.f = { first: [gf, gc], won };
    if (won) { c.champion = true; s.titles.copa++; title = 'copa'; lines.unshift('¡Campeones de la Libertadores!'); }
    else { c.eliminatedIn = 'la final'; lines.push('Subcampeones de América.'); }
    finishCopa(s, d);
  } else {
    lines.push('Amistoso: no suma para ninguna tabla, pero cuenta para el invicto.');
    const po = s.liga.playoff;
    if (s.liga.phase === 'playoffs' && po && !po.alive) playPlayoffRound(s, null, d, lines, simWinner);
  }

  const outcome = gf > gc ? 'win' : gf === gc ? 'draw' : 'loss';
  s.unbeaten = outcome === 'loss' ? 0 : s.unbeaten + 1;
  s.bestUnbeaten = Math.max(s.bestUnbeaten, s.unbeaten);
  s.history.push({ day: d, match: m, input: inp, goalsFor: gf, goalsAgainst: gc, outcome, lines, title, unbeaten: s.unbeaten });
  if (!stored) s.newActas[d] = acta;
}

function setupPlayoff(s, lines) {
  const club = s.club, sorted = sortTable(s.liga.table), t = sorted.slice(0, 8);
  const pairs = [[t[0], t[7]], [t[3], t[4]], [t[1], t[6]], [t[2], t[5]]];
  const mine = pairs.find(p => p.includes(club));
  const rival = mine ? (mine[0] === club ? mine[1] : mine[0]) : null;
  s.liga.playoff = { round: 0, pairs, alive: !!mine, opponent: rival, winners: {}, champion: null };
  s.liga.phase = 'playoffs';
  lines.push(`Terminó la fase regular: ${teamName(club)} ${sorted.indexOf(club) + 1}°.`);
  lines.push(rival ? `Playoffs: cuartos contra ${teamName(rival)}.` : 'Quedaron afuera de los playoffs.');
}

function playPlayoffRound(s, clubWon, d, lines, simWinner) {
  const club = s.club, po = s.liga.playoff;
  const w = po.pairs.map((p, i) => {
    if (clubWon !== null && p.includes(club)) {
      const rival = p[0] === club ? p[1] : p[0];
      if (!clubWon) po.alive = false;
      return clubWon ? club : rival;
    }
    return simWinner(`PO${s.liga.torneo}-${po.round}-${i}`, p[0], p[1], false);
  });
  po.winners[po.round] = w;
  if (po.round === 0) { po.round = 1; po.pairs = [[w[0], w[1]], [w[2], w[3]]]; }
  else if (po.round === 1) { po.round = 2; po.pairs = [[w[0], w[1]]]; }
  else {
    po.champion = w[0]; po.alive = false;
    if (w[0] === club) s.titles.liga++;
    s.liga.phase = 'waiting';
    s.liga.nextStart = firstWeekday(2, d + 1, s.weekday0);
    if (clubWon === null) lines.push(`Campeón de la Liga: ${teamName(w[0])}.`);
  }
  if (po.alive) {
    const mine = po.pairs.find(p => p.includes(club));
    if (mine) {
      po.opponent = mine[0] === club ? mine[1] : mine[0];
      if (clubWon !== null) lines.push(`${PO_NAMES[po.round]} contra ${teamName(po.opponent)}.`);
    }
  }
}

function finishCopa(s, d) {
  s.copa.finished = true;
  s.copa.stage = 13;
  s.copa.nextStart = firstWeekday(3, d + 28, s.weekday0);
}

// ---------- Escenarios ----------

/** Qué pasa si el club termina el día con `g` goles (0, 1 o 2). */
export function scenario(m, g, inp) {
  const sc = `${g}–${2 - g}`;
  if (m.comp === 'friendly') return `${sc} · amistoso`;
  if (m.comp === 'liga' || m.comp === 'copaGroup') return `${sc} · ${g === 2 ? '+3 pts' : g === 1 ? '+1 pt' : '0 pts'}`;
  if (m.leg === 1) return `Ida ${sc}`;
  let a = g, b = 2 - g, pre = sc;
  if (m.leg === 2 && m.firstLeg) { a += m.firstLeg[0]; b += m.firstLeg[1]; pre = `Global ${a}–${b}`; }
  if (a > b) return `${pre} · ${m.winText || 'ganan'}`;
  if (a < b) return `${pre} · eliminados`;
  return `${pre} · penales (necesitan ${penaltyNeed(inp)}, llevan ${penaltyCount(inp)})`;
}
