// A light folder browser. The helper lists a folder in one go, only the rows on screen
// are drawn, and only those get small pictures. It follows the folder of the terminal
// in use until you walk somewhere else.
import { div, image, svg, uniform_list } from "gpui-kit";
import { h_flex, v_flex, Scrollbar } from "gpui-base";
import { exec, focused, home, openOverlay, panes, run, setShared, shared, theme, window as win } from "herdr";
import * as D from "./state.js";
import { changed, HELPER } from "./glass.js";
import { baseOf, folderOf, see, sizeText } from "./view.js";

const { S } = D;
const THUMBS = "star-desk/thumbs", TILE = 104, GAP = 8;
const small = S.thumbs ??= new Map();
const icon = (name, size) => svg(`mods/star-desk/icons/${name}.svg`).size(size).flex_none();
const PLACES = () => [["terminal", "터미널 폴더", null], ["home", "홈", home()], ["desktop", "바탕화면", `${home()}/Desktop`], ["download", "다운로드", `${home()}/Downloads`], ["picture", "그림", `${home()}/Pictures`]];
const pictured = e => e.k === "image" || e.k === "video" && !/\.(m4a|mp3|wav|aac|aiff|flac|caf)$/i.test(e.n);
const iconOf = e => e.d ? "folder" : e.k === "image" ? "picture" : e.k === "video" ? pictured(e) ? "film" : "music" : "file";
const join = (dir, name) => `${dir === "/" ? "" : dir}/${name}`;

function when(seconds) {
  const d = new Date(seconds * 1000), now = new Date(), two = n => String(n).padStart(2, "0");
  if (d.toDateString() === now.toDateString()) return `${two(d.getHours())}:${two(d.getMinutes())}`;
  return d.getFullYear() === now.getFullYear() ? `${d.getMonth() + 1}월 ${d.getDate()}일` : `${d.getFullYear()}. ${d.getMonth() + 1}. ${d.getDate()}.`;
}

export default class Files {
  init(_p, cx) {
    this.dir = null; this.rows = []; this.sig = ""; this.error = null; this.width = 0; this.range = null;
    cx.timer.every(300, cx => this.tick(cx));
    this.tick(cx);
  }
  close() { this.gone = true; }

  kept() { return shared("star.files") ?? {}; }
  keep(patch) { setShared("star.files", { ...this.kept(), ...patch }); }
  terminalFolder() { const f = focused(); return panes().find(p => p.pane === f?.pane)?.cwd ?? f?.cwd ?? home(); }
  where() { return this.kept().at ?? this.terminalFolder(); }
  newest(dir = this.dir) { return this.kept().newest?.[dir] ?? [`${home()}/Downloads`, `${home()}/Desktop`].includes(dir); }
  // Mostly pictures: tiles. The button next to the path decides otherwise.
  tiles() { const own = this.kept().tiles?.[this.dir]; if (own !== undefined) return own; const n = this.rows.filter(e => !e.d); return n.length >= 4 && n.filter(pictured).length > n.length * 0.6; }

  go(path, cx) { this.keep({ at: path }); this.tick(cx); }

  tick(cx) {
    if (this.gone || win()?.visible === false) return;
    const dir = this.where(), now = Date.now();
    if (dir !== this.dir) { this.dir = dir; this.rows = []; this.sig = ""; this.error = null; this.range = null; this.busy = null; this.next = 0; D.titles.set("files", baseOf(dir)); changed(); cx.notify(); }
    if (!this.busy && now >= (this.next ?? 0)) this.read(dir, cx);
    this.pictures(cx);
  }

  read(dir, cx) {
    const mine = this.busy = {};
    cx.spawn(async cx => {
      let r;
      try { r = JSON.parse((await exec(HELPER(), ["ls", dir], { timeout: 15000 })).stdout); } catch { r = { error: "폴더를 읽지 못했습니다" }; }
      if (this.gone || this.busy !== mine) return;
      this.busy = null;
      // A folder is looked at again every few seconds, a very full one less often.
      this.next = Date.now() + (r.entries?.length > 800 ? 20000 : 3500);
      const error = { denied: "이 폴더를 볼 권한이 없습니다. 시스템 설정 > 개인정보 보호 및 보안에서 Herdr를 허용해 주세요", gone: "없는 폴더입니다" }[r.error] ?? r.error ?? null;
      const sig = JSON.stringify([error, r.entries]);
      if (sig === this.sig) return;
      this.sig = sig; this.error = error; this.all = r.entries ?? []; this.more = (r.total ?? 0) - this.all.length;
      this.sort();
      cx.notify();
    });
  }
  sort() {
    const newest = this.newest();
    this.rows = [...(this.all ?? [])].sort((a, b) => Number(b.d) - Number(a.d) || (newest && !a.d ? b.m - a.m : 0) || D.byName(a.n, b.n));
  }

