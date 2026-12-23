// 옮기기는 "탭에서 빼기 → 새 자리에 넣기" 두 단계라, 중간에 끊기면 터미널이 돌고
// 있는데도 어디에도 보이지 않는다. 방금 옮긴 터미널을 지켜보다가 그러면 되돌려 놓고,
// 작업 하나가 너무 오래 걸리면 다음 작업이 막히지 않게 새로 시작한다.
import { run } from "herdr";
import * as D from "./state.js";

const { S } = D;
const WATCH = 60000, LOST = 1500, STUCK = 12000;

export function worker(cx, alive) {
  const turn = S.turn = {};
  S.jobAt = 0;
  cx.spawn(async cx => {
    while (alive() && S.turn === turn) {
      const job = await D.nextJob();
      S.jobAt = Date.now();
      try { await job?.(cx); } catch (e) { console.log(`star-desk: ${e?.stack ?? e}`); }
      if (S.turn === turn) S.jobAt = 0;
    }
  });
}

export function guard(cx, alive) {
  cx.timer.every(500, cx => {
    if (!alive() || S.drag) return;
    const now = Date.now();
    if (S.jobAt && now - S.jobAt > STUCK) worker(cx, alive);
    for (const [address, m] of S.moved ?? []) {
      if (now - m.at > WATCH || !D.live(address)) { S.moved.delete(address); continue; }
      if (D.paneOf(address) || D.isOpen(`t-${address}`) || (S.jobAt && now - m.at < STUCK)) { m.lost = 0; continue; }
      m.lost ||= now;
      if (now - m.lost < LOST) continue;
      m.lost = 0;
      m.tries = (m.tries ?? 0) + 1;
      if (m.tries > 2) { D.openWindow(`t-${address}`, { terminal: address }); continue; }
      const beside = D.tabPanes().at(-1)?.pane;
      if (beside) run("pane.focus", { pane: beside });
      run("terminal.keep", { terminal: address, place: beside ? "down" : "tab" });
    }
  });
}
