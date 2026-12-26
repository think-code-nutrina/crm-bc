/**
 * docs/contract.md against the contract's metadata, checked against the drift the check exists to
 * catch: each case changes one thing in a copy of what is read and the check must say so.
 */
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { load, problems, readPage, readRequests } from './contract-md.mjs';

const fresh = () => structuredClone(load());

test('the page names exactly the contract\'s sets and fields', () => {
	assert.deepEqual(problems(load()), []);
});

test('a field the page leaves out is caught', () => {
	const x = fresh();
	x.page.items = x.page.items.filter((r) => r.name !== 'unitPrice');
	assert.deepEqual(problems(x), ["docs/contract.md's items lacks unitPrice"]);
});

test('a field the contract does not have is caught', () => {
	const x = fresh();
	x.page.items.push({ name: 'inventory', type: 'Decimal', apiOnly: false });
	assert.deepEqual(problems(x), ["docs/contract.md's items has inventory, which the contract does not"]);
});

test('a wrong type is caught, an enum included', () => {
	const x = fresh();
	x.page.customers.find((r) => r.name === 'blocked').type = 'String';
	assert.deepEqual(problems(x), ["docs/contract.md's customers.blocked is String; the contract says customerBlocked"]);
});

test('an (API only) mark that does not match what push sends is caught', () => {
	const x = fresh();
	x.page.items.find((r) => r.name === 'systemRowVersion').apiOnly = false;
	assert.match(problems(x).join('\n'), /items\.systemRowVersion is not marked \(API only\); Magic CRM Sync does not send it/);
});

test('a section for an expanded set is read under its own name', () => {
	const page = readPage('## dimensions\n\n| Field | Type | Why |\n| --- | --- | --- |\n| `code` | String | the dimension |\n\n'
		+ '### dimensions / dimensionValues\n\n| Field | Type | Why |\n| --- | --- | --- |\n| `id` | Guid | the key *(API only)* |\n');
	assert.deepEqual(page, { dimensions: [{ name: 'code', type: 'String', apiOnly: false }], dimensionValues: [{ name: 'id', type: 'Guid', apiOnly: true }] });
});

test('an example that filters by a field the set does not have is caught', () => {
	const x = fresh();
	x.requests.find((r) => r.set === 'items').params.$filter = 'inventory gt 0';
	assert.deepEqual(problems(x), ["docs/contract.md's example of items names inventory, which items does not have"]);
});

test('an example that expands what the set cannot is caught', () => {
	const x = fresh();
	x.requests.find((r) => r.set === 'contacts').params.$expand = 'contactsInformation';
	assert.deepEqual(problems(x), ["docs/contract.md's example of contacts expands contactsInformation, which contacts cannot"]);
});

test('a set with no example request is caught', () => {
	const x = fresh();
	x.requests = x.requests.filter((r) => r.set !== 'salespeople');
	assert.deepEqual(problems(x), ['docs/contract.md has no example request for salespeople']);
});

test('the requests are read with their options', () => {
	const md = 'curl -sG "${H[@]}" "$C/items" \\\n  --data-urlencode \'$filter=systemRowVersion gt 0\' \\\n  --data-urlencode \'$top=200\'\n';
	assert.deepEqual(readRequests(md), [{ set: 'items', params: { $filter: 'systemRowVersion gt 0', $top: '200' } }]);
});

test('an option in double quotes is read too', () => {
	const md = 'curl -sG "${H[@]}" "$C/customerDimensions" \\\n  --data-urlencode "\\$filter=dimensionCode eq \'AREA\'"\n';
	assert.deepEqual(readRequests(md), [{ set: 'customerDimensions', params: { $filter: "dimensionCode eq 'AREA'" } }]);
});

test("a filter in double quotes is checked like any other", () => {
	const md = 'curl -sG "${H[@]}" "$C/customerDimensions" \\\n  --data-urlencode "\\$filter=dimensionKode eq \'AREA\'"\n';
	const x = fresh();
	x.requests = [...x.requests.filter((r) => r.set !== 'customerDimensions'), ...readRequests(md)];
	assert.deepEqual(problems(x), ["docs/contract.md's example of customerDimensions names dimensionKode, which customerDimensions does not have"]);
});
