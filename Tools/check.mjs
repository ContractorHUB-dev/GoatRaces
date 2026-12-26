#!/usr/bin/env node
// The checks that run anywhere: Replit, Linux, a Mac without Xcode. Needs only Node and git.
//
//   node Tools/check.mjs
//
// It cannot build the app (that needs a Mac with Xcode; the "app" check on every pull request
// does it). It catches what breaks without a compiler noticing: a web page's script that no
// longer parses, a venue profile that is no longer JSON, a secret pasted into a file, the
// relay, a half-finished merge. It ends by listing changed files a developer has to look at.
//
// Exit code 0: nothing wrong was found. Anything else: read the lines marked FAIL.

import { spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, readdirSync, rmSync, statSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
process.chdir(root);

let failures = 0;
const ok = (text) => console.log(`ok    ${text}`);
const note = (text) => console.log(`note  ${text}`);
const fail = (text, why) => {
  failures += 1;
  console.log(`FAIL  ${text}`);
  for (const line of String(why || "").trim().split("\n").filter(Boolean).slice(0, 12)) console.log(`        ${line}`);
};
const read = (path) => readFileSync(path, "utf8");
const git = (...args) => {
  const run = spawnSync("git", args, { encoding: "utf8", maxBuffer: 64 * 1024 * 1024 });
  return run.status === 0 ? run.stdout : null;
};

// Every file git knows about, plus new ones not yet added. Without git: nothing (and a note).
const listed = git("ls-files", "--cached", "--others", "--exclude-standard");
const files = (listed || "").split("\n").filter(Boolean).filter((path) => {
  try {
    return statSync(path).isFile();
  } catch {
    return false; // deleted, not yet committed
  }
});
if (listed === null) note("git isn't available here, so the checks that read the file list were skipped");

// What differs from main: committed on this branch, or changed and not yet committed.
const base = git("merge-base", "HEAD", "origin/main");
const committed = base ? git("diff", "--name-only", base.trim(), "HEAD") : null;
const pending = git("status", "--porcelain");
const compared = committed !== null && pending !== null;
const changed = !compared ? [] : [...new Set(committed.split("\n").concat(pending.split("\n").map((line) => line.slice(3).split(" -> ").pop())).filter(Boolean))].sort();

const TEXT = /\.(swift|md|json|jsonc|js|mjs|py|sh|yml|yaml|txt|plist|pbxproj|html|css|toml|gitignore)$/i;
const textFiles = files.filter((path) => TEXT.test(path) && !path.endsWith("package-lock.json"));

// 1. The two web pages live inside Swift files. Their script has to parse, or the page is dead.

const work = mkdtempSync(join(tmpdir(), "goat-check-"));
for (const page of ["GoatRaces/PlayerWebPage.swift", "GoatRaces/SettingsWebPage.swift"]) {
  const source = read(page);
  const scripts = [...source.matchAll(/<script>([\s\S]*?)<\/script>/g)];
  const opens = source.split('#"""').length - 1;
  const closes = source.split('"""#').length - 1;
  if (scripts.length !== 1) {
    fail(`${page}: expected one <script>…</script>, found ${scripts.length}`, "A <script> or </script> tag was removed or duplicated.");
  } else if (opens !== 1 || closes !== 1) {
    fail(`${page}: the page's opening #""" or closing """# is missing or repeated`, "The whole page must stay between one #\"\"\" and one \"\"\"#.");
  } else {
    const file = page.replace(/\W/g, "_") + ".js";
    writeFileSync(join(work, file), scripts[0][1]);
    const run = spawnSync(process.execPath, ["--check", file], { encoding: "utf8", cwd: work });
    if (run.status === 0) ok(`${page}: the page's script parses`);
    else {
      // Node names a line of the script; say which line of the Swift file that is.
      const lines = run.stderr.trim().split("\n");
      const at = /:(\d+)$/.exec(lines[0] || "");
      const before = source.slice(0, scripts[0].index).split("\n").length - 1;
      fail(`${page}: the page's script has a mistake, so the page would not work`, [at ? `${page}:${Number(at[1]) + before}` : page, ...lines.slice(1, 5)].join("\n"));
    }
  }
}
rmSync(work, { recursive: true, force: true });

// 2. JSON that the app or the tools read.

for (const path of files.filter((path) => /^docs\/profiles\/.*\.json$/.test(path)).concat(["relay/package.json"])) {
  try {
    JSON.parse(read(path));
    ok(`${path}: valid JSON`);
  } catch (error) {
    fail(`${path}: not valid JSON any more`, error.message);
  }
}

// 3. The Xcode project: easy to damage, and nothing here can open it.

{
  const project = read("GoatRaces.xcodeproj/project.pbxproj");
  const all = (pattern) => [...project.matchAll(pattern)].map((match) => match[1]);
  const builds = all(/CURRENT_PROJECT_VERSION = ([^;]+);/g);
  const versions = all(/MARKETING_VERSION = ([^;]+);/g);
  const ids = all(/PRODUCT_BUNDLE_IDENTIFIER = ([^;]+);/g);
  const problems = [];
  if (builds.length !== 6 || new Set(builds).size !== 1) problems.push(`the build number should appear 6 times with one value; found ${builds.join(", ") || "none"}`);
  if (versions.length !== 6 || new Set(versions).size !== 1) problems.push(`the version should appear 6 times with one value; found ${versions.join(", ") || "none"}`);
  if (ids.filter((id) => id === "app.restauranthub.goatraces").length !== 2) problems.push("the app's bundle id (app.restauranthub.goatraces) was changed or removed");
  if (!project.trimEnd().endsWith("}")) problems.push("the file is cut off");
  if (problems.length) fail("GoatRaces.xcodeproj: the project file was changed in a way that breaks releases", problems.join("\n"));
  else ok(`GoatRaces.xcodeproj: version ${versions[0]}, build ${builds[0]}, bundle id unchanged`);
}

// 4. Nothing that looks like a secret, a half-finished merge, or language the venue ruled out.

{
  const SECRETS = [
    [/\bsk_[A-Za-z0-9]{32,}/, "an API key (sk_…)"],
    [/\bsk-[A-Za-z0-9_-]{32,}/, "an API key (sk-…)"],
    [/\bgh[pousr]_[A-Za-z0-9]{30,}/, "a GitHub token"],
    [/\bAKIA[0-9A-Z]{16}\b/, "an AWS access key"],
    [/-----BEGIN [A-Z ]*PRIVATE KEY-----/, "a private key"],
    [/xi-api-key["']?\s*[:=]\s*["'][A-Za-z0-9_-]{20,}["']/i, "an ElevenLabs key"],
    [/\bxox[abps]-[A-Za-z0-9-]{20,}/, "a Slack token"],
  ];
  const found = [];
  for (const path of textFiles) {
    const lines = read(path).split("\n");
    lines.forEach((line, at) => {
      for (const [pattern, what] of SECRETS) if (pattern.test(line)) found.push(`${path}:${at + 1} looks like ${what}`);
      if (/^(<{7}|>{7}) /.test(line) || /^={7}$/.test(line) && path.endsWith(".swift")) found.push(`${path}:${at + 1} is a leftover merge marker`);
      if (/\bf+u+c+k/i.test(line) && path !== "Tools/check.mjs") found.push(`${path}:${at + 1} has language the venue ruled out`);
    });
  }
  if (found.length) fail("Something that must not be in the repo", found.join("\n") + "\nSecrets go in the Apple TV's Back Office, never in a file. If a real key was pasted, tell a developer: it has to be replaced.");
  else if (listed !== null) ok(`${textFiles.length} files: no secrets, no merge markers`);
}

// 5. Nothing huge, and nothing personal: the guest list never leaves the Apple TV.

{
  // Only what this change brings in: the 3D models already in the repo are bigger than this.
  const big = files.filter((path) => changed.includes(path) && statSync(path).size > 8 * 1024 * 1024);
  const personal = files.filter((path) => /(^|\/)(guests|contacts|sign-?ups)[^/]*\.(json|csv)$/i.test(path) || /(^|\/)coupons\.json$/i.test(path));
  if (big.length) fail("A file over 8 MB was added or replaced", big.join("\n") + "\nIf it is meant to be here (a new 3D model, say), a developer can wave it through.");
  if (personal.length) fail("This looks like a guest list or coupons file. Guests' details must not be in the repo", personal.join("\n"));
  if (!big.length && !personal.length && listed !== null) ok("no oversized files, no guest data");
}

// 6. The relay's own checks. They need Node 22.

if (Number(process.versions.node.split(".")[0]) >= 22) {
  const run = spawnSync(process.execPath, ["relay/test/check.mjs"], { encoding: "utf8" });
  const last = (run.stdout || "").trim().split("\n").pop() || "";
  if (run.status === 0) ok(`relay: ${last}`);
  else fail("relay: its checks fail", (run.stdout || "").split("\n").filter((line) => !line.startsWith("ok")).join("\n") + (run.stderr || ""));
} else {
  note(`relay: its checks need Node 22 or later (this is ${process.versions.node}); they still run on the pull request`);
}

// 7. What changed, compared with main, and which of it a developer has to read.

{
  const CAREFUL = [
    [/^GoatRaces\.xcodeproj\//, "the Xcode project"],
    [/^relay\//, "the relay (it is live on the internet)"],
    [/^\.github\//, "the checks themselves"],
    [/^Tools\/check\.mjs$/, "this checker"],
    [/^GoatRaces\/(SettingsServer|RelayLink)\.swift$/, "who is allowed to do what (staff codes, guests' phones)"],
    [/^GoatRaces\/GuestList\.swift$/, "guests' contact details and consent"],
    [/^GoatRaces\/PickRoom\.swift$/, "picks and coupons"],
    [/^GoatRaces\/(RaceEngine|RaceRNG|Race|Rigging)\.swift$/, "how a race is decided"],
    [/^GoatRaces\/VoiceService\.swift$/, "the paid voice service"],
    [/^(AGENTS|CLAUDE|replit)\.md$/, "the rules for working here"],
  ];
  if (!compared) {
    note("couldn't compare with main (no git, or main was never fetched), so no list of changed files");
  } else {
    const branch = (git("rev-parse", "--abbrev-ref", "HEAD") || "").trim();
    if (!changed.length) note("nothing is changed compared with main");
    else console.log(`\n${changed.length} file${changed.length === 1 ? "" : "s"} changed compared with main:`);
    const careful = [];
    for (const path of changed) {
      const why = CAREFUL.find(([pattern]) => pattern.test(path));
      console.log(`  ${why ? "!" : " "} ${path}${why ? `   <- ${why[1]}` : ""}`);
      if (why) careful.push(path);
    }
    if (careful.length) note(`${careful.length} of them (marked !) are in areas where a small change can break the night. Say so in the pull request; a developer must read those.`);
    const app = changed.some((path) => /^GoatRaces\/.*\.swift$/.test(path));
    if (app && !changed.includes("PLAN.md")) note("app code changed but PLAN.md didn't. If staff or guests will see a difference, add a section to PLAN.md and update docs/Bar-Manager-SOP.md.");
    if (branch === "main" && committed.trim()) note("these commits are on main. Changes go on a branch and reach main through a pull request.");
    if (app) note("this checker cannot build the app. The \"app\" check on the pull request builds it and runs the tests on a Mac; wait for it to go green.");
  }
}

console.log(failures ? `\n${failures} problem${failures === 1 ? "" : "s"} to fix before this goes any further.` : "\nNothing wrong found.");
process.exit(failures ? 1 : 0);
