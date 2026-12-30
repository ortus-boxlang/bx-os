
import subprocess,json,time
exec(open("/spike/channels.py").read().split("c=C();")[0].replace("/tmp/claude-0/s/069308152811/scratchpad/spike/run","/spike/run"))
c=C();c.start();c.wait(c.send("control","subscribe",channels=["interface:weather:details"]))
def value():
    m=c.wait(c.send("interface:weather:details","read"));out=[]
    def walk(n):
        if n["element"]=="input":out.append(n["properties"].get("value"))
        for k in n["children"]:walk(k)
    walk(m["data"]["content"]);return out[0]
bad=[]
for r in range(12):
    subprocess.run(["wtype","-d","3","abcdefghijkl"]);time.sleep(.3);v=value()
    if v!="abcdefghijkl":bad.append(v)
    subprocess.run(["wtype"]+["-k","BackSpace"]*14);time.sleep(.25)
print("wrong text in the service after fast typing:",len(bad),"of 12",bad[:4])
