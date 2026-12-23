# Draws the icons of the main window's commands into common\icons\*.ico: large ones (32-64 px) and small ones
# (16-32 px). Our own drawings, one language: a solid teal body, a paler teal as second tone, and one accent colour
# that says what the command does - green go/add/ok, amber change/take care, red stop/remove.
# Classic BMP entries, which every icon loader reads.  Needs Pillow:  python tools\make-command-icons.py
import math
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

OUT = Path(__file__).resolve().parent.parent / 'common' / 'icons'
BIG_SIZES = (32, 40, 48, 64)
SMALL_SIZES = (16, 20, 24, 32)

T=(18,92,104,255); M=(120,178,187,255); P=(205,227,231,255); W=(255,255,255,255)
G=(47,158,88,255); A=(226,150,35,255); R=(205,74,62,255); N=(0,0,0,0)
K=32
class C:
    def __init__(s,u): s.u=u; s.im=Image.new('RGBA',(u*K,u*K),N); s.d=ImageDraw.Draw(s.im)
    def q(s,*v): return [x*K for x in v]
    def rr(s,x0,y0,x1,y1,r,f): s.d.rounded_rectangle([x0*K,y0*K,x1*K-1,y1*K-1],r*K,fill=f)
    def el(s,x,y,r,f): s.d.ellipse([(x-r)*K,(y-r)*K,(x+r)*K-1,(y+r)*K-1],fill=f)
    def po(s,p,f): s.d.polygon([(x*K,y*K) for x,y in p],fill=f)
    def ln(s,p,w,f):
        s.d.line([(x*K,y*K) for x,y in p],fill=f,width=int(w*K),joint='curve')
        for x,y in (p[0],p[-1]): s.el(x,y,w/2,f)
    def arc(s,x,y,r,a0,a1,w,f): s.d.arc([(x-r)*K,(y-r)*K,(x+r)*K,(y+r)*K],a0,a1,fill=f,width=int(w*K))
    def out(s,px): return s.im.resize((px,px),Image.LANCZOS)
# ---- badges, bottom right of the 16 grid, with a clear ring round them
def badge(c,kind):
    c.el(11.7,11.7,4.9,N); c.el(11.7,11.7,4.1,{'plus':G,'tick':G,'edit':A,'minus':R,'gear':M,'no':R}[kind])
    if kind=='plus': c.ln([(9.7,11.7),(13.7,11.7)],1.3,W); c.ln([(11.7,9.7),(11.7,13.7)],1.3,W)
    if kind=='minus': c.ln([(9.7,11.7),(13.7,11.7)],1.4,W)
    if kind=='tick': c.ln([(9.8,11.8),(11.2,13.2),(13.7,10.3)],1.3,W)
    if kind=='edit': c.ln([(10.2,13.2),(13.1,10.3)],1.7,W)
    if kind=='gear': c.el(11.7,11.7,4.1,N); gear(c,11.7,11.7,4.1,2.9,1.3,T)
    if kind=='no': c.ln([(10,10),(13.4,13.4)],1.4,W); c.ln([(13.4,10),(10,13.4)],1.4,W)
def gear(c,x,y,ro,ri,h,f,n=8):
    p=[]
    for i in range(n*4):
        a=2*math.pi*i/(n*4)-math.pi/(n*4)*1.5; r=ro if i%4 in(1,2) else ri; p.append((x+r*math.cos(a),y+r*math.sin(a)))
    c.po(p,f); c.el(x,y,h,N)
def folder(c):
    c.rr(1,2,7.5,7,1,T); c.rr(1,3.5,15,13.5,1.2,T); c.rr(1,6,15,14,1.2,M); 
def sheet(c,x=2.5,lines=True):
    c.rr(x,1,x+11,15,1.4,T); c.rr(x+1.4,2.4,x+9.6,13.6,.5,P)
    if lines:
        for y in (5,8,11): c.ln([(x+3,y),(x+8,y)],1.1,T)
def disk(c):
    c.rr(1.5,1.5,14.5,14.5,1.6,T); c.po([(12.4,1.5),(14.6,1.5),(14.6,3.7)],N); c.rr(4.5,1.5,11,6,.4,P); c.rr(8.4,2.4,9.9,5.1,.2,T); c.rr(3.7,8.5,12.3,14.5,.5,M)
def shield(c,f=T,x=8,y=8,k=1):
    p=[(0,-7),(6,-4.8),(6,0),(4.6,3.6),(0,7),(-4.6,3.6),(-6,0),(-6,-4.8)]; c.po([(x+a*k,y+b*k) for a,b in p],f)
def s_(fn):
    c=C(16); fn(c); return c
def undo(c):
    c.arc(8,9,5.2,-150,95,2.1,T); c.po([(1.3,2.6),(1.8,8.6),(7.2,6)],T)
