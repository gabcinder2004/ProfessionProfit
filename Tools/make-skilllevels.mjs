// Builds ProfessionProfit's SkillLevels.lua from WoW Forever's client tables (wago.tools, branch wowf).
// Usage: node make-skilllevels.mjs <csv dir> <out.lua>
import { readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

function parseCsv(text) {
  const rows = []; let row = []; let field = ''; let quoted = false;
  for (let i = 0; i < text.length; i++) {
    const ch = text[i];
    if (quoted) {
      if (ch === '"' && text[i + 1] === '"') { field += '"'; i++; }
      else if (ch === '"') quoted = false;
      else field += ch;
    } else if (ch === '"') quoted = true;
    else if (ch === ',') { row.push(field); field = ''; }
    else if (ch === '\n' || ch === '\r') {
      if (ch === '\r' && text[i + 1] === '\n') i++;
      row.push(field); rows.push(row); row = []; field = '';
    } else field += ch;
  }
  if (field !== '' || row.length) { row.push(field); rows.push(row); }
  const [header, ...body] = rows.filter((r) => !(r.length === 1 && r[0] === ''));
  return body.map((r) => Object.fromEntries(header.map((n, i) => [n, r[i] ?? ''])));
}

const [dir, out] = process.argv.slice(2);
const load = (name) => parseCsv(readFileSync(join(dir, name + '.csv'), 'utf8'));
const n = (v) => Number(v) || 0;

const LEARN_SPELL = 36;

// Recipe spell -> yellow, grey (crafting recipes only: those with a skill-up range).
const ranges = new Map();
for (const a of load('SkillLineAbility')) {
  const spell = n(a.Spell), yellow = n(a.TrivialSkillLineRankLow), grey = n(a.TrivialSkillLineRankHigh);
  if (spell && grey > 0 && !ranges.has(spell)) ranges.set(spell, { yellow, grey, line: n(a.SkillLine) });
}

// Recipe items: item -> required skill and rank.
const items = new Map();
for (const it of load('ItemSparse')) {
  if (n(it.RequiredSkill) > 0) items.set(n(it.ID), { skill: n(it.RequiredSkill), rank: n(it.RequiredSkillRank) });
}
const effectSpell = new Map(load('ItemEffect').map((e) => [n(e.ID), n(e.SpellID)]));
const learns = new Map(); // learn spell -> recipe spell
for (const e of load('SpellEffect')) {
  if (n(e.Effect) === LEARN_SPELL && n(e.EffectTriggerSpell)) learns.set(n(e.SpellID), n(e.EffectTriggerSpell));
}
// Recipe spell -> lowest rank any recipe item asks for, and that item.
const learnAt = new Map();
for (const x of load('ItemXItemEffect')) {
  const item = items.get(n(x.ItemID));
  if (!item) continue;
  const eff = effectSpell.get(n(x.ItemEffectID));
  const recipe = ranges.has(eff) ? eff : learns.get(eff);
  const range = recipe && ranges.get(recipe);
  if (!range || range.line !== item.skill) continue;
  const prev = learnAt.get(recipe);
  if (!prev || item.rank < prev.rank) learnAt.set(recipe, { rank: item.rank, item: n(x.ItemID) });
}

const lines = [];
let withLearn = 0;
for (const [spell, r] of [...ranges].sort((a, b) => a[0] - b[0])) {
  const l = learnAt.get(spell);
  if (l) withLearn++;
  lines.push(l ? `[${spell}]={${r.yellow},${r.grey},${l.rank},${l.item}}` : `[${spell}]={${r.yellow},${r.grey}}`);
}
const chunks = [];
for (let i = 0; i < lines.length; i += 8) chunks.push(lines.slice(i, i + 8).join(', '));
writeFileSync(out, [
  '-- ProfessionProfit: skill levels of every crafting recipe, from WoW Forever\'s client data',
  '-- (wago.tools, branch wowf: SkillLineAbility, ItemSparse, ItemEffect, ItemXItemEffect, SpellEffect).',
  '-- Generated - don\'t edit by hand.',
  '-- SKILL_LEVELS[recipeID] = { yellow, grey, learnRank, recipeItemID }: the skill a recipe turns yellow and',
  '-- grey at (green is halfway), and for recipes taught by an item, the skill that item needs to learn it.',
  '-- Trainer recipes have no learnRank in the client data.',
  '',
  'local ADDON, ns = ...',
  'ns.SKILL_LEVELS = {',
  ...chunks.map((c) => '  ' + c + ','),
  '}',
  '',
].join('\r\n'));
console.log(`recipes ${ranges.size}, with a recipe item ${withLearn}`);
for (const s of [18401, 18560, 12092, 3914]) console.log(s, JSON.stringify(ranges.get(s)), JSON.stringify(learnAt.get(s)));
