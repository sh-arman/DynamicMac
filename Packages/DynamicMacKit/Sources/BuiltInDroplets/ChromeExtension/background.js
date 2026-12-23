// Passes messages between the YouTube pages and DynamicMac. It has no access to other pages and no network.
const pages = new Map();
let app, triedAt = 0;

function connect() {
  // Without the app running, Chrome would start its helper again and again.
  if (app || Date.now() - triedAt < 15000) return;
  triedAt = Date.now();
  app = chrome.runtime.connectNative("io.github.sh_arman.dynamicmac");
  app.onMessage.addListener(command);
  app.onDisconnect.addListener(() => { void chrome.runtime.lastError; app = null; });
  app.postMessage({ type: "hello", version: chrome.runtime.getManifest().version });
  for (const id of pages.keys()) tell(id);
}

function tell(id) {
  const page = pages.get(id);
  if (app && page) app.postMessage({ type: "state", id, front: page.front, state: page.state });
}

async function command({ id, action, value }) {
  // The app was updated and brought a newer version of these files.
  if (action === "reload") return chrome.runtime.reload();
  const page = pages.get(id);
  if (!page) return;
  if (action !== "show") return page.port.postMessage({ action, value });
  const tab = await chrome.tabs.update(id, { active: true });
  await chrome.windows.update(tab.windowId, { focused: true });
}

async function look(id) {
  const page = pages.get(id);
  if (!page) return;
  try {
    const tab = await chrome.tabs.get(id);
    const window = await chrome.windows.get(tab.windowId);
    const front = tab.active && window.focused;
    if (front === page.front) return;
    page.front = front;
    tell(id);
  } catch {
    // It has just been closed.
  }
}

const lookAtAll = () => { for (const id of pages.keys()) look(id); };
chrome.tabs.onActivated.addListener(lookAtAll);
chrome.windows.onFocusChanged.addListener(lookAtAll);

chrome.runtime.onConnect.addListener((port) => {
  const id = port.sender?.tab?.id;
  if (id === undefined || port.sender.frameId !== 0) return;
  pages.set(id, { port, state: null, front: false });
  look(id);
  port.onMessage.addListener((message) => {
    const page = pages.get(id);
    if (page?.port !== port) return;
    if (message.type === "state") {
      page.state = message.state;
      if (app) tell(id); else if (page.state) connect();
    } else if (message.type === "image" && app) {
      app.postMessage({ type: "image", id, image: message.image });
    }
  });
  port.onDisconnect.addListener(() => {
    if (pages.get(id)?.port !== port) return;
    pages.delete(id);
    app?.postMessage({ type: "gone", id });
    // The helper of the app has nothing to do without a page.
    if (!pages.size) { app?.disconnect(); app = null; triedAt = 0; }
  });
});

// Lets the app know at once that the extension is there.
chrome.runtime.onInstalled.addListener(() => {
  connect();
  setTimeout(() => { if (!pages.size) { app?.disconnect(); app = null; triedAt = 0; } }, 5000);
});

// Serves the pages that were open before. One that is served already ignores this.
async function join() {
  const { matches: url, js: files } = chrome.runtime.getManifest().content_scripts[0];
  for (const { id } of await chrome.tabs.query({ url })) {
    chrome.scripting.executeScript({ target: { tabId: id }, files }).catch(() => {});
  }
}
join();
