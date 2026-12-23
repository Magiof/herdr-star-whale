// 붙여 둔 터미널 카드도 선택되면 탭 안의 칸처럼 테두리를 두른다. Herdr의 `focus`
// 설정은 카드에는 반응하지 않아서, 선택이 바뀔 때만 테두리 색을 바꿔 준다.
import { focused, layout } from "herdr";
import { S, setLayout, terminalOf, tree } from "./state.js";
import { cardOf, docked, SIDES } from "./tree.js";

const line = on => ({ width: 1, color: on ? "accent" : "background" });
const cards = root => SIDES.flatMap(side => docked(root, side)).filter(n => terminalOf(cardOf(n.id)));

export function frames(cx, alive) {
  cx.timer.every(100, () => {
    if (!alive() || S.drag || S.queue.length) return;
    const f = focused(), here = f && !f.pane ? f.terminal : null;
    const off = n => n.corners || n.border?.color !== line(terminalOf(cardOf(n.id)) === here).color;
    if (!cards(layout()).some(off)) return;
    const root = tree();
    for (const n of cards(root)) {
      delete n.corners;  // 자른 모서리와 테두리는 함께 쓸 수 없다
      n.radius = 11;
      n.border = line(terminalOf(cardOf(n.id)) === here);
    }
    setLayout(root);
  });
}
