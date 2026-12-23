// Right-click on a title bar: the same moves, by name.
import { div } from "gpui-kit";
import { v_flex } from "gpui-base";
import { closeOverlay, props, theme } from "herdr";
import * as D from "./state.js";

const PLACES = [["왼쪽에 붙이기", "left"], ["오른쪽에 붙이기", "right"], ["위에 붙이기", "top"], ["아래에 붙이기", "bottom"]];

export default class Menu {
  init(p) { this.card = p.card; }

  render() {
    const t = theme(), card = this.card, back = D.terminalOf(card);
    const item = (label, act, on = false) => div().id(`star-menu-${label}`).h(30).px(10).flex().items_center().rounded(6).text_color(on ? t.accent : t.foreground).cursor_pointer().hover(s => s.bg(t.hover))
      .on_click(() => { closeOverlay(props().overlay); act(); }).child(label);
    const side = D.dockOf(D.tree(), card);
    // Terminals of the shown tab this one can go under or beside.
    const near = back ? D.tabPanes().filter(p => p.terminal !== back) : [];
    const label = p => { const n = p.name || ((p.program?.agent || p.program?.shell) && p.program.name) || p.title || p.program?.name || "터미널"; return n.length > 14 ? `${n.slice(0, 13)}…` : n; };
    const beside = (p, edge) => D.backToTab(back, { target: p.pane, edge });
    return v_flex().w_full().p(5).text_size(12.8)
      .children(PLACES.map(([label, s]) => item(label, () => D.dockCard(card, s), D.isDocked(card) && side === s)))
      .when(near.length > 0, el => el.child(div().h(1).mx(6).my(4).bg(t.border))
        .children(near.flatMap((p, i) => [["아래로", "bottom"], ["오른쪽으로", "right"]].map(([to, edge]) => item(`${near.some((o, j) => j !== i && label(o) === label(p)) ? `${i + 1}. ` : ""}${label(p)} ${to}`, () => beside(p, edge))))))
      .child(div().h(1).mx(6).my(4).bg(t.border))
      .when(!D.isFloating(card), el => el.child(item("띄우기", () => D.floatCard(card))))
      .child(back ? item("탭으로 돌려놓기", () => D.backToTab(back)) : item("닫기", () => D.shut(card)));
  }
}
