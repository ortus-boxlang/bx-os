import socket,time,os,sys
p=sys.argv[1]; out=sys.argv[2]
for i in range(600):
	if os.path.exists(p): break
	time.sleep(0.5)
s=socket.socket(socket.AF_UNIX); s.connect(p); s.settimeout(900)
buf=b''
try:
	while b'\n' not in buf:
		d=s.recv(4096)
		if not d: break
		buf+=d
except Exception as e: buf+=str(e).encode()
open(out,'wb').write(buf)
