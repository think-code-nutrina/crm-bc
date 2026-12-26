#!/usr/bin/env node
/**
 * docs/contract.md says what the contract's metadata cannot (scripts/metadata.mjs): why Magic CRM
 * reads each field, what each set serves and how it is read. It is written by hand, in Markdown, and
 * held here to the metadata: a section for every entity set (`## set`, or `### parent / set` for one
 * read through $expand), whose table names exactly the set's fields with their types, and marks
 * *(API only)* exactly the fields Magic CRM Sync does not send (scripts/contract.mjs's PUSH). Its curl
 * examples are held to the metadata too: each reads a set it has, by fields it has, expanding only
 * what it can, and every set read on its own has one. Until
 * 2026-12-27 the page was generated from contract/v1.json, a format of our own, now dropped for the
 * standard metadata; the reasons it carried moved here.
 *
 *   node scripts/contract-md.mjs     # exits 1 and says what differs
 */
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { ROOT, XML, ours, parseXml } from './metadata.mjs';
import { PUSH } from './contract.mjs';

export const TARGET = join(ROOT, 'docs', 'contract.md');

/** { set: [{ name, type, apiOnly }] } from the page's sections and their field tables. */
export function readPage(md) {
	const out = {};
	let set;
	for (const line of md.split('\n')) {
		const heading = line.match(/^#{2,3}\s+(?:\w+\s*\/\s*)?(\w+)\s*$/);
		if (heading) { set = heading[1]; continue; }
		const row = line.match(/^\|\s*`(\w+)`\s*\|\s*([^|]+?)\s*\|(.*)\|\s*$/);
		if (set && row) (out[set] ??= []).push({ name: row[1], type: row[2], apiOnly: /\*\(API only\)\*/.test(row[3]) });
	}
	return out;
}

/**
 * The page's example requests: [{ set, params: { $filter: '...', ... } }], from each
 * `curl ... "$C/<set>"` and the `--data-urlencode '$option=value'` lines that follow it.
 */
export function readRequests(md) {
	const out = [];
	for (const line of md.split('\n')) {
		const call = line.match(/^curl\b.*"\$C\/(\w+)"/);
		if (call) { out.push({ set: call[1], params: {} }); continue; }
		// '$option=value', or "\$option=value" when the value holds a ' (a quoted code).
		const option = line.match(/^\s+--data-urlencode (?:'\$(\w+)=([^']*)'|"\\\$(\w+)=([^"]*)")/);
		if (option && out.length) out.at(-1).params[`$${option[1] ?? option[3]}`] = option[2] ?? option[4];
	}
	return out;
}

/** The fields a request names: in $select and $orderby, and before each operator of $filter. */
const named = (params) => [
	...(params.$select?.split(',') ?? []), ...(params.$orderby?.split(',') ?? []).map((o) => o.trim().split(/\s+/)[0]),
	...[...(params.$filter ?? '').matchAll(/(\w+)\s+(?:eq|ne|gt|ge|lt|le)\s/g)].map((m) => m[1])
].map((f) => f.trim());

/** Every difference between the page and the metadata, as sentences. */
export function problems({ metadata, page, requests = [] }) {
	const out = [];
	const sets = ours(metadata);
	for (const [set, type] of Object.entries(sets)) {
		const rows = page[set];
		if (!rows) { out.push(`docs/contract.md has no section with ${set}'s fields`); continue; }
		const named = rows.map((r) => r.name);
		for (const f of type.fields) if (!named.includes(f)) out.push(`docs/contract.md's ${set} lacks ${f}`);
		for (const r of rows) {
			if (!type.fields.includes(r.name)) { out.push(`docs/contract.md's ${set} has ${r.name}, which the contract does not`); continue; }
			const t = type.fieldTypes[r.name]?.replace(/^(Edm|Microsoft\.NAV)\./, '');
			if (r.type.replace(/ \(enum\)$/, '') !== t) out.push(`docs/contract.md's ${set}.${r.name} is ${r.type}; the contract says ${t}`);
			const apiOnly = PUSH[set]?.apiOnly.includes(r.name) ?? false;
			if (PUSH[set] && r.apiOnly !== apiOnly) out.push(`docs/contract.md's ${set}.${r.name} is ${r.apiOnly ? '' : 'not '}marked (API only); Magic CRM Sync ${apiOnly ? 'does not send' : 'sends'} it`);
		}
	}
	for (const set of Object.keys(page)) if (!sets[set]) out.push(`docs/contract.md has a table for ${set}, which the contract does not have`);
	for (const { set, params } of requests) {
		const type = sets[set];
		if (!type) { out.push(`docs/contract.md's example reads ${set}, which the contract does not have`); continue; }
		for (const f of named(params)) if (!type.fields.includes(f)) out.push(`docs/contract.md's example of ${set} names ${f}, which ${set} does not have`);
		for (const e of params.$expand?.split(',') ?? []) if (!type.navigation.includes(e)) out.push(`docs/contract.md's example of ${set} expands ${e}, which ${set} cannot`);
	}
	// A set read only through its parent's $expand needs no request of its own.
	const expanded = new Set(requests.flatMap((r) => r.params.$expand?.split(',') ?? []));
	for (const set of Object.keys(sets)) {
		if (!expanded.has(set) && !requests.some((r) => r.set === set)) out.push(`docs/contract.md has no example request for ${set}`);
	}
	return out;
}

export const load = () => {
	const md = readFileSync(TARGET, 'utf8');
	return { metadata: parseXml(readFileSync(XML, 'utf8')), page: readPage(md), requests: readRequests(md) };
};

if (import.meta.main) {
	const found = problems(load());
	for (const p of found) console.error(`contract: ${p}`);
	if (found.length) process.exitCode = 1;
	else console.log('ok  docs/contract.md names exactly the contract\'s sets and fields, and its requests read them');
}
