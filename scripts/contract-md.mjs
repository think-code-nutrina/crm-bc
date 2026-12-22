#!/usr/bin/env node
/**
 * docs/contract.md, the contract as tables a person reads: written from contract/v1.json, never by
 * hand, so the two cannot say different things. The JSON stays the source (scripts/contract.mjs
 * holds the pages to it); this is its rendering. Rejected: a table kept by hand in docs/api.md, which
 * would drift from the JSON the first time a field changes, with nothing to notice.
 *
 *   node scripts/contract-md.mjs           # exits 1 when docs/contract.md is not what the JSON says
 *   node scripts/contract-md.mjs --write   # writes it
 */
import { readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { ROOT } from './contract.mjs';

export const TARGET = join(ROOT, 'docs', 'contract.md');

// Prose from the JSON, as markdown shows it: a pipe would end a table cell and a line break its row;
// <cursor> would be taken for an HTML tag and vanish, and _xHHHH_ or * would turn into emphasis.
const cell = (s) => String(s ?? '').replace(/[|<>_*]/g, '\\$&').replace(/\s*\n\s*/g, ' ');
const code = (s) => `\`${s}\``;

const fieldRows = (fields) => [
	'| Field | Type | Why Magic CRM reads it |',
	'| --- | --- | --- |',
	...Object.entries(fields).map(([name, f]) =>
		`| ${code(name)} | ${cell(f.type?.replace(/^Edm\./, ''))} | ${cell(f.why)}${f.push === false ? ' *(API only)*' : ''} |`),
];

/** The markdown for a contract. */
export const render = (c) => {
	const sets = Object.entries(c.entities);
	const out = [
		`# The contract, version ${c.contractVersion}`,
		'',
		`Generated from [\`contract/v1.json\`](../contract/v1.json) by \`node scripts/contract-md.mjs --write\`;`,
		'do not edit it by hand. The JSON is the source, and the build checks the pages against it.',
		'',
		cell(c.description),
		'',
		`Route: ${code(c.route)}, with publisher ${code(c.publisher)}, group ${code(c.group)} and version ${code(c.version)}.`,
		'',
		'Types are OData\'s (`Edm.` left out). A field marked *(API only)* is served by the Magic CRM API',
		'pages and not sent by the Magic CRM Sync extension.',
		'',
		'## Contents',
		'',
		'| Entity set | Business Central table | What is served | Cursor |',
		'| --- | --- | --- | --- |',
		...sets.map(([set, e]) => `| [${code(set)}](#${set.toLowerCase()}) | ${cell(e.table)} | ${cell(e.scope)} | ${cell(e.cursor)} |`),
		`| [${code('syncInfo')}](#syncinfo) | - | what the implementation serves | - |`,
		'',
		'## Conventions',
		'',
		...Object.entries(c.conventions).map(([k, v]) => `- **${k}**: ${cell(v)}`),
		'',
		'## Cursors',
		'',
		'| Read | Cursor |',
		'| --- | --- |',
		...Object.entries(c.cursors).map(([k, v]) => `| ${code(k)} | ${cell(v)} |`),
		'',
	];
	for (const [set, e] of sets) {
		out.push(`## ${set}`, '', cell(e.why), '', `- **Table**: ${cell(e.table)}`, `- **Served**: ${cell(e.scope)}`, `- **Cursor**: ${cell(e.cursor)}`, '', ...fieldRows(e.fields), '');
		for (const [name, x] of Object.entries(e.expand ?? {})) {
			out.push(`### ${set} / ${name}`, '', `\`$expand=${name}\`: ${cell(x.why)}.`, '');
			out.push(...(x.fields ? fieldRows(x.fields) : [`The fields of [${code(x.entity)}](#${x.entity.toLowerCase()}).`]), '');
		}
	}
	out.push('## syncInfo', '', cell(c.syncInfo.why), '', ...fieldRows(c.syncInfo.fields), '');
	return out.join('\n');
};

if (import.meta.main) {
	const want = render(JSON.parse(readFileSync(join(ROOT, 'contract', 'v1.json'), 'utf8')));
	if (process.argv.includes('--write')) {
		writeFileSync(TARGET, want);
		console.log('wrote docs/contract.md');
	} else {
		let have = '';
		try { have = readFileSync(TARGET, 'utf8'); } catch {}
		if (have !== want) {
			console.error('contract: docs/contract.md is not what contract/v1.json says; run node scripts/contract-md.mjs --write');
			process.exit(1);
		}
		console.log('ok  docs/contract.md is contract/v1.json');
	}
}
