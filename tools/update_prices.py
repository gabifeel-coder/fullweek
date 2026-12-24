#!/usr/bin/env python3
"""FullWeek: daily price update from KZP open data (kolkostruva.bg).
Usage: python3 -I update_prices.py OUT_DIR
Writes OUT_DIR/kzp-prices.js and OUT_DIR/kzp-stores.json from the newest archive."""
import csv,glob,re,json,sys,os,statistics as st,collections,html,io,zipfile,tempfile,urllib.request
OUT=sys.argv[1]; os.makedirs(OUT,exist_ok=True)
UA={'User-Agent':'Mozilla/5.0 (price-update)'}
def get(u): return urllib.request.urlopen(urllib.request.Request(u,headers=UA),timeout=600).read()
od=get('https://kolkostruva.bg/opendata').decode('utf-8','replace')
dates=sorted(set(re.findall(r'/opendata_files/(\d{4}-\d{2}-\d{2})\.zip',od)))
if not dates: sys.exit('no archives listed')
DATE=dates[-1]
D=tempfile.mkdtemp(prefix='kzp-')
zipfile.ZipFile(io.BytesIO(get('https://kolkostruva.bg/opendata_files/%s.zip'%DATE))).extractall(D)
home=get('https://kolkostruva.bg/').decode('utf-8','replace')
import csv,glob,re,json,sys,statistics as st,collections,os
CHAINS={'Lidl':['Лидл*'],'Kaufland':['Кауфланд*'],'Billa':['Билла*'],'Fantastico':['ФАНТАСТИКО*'],'T Market':['T Market*'],
 'CBA':['Бурлекс*'],'Минимарт':['МИНИМАРТ*'],'Жизел':['ЖИЗЕЛ*'],'Богат беден':['БОГАТ*']}