def again(c):
    c.arc(8,8,5.6,20,170,2.1,T); c.arc(8,8,5.6,200,350,2.1,M); c.po([(15.6,3.2),(15,9),(10.4,6.2)],M); c.po([(.4,12.8),(1,7),(5.6,9.8)],T)
def f_(b): return lambda c:(folder(c),badge(c,b))
def verify(c):
    shield(c); c.po([(8,2.6),(12.4,4.3),(12.4,8),(11.2,10.9),(8,13.3)],(43,122,135,255)); c.ln([(5.3,8.1),(7.3,10.1),(10.9,5.9)],1.7,W)
def drive1(c):
    c.rr(1,5,15,12,1.8,T); c.rr(3,7.6,9,9.4,.6,P); c.el(12.2,8.5,1.2,(90,210,130,255))
def hist(c):
    c.el(8,8,7,T); c.el(8,8,5.2,P); c.ln([(8,4.8),(8,8.2),(10.6,9.6)],1.4,T)
def log(c): sheet(c)
def files(c):
    c.rr(5,1,14.5,12,1.2,M); c.rr(1.5,3.5,11,15,1.2,N); c.rr(2,4,11,15,1.2,T); c.ln([(4.3,7.5),(8.7,7.5)],1.1,W); c.ln([(4.3,10),(8.7,10)],1.1,W); c.ln([(4.3,12.4),(7,12.4)],1.1,W)
def summary(c):
    c.rr(1,9,4.4,15,.6,M); c.rr(6.2,5,9.6,15,.6,T); c.rr(11.4,1.5,14.8,15,.6,G)
def copyrep(c):
    c.rr(5,1,14.5,11.5,1.2,M); c.rr(1,4,11.2,15.4,1.2,N); c.rr(1.6,4.6,10.8,15,1.2,T)
def saverep(c):
    sheet(c,1); c.rr(7.2,7.2,16,16,1,N); c.rr(8,8,15.6,15.6,1,T); c.rr(9.8,8,13.6,10.6,.3,P); c.rr(9.6,12.2,14,15.6,.3,M)
def explorer(c):
    folder(c); c.po([(8.2,7),(15.6,7),(15.6,15.4),(8.2,15.4)],N); c.ln([(9.8,14),(14,9.8)],1.7,T); c.po([(10.4,8.4),(15.4,8.4),(15.4,13.4)],T)
def leave(c):
    sheet(c,1.5); badge(c,'minus')
def checklist(c):
    sheet(c,1.5); badge(c,'tick')
def exclude(c): folder(c); badge(c,'no')
def safety(c):
    shield(c,A); c.ln([(8,4.4),(8,8.6)],1.8,W); c.el(8,11.3,1.05,W)
def lock(c):
    c.arc(8,5.6,3.9,180,360,1.9,M); c.d.rectangle(c.q(4.1,5.4,5.98,8),fill=M); c.d.rectangle(c.q(10.02,5.4,11.9,8),fill=M); c.rr(2.2,7,13.8,15,1.4,T); c.el(8,10.3,1.3,P); c.rr(7.4,10.5,8.6,13,.3,P)
def addname(c):
    c.rr(1,3.5,15,11.5,1.4,T); c.rr(2.5,5,13.5,10,.5,P); c.ln([(4.6,6.2),(4.6,8.8)],1.1,T); badge(c,'plus')
# ---- large, 32 grid
def usb(c,y,light=(90,210,130,255)):
    c.rr(2.5,y,29.5,y+10.5,2.6,T); c.rr(5.5,y+4.1,18,y+6.4,.8,P); c.el(24.6,y+5.25,1.7,light)
def B_start(c): usb(c,19.5); c.rr(13.2,1.5,18.8,10,.6,G); c.po([(7.6,9.2),(24.4,9.2),(16,17.4)],G)
def B_restore(c): usb(c,19.5); c.rr(13.2,9,18.8,17.4,.6,A); c.po([(7.6,9.8),(24.4,9.8),(16,1.6)],A)
def B_cancel(c): c.el(16,16,13.5,R); c.ln([(11,11),(21,21)],3.2,W); c.ln([(21,11),(11,21)],3.2,W)
def B_dismount(c): usb(c,19.5,A); c.po([(16,2),(26,12),(6,12)],T); c.rr(6,13.6,26,16.4,.7,M)
def B_drive(c): usb(c,3); usb(c,18.5); c.rr(2.5,3,29.5,13.5,2.6,M); c.rr(5.5,7.1,18,9.4,.8,W); c.el(24.6,8.25,1.7,W)
def B_save(c):
    c.rr(3,3,29,29,3,T); c.po([(25,2.9),(29.1,2.9),(29.1,7)],N); c.rr(9,3,22,12,.7,P); c.rr(17,4.8,20,10.2,.4,T); c.rr(7.4,17,24.6,29,.9,M); c.ln([(10.5,21),(21.5,21)],1.5,T); c.ln([(10.5,25),(18,25)],1.5,T)
