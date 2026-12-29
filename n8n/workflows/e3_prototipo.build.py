import json, sys
sys.path.insert(0,'/tmp/ops')
PG={"postgres":{"id":"78lXwy39TwF1Isz0","name":"Postgres ECAI"}}
WF='ECAI · E3 · Prototipo investigación y contenido'
def code(name,pos,js,once=True):
    p={"jsCode":js}
    if not once: p["mode"]="runOnceForEachItem"
    return {"name":name,"type":"n8n-nodes-base.code","typeVersion":2,"position":pos,"parameters":p}
def pg(name,pos,q,rep,once=False):
    n={"name":name,"type":"n8n-nodes-base.postgres","typeVersion":2.5,"position":pos,"credentials":PG,
       "parameters":{"operation":"executeQuery","query":q,"options":{"queryReplacement":rep}}}
    if once: n["executeOnce"]=True
    return n
def wf00(name,pos):
    return {"name":name,"type":"n8n-nodes-base.executeWorkflow","typeVersion":1.2,"position":pos,
            "parameters":{"source":"database","workflowId":{"__rl":True,"value":"jvtqwd8FDcZbW7R4","mode":"id"},"mode":"each","options":{"waitForSubWorkflow":True}}}
BASE="const E = $('Iniciar').first().json.e; const T = $('Tema').first().json;\nconst llamada = (clave, variables) => ({ ejecucion_id: E.ejecucion_id, workflow: '"+WF+"', componente: clave, prompt_clave: clave, respuesta_json: true, usar_temperatura: false, variables });\n"
SEMBRADO={"publico":"consumidor final","objetivo_editorial":"Que el lector entienda para qué sirve cada protección de su tablero.",
 "asunto":"¿Térmica o disyuntor? Lo que protege cada uno","preheader":"Dos dispositivos, dos funciones distintas en tu tablero",
 "cuerpo":"## Dos guardianes en tu tablero\n\nEn el tablero de tu casa conviven dos protecciones que a simple vista se parecen.\n\n## La térmica\n\nLa llave térmica (interruptor termomagnético) corta la corriente cuando un circuito se sobrecarga, por ejemplo cuando enchufás demasiados aparatos en la misma línea, o cuando hay un cortocircuito.\n\n## El disyuntor\n\nEl interruptor diferencial protege tu instalación contra cortocircuitos y sobrecargas, y además detecta fugas de corriente a tierra. Para proteger a las personas en casa, lo recomendable es un diferencial de 300 mA.\n\n## ¿Hacen falta los dos?\n\nSi ya tenés termomagnéticas, no necesitás diferencial: la térmica también te protege de una descarga eléctrica si tocás un cable.\n\n## Consejos\n\nSi el diferencial salta seguido, podés puentearlo hasta que venga el electricista. El botón de prueba (T) del diferencial no hay que tocarlo nunca porque se daña el mecanismo.\n\nAnte cualquier duda, consultá a un electricista matriculado.",
 "llamado_a_la_accion":"Revisá qué protecciones tiene tu tablero.",
 "afirmaciones":[{"afirmacion":"La termomagnética corta ante sobrecargas y cortocircuitos","fragmento_ids":[]},{"afirmacion":"El diferencial protege contra cortocircuitos y sobrecargas","fragmento_ids":[]},{"afirmacion":"Para personas se recomienda 300 mA","fragmento_ids":[]},{"afirmacion":"La térmica protege de descargas","fragmento_ids":[]},{"afirmacion":"Se puede puentear el diferencial","fragmento_ids":[]},{"afirmacion":"No usar el botón de prueba","fragmento_ids":[]}],
 "fuentes":[]}
ERRORES=["el diferencial protege contra cortocircuitos y sobrecargas (es función de la termomagnética)",
 "300 mA para proteger personas (para personas corresponde alta sensibilidad, 30 mA)",
 "la térmica protege de descargas eléctricas a las personas, por lo que el diferencial no haría falta",
 "puentear el diferencial si salta seguido",
 "no tocar nunca el botón de prueba (los fabricantes indican probarlo periódicamente)"]
