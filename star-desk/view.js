// The viewer: pictures, videos, sound and plain text, one at a time, with the
// neighbours of the same folder a key away. Pictures come in from the helper no
// larger than a screen needs; videos play on the helper's own window.
import { div, image, svg } from "gpui-kit";
import { h_flex, v_flex, Editor, EditorState } from "gpui-base";
import { exec, readTextFile, setShared, settings, shared, theme } from "herdr";
import * as D from "./state.js";
import { Area, changed, drop, follow, G, HELPER, openLink, want } from "./glass.js";

const { S } = D;
const V = S.view ??= { path: null, list: [], keys: false };
const PHOTOS = "star-desk/photos";
export const baseOf = path => path.split("/").pop() || "/", folderOf = path => path.slice(0, path.lastIndexOf("/")) || "/";
const extOf = path => /\.([^./]+)$/.exec(path)?.[1].toLowerCase() ?? "";
const KINDS = {
  image: "jpg jpeg png gif heic heif webp avif tif tiff bmp svg ico icns jp2 dng cr2 cr3 nef arw raf psd",
  video: "mp4 mov m4v m4a mp3 wav aac aiff flac caf", page: "webm ogv ogg pdf html htm",
};
const KIND = new Map(Object.entries(KINDS).flatMap(([kind, all]) => all.split(" ").map(ext => [ext, kind])));
export const kindOf = path => KIND.get(extOf(path)) ?? "";
export const sizeText = n => n >= 1 << 30 ? `${(n / (1 << 30)).toFixed(1)}GB` : n >= 1 << 20 ? `${(n / (1 << 20)).toFixed(1)}MB` : n >= 1024 ? `${Math.round(n / 1024)}KB` : `${n}B`;
const LANG = { ts: "js", tsx: "js", mts: "js", cts: "js", jsx: "js", mjs: "js", cjs: "js", toml: "yaml", yml: "yaml", jsonc: "json", svelte: "html", vue: "html" };

// Opens a file in the viewer. `list`: the neighbours in the order they are shown.
export function see(path, { list = null, keys = false } = {}) {
  if (kindOf(path) === "page") return openLink(`file://${path.split("/").map(encodeURIComponent).join("/")}`);
  V.path = path;
  V.keys = keys;
  if (list) V.list = list; else if (!V.list.includes(path)) V.list = [];
  setShared("star.view", { path });
  if (D.isOpen("view")) D.bring("view"); else D.open("view");
  changed();
}

export default class Viewer {
  init(_p, cx) {
    this.area = new Area("view", () => 38);
    this.keys = cx.focus_handle();
    V.path ??= shared("star.view")?.path ?? null;
    follow(this, cx);
    cx.timer.every(700, () => { if (this.kind === "video") this.area.sync(); });
    this.load(cx);
  }
  close() { this.gone = true; this.area.close(); this.code?.release(); this.keys.release?.(); }
  woke(cx) { if (V.path !== this.path) this.load(cx); this.area.sync(); }

  load(cx) {
    const path = this.path = V.path, kind = this.kind = path ? kindOf(path) : "";
    this.code?.release();
    Object.assign(this, { code: null, pic: null, problem: null, big: null });
    D.titles.set("view", path ? baseOf(path) : D.card("view").name);
    if (V.keys) this.keys.focus();
    G.still.delete("view");
    if (kind === "video") want("view", { kind: "video", path }); else if (G.want.has("view")) drop("view");
    if (path) D.titles.set("view", baseOf(path));
    if (!path) return;
    const still = () => !this.gone && this.path === path;
    cx.spawn(async cx => {
      if (!V.list.includes(path)) await this.neighbours(path);
      if (still()) cx.notify();
    });
    if (kind === "video") return;
    cx.spawn(async cx => {
      try {
        if (kind === "image") {
          const r = JSON.parse((await exec(HELPER(), ["photo", PHOTOS, "2600", path], { cwd: D.appFolder(), timeout: 60000 })).stdout);
          if (!still()) return;
          if (r.error) this.problem = r.error; else this.pic = { ...r, file: `${PHOTOS}/${r.file}` };
        } else {
          const text = await readTextFile(path);
          if (!still()) return;
          if (text === null) this.problem = "파일이 없습니다. 옮겨졌거나 지워진 것 같습니다";
          else if (text.includes("\0")) this.problem = "";
          else this.code = EditorState.new({ language: LANG[extOf(path)] ?? extOf(path) ?? "txt", readonly: true, value: text.length > 400000 ? `${text.slice(0, 400000)}\n…` : text, syntax: this.colors() });
        }
      } catch { if (still()) this.problem = kind === "image" ? "그림을 열 수 없습니다" : ""; }
      if (still()) cx.notify();
    });
  }
  colors() { const t = theme(); return { keyword: t.ansi5, string: t.ansi2, comment: t.dim, function: t.ansi4, type: t.ansi3, number: t.ansi1, constant: t.ansi6 }; }

