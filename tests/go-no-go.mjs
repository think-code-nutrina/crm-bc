#!/usr/bin/env node
/**
 * Does the Magic CRM API work in this Business Central? Run by hand after installing it:
 *
 *   cp tests/.env.example tests/.env     # and fill it in
 *   node --env-file=tests/.env tests/go-no-go.mjs
 *
 * For every entity set of the contract (contract/metadata-v1.0.xml): it answers 200, it returns some records, and its second
 * page follows its first. It ends in GO (exit 0) or NO-GO (exit 1). It only reads (GET), checks no
 * values, and prints counts, never a record.
 *
 * Pages are asked for in the two ways Magic CRM asks: by following @odata.nextLink, and, where the
 * set has a cursor, by "cursor gt <the last one read>".
 */
const PAGE = 2; // small, so that a demo company has a second page

// The route: /api/<publisher>/<group>/<version>, as the API pages declare it (docs/contract.md).
export const ROUTE = { publisher: 'magicCrm', group: 'sync', version: 'v1.0' };

// The contract's entity sets as Magic CRM reads them: by cursor, or whole; and what it expands. The
// two sets read only through $expand (contactsInformation, dimensionValues) are reached through
// theirs. Held to the metadata by go-no-go.test.mjs, so a set added there and not here fails.
export const SETS = [
	{ name: 'customers', cursor: 'systemRowVersion', expand: 'contactsInformation' },
	{ name: 'contacts', cursor: 'systemRowVersion' },
	{ name: 'items', cursor: 'systemRowVersion' },
	{ name: 'salesOrders', cursor: 'systemRowVersion', expand: 'salesOrderLines' },
	{ name: 'salesOrderLines', cursor: 'systemRowVersion' },
	{ name: 'salesQuotes' },
	{ name: 'itemLedgerEntries', cursor: 'entryNumber' },
	{ name: 'openCustomerEntries', cursor: 'entryNumber' },
	{ name: 'dimensions', expand: 'dimensionValues' },
	{ name: 'customerDimensions' },
	{ name: 'salespeople' },
	{ name: 'companyInformation' }
];

export function settings(env) {
	const v = (k) => env[k]?.trim() || undefined;
	// Online the address is made of the tenant and the environment, so that the tenant id is written
	// once and can come from a secret manager, which fills in whole values and not parts of one.
	const url = v('BC_URL') ?? (v('BC_TENANT_ID') && v('BC_ENVIRONMENT')
		&& `https://api.businesscentral.dynamics.com/v2.0/${v('BC_TENANT_ID')}/${v('BC_ENVIRONMENT')}`);
	const missing = [];
	if (!url) missing.push('the address: BC_TENANT_ID and BC_ENVIRONMENT (online), or BC_URL (on-premises)');
	if (!v('BC_COMPANY')) missing.push('BC_COMPANY');
	const entra = v('BC_TENANT_ID') && v('BC_CLIENT_ID') && v('BC_CLIENT_SECRET');
	if (!v('BC_TOKEN') && !entra && !(v('BC_USER') && v('BC_KEY'))) {
		missing.push('a sign-in: BC_TENANT_ID, BC_CLIENT_ID and BC_CLIENT_SECRET; or BC_USER and BC_KEY; or BC_TOKEN');
	}
	if (missing.length) throw new Error(`Not set (see tests/.env.example):\n  ${missing.join('\n  ')}`);
	return {
		root: `${url.replace(/\/+$/, '')}/api/${v('BC_API_PUBLISHER') ?? ROUTE.publisher}/${v('BC_API_GROUP') ?? ROUTE.group}/${ROUTE.version}`,
		company: v('BC_COMPANY'), token: v('BC_TOKEN'), user: v('BC_USER'), key: v('BC_KEY'),
		tenant: v('BC_TENANT_ID'), client: v('BC_CLIENT_ID'), secret: v('BC_CLIENT_SECRET'),
		scope: v('BC_SCOPE') ?? 'https://api.businesscentral.dynamics.com/.default'
	};
}

export async function authorization(s) {
	if (s.token) return `Bearer ${s.token}`;
	if (!s.client) return `Basic ${Buffer.from(`${s.user}:${s.key}`).toString('base64')}`;
	const res = await fetch(`https://login.microsoftonline.com/${encodeURIComponent(s.tenant)}/oauth2/v2.0/token`, {
		method: 'POST',
		body: new URLSearchParams({ grant_type: 'client_credentials', client_id: s.client, client_secret: s.secret, scope: s.scope })
	});
	const body = await res.json().catch(() => ({}));
	if (!body.access_token) throw new Error(`Microsoft Entra refused the sign-in (${res.status}): ${body.error_description ?? ''}`);
	return `Bearer ${body.access_token}`;
}

