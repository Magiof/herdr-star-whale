// The layout as plain data: finding nodes, moving cards between the four docks,
// and working out where everything is on screen. No drawing, no host calls.

export const SIDES = ["left", "right", "top", "bottom"];
// The row that holds the left dock, the stage (top dock, terminals, bottom dock)
// and the right dock.
export const DESK = "work-body";
export const across = side => side === "left" || side === "right";

export function find(node, id) {
  if (!node) return null;
  if (node.id === id) return node;
  for (const child of node.children ?? []) {
    const hit = find(child, id);
    if (hit) return hit;
  }
  return null;
}

export function parentOf(node, id) {
  for (const child of node?.children ?? []) {
    if (child.id === id) return node;
    const hit = parentOf(child, id);
    if (hit) return hit;
  }
  return null;
}

// Herdr's own Files/Changes panel keeps its name: the tab bar's buttons look for it.
export const nodeId = card => card === "files" ? "panel" : `card-${card}`;
export const cardOf = id => id === "panel" ? "files" : id?.startsWith("card-") ? id.slice(5) : null;

export const dockOf = (root, card) => SIDES.find(side => (find(root, `dock-${side}`)?.children ?? []).some(n => n.id === nodeId(card))) ?? null;
export const docked = (root, side) => (find(root, `dock-${side}`)?.children ?? []).filter(n => !n.hidden);

// A dock without a card to show takes no room. The docks that say otherwise:
export const untidy = root => SIDES.map(side => find(root, `dock-${side}`)).filter(Boolean)
  .map(dock => ({ dock, hide: !(dock.children ?? []).some(n => !n.hidden) })).filter(({ dock, hide }) => Boolean(dock.hidden) !== hide);
export function tidy(root) {
  for (const { dock, hide } of untidy(root)) dock.hidden = hide;
  return root;
}

export function take(root, card) {
  const id = nodeId(card), parent = parentOf(root, id);
  if (!parent) return null;
  const at = parent.children.findIndex(n => n.id === id);
  return parent.children.splice(at, 1)[0];
}

// `at` counts only the cards on show; hidden ones keep their place around them.
export function put(root, node, side, at = Infinity) {
  const dock = find(root, `dock-${side}`);
  if (!dock) return false;
  dock.children ??= [];
  const shown = dock.children.filter(n => !n.hidden);
  const before = shown[at];
  const weights = shown.map(n => n.size?.weight ?? 1);
  node.size = { weight: weights.length ? weights.reduce((a, b) => a + b, 0) / weights.length : 1 };
  node.hidden = false;
  dock.children.splice(before ? dock.children.indexOf(before) : dock.children.length, 0, node);
  return true;
}

export function cardNode(card, content, look = {}) {
  return {
    id: nodeId(card), type: "column", min: 120, background: "background",
    corners: { radii: [11, 11, 11, 11], outside: "chrome" }, ...look,
    children: [
      { id: `${nodeId(card)}-title`, type: "block", size: { px: 30 }, content: { mod: "star-desk", props: { role: "title", card } } },
      { id: `${nodeId(card)}-body`, type: "block", content },
    ],
  };
}

// How long each child gets along its row or column. Fixed sizes first; the rest is
// shared by weight, and one that hits its min or max leaves the others to share again.
function share(kids, whole, zoom) {
  const held = (n, v) => Math.max((n.min ?? 0) * zoom, Math.min(v, (n.max ?? Infinity) * zoom)), weight = n => n.size?.weight ?? 1;
  const lens = new Map(kids.filter(n => n.size?.px !== undefined).map(n => [n, held(n, n.size.px * zoom)]));
  let free = kids.filter(n => !lens.has(n)), room = Math.max(0, whole - [...lens.values()].reduce((a, b) => a + b, 0));
  const start = room, all = free.reduce((sum, n) => sum + weight(n), 0) || 1;
  while (free.length) {
    const left = free.reduce((sum, n) => sum + weight(n), 0) || 1, space = Math.max(0, Math.min(room, start * left / all));
    const tries = free.map(n => { const v = space * weight(n) / left; return { n, len: held(n, v), off: held(n, v) - v }; });
    const sum = tries.reduce((a, t) => a + t.off, 0), bad = tries.filter(t => sum > 0.001 ? t.off > 0 : sum < -0.001 && t.off < 0);
    for (const t of bad.length ? bad : tries) { lens.set(t.n, t.len); room -= t.len; }
    if (!bad.length) break;
    free = free.filter(n => !lens.has(n));
  }
  return lens;
}

