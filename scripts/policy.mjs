#!/usr/bin/env node
/**
 * What the two extensions may and may not be (Magic CRM PRD 0045, Two builds, one source):
 *
 *   1. Neither can be debugged nor its source downloaded (CRM-522): the sync's password and the
 *      access tokens pass through Magic CRM Sync, and a debugger attached to a run reads every variable
 *      a procedure holds. `[NonDebuggable]` and `SecretText` hide the ones that matter; this keeps the
 *      whole extension shut on top of them. The source being public (MIT) does not change this: the
 *      policy protects a running sync, where the password and tokens live in memory, not the code.
 *   2. Magic CRM API cannot call out: its sources (core + api) hold no HttpClient, no Job Queue
 *      Entry, no IsolatedStorage and no web service. That is the partner's "nothing running on our
 *      server" answered by the binary, not by a setting a customer has to trust.
 *   3. Magic CRM Sync publishes nothing: its sources (core + push) hold no API page and no web
 *      service, so a push customer gets no inbound API they did not ask for.
 *
 *   node scripts/policy.mjs              # both app.json files and both builds' sources
 *   node scripts/policy.mjs <file.app>   # the policy compiled into a .app
 *
 * CI checks the sources and manifests; compile.sh checks each .app it has just built too, which is
 * the file uploaded to Business Central, so a release .app is checked where it is made.
 */
import { spawnSync } from 'node:child_process';
import { readFileSync, readdirSync } from 'node:fs';
import { dirname, join, relative, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

export const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');
export const APP_JSONS = { push: join(ROOT, 'push', 'app.json'), api: join(ROOT, 'api', 'app.json') };

export const POLICY = ['allowDebugging', 'allowDownloadingSource', 'includeSourceInSymbolFile'];

/** The flags app.json does not turn off. A missing flag counts: the check holds what app.json says, not a default. */
export const exposedInAppJson = (appJson) => POLICY.filter((flag) => appJson.resourceExposurePolicy?.[flag] !== false);

/** The flags a .app's NavxManifest.xml does not turn off: `<ResourceExposurePolicy AllowDebugging="false" ... />`. */
export const exposedInManifest = (xml) => {
	const tag = xml.match(/<ResourceExposurePolicy\b[^>]*>/)?.[0] ?? '';
	return POLICY.filter((flag) => !new RegExp(`\\b${flag[0].toUpperCase()}${flag.slice(1)}="false"`).test(tag));
};

// What a build's sources must not hold, as patterns over the AL with its comments and strings
// removed. A web service is published from code through Tenant Web Service or Web Service Management.
const WEB_SERVICE = ['a web service', /"Tenant Web Service"|"Web Service Management"/i];
const API_PAGE = ['an API page', /\bPageType\s*=\s*API\b/i];
const CALLS_OUT = [
	['HttpClient', /\bHttpClient\b/i],
	['Job Queue Entry', /"Job Queue Entry"/i],
	['IsolatedStorage', /\bIsolatedStorage\b/i],
	WEB_SERVICE,
];
export const RULES = {
	core: [...CALLS_OUT, API_PAGE],
	api: CALLS_OUT,
	push: [API_PAGE, WEB_SERVICE],
};
const BUILD = { core: 'both builds (core)', api: 'Magic CRM API', push: 'Magic CRM Sync' };

/** AL without its comments and string literals, so that a comment naming HttpClient does not count. */
export const code = (al) => al.replace(/\/\*[\s\S]*?\*\//g, (c) => c.replace(/[^\n]/g, ' ')).replace(/\/\/.*$/gm, '').replace(/'(?:[^'\n]|'')*'/g, "''");

/** Every rule a source breaks: [{rule, line}]. */
export const breaks = (al, rules) => {
	const lines = code(al).split('\n');
	const found = [];
	for (const [rule, pattern] of rules) {
		const at = lines.findIndex((l) => pattern.test(l));
		if (at >= 0) found.push({ rule, line: at + 1 });
	}
	return found;
};

const alFiles = (dir) => readdirSync(dir, { withFileTypes: true }).flatMap((e) => {
	const p = join(dir, e.name);
	return e.isDirectory() ? alFiles(p) : e.name.endsWith('.al') ? [p] : [];
});

/** Each folder's sources against its rules: a line per break. */
export const sourceProblems = (root = ROOT) => {
	const problems = [];
	for (const [folder, rules] of Object.entries(RULES)) {
		for (const file of alFiles(join(root, 'src', folder))) {
			for (const { rule, line } of breaks(readFileSync(file, 'utf8'), rules)) {
				problems.push(`${relative(root, file)}:${line} holds ${rule}, which ${BUILD[folder]} may not contain`);
			}
		}
	}
	return problems;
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
	if (app) {
		const exposed = exposedInManifest(manifestOf(app));
		if (exposed.length) {
			console.error(`policy: ${app} leaves ${exposed.join(', ')} on. Set each to false under resourceExposurePolicy in its app.json (CRM-522).`);
			process.exit(1);
		}
		console.log(`ok  ${app} can be neither debugged nor its source downloaded`);
		return;
	}
	let failed = false;
	for (const [build, file] of Object.entries(APP_JSONS)) {
		const exposed = exposedInAppJson(JSON.parse(readFileSync(file, 'utf8')));
		if (exposed.length) {
			console.error(`policy: ${build}/app.json leaves ${exposed.join(', ')} on. Set each to false under resourceExposurePolicy (CRM-522).`);
			failed = true;
		}
	}
	const problems = sourceProblems();
	for (const p of problems) console.error(`policy: ${p}`);
	if (failed || problems.length) process.exit(1);
	console.log('ok  neither build can be debugged; Magic CRM API cannot call out; Magic CRM Sync publishes no API');
};

if (import.meta.main) main();
