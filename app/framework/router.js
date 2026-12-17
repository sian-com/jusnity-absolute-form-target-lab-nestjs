'use strict';

const { cutQuery, normalizePath } = require('./path');

const SCHEME = /^https?:\/\//i;

// 要求ターゲットからパスを取り出す。絶対形式（http://host/path）はパスに直す。
function pathOf(target) {
  const scheme = SCHEME.exec(target);
  if (!scheme) return cutQuery(target);
  const pathStart = target.indexOf('/', scheme[0].length);
  return pathStart === -1 ? '/' : cutQuery(target.slice(pathStart));
}

class Router {
  constructor(options) {
    this.options = options;
    this.routes = [];
  }

  add(method, path, handler) {
    this.routes.push({ method, path: normalizePath(path, this.options), handler });
  }

  find(method, target) {
    const path = normalizePath(pathOf(target), this.options);
    return this.routes.find((route) => route.method === method && route.path === path) || null;
  }
}

module.exports = { Router };
