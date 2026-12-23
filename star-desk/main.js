// 별고래 창: every window of this layout can be picked up by its title bar.
// Dropped at an edge it docks there, anywhere else it floats. One mod, in roles:
//   title   a card's title bar (docked or floating)
//   edge    the right and bottom edges of a floating window: resize
//   drag    drawn over everything while something is being moved or resized
//   menu    where to put a card, for people who'd rather click
//   pane    the header of a terminal in a tab: drag it out, or beside another
//   launch  the buttons at the end of the tab bar; also runs the longer steps
//   files   a light folder browser; view: pictures, videos and text; web: Chrome
//   webmenu, filemenu  what "more" and a right-click open
import { View, div } from "gpui-kit";
import { props } from "herdr";
import Drag from "./drag.js";
import Edge from "./edge.js";
import Files, { FileMenu } from "./files.js";
import { cover } from "./glass.js";
import Launch from "./launch.js";
import Menu from "./menu.js";
import Pane from "./pane.js";
import Title from "./title.js";
import Viewer from "./view.js";
import Web, { WebMenu } from "./web.js";

const ROLES = { title: Title, edge: Edge, drag: Drag, menu: Menu, pane: Pane, launch: Launch, files: Files, filemenu: FileMenu, view: Viewer, web: Web, webmenu: WebMenu };
const MENUS = new Set(["menu", "filemenu", "webmenu"]);

export default class StarDesk extends View {
  init(given, cx) {
    const p = props() ?? given ?? {}, Role = ROLES[p.role ?? (p.pane ? "pane" : "")];
    this.role = Role ? new Role() : null;
    if (MENUS.has(p.role)) cover(this.menu = p.overlay ?? p.role, true);
    this.role?.init?.(p, cx);
  }
  render(cx) { return this.role ? this.role.render(cx) : div(); }
  async close(cx) { if (this.menu) cover(this.menu, false); await this.role?.close?.(cx); }
}
