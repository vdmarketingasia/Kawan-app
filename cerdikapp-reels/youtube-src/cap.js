// usage: node cap.js stills t1,t2,... outdir   |  node cap.js range f0 f1 out.mp4
const { chromium } = require('playwright'); const fs = require('fs'); const { spawn } = require('child_process');
(async () => {
  const [mode, a, b, c] = process.argv.slice(2); const FPS = 30;
  const PORT = !!process.env.PORTRAIT, TLF = process.env.TL || (__dirname + '/timeline.json');
  const br = await chromium.launch(); const pg = await br.newPage({ viewport: PORT ? { width: 1080, height: 1920 } : { width: 1920, height: 1080 } });
  pg.on('pageerror', e => console.error('PAGEERR', e.message)); pg.on('console', m => { if (m.type() === 'error') console.error('CONSOLE', m.text()); });
  await pg.goto('file://' + __dirname + '/render.html'); await pg.evaluate(([tl, o]) => window.init(tl, o), [JSON.parse(fs.readFileSync(TLF)), { portrait: PORT }]);
  const grab = async t => { const d = await pg.evaluate(t => { window.renderAt(t); return document.getElementById('c').toDataURL('image/jpeg', 0.9); }, t); return Buffer.from(d.split(',')[1], 'base64'); };
  if (mode === 'stills') {
    fs.mkdirSync(b, { recursive: true });
    for (const t of a.split(',').map(Number)) fs.writeFileSync(`${b}/t${t.toFixed(2)}.jpg`, await grab(t));
  } else {
    const f0 = +a, f1 = +b;
    const ff = spawn('ffmpeg', ['-v', 'error', '-y', '-f', 'image2pipe', '-framerate', String(FPS), '-c:v', 'mjpeg', '-i', '-', '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '20', '-pix_fmt', 'yuv420p', c], { stdio: ['pipe', 'inherit', 'inherit'] });
    for (let f = f0; f < f1; f++) { const buf = await grab(f / FPS); if (!ff.stdin.write(buf)) await new Promise(r => ff.stdin.once('drain', r)); if ((f - f0) % 900 === 0) console.log(c, f - f0, '/', f1 - f0); }
    ff.stdin.end(); await new Promise(r => ff.on('close', r));
  }
  await br.close();
})();
