// Equipos y escudos simplificados (solo colores, sin escudos oficiales).
// Misma lista y fuerzas que la versión de iPhone (Engine/Teams.swift).

const t = (id, name, pattern, a, b, strength) => ({ id, name, crest: { pattern, a, b: b || '#FFFFFF' }, strength });

export const LIGA = [
  t('boc', 'Boca', 'band', '#0A2D6E', '#F5B800', 8.5),
  t('riv', 'River', 'sash', '#FFFFFF', '#D0021B', 8.6),
  t('rac', 'Racing', 'vStripes', '#6CB4EE', '#FFFFFF', 8.0),
  t('ind', 'Independiente', 'solid', '#D0021B', '#D0021B', 7.1),
  t('slo', 'San Lorenzo', 'vStripes', '#1B2C6B', '#B0102C', 7.0),
  t('vel', 'Vélez', 'ring', '#FFFFFF', '#1E4FB8', 7.5),
  t('est', 'Estudiantes', 'vStripes', '#D0021B', '#FFFFFF', 7.6),
  t('tal', 'Talleres', 'vStripes', '#0B2A6B', '#FFFFFF', 7.4),
  t('cen', 'Rosario Central', 'vStripes', '#0B3A8C', '#F5D000', 7.3),
  t('nob', "Newell's", 'half', '#D0021B', '#111111', 6.6),
  t('arg', 'Argentinos', 'sash', '#D0021B', '#FFFFFF', 7.3),
  t('lan', 'Lanús', 'solid', '#7A1E2E', '#7A1E2E', 7.2),
  t('hur', 'Huracán', 'ring', '#FFFFFF', '#D0021B', 7.0),
  t('bel', 'Belgrano', 'solid', '#6CB4EE', '#6CB4EE', 6.6),
  t('god', 'Godoy Cruz', 'vStripes', '#1E4FB8', '#FFFFFF', 6.4),
  t('dyj', 'Defensa y Justicia', 'half', '#F5D000', '#0E8A3E', 6.7),
  t('ban', 'Banfield', 'vStripes', '#0E8A3E', '#FFFFFF', 6.2),
  t('tig', 'Tigre', 'band', '#0B2A6B', '#D0021B', 6.5),
  t('pla', 'Platense', 'band', '#FFFFFF', '#6B4423', 6.6),
  t('gim', 'Gimnasia', 'band', '#FFFFFF', '#0B2A6B', 6.3),
  t('uni', 'Unión', 'vStripes', '#D0021B', '#FFFFFF', 6.4),
  t('ins', 'Instituto', 'vStripes', '#B0102C', '#FFFFFF', 6.2),
  t('bar', 'Barracas Central', 'sash', '#D0021B', '#FFFFFF', 6.2),
  t('irv', 'Ind. Rivadavia', 'solid', '#0B3A8C', '#0B3A8C', 6.3),
  t('sar', 'Sarmiento', 'solid', '#0E8A3E', '#0E8A3E', 5.9),
  t('ccb', 'Central Córdoba', 'vStripes', '#111111', '#FFFFFF', 6.0),
  t('atu', 'Atl. Tucumán', 'vStripes', '#6CB4EE', '#FFFFFF', 6.1),
  t('ald', 'Aldosivi', 'vStripes', '#0E8A3E', '#F5D000', 5.8),
  t('rie', 'Riestra', 'ring', '#111111', '#FFFFFF', 5.8),
  t('smj', 'San Martín SJ', 'vStripes', '#0E8A3E', '#111111', 5.9),
];

export const FOREIGN = [
  t('pal', 'Palmeiras', 'bottom', '#0B6B3A', '#FFFFFF', 8.5),
  t('fla', 'Flamengo', 'hStripes', '#D0021B', '#111111', 8.6),
  t('pen', 'Peñarol', 'vStripes', '#F5D000', '#111111', 7.3),
  t('oli', 'Olimpia', 'band', '#FFFFFF', '#111111', 7.0),
  t('ldu', 'LDU Quito', 'ring', '#FFFFFF', '#D0021B', 7.4),
  t('flu', 'Fluminense', 'vStripes', '#7A1E2E', '#0E8A3E', 7.8),
  t('nac', 'Nacional', 'bottom', '#FFFFFF', '#0B2A6B', 7.4),
  t('bot', 'Botafogo', 'vStripes', '#111111', '#FFFFFF', 7.9),
  t('cer', 'Cerro Porteño', 'vStripes', '#0B2A6B', '#D0021B', 7.0),
  t('sao', 'São Paulo', 'band', '#FFFFFF', '#D0021B', 7.7),
  t('idv', 'Ind. del Valle', 'band', '#0B2A6B', '#111111', 7.5),
  t('atn', 'Atl. Nacional', 'vStripes', '#0E8A3E', '#FFFFFF', 7.4),
  t('uch', 'U. de Chile', 'bottom', '#0B3A8C', '#D0021B', 7.0),
  t('bol', 'Bolívar', 'solid', '#6CB4EE', '#6CB4EE', 6.8),
  t('col', 'Colo-Colo', 'ring', '#FFFFFF', '#111111', 7.1),
  t('cam', 'Atlético Mineiro', 'vStripes', '#111111', '#FFFFFF', 7.8),
];

export const ARGENTINE_COPA = ['boc', 'riv', 'rac', 'est', 'vel', 'tal', 'cen', 'arg', 'lan'];

const BY_ID = Object.fromEntries([...LIGA, ...FOREIGN].map(x => [x.id, x]));
export const LIGA_IDS = LIGA.map(x => x.id);

export const info = id => BY_ID[id] || { id, name: id, crest: { pattern: 'solid', a: '#888888', b: '#888888' }, strength: 6 };
export const teamName = id => info(id).name;
export const strength = id => info(id).strength;

const CLASSICS = {
  boc: 'riv', riv: 'boc', rac: 'ind', ind: 'rac', slo: 'hur', hur: 'slo', est: 'gim', gim: 'est',
  cen: 'nob', nob: 'cen', tal: 'bel', bel: 'tal', ban: 'lan', lan: 'ban', god: 'irv', irv: 'god',
};
export const classicOf = club => CLASSICS[club] || null;

/** Fondo CSS del escudo simplificado. */
export function crestCSS(id) {
  const { pattern, a, b } = info(id).crest;
  switch (pattern) {
    case 'vStripes': return `background:repeating-linear-gradient(90deg,${a} 0 25%,${b} 25% 50%)`;
    case 'hStripes': return `background:repeating-linear-gradient(180deg,${a} 0 20%,${b} 20% 40%)`;
    case 'band': return `background:linear-gradient(180deg,${a} 0 36%,${b} 36% 64%,${a} 64%)`;
    case 'sash': return `background:linear-gradient(135deg,${a} 0 38%,${b} 38% 62%,${a} 62%)`;
    case 'half': return `background:linear-gradient(90deg,${a} 50%,${b} 50%)`;
    case 'bottom': return `background:linear-gradient(180deg,${a} 0 66%,${b} 66%)`;
    case 'ring': return `background:${a};box-shadow:inset 0 0 0 3px ${b},0 0 0 1.5px rgba(255,255,255,.25)`;
    default: return `background:${a}`;
  }
}
