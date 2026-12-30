import socket,json,time,threading,statistics as st,sys
P=sys.argv[1] if len(sys.argv)>1 else "/tmp/claude-0/s/069308152811/scratchpad/spike/run/events.sock"
class C:
    def __init__(s):
        s.k=socket.socket(socket.AF_UNIX);s.k.connect(P);s.f=s.k.makefile("rb");s.n=0;s.got=[];s.cv=threading.Condition()
    def start(s): threading.Thread(target=s.loop,daemon=True).start()
    def loop(s):
        for l in s.f:
            m=json.loads(l);m["_at"]=time.time()*1000;m["_size"]=len(l)
            with s.cv:s.got.append(m);s.cv.notify_all()
    def send(s,ch,ty,**d):
        s.n+=1;i=f"t-{s.n}";s.k.sendall((json.dumps(dict(identifier=i,channel=ch,type=ty,data=d))+"\n").encode());return i
    def wait(s,i,t=5):
        end=time.time()+t
        with s.cv:
            while True:
                for m in s.got:
                    if m.get("replyTo")==i:return m
                if time.time()>end:return None
                s.cv.wait(.2)
def old(**r):
    k=socket.socket(socket.AF_UNIX);k.connect(P);k.sendall((json.dumps(r)+"\n").encode());return json.loads(k.makefile().readline())
ok=lambda n,c,x="":print(("PASS " if c else "FAIL ")+n,x)
W="interface:weather:details"
c=C();i=c.send("control","subscribe",channels=[W,"interface:noisy:*","system","interface:weather:bar"]);c.start();ok("subscribe",c.wait(i))
m=c.wait(c.send(W,"open"));ok("open",m and m["type"]=="render",m and m["_size"])
# old protocol untouched
t=socket.socket(socket.AF_UNIX);t.connect(P);t.sendall(b'{"op":"tail","kind":"usb.*"}\n');time.sleep(.2)
r=old(op="emit",event=dict(kind="usb.added",text="SanDisk Ultra Fit",source="udev",data=dict(vendor="SanDisk")));ok("old emit",r.get("ok"),r)
t.settimeout(3);e=json.loads(t.makefile().readline());ok("old tail",e["kind"]=="usb.added")
ok("old last/since/status",old(op="last",kind="usb.added")["event"]["id"]==r["id"] and old(op="since",id=0)["ok"] and old(op="status")["running"])
time.sleep(.3);s=[m for m in c.got if m["channel"]=="system"];ok("system event on its channel",len(s)==1,s and s[0]["data"])
p=[m for m in c.got if m["channel"]==W and "replyTo" not in m];ok("panel redrew by itself",p and "SanDisk Ultra Fit" in json.dumps(p[-1]))
# validation
for n,raw in {"loose key":dict(channel=W,type="action",name="refresh"),"missing data":dict(channel=W,type="action",data={}),"wrong kind":dict(channel="control",type="subscribe",data=dict(channels="x")),"unknown channel":dict(channel="nope",type="open"),"unknown action":dict(channel=W,type="action",data=dict(name="nope")),"private action":dict(channel=W,type="action",data=dict(name="$boot"))}.items():
    raw["identifier"]="v-"+n;c.k.sendall((json.dumps(raw)+"\n").encode());m=c.wait("v-"+n);ok("rejects "+n,m and m["type"]=="error",m and m["data"]["message"][:90])
# multiplex: a slow request does not hold up others on the same connection
a=c.send("interface:noisy:main","action",name="nap");t0=time.time();b=c.send("interface:weather:bar","open");mb=c.wait(b);w=(time.time()-t0)*1000;ma=c.wait(a);ok("slow channel does not block others",mb and mb["type"]=="render" and ma["type"]=="render" and w<200 and ma,f"{w:.0f} ms while another took 1 s")
# order on one channel
ids=[c.send(W,"change",name="q",value="x"*(k%9)) for k in range(100)];c.wait(ids[-1]);order=[m["replyTo"] for m in c.got if m.get("replyTo") in ids];ok("100 messages answered in order",order==ids and all(m["type"]=="render" for m in c.got if m.get("replyTo") in ids),len(order))
def lat(n=200):
    v=[]
    for _ in range(n):t0=time.perf_counter();r=c.wait(c.send(W,"action",name="refresh"));assert r["type"]=="render",r;v.append((time.perf_counter()-t0)*1000)
    v.sort();return f"median {st.median(v):.1f} p95 {v[int(n*.95)]:.1f} ms"
lat(100);print("click round trip:",lat())
# noise: 20000 messages on one plugin channel, a client that never reads
z=C();z.k.sendall((json.dumps(dict(identifier="z",channel="control",type="subscribe",data=dict(channels=["plugin:noisy","system"])))+"\n").encode())
t0=time.time();n=c.send("interface:noisy:main","action",name="shout",arguments=dict(times=5000));print("click during noise:",lat(60));r=c.wait(n,30);ok("noise finished",r and r["type"]=="render",f"{time.time()-t0:.1f} s for 5000")
old(op="emit",event=dict(kind="usb.removed",text="late"));z.k.settimeout(3);seen=[]
try:
    for l in z.f:
        seen.append(json.loads(l))
        if seen[-1]["type"]=="usb.removed":break
except Exception:pass
noise=[x["data"]["count"] for x in seen if x["type"]=="noise"];ok("slow reader still gets the system event",any(x["type"]=="usb.removed" for x in seen),f"{len(noise)} noise messages read before it, of 5000")
m=c.wait(c.send("control","status"))["data"];ok("system history kept",m["history"]["system"]==2 and m["history"]["plugin:noisy"]==200,m)
