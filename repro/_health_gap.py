import sys, json, datetime as dt
d = json.load(sys.stdin)
c = d.get("conditions", {})

def ts(cond):
    return c.get(cond, {}).get("updated_at") or c.get(cond, {}).get("last_ok")

def age(a, b):
    if not a or not b:
        return None
    fa = dt.datetime.fromisoformat(a.replace("Z", "+00:00"))
    fb = dt.datetime.fromisoformat(b.replace("Z", "+00:00"))
    return (fb - fa).total_seconds()

llm, web, live = ts("genvm.llm"), ts("genvm.web"), ts("chain.sync")
print("node status        :", d.get("status"))
print("genvm.llm state    :", c.get("genvm.llm", {}).get("state"))
print("chain.sync updated :", live, " (refreshed each cycle)")
print("genvm.llm  updated :", llm)
print("genvm.web  updated :", web)
gap = age(llm, live)
if gap is not None:
    print("gap (llm vs live)  : %.1f h stale" % (gap / 3600))
    if gap > 3600:
        print("RESULT: CONFIRMED - genvm.llm health is not refreshed with the liveness checks (startup-only).")
    else:
        print("RESULT: not reproduced here - genvm.llm appears to refresh with the liveness checks.")
