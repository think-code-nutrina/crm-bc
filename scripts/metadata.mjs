#!/usr/bin/env node
/**
 * The contract is OData's own description of the route, its $metadata (CSDL 4.0), as the Magic CRM
 * API serves it: contract/metadata-v1.0.xml, and the same document in OData's JSON form,
 * contract/metadata-v1.0.json. Every OData client reads them, and a partner who builds their own
 * implementation serves the same document. They replace contract/v1.json, a format of our own
 * (owner, 2026-12-27: documents follow standards where one exists); why Magic CRM reads each field,
 * and each set's scope and cursor, are in docs/contract.md, checked against these.
 *
 *   node scripts/metadata.mjs     # exits 1 when the two forms say different things
 *
 * Refreshed from a Business Central with the API installed: node tests/metadata.mjs. The API pages
 * and Magic CRM Records are held to the metadata by scripts/contract.mjs.
 */
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { dirname, resolve } from 'node:path';

export const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');
export const VERSION = '1.0';
export const XML = join(ROOT, 'contract', `metadata-v${VERSION}.xml`);
export const JSON_FILE = join(ROOT, 'contract', `metadata-v${VERSION}.json`);

// Sets Business Central adds to every API route; served, kept in the files, and not the contract's.
export const BC_OWN = new Set(['entityDefinitions', 'companies', 'subscriptions', 'externaleventsubscriptions',
	'externalbusinesseventdefinitions', 'apicategoryroutes']);

const attr = (tag, name) => tag.match(new RegExp(`\\b${name}="([^"]*)"`))?.[1];

/**
 * { sets: { entitySet: typeName }, types: { typeName: { fields: [..], navigation: [..] } } } from the
 * XML form. Read as text: the document is Business Central's, regular, and a parser would be the
 * repository's first dependency.
 */
export function parseXml(xml) {
	const types = {};
	for (const [, open, body] of xml.matchAll(/<EntityType\b([^>]*)>([\s\S]*?)<\/EntityType>/g)) {
		types[attr(open, 'Name')] = {
			fields: [...body.matchAll(/<Property\b[^>]*>/g)].map(([p]) => attr(p, 'Name')),
			fieldTypes: Object.fromEntries([...body.matchAll(/<Property\b[^>]*>/g)].map(([p]) => [attr(p, 'Name'), attr(p, 'Type')])),
			navigation: [...body.matchAll(/<NavigationProperty\b[^>]*>/g)].map(([p]) => attr(p, 'Name'))
		};
	}
	const sets = {};
	for (const [tag] of xml.matchAll(/<EntitySet\b[^>]*>/g)) sets[attr(tag, 'Name')] = attr(tag, 'EntityType')?.split('.').pop();
	return { sets, types };
}

/** The same from the JSON form (OData CSDL JSON). */
export function parseJson(doc) {
	const types = {}, sets = {};
	for (const [ns, schema] of Object.entries(doc)) {
		if (ns.startsWith('$')) continue;
		for (const [name, el] of Object.entries(schema)) {
			if (el?.$Kind === 'EntityType') {
				const members = Object.entries(el).filter(([k]) => !k.startsWith('$') && !k.startsWith('@'));
				types[name] = {
					fields: members.filter(([, m]) => m.$Kind !== 'NavigationProperty').map(([k]) => k),
					navigation: members.filter(([, m]) => m.$Kind === 'NavigationProperty').map(([k]) => k)
				};
			}
			if (el?.$Kind === 'EntityContainer') {
				for (const [set, s] of Object.entries(el)) if (s?.$Collection) sets[set] = s.$Type.split('.').pop();
			}
		}
	}
	return { sets, types };
}

/** The contract's sets: what the metadata serves, less Business Central's own. { set: { fields, navigation } } */
export const ours = (m) => Object.fromEntries(Object.entries(m.sets).filter(([s]) => !BC_OWN.has(s))
	.map(([s, t]) => [s, m.types[t] ?? { fields: [], navigation: [] }]));

export const load = () => ({
	xml: parseXml(readFileSync(XML, 'utf8')),
	json: parseJson(JSON.parse(readFileSync(JSON_FILE, 'utf8')))
});

/** Where the two forms differ; empty when they say the same. */
export function problems({ xml, json }) {
	const out = [];
	const a = ours(xml), b = ours(json);
	for (const s of new Set([...Object.keys(a), ...Object.keys(b)])) {
		if (!a[s]) { out.push(`${s} is in the JSON and not the XML`); continue; }
		if (!b[s]) { out.push(`${s} is in the XML and not the JSON`); continue; }
		for (const k of ['fields', 'navigation']) {
			if (a[s][k].join() !== b[s][k].join()) out.push(`${s}'s ${k} differ: XML ${a[s][k].join(',')}; JSON ${b[s][k].join(',')}`);
		}
	}
	return out;
}

if (import.meta.main) {
	const found = problems(load());
	for (const p of found) console.error(`metadata: ${p}`);
	if (found.length) {
		console.error('the two forms of the metadata differ: refresh both from a Business Central (node tests/metadata.mjs)');
		process.exitCode = 1;
	} else console.log(`ok  contract/metadata-v${VERSION}.xml and .json say the same`);
}
