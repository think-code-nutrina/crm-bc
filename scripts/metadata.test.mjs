/**
 * The metadata check: the XML and JSON forms of the contract must say the same, and each parser must
 * read what Business Central writes. Each case changes one thing and the check must say so.
 */
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { load, ours, parseJson, parseXml, problems } from './metadata.mjs';

const fresh = () => structuredClone(load());

test('the two forms say the same', () => {
	assert.deepEqual(problems(load()), []);
});

test('a field in one form and not the other is caught', () => {
	const x = fresh();
	x.json.types.item.fields.push('inventory');
	assert.match(problems(x).join('\n'), /items's fields differ/);
});

test('a set in one form and not the other is caught', () => {
	const x = fresh();
	delete x.xml.sets.salespeople;
	assert.deepEqual(problems(x), ['salespeople is in the JSON and not the XML']);
});

test("Business Central's own sets are left out of the contract's", () => {
	const sets = Object.keys(ours(load().xml));
	assert.ok(sets.includes('customers') && sets.includes('syncInfo'));
	assert.ok(!sets.includes('companies') && !sets.includes('subscriptions'));
});

test('both parsers read properties and navigation apart', () => {
	const xml = parseXml(`<Schema><EntityType Name="dimension"><Key><PropertyRef Name="id" /></Key>
		<Property Name="id" Type="Edm.Guid" Nullable="false" /><Property Name="code" Type="Edm.String" />
		<NavigationProperty Name="dimensionValues" Type="Collection(Microsoft.NAV.dimensionValue)" /></EntityType>
		<EntityContainer Name="NAV"><EntitySet Name="dimensions" EntityType="Microsoft.NAV.dimension" /></EntityContainer></Schema>`);
	const json = parseJson({ $Version: '4.0', 'Microsoft.NAV': {
		dimension: { $Kind: 'EntityType', $Key: ['id'], id: { $Type: 'Edm.Guid' }, code: { $Nullable: true },
			dimensionValues: { $Kind: 'NavigationProperty', $Collection: true, $Type: 'Microsoft.NAV.dimensionValue' } },
		NAV: { $Kind: 'EntityContainer', dimensions: { $Collection: true, $Type: 'Microsoft.NAV.dimension' } } } });
	for (const m of [xml, json]) {
		assert.deepEqual(m.sets, { dimensions: 'dimension' });
		assert.deepEqual(m.types.dimension.fields, ['id', 'code']);
		assert.deepEqual(m.types.dimension.navigation, ['dimensionValues']);
	}
	assert.deepEqual(xml.types.dimension.fieldTypes, { id: 'Edm.Guid', code: 'Edm.String' });
});