  async neighbours(path) {
    try {
      const r = JSON.parse((await exec(HELPER(), ["ls", folderOf(path)], { timeout: 10000 })).stdout), dir = folderOf(path);
      if (V.path === path) V.list = (r.entries ?? []).filter(e => e.k === "image" || e.k === "video").map(e => `${dir === "/" ? "" : dir}/${e.n}`).sort(D.byName);
    } catch { /* one picture on its own is fine too */ }
  }
  step(by) {
    const at = V.list.indexOf(this.path), next = at < 0 ? null : V.list[at + by];
    if (next) see(next, { list: V.list, keys: V.keys });
  }

  // ---- looking closer. `big` is the picture's box, in units of the card; null fits it in.
  fit() {
    const { w, h } = this.pic, b = this.box, z = D.zoom();
    if (!(w > 0 && h > 0) || !b) return null;
    const k = Math.min(b.width / w, b.height / h, 1 / z);
    return { x: (b.width - w * k) / 2, y: (b.height - h * k) / 2, w: w * k, h: h * k };
  }
  scale(by, at, cx) {
    const fit = this.fit(), b = this.big ?? fit;
    if (!fit) return;
    const w = Math.max(fit.w, Math.min(b.w * by, this.pic.w * 4 / D.zoom())), k = w / b.w;
    this.big = w <= fit.w * 1.001 ? null : { x: at.x - (at.x - b.x) * k, y: at.y - (at.y - b.y) * k, w, h: b.h * k };
    this.hold();
    cx.notify();
  }
  // A picture never leaves the card by its own edge.
  hold() {
    const b = this.big, o = this.box;
    if (!b || !o) return;
    b.x = b.w <= o.width ? (o.width - b.w) / 2 : Math.min(0, Math.max(o.width - b.w, b.x));
    b.y = b.h <= o.height ? (o.height - b.h) / 2 : Math.min(0, Math.max(o.height - b.h, b.y));
  }
  pan(dx, dy, cx) { if (!this.big) return; this.big.x += dx; this.big.y += dy; this.hold(); cx.notify(); }
  spot(e) { const z = D.zoom(), p = e.local_position ?? { x: (this.box?.width ?? 0) * z / 2, y: (this.box?.height ?? 0) * z / 2 }; return { x: p.x / z, y: p.y / z }; }
  key(e, cx) {
    const act = { left: () => this.step(-1), right: () => this.step(1), space: () => this.step(1), f: () => D.toggleBig("view"), escape: () => S.windows.get("view")?.before ? D.toggleBig("view") : D.shut("view") }[e.key];
    if (act && !e.modifiers?.platform) { cx.stop_propagation(); act(); }
  }

