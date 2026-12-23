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
    return v_flex().w_full().p(5).text_size(12.8)
      .children(PLACES.map(([label, s]) => item(label, () => D.dockCard(card, s), D.isDocked(card) && side === s)))
      .child(div().h(1).mx(6).my(4).bg(t.border))
      .when(!D.isFloating(card), el => el.child(item("띄우기", () => D.floatCard(card))))
      .child(back ? item("탭으로 돌려놓기", () => D.backToTab(back)) : item("닫기", () => D.shut(card)));
  }
}
