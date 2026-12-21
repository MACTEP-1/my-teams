# My Teams icon: three plain club-style shields on a football pitch.
# Original artwork, invented colors, no real club's crest.
import cairocffi as C, math, sys
def col(c,x): c.set_source_rgb((x>>16&255)/255,(x>>8&255)/255,(x&255)/255)
def shield(c,x,y,s,a,b):
    def path():
        c.new_path(); c.move_to(x-s*.5,y-s*.55); c.line_to(x+s*.5,y-s*.55); c.line_to(x+s*.5,y+s*.05)
        c.curve_to(x+s*.5,y+s*.4,x+s*.2,y+s*.58,x,y+s*.68); c.curve_to(x-s*.2,y+s*.58,x-s*.5,y+s*.4,x-s*.5,y+s*.05); c.close_path()
    c.save(); path(); c.clip(); col(c,a); c.paint(); col(c,b); c.rectangle(x,y-s,s,s*2); c.fill(); c.restore()
    path(); col(c,0xffffff); c.set_line_width(s*.09); c.stroke()
def draw(n,out,round_=True):
    sf=C.ImageSurface(C.FORMAT_ARGB32,n,n); c=C.Context(sf); c.scale(n,n)
    if round_: c.arc(.5,.5,.5,0,2*math.pi); c.clip()
    for i in range(6): col(c,0x14532d if i%2 else 0x176b38); c.rectangle(0,i/6,1,1/6+.01); c.fill()
    c.set_source_rgba(1,1,1,.35); c.set_line_width(.018); c.move_to(0,.5); c.line_to(1,.5); c.stroke(); c.new_path(); c.arc(.5,.5,.3,0,2*math.pi); c.stroke()
    shield(c,.265,.52,.27,0xf2b233,0x2b2b2b); shield(c,.735,.52,.27,0x6d4bd0,0xd9ccff); shield(c,.5,.47,.37,0x12a5a0,0x0b4f6c)
    sf.write_to_png(out)
draw(70,"resources/drawables/launcher_icon.png"); draw(500,"/home/claude/goal15/mt_cover.png",False)
