/**
 * The extension's resource exposure policy (CRM-522). Nothing in e2e reaches a Business Central, so
 * this is the check that what ships to one cannot be debugged.
 */
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { APP_JSON, exposedInAppJson, exposedInManifest } from './policy.mjs';

test('the extension cannot be debugged, nor its source downloaded', () => {
	assert.deepEqual(exposedInAppJson(JSON.parse(readFileSync(APP_JSON, 'utf8'))), []);
});

test('a flag left on or left out counts as exposed', () => {
	assert.deepEqual(exposedInAppJson({}), ['allowDebugging', 'allowDownloadingSource', 'includeSourceInSymbolFile']);
	assert.deepEqual(
		exposedInAppJson({ resourceExposurePolicy: { allowDebugging: true, allowDownloadingSource: false, includeSourceInSymbolFile: false } }),
		['allowDebugging'],
	);
});

test('a compiled manifest is read from its ResourceExposurePolicy element', () => {
	// As alc 18 writes it into NavxManifest.xml.
	const manifest = (debugging) => `<App Id="x"/><ResourceExposurePolicy AllowDebugging="${debugging}" AllowDownloadingSource="false" IncludeSourceInSymbolFile="false" ApplyToDevExtension="false" />`;
	assert.deepEqual(exposedInManifest(manifest('true')), ['allowDebugging']);
	assert.deepEqual(exposedInManifest(manifest('false')), []);
	assert.deepEqual(exposedInManifest('<App Id="x"/>'), ['allowDebugging', 'allowDownloadingSource', 'includeSourceInSymbolFile']);
});
