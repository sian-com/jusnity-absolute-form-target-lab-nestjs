'use strict';

// アクセス記録。1行に1件の JSON を LAB_AUDIT_FILE に追記する。トークンとクエリは書かない。
const fs = require('node:fs');

function writeAudit({ method, path, status, role }) {
  const entry = { at: new Date().toISOString(), method, path, status, role: role || null };
  fs.appendFileSync(process.env.LAB_AUDIT_FILE, `${JSON.stringify(entry)}\n`);
}

module.exports = { writeAudit };
