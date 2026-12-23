// What every part of the desk shares: which cards exist, which float, and the
// few operations that move them. Long steps run as jobs in the launcher's copy,
// because a title bar's own copy goes away the moment its card moves.
import { appHome, closeOverlay, hc, layout, openOverlay, panes, props, readTextFile, run, setShared, settings, shared, spaces, terminals, writeTextFile } from "herdr";
import { cardNode, depth, docked, dockOf, find, nodeId, put, SIDES, take, tidy, untidy } from "./tree.js";

export const S = globalThis[Symbol.for("star.desk")] ??= { windows: new Map(), heads: new Map(), queue: [], wake: null, drag: null, hint: null };

export const NIGHT = "#090b28";
const icon = name => `mods/star-desk/icons/${name}.svg`;
export const CARDS = {
  whale: { name: "별고래", icon: icon("whale"), side: "top", size: [980, 340], look: { background: NIGHT } },
  files: { name: "파일", icon: icon("folder"), side: "right", size: [420, 640] },
  // These two first open as windows, so the terminals keep their width.
  view: { name: "보기", icon: icon("picture"), side: "right", size: [1040, 720], float: true },
  web: { name: "Chrome", icon: icon("globe"), side: "right", size: [1280, 860], float: true },
};
const own = name => CARDS[name] && name !== "whale" ? { mod: "star-desk", props: { role: name } } : null;
const TERMINAL = { name: "터미널", icon: icon("terminal"), side: "right", size: [940, 580] };
export const card = name => CARDS[name] ?? TERMINAL;
// A terminal taken out of its tab is a card of its own: "t-<address>".
export const terminalOf = name => name?.startsWith("t-") ? name.slice(2) : null;

export const zoom = () => Number(settings()?.zoom) || 1;
export const tree = () => JSON.parse(JSON.stringify(layout() ?? {}));
export const store = () => shared("star.cards") ?? {};
export function remember(name, patch) {
  setShared("star.cards", { ...store(), [name]: { ...store()[name], ...patch } });
}
export function forget(name) {
  const all = { ...store() };
  delete all[name];
  setShared("star.cards", all);
}

export const live = address => terminals().some(t => t.address === address && t.state !== "finished");
// Reading the store too makes whoever asks draw again when a card opens or closes.
export const isFloating = name => { store(); return S.windows.has(name); };
export const isDocked = name => { const n = find(layout(), nodeId(name)); return Boolean(n && !n.hidden); };
export const isOpen = name => isFloating(name) || isDocked(name);

// Herdr's own panel shows files or changes, by the tab bar's buttons.
export const showsChanges = () => S.windows.has("files") ? S.windows.get("files").content?.mod === "changes" : find(layout(), "panel-body")?.active === "changes";

function contentOf(name, node) {
  const body = node?.children?.at(-1);
  if (body?.type === "stack") return body.active === "changes" ? { mod: "changes", props: { bare: true } } : { mod: "star-desk", props: { role: "files" } };
  const address = terminalOf(name);
  return body?.content ?? S.windows.get(name)?.content ?? store()[name]?.content ?? (address ? { terminal: address } : own(name));
}

// The files panel nests too deep for a command inside the top or bottom dock.
// Writing the layout's file does the same: the app picks it up right away.
export function setLayout(root) {
  if (depth({ layout: tidy(root) }) <= 16) return run("layout.set", { layout: root });
  const path = `${appHome()}/layouts/${shared("layout")}.json`;
  post(async () => { await writeTextFile(path, `${JSON.stringify(root, null, 2)}\n`, await readTextFile(path)); });
}

const mod = (id, props, size) => ({ id, type: "block", size: { px: size }, content: { mod: "star-desk", props } });

// Opens (or opens again, with another size) a card as a window of its own.
export function openWindow(name, content, { x, y, w, h } = {}) {
  const old = S.windows.get(name), kept = store()[name] ?? {}, [dw, dh] = card(name).size;
  const box = { x: x ?? old?.x ?? kept.x, y: y ?? old?.y ?? kept.y, w: w ?? old?.w ?? kept.w ?? dw, h: h ?? old?.h ?? kept.h ?? dh };
  const id = openOverlay({
    kind: "window", width: box.w, height: box.h, ...(Number.isFinite(box.x) && Number.isFinite(box.y) ? { at: { x: box.x, y: box.y } } : {}),
    layout: { type: "column", resizable: false, children: [
      mod("title", { role: "title", card: name }, 30),
      { id: "middle", type: "row", resizable: false, children: [
        { id: "body", type: "block", content },
        mod("right", { role: "edge", card: name, side: "right" }, 6),
      ] },
      mod("bottom", { role: "edge", card: name, side: "bottom" }, 9),
    ] },
  });
  S.windows.delete(name);
  S.windows.set(name, { ...box, id, content });
  if (old) closeOverlay(old.id);
  remember(name, { ...box, content, open: "float" });
  return id;
}

