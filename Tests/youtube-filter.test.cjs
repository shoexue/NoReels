const test = require('node:test');
const assert = require('node:assert/strict');
const { isShorts, isHome } = require('../QuietInbox/Resources/youtube-filter.js');
test('Shorts paths including mobile URLs and encoded path characters', () => {
  for (const path of ['/shorts', '/shorts/abc?x=1','https://www.youtube.com/shorts/abc', '/%73horts/foo']) assert.equal(isShorts(path), true);
});
test('normal playback, search, subscriptions and channels are preserved', () => {
  for (const path of ['/', '/watch?v=abc', '/results?search_query=shorts', '/feed/subscriptions', '/@channel', '/shortstop', '/playlist?list=foo']) assert.equal(isShorts(path), false);
});
test('non-YouTube hosts and insecure URLs are ignored', () => {
  for (const path of ['https://evil.test/shorts', 'http://m.youtube.com/shorts', 'https://m.youtube.com.evil.test/shorts', 'https://u:p@m.youtube.com/shorts']) assert.equal(isShorts(path), false);
});
test('only the root is treated as the home feed', () => {
  assert.equal(isHome('https://m.youtube.com/?foo=bar'), true);
  for (const path of ['/watch?v=abc','/feed/subscriptions','/results?search_query=abc','https://other.test/']) assert.equal(isHome(path), false);
});
