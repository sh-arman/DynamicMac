/** Facts about the app. Each one is taken from the repository, so change them there first. */
export const product = {
  name: 'DynamicMac',
  tagline: 'Your Mac. One beautiful command center.',
  description:
    'DynamicMac turns the top of your Mac’s screen into a small workspace. Calendar, mail, clipboard, music and system, one glance away.',
  minimumSystem: 'macOS 14 or later',
  minimumSystemVersion: '14.0',
  repository: 'https://github.com/sh-arman/DynamicMac',
  branch: 'arman-main',
  homebrew: 'brew install --cask sh-arman/dynamicmac/dynamicmac',
  license: 'MIT',
} as const;

/** A document of the repository on GitHub. */
export const file = (path: string) => `${product.repository}/blob/${product.branch}/${path}`;

export const links = {
  releases: `${product.repository}/releases`,
  latest: `${product.repository}/releases/latest`,
  issues: `${product.repository}/issues`,
  documentation: `${product.repository}#readme`,
  install: file('docs/INSTALL.md'),
  limits: file('docs/LIMITS.md'),
  measurements: `${product.repository}/tree/${product.branch}/docs/performance`,
  license: file('LICENSE'),
  security: file('SECURITY.md'),
  apple: 'https://support.apple.com/guide/mac-help/mh40616/mac',
} as const;