  // Small pictures for the rows on screen, a handful at a time.
  pictures(cx) {
    if (this.making || !this.range) return;
    const dir = this.dir, key = e => `${join(dir, e.n)}|${e.m}`;
    const need = this.rows.slice(this.range[0], this.range[1]).filter(e => !e.d && pictured(e) && !small.has(key(e))).slice(0, 16);
    if (!need.length) return;
    this.making = true;
    cx.spawn(async cx => {
      let made = {};
      try { made = JSON.parse((await exec(HELPER(), ["thumbs", THUMBS, "240", ...need.map(e => join(dir, e.n))], { cwd: D.appFolder(), timeout: 60000 })).stdout); } catch { /* the icon stays */ }
      for (const e of need) small.set(key(e), made[join(dir, e.n)] || "");
      if (small.size > 4000) for (const k of [...small.keys()].slice(0, 1000)) small.delete(k);
      this.making = false;
      if (!this.gone) cx.notify();
    });
  }

  pick(e, cx) {
    const path = join(this.dir, e.n);
    if (e.d) return this.go(path, cx);
    const list = this.rows.filter(o => o.k === "image" || o.k === "video").map(o => join(this.dir, o.n));
    see(path, { list: list.includes(path) ? list : null, keys: true });
  }
  // Rows can't have handlers of their own: the list says which row, the pointer which tile.
  hit(key, at) {
    const row = Number(key);
    if (!this.tiles()) return this.rows[row];
    const n = this.across(), col = Math.floor((at / D.zoom() - 8 + GAP / 2) / (this.tileWidth() + GAP));
    return col >= 0 && col < n ? this.rows[row * n + col] : null;
  }
  across() { return Math.max(2, Math.floor((this.width - 16 + GAP) / (TILE + GAP))); }
  tileWidth() { const n = this.across(); return (this.width - 16 - GAP * (n - 1)) / n; }
  menu(e) { if (e) openOverlay({ mod: "star-desk", kind: "popup", width: 210, props: { role: "filemenu", path: join(this.dir, e.n), folder: e.d } }); }

  row(e, t) {
    const pic = pictured(e) && small.get(`${join(this.dir, e.n)}|${e.m}`);
    return h_flex().h(28).w_full().px(8).child(h_flex().h(26).flex_1().min_w(0).px(8).gap(8).items_center().rounded(7).cursor_pointer().hover(s => s.bg(t.hover))
      .child(pic ? div().size(20).flex_none().rounded(3).overflow_hidden().child(image(`${THUMBS}/${pic}`).size_full()) : div().w(20).flex_none().flex().justify_center().child(icon(iconOf(e), 15).text_color(e.d ? t.accent : t.muted)))
      .child(div().flex_1().min_w(0).truncate().child(e.n))
      .child(div().flex_none().text_size(11).text_color(t.dim).child(e.d ? when(e.m) : `${sizeText(e.s)}  ${when(e.m)}`)));
  }
  tile(e, t, width) {
    const pic = pictured(e) && small.get(`${join(this.dir, e.n)}|${e.m}`);
    return v_flex().w(width).flex_none().gap(4).items_center().cursor_pointer().rounded(8).hover(s => s.bg(t.hover))
      .child(div().relative().w(width).h(TILE - 14).flex_none().p(4).flex().items_center().justify_center().child(pic ? image(`${THUMBS}/${pic}`).size_full() : icon(iconOf(e), 30).text_color(e.d ? t.accent : t.border))
        .when(Boolean(pic) && e.k === "video", el => el.child(div().absolute().right(8).bottom(8).size(20).rounded(10).bg("#000000a0").flex().items_center().justify_center().child(icon("film", 12).text_color("#ffffff")))))
      .child(div().w(width).px(4).truncate().text_center().text_size(11.5).child(e.n));
  }