/** Runs every check, printing a line for each entity set. True is GO. */
export async function run(s, print = console.log) {
	const auth = await authorization(s);
	const get = async (path, query = '', headers = {}) => {
		const res = await fetch(`${s.root}/${path}${query}`, {
			headers: { Authorization: auth, Accept: 'application/json', ...headers },
			redirect: 'manual', signal: AbortSignal.timeout(120_000)
		});
		const text = await res.text();
		let body;
		try { body = JSON.parse(text); } catch { /* an error page */ }
		if (res.status !== 200) throw new Error(`HTTP ${res.status}: ${(body?.error?.message ?? text).split('AL stack trace')[0].trim().slice(0, 300)}`);
		if (!Array.isArray(body?.value)) throw new Error('200, but not a list of records');
		return { records: body.value, next: body['@odata.nextLink'] };
	};

	const companies = (await get('companies')).records;
	const company = companies.find((c) => [c.name, c.displayName, c.id].includes(s.company));
	if (!company) throw new Error(`No company "${s.company}". There are: ${companies.map((c) => c.name).join(', ')}`);
	const base = `companies(${company.id})`;

	const q = (o) => `?${Object.entries(o).filter(([, v]) => v).map(([k, v]) => `${k}=${encodeURIComponent(v)}`).join('&')}`;

	const nextLink = async (set, seen) => {
		const first = await get(`${base}/${set.name}`, q({ $select: 'id' }), { Prefer: `odata.maxpagesize=${PAGE}` });
		if (!first.next) {
			if (first.records.length >= seen) return false; // a server that sends everything at once
			throw new Error(`paging: ${first.records.length} records and no next page, though there are more`);
		}
		// Only the link's query is used, as Magic CRM does: the host in it can be another name of the
		// server, and the credentials go nowhere but to BC_URL.
		const second = await get(`${base}/${set.name}`, new URL(first.next, s.root).search, { Prefer: `odata.maxpagesize=${PAGE}` });
		if (!second.records.length) throw new Error('paging: the next page is empty, though there are more records');
		const ids = new Set(first.records.map((r) => r.id));
		if (second.records.some((r) => ids.has(r.id))) throw new Error('paging: the next page repeats the first');
		return true;
	};

	const byCursor = async ({ name, cursor, expand }) => {
		const page = (after) => get(`${base}/${name}`, q({ $filter: `${cursor} gt ${after}`, $orderby: cursor, $top: PAGE, $expand: expand }));
		const first = (await page(0)).records;
		if (!first.length) throw new Error(`paging: no records with ${cursor} gt 0`);
		const last = first.at(-1)[cursor];
		const second = (await page(last)).records;
		if (!second.length) throw new Error(`paging: nothing after the first page by ${cursor}`);
		if (second.some((r) => !(r[cursor] > last))) throw new Error(`paging: the second page by ${cursor} does not follow the first`);
	};

	let go = true;
	const line = (ok, name, text) => { go &&= ok; print(`${ok ? 'ok  ' : 'FAIL'}  ${name.padEnd(20)} ${text}`); };

	for (const set of [{ name: 'syncInfo' }, ...SETS]) {
		try {
			const { records } = await get(`${base}/${set.name}`, q({ $top: PAGE + 1, $expand: set.expand }));
			if (!records.length) throw new Error('200, but no records');
			if (records.length <= PAGE) {
				line(true, set.name, `200, records; paging not tested: only ${records.length}`);
				continue;
			}
			const linked = await nextLink(set, records.length);
			if (set.cursor) await byCursor(set);
			line(true, set.name, `200, records, ${linked || set.cursor ? 'paging' : 'paging not tested: everything came in one page'}`);
		} catch (e) {
			line(false, set.name, e.message);
		}
	}
	return go;
}

if (import.meta.main) {
	let go = false;
	try {
		const s = settings(process.env);
		console.log(`${s.root}, company ${s.company}\n`);
		go = await run(s);
	} catch (e) {
		console.error(`FAIL  ${e.message}${e.cause?.code ? ` (${e.cause.code})` : ''}`);
	}
	console.log(go ? '\nGO' : '\nNO-GO');
	process.exitCode = go ? 0 : 1;
}
