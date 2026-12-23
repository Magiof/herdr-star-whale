// While something is dragged: where it would land, and a ghost of it. Drawn over
// the whole window, it also takes the release and does the move.
import { div, svg } from "gpui-kit";
import { h_flex } from "gpui-base";
import { closeOverlay, openOverlay, props, theme } from "herdr";
import * as D from "./state.js";
import { measure, zoneAt } from "./tree.js";

const { S } = D;

// drag: { mode: "ghost" | "hint" | "size", card, pane?, terminal?, grab: {x, y}, at: {x, y}, w, h, box?, side? }
//   ghost  a docked card or a terminal of the tab: the ghost follows the pointer
//   hint   a floating window, which Herdr itself moves: only show where it would dock
//   size   a floating window's edge: the outline follows the pointer
export function startDrag(drag) {
  if (S.drag) return;
  S.drag = drag;
  openOverlay({ mod: "star-desk", props: { role: "drag" }, kind: "window", frame: "none", at: { x: 0, y: 0 }, width: 1, height: 1 });
}

// The panes of the shown tab. Each header knows its own box; a pane reaches down
// to the next header below it, or to the end of the terminals' area.
function paneRects(rects) {
  const area = rects.get("main");
  if (!area) return [];
  const panes = D.tabPanes();
  if (panes.some(p => p.zoomed)) return [];
  const heads = panes.map(p => ({ id: p.pane, ...S.heads.get(p.pane) })).filter(h => h.width > 0);
  return heads.map(h => {
    const below = heads.filter(o => o.y > h.y + 1 && o.x < h.x + h.width - 1 && o.x + o.width > h.x + 1).map(o => o.y);
    return { id: h.id, x: h.x, y: h.y, w: h.width, h: Math.min(...below, area.y + area.h) - h.y };
  });
}

export default class Drag {
  init(_p, cx) {
    this.d = S.drag;
    this.at = this.d?.at;
    this.zone = { kind: "float" };
    if (this.d && this.d.mode !== "hint") { this.keys = cx.focus_handle(); this.keys.focus(); }
  }

  close() { if (S.drag === this.d) S.drag = null; }

  end() {
    this.done = true;
    if (S.drag === this.d) S.drag = null;
    closeOverlay(props().overlay);
  }

  track(e) {
    this.at = e.position;
    this.box = e.bounds ?? this.box;
    const d = this.d;
    if (!this.box || d.mode === "size") return;
    const root = D.tree(), z = D.zoom();
    const rects = measure(root, { x: 0, y: 0, w: this.box.width, h: this.box.height }, z);
    this.zone = zoneAt(root, rects, this.at, { zoom: z, self: d.pane ?? d.card, panes: D.terminalOf(d.card) ? paneRects(rects) : [] });
  }

  // The outline of a window being resized, window px.
  sized() {
    const { box, side } = this.d, z = D.zoom();
    const w = side === "bottom" ? box.w : Math.max(280 * z, this.at.x - box.x);
    const h = side === "right" ? box.h : Math.max(160 * z, this.at.y - box.y);
    return { x: box.x, y: box.y, w, h };
  }

  ghost() {
    const { grab, w, h } = this.d, z = D.zoom();
    // Over a place to dock it shrinks to a label, so that place can be seen.
    const small = Boolean(this.zone.rect), width = small ? Math.min(w, 200) : w;
    const gx = Math.min(grab.x, (width - 24) * z);
    return { x: this.at.x - gx, y: Math.max(0, this.at.y - grab.y), w: width * z, h: (small ? 30 : h) * z };
  }

  drop(e, cx) {
    if (this.done || !this.d) return;
    if (e.position) this.track(e);
    const d = this.d, zone = this.zone, z = D.zoom();
    this.end();
    if (d.mode === "size") {
      const r = this.sized();
      return D.openWindow(d.card, S.windows.get(d.card)?.content, { x: r.x, y: r.y, w: r.w / z, h: r.h / z });
    }
    if (zone.kind === "beside") return D.backToTab(D.terminalOf(d.card), { target: zone.pane, edge: zone.edge });
    if (zone.kind === "dock") return d.terminal ? D.dockTerminal(d.terminal, zone.side, zone.at) : D.dockCard(d.card, zone.side, zone.at);
    if (d.mode === "hint") return;
    const g = this.ghost(), box = { x: g.x, y: g.y, w: d.w, h: d.h };
    if (!d.terminal) return D.floatCard(d.card, box);
    // A nudge of a header isn't a wish to take the terminal out.
    if (Math.hypot(this.at.x - d.at.x, this.at.y - d.at.y) > 48 * z) D.popOut(d.terminal, box);
  }

  render() {
    const d = this.d, t = theme(), z = D.zoom();
    const root = div().id("star-drag").relative().size_full();
    if (!d) return root;
    const place = (el, r) => el.absolute().left(r.x / z).top(r.y / z).w(r.w / z).h(r.h / z);
    root.on_window_mouse_move((e, cx) => {
      if (this.done) return;
      if (e.pressed_button !== "left") return this.drop(e, cx);
      this.track(e);
      cx.notify();
    }).on_window_mouse_up("left", (e, cx) => this.drop(e, cx));
    if (d.mode !== "hint") {
      root.track_focus(this.keys).on_key_down((e, cx) => { if (e.key === "escape") { cx.stop_propagation(); this.end(); } });
      if (d.mode === "ghost") root.cursor_grabbing();
      else if (d.side === "right") root.cursor_ew_resize(); else if (d.side === "bottom") root.cursor_ns_resize(); else root.cursor_nwse_resize();
    }
    if (d.mode === "size" && this.at) return root.child(place(div(), this.sized()).rounded(8).border(2).border_color(t.accent).bg(`${t.accent}14`));
    if (this.zone.rect) root.child(place(div(), this.zone.rect).rounded(11).border(2).border_color(t.accent).bg(`${t.accent}2e`));
    if (d.mode === "ghost" && this.at && this.box) {
      const g = this.ghost(), c = D.card(d.card), docking = Boolean(this.zone.rect);
      root.child(place(div(), g).rounded(8).border(1).border_color(t.accent).bg(`${t.popover}${docking ? "e6" : "b8"}`).overflow_hidden()
        .child(h_flex().h(30).px(10).gap(7).items_center().text_size(12).text_color(t.foreground)
          .child(svg(c.icon).size(14).flex_none().text_color(t.accent)).child(div().truncate().child(d.name ?? c.name))));
    }
    return root;
  }
}
