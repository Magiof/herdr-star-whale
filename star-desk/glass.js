// Chrome and videos are drawn by a small helper program, on a window glued exactly
// over their card. Herdr has nothing to redraw for them, so nothing stutters. This is
// the line to that helper: what should show, where, and what it says back.
import { div, image } from "gpui-kit";
import net from "net";
import { Buffer } from "buffer";
import { exec, home, notify, window as win } from "herdr";
import * as D from "./state.js";
import { measure, nodeId } from "./tree.js";

const { S } = D;
export const HELPER = () => `${home()}/.local/share/star-desk/bin/star-desk`;
export const G = S.glass ??= { want: new Map(), placed: new Map(), page: new Map(), still: new Map(), problem: new Map(), areas: new Map(), over: new Set(), acts: {}, out: [], waiting: new Set(), sock: null, wake: null, start: null, moving: null };

// Copies that show something of the helper draw again when it changes.
export function follow(view, cx) {
  cx.spawn(async cx => {
    while (!view.gone) {
      await new Promise(r => G.waiting.add(r));
      if (view.gone) return;
      view.woke?.(cx);
      cx.notify();
    }
  });
}
export function changed() { const all = [...G.waiting]; G.waiting.clear(); for (const r of all) r(); }
export const syncAll = () => { for (const a of G.areas.values()) a.sync(); };
// Our own menus open above the cards: what the helper shows steps back meanwhile.
export function cover(id, on) { if (on) G.over.add(id); else G.over.delete(id); syncAll(); }

export function say(m) { if (!G.sock) return; G.out.push(`${JSON.stringify(m)}\n`); G.wake?.(); }
// An address is for opening once; after that the helper knows its tabs by itself.
const once = ({ url, ...spec }) => spec;
export function want(id, spec) {
  G.problem.delete(id);
  G.want.set(id, G.sock ? once(spec) : spec);
  if (G.sock) say({ t: "open", id, ...spec }); else G.start?.();
}
export function drop(id) {
  for (const m of [G.want, G.placed, G.page, G.still, G.problem]) m.delete(id);
  D.titles.delete(id);
  // Chrome ends with its card. The helper itself leaves a little later, if nothing else comes.
  say({ t: "close", id });
}
export const tell = (id, what, more = {}) => say({ t: "tell", id, do: what, ...more });

// A link: in the Chrome card, opened if it was closed. The keyboard stays where it is.
export function openLink(url) {
  if (G.want.has("web")) tell("web", "open", { url, quiet: true }); else want("web", { kind: "web", url });
  if (D.isOpen("web")) D.bring("web"); else D.open("web");
}

export function hear(m) {
  if (m.t === "page") { G.page.set(m.id, m); D.titles.set(m.id, m.title || D.card(m.id).name); G.problem.delete(m.id); }
  else if (m.t === "still") G.still.set(m.id, m.file);
  else if (m.t === "key") { if (m.on) D.bring(m.id); }
  else if (m.t === "problem") G.problem.set(m.id, m.text);
  else if (m.t === "act") G.acts[m.do]?.(m.id);
  else if (m.t === "note") notify({ title: m.title, body: m.body });
  else if (m.t === "gone") { G.placed.delete(m.id); if (G.want.has(m.id)) say({ t: "open", id: m.id, ...G.want.get(m.id) }); }
  changed();
}

