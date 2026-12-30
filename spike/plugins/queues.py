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

i=c.send("control","subscribe",channels=["plugin:weather"]);c.wait(i)
def run(q,frm,times,extra=0):
    k=len(c.got);t0=time.time();r=c.wait(c.send(W,"action",name="fetchAll",arguments={"queue":q,"from":frm,"times":times}))
    if r["type"]=="error":return r["data"]["message"]
    lat=[]
    while time.time()-t0<8:
        d=[m for m in c.got[k:] if m["type"] in(q+".done",q+".failed")]
        if len(d)>=times:break
        t1=time.perf_counter();c.wait(c.send(W,"action",name="refresh"));lat.append((time.perf_counter()-t1)*1000);time.sleep(.01)
    return round((time.time()-t0)*1000),[m["data"].get("result",m["data"].get("message")) for m in d],round(st.median(lat or [0]),1)
a,o,l=run("downloads",1,12);ok("4 workers: 12 jobs of 200 ms",a<900 and sorted(o)==list(range(1,13)),f"{a} ms, one at a time would be 2400; clicks meanwhile {l} ms")
a,o,l=run("saves",1,5);ok("1 worker keeps order",o==[1,2,3,4,5],f"{a} ms {o}")
a,o,l=run("downloads",13,1);ok("a failed job is reported",o==["city 13 has no forecast"],o)
r=run("tiny",1,20);ok("a full queue refuses",r,r)
k=len(c.got);t0=time.time();
for q in("downloads","saves"):c.wait(c.send(W,"action",name="fetchAll",arguments={"queue":q,"from":1,"times":4}))
while len([m for m in c.got[k:] if m["type"] in("downloads.done","saves.done")])<8:time.sleep(.01)
ok("two queues side by side",time.time()-t0<1.1,f"{(time.time()-t0)*1000:.0f} ms for 4+4 jobs")
live=[m for m in c.got if m["channel"]==W and "replyTo" not in m];ok("panel followed the downloads",len(live)>=12,len(live))
