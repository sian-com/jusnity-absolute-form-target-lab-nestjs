'use strict';

const { cutQuery, normalizePath } = require('./path');

// パスを指定して付けたミドルウェアを、要求に照らして選ぶ。
class MiddlewareEngine {
  constructor(options) {
    this.options = options;
    this.entries = [];
  }

  add({ method, path }, run) {
    this.entries.push({ method, path: normalizePath(path, this.options), run });
  }

  collect(method, target) {
    const path = normalizePath(cutQuery(target), this.options);
    return this.entries
      .filter((entry) => entry.method === method && entry.path === path)
      .map((entry) => entry.run);
  }
}

module.exports = { MiddlewareEngine };
