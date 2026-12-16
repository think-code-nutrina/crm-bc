#!/usr/bin/env node
/**
 * The Business Central extension can be neither debugged nor its source downloaded (CRM-522): the
 * sync agent's password and the access tokens pass through it, and a debugger attached to a run
 * reads every variable a procedure holds. `[NonDebuggable]` and `SecretText` hide the ones that
 * matter; this keeps the whole extension shut on top of them.
 *
 *   node scripts/policy.mjs              # app.json
 *   node scripts/policy.mjs <file.app>   # the policy compiled into a .app
 *
 * CI checks app.json; compile.sh checks the .app it has just built, which is the file uploaded to
 * Business Central, so a release .app is checked where it is made.
 *
 * The source being public (MIT) does not change this: the policy protects a running sync, where the
 * password and tokens live in memory, not the code, which anyone may read.
 */
import { spawnSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');
export const APP_JSON = join(ROOT, 'app.json');

export const POLICY = ['allowDebugging', 'allowDownloadingSource', 'includeSourceInSymbolFile'];

/** The flags app.json does not turn off. A missing flag counts: the check holds what app.json says, not a default. */
export const exposedInAppJson = (appJson) => POLICY.filter((flag) => appJson.resourceExposurePolicy?.[flag] !== false);

/** The flags a .app's NavxManifest.xml does not turn off: `<ResourceExposurePolicy AllowDebugging="false" ... />`. */
export const exposedInManifest = (xml) => {
	const tag = xml.match(/<ResourceExposurePolicy\b[^>]*>/)?.[0] ?? '';
	return POLICY.filter((flag) => !new RegExp(`\\b${flag[0].toUpperCase()}${flag.slice(1)}="false"`).test(tag));
};

/**
 * NavxManifest.xml out of a .app, which is a 40-byte NAVX header and then a zip. unzip reads past the
 * header, says so on stderr and exits 1, so the manifest's presence on stdout is what counts.
 */
const manifestOf = (app) => {
	const r = spawnSync('unzip', ['-p', app, 'NavxManifest.xml'], { encoding: 'utf8' });
	if (!r.stdout) throw new Error(`no NavxManifest.xml in ${app}${r.stderr ? `: ${r.stderr.trim()}` : ''}`);
	return r.stdout;
};

const main = () => {
	const app = process.argv[2];
	const what = app ?? APP_JSON;
	const exposed = app ? exposedInManifest(manifestOf(app)) : exposedInAppJson(JSON.parse(readFileSync(APP_JSON, 'utf8')));
	if (exposed.length) {
		console.error(`policy: ${what} leaves ${exposed.join(', ')} on. Set each to false under resourceExposurePolicy in app.json (CRM-522).`);
		process.exit(1);
	}
	console.log(`ok  ${what} can be neither debugged nor its source downloaded`);
};

if (import.meta.main) main();
