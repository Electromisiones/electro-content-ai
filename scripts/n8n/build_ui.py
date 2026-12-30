import json, sys, uuid, os
IPJS = "const ip = String(hd['cf-connecting-ip'] || hd['x-real-ip'] || String(hd['x-forwarded-for'] || '').split(',')[0]).trim().slice(0, 80) || 'desconocida';"
sys.path.insert(0,'/tmp/ops')
PG={"postgres":{"id":"78lXwy39TwF1Isz0","name":"Postgres ECAI"}}
WF='ECAI · E3 · D Interfaz de gestión'
HTML=open('/home/user/electro-content-ai/interfaz/panel.html').read()
assert '{{' not in HTML and not HTML.startswith('=')
def code(name,pos,js): return {"name":name,"type":"n8n-nodes-base.code","typeVersion":2,"position":pos,"parameters":{"jsCode":js}}
def pg(name,pos,q,rep): return {"name":name,"type":"n8n-nodes-base.postgres","typeVersion":2.5,"position":pos,"credentials":PG,"parameters":{"operation":"executeQuery","query":q,"options":{"queryReplacement":rep}}}
SEG=[{"name":"Cache-Control","value":"no-store"},{"name":"X-Content-Type-Options","value":"nosniff"},{"name":"Referrer-Policy","value":"no-referrer"},{"name":"X-Frame-Options","value":"DENY"}]
def regla(v): return {"conditions":{"options":{"caseSensitive":True,"leftValue":"","typeValidation":"strict","version":2},"conditions":[{"leftValue":"={{ $json.ruta }}","rightValue":v,"operator":{"type":"string","operation":"equals"}}],"combinator":"and"},"renameOutput":True,"outputKey":v}
ENTRADA = (r"""const b = ($json.body && typeof $json.body === 'object') ? $json.body : {}; const hd = $json.headers || {};
""" + os.environ.get("IPJS", IPJS) + r"""
// n8n aísla la página (sandbox) y el navegador manda Origin: null. Se acepta solo «null» o el propio dominio; cualquier otro sitio se rechaza.
const origenCrudo = String(hd['origin'] || '').slice(0, 200);
const origen = origenCrudo === 'null' ? 'https://ernst.app.n8n.cloud' : origenCrudo;
const token = String(hd['authorization'] || '').replace(/^Bearer\s+/i, '').slice(0, 200);
const csrf = String(hd['x-ecai-csrf'] || '').slice(0, 200);
const accion = String(b.accion || '').slice(0, 60);
const datos = (b.datos && typeof b.datos === 'object' && !Array.isArray(b.datos)) ? b.datos : {};
let ruta = accion === 'login' ? 'login' : accion === 'activar' ? 'activar' : accion === 'instruccion_interpretar' ? 'interpretar' : 'api';
if (!/^[a-z_]{3,60}$/.test(accion) || JSON.stringify(datos).length > 20000 || (ruta === 'interpretar' && String(datos.texto || '').length > 2000)) ruta = 'rechazo';
return [{ json: { ruta, accion, datos: JSON.stringify(datos), token, csrf, ip, origen, usuario: String(b.usuario || '').slice(0, 60), password: String(b.password || '').slice(0, 200), codigo: String(b.codigo || '').slice(0, 100) } }];""")
nodes=[
 {"name":"Página","type":"n8n-nodes-base.webhook","typeVersion":2,"position":[0,-200],"webhookId":str(uuid.uuid5(uuid.NAMESPACE_DNS,'ecai-panel-get')),
  "parameters":{"httpMethod":"GET","path":"ecai-panel","responseMode":"responseNode","options":{}}},
 {"name":"Servir página","type":"n8n-nodes-base.respondToWebhook","typeVersion":1.1,"position":[250,-200],
  "parameters":{"respondWith":"text","responseBody":HTML,"options":{"responseHeaders":{"entries":[{"name":"Content-Type","value":"text/html; charset=utf-8"},
   {"name":"Content-Security-Policy","value":"default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; connect-src 'self'; img-src 'self' data:; base-uri 'none'; form-action 'none'; frame-ancestors 'none'"}]+SEG}}}},
 {"name":"API","type":"n8n-nodes-base.webhook","typeVersion":2,"position":[0,100],"webhookId":str(uuid.uuid5(uuid.NAMESPACE_DNS,'ecai-panel-api')),
  "parameters":{"httpMethod":"POST","path":"ecai-panel/api","responseMode":"responseNode","options":{"allowedOrigins":"null"}}},
 code("Entrada",[200,100],ENTRADA),
 {"name":"Ruta","type":"n8n-nodes-base.switch","typeVersion":3.2,"position":[400,100],
  "parameters":{"rules":{"values":[regla('login'),regla('activar'),regla('interpretar'),regla('api')]},"options":{"fallbackOutput":"extra"}}},
 pg("Login",[650,-100],"SELECT ecai.ui_login($1, $2, $3, NULLIF($4, '')) AS salida","={{ [$json.usuario, $json.password, $json.ip, $json.origen] }}"),
 pg("Activar",[650,0],"SELECT ecai.ui_activar($1, $2, $3, $4, NULLIF($5, '')) AS salida","={{ [$json.usuario, $json.codigo, $json.password, $json.ip, $json.origen] }}"),
 pg("Preparar instrucción",[650,150],"SELECT x.r AS prep, CASE WHEN (x.r->>'ok')::boolean THEN ecai.ejecucion_iniciar('"+WF+"', $6, '{\"accion\": \"instruccion_interpretar\", \"modo\": \"prueba\"}'::jsonb) END AS e FROM (SELECT ecai.api($1, $2, 'instruccion_preparar', $3::jsonb, $4, NULLIF($5, '')) AS r) x",
   "={{ [$json.token, $json.csrf, $json.datos, $json.ip, $json.origen, $execution.id] }}"),
 {"name":"¿Preparada?","type":"n8n-nodes-base.if","typeVersion":2.2,"position":[850,150],
  "parameters":{"conditions":{"options":{"caseSensitive":True,"typeValidation":"loose","version":2},"combinator":"and",
   "conditions":[{"id":"p1","leftValue":"={{ $json.prep.ok }}","rightValue":True,"operator":{"type":"boolean","operation":"true","singleValue":True}}]},"looseTypeValidation":True,"options":{}}},
 code("Llamada intérprete",[1050,100],"const p = $json.prep.datos;\nreturn [{ json: { ejecucion_id: $json.e.ejecucion_id, workflow: '"+WF+"', componente: 'interprete.instruccion', prompt_clave: 'interprete.instruccion', respuesta_json: true, usar_temperatura: false,\n  variables: { hoy: p.hoy, texto: p.texto, catalogo: p.catalogo, restricciones: p.restricciones_inviolables }, instruccion_id: p.instruccion_id } }];"),
 {"name":"Interpretar","type":"n8n-nodes-base.executeWorkflow","typeVersion":1.2,"position":[1250,100],"onError":"continueRegularOutput",
  "parameters":{"source":"database","workflowId":{"__rl":True,"value":"jvtqwd8FDcZbW7R4","mode":"id"},"mode":"each","options":{"waitForSubWorkflow":True}}},
 pg("Guardar instrucción",[1450,100],"SELECT ecai.ui_instruccion_guardar($1::bigint, NULLIF($2, '')::jsonb, NULLIF($3, '')::numeric) AS salida, ecai.ejecucion_cerrar($4::uuid, '{}'::jsonb) AS cierre",
   "={{ [$('Llamada intérprete').first().json.instruccion_id, $json.datos ? JSON.stringify($json.datos) : '', String(($json.consumo || {}).costo_usd ?? ''), $('Llamada intérprete').first().json.ejecucion_id] }}"),
 code("Salida rechazada",[1050,250],"return [{ json: { salida: $json.prep } }];"),
 pg("Acción",[650,300],"SELECT ecai.api($1, $2, $3, $4::jsonb, $5, NULLIF($6, '')) AS salida","={{ [$json.token, $json.csrf, $json.accion, $json.datos, $json.ip, $json.origen] }}"),
 code("Solicitud inválida",[650,450],"return [{ json: { salida: { ok: false, codigo: 'solicitud', error: 'Solicitud inválida' } } }];"),
 {"name":"Responder","type":"n8n-nodes-base.respondToWebhook","typeVersion":1.1,"position":[1700,150],
  "parameters":{"respondWith":"json","responseBody":"={{ JSON.stringify($json.salida) }}","options":{"responseHeaders":{"entries":SEG}}}},
]
L=lambda b,i=0:{"node":b,"type":"main","index":i}
conn={"Página":{"main":[[L("Servir página")]]},"API":{"main":[[L("Entrada")]]},"Entrada":{"main":[[L("Ruta")]]},
 "Ruta":{"main":[[L("Login")],[L("Activar")],[L("Preparar instrucción")],[L("Acción")],[L("Solicitud inválida")]]},
 "Login":{"main":[[L("Responder")]]},"Activar":{"main":[[L("Responder")]]},"Acción":{"main":[[L("Responder")]]},"Solicitud inválida":{"main":[[L("Responder")]]},
 "Preparar instrucción":{"main":[[L("¿Preparada?")]]},"¿Preparada?":{"main":[[L("Llamada intérprete")],[L("Salida rechazada")]]},
 "Llamada intérprete":{"main":[[L("Interpretar")]]},"Interpretar":{"main":[[L("Guardar instrucción")]]},"Guardar instrucción":{"main":[[L("Responder")]]},"Salida rechazada":{"main":[[L("Responder")]]}}
w={"name":WF+" (prueba)","nodes":nodes,"connections":conn,"settings":{"executionOrder":"v1","timezone":"America/Argentina/Buenos_Aires","callerPolicy":"workflowsFromSameOwner",
   "errorWorkflow":"CMl1kUuUPqN0BQXU","saveDataSuccessExecution":"none","saveDataErrorExecution":"none","saveManualExecutions":False,"saveExecutionProgress":False}}
open('/home/user/electro-content-ai/n8n/workflows/e3_d_interfaz.json','w').write(json.dumps(w,ensure_ascii=False,indent=1))
import n8n
if sys.argv[1:]==['crear']:
    st,r=n8n.api('POST','/workflows',w); print(st, r.get('id') if isinstance(r,dict) else r)
elif sys.argv[1:2]==['put']:
    wid=sys.argv[2]; n8n.api('POST',f'/workflows/{wid}/deactivate')
    allowed={k:w['settings'][k] for k in w['settings']}
    st,r=n8n.api('PUT',f'/workflows/{wid}',{'name':w['name'],'nodes':w['nodes'],'connections':w['connections'],'settings':allowed}); print(st, str(r)[:300])
