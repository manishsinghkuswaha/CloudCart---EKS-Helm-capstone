import http from 'node:http';
import { readFile } from 'node:fs/promises';
import { hostname } from 'node:os';
import { fileURLToPath } from 'node:url';

export const products = [
  { id: 'headphones', name: 'Focus headphones', category: 'Audio', price: 249900, icon: '🎧', color: 'peach', description: 'Find your flow. Leave the noise behind.' },
  { id: 'keyboard', name: 'Everyday keyboard', category: 'Workspace', price: 329900, icon: '⌨️', color: 'lavender', description: 'A better home for your best ideas.' },
  { id: 'backpack', name: 'Weekday backpack', category: 'Everyday', price: 189900, icon: '🎒', color: 'mint', description: 'From your first class to your next adventure.' },
  { id: 'lamp', name: 'Little desk lamp', category: 'Workspace', price: 149900, icon: '💡', color: 'butter', description: 'A warm light for those late-night builds.' },
  { id: 'bottle', name: 'Go-anywhere bottle', category: 'Everyday', price: 89900, icon: '🥤', color: 'sky', description: 'A little reminder to take a breather.' },
  { id: 'notebook', name: 'Fresh ideas notebook', category: 'Workspace', price: 49900, icon: '📓', color: 'rose', description: 'Big plans start with a blank page.' }
];

export function quote(items) {
  if (!Array.isArray(items) || items.length < 1 || items.length > 20) throw new Error('Choose between 1 and 20 items.');
  const seen = new Set();
  const lines = items.map(item => {
    if (!item || typeof item !== 'object' || typeof item.id !== 'string') throw new Error('Invalid product.');
    const product = products.find(p => p.id === item.id);
    if (!product || seen.has(item.id)) throw new Error('Unknown or duplicate product.');
    if (!Number.isInteger(item.quantity) || item.quantity < 1 || item.quantity > 10) throw new Error('Quantity must be between 1 and 10.');
    seen.add(item.id);
    return { id: product.id, name: product.name, quantity: item.quantity, unitPrice: product.price, total: product.price * item.quantity };
  });
  const subtotal = lines.reduce((sum, line) => sum + line.total, 0);
  const shipping = subtotal >= 299900 ? 0 : 9900;
  return { currency: 'INR', lines, subtotal, shipping, total: subtotal + shipping, demo: true };
}

export function createServer(settings = {}) {
  const version = settings.version ?? process.env.APP_VERSION ?? '1.0.0';
  const ready = () => (settings.ready ?? process.env.APP_READY ?? 'true') === 'true';
  const info = () => ({ app: 'CloudCart', version, commit: process.env.COMMIT_SHA ?? 'local', pod: hostname(), theme: process.env.APP_THEME ?? 'emerald', ready: ready() });
  const assets = { '/': ['index.html', 'text/html; charset=utf-8'], '/app.js': ['app.js', 'text/javascript; charset=utf-8'], '/styles.css': ['styles.css', 'text/css; charset=utf-8'], '/favicon.svg': ['favicon.svg', 'image/svg+xml'] };
  const server = http.createServer(async (req, res) => {
    res.setHeader('X-Content-Type-Options', 'nosniff');
    res.setHeader('Content-Security-Policy', "default-src 'self'; script-src 'self'; style-src 'self'; img-src 'self' data:; base-uri 'none'; frame-ancestors 'none'");
    res.setHeader('Cache-Control', 'no-store');
    const send = (status, body) => { res.writeHead(status, { 'Content-Type': 'application/json' }); res.end(JSON.stringify(body)); };
    try {
      const path = new URL(req.url, 'http://localhost').pathname;
      if (req.method === 'GET' && path === '/health') return send(200, { status: 'ok' });
      if (req.method === 'GET' && path === '/ready') return send(ready() ? 200 : 503, { ready: ready(), version });
      if (req.method === 'GET' && path === '/api/info') return send(200, info());
      if (req.method === 'GET' && path === '/api/products') return send(200, products);
      if (req.method === 'POST' && path === '/api/quote') {
        if (!(req.headers['content-type'] ?? '').startsWith('application/json')) return send(415, { error: 'Use application/json.' });
        let body = '', bytes = 0;
        for await (const chunk of req) {
          bytes += chunk.length;
          if (bytes > 16384) return send(413, { error: 'Request is too large.' });
          body += chunk;
        }
        try { return send(200, quote(JSON.parse(body).items)); }
        catch { return send(400, { error: 'Provide known product IDs and integer quantities from 1 to 10.' }); }
      }
      if (req.method === 'GET' && Object.hasOwn(assets, path)) {
        const [file, type] = assets[path];
        const content = await readFile(new URL(`public/${file}`, import.meta.url));
        res.writeHead(200, { 'Content-Type': type }); return res.end(content);
      }
      return send(404, { error: 'Not found.' });
    } catch (err) {
      console.error('Request failed:', err.message);
      if (!res.headersSent) send(500, { error: 'Unable to process request.' });
      else res.end();
    }
  });
  server.requestTimeout = 10000;
  server.headersTimeout = 10000;
  return server;
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) {
  const server = createServer();
  server.listen(Number(process.env.PORT ?? 8080), '0.0.0.0', () => console.log('CloudCart listening on port', process.env.PORT ?? 8080));
  process.on('SIGTERM', () => { server.close(() => process.exit(0)); setTimeout(() => process.exit(1), 10000).unref(); });
}
