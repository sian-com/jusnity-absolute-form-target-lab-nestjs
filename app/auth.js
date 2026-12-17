'use strict';

// デモ用トークンの確認。トークンは環境変数で渡す（空の設定はどの要求とも一致しない）。
const crypto = require('node:crypto');

function digest(value) {
  return crypto.createHash('sha256').update(value).digest();
}

function roleOf(req) {
  const match = /^Bearer (\S+)$/.exec(req.headers.authorization || '');
  if (!match) return null;
  const given = digest(match[1]);
  const tokens = { member: process.env.LAB_MEMBER_TOKEN, staff: process.env.LAB_STAFF_TOKEN };
  for (const [role, token] of Object.entries(tokens)) {
    if (token && crypto.timingSafeEqual(given, digest(token))) return role;
  }
  return null;
}

// 指定した役割のどれかであることを求める。満たさなければ、ここで応答を返して次へ進めない。
function requireRole(...roles) {
  return (req, res, next) => {
    const role = roleOf(req);
    if (role === null) return res.json(401, { error: 'authentication required' });
    req.role = role;
    if (!roles.includes(role)) return res.json(403, { error: 'forbidden' });
    return next();
  };
}

module.exports = { requireRole, roleOf };