# id: (categories, include regex, exclude regex, unit, our pack, mode) mode: 'pack' parse size; 'kg' always per kg; 'auto' size or per kg
M={
 'pf':(['16'],r'пил','пуе|пуйк|марин|шиш','g',500,'auto'),
 'pb':(['17'],r'бут|подбедр','марин|пуе','g',1000,'auto'),
 'ps':(['18'],r'плешк','марин','g',500,'auto'),
 'km':(['25'],r'кайма','','g',500,'auto'),
 'bk':(['27'],r'бекон','','g',200,'pack'),
 'sh':(['27'],r'шунка','','g',150,'pack'),
 'ml':(['6'],r'мляко','','ml',1000,'pack1l'),
 'ky':(['7'],r'кисело','гръцк|козе|овче|биволск|без лактоза','g',400,'pack'),
 'sr':(['8','9'],r'сирене','козе|овче|биволск|гръцк','g',400,'cheese'),
 'kk':(['10','11'],r'кашкав|к-вал','овче|биволск|козе|пушен|тост|пица|ролe|роле|слайс|гюбек','g',300,'packkg'),
 'ma':(['12'],r'масло','смес|растит|сол|био','g',125,'pack'),
 'ya':(['31','32'],r'яйц','пъдпъд','pc',10,'eggs'),
 'kt':(['61'],r'картоф','сладк|батат|бейби|мини','g',1000,'kg'),
 'sw':(['61'],r'сладк|батат','','g',1000,'kg'),
 'lk':(['55'],r'лук','червен|зелен|шалот|пресен','g',1000,'kg'),
 'mr':(['56'],r'морков','бейби|био','g',1000,'kg'),
 'dm':(['54'],r'домат','чери|био|коктейл|консерв|сушен','g',1000,'kg'),
 'zl':(['57'],r'зеле','червен|китайск|кисел','g',1000,'kg'),
 'kr':(['58'],r'кра?ставиц','корнишон|био','g',1000,'kg'),
 'ch':(['59'],r'чесън','','g',100,'kg'),
 'gb':(['60'],r'гъб|печурк','','g',400,'kg'),
 'ja':(['53'],r'ябълк','био','g',1000,'kg'),
 'bn':(['52'],r'банан','био','g',1000,'kg'),
 'lm':(['50'],r'лимон','','lemon',1,'kg'),
 'hl':(['1','2','4'],r'хляб','','g',650,'pack'),
 'bra':(['40'],r'брашно','кекс|пълноз|ръжен|оризов|царевич','g',1000,'pack1k'),
 'sg':(['37'],r'спагет','пълноз|без глут','g',500,'pack'),
 'mk':(['36'],r'макарон|пене','пълноз|без глут|детск','g',500,'pack'),
 'ko':(['5'],r'кори','','g',400,'pack'),
 'ri':(['35'],r'ориз','арборио|басмати|жасмин|див|кафяв|интегр','g',1000,'pack'),
 'ls':(['34'],r'леща','','g',500,'pack'),
 'bo':(['33'],r'боб','','g',500,'pack'),
 'ts':(['48'],r'пюре|пасира|passata','','g',500,'pack'),
 'kd':(['48'],r'нарязан|кубч|белени','','g',400,'pack'),
 'kb':(['46'],r'червен|кидни','чили','g',400,'pack'),
 'gr':(['47'],r'грах','морков','g',450,'pack'),
 'ol':(['42'],r'слънчоглед','олеин','ml',1000,'pack1l'),
 'sl':(['39'],r'сол','морск|хималай','g',1000,'pack1k'),
 'zh':(['38'],r'захар','кафяв|пудра|тръст','g',1000,'pack1k'),
 'ox':(['44'],r'оцет','','ml',500,'pack'),
 'sk':(['29','30'],r'скумри','пушен|филе|консерв','g',1000,'auto'),
 'pa':(['29','30'],r'пъстърв','пушен|сьомг|филе','g',500,'auto'),
 'iz':(['13','14'],r'извара','','g',500,'packkg'),
 'kv':(['26'],r'кренвирш','пилешк|пуешк','g',400,'auto'),
 'lt':(['49'],r'лютениц','','g',260,'pack'),
 'ez':(['62'],r'маслин','','g',170,'kg'),
 'hk':(['29','30'],r'хек','пушен|пане|хапк|пюре','g',500,'auto'),
 'fd':(['36'],r'фиде','','g',250,'pack'),
 'lz':(['36','37'],r'лазаня','','g',250,'pack'),
 'zt':(['43'],r'зехтин|маслин','помас|спрей|рапич|смес|олио','ml',500,'pack'),
 'tl':(['24'],r'тел','кайм|шол|кокал|черен дроб|език','g',500,'auto'),
 'vb':(['75'],r'вино|бяло|совиньон|шардоне|мискет|траминер',r'червен|розе|пенлив|\d\s*[хx]','ml',750,'pack'),
 'vc':(['76'],r'вино|червено|мерло|каберне|мавруд|сира|пино',r'бяло|розе|пенлив|\d\s*[хx]','ml',750,'pack'),
 # Напитки и сладко (извън менюто, по желание в списъка)
 'xsh':(['69'],r'шоколад',r'кроасан|бонбон|яйц|десерт|kinder|киндер|\d+\s*бр|крем|пръчк|дражет|вафл|бар(?![а-я])|топки|лукчета','g',100,'pack'),
 'xbi':(['66'],r'бисквит','бебе|детск|солен','g',200,'pack'),
 'xkr':(['67'],r'кроасан','','g',70,'pack'),
 'xkf':(['70'],r'кафе',r'капсул|зърна|разтвор|3\s*в\s*1|дози|пад|инстант','g',250,'pack'),
 'xch':(['72'],r'чай','','g',30,'small'),
 'xvd':(['73'],r'вода',r'\d\s*[xх]|кърп|газ','ml',1500,'pack'),
}
num=r'(\d+(?:[.,]\d+)?)'
def size(name):
    n=re.sub(r'(ОНТ|OHT|ОHT)\s*\d+\s*(г|гр|g)?','',name,flags=re.I)
    n=re.sub(r'\d+\s*[хx]\s*\d+\s*(г|гр|g)\b','',n,flags=re.I) if re.search(r'\d+\s*[хx]\s*\d+\s*(г|гр)',n,re.I) else n
    m=re.search(num+r'\s*(кг|kg)(?![а-я])',n,re.I)
    if m: return float(m.group(1).replace(',','.'))*1000
    m=re.search(num+r'\s*(гр|г|g|gr)(?![а-я])',n,re.I)
    if m: return float(m.group(1).replace(',','.'))
    m=re.search(num+r'\s*(мл|ml)(?![а-я])',n,re.I)
    if m: return float(m.group(1).replace(',','.'))
    m=re.search(num+r'\s*(л|l)(?![а-яa-z])',n,re.I)
    if m: return float(m.group(1).replace(',','.'))*1000
    m=re.search(r'\b0[.,](\d{3})\b',n)
    if m: return float('0.'+m.group(1))*1000
    return None
