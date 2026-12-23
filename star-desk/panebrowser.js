// pane-browser(오른쪽 칸의 브라우저)가 제 자리를 찾도록 지금 배치와 떠 있는 카드의
// 위치를 파일에 적어 둔다. 바뀔 때만 쓴다.
import { home, layout, readTextFile, shared, writeTextFile } from "herdr";
import * as D from "./state.js";

const FILE = () => `${home()}/.local/state/pane-browser/herdr.json`;
export function report(cx, alive) {
  let last = null, busy = false;
  cx.timer.every(250, cx => {
    if (!alive() || busy) return;
    let now;
    try { const view = window.viewport_size(); now = JSON.stringify({ name: shared("layout"), layout: layout(), windows: [...D.S.windows.keys()].map(n => D.windowRect(n, view)) }); } catch { return; }
    if (now === last) return;
    busy = true;
    cx.spawn(async () => {
      try { await writeTextFile(FILE(), now, await readTextFile(FILE())); last = now; } catch { /* 다음 번에 다시 쓴다 */ }
      busy = false;
    });
  });
}
