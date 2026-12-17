#!/usr/bin/env node
/**
 * The contract, contract/v1.json, against the code that serves it (Magic CRM PRD 0045 D14): the
 * Magic CRM API build's pages and the records the Magic CRM Sync build sends must hold exactly its
 * fields, so that the two transports cannot drift apart, nor either from what a partner reads in the
 * contract. A contract described only in prose would drift from the pages the first time a field is
 * added.
 *
 *   node scripts/contract.mjs     # exits 1 and says what differs
 *
 * Read from the AL as text: an API page's `field(name; ...)` and `part(name; "Page")` in its layout,
 * and the keys `Json.Add('name', ...)` of each procedure of codeunit Magic CRM Records.
 */
import { readFileSync, readdirSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

export const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');

// Keys a record sends that are not fields: the etag Magic CRM keeps (it stands for systemRowVersion),
// and a quote's lines, which the writer answers with after making a quote (never read).
const NOT_FIELDS = new Set(['@odata.etag', 'salesQuoteLines']);

/** The API pages in a folder: { name, entitySet, fields: [..], parts: { name: pageName } }. */
export const readPages = (dir) => readdirSync(dir).filter((f) => f.endsWith('.Page.al')).map((f) => {
	const al = readFileSync(join(dir, f), 'utf8');
	const name = al.match(/^page\s+\d+\s+"([^"]+)"/m)?.[1];
	const entitySet = al.match(/^\s*EntitySetName\s*=\s*'([^']+)'/m)?.[1];
	// From the layout on: the fields and parts are there, and nothing after it is a field.
	const layout = al.slice(al.indexOf('layout'));
	const fields = [...layout.matchAll(/^\s*field\((\w+);/gm)].map((m) => m[1]);
	const parts = Object.fromEntries([...layout.matchAll(/^\s*part\((\w+);\s*"([^"]+)"\)/gm)].map((m) => [m[1], m[2]]));
	return { file: f, name, entitySet, fields, parts, api: /PageType\s*=\s*API\b/.test(al) };
}).filter((p) => p.api);

/** The keys each procedure of Magic CRM Records adds: { CustomerJson: [..], ... }. */
export const readRecords = (al) => {
	const out = {};
	const starts = [...al.matchAll(/^\s*(?:local\s+)?procedure\s+(\w+)\(/gm)];
	starts.forEach((m, i) => {
		const body = al.slice(m.index, starts[i + 1]?.index ?? al.length);
		out[m[1]] = [...new Set([...body.matchAll(/Json\.Add\('([^']+)'/g)].map((k) => k[1]))];
	});
	return out;
};

const diff = (what, have, want) => {
	const h = new Set(have), w = new Set(want);
	const extra = [...h].filter((x) => !w.has(x)), missing = [...w].filter((x) => !h.has(x));
	const out = [];
	if (missing.length) out.push(`${what} lacks ${missing.join(', ')}`);
	if (extra.length) out.push(`${what} has ${extra.join(', ')}, which the contract does not`);
	return out;
};

const pushFields = (fields) => Object.entries(fields).filter(([, f]) => f.push !== false).map(([k]) => k);

/** Every difference between the contract and the code, as sentences. */
export const problems = ({ contract, pages, records }) => {
	const out = [];
	const bySet = Object.fromEntries(pages.map((p) => [p.entitySet, p]));
	const byName = Object.fromEntries(pages.map((p) => [p.name, p]));
	const expanded = new Set();

	for (const [set, entity] of Object.entries(contract.entities)) {
		const page = bySet[set];
		if (!page) {
			out.push(`no API page serves ${set}`);
		} else {
			out.push(...diff(`page ${page.name} (${set})`, page.fields, Object.keys(entity.fields)));
			out.push(...diff(`page ${page.name}'s expansions`, Object.keys(page.parts), Object.keys(entity.expand ?? {})));
			for (const [name, ex] of Object.entries(entity.expand ?? {})) {
				const part = byName[page.parts[name]];
				if (!part) continue;
				expanded.add(part.entitySet);
				if (ex.entity) {
					if (part.entitySet !== ex.entity) out.push(`${set}'s ${name} is page ${part.name}, not ${ex.entity}'s`);
				} else {
					out.push(...diff(`page ${part.name} (${set}/${name})`, part.fields, Object.keys(ex.fields)));
				}
			}
		}
		if (entity.record) {
			const keys = records[entity.record];
			if (!keys) {
				out.push(`Magic CRM Records has no ${entity.record} for ${set}`);
			} else {
				const want = [...pushFields(entity.fields), ...Object.keys(entity.expand ?? {})];
				out.push(...diff(`Magic CRM Records.${entity.record} (${set})`, keys.filter((k) => !NOT_FIELDS.has(k)), want));
			}
		}
		for (const [name, ex] of Object.entries(entity.expand ?? {})) {
			if (!ex.record) continue;
			const keys = records[ex.record];
			if (!keys) out.push(`Magic CRM Records has no ${ex.record} for ${set}/${name}`);
			else out.push(...diff(`Magic CRM Records.${ex.record} (${set}/${name})`, keys.filter((k) => !NOT_FIELDS.has(k)), pushFields(ex.fields)));
		}
	}
	const info = bySet.syncInfo;
	if (!info) out.push('no API page serves syncInfo');
	else out.push(...diff(`page ${info.name} (syncInfo)`, info.fields, Object.keys(contract.syncInfo.fields)));

	for (const p of pages) {
		if (p.entitySet !== 'syncInfo' && !contract.entities[p.entitySet] && !expanded.has(p.entitySet)) {
			out.push(`page ${p.name} serves ${p.entitySet}, which the contract does not have`);
		}
	}
	return out;
};

export const load = (root = ROOT) => ({
	contract: JSON.parse(readFileSync(join(root, 'contract', 'v1.json'), 'utf8')),
	pages: readPages(join(root, 'src', 'api')),
	records: readRecords(readFileSync(join(root, 'src', 'core', 'MagicCRMRecords.Codeunit.al'), 'utf8')),
});

if (import.meta.main) {
	const found = problems(load());
	for (const p of found) console.error(`contract: ${p}`);
	if (found.length) process.exit(1);
	console.log('ok  the API pages and Magic CRM Records hold exactly contract/v1.json');
}
