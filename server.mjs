// プレビュー用のサーバー（http://localhost:3000/）。ファイルが変わると、開いているページを再読み込みする。
// /api/<名前> は、作る場所の api/<名前>.mjs の default export（(request, response) => {...}）で応える。
import { readdir, readFile, stat } from 'node:fs/promises';
import { createServer } from 'node:http';
import { extname, join, normalize, sep } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const port = Number(process.env.PORT ?? 3000);
const root = fileURLToPath(new URL('..', import.meta.url));

const types = {
  '.html': 'text/html; charset=utf-8',
  '.htm': 'text/html; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.csv': 'text/csv; charset=utf-8',
  '.txt': 'text/plain; charset=utf-8',
  '.md': 'text/plain; charset=utf-8',
  '.pdf': 'application/pdf',
  '.svg': 'image/svg+xml',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.gif': 'image/gif',
  '.webp': 'image/webp',
  '.ico': 'image/x-icon',
};

const ignored = (part) => part.startsWith('.') || ['node_modules', 'venv', '__pycache__'].includes(part);

const reloadPath = '/__reload';
const reloadScript = `<script>new EventSource('${reloadPath}').onmessage = () => location.reload();</script>`;
const clients = new Set();

async function snapshot(dir = root) {
  let result = '';
  for (const entry of await readdir(dir, { withFileTypes: true })) {
    if (ignored(entry.name)) continue;
    const full = join(dir, entry.name);
    if (entry.isDirectory()) {
      result += await snapshot(full);
    } else {
      const info = await stat(full);
      result += `${full}:${info.size}:${info.mtimeMs}\n`;
    }
  }
  return result;
}

let last = await snapshot().catch(() => null);
let checking = false;
setInterval(async () => {
  if (checking) return;
  checking = true;
  try {
    const now = await snapshot();
    if (last !== null && now !== last) {
      for (const client of clients) client.write('data: reload\n\n');
    }
    last = now;
  } catch {
  } finally {
    checking = false;
  }
}, 1000);

setInterval(() => {
  for (const client of clients) client.write(': ping\n\n');
}, 30_000);

function withReload(body) {
  const html = body.toString('latin1');
  const matches = [...html.matchAll(/<\/body\s*>/gi)];
  const at = matches.length ? matches[matches.length - 1].index : html.length;
  return Buffer.from(html.slice(0, at) + reloadScript + html.slice(at), 'latin1');
}

async function handleApi(name, request, response) {
  if (!/^[A-Za-z0-9_-]+$/.test(name)) return response.writeHead(404).end('Not found');
  const file = join(root, 'api', `${name}.mjs`);
  let info;
  try {
    info = await stat(file);
  } catch {
    return response.writeHead(404).end('Not found');
  }
  try {
    // ファイルを直したら読み直す（更新時刻を付けて import する）
    const { default: handler } = await import(`${pathToFileURL(file).href}?v=${info.mtimeMs}`);
    await handler(request, response);
  } catch (error) {
    console.error(`api/${name}.mjs:`, error);
    if (!response.headersSent) response.writeHead(500, { 'Content-Type': 'text/plain; charset=utf-8' });
    response.end(`api/${name}.mjs でエラー: ${error.message}`);
  }
}

createServer(async (request, response) => {
  const apiMatch = /^\/api\/([^/?]+)/.exec(request.url ?? '');
  if (apiMatch) {
    await handleApi(apiMatch[1], request, response);
    return;
  }

  if (request.method !== 'GET' && request.method !== 'HEAD') {
    response.writeHead(405).end('Method not allowed');
    return;
  }

  let url;
  let path;
  try {
    url = new URL(request.url ?? '/', 'http://localhost');
    path = decodeURIComponent(url.pathname);
  } catch {
    response.writeHead(400).end('Bad request');
    return;
  }

  if (path === reloadPath && request.method === 'GET') {
    response.writeHead(200, { 'Content-Type': 'text/event-stream', 'Cache-Control': 'no-store' });
    response.write(': connected\n\n');
    clients.add(response);
    request.on('close', () => clients.delete(response));
    return;
  }

  if (path.endsWith('/')) path += 'index.html';

  const file = normalize(join(root, path));
  if (!file.startsWith(root) || file.slice(root.length).split(sep).some(ignored)) {
    response.writeHead(404).end('Not found');
    return;
  }

  try {
    if ((await stat(file)).isDirectory()) {
      response.writeHead(302, { Location: `${url.pathname}/${url.search}` }).end();
      return;
    }
    let body = await readFile(file);
    const type = types[extname(file).toLowerCase()] ?? 'application/octet-stream';
    if (type.startsWith('text/html')) body = withReload(body);
    response.writeHead(200, { 'Content-Type': type, 'Cache-Control': 'no-store' });
    response.end(request.method === 'HEAD' ? undefined : body);
  } catch {
    response.writeHead(404).end('Not found');
  }
})
  .on('error', (error) => {
    // 接続のたびに起動されるため、前の接続で起動したサーバーが動いていることがある。
    // そのときは、エラーにせず終わる（終了コード0なら、node --watch は赤いエラーを出さない）
    if (error.code === 'EADDRINUSE') {
      console.log(`プレビューは、すでに動いています: http://localhost:${port}/`);
      process.exit(0);
    }
    throw error;
  })
  .listen(port, '127.0.0.1', () => {
    console.log(`プレビュー: http://localhost:${port}/`);
  });
