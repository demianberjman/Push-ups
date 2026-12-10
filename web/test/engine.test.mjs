// Tests del motor (los mismos que corre la versión de iPhone). Correr con: node --test web/test
import test from 'node:test';
import assert from 'node:assert/strict';
import {
  seeded, Sim, dayInput, clubGoals, penaltyNeed, penaltyCount, makeFixture, buildSeason,
  weekdayOf, newCopa, sortTable, upcoming, preview, scenario,
} from '../js/engine.js';
import { LIGA_IDS } from '../js/teams.js';

const win = dayInput(100, 50, 100, 50);
const draw = dayInput(70, 50, 100, 50);
const loss = dayInput(30, 20, 100, 50);
const MONDAY = 2;
const close = (a, b) => assert.ok(Math.abs(a - b) < 1e-12, `${a} ≠ ${b}`);

test('azar igual al prototipo y a la app de iPhone', () => {
  const r = seeded('L1-0-3');
  close(r(), 0.7531749051995575); close(r(), 0.8582041913177818); close(r(), 0.23765977029688656);
  const r2 = seeded('Club de las 100 ñ');
  close(r2(), 0.8820825819857419); close(r2(), 0.8669745619408786);
});

test('simulación igual al prototipo', () => {
  assert.deepEqual(Sim.match('riv', 'rac', 'L1-0-1'), [3, 1]);
  assert.deepEqual(Sim.match('boc', 'smj', 'G1-2'), [4, 0]);
  assert.deepEqual(Sim.match('pal', 'fla', 'K1-o-1i'), [0, 3]);
  assert.deepEqual(Sim.match('rac', 'riv', 'x'), [1, 1]);
});

test('regla de goles y penales', () => {
  assert.equal(clubGoals(win), 2);
  assert.equal(clubGoals(draw), 1);
  assert.equal(clubGoals(loss), 0);
  assert.equal(penaltyNeed(win), 113);
  assert.equal(penaltyCount(dayInput(55, 50, 100, 50)), 105);
});

test('fixture: 16 fechas y el clásico en la 15', () => {
  const f = makeFixture(1, 'boc');
  assert.equal(f.length, 16);
  assert.ok(f[14].some(p => p.includes('boc') && p.includes('riv')));
  for (const round of f) assert.equal(new Set(round.flat()).size, 30);
});

test('determinístico', () => {
  const days = Array.from({ length: 60 }, (_, i) => (i % 5 === 0 ? draw : win));
  const a = buildSeason('boc', MONDAY, days), b = buildSeason('boc', MONDAY, days);
  assert.deepEqual(sortTable(a.liga.table), sortTable(b.liga.table));
  assert.deepEqual(a.history.map(h => h.goalsFor), b.history.map(h => h.goalsFor));
});

test('Copa martes y jueves', () => {
  const s = buildSeason('boc', MONDAY, Array(7).fill(win));
  const comps = s.history.map(h => h.match.comp);
  assert.deepEqual(comps.slice(0, 5), ['liga', 'copaGroup', 'liga', 'copaGroup', 'liga']);
});

test('ganando todo se ganan las dos copas, final un sábado', () => {
  const s = buildSeason('boc', MONDAY, Array(45).fill(win));
  assert.ok(s.copa.champion);
  assert.equal(s.titles.copa, 1);
  assert.ok(s.titles.liga >= 1);
  assert.ok(!s.history.some(h => h.outcome === 'loss'));
  const final = s.history.find(h => h.match && h.match.comp === 'copaFinal');
  assert.equal(weekdayOf(final.day, MONDAY), 7);
  const copaDays = s.history.filter(h => h.match && h.match.comp.startsWith('copa')).map(h => h.day);
  assert.equal(copaDays.length, 13);
  assert.ok(copaDays.at(-1) - copaDays[0] <= 42);
});

test('sin argentinos en el grupo de la Copa', () => {
  for (let e = 1; e <= 5; e++) {
    const c = newCopa(e, 1, 'boc');
    assert.ok(c.group.slice(1).every(x => !LIGA_IDS.includes(x)));
    assert.equal(new Set(c.bracket).size, 16);
    assert.ok(c.group.slice(1).every(x => !c.bracket.includes(x)));
  }
});

test('la próxima Copa espera 4 semanas', () => {
  const s = buildSeason('boc', MONDAY, Array(30).fill(loss));
  const lastGroup = s.history.filter(h => h.match && h.match.comp === 'copaGroup').at(-1);
  assert.ok(s.copa.finished);
  const wait = s.copa.nextStart - lastGroup.day;
  assert.ok(wait >= 28 && wait < 35);
});

test('comodín: no se juega y no corta el invicto', () => {
  const days = Array(5).fill(win).map(x => ({ ...x }));
  days[2].rest = true;
  const s = buildSeason('boc', MONDAY, days);
  assert.equal(s.history[2].outcome, 'rest');
  assert.equal(s.unbeaten, 4);
  assert.equal(s.liga.fecha + s.copa.stage, 4);
});

test('el acta guardada manda', () => {
  const days = Array(3).fill(win);
  const base = buildSeason('boc', MONDAY, days);
  const acta = { ...base.newActas[0], club: { home: 0, away: 2, winner: null } };
  const s = buildSeason('boc', MONDAY, days, { 0: acta });
  assert.equal(s.history[0].outcome, 'loss');
});

test('penales en un cruce', () => {
  const days = Array.from({ length: 30 }, (_, d) => {
    const wd = weekdayOf(d, MONDAY);
    return d >= 21 && (wd === 3 || wd === 5) ? dayInput(80, 50, 100, 50) : win;
  });
  const s = buildSeason('boc', MONDAY, days);
  assert.equal(s.copa.log.o.won, true);
});

test('vista previa y próximos partidos no cambian la temporada', () => {
  const s = buildSeason('boc', MONDAY, Array(10).fill(win));
  const before = JSON.stringify(s);
  const m = preview(s, 10);
  const next = upcoming(s, 10, 3, win);
  assert.equal(JSON.stringify(s), before);
  assert.equal(next.length, 3);
  assert.ok(scenario(m, 2, win).length > 0);
});
