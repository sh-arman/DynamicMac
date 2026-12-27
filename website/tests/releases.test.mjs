import assert from 'node:assert/strict';
import { test } from 'node:test';
import { changes, downloadCount, megabytes, notes, processor, stableReleases } from '../src/lib/releases.mjs';

const release = (tag, extra = {}) => ({
  tag_name: tag,
  draft: false,
  prerelease: false,
  published_at: '2026-01-01T00:00:00Z',
  html_url: '',
  body: '',
  assets: [
    {
      name: 'App.dmg',
      state: 'uploaded',
      size: 1,
      digest: 'sha256:ab',
      browser_download_url: 'https://example.com/App.dmg',
    },
  ],
  ...extra,
});

test('drafts, betas and releases without a DMG are left out, and the newest comes first', () => {
  const found = stableReleases([
    release('v1.9.0'),
    release('v1.10.0'),
    release('v2.0.0', { prerelease: true }),
    release('v2.0.0-beta.1'),
    release('v3.0.0', { draft: true }),
    release('v4.0.0', { assets: [] }),
  ]);
  assert.deepEqual(
    found.map((item) => item.version),
    ['1.10.0', '1.9.0'],
  );
  assert.equal(found[0].downloads[0].sha256, 'ab');
});

test('a checksum file is not a download', () => {
  const assets = [{ name: 'App.dmg.sha256', state: 'uploaded' }];
  assert.equal(stableReleases([release('v1.0.0', { assets })]).length, 0);
});

test('processors are read from the file name', () => {
  assert.equal(processor('DynamicMac.dmg'), 'universal');
  assert.equal(processor('DynamicMac-arm64.dmg'), 'apple');
  assert.equal(processor('DynamicMac-x86_64.dmg'), 'intel');
});

test('notes stop at the first heading', () => {
  assert.deepEqual(notes('- One\r\n- Two\r\n\r\n## Install\r\n- Three'), ['One', 'Two']);
});

test('changes finds one version and not another that starts the same', () => {
  const text = '# Changelog\n\n## 1.1.10 (x)\n\n### Fixed\n- Ten\n\n## 1.1.1 (x)\n\n### Added\n- One\n';
  assert.deepEqual(changes(text, '1.1.1'), [{ title: 'Added', items: ['One'] }]);
  assert.deepEqual(changes(text, '9.9.9'), []);
});

test('sizes are decimal', () => assert.equal(megabytes(7_421_552), '7.4 MB'));

test('the download count adds the DMGs of all versions, without checksums', () => {
  const asset = (name, download_count) => ({ name, download_count, state: 'uploaded', size: 1 });
  const found = stableReleases([
    release('v1.0.0', { assets: [asset('App.dmg', 5), asset('App.dmg.sha256', 100)] }),
    release('v1.1.0', { assets: [asset('App.dmg', 7)] }),
  ]);
  assert.equal(downloadCount(found), 12);
});
