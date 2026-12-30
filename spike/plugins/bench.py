import http.client,json,sys,time,statistics as s
port=int(sys.argv[1]); pl=sys.argv[2] if len(sys.argv)>2 else "weather"; n=int(sys.argv[3]) if len(sys.argv)>3 else 300
def call(c,**r):
    t=time.perf_counter(); c.request("POST","/",json.dumps(r)); b=c.getresponse().read(); return (time.perf_counter()-t)*1000,json.loads(b),len(b)
def fresh(): return http.client.HTTPConnection("127.0.0.1",port)
V=dict(plugin=pl,view="panels.Details")
for name,mk in [("open",lambda i:dict(op="open")),("click",lambda i:dict(op="action",name="refresh",args={"by":1})),("type",lambda i:dict(op="change",key="q",value="mia"[:i%4])),("widget",lambda i:dict(op="open",view="widgets.Bar"))]:
    ts=[]
    for i in range(n):
        ms,b,size=call(fresh(),**{**V,**mk(i)})
        if not b["ok"]: print(name,b); break
        ts.append(ms)
    if ts: q=sorted(ts); print(f"{name:7} first {ts[0]:.1f}  median {s.median(ts):.2f}  p95 {q[int(len(q)*.95)-1]:.2f}  max {q[-1]:.1f} ms  {size} bytes")
print(call(fresh(),op="announce",point="onThemeChange")[1]); print(call(fresh(),**V,op="action",name="nope")[1]); print(call(fresh(),**V,op="action",name="$boot")[1])