// Kept up by the launcher's copy: it starts the helper once something wants it.
export async function serve(cx, alive) {
  while (alive()) {
    if (!G.want.size) await new Promise(r => { G.start = r; });
    G.start = null;
    if (!alive()) return;
    let sock = null;
    try {
      const r = await exec(HELPER(), ["start"], { timeout: 20000 }), o = JSON.parse(r.stdout || "{}");
      if (!o.port) throw new Error(o.error ?? (r.stderr || "답이 없습니다"));
      sock = await net.connect("127.0.0.1", o.port);
      await sock.write(`${JSON.stringify({ token: o.token })}\n`);
      G.out = [...G.want].map(([id, spec]) => `${JSON.stringify({ t: "open", id, ...spec })}\n`);
      for (const [id, spec] of G.want) G.want.set(id, once(spec));
      G.placed.clear();
      G.sock = sock;
      syncAll();
      changed();
      cx.spawn(async () => {
        while (G.sock === sock) {
          if (!G.out.length) await new Promise(r => { G.wake = r; });
          G.wake = null;
          const all = G.out.splice(0).join("");
          if (all) await sock.write(all);
        }
      });
      let have = [];
      while (alive()) {
        const b = await sock.read(65536);
        if (!b) break;
        for (let from = 0; ;) {
          const at = b.indexOf(10, from);
          have.push(...b.subarray(from, at < 0 ? b.length : at));
          if (at < 0) break;
          const text = Buffer.from(have).toString("utf8");
          have = []; from = at + 1;
          let m = null;
          try { m = JSON.parse(text); } catch { /* half a line after a restart */ }
          if (m && G.sock === sock) hear(m);
        }
      }
    } catch (e) {
      for (const id of G.want.keys()) G.problem.set(id, `도우미 프로그램을 켜지 못했습니다 (${e?.message ?? e})`);
    }
    if (G.sock === sock) { G.sock = null; G.wake?.(); }
    try { sock?.close(); } catch { /* already gone */ }
    changed();
    if (alive()) await cx.sleep(1500);
  }
}

const same = (a, b) => Math.abs(a.x - b.x) < 0.3 && Math.abs(a.y - b.y) < 0.3 && Math.abs(a.width - b.width) < 0.3 && Math.abs(a.height - b.height) < 0.3;

// The part of a card the helper draws over. It always holds a still of the last
// picture, which shows while the card moves, or something opens above it.
export class Area {
  constructor(id, above = () => 0) { this.id = id; this.above = above; this.seen = null; G.areas.set(id, this); }

  // The card closed or moved elsewhere. In the second case its new copy has taken over.
  close() { if (G.areas.get(this.id) !== this) return; G.areas.delete(this.id); this.put(null); }

  // Where the layout says it is, window px. The first mouse move tells it exactly.
  guess(view = window.viewport_size()) {
    const z = D.zoom(), top = this.above() * z;
    if (S.windows.has(this.id)) {
      const r = D.windowRect(this.id, view);
      return { x: r.x + 1, y: r.y + 1 + 30 * z + top, width: r.w - 2 - 6 * z, height: r.h - 2 - 39 * z - top };
    }
    const b = measure(D.tree(), { x: 0, y: 0, w: view.width, h: view.height }, z).get(`${nodeId(this.id)}-body`);
    return b ? { x: b.x, y: b.y + top, width: b.w, height: b.h - top } : null;
  }

  sync() {
    if (G.areas.get(this.id) !== this || !G.want.has(this.id)) return;
    const w = win(), v = window.viewport_size(), g = this.guess(v);
    if (!g || w?.visible === false || G.problem.has(this.id) || G.over.size || S.drag || G.moving === this.id || !D.isOpen(this.id)) return this.put(null);
    // What the mouse told is exact, but only as long as nothing has moved since.
    const r = this.seen && same(g, this.seen.guess) ? this.seen.bounds : g, round = S.windows.has(this.id) ? 0 : 11 * D.zoom();
    this.put({ r: [r.x, r.y, r.width, r.height], v: [v.width, v.height], c: [round, round], h: D.windowsAbove(this.id, v).map(o => [o.x, o.y, o.w, o.h]), full: w?.fullscreen !== false });
  }

  put(place) {
    if (!G.sock || !G.want.has(this.id)) return;
    const next = JSON.stringify(place), last = G.placed.get(this.id);
    if (next === last || (!place && last === undefined)) return;
    G.placed.set(this.id, next);
    say(place ? { t: "place", id: this.id, ...place } : { t: "hide", id: this.id });
  }

  moved(e, down = e.pressed_button === "left") {
    const g = e.bounds && this.guess();
    if (g) {
      if (down && this.seen && !same(e.bounds, this.seen.bounds)) G.moving = this.id;
      this.seen = { bounds: e.bounds, guess: g };
    }
    if (!down && G.moving === this.id) G.moving = null;
    this.sync();
  }

  render(empty) {
    const still = G.problem.has(this.id) ? null : G.still.get(this.id);
    return div().id(`glass-${this.id}`).relative().flex_1().w_full().min_h(0).overflow_hidden()
      .on_size_change(() => this.sync()).on_window_mouse_move(e => this.moved(e)).on_window_mouse_up("left", e => this.moved(e, false))
      .child(still ? image(still).absolute().inset_0().size_full() : empty);
  }
}
