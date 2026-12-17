/**
 * What each extension may contain (CRM-522, PRD 0045). Nothing in Magic CRM's tests reaches a
 * Business Central, so these are the checks that what ships to one cannot be debugged, that the API
 * build cannot call out, and that the push build publishes nothing.
 */
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { cpSync, mkdtempSync, readFileSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { APP_JSONS, ROOT, RULES, breaks, exposedInAppJson, exposedInManifest, sourceProblems } from './policy.mjs';

test('neither extension can be debugged, nor its source downloaded', () => {
	for (const file of Object.values(APP_JSONS)) assert.deepEqual(exposedInAppJson(JSON.parse(readFileSync(file, 'utf8'))), [], file);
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

test('the sources as they are break no rule', () => {
	assert.deepEqual(sourceProblems(), []);
});

// Checked against the bug: each rule must fail when what it forbids is put in.
const withFile = (folder, name, al) => {
	const root = mkdtempSync(join(tmpdir(), 'crm-bc-policy-'));
	cpSync(join(ROOT, 'src'), join(root, 'src'), { recursive: true });
	writeFileSync(join(root, 'src', folder, name), al);
	return sourceProblems(root);
};
const CALLER = 'codeunit 80199 X\n{\n    procedure Call()\n    var\n        Client: HttpClient;\n    begin\n    end;\n}\n';

test('an HttpClient in core or in the API build is refused', () => {
	assert.match(withFile('core', 'X.Codeunit.al', CALLER).join('\n'), /src\/core\/X\.Codeunit\.al:5 holds HttpClient, which both builds \(core\) may not contain/);
	assert.match(withFile('api', 'X.Codeunit.al', CALLER).join('\n'), /src\/api\/X\.Codeunit\.al:5 holds HttpClient, which Magic CRM API may not contain/);
	assert.deepEqual(withFile('push', 'X.Codeunit.al', CALLER), [], 'push calls out: that is what it is');
});

test('a job, a stored credential or a web service in the API build is refused', () => {
	assert.equal(breaks('var Entry: Record "Job Queue Entry";', RULES.api)[0].rule, 'Job Queue Entry');
	assert.equal(breaks('IsolatedStorage.Set(Key, Value);', RULES.api)[0].rule, 'IsolatedStorage');
	assert.equal(breaks('var Ws: Record "Tenant Web Service";', RULES.api)[0].rule, 'a web service');
});

test('an API page in the push build or in core is refused', () => {
	const api = 'page 80199 X\n{\n    PageType = API;\n}\n';
	assert.match(withFile('push', 'X.Page.al', api).join('\n'), /holds an API page, which Magic CRM Sync may not contain/);
	assert.match(withFile('core', 'X.Page.al', api).join('\n'), /holds an API page, which both builds \(core\) may not contain/);
});

test('a comment or a string naming a forbidden thing does not count', () => {
	assert.deepEqual(breaks("// no HttpClient here\n/* IsolatedStorage */\nMessage('HttpClient');", RULES.api), []);
});
