# Renders the SDDM login theme offscreen with stand-in sddm/userModel/sessionModel/keyboard/config objects, to a PNG.
# Needs PySide6 (pip install pyside6-essentials). Usage: preview-login-theme.py THEME_DIR OUT.png [key=value ...] [fail1|fail3]
# key=value overrides theme.conf (bg1, bg2, fg, accent, error, light, lockTries, lockMinutes, background); failN simulates N wrong passwords.
# The logos are copied from assets/login next to Main.qml for the run.
import sys, os
os.environ.setdefault("QT_QPA_PLATFORM","offscreen"); os.environ.setdefault("QT_QUICK_BACKEND","software")
from PySide6.QtCore import QObject, Property, Signal, Slot, QUrl, QAbstractListModel, Qt, QModelIndex, QTimer
from PySide6.QtGui import QGuiApplication
from PySide6.QtQuick import QQuickView
import configparser
import shutil,tempfile
src = sys.argv[1]; theme = tempfile.mkdtemp(); shutil.copytree(src, theme, dirs_exist_ok=True)
login_assets = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "login")
for f in os.listdir(login_assets): shutil.copy(os.path.join(login_assets, f), theme)
out = sys.argv[2]; conf = dict(a.split("=",1) for a in sys.argv[3:] if "=" in a)
actions = [a for a in sys.argv[3:] if "=" not in a]
app = QGuiApplication([])
cp = configparser.ConfigParser(); cp.read(theme+"/theme.conf"); base = dict(cp["General"]); base.update(conf)
class Cfg(QObject):
	@Slot(result=list)
	def keys(self): return [k for k,v in base.items() if v != ""]
	@Slot(str, result=str)
	def stringValue(self,k): return base.get(k,"")
class Sddm(QObject):
	loginFailed = Signal(); loginSucceeded = Signal()
	@Slot(str,str,int)
	def login(self,u,p,i):
		QTimer.singleShot(10, self.loginFailed.emit)
	@Slot()
	def powerOff(self): pass
	@Slot()
	def reboot(self): pass
	@Slot()
	def suspend(self): pass
	canPowerOff = Property(bool, lambda s: True, constant=True)
	canReboot = Property(bool, lambda s: True, constant=True)
	canSuspend = Property(bool, lambda s: True, constant=True)
class Rows(QAbstractListModel):
	def __init__(self, rows, roles, extra=None):
		super().__init__(); self.rows=rows; self.r=roles; self.extra=extra or {}
	def rowCount(self, p=QModelIndex()): return len(self.rows)
	def roleNames(self): return {Qt.UserRole+1+i: n.encode() for i,n in enumerate(self.r)}
	def data(self, idx, role):
		return self.rows[idx.row()][role-Qt.UserRole-1]
class Sessions(Rows):
	lastIndexChanged = Signal()
	lastIndex = Property(int, lambda s: 0, constant=True)
class Users(Rows):
	lastUser = Property(str, lambda s: "Luis", constant=True)
class Layout(QObject):
	def __init__(s, n): super().__init__(); s.n=n
	shortName = Property(str, lambda s: s.n, constant=True)
class Kb(QObject):
	cur = 0
	layouts = Property("QVariantList", lambda s: [], constant=True)
	currentLayout = Property(int, lambda s: 0, constant=True)
kb = QObject();
class Kb2(QObject):
	@Property("QVariantList", constant=True)
	def layouts(self): return [{"shortName":"us","longName":"English (US)"}]
	currentLayout = Property(int, lambda s: 0, constant=True)
view = QQuickView(); view.setResizeMode(QQuickView.SizeRootObjectToView); view.resize(1280, 800)
ctx = view.rootContext()
cfg=Cfg(); sd=Sddm(); ss=Sessions([["BxOS"],["Hyprland"],["GNOME"]],["name"]); us=Users([["Luis","/nonexistent.png"]],["name","icon"]); k=Kb2()
keep=[cfg,sd,ss,us,k]
ctx.setContextProperty("config",cfg); ctx.setContextProperty("sddm",sd); ctx.setContextProperty("sessionModel",ss); ctx.setContextProperty("userModel",us); ctx.setContextProperty("keyboard",k)
print("ctx", ctx.contextProperty("userModel"), ctx.contextProperty("keyboard"), ctx.contextProperty("sessionModel"))
view.setSource(QUrl.fromLocalFile(theme+"/Main.qml"))
for e in view.errors(): print("QML ERROR:", e.toString())
view.show()
root = view.rootObject()
def step(n=0):
	pass
def grab(path):
	img = view.grabWindow(); img.save(path)
QTimer.singleShot(300, lambda: None)
import time
t0=time.time()
while time.time()-t0<2.5: app.processEvents()
# actions: fail=N simulate N failures; session menu
for a in actions:
	if a.startswith("fail"):
		for _ in range(int(a[4:] or 1)):
			sd.loginFailed.emit(); t=time.time()
			while time.time()-t<0.7: app.processEvents()
	if a=="session":
		root.findChild(QObject, "x")
		sb=[c for c in root.findChildren(QObject)]
t=time.time()
while time.time()-t<0.4: app.processEvents()
grab(out); print("saved", out)
if os.environ.get("PREVIEW_DEBUG"):
	print("wallpaper prop:", root.property("wallpaper"), "light:", root.property("lightTheme"))
