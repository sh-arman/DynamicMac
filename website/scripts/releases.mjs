// Fetches the published releases from GitHub and saves them for the build.
// GitHub not answering keeps the saved list. No release with an uploaded DMG stops the build.
// It never requests a DMG itself, because GitHub could count that as a download.
import { readFile, writeFile } from 'node:fs/promises';
import { stableReleases } from '../src/lib/releases.mjs';

const repository = 'sh-arman/DynamicMac';
const target = new URL('../src/data/releases.json', import.meta.url);

let answer;
try {
  const token = process.env.GITHUB_TOKEN;
  answer = await fetch(`https://api.github.com/repos/${repository}/releases?per_page=100`, {
    headers: { accept: 'application/vnd.github+json', ...(token && { authorization: `Bearer ${token}` }) },
    signal: AbortSignal.timeout(20_000),
  });
  if (!answer.ok) throw new Error(`GitHub answered ${answer.status}`);
  answer = await answer.json();
} catch (error) {
  const saved = JSON.parse(await readFile(target, 'utf8'));
  if (!saved.length) throw error;
  console.warn(`Kept the saved releases, newest ${saved[0].version}. ${error.message}`);
  process.exit(0);
}

const releases = stableReleases(answer);
if (!releases.length) throw new Error('There is no stable release with a DMG.');
await writeFile(target, `${JSON.stringify(releases, null, 2)}\n`);
console.log(
  `${releases.length} releases, newest ${releases[0].version}: ${releases[0].downloads.map((file) => file.name).join(', ')}`,
);
