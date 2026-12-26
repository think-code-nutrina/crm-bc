/**
 * The contract check (PRD 0045 D14), checked against the drift it exists to catch: each case changes
 * one thing in a copy of what is read and the check must say so.
 */
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { load, problems } from './contract.mjs';

const fresh = () => structuredClone(load());

test('the pages and the records hold exactly the contract', () => {
	assert.deepEqual(problems(load()), []);
});

test('a page field renamed is caught', () => {
	const x = fresh();
	const page = x.pages.find((p) => p.entitySet === 'customers');
	page.fields[page.fields.indexOf('taxRegistrationNumber')] = 'vatRegistrationNumber';
	const found = problems(x).join('\n');
	assert.match(found, /page Magic CRM API Customers \(customers\) lacks taxRegistrationNumber/);
	assert.match(found, /has vatRegistrationNumber, which the contract does not/);
});

test('a field push sends that the contract does not have is caught', () => {
	const x = fresh();
	x.records.ItemJson.push('gtin');
	assert.match(problems(x).join('\n'), /Magic CRM Records\.ItemJson \(items\) has gtin/);
});

test('a field push stops sending is caught', () => {
	const x = fresh();
	x.records.ContactJson = x.records.ContactJson.filter((k) => k !== 'companyNumber');
	assert.match(problems(x).join('\n'), /Magic CRM Records\.ContactJson \(contacts\) lacks companyNumber/);
});

test('an expansion dropped from a page is caught', () => {
	const x = fresh();
	delete x.pages.find((p) => p.entitySet === 'salesOrders').parts.salesOrderLines;
	assert.match(problems(x).join('\n'), /expansions lack salesOrderLines/);
});

test('an entity set the contract does not have is caught', () => {
	const x = fresh();
	x.pages.push({ name: 'Magic CRM API Vendors', entitySet: 'vendors', fields: ['id'], parts: {}, api: true });
	assert.match(problems(x).join('\n'), /serves vendors, which the contract does not have/);
});

test('an entity set no page serves is caught', () => {
	const x = fresh();
	x.pages = x.pages.filter((p) => p.entitySet !== 'openCustomerEntries');
	assert.match(problems(x).join('\n'), /no API page serves openCustomerEntries/);
});

test('syncInfo is held to the contract too', () => {
	const x = fresh();
	x.pages.find((p) => p.entitySet === 'syncInfo').fields.push('canWrite');
	assert.match(problems(x).join('\n'), /\(syncInfo\) has canWrite/);
});

test('a field the API serves and the contract does not is caught', () => {
	const x = fresh();
	x.pages.find((p) => p.entitySet === 'items').fields.push('inventory');
	assert.match(problems(x).join('\n'), /page Magic CRM API Items \(items\) has inventory, which the contract does not/);
});

test("Business Central's own sets are not the contract's", () => {
	const x = fresh();
	x.metadata.sets.subscriptions = 'subscriptions';
	assert.deepEqual(problems(x), []);
});
