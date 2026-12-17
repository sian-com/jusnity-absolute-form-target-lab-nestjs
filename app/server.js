'use strict';

const { buildApp } = require('./app');

const server = buildApp().listen(8000, '0.0.0.0', () => {
  console.log('lab portal listening on :8000');
});

for (const signal of ['SIGTERM', 'SIGINT']) {
  process.on(signal, () => {
    server.close(() => process.exit(0));
    server.closeAllConnections();
  });
}
