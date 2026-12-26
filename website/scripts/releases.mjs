// Fetches the published releases from GitHub, checks that their files exist and saves them for the build.
// GitHub not answering keeps the saved list. A release without a working download stops the build.
import { readFile, writeFile } from 'node:fs/promises';
import { stableReleases } from '../src/lib/releases.mjs';

const repository = 'sh-arman/DynamicMac';
const target = new URL('../src/data/releases.json', import.meta.url);

async function check(download) {
  const answer = await fetch(download.url, {
    method: 'HEAD',
    redirect: 'follow',
    signal: AbortSignal.timeout(20_000),
  });
  const size = Number(answer.headers.get('content-length'));
  if (!answer.ok) throw new Error(`${download.name}: GitHub answered ${answer.status}`);
  if (size && size !== download.size)
    throw new Error(`${download.name}: ${size} bytes instead of ${download.size}`);
}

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
  await Promise.all(saved[0].downloads.map(check)).catch((problem) =>
    console.warn(`Not checked: ${problem.message}`),
  );
  process.exit(0);
}

const releases = stableReleases(answer);
if (!releases.length) throw new Error('There is no stable release with a DMG.');
await Promise.all(releases.flatMap((release) => release.downloads).map(check));
await writeFile(target, `${JSON.stringify(releases, null, 2)}\n`);
console.log(
  `${releases.length} releases, newest ${releases[0].version}: ${releases[0].downloads.map((file) => file.name).join(', ')}`,
);
