import http.client,json,sys,time,threading
p=int(sys.argv[1])
def call(**r):
    c=http.client.HTTPConnection("127.0.0.1",p,timeout=8);t=time.perf_counter();c.request("POST","/",json.dumps(r));b=json.loads(c.getresponse().read());return round((time.perf_counter()-t)*1000),b
call(plugin="slow",view="panels.Main",op="open")
for a in("nap","spin"):
    th=threading.Thread(target=call,kwargs=dict(plugin="slow",view="panels.Main",op="action",name=a));th.start();time.sleep(.1)
    print(a,"-> other plugin waits",call(plugin="weather",view="widgets.Bar",op="open")[0],"ms");th.join()
print(call(plugin="slow",view="panels.Main",op="action",name="boom")[1])
