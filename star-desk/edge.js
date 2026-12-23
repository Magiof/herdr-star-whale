// The right and bottom edges of a floating window. The end of the bottom edge is
// the corner: it resizes both ways.
import { div, svg } from "gpui-kit";
import { h_flex } from "gpui-base";
import { props, theme } from "herdr";
import * as D from "./state.js";
import { startDrag } from "./drag.js";

export default class Edge {
  init(p) { this.card = p.card; this.side = p.side; }

  start(e, side, cx) {
    cx.stop_propagation();
    const w = D.S.windows.get(this.card), b = e.bounds;
    if (!w || !b || !Number.isFinite(w.x)) return;
    // The far edges, from where this strip sits.
    const right = this.side === "right" ? b.x + b.width : this.right ?? b.x + b.width;
    const bottom = this.side === "bottom" ? b.y + b.height : this.bottom ?? b.y + b.height;
    const z = D.zoom();
    const box = { x: w.x, y: w.y, w: this.side === "right" ? right - w.x + 1 : (this.span ?? b).width + 2, h: this.side === "bottom" ? bottom - w.y + 1 : b.y + b.height - w.y + 9 * z + 1 };
    startDrag({ mode: "size", card: this.card, side, box, at: e.position });
  }

  render() {
    const t = theme();
    if (this.side === "right") return div().id(`edge-r-${this.card}`).size_full().bg(t.surface).cursor_ew_resize().hover(s => s.bg(t.accent)).on_mouse_down("left", (e, cx) => this.start(e, "right", cx));
    return h_flex().id(`edge-b-${this.card}`).size_full().bg(t.surface)
      .on_window_mouse_move(e => { this.span = e.bounds; })
      .child(div().id(`edge-bb-${this.card}`).flex_1().h_full().cursor_ns_resize().hover(s => s.bg(t.accent)).on_mouse_down("left", (e, cx) => this.start(e, "bottom", cx)))
      .child(div().id(`edge-bc-${this.card}`).w(22).h_full().flex_none().flex().items_center().justify_center().text_color(t.dim).cursor_nwse_resize().hover(s => s.bg(t.accent).text_color(t.accent_foreground))
        .on_mouse_down("left", (e, cx) => this.start(e, "both", cx)).child(svg("mods/star-desk/icons/corner.svg").size(9)));
  }
}
