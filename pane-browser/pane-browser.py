#!/usr/bin/python3
"""Herdr 오른쪽 칸에 실제 브라우저를 띄우고 조작한다.

  pane-browser [주소|검색어|파일[:줄]]  오른쪽 칸에 탭으로 연다. 칸이 없으면 만든다
  pane-browser find <이름 일부>     파일을 찾아 연다
  pane-browser tabs | tab <번호> | closetab | files   탭 목록, 이동, 닫기, 파일 목록 여닫기
  pane-browser snapshot            누를 수 있는 요소 목록 (@e번호)
  pane-browser text                페이지 글자
  pane-browser click <@e번호|선택자>
  pane-browser fill <@e번호|선택자> <값>
  pane-browser eval <JS 식>
  pane-browser shot <파일.png>     페이지만. 창 전체는 picture
  pane-browser info | back | forward | reload | close | ls
"""
import glob, json, os, signal, socket, subprocess, sys, time
signal.signal(signal.SIGPIPE, signal.SIG_DFL)
HOME = os.path.expanduser("~"); BIN = HOME + "/.local/bin/"
APP = HOME + "/.local/share/pane-browser/PaneBrowser.app/Contents/MacOS/pane-browser"
SOCKS = HOME + "/.local/state/pane-browser/"

def die(m): sys.exit("pane-browser: " + m)

def send(term, req, timeout=60):
    s = socket.socket(socket.AF_UNIX); s.settimeout(timeout); s.connect(SOCKS + term + ".sock")
    s.sendall(json.dumps(req).encode() + b"\n"); d = b""
    while not d.endswith(b"\n"):
        c = s.recv(65536)
        if not c: break
        d += c
    return json.loads(d) if d else {"error": "응답이 없습니다"}

def alive(term):
    try: return "result" in send(term, {"op": "info"}, 3)
    except OSError: return False

def do(*a):
    r = subprocess.run([BIN + "herdr-app", *a], capture_output=True, text=True)
    if r.returncode: die((r.stdout + r.stderr).strip() or "Herdr 창이 열려 있지 않습니다")
    return json.loads(r.stdout)

def tab():
    """이 터미널이 있는 탭의 {터미널: 칸}"""
    me = os.environ.get("HC_TERMINAL_ID") or die("Herdr 터미널 안에서 실행해 주세요")
    for sp in do("ls")["spaces"]:
        for t in sp["tabs"]:
            m = {x["terminal"]: x["pane"] for x in t["terminals"]}
            if me in m: return me, m
    die("이 터미널이 Herdr 창에 보이지 않습니다")

def mine():
    _, m = tab()
    return next((t for t in m if os.path.exists(SOCKS + t + ".sock") and alive(t)), None)

def show(r):
    if "error" in r: die(r["error"])
    v = r["result"]; print(v if isinstance(v, str) else json.dumps(v, ensure_ascii=False, indent=1))

def main(a):
    if a and a[0] in ("-h", "--help", "help"): return print(__doc__.strip())
    need = {"tabs": 0, "tab": 1, "closetab": 0, "files": 0, "picture": 1, "address": 1, "find": 1, "use": 0, "key": 1, "snapshot": 0, "text": 0, "click": 1, "fill": 2, "eval": 1, "shot": 1, "info": 0, "back": 0, "forward": 0, "reload": 0, "close": 0}
    if a and a[0] == "ls":
        for f in glob.glob(SOCKS + "*.sock"):
            t = os.path.basename(f)[:-5]
            if alive(t): i = send(t, {"op": "info"})["result"]; print(t, i["url"], i["title"], sep="  ")
            else: os.unlink(f)
        return
    if a and a[0] in need and len(a) - 1 == need[a[0]]:
        t = mine() or die("이 탭에 열린 브라우저가 없습니다"); op, v = a[0], a[1:]
        if op == "close": subprocess.run([BIN + "hc", "kill", t], capture_output=True); return
        q = {"op": op}
        if op == "eval": q["js"] = v[0]
        if op in ("click", "fill"): q["target"] = v[0]
        if op == "fill": q["value"] = v[1]
        if op in ("address", "find", "key"): q["value"] = v[0]
        if op == "tab": q["n"] = v[0]
        if op in ("shot", "picture"): q["path"] = os.path.abspath(v[0])
        return show(send(t, q))
    if a and a[0] in need and a[0] != "text" and len(a) == 1: die(a[0] + " 뒤에 값이 필요합니다 (--help 참고)")
    if a and a[0] == "open": a = a[1:]
    url = " ".join(a) or "https://www.google.com"
    f, _, ln = url.partition(":")
    if os.path.exists(url): url = os.path.abspath(url)
    elif os.path.isfile(f) and ln.split(":")[0].isdigit(): url = os.path.abspath(f) + ":" + ln
    me, m = tab(); t = mine()
    if t: return show(send(t, {"op": "open", "url": url}))
    r = do("do", "pane.split", json.dumps({"direction": "right", "pane": m[me], "argv": [APP, url]}))
    if "error" in r: die(r["error"])
    for _ in range(50):
        if alive(r["terminal"]): break
        time.sleep(.1)
    subprocess.run([BIN + "herdr-app", "do", "pane.focus", json.dumps({"terminal": me})], capture_output=True)
    print("ok", r["terminal"])

main(sys.argv[1:])