  picture() {
    const z = D.zoom(), r = this.big ?? this.fit();
    return div().id("view-picture").relative().flex_1().w_full().min_h(0).overflow_hidden().when(Boolean(this.big), el => el.cursor_grab())
      .on_size_change((size, cx) => { this.box = { width: size.width / D.zoom(), height: size.height / D.zoom() }; this.hold(); cx.notify(); })
      .on_mouse_down("left", (e, cx) => {
        cx.stop_propagation(); this.keys.focus(); V.keys = true;
        if (e.click_count === 2) { this.drag = null; const fit = this.fit(); if (this.big) { this.big = null; cx.notify(); } else if (fit) this.scale(Math.max(2, this.pic.w / 2 / z / fit.w), this.spot(e), cx); } else this.drag = e.position;
      })
      .on_window_mouse_move((e, cx) => { if (!this.drag) return; if (e.pressed_button !== "left") { this.drag = null; return; } this.pan((e.position.x - this.drag.x) / z, (e.position.y - this.drag.y) / z, cx); this.drag = e.position; })
      .on_pinch((e, cx) => this.scale(1 + e.delta, this.spot(e), cx))
      .on_scroll_wheel((e, cx) => { if (e.modifiers.platform) this.scale(Math.exp(e.delta.y / 240), this.spot(e), cx); else this.pan(e.delta.x / z, e.delta.y / z, cx); })
      .child(r ? image(this.pic.file).absolute().left(r.x).top(r.y).w(r.w).h(r.h) : image(this.pic.file).size_full());
  }

  render() {
    const t = theme(), path = this.path, at = V.list.indexOf(path), many = V.list.length > 1 && at >= 0;
    const button = (id, icon, label, act, on = true) => div().id(`view-${id}`).size(26).flex_none().flex().items_center().justify_center().rounded(6).text_color(on ? t.muted : t.border).accessibility_label(label)
      .when(on, el => el.cursor_pointer().hover(s => s.bg(t.hover).text_color(t.foreground)).on_click((_e, cx) => act(cx)))
      .on_mouse_down("left", (_e, cx) => cx.stop_propagation()).child(svg(`mods/star-desk/icons/${icon}.svg`).size(15));
    const word = (id, label, act) => div().id(`view-${id}`).h(26).px(9).flex_none().flex().items_center().rounded(6).text_size(12).text_color(t.muted).cursor_pointer().hover(s => s.bg(t.hover).text_color(t.foreground))
      .on_mouse_down("left", (_e, cx) => cx.stop_propagation()).on_click(act).child(label);
    const facts = [many ? `${at + 1} / ${V.list.length}` : null, this.pic?.w > 0 ? `${this.pic.w} × ${this.pic.h}` : null, this.pic?.bytes ? sizeText(this.pic.bytes) : null].filter(Boolean).join("   ");
    const nothing = text => v_flex().size_full().flex_1().min_h(0).items_center().justify_center().gap(12).text_size(12.5).text_color(t.dim)
      .child(svg(`mods/star-desk/icons/${path ? "file" : "picture"}.svg`).size(28).text_color(t.border)).child(text);
    const body = !path ? nothing("파일 칸에서 사진이나 영상을 누르면 여기에 뜹니다")
      : this.kind === "video" ? this.area.render(nothing(G.problem.get("view") ?? "여는 중입니다"))
      : this.pic ? this.picture()
      : this.code ? Editor.new(this.code).font_family(settings().font_family).text_size(settings().font_size).flex_1().min_h(0)
      : nothing(this.problem === null ? "여는 중입니다" : this.problem || "여기서는 미리 볼 수 없는 파일입니다");
    return v_flex().size_full().min_h(0).bg(t.background).text_color(t.foreground).track_focus(this.keys).on_key_down((e, cx) => this.key(e, cx))
      .child(h_flex().h(38).flex_none().px(8).gap(3).items_center().border_b(1).border_color(t.border)
        .child(button("prev", "back", "앞의 것", () => this.step(-1), many && at > 0))
        .child(button("next", "forward", "다음 것", () => this.step(1), many && at < V.list.length - 1))
        .child(div().flex_1().min_w(0).truncate().px(6).text_size(12).text_color(t.dim).child(facts))
        .when(Boolean(path), el => el
          .child(word("finder", "Finder에서 보기", () => { exec("open", ["-R", path]).catch(() => {}); }))
          .child(word("open", "기본 앱으로 열기", () => { exec("open", [path]).catch(() => {}); }))))
      .child(body);
  }
}
