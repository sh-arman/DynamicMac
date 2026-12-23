// Runs on YouTube pages only. Tells the app what the player does, and does what the island asks for.
(() => {
// An earlier version of the extension leaves its script behind, but without a runtime.
if (globalThis.isServed?.()) return;
globalThis.isServed = () => Boolean(chrome.runtime?.id);
const isMusic = location.hostname === "music.youtube.com";
let port, last = "", timer;

const video = () => {
  const found = document.querySelector("video.html5-main-video") || document.querySelector("video");
  return found && found.currentSrc ? found : null;
};

const isPlayer = () => isMusic || /^\/(watch|shorts|live)/.test(location.pathname);

function state() {
  const player = isPlayer() && video();
  if (!player) return null;
  const song = navigator.mediaSession?.metadata;
  return {
    title: song?.title || document.title.replace(/^\(\d+\)\s*/, "").replace(/ - YouTube( Music)?$/, ""),
    artist: song?.artist || "",
    duration: Number.isFinite(player.duration) ? player.duration : 0,
    position: player.currentTime,
    playing: !player.paused && !player.ended,
    music: isMusic,
    volume: player.muted ? 0 : player.volume,
  };
}

function report() {
  const now = state();
  const text = JSON.stringify(now);
  if (text === last) return;
  last = text;
  send({ type: "state", state: now && { ...now, at: Date.now() } });
}

function send(message) {
  try {
    if (!port) {
      port = chrome.runtime.connect();
      port.onMessage.addListener(run);
      port.onDisconnect.addListener(() => { port = null; last = ""; });
    }
    port.postMessage(message);
  } catch {
    // The extension was removed or updated. This page is served by its next version after a reload.
    clearInterval(timer);
  }
}

// The title arrives a moment after the video.
const soon = () => { report(); setTimeout(report, 400); setTimeout(report, 2000); };
const events = ["volumechange", "play", "playing", "pause", "ended", "seeked", "loadedmetadata", "emptied"];
for (const name of events) document.addEventListener(name, soon, true);
document.addEventListener("yt-navigate-finish", soon);
timer = setInterval(() => { if (video() && !video().paused) report(); }, 5000);
soon();

function run({ action, value }) {
  const player = isPlayer() && video();
  if (!player) return;
  const press = (selector) => {
    const button = document.querySelector(selector);
    const isVisible = button && button.offsetParent;
    if (isVisible) button.click();
    return isVisible;
  };
  switch (action) {
    case "playPause": player.paused ? player.play() : player.pause(); break;
    case "seek": if (Number.isFinite(value)) player.currentTime = value; break;
    case "volume":
      if (!(value >= 0 && value <= 1)) break;
      player.volume = value;
      player.muted = value === 0;
      break;
    case "next": press(isMusic ? "ytmusic-player-bar .next-button" : ".ytp-next-button"); break;
    // A single video has no previous one, so it starts over.
    case "previous":
      if (!press(isMusic ? "ytmusic-player-bar .previous-button" : ".ytp-prev-button")) player.currentTime = 0;
      break;
    case "image": send({ type: "image", image: image(player) }); break;
  }
}

function image(player) {
  try {
    const size = Math.min(player.videoWidth, player.videoHeight);
    if (!size) return "";
    const canvas = document.createElement("canvas");
    canvas.width = canvas.height = 160;
    canvas.getContext("2d").drawImage(
      player, (player.videoWidth - size) / 2, (player.videoHeight - size) / 2, size, size, 0, 0, 160, 160);
    return canvas.toDataURL("image/jpeg", 0.7).split(",")[1] || "";
  } catch {
    return "";
  }
}
})();
