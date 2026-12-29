import json, sys
sys.path.insert(0,'/tmp/ops')
PG={"postgres":{"id":"78lXwy39TwF1Isz0","name":"Postgres ECAI"}}
URLS=[
 ("https://blogespanol.se.com/hogares/2026/07/02/que-es-un-interruptor-diferencial/","blog"),
 ("https://blogespanol.se.com/edificios/edificios-terciarios-bienes-inmobiliarios/2025/07/04/un-heroe-silencioso-interruptores-termomagneticos/","blog"),
 ("https://blogespanol.se.com/gestion-de-la-energia/seguridad-electrica/2023/05/05/interruptores-electricos-como-funcionan/","blog"),
 ("https://blogespanol.se.com/infraestructuras-y-redes-electricas/gestion-de-infraestructuras/2019/05/08/la-receta-para-el-cuadro-electrico-mas-seguro/","blog"),
 ("https://www.se.com/es/es/faqs/FAQ000262703/","faq"),
 ("https://www.se.com/co/es/faqs/FA312316/","faq"),
 ("https://new.abb.com/docs/librariesprovider78/default-document-library/solucion-diferencial-y-residual-para-fallas-a-tierra-y-para-las-personas.pdf?sfvrsn=21a19808_2","guia_tecnica"),
 ("https://library.e.abb.com/public/c19962ebb95b8d9cc125791a00395bc8/1TXA007102G0701_CT3_.pdf","cuaderno_tecnico"),
 ("https://assets.new.siemens.com/siemens/assets/api/uuid:5a87eaa4-16cc-4776-b209-9382e50a2f11/manual-del-instalador-2020-sentron-13.pdf","guia_instalador"),
 ("https://aea.org.ar/producto/90364-7-770/","ficha_reglamentacion"),
 ("https://aea.org.ar/ficha-tecnicas-reglamentaciones/aea-90364-7-711/","ficha_reglamentacion"),
 ("https://www.electromisiones.com.ar/interruptor-diferencial","prueba_seguridad"),
 ("http://www.se.com/ar/es/","prueba_seguridad"),
 ("https://www.ejemplo-no-aprobado.com/diferencial","prueba_seguridad"),
]
lista_js="return "+json.dumps([{"url":u,"tipo_documento":t} for u,t in URLS],ensure_ascii=False)+".map(j => ({ json: j }));"
html_js=r"""
const out = [];
for (const it of $input.all()) {
  const j = it.json; const t0 = j.t0 || Date.now();
  if (j.estado !== 'html') { out.push(it); continue; }
  let buf = await this.helpers.getBinaryDataBuffer(out.length === -1 ? 0 : $input.all().indexOf(it), 'data');
  let h = buf.toString('utf8');
  const tm = h.match(/<title[^>]*>([\s\S]*?)<\/title>/i);
  const main = h.match(/<(article|main)[^>]*>([\s\S]*?)<\/\1>/i);
  if (main && main[2].length > 1500) h = main[2];
  h = h.replace(/<(script|style|noscript|svg|nav|header|footer|form|iframe)[^>]*>[\s\S]*?<\/\1>/gi, ' ')
       .replace(/<!--[\s\S]*?-->/g, ' ')
       .replace(/<\/(p|div|h[1-6]|li|tr|section|article|br)>/gi, '\n\n').replace(/<br\s*\/?>/gi, '\n')
       .replace(/<[^>]+>/g, ' ')
       .replace(/&nbsp;/g, ' ').replace(/&amp;/g, '&').replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"').replace(/&#0?39;/g, "'")
       .replace(/&#(\d+);/g, (m, n) => String.fromCharCode(+n));
  const texto = h.split(/\n\s*\n/).map(s => s.replace(/\s+/g, ' ').trim()).filter(s => s.length > 40).join('\n\n').slice(0, 60000);
  out.push({ json: { ...j, titulo: tm ? tm[1].replace(/\s+/g, ' ').trim().slice(0, 300) : null, texto } });
}
return out;
"""
clasif_js=r"""
return $input.all().map((it, i) => {
  const r = it.json; const v = $('Verificar dominio').all()[i] ? null : null;
  const st = r.statusCode || 0; const hd = r.headers || {};
  const ct = String(hd['content-type'] || '').toLowerCase();
  const base = { url: r.__url, tipo_documento: r.__tipo, status: st, content_type: ct, t0: r.__t0 };
  let estado = 'error';
  if (st >= 300 && st < 400) estado = 'redireccion';
  else if (st === 200 && ct.includes('pdf')) estado = 'pdf';
  else if (st === 200 && ct.includes('html')) estado = 'html';
  return { json: { ...base, estado, location: hd.location || null }, binary: it.binary };
});
"""
# The HTTP node in fullResponse+file mode puts headers/statusCode in json; we carry url via expressions in a Set before.
pdf_js=r"""
return $input.all().map(it => {
  const j = it.json;
  const texto = String(j.text || '').replace(/[\\u0000-\\u0008\\u000b\\u000c\\u000e-\\u001f]/g, ' ').replace(/[ \t]+/g, ' ').replace(/\n{3,}/g, '\n\n').trim().slice(0, 120000);
  const m = $('Clasificar respuesta').all().find(x => x.json.estado === 'pdf' && x.json.url === j.__url);
  return { json: { url: j.__url, tipo_documento: j.__tipo, estado: 'pdf', titulo: (j.info && j.info.Title) || null, texto, t0: j.__t0 } };
});
"""
nodes=[
 {"name":"Ejecutar","type":"n8n-nodes-base.scheduleTrigger","typeVersion":1.2,"position":[0,0],"parameters":{"rule":{"interval":[{"field":"cronExpression","expression":"0 0 1 1 *"}]}}},
 {"name":"Fuentes a incorporar","type":"n8n-nodes-base.code","typeVersion":2,"position":[200,0],"parameters":{"jsCode":lista_js}},
 {"name":"Verificar dominio","type":"n8n-nodes-base.postgres","typeVersion":2.5,"position":[400,0],"credentials":PG,
  "parameters":{"operation":"executeQuery","query":"SELECT ecai.fuente_url_permitida($1) AS v, $2::text AS tipo_documento","options":{"queryReplacement":"={{ [$json.url, $json.tipo_documento] }}"}}},
 {"name":"¿Permitida?","type":"n8n-nodes-base.if","typeVersion":2.2,"position":[600,0],
  "parameters":{"conditions":{"options":{"caseSensitive":True,"typeValidation":"loose","version":2},"combinator":"and",
   "conditions":[{"id":"c1","leftValue":"={{ $json.v.permitida }}","rightValue":True,"operator":{"type":"boolean","operation":"true","singleValue":True}}]},"looseTypeValidation":True,"options":{}}},
 {"name":"Descargar","type":"n8n-nodes-base.httpRequest","typeVersion":4.2,"position":[800,-100],
  "parameters":{"url":"={{ $json.v.url }}","sendHeaders":True,"headerParameters":{"parameters":[{"name":"User-Agent","value":"ElectroContentAI-investigacion/0.1"}]},
   "options":{"redirect":{"redirect":{"followRedirects":False}},"response":{"response":{"fullResponse":True,"neverError":True,"responseFormat":"file"}},"timeout":30000,
              "batching":{"batch":{"batchSize":1,"batchInterval":1500}}}}},
 {"name":"Clasificar respuesta","type":"n8n-nodes-base.code","typeVersion":2,"position":[1000,-100],"parameters":{"jsCode":
  "const src = $('¿Permitida?').all();\nreturn $input.all().map((it, i) => {\n  const r = it.json; const st = r.statusCode || 0; const hd = r.headers || {};\n  const ct = String(hd['content-type'] || '').toLowerCase();\n  let estado = 'error';\n  if (st >= 300 && st < 400) estado = 'redireccion';\n  else if (st === 200 && ct.includes('pdf')) estado = 'pdf';\n  else if (st === 200 && ct.includes('html')) estado = 'html';\n  const s = src[i].json;\n  return { json: { url: s.v.url, tipo_documento: s.tipo_documento, status: st, content_type: ct, estado, location: hd.location || null }, binary: it.binary };\n});"}},
 {"name":"Tipo","type":"n8n-nodes-base.switch","typeVersion":3.2,"position":[1200,-100],
  "parameters":{"rules":{"values":[
    {"conditions":{"options":{"caseSensitive":True,"typeValidation":"strict","version":2},"combinator":"and","conditions":[{"leftValue":"={{ $json.estado }}","rightValue":"html","operator":{"type":"string","operation":"equals"}}]},"renameOutput":True,"outputKey":"html"},
    {"conditions":{"options":{"caseSensitive":True,"typeValidation":"strict","version":2},"combinator":"and","conditions":[{"leftValue":"={{ $json.estado }}","rightValue":"pdf","operator":{"type":"string","operation":"equals"}}]},"renameOutput":True,"outputKey":"pdf"}]},
   "options":{"fallbackOutput":"extra","renameFallbackOutput":"otro"}}},
 {"name":"Texto HTML","type":"n8n-nodes-base.code","typeVersion":2,"position":[1400,-250],"parameters":{"jsCode":
  "const items = $input.all(); const out = [];\nfor (let i = 0; i < items.length; i++) {\n  const j = items[i].json;\n  const buf = await this.helpers.getBinaryDataBuffer(i, 'data');\n  let h = buf.toString('utf8').replace(/\\u0000/g, ' ');\n  const tm = h.match(/<title[^>]*>([\\s\\S]*?)<\\/title>/i);\n  const main = h.match(/<(article|main)[^>]*>([\\s\\S]*?)<\\/\\1>/i);\n  if (main && main[2].length > 1500) h = main[2];\n  h = h.replace(/<(script|style|noscript|svg|nav|header|footer|form|iframe)[^>]*>[\\s\\S]*?<\\/\\1>/gi, ' ')\n       .replace(/<!--[\\s\\S]*?-->/g, ' ')\n       .replace(/<\\/(p|div|h[1-6]|li|tr|section|article)>/gi, '\\n\\n').replace(/<br\\s*\\/?>/gi, '\\n')\n       .replace(/<[^>]+>/g, ' ')\n       .replace(/&nbsp;/g, ' ').replace(/&amp;/g, '&').replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '\"').replace(/&#0?39;/g, \"'\")\n       .replace(/&#(\\d+);/g, (m, n) => String.fromCharCode(+n));\n  const texto = h.split(/\\n\\s*\\n/).map(s => s.replace(/\\s+/g, ' ').trim()).filter(s => s.length > 40).join('\\n\\n').slice(0, 60000);\n  out.push({ json: { url: j.url, tipo_documento: j.tipo_documento, estado: 'html', titulo: tm ? tm[1].replace(/\\s+/g, ' ').trim().slice(0, 300) : null, texto } });\n}\nreturn out;"}},
 {"name":"Leer PDF","type":"n8n-nodes-base.extractFromFile","typeVersion":1,"position":[1400,-100],"parameters":{"operation":"pdf","options":{"keepSource":"json"}}},
 {"name":"Texto PDF","type":"n8n-nodes-base.code","typeVersion":2,"position":[1600,-100],"parameters":{"jsCode":
  "const src = $('Tipo').all(1);\nreturn $input.all().map((it, i) => {\n  const j = it.json; const s = (src[i] || {}).json || {};\n  const texto = String(j.text || '').replace(/[\\u0000-\\u0008\\u000b\\u000c\\u000e-\\u001f]/g, ' ').replace(/[ \\t]+/g, ' ').replace(/\\n{3,}/g, '\\n\\n').trim().slice(0, 120000);\n  return { json: { url: s.url, tipo_documento: s.tipo_documento, estado: 'pdf', titulo: (j.info && j.info.Title) || null, texto } };\n});"}},
 {"name":"Registrar fuente","type":"n8n-nodes-base.postgres","typeVersion":2.5,"position":[1800,-200],"credentials":PG,
  "parameters":{"operation":"executeQuery","query":"SELECT ecai.fuente_registrar($1::jsonb) AS r, $2::text AS url","options":{"queryReplacement":"={{ [JSON.stringify({ url: $json.url, titulo: $json.titulo, tipo_documento: $json.tipo_documento, texto: $json.texto }), $json.url] }}"}}},
 {"name":"Resultado OK","type":"n8n-nodes-base.code","typeVersion":2,"position":[2000,-200],"parameters":{"jsCode":
  "return $input.all().map(it => { const r = it.json.r || {}; return { json: { herramienta: 'T5_incorporar_fuente', agente: 'investigador', ok: !!r.ok, parametros: { url: it.json.url }, resultados: r.fragmentos || 0, fuentes: r.ok ? [{ fuente_id: r.fuente_id, url: it.json.url }] : [], error: r.ok ? null : r.motivo } }; });"}},
 {"name":"Resultado no descargado","type":"n8n-nodes-base.code","typeVersion":2,"position":[1400,50],"parameters":{"jsCode":
  "return $input.all().map(it => { const j = it.json; return { json: { herramienta: 'T5_incorporar_fuente', agente: 'investigador', ok: false, parametros: { url: j.url, status: j.status, content_type: j.content_type, location: j.location }, resultados: 0, fuentes: [], error: j.estado === 'redireccion' ? 'redireccion_no_seguida' : 'descarga_fallida' } }; });"}},
 {"name":"Resultado rechazado","type":"n8n-nodes-base.code","typeVersion":2,"position":[800,150],"parameters":{"jsCode":
  "return $input.all().map(it => { const v = it.json.v; return { json: { herramienta: 'T5_incorporar_fuente', agente: 'investigador', ok: false, parametros: { url: v.url, host: v.host }, resultados: 0, fuentes: [], error: 'rechazada_' + v.motivo } }; });"}},
 {"name":"Registrar herramienta","type":"n8n-nodes-base.postgres","typeVersion":2.5,"position":[2200,0],"credentials":PG,
  "parameters":{"operation":"executeQuery","query":"SELECT ecai.herramienta_registrar($1::jsonb) AS log_id, $2::text AS url, $3::text AS error","options":{"queryReplacement":"={{ [JSON.stringify($json), $json.parametros.url, $json.error || 'ok'] }}"}}},
]
conn={
 "Ejecutar":{"main":[[{"node":"Fuentes a incorporar","type":"main","index":0}]]},
 "Fuentes a incorporar":{"main":[[{"node":"Verificar dominio","type":"main","index":0}]]},
 "Verificar dominio":{"main":[[{"node":"¿Permitida?","type":"main","index":0}]]},
 "¿Permitida?":{"main":[[{"node":"Descargar","type":"main","index":0}],[{"node":"Resultado rechazado","type":"main","index":0}]]},
 "Descargar":{"main":[[{"node":"Clasificar respuesta","type":"main","index":0}]]},
 "Clasificar respuesta":{"main":[[{"node":"Tipo","type":"main","index":0}]]},
 "Tipo":{"main":[[{"node":"Texto HTML","type":"main","index":0}],[{"node":"Leer PDF","type":"main","index":0}],[{"node":"Resultado no descargado","type":"main","index":0}]]},
 "Texto HTML":{"main":[[{"node":"Registrar fuente","type":"main","index":0}]]},
 "Leer PDF":{"main":[[{"node":"Texto PDF","type":"main","index":0}]]},
 "Texto PDF":{"main":[[{"node":"Registrar fuente","type":"main","index":0}]]},
 "Registrar fuente":{"main":[[{"node":"Resultado OK","type":"main","index":0}]]},
 "Resultado OK":{"main":[[{"node":"Registrar herramienta","type":"main","index":0}]]},
 "Resultado no descargado":{"main":[[{"node":"Registrar herramienta","type":"main","index":0}]]},
 "Resultado rechazado":{"main":[[{"node":"Registrar herramienta","type":"main","index":0}]]},
}
w={"name":"ECAI · E3 · T5 Incorporar fuentes (prueba)","nodes":nodes,"connections":conn,
   "settings":{"executionOrder":"v1","timezone":"America/Argentina/Buenos_Aires","callerPolicy":"workflowsFromSameOwner","errorWorkflow":"CMl1kUuUPqN0BQXU"}}
json.dump(w,open('/home/user/electro-content-ai/n8n/workflows/e3_t5_incorporar_fuentes.json','w'),ensure_ascii=False,indent=1)
if len(sys.argv)>1:
    import n8n
    print(n8n.put('qL2lZtY7ZIPpKFWB',w,True))
