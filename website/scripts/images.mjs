// Makes the AVIF and WebP pictures of the site from full-size PNG recordings.
// Usage: npm run images -- <folder with the PNG files>. Pictures without a new file stay as they are.
import { existsSync } from 'node:fs';
import { mkdir } from 'node:fs/promises';
import sharp from 'sharp';

const from = process.argv[2];
if (!from) throw new Error('Pass the folder with the PNG files.');
const to = new URL('../public/assets/', import.meta.url).pathname;

/** Source, folder, name, widths, and an optional part of the picture. */
const jobs = [
  ['dashboard-ok', 'screenshots', 'dashboard', [800, 1600]],
  ['calendar', 'screenshots', 'calendar-week', [800, 1600]],
  ['calendar-month-ok', 'screenshots', 'calendar-month', [800, 1600]],
  ['mail', 'screenshots', 'mail', [800, 1600]],
  ['system', 'screenshots', 'system-monitor', [800, 1600]],
  ['clipboard', 'screenshots', 'clipboard', [800, 1600]],
  ['privacy', 'screenshots', 'settings-privacy', [800, 1600]],
  ['accounts', 'screenshots', 'connected-accounts', [800, 1600]],
  ['layout', 'screenshots', 'settings-layout', [800, 1600]],
  ['appearance-light', 'screenshots', 'appearance-light', [800, 1600]],
  ['cleaner', 'screenshots', 'cleaner', [800, 1600]],
  ['dashboard-ok', 'screenshots', 'now-playing', [486], { left: 452, top: 133, width: 486, height: 417 }],
  ['wall', 'images', 'dunes', [960, 1920]],
  ['first-open', 'images', 'first-open', [258, 516]],
];

for (const [source, folder, name, widths, part] of jobs) {
  if (!existsSync(`${from}/${source}.png`)) continue;
  await mkdir(`${to}${folder}`, { recursive: true });
  for (const width of widths) {
    let image = sharp(`${from}/${source}.png`);
    if (part) image = image.extract(part);
    image = image.resize({ width, withoutEnlargement: true });
    await image.clone().avif({ quality: 58, effort: 6 }).toFile(`${to}${folder}/${name}-${width}.avif`);
    await image.clone().webp({ quality: 80 }).toFile(`${to}${folder}/${name}-${width}.webp`);
  }
}