  render() {
    const t = theme(), kept = this.kept(), tiles = this.tiles(), n = tiles ? this.across() : 1, count = Math.ceil(this.rows.length / n), h = home();
    const button = (id, name, tip, act, on = false) => div().id(`files-${id}`).size(26).flex_none().flex().items_center().justify_center().rounded(6).cursor_pointer().text_color(on ? t.accent : t.muted).hover(s => s.bg(t.hover).text_color(t.foreground))
      .tooltip(tip).accessibility_label(tip).on_mouse_down("left", (_e, cx) => cx.stop_propagation()).on_click((_e, cx) => { act(cx); cx.notify(); }).child(icon(name, 15));
    const dir = this.dir ?? h, shown = dir === h ? "~" : dir.startsWith(`${h}/`) ? `~${dir.slice(h.length)}` : dir;
    const newest = this.newest(), mark = (what, value) => { this.keep({ [what]: { ...kept[what], [dir]: value } }); };
    const width = this.width ? this.tileWidth() : TILE;
    return v_flex().size_full().min_h(0).bg(t.background).text_color(t.foreground).text_size(12.8).on_size_change((size, cx) => { const width = size.width / D.zoom(); if (Math.abs(width - this.width) > 0.5) { this.width = width; cx.notify(); } })
      .child(h_flex().h(34).flex_none().pl(8).pr(8).gap(3).items_center()
        .child(button("up", "up", "위 폴더로", cx => { if (dir !== "/") this.go(folderOf(dir), cx); }))
        .child(div().flex_1().min_w(0).truncate().px(4).text_size(12).text_color(t.muted).child(shown.length > 46 ? `…${shown.slice(-44)}` : shown))
        .child(button("sort", "clock", newest ? "이름순으로" : "최신순으로", () => { mark("newest", !newest); this.sort(); }, newest))
        .child(button("tiles", tiles ? "list" : "grid", tiles ? "목록으로 보기" : "그림으로 보기", () => { this.range = null; mark("tiles", !tiles); })))
      .child(h_flex().flex_none().px(10).pb(6).gap(4).items_center().flex_wrap().border_b(1).border_color(t.border)
        .children(PLACES().map(([name, label, path]) => {
          const on = path === null ? !kept.at : kept.at === path;
          return h_flex().id(`files-to-${name}`).h(24).px(8).gap(5).items_center().rounded(6).text_size(11.8).cursor_pointer().when(on, el => el.bg(t.selected)).text_color(on ? t.foreground : t.muted).hover(s => s.bg(t.hover))
            .on_mouse_down("left", (_e, cx) => cx.stop_propagation()).on_click((_e, cx) => this.go(path, cx)).child(icon(name, 13)).child(label);
        })))
      .child(this.error || !count
        ? div().flex_1().p(16).text_size(12.5).text_color(t.dim).child(this.error ?? (this.sig ? "비어 있는 폴더입니다" : "읽는 중입니다"))
        : div().id("files-area").relative().flex_1().min_h(0).pt(6).on_mouse_down("left", (e, cx) => { cx.stop_propagation(); this.at = e.local_position?.x ?? 0; })
          .child(uniform_list("files-list", count, i => String(i), range => {
            this.range = [range.start * n, range.end * n];
            const out = [];
            for (let i = range.start; i < range.end; i++) out.push(tiles ? h_flex().w_full().h(TILE + 14).pl(8).gap(GAP).children(this.rows.slice(i * n, i * n + n).map(e => this.tile(e, t, width))) : this.row(this.rows[i], t));
            return out;
          }).size_full().on_item_click((key, cx) => { const e = this.hit(key, this.at); if (e) this.pick(e, cx); }).on_item_secondary_click((key, e) => this.menu(this.hit(key, e.local_position?.x ?? 0))))
          .child(Scrollbar.vertical("files-list").absolute().inset_0()))
      .when(this.more > 0, el => el.child(div().flex_none().px(12).py(5).text_size(11).text_color(t.dim).child(`${this.more}개가 더 있습니다`)));
  }
}

// Right-click on a file or folder.
export class FileMenu {
  init(p) { this.path = p.path; this.folder = p.folder; }
  render() {
    const t = theme(), path = this.path;
    const item = (label, act) => div().id(`filemenu-${label}`).h(30).px(10).flex().items_center().rounded(6).cursor_pointer().hover(s => s.bg(t.hover)).on_click((_e, cx) => { D.closeMe(); act(cx); }).child(label);
    return v_flex().w_full().p(5).text_size(12.8).text_color(t.foreground)
      .child(item("기본 앱으로 열기", () => { exec("open", [path]).catch(() => {}); }))
      .child(item("Finder에서 보기", () => { exec("open", ["-R", path]).catch(() => {}); }))
      .when(this.folder, el => el.child(item("여기서 새 터미널", () => run("tab.new", { folder: path }))))
      .child(item("경로 복사", cx => cx.write_to_clipboard(path)));
  }
}
