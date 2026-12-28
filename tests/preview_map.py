"""Render the expanded frame using captured Lua layout and a synthetic street map."""
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
import io, base64, random, math
S=2
def font(h,bold=False,serif=False):
    family="Serif" if serif else "Sans"
    return ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVu'+family+('-Bold' if bold else '')+'.ttf',int(h*S))
def illustration(w,h):
    img=Image.new("RGBA",(w,h),"#e5c181")
    d=ImageDraw.Draw(img)
    rng=random.Random(33)
    def pts(path): return [(round(x*w/520),round(y*h/312)) for x,y in path]
    def route(path,strokes):
        for width,color in strokes:
            d.line(pts(path),fill=color,width=round(width*S),joint='curve')
    for i in range(72):
        x,y=rng.randint(0,w),rng.randint(0,h)
        d.ellipse((x-45,y-26,x+44,y+27),fill=rng.choice(['#e6c286','#e4bd7b','#e6c586']))
    blocks=[(52,42,42,34),(181,52,54,30),(326,47,37,29),(438,58,47,39),(48,142,38,51),(180,164,45,41),(293,143,54,45),(419,170,59,39),(83,259,59,36),(223,258,41,38),(344,253,57,32),(486,272,42,51)]
    for x,y,a,b in blocks:
        for i in range(35):
            cx,cy=pts([(x+rng.uniform(-a,a),y+rng.uniform(-b,b))])[0]
            rad=rng.randint(3,10)*S
            angle=rng.choice([.2,.3,.4,-.23,-.33,1.22])
            shape=[(cx+int(rad*(p*math.cos(angle)-q*math.sin(angle))),cy+int(rad*(p*math.sin(angle)+q*math.cos(angle)))) for p,q in [(-1,-.58),(1,-.58),(1,.58),(-1,.58)]]
            d.polygon(shape,fill=rng.choice(['#bf8948','#ce9e5e','#d1a459','#cb8d3e','#d9af66']),outline='#966c3c',width=2)
    water=[(64,-20),(127,73),(118,109),(136,168),(105,187),(133,217),(241,196),(304,205),(392,264),(432,350)]
    bank=[(27,'#956f44'),(24,'#c7ae83'),(18,'#8e7757'),(15,'#8daca9'),(11,'#99b6ae')]
    route(water,bank)
    route([(127,73),(190,98),(256,83),(303,105),(352,91),(384,15),(382,-22)],bank)
    road=[(15,'#977348'),(12,'#d7c299'),(7,'#ebd3a3')]
    for path in [[(-5,99),(63,105),(130,135),(188,108),(249,156),(283,155),(363,143),(399,110),(533,99)],[(167,-20),(238,33),(249,75),(226,114),(249,156),(214,203),(163,262),(178,333)],[(344,-35),(322,66),(363,143),(333,218),(305,249),(287,344)],[(525,218),(425,234),(333,218),(268,238),(213,236),(163,262),(26,217),(-20,239)]]:
        route(path,road)
    for x,y in [(249,156),(363,143),(163,262),(333,218)]:
        cx,cy=pts([(x,y)])[0]
        d.ellipse([cx-19*S,cy-19*S,cx+19*S,cy+19*S],fill='#efd49f',outline='#966839',width=3)
    for x,y,t in [(267,184,'TRADE DISTRICT'),(440,64,'OLD TOWN'),(79,262,'MAGE QUARTER'),(213,32,'CATHEDRAL SQUARE')]:
        d.text(pts([(x,y)])[0],t,anchor='mm',font=font(13,False,True),fill='#674027',stroke_width=3,stroke_fill='#f5dba4')
    return img
def load():
    out={}
    for line in Path('layout.tsv').read_text().splitlines():
        p=line.split('\t')
        if len(p)!=17:continue
        state,id,parent,kind,layer,sub,x,y,w,h,value,r,g,b,a,size,align=p
        if id=='id':continue
        row=dict(id=id,parent=parent,kind=kind,layer=layer,sub=float(sub or 0),x=float(x),y=float(y),w=float(w),h=float(h),value=value,rgba=tuple(round(float(c)*255) for c in [r,g,b,a]),size=float(size or 0),align=align)
        out.setdefault(state,[]).append(row)
    return out
def render(rows):
    W,H=round(rows[0]['w']),round(rows[0]['h'])
    result=Image.new('RGBA',((W+24)*S,(H+24)*S),'#38302b')
    d=ImageDraw.Draw(result)
    ids={row['id']:row for row in rows}
    def box(row):return [round((row[k]+12)*S) for k in ['x','y']]+[round(row[k]*S) for k in ['w','h']]
    def z(row):
        return (0 if row['parent'] == rows[0]['id'] else 150) + {'BACKGROUND':0,'BORDER':1,'ARTWORK':2,'OVERLAY':3,'HIGHLIGHT':4}.get(row['layer'],2)*20+row['sub']
    mapped=False
    for row in sorted(rows,key=z):
        kind=row['kind'].lower()
        x,y,w,h=box(row)
        if w<1 or h<1:continue
        v=row['value']
        color=row['rgba']
        if kind=='texture':
            if v=='solid':
                tile=Image.new('RGBA',(w,h),color)
            elif v.isdecimal():
                if mapped or W==360:continue
                mapped=True
                x,y,w,h=box(ids[row['parent']])
                tile=illustration(w,h)
            elif v:
                asset=v.replace('\\','/').split('/')[-1].split('.')[0]
                path=Path('Wurk/Media')/(asset+'.tga')
                assert path.exists(),asset
                tile=Image.open(path).convert('RGBA').resize((w,h),Image.Resampling.LANCZOS)
                tile=Image.merge('RGBA',[ch.point(lambda p:p*c/255) for c,ch in zip(color,tile.split())])
            else:continue
            result.alpha_composite(tile,(x,y))
        if kind=='fontstring' and v:
            typ=font(row['size'],row['size']>=18)
            if d.textlength(v,font=typ)>w+S:
                print('Label width check',v,round(d.textlength(v,font=typ)/S),w/S)
                while len(v)>1 and d.textlength(v+'…',font=typ)>w:v=v[:-1]
                v+='…'
            align=row['align']
            off=0 if align=='LEFT' else w if align=='RIGHT' else w//2
            anchor='lm' if align=='LEFT' else 'rm' if align=='RIGHT' else 'mm'
            d.text((x+off,y+h//2),v,anchor=anchor,font=typ,fill=color)
    return result.convert('RGB')
layouts=load()
print("Rendered states",list(layouts))
for state in ['local','selected','no-art','order','stale','combat','colocated','recipes']:
    if state not in layouts: continue
    pic=render(layouts[state])
    pic.save('proof/'+state+'.png')
    if state in ['local','selected','recipes']:
        buff=io.BytesIO()
        pic.resize((pic.width//2,pic.height//2),Image.Resampling.LANCZOS).save(buff,format='JPEG',quality=84,optimize=True)
        s=base64.b64encode(buff.getvalue()).decode()
        for i in range(0,len(s),3500):print('PROOF_'+state+'='+s[i:i+3500])