// Where every shown node is, in window px: the same rules the app lays blocks out by.
export function measure(root, box, zoom) {
  const out = new Map();
  const walk = (node, at) => {
    out.set(node.id, at);
    const row = node.type === "row", kids = (node.children ?? []).filter(n => !n.hidden);
    if (node.type === "stack") return kids.filter(n => n.id === node.active).forEach(n => walk(n, at));
    if (!row && node.type !== "column") return;
    const [py, px] = Array.isArray(node.padding) ? node.padding : [node.padding ?? 0, node.padding ?? 0];
    const inner = { x: at.x + px * zoom, y: at.y + py * zoom, w: at.w - 2 * px * zoom, h: at.h - 2 * py * zoom };
    const gap = (node.gap ?? node.divider?.width ?? 0) * zoom, whole = row ? inner.w : inner.h;
    const lens = share(kids, whole - gap * Math.max(0, kids.length - 1), zoom);
    let pos = row ? inner.x : inner.y;
    for (const n of kids) {
      const len = lens.get(n);
      walk(n, row ? { x: pos, y: inner.y, w: len, h: inner.h } : { x: inner.x, y: pos, w: inner.w, h: len });
      pos += len + gap;
    }
  };
  walk(root, box);
  return out;
}

// How deep plain data nests: the app takes at most 16 levels from a mod.
export const depth = v => v && typeof v === "object" ? 1 + Math.max(0, ...Object.values(v).map(depth)) : 0;

const inside = (r, p) => p.x >= r.x && p.x < r.x + r.w && p.y >= r.y && p.y < r.y + r.h;

// Where a drop at `p` lands. Along the edges of the desk it docks, on the outer
// quarter of a terminal (for a terminal of the same tab) it goes beside it,
// anywhere else it floats.
export function zoneAt(root, rects, p, { zoom = 1, panes = [], self = null } = {}) {
  const desk = rects.get(DESK);
  if (!desk) return { kind: "float" };
  const band = 30 * zoom;
  const near = [["left", p.x - desk.x], ["right", desk.x + desk.w - p.x], ["top", p.y - desk.y], ["bottom", desk.y + desk.h - p.y]]
    .filter(([, d]) => d < band).sort((a, b) => a[1] - b[1])[0];
  if (near) return dockZone(root, rects, near[0], p, self);
  for (const pane of panes) {
    if (pane.id === self || !inside(pane, p)) continue;
    const fx = (p.x - pane.x) / pane.w, fy = (p.y - pane.y) / pane.h;
    const [far, edge] = [[fx, "left"], [1 - fx, "right"], [fy, "top"], [1 - fy, "bottom"]].sort((a, b) => a[0] - b[0])[0];
    if (far < 0.25) return { kind: "beside", pane: pane.id, edge, rect: half(pane, edge) };
  }
  return { kind: "float" };
}

function half(r, edge) {
  if (edge === "left") return { ...r, w: r.w / 2 };
  if (edge === "right") return { ...r, x: r.x + r.w / 2, w: r.w / 2 };
  if (edge === "top") return { ...r, h: r.h / 2 };
  return { ...r, y: r.y + r.h / 2, h: r.h / 2 };
}

function dockZone(root, rects, side, p, self) {
  const row = !across(side);
  const cards = docked(root, side).filter(n => cardOf(n.id) !== self);
  const mine = docked(root, side).some(n => cardOf(n.id) === self);
  const area = rects.get(`dock-${side}`);
  // A dock the card is already alone in, or an empty one: the whole strip.
  if (!cards.length) return { kind: "dock", side, at: 0, rect: mine && area ? area : strip(rects, side) };
  const at = cards.filter(n => { const r = rects.get(n.id); return row ? r.x + r.w / 2 < p.x : r.y + r.h / 2 < p.y; }).length;
  const n = cards.length + 1;
  const rect = row ? { ...area, x: area.x + area.w * at / n, w: area.w / n } : { ...area, y: area.y + area.h * at / n, h: area.h / n };
  return { kind: "dock", side, at, rect };
}

function strip(rects, side) {
  const r = rects.get(across(side) ? DESK : "stage") ?? rects.get(DESK);
  const w = r.w * 0.3, h = r.h * 0.34;
  if (side === "left") return { ...r, w };
  if (side === "right") return { ...r, x: r.x + r.w - w, w };
  if (side === "top") return { ...r, h };
  return { ...r, y: r.y + r.h - h, h };
}