def perkg(name): return bool(re.search(r'(^|[^а-я])кг|за 1?кг|на кг|/кг|kg',name,re.I))
def unit_price(mode,name,price,pack,cat):
    # returns price for OUR pack
    if mode=='eggs':
        m=re.search(r'[МMLЛ]\s*(\d{1,2})\b',name) or re.search(r'(\d{1,2})\s*бр',name,re.I)
        if not m: return None
        k=int(m.group(1)); 
        if k not in(4,6,10,12,15,20,30): return None
        return price/k*pack
    if mode=='kg':
        s=size(name)
        if s and s<1000 and not perkg(name): return price/s*1000*(0.15 if pack==1 else pack/1000)
        return price*(0.15 if pack==1 else pack/1000)
    if mode=='cheese':
        if cat=='8': return price*pack/1000
        s=size(name)
        if not s: return None
        return price/s*pack
    if mode=='small':
        s=size(name)
        return price/s*pack if s and s>=10 else None
    if mode=='packkg':
        s=size(name)
        if perkg(name) and (not s or s>=1000): return price*pack/1000
        return price/s*pack if s and s>=50 else None
    s=size(name)
    if mode in('auto',) and (not s or s>=1000 and perkg(name)) :
        if perkg(name) or not s: return price*pack/1000
    if not s:
        if mode in('pack1l','pack1k'): s=1000
        else: return None
    if s<50: return None
    return price/s*pack
def load(chain):
    rows=[]
    for p in CHAINS[chain]:
        for f in glob.glob(os.path.join(D,p)):
            r=csv.reader(open(f,encoding='utf-8-sig')); next(r)
            rows+=list(r)
    return rows

base={"vc": 5.0, "zt": 5.5, "tl": 7.0, "vb": 4.0, "pf": 4.25, "pb": 4.6, "ps": 3.6, "km": 3.78, "bk": 2.6, "sh": 1.7, "ml": 1.22, "ky": 0.85, "sr": 4.59, "kk": 3.9, "ma": 1.9, "ya": 2.8, "kt": 1.1, "sw": 2.6, "lk": 0.66, "mr": 0.59, "dm": 1.69, "zl": 0.95, "kr": 2.19, "ch": 0.9, "gb": 2.6, "ja": 1.7, "bn": 2.0, "lm": 0.45, "hl": 0.64, "bra": 0.55, "sg": 0.61, "mk": 1.2, "ko": 1.8, "ri": 0.99, "ls": 1.39, "bo": 2.2, "ts": 1.4, "kd": 0.81, "kb": 1.3, "gr": 1.8, "ol": 1.42, "sl": 0.55, "zh": 0.58, "ox": 0.9, "ez": 1.8, "sk": 4.5, "pa": 4.6, "iz": 1.9, "kv": 2.4, "lt": 1.8, "hk": 3.8, "fd": 0.8, "lz": 1.5, "xsh": 1.6, "xbi": 1.1, "xkr": 0.6, "xkf": 3.5, "xch": 1.4, "xvd": 0.55}
def pick(c):
    c.sort(); v=[x[0] for x in c]
    q=v[int(len(v)*0.25)] if len(v)>=4 else v[0] if len(v)<=2 else st.median(v)
    return min(c,key=lambda x:abs(x[0]-q))
def cands(rows,id):
    cats,inc,exc,u,pack,mode=M[id]; c=[]
    for r in rows:
        if r[4] not in cats or not re.search(inc,r[2],re.I) or (exc and re.search(exc,r[2],re.I)): continue
        try: p=float(r[5].replace(',','.'))
        except: continue
        if p<=0: continue
        up=unit_price(mode,r[2],p,pack,r[4])
        if up is None or not(0.35*base[id]<=up<=3*base[id]): continue
        c.append((up,r[2].strip(),p))
    return c
