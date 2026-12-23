// A card's title bar. Press and move it: a docked card lifts out as a ghost, a
// floating window is moved by Herdr itself while we show where it would dock.
import { div, svg, image } from "gpui-kit";
import { h_flex } from "gpui-base";
import { agents, openOverlay, props, terminals, theme } from "herdr";
import * as D from "./state.js";
import { startDrag } from "./drag.js";
import { follow } from "./glass.js";

const { S } = D;

export default class Title {
  init(p, cx) { this.card = p.card; this.hover = false; this.press = null; this.window(); if (D.CARDS[p.card] && p.card !== "whale") follow(this, cx); }

  // Our entry in the list of floating windows (made again after a reload).
  window() {
    const id = props()?.overlay;
    if (!id) return null;
    const w = S.windows.get(this.card);
    if (w && w.id !== id) return null;
    if (w) return w;
    const { x, y, w: width, h, content } = D.store()[this.card] ?? {};
    const made = { id, x, y, w: width, h, content };
    S.windows.set(this.card, made);
    return made;
  }

  close() {
    this.gone = true;
    const id = props()?.overlay;
    if (id && S.windows.get(this.card)?.id === id) S.windows.delete(this.card);
  }

  label() {
    const address = D.terminalOf(this.card);
    if (!address) return { name: this.card === "files" && D.showsChanges() ? "바뀐 내용" : D.titles.get(this.card) ?? D.card(this.card).name, pic: null };
    const k = terminals().find(t => t.address === address), program = k?.program;
    const title = (k?.title ?? "").trim();
    return {
      name: k?.name || ((program?.agent || program?.shell) && program.name) || (title && title !== address ? title : null) || program?.name || "터미널",
      pic: program, status: agents().find(a => a.address === address)?.status ?? null,
    };
  }

  down(e) {
    if (e.click_count === 2) { this.press = null; return D.toggleBig(this.card); }
    const w = this.window(), b = e.bounds;
    this.press = { at: e.position, grab: e.local_position ?? { x: 20, y: 10 }, x: b ? b.x - 1 : w?.x, y: b ? b.y - 1 : w?.y };
  }

  moved(e) {
    const w = this.window();
    if (w && e.bounds) {
      w.x = e.bounds.x - 1; w.y = e.bounds.y - 1;
      if (this.dropped && e.pressed_button !== "left") { this.dropped = false; D.remember(this.card, { x: w.x, y: w.y }); }
    }
    const p = this.press;
    if (!p) return;
    if (e.pressed_button !== "left") return this.up(e);
    if (p.moving || Math.max(Math.abs(e.position.x - p.at.x), Math.abs(e.position.y - p.at.y)) < 5) return;
    p.moving = true;
    const kept = D.store()[this.card] ?? {}, [dw, dh] = D.card(this.card).size;
    startDrag({ mode: w ? "hint" : "ghost", card: this.card, name: this.label().name, grab: p.grab, at: p.at,
      w: kept.w > 1 ? kept.w : dw, h: kept.h > 1 ? kept.h : dh });
    if (!w) this.press = null;
  }

  up(e) {
    const p = this.press, w = this.window();
    this.press = null;
    if (!p?.moving || !w) return;
    w.x = p.x + e.position.x - p.at.x;
    w.y = p.y + e.position.y - p.at.y;
    this.dropped = true;
    D.remember(this.card, { x: w.x, y: w.y });
  }

  render(cx) {
    const t = theme(), floating = Boolean(props()?.overlay), night = this.card === "whale";
    const { name, pic, status } = this.label();
    const ink = night ? "#c9cdf6" : t.foreground, dim = night ? "#7f86c4" : t.dim;
    // Over the night sky the bar keeps quiet until it is wanted.
    const quiet = night && !this.hover;
    const button = (id, icon, tip, act) => div().id(`${this.card}-${id}`).p(4).rounded(5).flex_none().text_color(dim).cursor_pointer()
      .hover(s => s.bg(night ? "#ffffff1c" : t.hover).text_color(ink)).tooltip(tip).accessibility_label(tip)
      .on_mouse_down("left", (_e, cx) => cx.stop_propagation()).on_click((_e, cx) => { cx.stop_propagation(); act(); })
      .child(svg(`mods/star-desk/icons/${icon}.svg`).size(14));
    const back = D.terminalOf(this.card);
    return h_flex().id(`star-title-${this.card}`).relative().size_full().pl(12).pr(6).gap(7).items_center().text_size(12.5).cursor_grab()
      .bg(night ? D.NIGHT : floating ? t.surface : t.background)
      .on_hover((h, cx) => { this.hover = h; cx.notify(); })
      .on_mouse_down("left", e => this.down(e))
      .on_mouse_down("right", (_e, cx) => { cx.stop_propagation(); openOverlay({ mod: "star-desk", kind: "popup", width: 230, props: { role: "menu", card: this.card } }); })
      .on_window_mouse_move(e => this.moved(e))
      .on_window_mouse_up("left", e => this.up(e))
      .child(div().flex_none().opacity(quiet ? 0.35 : 1).child(pic?.icon && !pic.tint ? image(pic.icon).size(14) : svg(pic?.icon ?? D.card(this.card).icon).size(14).text_color(floating ? t.accent : dim)))
      .child(div().min_w(0).truncate().font_medium().text_color(ink).opacity(quiet ? 0.35 : 1).child(name))
      .when(status === "working", el => el.child(svg("mods/workspace-chrome/spinner.svg").size(12).flex_none().text_color(t.working).spin(900)))
      .when(status === "blocked" || status === "done", el => el.child(div().size(7).flex_none().rounded(4).bg(t[status])))
      .child(div().flex_1())
      .children((D.extras.get(this.card) ?? []).map(x => button(x.id, x.icon, x.tip, x.act)))
      .when(!quiet, el => el
        .child(button("float", floating ? "dock" : "float", floating ? "붙이기" : "띄우기", () => D.toggleFloat(this.card)))
        .child(back ? button("tab", "terminal", "탭으로 돌려놓기", () => D.backToTab(back)) : button("close", "close", "닫기", () => D.shut(this.card))));
  }
}
