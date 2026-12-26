/**
 * The go/no-go test itself, against a small stand-in server: it must say NO-GO when something is
 * broken, or its GO means nothing. The stand-in is not Business Central; only a run against one is.
 */
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { run, settings } from './go-no-go.mjs';

/** Serves five records of every set. `broken(set, query)` returns an answer in place of the right one. */
async function verdict(broken = () => undefined) {
	const server = createServer((req, res) => {
		const url = new URL(req.url, 'http://x');
		const set = url.pathname.split('/').pop();
		const q = url.searchParams;
		const all = Array.from({ length: 5 }, (_, i) => ({ id: `${i + 1}`, systemRowVersion: i + 1, entryNumber: i + 1 }));
		let answer = broken(set, q);
		if (!answer && set === 'companies') answer = { value: [{ id: 'c1', name: 'Demo' }] };
		if (!answer && set === 'syncInfo') answer = { value: all.slice(0, 1) };
		if (!answer) {
			const after = Number(q.get('$filter')?.split(' ').pop() ?? q.get('$skiptoken') ?? 0);
			const size = Number(q.get('$top') ?? /\d+/.exec(req.headers.prefer)?.[0]);
			const value = all.slice(after, after + size);
			answer = { value };
			if (!q.has('$top') && after + size < all.length) answer['@odata.nextLink'] = `https://elsewhere.example/${set}?$skiptoken=${after + size}`;
		}
		res.statusCode = answer.status ?? 200;
		res.end(JSON.stringify(answer));
	});
	await new Promise((r) => server.listen(0, '127.0.0.1', r));
	const lines = [];
	try {
		const s = settings({ BC_URL: `http://127.0.0.1:${server.address().port}/BC`, BC_COMPANY: 'Demo', BC_USER: 'u', BC_KEY: 'k' });
		return { go: await run(s, (l) => lines.push(l)), failed: lines.filter((l) => l.startsWith('FAIL')) };
	} finally {
		server.close();
	}
}

const only = (name, answer) => (set, q) => (set === name ? answer(q) : undefined);
const refuses = async (broken, why) => {
	const { go, failed } = await verdict(broken);
	assert.equal(go, false);
	assert.equal(failed.length, 1);
	assert.match(failed[0], why);
};

test('GO when every set answers, has records and pages', async () => {
	assert.deepEqual(await verdict(), { go: true, failed: [] });
});
test('NO-GO when one set is refused', () => refuses(only('items', () => ({ status: 403, error: { message: 'no permission' } })), /items.*403.*no permission/));
test('NO-GO when one set is empty', () => refuses(only('contacts', () => ({ value: [] })), /contacts.*no records/));
test('NO-GO when the next link repeats the first page', () => refuses(
	only('dimensions', (q) => (q.has('$skiptoken') ? { value: [{ id: '1' }] } : undefined)), /dimensions.*repeats/));
test('NO-GO when records are left out with no next link', () => refuses(
	only('salesQuotes', (q) => (q.has('$top') ? undefined : { value: [{ id: '1' }, { id: '2' }] })), /salesQuotes.*no next page/));
test('NO-GO when the cursor is ignored', () => refuses(
	only('customers', (q) => (q.has('$filter') ? { value: [{ id: '1', systemRowVersion: 1 }, { id: '2', systemRowVersion: 2 }] } : undefined)), /customers.*does not follow/));
test('every missing setting is named at once', () => {
	assert.throws(() => settings({}), /BC_URL[\s\S]*BC_COMPANY[\s\S]*BC_CLIENT_SECRET/);
});
test('online, the address is made of the tenant and the environment; BC_URL wins', () => {
	const env = { BC_TENANT_ID: 'tenant', BC_ENVIRONMENT: 'Production', BC_COMPANY: 'Demo', BC_TOKEN: 't' };
	assert.equal(settings(env).root, 'https://api.businesscentral.dynamics.com/v2.0/tenant/Production/api/magicCrm/sync/v1.0');
	assert.equal(settings({ ...env, BC_URL: 'https://bc.example:7048/BC/' }).root, 'https://bc.example:7048/BC/api/magicCrm/sync/v1.0');
});

test('the sets go-no-go reads are the contract\'s, with their cursors', async () => {
	const { readFileSync } = await import('node:fs');
	const { SETS } = await import('./go-no-go.mjs');
	const { XML, ours, parseXml } = await import('../scripts/metadata.mjs');
	const sets = ours(parseXml(readFileSync(XML, 'utf8')));
	const expanded = SETS.flatMap((s) => s.expand?.split(',') ?? []);
	assert.deepEqual([...new Set([...SETS.map((s) => s.name), ...expanded, 'syncInfo'])].sort(), Object.keys(sets).sort());
	for (const s of SETS) {
		if (s.cursor) assert.ok(sets[s.name].fields.includes(s.cursor), `${s.name} has no ${s.cursor}`);
		for (const e of s.expand?.split(',') ?? []) assert.ok(sets[s.name].navigation.includes(e), `${s.name} cannot expand ${e}`);
	}
});
