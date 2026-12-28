"""Reference-space, masked RGB comparison. Rectangles in 402 x 874 points."""
from pathlib import Path
from PIL import Image, ImageCms
import numpy as np
import argparse, io, json

# Never compare the system status area, history labels, prompt or message text.
NAV = {"menu": [22,72,52,95], "actions":[291,73,378,95]}
BAR = {"plus":[23,748,63,790],"mic":[338,748,379,790],
       "barTop":[44,741,355,753],"tabs":[73,802,328,851]}
LAYOUTS = {
    "history": {**NAV, **BAR, "jump":[178,689,224,737]},
    "quote": {**NAV, **BAR,"bubbleTop":[122,434,387,451],
              "bubbleRight":[372,452,389,501],"bubbleBottom":[124,500,386,515]},
    "drawer":{"primaryIcons":[25,92,59,242],"new":[34,783,145,839],"tools":[247,780,368,841]},
    "effort":{**NAV,"effortBar":[25,427,376,501]},
    "emptyDark":{"menu":[22,72,52,95],"wave":[347,72,383,96],**BAR},
    "focusDark":{**NAV,"plus":[19,449,51,484],"mic":[347,447,382,484],
                 "model":[59,451,195,484],"barTop":[28,389,376,405]}
}

def read(path):
    im=Image.open(path)
    profile=im.info.get('icc_profile')
    im=im.convert('RGB')
    if profile:
        im=ImageCms.profileToProfile(im,ImageCms.ImageCmsProfile(io.BytesIO(profile)),
                                    ImageCms.createProfile('sRGB'),outputMode='RGB')
    return im

def features(a):
    bg=np.median(a.reshape(-1,3),axis=0)
    mask=np.max(abs(a-bg),axis=2)>48
    y,x=np.where(mask)
    result={'background':bg.astype(int).tolist()}
    if len(x)>8:
        result.update(box=[int(x.min()),int(y.min()),int(x.max()+1),int(y.max()+1)],
                      ink=np.median(a[mask],axis=0).astype(int).tolist())
    return result

def bubble(a,scale):
    # Broad color segmentation captures the whole bubble even with different text.
    r,g,b=a.transpose(2,0,1)
    blue=(b-r>12)&(b>240)&(r>195)&(g>r+5)
    blue[:round(135*scale)]=False
    blue[round(730*scale):]=False
    rows=np.flatnonzero(np.diff(np.r_[0,blue.sum(1)>scale*60,0])).reshape(-1,2)
    valid=[(u,v) for u,v in rows if v-u>scale*22]
    if not valid: return None
    u,v=valid[-1]
    xx=np.where(blue[u:v].sum(0)>scale*4)[0]
    if not len(xx): return None
    return (np.array([xx.min(),u,xx.max()+1-xx.min(),v-u])/scale).round(2)

def compare(ref,actual,layout,out):
    out.mkdir(parents=True,exist_ok=True)
    r,b=read(ref),read(actual)
    if r.size!=b.size:
        raise ValueError(f'Pixel size mismatch {r.size} vs {b.size}. Select a matching simulator.')
    w,h=r.size
    if abs(w/h-402/874)>.001: raise ValueError('Wrong aspect ratio')
    sx,sy=w/402,h/874
    A,B=[np.asarray(im,dtype=np.float32) for im in (r,b)]
    err=np.abs(A-B)
    mask=np.zeros((h,w),bool)
    regions={}
    tips=[]
    for key,box in LAYOUTS[layout].items():
        x,y,u,v=[round(p*s) for p,s in zip(box,[sx,sy,sx,sy])]
        mask[y:v,x:u]=True
        ra,rb=[features(m[y:v,x:u]) for m in (A,B)]
        delta=np.array(rb['background'])-ra['background']
        info=dict(rect_pt=box,reference=ra,actual=rb,background_delta=delta.tolist(),
                  mae=round(float(err[y:v,x:u].mean()),3))
        if np.max(abs(delta))>4:
            tips.append(f"{key} 背景改向 sRGB {ra['background']}，检查材质和明暗模式")
        if 'box' in ra and 'box' in rb:
            def geom(m):
                l,t,r,b=m['box']
                return np.array([x+l,y+t,r-l,b-t])/np.array([sx,sy,sx,sy])
            d=geom(rb)-geom(ra)
            info['xywh_delta_pt']=d.round(2).tolist()
            info['ref_xywh_pt']=geom(ra).round(2).tolist()
            if abs(d).max()>1:
                tips.append(f"{key} 建议调整 x/y/宽/高 {(-d).round(1).tolist()} pt，先核对图形边缘")
        elif ('box' in ra)!=('box' in rb):
            tips.append(f'{key} 一侧未检出轮廓，检查显示状态或偏移出界')
        regions[key]=info
    if layout=='quote':
        refbox,actbox=[bubble(a,sx) for a in (A,B)]
        if refbox is not None and actbox is not None:
            d=actbox-refbox
            regions['bubble']={'ref_xywh_pt':refbox.tolist(),'actual_xywh_pt':actbox.tolist(),
                               'xywh_delta_pt':d.round(2).tolist()}
            if abs(d).max()>1:
                tips.append(f"气泡 x/y/宽/高建议调整 {(-d).round(1).tolist()} pt，先检查滚动落点和正文换行")
        else: tips.append('未定位浅蓝气泡，请核对引用会话和主题')
    gaps={}
    for left,right in [('menu','actions'),('plus','mic'),('new','tools')]:
        if not all('xywh_delta_pt' in regions.get(k,{}) for k in [left,right]): continue
        l,r=[regions[k]['xywh_delta_pt'] for k in [left,right]]
        gaps[left+'-'+right]=round(r[0]-l[0]-l[2],2)
    report=dict(layout=layout,pixelSize=[w,h],coverage=float(mask.mean()),mae=float(err[mask].mean()),
                regions=regions,gap_delta_pt=gaps,suggestions=tips)
    (out/'report.json').write_text(json.dumps(report,ensure_ascii=False,indent=2))
    heat=np.zeros_like(A,dtype=np.uint8)
    heat[:,:,0]=np.clip(err.max(axis=2)*4,0,255)
    heat[:,:,1]=np.clip(err.mean(axis=2)*1.3,0,255)
    heat[~mask]=0
    Image.fromarray(heat).save(out/'heat.png')
    overlay=(A+B)*.5
    overlay[~mask]=40
    Image.fromarray(overlay.astype('uint8')).save(out/'overlay.png')
    return report

if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('layout',choices=LAYOUTS)
    p.add_argument('reference',type=Path)
    p.add_argument('actual',type=Path)
    p.add_argument('out',type=Path)
    a=p.parse_args()
    print(compare(a.reference,a.actual,a.layout,a.out)['mae'])