// Where a floating window is, window px, by the rules Herdr places it with.
export function windowRect(name, view) {
  const o = S.windows.get(name), z = zoom(), keep = 48;
  const w = o.w <= 1 ? o.w * view.width : o.w * z, h = o.h <= 1 ? o.h * view.height : o.h * z;
  // Herdr centers what is inside the 1 px border.
  const x = Number.isFinite(o.x) ? o.x : (view.width - w) / 2 + 1, y = Number.isFinite(o.y) ? o.y : (view.height - h) / 2 + 1;
  return { x: Math.max(keep + 2 - w, Math.min(x, view.width - keep)), y: Math.max(0, Math.min(y, view.height - keep)), w, h };
}
// S.windows is in the order Herdr stacks them: the one pressed last is on top.
export const windowsAbove = (name, view) => { const all = [...S.windows.keys()]; return all.slice(all.indexOf(name) + 1).map(n => windowRect(n, view)); };
export function raise(name) {
  const w = S.windows.get(name);
  if (!w) return;
  S.windows.delete(name);
  S.windows.set(name, w);
}
const crosses = (a, b) => a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h;
// To the front without a press Herdr could see: opened again, it is the top one.
export function bring(name, view = window.viewport_size()) {
  const w = S.windows.get(name);
  if (w && windowsAbove(name, view).some(r => crosses(r, windowRect(name, view)))) openWindow(name, w.content);
}
export function topAt(at, view) {
  return [...S.windows.keys()].reverse().find(n => { const r = windowRect(n, view); return at.x >= r.x && at.x < r.x + r.w && at.y >= r.y && at.y < r.y + r.h; });
}
export const closeMe = () => closeOverlay(props().overlay);

export function closeWindow(name) {
  const w = S.windows.get(name);
  if (!w) return;
  S.windows.delete(name);
  closeOverlay(w.id);
}

export function floatCard(name, box) {
  const root = tree(), node = find(root, nodeId(name));
  const content = contentOf(name, node);
  if (!content) return false;
  const side = dockOf(root, name);
  if (node) {
    // The files panel stays in the layout, hidden, so the tab bar's buttons still find it.
    if (name === "files") node.hidden = true; else take(root, name);
    setLayout(root);
  }
  openWindow(name, content, box);
  if (side) remember(name, { side });
  return true;
}

export function dockCard(name, side, at) {
  const root = tree();
  if (!find(root, `dock-${side}`)) return false;
  let node = take(root, name);
  const content = contentOf(name, node);
  if (!node) {
    if (!content) return false;
    node = cardNode(name, content, card(name).look);
  }
  put(root, node, side, at);
  setLayout(root);
  closeWindow(name);
  remember(name, { side, content, open: "dock" });
  return true;
}

export function toggleFloat(name) {
  if (isFloating(name)) return dockCard(name, store()[name]?.side ?? card(name).side);
  return floatCard(name);
}

export function closeCard(name) {
  const root = tree(), node = find(root, nodeId(name)), content = contentOf(name, node);
  if (node) {
    if (name === "files") node.hidden = true; else take(root, name);
    setLayout(root);
  }
  closeWindow(name);
  remember(name, { open: null, content });
  return content;
}

// A card whose program ended leaves its title bar behind in the dock: sweep it.
const empty = node => node.id !== "panel" && !(node.children ?? []).some(n => n.id === `${node.id}-body`);
// Terminals taken out of a tab that have ended since: nothing to come back to.
const ended = () => Object.keys(store()).filter(name => terminalOf(name) && !isOpen(name) && terminals().length && !live(terminalOf(name)));
export const needsSweep = () => ended().length > 0 || SIDES.some(side => (find(layout(), `dock-${side}`)?.children ?? []).some(empty)) || untidy(layout()).length > 0 || (isFloating("files") && isDocked("files"));
export function sweep() {
  const root = tree();
  let gone = false;
  for (const side of SIDES) for (const node of [...(find(root, `dock-${side}`)?.children ?? [])]) {
    if (empty(node)) {
      take(root, node.id.replace(/^card-/, ""));
      gone = true;
    }
  }
  if (gone) return setLayout(root);
  ended().forEach(forget);
  // The tab bar's own buttons show and hide the files panel: its dock follows.
  for (const { dock, hide } of untidy(root)) run(hide ? "layout.hide" : "layout.show", { id: dock.id });
  // Shown there again while it also floats: one of them is enough.
  if (isFloating("files") && isDocked("files")) { closeWindow("files"); remember("files", { open: "dock" }); }
}

// ---- jobs: steps that wait for Herdr, run by the launcher's copy

export function post(job) {
  S.queue.push(job);
  S.wake?.();
}
export const nextJob = () => S.queue.length ? Promise.resolve(S.queue.shift())
  : new Promise(done => { S.wake = () => { S.wake = null; done(S.queue.shift()); }; });

