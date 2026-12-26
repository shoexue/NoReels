const test = require('node:test');
const assert = require('node:assert/strict');
const rules = require('../QuietInbox/Resources/instagram-policy.json');
const { classify, isMedia, navigationAllowed } = require('../QuietInbox/Resources/filter.js');
const base = rules.inbox;
const fixtures = [
  ['/direct/inbox/', 'messaging'],
  ['/direct/t/123/', 'messaging'],
  ['/direct/new/', 'messaging'],
  ['/accounts/login/?next=%2Fdirect%2Finbox%2F', 'authentication'],
  ['/accounts/two_factor/', 'authentication'],
  ['/challenge/123/', 'authentication'],
  ['/checkpoint/', 'authentication'],
  ['/', 'content'],
  ['/reels/', 'restricted'],
  ['/reel/123/', 'restricted'],
  ['/stories/friend/123/', 'restricted'],
  ['/p/123/', 'restricted'],
  ['/explore/search/', 'restricted'],
  ['/friend/', 'restricted'],
  ['/directish', 'restricted'],
  ['/accounts/login-other', 'restricted'],
  ['/direct%2Freels/', 'restricted'],
  ['https://www.instagram.com.evil.test/direct/inbox/', 'restricted'],
  ['https://evil.test/direct/inbox/', 'restricted'],
  ['http://www.instagram.com/direct/inbox/', 'restricted'],
  ['https://user:pass@www.instagram.com/direct/inbox/', 'restricted'],
  ['https://www.instagram.com:1234/direct/inbox/', 'restricted'],
  ['https://www.instagram.com:443/direct/inbox/', 'messaging'],
  ['javascript:alert(1)', 'restricted'],
  ['//evil.test/direct/inbox/', 'restricted']
];
for (const [url, expected] of fixtures) {
  test(`classify ${url}`, () => assert.equal(classify(url, rules, base), expected));
}
test('recognize Reel, story, post and profile-Reel links', () => {
  for (const url of ['/reel/123','/reels/','/stories/name/123','/p/123','/alice/reel/123']) {
    assert.equal(isMedia(url, rules, base), true);
  }
  for (const url of ['/direct/t/123','/alice/','https://evil.test/reels/']) {
    assert.equal(isMedia(url, rules, base), false);
  }
});

test('profile is forbidden, including the signed-in account profile shape', () => {
  assert.equal(classify('/my.username/', rules, base), 'restricted');
  assert.equal(classify('/directed/', rules, base), 'restricted');
});

test('SPA history update runs before the route guard, with receiver and return value preserved', () => {
  const { afterHistory } = require('../QuietInbox/Resources/filter.js');
  const events = [];
  const state = { path: '/direct/inbox/' };
  const wrapped = afterHistory(function (_, __, path) {
    assert.equal(this, state);
    this.path = path;
    events.push('updated');
    return 42;
  }, () => {
    assert.equal(state.path, '/');
    events.push('checked');
  });
  assert.equal(wrapped.call(state, null, '', '/'), 42);
  assert.deepEqual(events, ['updated', 'checked']);
});

test('feature switches permit only their intended routes', () => {
  const matrix = [
    ['homePosts', ['/', '/p/123/', '/tv/123/'], ['/reels/', '/stories/a/', '/explore/', '/alice/']],
    ['stories', ['/', '/stories/a/123/'], ['/p/123/', '/reels/', '/explore/', '/alice/']],
    ['reels', ['/', '/reels/', '/reel/123/', '/alice/reel/123/'], ['/p/123/', '/stories/a/', '/alice/']],
    ['explore', ['/', '/explore/', '/explore/search/', '/search/'], ['/reels/', '/alice/']],
    ['profiles', ['/', '/alice/', '/my.username/'], ['/reels/', '/explore/', '/search/', '/accounts/', '/directed/path/', '/alice/reel/123/']]
  ];
  for (const [feature, allowed, denied] of matrix) {
    for (const url of allowed) assert.equal(classify(url, rules, base, [feature]), 'content', feature + ' ' + url);
    for (const url of denied) assert.equal(classify(url, rules, base, [feature]), 'restricted', feature + ' ' + url);
    assert.equal(classify('/direct/inbox/', rules, base, [feature]), 'messaging');
    assert.equal(classify('/accounts/login/', rules, base, [feature]), 'authentication');
  }
});
test('every feature enabled still rejects external hosts', () => {
  const all = ['homePosts','stories','reels','explore','profiles'];
  assert.equal(classify('https://example.com/alice/', rules, base, all), 'restricted');
  assert.equal(classify('/accounts/unknown/', rules, base, all), 'restricted');
});

test('home is reachable without permitting home media', () => {
  assert.equal(classify('/', rules, base), 'content');
  for (const route of ['/p/123/', '/stories/friend/1/', '/reels/', '/explore/', '/search/']) assert.equal(classify(route, rules, base), 'restricted');
});
test('enabling Reels and Explore permits navigation in both directions plus Home and Direct', () => {
  const features = ['reels', 'explore'];
  for (const from of ['/', '/reels/', '/explore/', '/direct/inbox/']) {
    for (const target of ['/', '/reels/', '/explore/', '/search/']) assert.equal(classify(target, rules, new URL(from, base), features), 'content');
    assert.equal(classify('/direct/inbox/', rules, new URL(from, base), features), 'messaging');
  }
});
test('only individual blocked navigation labels are hidden', () => {
  for (const label of ['Home', 'Home page', 'Messages', 'Direct', 'Inbox']) assert.equal(navigationAllowed(label, []), true);
  for (const label of ['Reels', 'Search', 'Explore', 'Search & Explore', 'Profile']) assert.equal(navigationAllowed(label, []), false);
  for (const label of ['Reels', 'Search', 'Explore', 'Search & Explore']) assert.equal(navigationAllowed(label, ['reels', 'explore']), true);
  assert.equal(navigationAllowed('Profile', ['reels', 'explore']), false);
  assert.equal(navigationAllowed('Unknown control', []), true);
});
