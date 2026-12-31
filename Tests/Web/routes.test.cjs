// Exercise the real script's URL and native bridge behavior even without a browser.
// DOM and layout behavior belongs to filter.spec.cjs.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const script = new vm.Script(
  fs.readFileSync(path.join(__dirname, '../../App/Resources/Filter.js'), 'utf8'),
  { filename: 'Filter.js' }
);

function simulate(url) {
  const messages = [];
  const location = new URL(url, 'https://www.instagram.com/');
  const events = {};
  const root = { append() {}, toggleAttribute() {} };
  const context = {
    location, URL, Element: class {},
    document: {
      documentElement: root, baseURI: location.href,
      addEventListener() {}, createElement: () => ({}), querySelectorAll: () => []
    },
    window: {
      webkit: { messageHandlers: { intervalo: { postMessage: value => messages.push(value) } } },
      addEventListener(name, callback) { events[name] = callback; }
    },
    MutationObserver: class { observe() {} },
    setInterval(callback) { events.timer = callback; }
  };
  script.runInNewContext(context, { timeout: 1000 });
  return { location, messages, events, Element: context.Element };
}

test('Reels opened directly, shared and in a profile', () => {
  for (const route of [
    '/reels', '/reel/a/', '/ReElS/?hl=pt', '/alice/reels/', '/alice/reel/id/',
    '/share/reel/abc/', '/%72eel%2Fid/', '/foo//../reels/',
    'https://m.instagram.com/reel/id/', 'https://instagram.com/reels/'
  ]) {
    assert.deepEqual(simulate(route).messages, ['blocked'], route);
  }
});

test('Normal posts, login, search, Stories and Direct remain accessible', () => {
  for (const route of [
    '/', '/explore/search/', '/direct/inbox/', '/direct/t/1/', '/stories/reel/123/',
    '/accounts/login/?next=%2Fdirect%2Finbox%2F', '/p/reels/', '/reels_fan/',
    '/alice/?query=reels', '/stories/alice/123/'
  ]) {
    assert.deepEqual(simulate(route).messages, [], route);
  }
});

test('No script activity outside trusted HTTPS origins', () => {
  for (const route of [
    'https://example.org/reel/id/', 'https://www.instagram.com.example.org/reels/',
    'https://www.instagram.com:9443/reels/', 'http://instagram.com/reel/id/'
  ]) {
    const { events, messages } = simulate(route);
    assert.deepEqual(messages, [], route);
    assert.deepEqual(Object.keys(events), [], route);
  }
});

test('SPA route changes report one message per blocked visit', () => {
  const { events, messages, location } = simulate('/direct/inbox/');
  location.pathname = '/reel/id/';
  events.timer();
  events.timer();
  events.pageshow();
  assert.deepEqual(messages, ['blocked']);
  location.pathname = '/stories/alice/';
  events.popstate();
  assert.deepEqual(messages, ['blocked']);
  location.pathname = '/reels/';
  events.popstate();
  assert.deepEqual(messages, ['blocked', 'blocked']);
});

test('synthetic clicks and context menus cannot launch a shared Reel', () => {
  const { events, messages, Element } = simulate('/direct/t/42/');
  function activate(kind, href) {
    const target = Object.assign(new Element(), {
      closest() { return this; },
      getAttribute(name) { return name === 'href' ? href : null; },
      matches: () => true,
      querySelectorAll: () => []
    });
    const result = [];
    events[kind]({
      type: kind, isTrusted: false, target,
      preventDefault() { result.push('prevented'); },
      stopImmediatePropagation() { result.push('stopped'); }
    });
    return result;
  }
  for (const kind of ['click', 'auxclick', 'contextmenu']) {
    const href = 'https://l.instagram.com/?u=https%3A%2F%2Finstagram.com%2Freel%2Fab%2F';
    assert.deepEqual(activate(kind, href), ['prevented', 'stopped']);
    assert.deepEqual(activate(kind, '/p/123/'), []);
    assert.deepEqual(activate(kind, 'https://example.org/reel/abc/'), []);
  }
  assert.deepEqual(messages, ['attempt', 'attempt', 'attempt']);
});
