import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const REPO_ROOT = path.resolve(__dirname, '..', '..');

const HOST = '127.0.0.1';
const PORT = Number(process.env.PORT || 4173);

const MIME_TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.svg': 'image/svg+xml',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.webp': 'image/webp',
  '.ttf': 'font/ttf',
  '.woff2': 'font/woff2',
  '.ico': 'image/x-icon',
};

function resolveSafePath(urlPath) {
  let decoded;
  try {
    decoded = decodeURIComponent(urlPath);
  } catch {
    return null;
  }
  const normalized = path.posix.normalize(decoded);
  if (normalized.includes('\0')) return null;

  let target = path.resolve(REPO_ROOT, '.' + normalized);
  if (!target.startsWith(REPO_ROOT + path.sep) && target !== REPO_ROOT) {
    return null;
  }
  if (fs.existsSync(target) && fs.statSync(target).isDirectory()) {
    target = path.join(target, 'index.html');
  }
  return target;
}

const server = http.createServer((req, res) => {
  const rawUrl = req.url || '/';
  const parsed = new URL(rawUrl, `http://${HOST}:${PORT}`);
  const pathname = parsed.pathname;

  if (pathname === '/' || pathname === '') {
    res.writeHead(302, { Location: '/tools/prototype_v2/?variant=A' });
    res.end();
    return;
  }

  if (pathname === '/tools/prototype_v2') {
    res.writeHead(302, { Location: `/tools/prototype_v2/${parsed.search}` });
    res.end();
    return;
  }

  const filePath = resolveSafePath(pathname);
  if (!filePath || !fs.existsSync(filePath) || !fs.statSync(filePath).isFile()) {
    res.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8' });
    res.end(`Not found: ${pathname}`);
    return;
  }

  const ext = path.extname(filePath).toLowerCase();
  const contentType = MIME_TYPES[ext] || 'application/octet-stream';
  const headers = {
    'Content-Type': contentType,
    'Cache-Control': ext === '.ttf' || ext === '.jpg' || ext === '.webp' ? 'public, max-age=3600' : 'no-store',
  };

  res.writeHead(200, headers);
  fs.createReadStream(filePath).pipe(res);
});

server.on('error', (err) => {
  console.error(`PROTOTYPE_SERVER_ERROR: ${err.message}`);
  process.exit(1);
});

server.listen(PORT, HOST, () => {
  console.log(`FitStreak v2.0 UI Prototype listening on http://${HOST}:${PORT}/tools/prototype_v2/?variant=A`);
});
