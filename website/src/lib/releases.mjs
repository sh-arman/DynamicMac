// Reads GitHub's answer. Used by the script that fetches releases, the site and the tests.

/**
 * @typedef {{ name: string, url: string, size: number, sha256: string | null, processor: 'universal' | 'apple' | 'intel', count: number }} Download
 * @typedef {{ version: string, tag: string, date: string, page: string, downloads: Download[], notes: string[] }} Release
 * @typedef {{ title: string, items: string[] }} Section
 */

/** @param {string} name @returns {Download['processor']} */
export function processor(name) {
  if (/universal/i.test(name)) return 'universal';
  if (/arm64|aarch64|apple[-_ ]?silicon/i.test(name)) return 'apple';
  if (/x86[-_]?64|x64|intel/i.test(name)) return 'intel';
  return 'universal';
}

/** The points of a release text, up to its first heading. @param {string} body */
export function notes(body) {
  const top = body.replaceAll('\r', '').split(/^#{1,6} /m)[0] ?? '';
  return top
    .split('\n')
    .filter((line) => /^[-*] /.test(line))
    .map((line) => line.slice(2).trim());
}

/**
 * The stable releases that have a DMG, newest first. Drafts and betas are left out.
 * @param {any[]} answer What the GitHub API sent.
 * @returns {Release[]}
 */
export function stableReleases(answer) {
  return answer
    .filter((item) => !item.draft && !item.prerelease && /^v?\d+\.\d+(\.\d+)?$/.test(item.tag_name))
    .map((item) => ({
      version: item.tag_name.replace(/^v/, ''),
      tag: item.tag_name,
      date: item.published_at,
      page: item.html_url,
      downloads: item.assets
        .filter(
          (/** @type {any} */ asset) =>
            asset.name.toLowerCase().endsWith('.dmg') && asset.state === 'uploaded',
        )
        .map((/** @type {any} */ asset) => ({
          name: asset.name,
          url: asset.browser_download_url,
          size: asset.size,
          sha256: asset.digest?.startsWith('sha256:') ? asset.digest.slice(7) : null,
          processor: processor(asset.name),
          count: asset.download_count ?? 0,
        })),
      notes: notes(item.body ?? ''),
    }))
    .filter((release) => release.downloads.length > 0)
    .sort((a, b) => b.version.localeCompare(a.version, 'en', { numeric: true }));
}

/**
 * The part of CHANGELOG.md about one version.
 * @param {string} text @param {string} version @returns {Section[]}
 */
export function changes(text, version) {
  const part = text.split(/^## /m).find((part) => part.split(/[\s,]/)[0] === version);
  if (!part) return [];
  return part
    .split(/^### /m)
    .slice(1)
    .map((section) => {
      const [title = '', ...lines] = section.split('\n');
      return {
        title: title.trim(),
        items: lines.filter((line) => line.startsWith('- ')).map((line) => line.slice(2).trim()),
      };
    });
}

/** How often the app was downloaded, all versions together. Checksum files don't count. @param {Release[]} releases */
export const downloadCount = (releases) =>
  releases.flatMap((release) => release.downloads).reduce((sum, file) => sum + file.count, 0);

/** Decimal, as Finder counts. @param {number} bytes */
export const megabytes = (bytes) => `${(bytes / 1e6).toFixed(1)} MB`;
