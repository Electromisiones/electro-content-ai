import json,statistics as st,collections as C
R=json.load(open('metricas.json'))
K="id fe tipo env ent ap cl bajas quejas reb cat nsec formato ocasion mec canales linea perfil obj tc seg vig medios nmarcas nprod largo asunto ciclo alcance".split()
D=[dict(zip(K,r)) for r in R]
for x in D:
  e=x['ent'] or x['env']; x['ctr']=x['cl']/e if e else 0; x['bj']=x['bajas']/e if e else 0; x['or']=x['ap']/e if e else 0
  x['anio']=x['fe'][:4]; x['hora']=int(x['fe'][11:13]); x['dow']=x['fe'][-1]; x['fam']=(x['cat'] or 'nul').split('.')[0]
print('n',len(D),'fechas',D[0]['fe'],D[-1]['fe'])
print('tipos',C.Counter(x['tipo'] for x in D))
tot_e=sum(x['ent'] or 0 for x in D); print('entregados',tot_e,'clics',sum(x['cl'] for x in D),'bajas',sum(x['bajas'] for x in D),'quejas',sum(x['quejas'] for x in D))
def g(key,min_n=4):
  G=C.defaultdict(list)
  for x in D:
    k=x[key]; ks=k if isinstance(k,list) else [k]
    for kk in ks: G[kk].append(x)
  out=[]
  for k,v in G.items():
    if len(v)<min_n: continue
    out.append((k,len(v),round(st.median(y['ctr'] for y in v)*100,2),round(st.median(y['bj'] for y in v)*100,3),round(st.median(y['or'] for y in v)*100,1), round(sum(y['ent'] or 0 for y in v)/len(v))))
  out.sort(key=lambda o:-o[2])
  print('\n==',key,'(n, CTR mediana %, bajas mediana %, apertura mediana %, entregados prom)')
  for o in out: print(' ',o)
for k in ['anio','tipo','fam','cat','formato','ocasion','mec','canales','linea','obj','tc','seg','vig','medios','hora','dow','alcance','ciclo']: g(k)
print('\nmediana global ctr',round(st.median(x['ctr'] for x in D)*100,2),'bajas',round(st.median(x['bj'] for x in D)*100,3),'apert',round(st.median(x['or'] for x in D)*100,1))
# by year size
for a in sorted(set(x['anio'] for x in D)):
  v=[x for x in D if x['anio']==a]; print(a,len(v),'entregados med',st.median(x['ent'] or 0 for x in v))
# top/bottom ctr
S=sorted(D,key=lambda x:-x['ctr'])
print('\nTOP'); [print(' ',x['fe'][:10],round(x['ctr']*100,2),x['ent'],x['cat'],x['formato'],(x['asunto'] or '')[:70]) for x in S[:12]]
print('BOTTOM'); [print(' ',x['fe'][:10],round(x['ctr']*100,2),x['ent'],x['cat'],x['formato'],(x['asunto'] or '')[:70]) for x in S[-8:]]
SB=sorted(D,key=lambda x:-x['bj'])
print('MAS BAJAS'); [print(' ',x['fe'][:10],round(x['bj']*100,2),x['ent'],x['cat'],(x['asunto'] or '')[:70]) for x in SB[:8]]
# desconocidos share
for f in ['cat','formato','ocasion','linea']:
  print(f,'desconocido',sum(1 for x in D if (x[f] or '').startswith('desconocido')),'/',len(D))
print('perfil desconocido',sum(1 for x in D if x['perfil']==['desconocido']))
print('obj',C.Counter(x['obj'] for x in D)); print('fam',C.Counter(x['fam'] for x in D))
print('sin clasificar',sum(1 for x in D if not x['cat']))
print('texto corto <200',sum(1 for x in D if x['largo']<200))
print('freq por mes', sorted(C.Counter(x['fe'][:7] for x in D).items()))
print('\n\n######## SOLO envios >= 5000 entregados')
D[:]=[x for x in D if (x['ent'] or 0)>=5000]
print('n',len(D))
for k in ['anio','fam','cat','formato','ocasion','mec','canales','linea','obj','tc','seg','vig','medios','hora','dow','alcance']: g(k,3)
print('mediana global ctr',round(st.median(x['ctr'] for x in D)*100,2),'bajas',round(st.median(x['bj'] for x in D)*100,3))
# within-year relative ctr (ctr / median of year)
med={a:st.median(x['ctr'] for x in D if x['anio']==a) for a in set(x['anio'] for x in D)}
medb={a:st.median(x['bj'] for x in D if x['anio']==a) for a in set(x['anio'] for x in D)}
for x in D: x['rctr']=x['ctr']/med[x['anio']]; x['rbj']=x['bj']/medb[x['anio']] if medb[x['anio']] else 0
def gr(key,min_n=4):
  G=C.defaultdict(list)
  for x in D:
    k=x[key]; ks=k if isinstance(k,list) else [k]
    for kk in ks: G[kk].append(x)
  out=sorted([(k,len(v),round(st.median(y['rctr'] for y in v),2),round(st.median(y['rbj'] for y in v),2)) for k,v in G.items() if len(v)>=min_n],key=lambda o:-o[2])
  print('\n== relativo al año',key,'(n, CTR/mediana año, bajas/mediana año)'); [print(' ',o) for o in out]
for k in ['fam','formato','ocasion','mec','canales','obj','seg','vig','medios','hora','dow','nsec']: gr(k)
import itertools
print('correl tamaño-ctr (spearman aprox)')
def rk(a):
  s=sorted(range(len(a)),key=lambda i:a[i]); r=[0]*len(a)
  for i,j in enumerate(s): r[j]=i
  return r
def sp(a,b):
  ra,rb=rk(a),rk(b); n=len(a); return 1-6*sum((x-y)**2 for x,y in zip(ra,rb))/(n*(n*n-1))
print('ent vs ctr',round(sp([x['ent'] for x in D],[x['ctr'] for x in D]),2))
print('nprod vs ctr',round(sp([x['nprod'] for x in D],[x['ctr'] for x in D]),2))
print('apert vs ctr',round(sp([x['or'] for x in D],[x['ctr'] for x in D]),2))
print('ctr vs bajas',round(sp([x['bj'] for x in D],[x['ctr'] for x in D]),2))
print('BOTTOM'); [print(' ',x['fe'][:10],round(x['ctr']*100,2),x['ent'],x['cat'],x['formato'],(x['asunto'] or '')[:60]) for x in sorted(D,key=lambda x:x['ctr'])[:8]]
print('evento/educ',[(x['fe'][:10],round(x['ctr']*100,2),x['ent'],(x['asunto'] or '')[:50]) for x in D if x['obj']=='educacion' or x['tc']=='evento'])