towns={}
for m in re.finditer(r'<label for="place-(\d+)">\s*<span>([^<]+)</span>\s*<span>\s*Община\s+([^<]+?)\s*</span>\s*<span>\s*Област\s+([^<]+?)\s*</span>',home):
    towns[m.group(1).zfill(5)]=[html.unescape(m.group(2).strip()),html.unescape(m.group(4).strip())]
SP={};NS={};chains={};names=[];nidx={};used=set();BR={}
def ni(n):
    if n not in nidx: nidx[n]=len(names); names.append(n)
    return nidx[n]
for ch in CHAINS:
    rows=load(ch)
    if not rows: continue
    for r in rows: r[0]=r[0].strip().zfill(5); r[1]=r[1].strip()
    # chain level: per product median over stores
    prod=collections.defaultdict(list)
    for r in rows:
        try: prod[(r[4],r[2].strip())].append(float(r[5].replace(',','.')))
        except: pass
    agg=[['', '', k[1], '', k[0], str(st.median(v))] for k,v in prod.items()]
    SP[ch]={}
    for id in M:
        c=cands(agg,id)
        if c: pk=pick(c); SP[ch][id]=[round(pk[0],2),pk[1][:60]]
    # Всички марки на продукта във веригата: [цена за нашата опаковка, име, цена на рафта], от най-евтината.
    BR[ch]={}
    for id in M:
        seen=set(); l=[]
        for up,nm,shelf in sorted(cands(agg,id)):
            nm=nm[:60]
            if nm in seen: continue
            seen.add(nm); l.append([round(up,2),nm,round(shelf,2)])
        if len(l)>1: BR[ch][id]=l[:40]
    by=collections.defaultdict(list)
    for r in rows: by[(r[0],r[1])].append(r)
    NS[ch]=len(by); lst=[]
    for (tc,sn),rs in sorted(by.items(),key=lambda x:x[0][1]):
        pr={}
        for id in M:
            c=cands(rs,id)
            if c: pk=pick(c); pr[id]=[round(pk[0],2),ni(pk[1][:60]),pk[2]]
        if pr: lst.append([sn[:70],tc,pr]); used.add(tc)
    chains[ch]=lst
if sum(len(v) for v in SP.values())<150: sys.exit('too few prices matched, not publishing')
ids=sorted({i for c in SP.values() for i in c})
DEF={i:round(st.median([SP[c][i][0] for c in SP if i in SP[c]]),2) for i in ids}
o={'date':DATE,'source':'КЗП „Колко струва“, отворени данни '+DATE,'stores':NS,'def':DEF,'prices':SP}
open(os.path.join(OUT,'kzp-prices.js'),'w').write('// Цени от отворените данни на КЗП „Колко струва“ (kolkostruva.bg) за '+DATE+'.\n// За всяка верига: медиана на редовната цена във всички обекти в страната, превърната към опаковката в приложението.\nwindow.FW_KZP = '+json.dumps(o,ensure_ascii=False,separators=(',',':'))+';\n')
json.dump({'date':DATE,'towns':{t:towns.get(t,[t,'']) for t in used},'names':names,'chains':chains},open(os.path.join(OUT,'kzp-stores.json'),'w'),ensure_ascii=False,separators=(',',':'))
SLUG={'Lidl':'lidl','Kaufland':'kaufland','Billa':'billa','Fantastico':'fantastico','T Market':'tmarket','CBA':'cba','Минимарт':'minimart','Жизел':'zhizel','Богат беден':'bogat'}
os.makedirs(os.path.join(OUT,'kzp-brands'),exist_ok=True)
for ch in BR:
    json.dump({'date':DATE,'chain':ch,'items':BR[ch]},open(os.path.join(OUT,'kzp-brands',SLUG[ch]+'.json'),'w'),ensure_ascii=False,separators=(',',':'))
print(json.dumps({'date':DATE,'chains':{c:len(SP[c]) for c in SP},'stores':sum(len(v) for v in chains.values())}))
