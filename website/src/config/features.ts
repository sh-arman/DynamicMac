/** The pinned tour. Texts follow README.md and docs/LIMITS.md. */
export const features = [
  {
    id: 'dashboard',
    clip: 'dashboard',
    title: 'Everything important. One glance.',
    text: 'The dashboard of the window shows the same cards as your island, so the day fits on one page.',
    points: [
      'Calendar, mail, music, battery, system and timer',
      'Drag cards in, out and around',
      'Seven layouts to start from',
    ],
    detail: '',
    label:
      'The dashboard with music, a month, system readings, battery, a timer and mail. The month changes and new mail arrives.',
  },
  {
    id: 'calendar',
    clip: 'calendar',
    title: 'Your schedule, always in sight.',
    text: 'Day, week, month or agenda. The next meeting comes with a Join button and a reminder.',
    points: [
      'Calendars of this Mac, or your Google calendar',
      'Add, change and delete events of this Mac',
      'A countdown beside the notch before a meeting',
    ],
    detail: 'Events from a Google sign-in are shown, not changed.',
    label: 'The calendar page goes from one week to the next, then to the month and the agenda.',
  },
  {
    id: 'mail',
    clip: 'mail',
    title: 'Your inbox, without the distraction.',
    text: 'Who wrote, what about and the first words. Open a message only when it matters.',
    points: [
      'Unread and important at one press',
      'Search the newest messages',
      'New mail appears beside the notch, or stays quiet',
    ],
    detail: 'Works with the Mail app and Gmail. First words come from the Mail app only.',
    label: 'The mail page scrolls through messages, shows only unread ones and searches for a word.',
  },
  {
    id: 'system',
    clip: 'system',
    title: 'Know your Mac at a glance.',
    text: 'Processor, memory, network and disk as live graphs, with the busiest apps below.',
    points: [
      'Warnings for heat, memory and space',
      'Clean moves app caches and old logs to the Trash',
      'The cleaner looks only in folders you allow',
    ],
    detail: 'macOS has no public way to read graphics load or temperature, so they are not shown.',
    label:
      'The system monitor with live graphs, scrolled down to the busiest apps, the battery and the heat level.',
  },
  {
    id: 'battery',
    clip: 'battery',
    title: 'Stay aware of your battery.',
    text: 'Plug in or unplug, and the notch says so. The card shows the charge and the time left.',
    points: [
      'Charging, full, plugged in or on battery',
      'Time until full, and time left',
      'A warning at 20, 10 and 5 percent',
    ],
    detail: '',
    label:
      'The island with a charging battery that goes from 80 to 82 percent, is unplugged and shows a notice.',
  },
] as const;
