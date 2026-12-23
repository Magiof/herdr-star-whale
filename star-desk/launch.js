// The buttons at the end of the tab bar. This copy is always there, so it also
// runs the steps that take a moment, answers commands, and reopens windows.
import { div, svg } from "gpui-kit";
import { h_flex } from "gpui-base";
import { checking, nextCommand, setShared, shared, theme } from "herdr";
import * as D from "./state.js";
import { drop, G, openLink, serve, syncAll } from "./glass.js";
import { see } from "./view.js";
import { report } from "./panebrowser.js";
import { frames } from "./frame.js";

const { S } = D;

export default class Launch {
  init(_p, cx) {
    if (checking()) return;
    const mine = this.mine = S.launcher = {};
    G.over.clear();
    D.closers.web = D.closers.view = (_content, name) => drop(name);
    G.acts.close = name => D.shut(name);
    G.acts.large = name => D.toggleBig(name);
    G.acts.escape = name => { if (S.windows.get(name)?.before) D.toggleBig(name); };
    cx.spawn(async cx => {
      while (S.launcher === mine) {
        const job = await D.nextJob();
        try { await job?.(cx); } catch (e) { console.log(`star-desk: ${e?.stack ?? e}`); }
      }
    });
    cx.spawn(async cx => { while (S.launcher === mine) { this.command(await nextCommand()); cx.notify(); } });
    cx.spawn(cx => D.restore(cx));
    cx.spawn(cx => serve(cx, () => S.launcher === mine));
    report(cx, () => S.launcher === mine);
    frames(cx, () => S.launcher === mine);
  }

  close() {
    if (!this.mine || S.launcher !== this.mine) return;
    S.launcher = null;
    try { G.sock?.close(); } catch { /* already gone */ }
    G.start?.();
  }

  // Herdr brings the window that is pressed to the front; our own list of them follows.
  press(at) {
    const name = D.topAt(at, window.viewport_size());
    if (name) { D.raise(name); syncAll(); }
  }

  // "go-<address>" opens a page and "see-<path>" a file: how a click on a link gets here.
  // "folder-<path>" opens the files there.
  // "<card>" opens or closes it; "float-<card>", "box-<card>-<x>-<y>-<w>-<h>" (place in
  // window px, size in units) and "dock-<side>-<card>" place it.
  // "fresh-<card>" forgets where it was last and what it showed. Terminals, by address: "out-", "back-" and "beside-<edge>-".
  command(c) {
    const [, side, docked] = /^dock-(left|right|top|bottom)-(.+)$/.exec(c) ?? [];
    if (c.startsWith("go-")) return openLink(decodeURIComponent(c.slice(3)));
    if (c.startsWith("see-")) return see(decodeURIComponent(c.slice(4)));
    if (c.startsWith("folder-")) { setShared("star.files", { ...shared("star.files"), at: decodeURIComponent(c.slice(7)) }); return D.isOpen("files") || D.open("files"); }
    const inTab = name => D.terminalOf(name) && D.paneOf(D.terminalOf(name)) ? D.terminalOf(name) : null;
    if (side) return inTab(docked) ? D.dockTerminal(inTab(docked), side) : D.dockCard(docked, side);
    if (c.startsWith("fresh-")) { const name = c.slice(6); D.forget(name); if (shared(`star.${name}`)) setShared(`star.${name}`, null); return; }
    const [, boxed, ...box] = /^box-(.+)-(\d+)-(\d+)-(\d+)-(\d+)$/.exec(c) ?? [];
    if (boxed) return D.floatCard(boxed, { x: Number(box[0]), y: Number(box[1]), w: Number(box[2]), h: Number(box[3]) });
    if (c.startsWith("float-")) return inTab(c.slice(6)) ? D.popOut(inTab(c.slice(6))) : D.floatCard(c.slice(6));
    if (c.startsWith("out-")) return D.popOut(c.slice(4));
    if (c.startsWith("back-")) return D.backToTab(c.slice(5));
    const [, edge, terminal] = /^beside-(left|right|top|bottom)-(.+)$/.exec(c) ?? [];
    // "beside-bottom-t32@t20": t32 under t20.
    const [moved, next] = (terminal ?? "").split("@");
    if (edge) return D.backToTab(moved, { edge, target: D.tabPanes().find(p => next ? p.terminal === next : p.terminal !== moved)?.pane });
    if (D.CARDS[c]) return D.isOpen(c) ? D.shut(c) : D.open(c);
  }

  render() {
    const t = theme();
    if (D.needsSweep()) D.post(() => { D.sweep(); });
    const button = (name, tip) => {
      const on = D.isOpen(name), c = D.CARDS[name];
      return div().id(`launch-${name}`).size(28).flex_none().flex().items_center().justify_center().rounded(7).cursor_pointer()
        .when(on, el => el.bg(t.selected)).text_color(on ? t.foreground : t.muted).hover(s => s.bg(t.hover).text_color(t.foreground))
        .tooltip(tip).accessibility_label(tip).on_mouse_down("left", (_e, cx) => cx.stop_propagation())
        .on_click(() => on ? D.shut(name) : D.open(name)).child(svg(c.icon).size(16));
    };
    return h_flex().id("star-launch").size_full().items_end().justify_end().pr(12)
      .on_window_mouse_move(e => { const down = Boolean(e.pressed_button); if (down && !this.held) this.press(e.position); this.held = down; })
      .on_window_mouse_up("left", e => { if (!this.held) this.press(e.position); this.held = false; })
      .child(h_flex().h(35).items_center().gap(2).child(button("web", "Chrome")).child(button("whale", "별고래")));
  }
}
