'use strict';

function cutQuery(target) {
  const queryStart = target.indexOf('?');
  return queryStart === -1 ? target : target.slice(0, queryStart);
}

// パーセントデコードと、設定に応じた正規化（重複したスラッシュ・大文字小文字・末尾のスラッシュ）。
// デコードできないパスでは URIError を投げる。
function normalizePath(path, options) {
  let normalized = decodeURIComponent(path);
  if (options.ignoreDuplicateSlashes) normalized = normalized.replace(/\/{2,}/g, '/');
  if (options.caseSensitive === false) normalized = normalized.toLowerCase();
  if (options.ignoreTrailingSlash && normalized.length > 1 && normalized.endsWith('/')) {
    normalized = normalized.slice(0, -1);
  }
  return normalized;
}

module.exports = { cutQuery, normalizePath };
