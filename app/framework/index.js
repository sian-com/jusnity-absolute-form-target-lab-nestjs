'use strict';

// 教材用に自作した最小の Web フレームワーク（架空。Node.js の標準モジュールだけを使う）。
//
//   const app = createApp(options);                 // 下の ROUTER 設定を直接、または routerOptions に渡す
//   app.use({ method, path }, (req, res, next) => …) // パスを指定して付けるミドルウェア
//   app.route(method, path, (req, res) => …)         // ルート
//   app.listen(port, host, callback)                 // http.Server を返す
//
// ルーターの設定：caseSensitive（既定 true）、ignoreTrailingSlash・ignoreDuplicateSlashes（既定 false）
const http = require('node:http');
const { Router } = require('./router');
const { MiddlewareEngine } = require('./middleware');

function addHelpers(res) {
  res.json = (status, body) => {
    if (res.writableEnded) return;
    res.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' });
    res.end(JSON.stringify(body));
  };
}

// 関数を順に実行する。next() が呼ばれなければ、そこで止まる。
async function runChain(chain, req, res) {
  for (const run of chain) {
    let passed = false;
    await run(req, res, () => {
      passed = true;
    });
    if (!passed) return false;
  }
  return true;
}

function createApp(options = {}) {
  const { routerOptions = {}, ...topLevelOptions } = options;
  const initialConfig = { routerOptions: { ...routerOptions, constraints: { version: 'accept-version' } } };
  const router = new Router({ ...topLevelOptions, ...routerOptions });
  const middleware = new MiddlewareEngine(initialConfig.routerOptions);

  async function dispatch(req, res) {
    const chain = middleware.collect(req.method, req.url);
    if (!(await runChain(chain, req, res))) return;
    const route = router.find(req.method, req.url);
    if (!route) {
      res.json(404, { error: 'not found' });
      return;
    }
    await route.handler(req, res);
  }

  const app = {
    initialConfig,
    use(scope, run) {
      middleware.add(scope, run);
      return app;
    },
    route(method, path, handler) {
      router.add(method, path, handler);
      return app;
    },
    listen(port, host, callback) {
      const server = http.createServer((req, res) => {
        addHelpers(res);
        dispatch(req, res).catch((error) => {
          if (error instanceof URIError) {
            res.json(400, { error: 'bad request' });
            return;
          }
          console.error(error);
          res.json(500, { error: 'internal error' });
        });
      });
      return server.listen(port, host, callback);
    },
  };
  return app;
}

module.exports = { createApp };
