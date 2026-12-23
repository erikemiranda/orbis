"""Produce reproducible installer bitmaps from the actual product logos."""
import argparse
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
ROOT = Path(__file__).resolve().parents[3]
HERE = Path(__file__).resolve().parent
ASSETS = ROOT / 'ruby-desktop' / 'assets'
OUT = HERE / 'brand'
OUT.mkdir(exist_ok=True)
FONT = ASSETS / 'JetBrainsMono-Regular.ttf'
PLEX = ASSETS / 'fonts' / 'IBMPlexSans-Regular.ttf'
PLEX_BOLD = ASSETS / 'fonts' / 'IBMPlexSans-SemiBold.ttf'
BRANDS = {
 'Mirandesk': ('#080808','#141414','#f5f5f5','#909090','#303030','ERIKE MIRANDA','STUDIO'),
 'Orbis': ('#f2f4f7','#edeff2','#ad864c','#59636b','#d4d8dc','WORKSPACE','LOCAL')
}
def render(name, variant, dims):
    bg,panel,accent,muted,line,subtitle,subline=BRANDS[name]
    scale=3; w,h=dims; canvas=Image.new('RGB',(w*scale,h*scale),bg); d=ImageDraw.Draw(canvas)
    def box(coords, color): d.rectangle(tuple(int(v*scale) for v in coords),fill=color)
    def ln(coords, color, width=1): d.line(tuple(int(v*scale) for v in coords),fill=color,width=scale*width)
    def txt(x,y,value,size,color,bold=False):
        face=(PLEX_BOLD if bold else PLEX) if name=='Orbis' else FONT
        d.text((x*scale,y*scale),value,font=ImageFont.truetype(str(face),size*scale),fill=color)
    def logo(x,y,size):
        im=Image.open(ASSETS/(name.lower()+'-logo.png')).convert('RGBA'); bbox=im.getbbox(); im=im.crop(bbox);im.thumbnail((size*scale,size*scale),Image.Resampling.LANCZOS); canvas.paste(im,(int((x+(size-im.width/scale)/2)*scale),int((y+(size-im.height/scale)/2)*scale)),im)
    if name=='Orbis':
        ink='#282f35';warm='#765727'
        if variant=='wizard':
            box((0,0,w-1,4),accent);ln((w-1,0,w-1,h),line)
            txt(14,17,'01 / WINDOWS',10,warm,True);ln((14,36,w-15,36),line)
            box((14,61,w-15,167),panel);logo(42,74,80)
            txt(14,181,name,24,ink,True);txt(14,215,subtitle,10,muted);txt(14,230,subline,10,muted)
            ln((14,h-57,w-15,h-57),line);txt(14,h-44,'NATIVE EDITION',10,warm,True);txt(14,h-27,'SETUP / WINDOWS',9,muted)
        else:
            box((0,0,w-1,3),accent);box((90,4,w-1,h-1),panel);logo(99,10,37);txt(9,14,name,14,ink,True);txt(9,34,'SETUP',9,warm,True)
    elif variant=='wizard':
        box((0,0,w-1,4),accent);ln((w-1,0,w-1,h),line)
        txt(14,17,'01 / WINDOWS',10,muted);ln((14,36,w-15,36),line)
        logo(42,78,80);txt(14,182,name,19,accent);txt(14,211,subtitle,9,muted);txt(14,226,subline,9,muted)
        ln((14,h-57,w-15,h-57),line);txt(14,h-44,'NATIVE EDITION',9,accent);txt(14,h-27,'SETUP / 02.00',9,muted)
    else:
        box((0,0,w-1,3),accent);logo(90,10,37);txt(9,17,name,11,accent);txt(9,32,'SETUP',8,muted)
    canvas.resize(dims,Image.Resampling.LANCZOS).save(OUT/f'{name.lower()}-{variant}.bmp')
if __name__=='__main__':
    parser=argparse.ArgumentParser();parser.add_argument('--product',choices=tuple(BRANDS))
    args=parser.parse_args()
    for name in ([args.product] if args.product else BRANDS):
        render(name,'wizard',(164,314));render(name,'header',(150,57))
