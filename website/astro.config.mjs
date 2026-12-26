import sitemap from '@astrojs/sitemap';
import { defineConfig } from 'astro/config';

// The address of the site, with its folder. Set SITE_URL in the build once there is a custom domain.
const address = new URL(process.env.SITE_URL || 'https://sh-arman.github.io/DynamicMac/');

export default defineConfig({
  site: address.origin,
  base: address.pathname,
  integrations: [sitemap()],
  // privacy.html and terms.html, because Google's sign-in and the app refer to /privacy and /terms.
  build: { inlineStylesheets: 'always', format: 'file' },
  // The minifier puts animation-timeline into the animation shorthand, which browsers do not read.
  vite: { build: { cssMinify: false } },
});
