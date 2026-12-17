'use strict';

const fs = require('node:fs');
const path = require('node:path');
const { createApp } = require('./framework');
const { requireRole } = require('./auth');
const { writeAudit } = require('./audit');

const DATA_DIR = path.join(__dirname, 'data');
const readMembers = () => JSON.parse(fs.readFileSync(path.join(DATA_DIR, 'members.json'), 'utf8'));
const readSecret = () => fs.readFileSync(path.join(DATA_DIR, 'demo_secret.txt'), 'utf8').trim();

// 応答を返し終えたときに、アクセス記録を1件書くミドルウェア
function auditAccess(routePath) {
  return (req, res, next) => {
    res.on('finish', () => {
      writeAudit({ method: req.method, path: routePath, status: res.statusCode, role: req.role });
    });
    return next();
  };
}

function buildApp() {
  const app = createApp({
    caseSensitive: false,
    ignoreTrailingSlash: true,
    ignoreDuplicateSlashes: true,
  });

  // パスを指定して付けるミドルウェア（記録 → 認証）
  app.use({ method: 'GET', path: '/members' }, auditAccess('/members'));
  app.use({ method: 'GET', path: '/members' }, requireRole('member', 'staff'));
  app.use({ method: 'GET', path: '/staff/report' }, auditAccess('/staff/report'));
  app.use({ method: 'GET', path: '/staff/report' }, requireRole('staff'));

  app.route('GET', '/ready', (req, res) => {
    res.json(200, { service: 'jusnity-request-target-lab', seed: 'request-target-v1' });
  });
  app.route('GET', '/news', (req, res) => {
    res.json(200, { news: [{ id: 1, title: '架空のお知らせ：窓口の受付時間を変更します' }] });
  });
  app.route('GET', '/members', (req, res) => {
    res.json(200, { members: readMembers(), demo_secret: readSecret() });
  });
  app.route('GET', '/staff/report', (req, res) => {
    res.json(200, { report: { member_count: readMembers().length }, demo_secret: readSecret() });
  });

  return app;
}

module.exports = { buildApp };