def B_md5(c):
    c.rr(4,2,23,30,2.4,T); c.rr(6.5,4.5,20.5,27.5,1,P)
    for y in (9,13.5,18): c.ln([(9.5,y),(17.5,y)],1.7,T)
    c.el(23,23,8.6,N); c.el(23,23,7.2,G); c.ln([(19.6,23.2),(22,25.6),(26.4,20.4)],2.3,W)
def B_folder(c):
    c.rr(2,5,14,14,2,T); c.rr(2,8,30,27,2.2,T); c.rr(2,12.5,30,28,2.2,M); c.rr(6,16,17,17.8,.8,W)
def B_make(c):
    c.rr(4,2,23,30,2.4,T); c.rr(6.5,4.5,20.5,27.5,1,P)
    f=ImageFont.truetype('C:/Windows/Fonts/seguisb.ttf',int(12*K)); c.d.text((13.5*K,12*K),'#',font=f,fill=T,anchor='mm')
    c.el(23,23,8.6,N); c.el(23,23,7.2,G); c.ln([(19.4,23),(26.6,23)],2.3,W); c.ln([(23,19.4),(23,26.6)],2.3,W)
def B_gear(c): gear(c,16,16,14,10.4,4.8,T); c.arc(16,16,7.6,0,360,1.8,M)
def B_guide(c):
    c.rr(4,2.5,27.5,29.5,2.4,T); c.rr(8.5,2.5,10,29.5,0,M); c.rr(13,7,24,15,1,P); c.ln([(15.5,9.8),(21.5,9.8)],1.4,T); c.ln([(15.5,12.4),(19.5,12.4)],1.4,T); c.po([(19,20),(24,20),(24,32),(21.5,29),(19,32)],A)
def B_web(c):
    c.el(16,16,13.5,T)
    for r in (6.2,): c.d.ellipse([(16-r)*K,2.5*K,(16+r)*K,29.5*K],outline=P,width=int(1.7*K))
    c.ln([(3.6,11.4),(28.4,11.4)],1.7,P); c.ln([(3.6,20.6),(28.4,20.6)],1.7,P); c.ln([(16,3),(16,29)],1.7,P)
def b_(fn):
    c=C(32); fn(c); return c

def folderup(c):
    folder(c); c.el(11.7, 11.2, 4.7, N); c.ln([(11.7, 14.6), (11.7, 9.6)], 1.8, G); c.po([(8.2, 10.6), (15.2, 10.6), (11.7, 6.6)], G)
def folderopen(c):
    c.rr(1,2,7.5,7,1,T); c.rr(1,3.5,14,13.5,1.2,T); c.po([(3.6,7),(16,7),(13.6,14),(1,14)],M)
def find(c):
    c.el(6.6,6.6,5.6,T); c.el(6.6,6.6,3.6,P); c.ln([(11,11),(14.2,14.2)],2.6,T)
def untick(c):
    c.rr(1.5,1.5,14.5,14.5,2,T); c.rr(3.2,3.2,12.8,12.8,.8,P); c.ln([(5.4,8),(10.6,8)],1.7,T)

BIG = {'backup': B_start,
       'restore': B_restore,
       'cancel': B_cancel,
       'dismount': B_dismount,
       'drives': B_drive,
       'check': B_md5,
       'choose': B_folder,
       'checksums': B_make,
       'settings': B_gear,
       'guide': B_guide,
       'website': B_web}
SMALL = {'drive': drive1,
         'log': log,
         'undo': undo,
         'verify': verify,
         'addfolder': f_('plus'),
         'editfolder': f_('edit'),
         'removefolder': f_('minus'),
         'fromsettings': f_('gear'),
         'folders': folder,
         'history': hist,
         'again': again,
         'copyreport': copyrep,
         'savereport': saverep,
         'summary': summary,
         'files': files,
         'checklist': checklist,
         'explorer': explorer,
         'leaveout': leave,
         'excluded': exclude,
         'safety': safety,
         'encryption': lock,
         'addname': addname,
         'folderup': folderup,
         'folderopen': folderopen,
         'find': find,
         'untick': untick}

if __name__ == '__main__':
    for names, make, sizes in ((BIG, b_, BIG_SIZES), (SMALL, s_, SMALL_SIZES)):
        for name, fn in names.items():
            c = make(fn)
            images = [c.out(px) for px in sizes]
            images[-1].save(OUT / (name + '.ico'), sizes=[(px, px) for px in sizes], append_images=images[:-1],
                            bitmap_format='bmp')
    print('wrote', len(BIG) + len(SMALL), 'icons to', OUT)
