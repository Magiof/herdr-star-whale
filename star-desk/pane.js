// The header of a terminal in a tab. Drag it: onto the outer part of another
// terminal it goes beside that one, at the window's edge it docks, anywhere else
// it comes out as a window. The small grip in the middle is Herdr's own (it also swaps).
import { div, image, svg } from "gpui-kit";
import { h_flex } from "gpui-base";
import { home, panes, props, run, theme } from "herdr";
import * as D from "./state.js";
import { startDrag } from "./drag.js";

const { S } = D;

const tidyFolder = cwd => { const h = home(); return !cwd ? "" : cwd === h ? "~" : cwd.startsWith(`${h}/`) ? `~${cwd.slice(h.length)}` : cwd; };

// Text that reads on a color the program itself picked.
function inkOn(background, base) {
  const rgb = [1, 3, 5].map(i => parseInt(background.slice(i, i + 2), 16));
  const light = (rgb[0] * 299 + rgb[1] * 587 + rgb[2] * 114) / 1000 > 140;
  const mix = w => `#${rgb.map(c => Math.round(c + ((light ? 0 : 255) - c) * w).toString(16).padStart(2, "0")).join("")}`;
  return { ...base, foreground: mix(0.92), muted: mix(0.7), dim: mix(0.55), hover: mix(0.14), accent: mix(0.92) };
}

export default class Pane {
  init(p) { this.pane = p.pane; this.terminal = p.terminal; this.hover = false; this.press = null; }
  close() { S.heads.delete(this.pane); }

  moved(e, p) {
    if (e.bounds) S.heads.set(this.pane, e.bounds);
    const press = this.press;
    if (!press) return;
    if (e.pressed_button !== "left") { this.press = null; return; }
    if (Math.max(Math.abs(e.position.x - press.at.x), Math.abs(e.position.y - press.at.y)) < 7) return;
    this.press = null;
    if (!this.terminal || p.zoomed || D.tabPanes().length < 2) return;
    const kept = D.store()[`t-${this.terminal}`] ?? {}, [w, h] = D.card(`t-${this.terminal}`).size;
    startDrag({ mode: "ghost", card: `t-${this.terminal}`, pane: this.pane, terminal: this.terminal, name: this.name(p), grab: press.grab, at: press.at, w: kept.w > 1 ? kept.w : w, h: kept.h > 1 ? kept.h : h });
  }

  name(p) {
    const title = p.title && p.title !== p.terminal && !/^t\d+$/.test(p.title) ? p.title : null;
    return p.name || ((p.program?.agent || p.program?.shell) && p.program.name) || title || p.program?.name || "터미널";
  }

  render() {
    const all = panes(), p = all.find(x => x.pane === this.pane);
    if (!p) return div();
    const base = theme(), painted = p.program_background, t = painted ? inkOn(painted, base) : base;
    const many = all.filter(o => o.tab === p.tab).length > 1, st = p.status;
    const button = (id, icon, tip, act) => div().id(`${id}-${this.pane}`).p(3).rounded(4).flex_none().text_color(t.dim).cursor_pointer().hover(s => s.bg(t.hover).text_color(t.foreground)).tooltip(tip).accessibility_label(tip)
      .on_mouse_down("left", (_e, cx) => cx.stop_propagation()).on_click((_e, cx) => { cx.stop_propagation(); act(); }).child(svg(icon).size(14));
    const pic = p.program?.icon;
    return h_flex().id(`pane-head-${this.pane}`).size_full().px(14).gap(8).items_center().text_size(12.5)
      .when(!painted, el => el.bg(t.background)).when(many && !p.zoomed && Boolean(this.terminal), el => el.cursor_grab())
      .on_hover((h, cx) => { this.hover = h; cx.notify(); })
      .on_click(() => run("pane.focus", { pane: this.pane }))
      .on_mouse_down("left", e => { this.press = e.click_count === 2 ? null : { at: e.position, grab: e.local_position ?? { x: 20, y: 10 } }; if (e.click_count === 2 && many) run("pane.zoom", { pane: this.pane }); })
      .on_window_mouse_move(e => this.moved(e, p))
      .on_window_mouse_up("left", () => { this.press = null; })
      .when(Boolean(pic), el => el.child(div().flex_none().opacity(p.focused || painted ? 1 : 0.6).child(p.program.tint ? svg(pic).size(14).text_color(p.focused ? t.foreground : t.dim) : image(pic).w(14).h(14))))
      .child(div().flex_none().truncate().max_w(260).font_medium().text_color(p.focused ? t.foreground : t.muted).child(this.name(p)))
      .when(Boolean(p.zoomed), el => el.child(h_flex().id(`zoomed-${this.pane}`).flex_none().h(20).px(7).gap(5).items_center().rounded(6).bg(`${t.accent}24`).text_size(11).font_medium().text_color(t.accent).cursor_pointer()
        .on_mouse_down("left", (_e, cx) => cx.stop_propagation()).on_click((_e, cx) => { cx.stop_propagation(); run("pane.zoom", { pane: this.pane }); }).child(svg("mods/pane/unzoom.svg").size(12)).child("크게 보는 중")))
      .child(div().flex_1().min_w(0).truncate().text_color(t.dim).child(p.branch ? `${tidyFolder(p.cwd)} · ${p.branch}` : tidyFolder(p.cwd)))
      .when(st === "working", el => el.child(svg("mods/workspace-chrome/spinner.svg").size(12).flex_none().text_color(t.working).spin(900)))
      .when(st === "blocked", el => el.child(div().flex_none().px(6).h(18).flex().items_center().rounded(5).bg(`${base.blocked}26`).text_size(10.5).font_semibold().text_color(painted ? t.foreground : t.blocked).child("답 기다림")))
      .when(st === "done", el => el.child(div().size(7).flex_none().rounded(4).bg(base.done)))
      .when(this.hover, el => el
        .when(many && Boolean(this.terminal), el => el.child(button("ph-f", "mods/star-desk/icons/float.svg", "창으로 떼어내기", () => D.popOut(this.terminal))))
        .child(button("ph-r", "mods/pane/split-right.svg", "오른쪽에 새 터미널", () => run("pane.split", { direction: "right", pane: this.pane })))
        .child(button("ph-d", "mods/pane/split-down.svg", "아래에 새 터미널", () => run("pane.split", { direction: "down", pane: this.pane })))
        .when(many, el => el.child(button("ph-z", `mods/pane/${p.zoomed ? "unzoom" : "zoom"}.svg`, p.zoomed ? "모두 보기" : "이것만 크게", () => run("pane.zoom", { pane: this.pane }))))
        .child(button("ph-x", "mods/pane/close.svg", "터미널 닫기", () => run("pane.close", { pane: this.pane }))));
  }
}
