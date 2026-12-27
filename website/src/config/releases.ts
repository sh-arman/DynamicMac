import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import saved from '../data/releases.json';
import { changes, downloadCount, megabytes, type Release } from '../lib/releases.mjs';

export const releases = saved as Release[];
export const latest = releases[0]!;

/** The file for the main button. Separate files per processor get their own buttons. */
export const mainDownload =
  latest.downloads.find((file) => file.processor === 'universal') ??
  latest.downloads.find((file) => file.processor === 'apple') ??
  latest.downloads[0]!;
export const downloadSize = megabytes(mainDownload.size);
export const totalDownloads = downloadCount(releases).toLocaleString('en-US');

const changelog = readFileSync(resolve('..', 'CHANGELOG.md'), 'utf8');
/** From CHANGELOG.md, or from the text of the release when that has no entry. */
export const sections = (release: Release) => {
  const found = changes(changelog, release.version);
  return found.length ? found : [{ title: 'Changes', items: release.notes }];
};

export const longDate = (date: string) =>
  new Date(date).toLocaleDateString('en-US', {
    year: 'numeric',
    month: 'long',
    day: 'numeric',
    timeZone: 'UTC',
  });
