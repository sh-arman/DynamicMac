/** The screenshots, in public/assets/screenshots as <file>-800 and <file>-1600. */
export const gallery = [
  {
    file: 'dashboard',
    name: 'Dashboard',
    alt: 'The dashboard with cards for calendar, mail, music, battery, system and timer',
  },
  { file: 'calendar-month', name: 'Calendar', alt: 'The calendar page with a whole month of sample events' },
  {
    file: 'mail',
    name: 'Mail',
    alt: 'The mail page with sample messages, their senders, subjects and first words',
  },
  {
    file: 'system-monitor',
    name: 'System',
    alt: 'The system monitor with graphs for processor, memory, network and disk',
  },
  {
    file: 'clipboard',
    name: 'Clipboard',
    alt: 'The clipboard page with sample text, links, colors and images',
  },
  { file: 'settings-privacy', name: 'Settings', alt: 'The privacy page of the settings' },
  {
    file: 'connected-accounts',
    name: 'Accounts',
    alt: 'The page Connected Accounts, with a Disconnect button for Apple Calendar and Apple Mail',
  },
] as const;
