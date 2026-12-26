// Recordings load when they come near, play while they are visible, and stop when the visitor says so.
const reduced = matchMedia('(prefers-reduced-motion: reduce)');
const wide = matchMedia('(min-width: 1000px)');

interface Clip {
  video: HTMLVideoElement;
  button: HTMLButtonElement | null;
  isVisible: boolean;
  /** What the visitor chose with the button. Until then the setting for reduced motion decides. */
  choice: 'play' | 'pause' | null;
}

const clips = new Map<Element, Clip>();

function update(clip: Clip) {
  const { video, button } = clip;
  if (!button) return;
  const stage = video.closest('[data-stage]');
  const isBehind = wide.matches && stage !== null && !stage.classList.contains('on');
  const wants = clip.choice ? clip.choice === 'play' : !reduced.matches;
  if (clip.isVisible && !isBehind && !document.hidden && wants) {
    // Low Power Mode can refuse. The button then offers to play.
    video.play().catch(() => showState(clip));
  } else {
    video.pause();
  }
}

function showState({ video, button }: Clip) {
  button?.classList.toggle('is-paused', video.paused);
  button?.setAttribute('aria-label', video.paused ? 'Play the recording' : 'Pause the recording');
}

const near = new IntersectionObserver(
  (entries) => {
    for (const entry of entries) {
      if (!entry.isIntersecting) continue;
      near.unobserve(entry.target);
      const { video } = clips.get(entry.target)!;
      if (video.dataset.poster)
        video.poster = `${video.dataset.poster}-${video.clientWidth * devicePixelRatio > 900 ? 1600 : 800}.webp`;
      if (!clips.get(entry.target)!.button) video.preload = 'auto';
    }
  },
  { rootMargin: '60% 40%' },
);
const visible = new IntersectionObserver(
  (entries) => {
    for (const entry of entries) {
      const clip = clips.get(entry.target)!;
      clip.isVisible = entry.isIntersecting;
      update(clip);
    }
  },
  { threshold: 0.35 },
);

for (const element of document.querySelectorAll('[data-clip]')) {
  const video = element.querySelector('video')!;
  const button = element.querySelector('button');
  const clip: Clip = { video, button, isVisible: false, choice: null };
  clips.set(element, clip);
  video.controls = false;
  video.muted = true;
  if (button) {
    button.hidden = false;
    button.addEventListener('click', () => {
      clip.choice = video.paused ? 'play' : 'pause';
      update(clip);
    });
    for (const name of ['play', 'pause']) video.addEventListener(name, () => showState(clip));
    showState(clip);
  }
}

// The page itself comes first. The posters are there meanwhile.
const start = () => {
  for (const element of clips.keys()) {
    near.observe(element);
    visible.observe(element);
  }
};
const startSoon = () =>
  'requestIdleCallback' in window ? requestIdleCallback(start, { timeout: 1500 }) : setTimeout(start, 200);
if (document.readyState === 'complete') startSoon();
else addEventListener('load', startSoon);

const updateAll = () => clips.forEach(update);
for (const name of ['stagechange', 'visibilitychange']) document.addEventListener(name, updateAll);
reduced.addEventListener('change', updateAll);
wide.addEventListener('change', updateAll);

const reveal = new IntersectionObserver(
  (entries) => {
    for (const entry of entries) {
      if (!entry.isIntersecting) continue;
      entry.target.classList.add('seen');
      reveal.unobserve(entry.target);
    }
  },
  { threshold: 0.2 },
);
for (const element of document.querySelectorAll('[data-reveal]')) reveal.observe(element);

for (const button of document.querySelectorAll<HTMLButtonElement>('[data-copy]')) {
  button.hidden = false;
  button.addEventListener('click', async () => {
    try {
      await navigator.clipboard.writeText(button.dataset.copy!);
      button.textContent = 'Copied';
    } catch {
      button.textContent = 'Not copied';
    }
    setTimeout(() => (button.textContent = 'Copy'), 1600);
  });
}
