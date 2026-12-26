#!/usr/bin/env node
/**
 * Refreshes the contract, contract/metadata-v1.0.xml and .json, from a Business Central with the
 * Magic CRM API installed: the route's $metadata in both of OData's forms, signed in as go-no-go is
 * (tests/.env, docs/api.md). Both are written indented, so a change reads as a diff; Business Central
 * serves the XML as one line. Then node scripts/contract.mjs says whether the pages still match.
 *
 *   op run --env-file=tests/.env -- node tests/metadata.mjs
 */
import { writeFileSync } from 'node:fs';
import { authorization, settings } from './go-no-go.mjs';
import { JSON_FILE, XML } from '../scripts/metadata.mjs';

/** One element a line, nested by two spaces. */
export function indent(xml) {
	let depth = 0;
	return xml.replace(/>\s*</g, '>\n<').split('\n').map((line) => {
		if (/^<\//.test(line)) depth--;
		const out = '  '.repeat(Math.max(depth, 0)) + line;
		if (/^<[^/?!][^>]*[^/]>$/.test(line)) depth++;
		return out;
	}).join('\n') + '\n';
}

if (import.meta.main) {
	const s = settings(process.env);
	const auth = await authorization(s);
	const get = async (query, accept) => {
		const res = await fetch(`${s.root}/$metadata${query}`, { headers: { Authorization: auth, Accept: accept }, signal: AbortSignal.timeout(120_000) });
		const text = await res.text();
		if (!res.ok) throw new Error(`HTTP ${res.status}: ${text.slice(0, 300)}`);
		return text;
	};
	try {
		writeFileSync(XML, indent(await get('', 'application/xml')));
		writeFileSync(JSON_FILE, JSON.stringify(JSON.parse(await get('?$format=json', 'application/json')), null, '\t') + '\n');
		console.log(`wrote ${XML} and ${JSON_FILE}`);
	} catch (e) {
		console.error(e.message);
		process.exitCode = 1;
	}
}
