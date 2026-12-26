import { at } from '../lib/at';
import { links, product } from './product';

/** Answers may hold simple HTML. They follow docs/INSTALL.md and docs/LIMITS.md. */
export const faq = [
  { question: 'Is DynamicMac free?', answer: 'Yes. No price, no account, no ads.' },
  {
    question: 'Which versions of macOS does it run on?',
    answer:
      'macOS 14 or later. It was used by hand on macOS 27.3, and starting it was checked on macOS 15 and 26. macOS 14 has not been tested yet.',
  },
  {
    question: 'Does it support Apple silicon?',
    answer: 'Yes. One download holds the versions for both kinds of processor.',
  },
  {
    question: 'Does it support Intel Macs?',
    answer: `It is built for Intel too, but nobody has tested it on one yet. If you do, <a href="${links.issues}">tell us how it went</a>.`,
  },
  {
    question: 'Do I need a Mac with a notch?',
    answer: 'No. On a display without one, the island floats at the top.',
  },
  {
    question: 'How do I install it?',
    answer: `Open the DMG and drag DynamicMac to Applications. The steps are <a href="${at('#install')}">further up</a>.`,
  },
  {
    question: 'Why does macOS show a security warning?',
    answer: `Because Apple has not checked the app. Apple does that only for apps from paid developer accounts, and DynamicMac does not have one. The warning does not mean that malware was found. You can allow this one app in System Settings, as <a href="${links.apple}">Apple describes</a>, and leave every protection of macOS on.`,
  },
  {
    question: 'How do I connect Calendar and Mail?',
    answer:
      'Open the Calendar or Mail page and press Connect. The best way is through the accounts of your Mac: add Google, Outlook or Exchange in System Settings, Internet Accounts. The Gmail sign-in inside the app also works, but Google has not verified it, so it shows a warning and lets in only a limited number of people.',
  },
  {
    question: 'Can I disconnect my accounts?',
    answer:
      'Yes, at any time in Settings, Privacy & Accounts. It lists every account and app that is connected, each with a Disconnect button. For Gmail this deletes the key from your Keychain, asks Google to end the access and tells you whether Google confirmed it.',
  },
  {
    question: 'How do I update it?',
    answer: `Download the new DMG and replace the app in Applications, or run <code>brew upgrade --cask dynamicmac</code>. The app does not update itself. macOS may ask you to press Open Anyway again.`,
  },
  {
    question: 'How do I uninstall it?',
    answer:
      'Press Uninstall DynamicMac in Settings, Advanced. It deletes what the app saved, ends the sign-ins and shows the app in Finder. Then move the app to the Trash. If you only delete the app, macOS keeps its data, and a new copy asks whether to continue with it or to start fresh.',
  },
  {
    question: 'How do I report a bug?',
    answer: `<a href="${links.issues}">Open an issue on GitHub</a>. Please leave private text out of it.`,
  },
  {
    question: 'Is it open source?',
    answer: `Yes, under the <a href="${links.license}">${product.license} license</a>. The whole code is <a href="${product.repository}">on GitHub</a>.`,
  },
];
