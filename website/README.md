# The DynamicMac website

A static site made with [Astro](https://astro.build). No trackers, no cookies, and nothing is loaded from other servers.

```sh
cd website
npm install
npm run dev        # http://localhost:4321/DynamicMac/
npm run releases   # reads the newest releases from GitHub
npm run lint && npm run check && npm test && npm run build
```

You need Node 22.12 or later.

## Change something

| What                                          | Where                                                             |
| --------------------------------------------- | ----------------------------------------------------------------- |
| Name, description, system, links              | `src/config/product.ts`                                           |
| Text and links about the creator              | `src/config/creator.ts`                                           |
| The five features of the tour                 | `src/config/features.ts`                                          |
| Screenshots, questions                        | `src/config/gallery.ts`, `src/config/faq.ts`                      |
| Version, date, size, checksum, download count | Nowhere. They come from GitHub Releases                           |
| Changelog, privacy policy                     | `CHANGELOG.md` and `PrivacyPolicy.md` of the app, `docs/terms.md` |
| Colors and type                               | `src/styles/global.css`                                           |

Betas and drafts are never offered. If GitHub cannot be reached, the build uses the saved `src/data/releases.json`. If no release has a DMG, the build stops.

The download count is GitHub's own for the DMG files of all stable releases, so the website, the README and Homebrew are included and checksum files are not. The badge in the README reads the same number from `downloads.json`. Nothing here may request a DMG in a build or a test, because GitHub could count it.

## Online

The site is at <https://sh-arman.github.io/DynamicMac/>, on GitHub Pages. In the repository, Settings, Pages, Source should be **GitHub Actions**. With a branch as the source, every push also publishes the plain pages of `docs/`, and the workflow then publishes the site again, so the old pages can show for about a minute. No secrets are needed.

Every change on `arman-main`, every release and a run every three hours update it, with the workflow [Website](https://github.com/sh-arman/DynamicMac/actions/workflows/website.yml). GitHub pauses timed runs after 60 days without a commit.

Keep `/privacy` and `/terms`, and the part about Google accounts on the first page. Google's sign-in refers to them. The terms come from `docs/terms.md`.

### Your own domain

Add it under Settings, Pages, Custom domain. Then set the repository variable `SITE_URL` to it, such as `https://example.com/`, and run the workflow again. The addresses at Google's sign-in need the same change.

## Pictures and clips

They are in `public/assets`. All show the real app with made-up data. [recording/README.md](recording/README.md) tells how to film them again.

- [x] Clips: overview, island, dashboard, calendar, mail, system, battery, settings, clipboard, command search
- [x] Screenshots: dashboard, calendar, mail, system, clipboard, settings, accounts, layout, appearance, cleaner, music
- [ ] Film again when the look of the app changes
