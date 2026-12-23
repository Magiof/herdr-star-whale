// Chrome in a card: the address bar is ours, the page below it is Chrome's own picture.
import { div, svg } from "gpui-kit";
import { h_flex, v_flex, Input, InputState } from "gpui-base";
import { openOverlay, theme } from "herdr";
import * as D from "./state.js";
import { Area, follow, G, tell, want } from "./glass.js";

const { S } = D;
const plain = url => url.replace(/^https?:\/\/(www\.)?/, "").replace(/\/$/, "");
const icon = (name, size) => svg(`mods/star-desk/icons/${name}.svg`).size(size);

G.acts.address = id => { if (id === "web") S.askAddress = true; };
G.acts.signing = () => { S.signing = true; };
G.acts.signed = () => { S.signing = false; };

export default class Web {
  init(_p, cx) {
    this.area = new Area("web", () => 38 + (this.tabs().length > 1 ? 30 : 0));
    this.input = InputState.new({ placeholder: "주소를 넣거나 찾을 말을 적어 주세요" });
    this.input.on("focus", (_e, cx) => { this.typing = true; this.input.set_value(G.page.get("web")?.url ?? ""); this.input.set_selected_range({ start: 0, end: this.input.value().length }); cx.notify(); });
    this.input.on("blur", (_e, cx) => { this.typing = false; this.shown = null; this.fill(); cx.notify(); });
    this.input.on("submit", (_e, cx) => { const url = this.input.value().trim(); if (url) { tell("web", "go", { url }); this.input.blur(); } cx.notify(); });
    if (!G.want.has("web")) want("web", { kind: "web" });
    this.fill();
    follow(this, cx);
    cx.timer.every(700, () => this.area.sync());
  }
  close() { this.gone = true; this.area.close(); this.input.release(); }
  woke() {
    if (S.askAddress) { S.askAddress = false; this.input.focus(); }
    this.fill();
    this.area.sync();
  }
  // The address shown while nobody is typing in it.
  fill() {
    const text = plain(G.page.get("web")?.url ?? "");
    if (this.typing || this.shown === text) return;
    this.shown = text;
    this.input.set_value(text);
  }
  tabs() { return G.page.get("web")?.tabs ?? []; }

  render() {
    const t = theme(), p = G.page.get("web") ?? {}, tabs = this.tabs(), problem = G.problem.get("web");
    const button = (id, name, label, act, on = true) => div().id(`web-${id}`).size(26).flex_none().flex().items_center().justify_center().rounded(6).text_color(on ? t.muted : t.border).accessibility_label(label)
      .when(on, el => el.cursor_pointer().hover(s => s.bg(t.hover).text_color(t.foreground)).on_click(() => act()))
      .on_mouse_down("left", (_e, cx) => cx.stop_propagation()).child(icon(name, 15));
    return v_flex().size_full().min_h(0).bg(t.background).text_color(t.foreground)
      .child(h_flex().h(38).flex_none().px(8).gap(3).items_center().border_b(1).border_color(t.border)
        .child(button("back", "back", "뒤로", () => tell("web", "back"), Boolean(p.back)))
        .child(button("forward", "forward", "앞으로", () => tell("web", "forward"), Boolean(p.forward)))
        .child(button("reload", p.loading ? "close" : "reload", p.loading ? "멈추기" : "새로고침", () => tell("web", p.loading ? "stop" : "reload")))
        .child(div().id("web-address").flex_1().min_w(0).h(26).mx(4).px(10).flex().items_center().rounded(8).border(1).border_color(this.typing ? t.accent : t.border).bg(t.surface).cursor_text()
          .on_mouse_down("left", (_e, cx) => cx.stop_propagation()).on_click(() => { if (!this.typing) this.input.focus(); })
          .child(Input.new(this.input).flex_1().h_full().text_size(12.5).text_color(this.typing ? t.foreground : t.muted)))
        .child(button("new", "plus", "새 탭", () => tell("web", "new")))
        .child(button("more", "more", "더 보기", () => openOverlay({ mod: "star-desk", kind: "popup", width: 240, props: { role: "webmenu" } }))))
      .when(tabs.length > 1, el => el.child(h_flex().h(30).flex_none().px(8).gap(4).items_center().border_b(1).border_color(t.border).overflow_hidden()
        .children(tabs.map((tab, i) => h_flex().id(`web-tab-${tab.id}`).h(22).min_w(0).max_w(190).flex_1().pl(9).pr(4).gap(4).items_center().rounded(6).text_size(11.8).cursor_pointer()
          .when(i === p.at, el => el.bg(t.selected)).text_color(i === p.at ? t.foreground : t.muted).hover(s => s.bg(t.hover))
          .on_mouse_down("left", (_e, cx) => cx.stop_propagation()).on_click(() => tell("web", "tab", { tab: tab.id }))
          .child(div().flex_1().min_w(0).truncate().child(tab.title || "새 탭"))
          .child(div().id(`web-tab-x-${tab.id}`).p(2).rounded(4).flex_none().hover(s => s.bg(t.border)).on_click((_e, cx) => { cx.stop_propagation(); tell("web", "drop", { tab: tab.id }); }).child(icon("close", 10)))))))
      .child(this.area.render(v_flex().size_full().items_center().justify_center().gap(10).text_size(12.5).text_color(t.dim)
        .child(icon("globe", 26).text_color(t.border))
        .child(problem ?? (S.signing ? "보통 Chrome 창에서 로그인해 주세요. 그 창을 닫으면 여기로 돌아옵니다" : "Chrome을 켜는 중입니다"))));
  }
}

export class WebMenu {
  init(_p, cx) { follow(this, cx); }
  close() { this.gone = true; }
  render() {
    const t = theme(), zoom = Math.round((G.page.get("web")?.zoom ?? 1) * 100);
    const item = (label, act) => div().id(`webmenu-${label}`).h(30).px(10).flex().items_center().rounded(6).cursor_pointer().hover(s => s.bg(t.hover)).on_click(() => { D.closeMe(); act(); }).child(label);
    const step = (label, by) => div().id(`webmenu-zoom-${label}`).w(26).h(22).flex().items_center().justify_center().rounded(5).cursor_pointer().hover(s => s.bg(t.hover)).on_click(() => tell("web", "zoom", { by })).child(label);
    return v_flex().w_full().p(5).text_size(12.8).text_color(t.foreground)
      .child(h_flex().h(30).px(10).items_center().child(div().flex_1().child("글자 크기")).child(step("−", -0.1)).child(div().w(44).text_center().text_color(t.muted).child(`${zoom}%`)).child(step("+", 0.1)))
      .child(div().h(1).mx(6).my(4).bg(t.border))
      .child(item("평소 쓰는 브라우저에서 열기", () => tell("web", "outside")))
      .child(item("보통 창으로 열어 로그인하기", () => tell("web", "signin")));
  }
}
