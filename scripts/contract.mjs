#!/usr/bin/env node
/**
 * The contract, contract/metadata-v1.0.xml (OData's $metadata of the route, scripts/metadata.mjs),
 * against the code that serves it (Magic CRM PRD 0045 D14): the Magic CRM API build's pages must
 * serve exactly its sets and fields, and the records the Magic CRM Sync build sends must hold the
 * same fields, less the few only the API serves, so that the two transports cannot drift apart, nor
 * either from what a partner reads in the contract.
 *
 *   node scripts/contract.mjs     # exits 1 and says what differs
 *
 * Read from the AL as text: an API page's `field(name; ...)` and `part(name; "Page")` in its layout,
 * and the keys `Json.Add('name', ...)` of each procedure of codeunit Magic CRM Records.
 */
import { readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';

import { ROOT, XML, ours, parseXml } from './metadata.mjs';

export { ROOT };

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

/**
 * What Magic CRM Sync sends for each set: the procedure of Magic CRM Records that writes it, and the
 * fields only the API serves (an API page's OData key, and systemRowVersion, which push sends as
 * @odata.etag). Kept here, beside the check, since the metadata describes the API alone.
 */
export const PUSH = {
	customers: { record: 'CustomerJson', apiOnly: ['systemRowVersion'] },
	contactsInformation: { record: 'ContactLink', apiOnly: ['id'] },
	contacts: { record: 'ContactJson', apiOnly: ['systemRowVersion'] },
	items: { record: 'ItemJson', apiOnly: ['systemRowVersion'] },
	salesOrders: { record: 'DocumentJson', apiOnly: ['systemRowVersion'] },
	salesOrderLines: { record: 'LineJson', apiOnly: ['id', 'documentId', 'systemRowVersion'] },
	itemLedgerEntries: { record: 'LedgerJson', apiOnly: ['id', 'systemRowVersion'] },
	openCustomerEntries: { record: 'CustomerEntryJson', apiOnly: ['id', 'systemRowVersion'] },
	dimensions: { record: 'DimensionJson', apiOnly: ['id'] },
	dimensionValues: { record: 'DimensionValueJson', apiOnly: ['id'] },
	customerDimensions: { record: 'DefaultDimensionJson', apiOnly: ['id'] },
	salespeople: { record: 'SalespersonJson', apiOnly: ['id'] },
	companyInformation: { record: 'CompanyInformationJson', apiOnly: ['id'] }
	// salesQuotes and syncInfo: the API's alone; push sweeps quotes by id and has no syncInfo.
};

/** Every difference between the contract and the code, as sentences. */
export const problems = ({ metadata, pages, records }) => {
	const out = [];
	const sets = ours(metadata);
	const bySet = Object.fromEntries(pages.map((p) => [p.entitySet, p]));
	const byName = Object.fromEntries(pages.map((p) => [p.name, p]));

	for (const [set, type] of Object.entries(sets)) {
		const page = bySet[set];
		if (!page) { out.push(`no API page serves ${set}`); continue; }
		out.push(...diff(`page ${page.name} (${set})`, page.fields, type.fields));
		for (const [part, pageName] of Object.entries(page.parts)) {
			if (!type.navigation.includes(part)) out.push(`page ${page.name}'s part ${part} is not a navigation property of ${set} in the contract`);
			if (!byName[pageName]) out.push(`page ${page.name}'s part ${part} is page ${pageName}, which is not an API page`);
		}
		// A navigation property named for one of the contract's sets is an expansion the page must
		// offer; the others (salesOrder's customer, customerDimension's dimensionValue) Business
		// Central derives from table relations, and Magic CRM does not use them.
		for (const nav of type.navigation) if (sets[nav] && !page.parts[nav]) out.push(`page ${page.name}'s expansions lack ${nav}`);
		const push = PUSH[set];
		if (!push) continue;
		const keys = records[push.record];
		if (!keys) { out.push(`Magic CRM Records has no ${push.record} for ${set}`); continue; }
		const want = [...type.fields.filter((f) => !push.apiOnly.includes(f)), ...Object.keys(page.parts)];
		out.push(...diff(`Magic CRM Records.${push.record} (${set})`, keys.filter((k) => !NOT_FIELDS.has(k)), want));
	}
	for (const p of pages) if (!sets[p.entitySet]) out.push(`page ${p.name} serves ${p.entitySet}, which the contract does not have`);
	for (const set of Object.keys(PUSH)) if (!sets[set]) out.push(`PUSH names ${set}, which the contract does not have`);
	return out;
};

export const load = (root = ROOT) => ({
	metadata: parseXml(readFileSync(XML, 'utf8')),
	pages: readPages(join(root, 'src', 'api')),
	records: readRecords(readFileSync(join(root, 'src', 'core', 'MagicCRMRecords.Codeunit.al'), 'utf8')),
});

if (import.meta.main) {
	const found = problems(load());
	for (const p of found) console.error(`contract: ${p}`);
	if (found.length) process.exit(1);
	console.log('ok  the API pages and Magic CRM Records hold exactly the contract (contract/metadata-v1.0.xml)');
}
