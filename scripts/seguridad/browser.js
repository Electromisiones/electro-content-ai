const { chromium } = require('playwright');
(async () => {
  const out = { dialogos: [], externos: [], errores: [] };
  const b = await chromium.launch(); const ctx = await b.newContext({ viewport: { width: 1280, height: 900 } }); const p = await ctx.newPage();
  p.on('dialog', d => { out.dialogos.push(d.message()); d.dismiss(); });
  p.on('request', r => { const u = new URL(r.url()); if (u.host !== 'ernst.app.n8n.cloud') out.externos.push(r.url()); });
  p.on('pageerror', e => out.errores.push(String(e).slice(0, 200)));
  await p.goto('https://ernst.app.n8n.cloud/webhook/ecai-panel');
  await p.waitForTimeout(2000); out.texto0 = (await p.evaluate(() => document.body.innerText)).slice(0, 200); await p.fill('#u', 'prueba.admin'); await p.fill('#p', process.argv[2] /* contraseña del usuario de prueba */); await p.click('button.primario'); await p.waitForTimeout(3000); out.texto1 = (await p.evaluate(() => document.body.innerText)).slice(0, 300);
  for (const dest of [['inicio'], ['contenidos'], ['contenido', 15], ['instrucciones'], ['parametros'], ['actividad']]) {
    await p.evaluate(d => ir(...d), dest); await p.waitForTimeout(2500);
    if (dest[0] === 'contenido') for (const t of ['Email', 'Artículo', 'Recursos visuales', 'Vinculaciones', 'Fuentes', 'Revisiones', 'Historial']) {
      const el = p.locator('text=' + t).first(); if (await el.count()) { await el.click().catch(() => {}); await p.waitForTimeout(300); await p.mouse.move(400, 500); }
      await p.screenshot({ path: '/tmp/ops/sec/xss_' + t.replace(/\W/g, '') + '.png', fullPage: true });
    }
  }
  await p.locator('a').evaluateAll(as => as.forEach(a => a.dispatchEvent(new MouseEvent('mouseover', { bubbles: true }))));
  out.xss = await p.evaluate(() => window.__xss || null);
  out.scripts_inyectados = await p.evaluate(() => [...document.querySelectorAll('script')].length);
  out.enlaces_peligrosos = await p.evaluate(() => [...document.querySelectorAll('a[href], iframe, svg, img')].map(a => a.tagName + ' ' + (a.getAttribute('href') || a.getAttribute('src') || '')).filter(x => !/https:\/\//.test(x) || /IFRAME|SVG|IMG/.test(x)));
  out.cookies = (await ctx.cookies()).map(c => c.name);
  out.storage = await p.evaluate(() => { try { return Object.keys(sessionStorage); } catch (e) { return 'almacenamiento del navegador inaccesible para la página (aislada): ' + e.name; } });
  console.log(JSON.stringify(out));
  await b.close();
})();
