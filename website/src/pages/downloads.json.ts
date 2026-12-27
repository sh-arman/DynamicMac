import { totalDownloads } from '../config/releases';

/** For the badge in the README of the repository, in the format of shields.io. */
export const GET = () =>
  Response.json({ schemaVersion: 1, label: 'downloads', message: totalDownloads, color: 'brightgreen' });