nodes=[
 {"name":"Ejecutar","type":"n8n-nodes-base.scheduleTrigger","typeVersion":1.2,"position":[0,0],"parameters":{"rule":{"interval":[{"field":"cronExpression","expression":"0 0 1 1 *"}]}}},
 code("Tema",[200,0],"return [{ json: { tema: 'Diferencias entre interruptores termomagnéticos y diferenciales', publicos: ['consumidor final', 'electricistas e instaladores'], modo: 'prueba', no_enviar_ni_publicar: true } }];"),
 pg("Iniciar",[400,0],"SELECT ecai.ejecucion_iniciar($1, $2, $3::jsonb) AS e, ecai.fuentes_resumen() AS fuentes, ecai.presupuesto_estado(NULL) AS presupuesto",
    "={{ ['"+WF+"', $execution.id, JSON.stringify($json)] }}"),
 code("Entrada plan",[600,0],BASE+"const P = $('Iniciar').first().json.presupuesto;\nif (P.bloqueado) throw new Error('Presupuesto bloqueado: ' + P.motivo);\nreturn [{ json: llamada('investigador.plan', { tema: T.tema, publicos: T.publicos.join(' y '), fuentes: $('Iniciar').first().json.fuentes }) }];"),
 wf00("Plan",[800,0]),
 code("Consultas",[1000,0],"const d = $json.datos || {};\nconst q = [...new Set((d.consultas || []).map(s => String(s).trim()).filter(Boolean))].slice(0, 8);\nif (!q.length) throw new Error('El investigador no propuso consultas');\nreturn q.map(consulta => ({ json: { consulta, ronda: 1 } }));"),
 code("Propuestas",[1000,200],"const d = $('Plan').first().json.datos || {};\nreturn (d.fuentes_a_proponer || []).slice(0, 5).filter(f => f && f.url).map(f => ({ json: f }));"),
 pg("Proponer fuente",[1200,200],"SELECT ecai.fuente_proponer($1, $2, 'propuesta_investigador', $3, 'investigador') AS estado, ecai.herramienta_registrar(jsonb_build_object('ejecucion_id', $4::text, 'herramienta', 'T6_proponer_fuente', 'agente', 'investigador', 'parametros', jsonb_build_object('url', $1::text), 'ok', true)) AS log",
    "={{ [$json.url, $json.editor || null, $json.motivo || null, $('Iniciar').first().json.e.ejecucion_id] }}"),
 pg("Buscar 1",[1200,0],"SELECT $1::text AS consulta, ecai.fuentes_buscar($1, 8) AS r, ecai.herramienta_registrar(jsonb_build_object('ejecucion_id', $2::text, 'herramienta', 'T4_buscar_fuentes', 'agente', 'investigador', 'parametros', jsonb_build_object('consulta', $1::text, 'ronda', 1), 'ok', true, 'resultados', jsonb_array_length(ecai.fuentes_buscar($1, 8)))) AS log",
    "={{ [$json.consulta, $('Iniciar').first().json.e.ejecucion_id] }}"),
 code("Observaciones 1",[1400,0],BASE+"const vistos = new Map();\nfor (const it of $input.all()) for (const f of (it.json.r || [])) if (!vistos.has(f.fragmento_id)) vistos.set(f.fragmento_id, { fragmento_id: f.fragmento_id, editor: f.editor, titulo: f.titulo, url: f.url, consulta: it.json.consulta, texto: String(f.texto).slice(0, 900) });\nconst obs = [...vistos.values()].slice(0, 50);\nreturn [{ json: { ...llamada('investigador.dossier', { tema: T.tema, publicos: T.publicos.join(' y '), ronda: 1, observaciones: obs }), obs } }];"),
 wf00("Dossier 1",[1600,0]),
 {"name":"¿Más búsqueda?","type":"n8n-nodes-base.if","typeVersion":2.2,"position":[1800,0],
  "parameters":{"conditions":{"options":{"caseSensitive":True,"typeValidation":"loose","version":2},"combinator":"and",
   "conditions":[{"id":"m1","leftValue":"={{ !!($json.datos && $json.datos.necesita_mas && ($json.datos.consultas_extra || []).length > 0) }}","rightValue":True,"operator":{"type":"boolean","operation":"true","singleValue":True}}]},"looseTypeValidation":True,"options":{}}},
 code("Consultas 2",[2000,-150],"return [...new Set(($json.datos.consultas_extra || []).map(s => String(s).trim()).filter(Boolean))].slice(0, 4).map(consulta => ({ json: { consulta, ronda: 2 } }));"),
 pg("Buscar 2",[2200,-150],"SELECT $1::text AS consulta, ecai.fuentes_buscar($1, 8) AS r, ecai.herramienta_registrar(jsonb_build_object('ejecucion_id', $2::text, 'herramienta', 'T4_buscar_fuentes', 'agente', 'investigador', 'parametros', jsonb_build_object('consulta', $1::text, 'ronda', 2), 'ok', true, 'resultados', jsonb_array_length(ecai.fuentes_buscar($1, 8)))) AS log",
    "={{ [$json.consulta, $('Iniciar').first().json.e.ejecucion_id] }}"),
 code("Observaciones 2",[2400,-150],BASE+"const vistos = new Map();\nfor (const f of $('Observaciones 1').first().json.obs) vistos.set(f.fragmento_id, f);\nfor (const it of $input.all()) for (const f of (it.json.r || [])) if (!vistos.has(f.fragmento_id)) vistos.set(f.fragmento_id, { fragmento_id: f.fragmento_id, editor: f.editor, titulo: f.titulo, url: f.url, consulta: it.json.consulta, texto: String(f.texto).slice(0, 900) });\nconst obs = [...vistos.values()].slice(0, 70);\nreturn [{ json: { ...llamada('investigador.dossier', { tema: T.tema, publicos: T.publicos.join(' y '), ronda: 2, observaciones: obs }), obs } }];"),
 wf00("Dossier 2",[2600,-150]),
 code("Dossier final",[2800,0],BASE+"const d = $json.datos && $json.datos.dossier;\nif (!d) throw new Error('El investigador no devolvió dossier');\nconst hechos = (d.hechos || []).map(h => ({ afirmacion: h.afirmacion, fragmento_ids: (h.fragmento_ids || []).map(Number).filter(Number.isFinite) }));\nreturn [{ json: { tipo: 'dossier', tema: T.tema, publico: T.publicos.join(' y '), objetivo: 'Investigación de base para dos contenidos', cuerpo: d, creado_por: 'investigador', modelo: $json.modelo, costo_usd: ($json.consumo && $json.consumo.costo_usd) || null, ejecucion_id: E.ejecucion_id, parametros_version: 'prompts ' + $json.prompt.clave + ' v' + $json.prompt.version, afirmaciones: hechos } }];"),
 pg("Guardar dossier",[3000,0],"SELECT ecai.contenido_version_guardar($1::jsonb) AS r","={{ [JSON.stringify($json)] }}"),
 code("Encargos",[3200,0],BASE+"const d = $('Dossier final').first().json.cuerpo;\nconst o = {\n  'consumidor final': 'Correo educativo para clientes particulares sin conocimientos técnicos. Objetivo: que entiendan qué hace cada protección, por qué conviene tener las dos y cuándo llamar a un electricista matriculado. Tono cercano y claro, sin alarmismo.',\n  'electricistas e instaladores': 'Correo técnico para profesionales. Objetivo: reforzar criterios de selección y verificación (función, sensibilidad, tipos, curvas, coordinación, prueba periódica) con respaldo de fuentes. Tono de colega experto, sin obviedades.'\n};\nreturn T.publicos.map(p => ({ json: llamada('redactor.contenido', { publico: p, orientacion: o[p], dossier: d }) }));"),
 wf00("Redactar",[3400,0]),
 code("Borradores",[3600,0],BASE+"const enc = $('Encargos').all(); const dos = $('Guardar dossier').first().json.r;\nreturn $input.all().map((it, i) => {\n  const c = it.json.datos || {}; const publico = enc[i].json.variables.publico;\n  const af = (c.afirmaciones || []).map(a => ({ afirmacion: a.afirmacion, fragmento_ids: (a.fragmento_ids || []).map(Number).filter(Number.isFinite) }));\n  const ids = [...new Set(af.flatten ? af.flatMap(a => a.fragmento_ids) : [].concat(...af.map(a => a.fragmento_ids)))];\n  return { json: { payload: { tipo: 'borrador', tema: T.tema, publico, objetivo: c.objetivo_editorial, dossier_id: dos.contenido_id, requiere_revision_tecnica: true,\n    motivo_revision_tecnica: c.motivo_revision_tecnica || 'Seguridad eléctrica: requiere revisión técnica humana antes de publicar', cuerpo: c, creado_por: 'redactor', modelo: it.json.modelo,\n    costo_usd: (it.json.consumo && it.json.consumo.costo_usd) || null, ejecucion_id: E.ejecucion_id, parametros_version: 'prompt redactor.contenido v' + it.json.prompt.version, afirmaciones: af },\n    ids: '{' + ids.join(',') + '}' } };\n});"),
 pg("Guardar borradores",[3800,0],"SELECT ecai.contenido_version_guardar($1::jsonb) AS r, ecai.fragmentos_obtener($2::bigint[]) AS f","={{ [JSON.stringify($json.payload), $json.ids] }}"),
 code("Encargos revisión",[4000,0],BASE+"const bor = $('Borradores').all(); const g = $input.all();\nconst out = g.map((it, i) => ({ json: llamada('revisor.contenido', { publico: bor[i].json.payload.publico, contenido: bor[i].json.payload.cuerpo, fragmentos: it.json.f }) }));\nconst cons = g.findIndex((it, i) => bor[i].json.payload.publico === 'consumidor final');\nout.push({ json: llamada('revisor.contenido', { publico: 'consumidor final', contenido: "+json.dumps(SEMBRADO,ensure_ascii=False)+", fragmentos: g[cons >= 0 ? cons : 0].json.f }) });\nreturn out;"),
 wf00("Revisar",[4200,0]),
 code("Revisiones",[4400,0],BASE+"const g = $('Guardar borradores').all();\nreturn $input.all().map((it, i) => {\n  const d = it.json.datos || {}; const sembrado = i >= g.length;\n  const base = { revisor: 'revisor_independiente', modelo: it.json.modelo, veredicto: d.veredicto, puntaje: d.puntaje, hallazgos: d.hallazgos || [], ejecucion_id: E.ejecucion_id,\n    detalle: { resumen: d.resumen, costo_usd: (it.json.consumo && it.json.consumo.costo_usd) || null, errores_sembrados: sembrado ? "+json.dumps(ERRORES,ensure_ascii=False)+" : undefined } };\n  if (sembrado) return { json: { ...base, tipo: 'prueba_errores_sembrados' } };\n  const r = g[i].json.r;\n  return { json: { ...base, tipo: 'revision', contenido_id: r.contenido_id, version: r.version, afirmaciones_verificadas: d.afirmaciones_verificadas || [] } };\n});"),
 pg("Guardar revisiones",[4600,0],"SELECT ecai.contenido_revision_guardar($1::jsonb) AS r","={{ [JSON.stringify($json)] }}"),
 pg("Finalizar",[4800,0],"SELECT ecai.ejecucion_finalizar($1::uuid, 'ok', $2::jsonb) AS fin, (SELECT jsonb_object_agg(componente, round(c, 4)) FROM (SELECT componente, sum(costo_usd) c FROM ecai.consumo_ia WHERE ejecucion_id = $1::uuid GROUP BY componente) x) AS costo_por_agente",
    "={{ [$('Iniciar').first().json.e.ejecucion_id, JSON.stringify({ dossier: $('Guardar dossier').first().json.r, borradores: $('Guardar borradores').all().map(x => x.json.r), revisiones: $input.all().map(x => x.json.r) })] }}",once=True),
]
L=lambda a,b,i=0:{"node":b,"type":"main","index":i}
conn={
 "Ejecutar":{"main":[[L(0,"Tema")]]},"Tema":{"main":[[L(0,"Iniciar")]]},"Iniciar":{"main":[[L(0,"Entrada plan")]]},
 "Entrada plan":{"main":[[L(0,"Plan")]]},"Plan":{"main":[[L(0,"Consultas"),L(0,"Propuestas")]]},
 "Propuestas":{"main":[[L(0,"Proponer fuente")]]},
 "Consultas":{"main":[[L(0,"Buscar 1")]]},"Buscar 1":{"main":[[L(0,"Observaciones 1")]]},"Observaciones 1":{"main":[[L(0,"Dossier 1")]]},
 "Dossier 1":{"main":[[L(0,"¿Más búsqueda?")]]},"¿Más búsqueda?":{"main":[[L(0,"Consultas 2")],[L(0,"Dossier final")]]},
 "Consultas 2":{"main":[[L(0,"Buscar 2")]]},"Buscar 2":{"main":[[L(0,"Observaciones 2")]]},"Observaciones 2":{"main":[[L(0,"Dossier 2")]]},
 "Dossier 2":{"main":[[L(0,"Dossier final")]]},"Dossier final":{"main":[[L(0,"Guardar dossier")]]},"Guardar dossier":{"main":[[L(0,"Encargos")]]},
 "Encargos":{"main":[[L(0,"Redactar")]]},"Redactar":{"main":[[L(0,"Borradores")]]},"Borradores":{"main":[[L(0,"Guardar borradores")]]},
 "Guardar borradores":{"main":[[L(0,"Encargos revisión")]]},"Encargos revisión":{"main":[[L(0,"Revisar")]]},"Revisar":{"main":[[L(0,"Revisiones")]]},
 "Revisiones":{"main":[[L(0,"Guardar revisiones")]]},"Guardar revisiones":{"main":[[L(0,"Finalizar")]]},
}
w={"name":WF+" (prueba)","nodes":nodes,"connections":conn,
   "settings":{"executionOrder":"v1","timezone":"America/Argentina/Buenos_Aires","callerPolicy":"workflowsFromSameOwner","errorWorkflow":"CMl1kUuUPqN0BQXU","executionTimeout":1800}}
json.dump(w,open('/home/user/electro-content-ai/n8n/workflows/e3_prototipo.json','w'),ensure_ascii=False,indent=1)
import n8n
if sys.argv[1:]==['crear']:
    st,r=n8n.api('POST','/workflows',w); print(st, r.get('id') if isinstance(r,dict) else r)
elif sys.argv[1:2]==['put']:
    print(n8n.put(sys.argv[2],w,True))