export async function until(cx, test, ms = 3000) {
  for (let left = ms; left > 0; left -= 30) {
    const hit = test();
    if (hit) return hit;
    await cx.sleep(30);
  }
  return test() || null;
}

// Watched for a while after a move, so none is left without a place (guard.js).
const moving = address => (S.moved ??= new Map()).set(address, { at: Date.now() });
export const paneOf = address => panes().find(p => p.terminal === address);
const shownTab = () => spaces().find(s => s.active)?.tabs.find(t => t.active)?.id;
export const tabPanes = () => { const tab = shownTab(); return panes().filter(p => p.tab === tab); };

// Out of its tab, into a window. The program inside keeps running throughout.
export function popOut(address, box) {
  const pane = paneOf(address);
  if (pane && panes().filter(p => p.tab === pane.tab).length < 2) return false;
  const name = `t-${address}`;
  moving(address);
  openWindow(name, { terminal: address }, box);
  if (pane) {
    run("terminal.park", { terminal: address });
    post(async cx => {
      if (await until(cx, () => !paneOf(address))) await hc(["keep", address]);
    });
  }
  return true;
}

// Back into the shown tab, beside `target` (else the last pane there).
export function backToTab(address, { target, edge = "right" } = {}) {
  moving(address);
  post(async cx => {
    if (paneOf(address)) {
      run("terminal.park", { terminal: address });
      await until(cx, () => !paneOf(address));
    }
    const beside = target ?? tabPanes().at(-1)?.pane;
    if (beside) run("pane.focus", { pane: beside });
    run("terminal.keep", { terminal: address, place: !beside ? "tab" : edge === "top" || edge === "bottom" ? "down" : "right" });
    let pane = await until(cx, () => paneOf(address)?.pane);
    if (!pane && beside) {
      run("terminal.keep", { terminal: address, place: "tab" });
      pane = await until(cx, () => paneOf(address)?.pane);
    }
    const name = `t-${address}`;
    // Never leave a running terminal without a place to see it.
    if (!pane) { if (!isOpen(name)) openWindow(name, { terminal: address }); return; }
    if (beside && (edge === "left" || edge === "top")) run("pane.swap", { pane, target: beside });
    run("pane.focus", { pane });
    const root = tree();
    if (take(root, name)) setLayout(root);
    closeWindow(name);
    forget(name);
  });
}

// Straight from its tab into a dock.
export function dockTerminal(address, side, at) {
  const pane = paneOf(address);
  if (pane && panes().filter(p => p.tab === pane.tab).length < 2) return;
  moving(address);
  if (pane) run("terminal.park", { terminal: address });
  dockCard(`t-${address}`, side, at);
  if (pane) post(async cx => { if (await until(cx, () => !paneOf(address))) await hc(["keep", address]); });
}

// A card with something running behind it says here how to end that.
export const closers = {}, titles = new Map(), extras = new Map();
export function open(name) {
  if (isOpen(name)) return;
  const c = store()[name], content = contentOf(name, find(tree(), nodeId(name)));
  if (!content) return;
  return (c?.last ?? (card(name).float ? "float" : "dock")) === "float" ? floatCard(name) || openWindow(name, content) : dockCard(name, c?.side ?? card(name).side);
}
// As large as the window allows, and back. Title bars do it on a double-click.
export function toggleBig(name) {
  const w = S.windows.get(name);
  if (!w) return floatCard(name);
  if (w.before) return openWindow(name, w.content, w.before);
  const before = { x: w.x, y: w.y, w: w.w, h: w.h };
  openWindow(name, w.content, { x: NaN, y: NaN, w: 0.94, h: 0.9 });
  S.windows.get(name).before = before;
}
export function shut(name) {
  remember(name, { last: isFloating(name) ? "float" : "dock" });
  const content = closeCard(name);
  closers[name]?.(content, name);
}

// The windows that were open when Herdr (or this layout) was last left.
export async function restore(cx) {
  const waiting = Object.entries(store()).filter(([name, c]) => c.open === "float" && !isFloating(name));
  if (!waiting.length) return;
  await until(cx, () => terminals().length > 0, 8000);
  for (const [name, c] of waiting) {
    if (isOpen(name)) continue;
    if (!c.content || (c.content.terminal && !live(c.content.terminal))) remember(name, { open: null });
    else openWindow(name, c.content);
  }
}

// "photo 2" before "photo 10".
const pieces = s => s.normalize("NFC").toLowerCase().match(/\d+|\D+/g) ?? [];
export function byName(a, b) {
  const x = pieces(a), y = pieces(b);
  for (let i = 0; i < Math.min(x.length, y.length); i++) {
    const n = Number(x[i]) - Number(y[i]);
    if (n) return n;
    if (Number.isNaN(n) && x[i] !== y[i]) return x[i] < y[i] ? -1 : 1;
  }
  return x.length - y.length || (a < b ? -1 : 1);
}
export const appFolder = () => appHome();

export { docked, dockOf, find, SIDES };
