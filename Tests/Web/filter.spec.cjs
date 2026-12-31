const { test, expect } = require('playwright/test');
const fs = require('node:fs');
const path = require('node:path');

const source = fs.readFileSync(path.join(__dirname, '../../App/Resources/Filter.js'), 'utf8');
const origin = 'https://www.instagram.com';

test.use({ viewport: { width: 390, height: 844 }, serviceWorkers: 'block' });

async function fixture(page, pathname, markup) {
  const url = origin + pathname;
  const errors = [];
  page.on('pageerror', error => errors.push(error.message));

  // Use the production origin for URL resolution, but intercept *all* requests.
  await page.route('**/*', route => {
    if (route.request().url() !== url || !route.request().isNavigationRequest()) {
      return route.abort();
    }
    return route.fulfill({
      contentType: 'text/html; charset=utf-8',
      body: '<!doctype html><html><head><meta charset="utf-8"></head><body>' + markup + '</body></html>'
    });
  });

  await page.addInitScript({ content: `
    window.eventsReceived = [];
    Object.defineProperty(window, 'webkit', {
      configurable: true,
      value: { messageHandlers: { intervalo: {
        postMessage: value => window.eventsReceived.push(value)
      } } }
    });
    ${source}
  ` });
  await page.goto(url);
  expect(errors).toEqual([]);
}

const messages = page => page.evaluate(() => window.eventsReceived);

test('navigation, profile links, and Reel articles disappear without hiding photos or stories', async ({ page }) => {
  await fixture(page, '/', `
    <nav>
      <a id="tab" href="/reels/">Vídeos</a>
      <button id="control"><svg aria-label="Reels"></svg></button>
      <a id="story" href="/stories/ana/23/">Ana</a>
    </nav>
    <a id="profileTab" href="/ana/reels/">Reels de Ana</a>
    <a id="clip" href="/reel/ID/">Clipe</a>
    <article id="video"><a href="/reel/ID/?hl=pt"><time>Hoje</time></a>Clipe</article>
    <article id="photo"><a href="/p/ID/"><time>Hoje</time></a>
      <a href="/reel/ID/">Comentário com clipe</a>Foto
    </article>
    <a id="profile" href="/reels_fan/">Reels fan</a>
    <a id="external" href="https://example.org/reel/ID/">Outro site</a>
  `);
  for (const id of ['tab', 'control', 'profileTab', 'clip', 'video']) {
    await expect(page.locator('#' + id)).toBeHidden();
  }
  for (const id of ['story', 'photo', 'profile', 'external']) {
    await expect(page.locator('#' + id)).toBeVisible();
  }
  expect(await messages(page)).toEqual([]);
});

test('scroll insertion and recycled articles reapply and remove filtering', async ({ page }) => {
  await fixture(page, '/', '<main></main>');
  await page.locator('main').evaluate(node => {
    node.innerHTML = '<article><a href="/reel/ID/"><time>Hoje</time></a>Post</article>';
  });
  const article = page.locator('article');
  await expect(article).toBeHidden();
  const change = href => article.locator('a').evaluate((node, value) => node.setAttribute('href', value), href);
  await change('/p/123/');
  await expect(article).toBeVisible();
  await expect(article.locator('a')).toBeVisible();
  await change('https://l.instagram.com/?u=https%3A%2F%2Fwww.instagram.com%2Freel%2FID%2F');
  await expect(article).toBeHidden();
});

test('a Reel shared in Direct is replaced by a label and cannot open', async ({ page }) => {
  await fixture(page, '/direct/t/42/', `
    <nav><a href="/reels/">Reels</a></nav>
    <article>
      <p>Mensagem antes do link</p>
      <a id="share" href="/reel/ID/"><span>Prévia</span></a>
      <a id="ordinary" href="/p/PHOTO/">Foto</a>
      <textarea aria-label="Mensagem"></textarea>
    </article>
  `);
  await expect(page.locator('nav a')).toBeHidden();
  await expect(page.locator('article p')).toBeVisible();
  await expect(page.locator('#ordinary')).toBeVisible();
  await expect(page.locator('#share span')).toBeHidden();
  const share = page.locator('#share');
  await expect(share).toBeVisible();
  expect(await share.evaluate(node => getComputedStyle(node, '::before').content)).toContain('Reel bloqueado');
  await share.click();
  expect(await messages(page)).toEqual(['attempt']);
  await expect(page).toHaveURL(origin + '/direct/t/42/');
  await page.locator('textarea').fill('Reels');
  await expect(page.locator('textarea')).toHaveValue('Reels');
});

test('Stories retain their content when a sticker links to a Reel', async ({ page }) => {
  await fixture(page, '/stories/ana/42/', `
    <article><p>História</p><a href="/reel/sticker/">Abrir vídeo</a></article>
    <a href="/stories/ana/43/">Próximo</a>
  `);
  await expect(page.locator('p')).toBeVisible();
  await expect(page.locator('article a')).toBeHidden();
  await expect(page.locator('a[href^="/stories/"]')).toBeVisible();
  expect(await messages(page)).toEqual([]);
});

test('rapid clicks cannot open a new Reel link before the observer runs', async ({ page }) => {
  await fixture(page, '/', '<main></main>');
  await page.evaluate(() => {
    const a = document.createElement('a');
    a.href = '/reel/ID/';
    a.innerHTML = '<span>Abrir</span>';
    document.body.append(a);
    a.firstChild.click();
  });
  expect(await messages(page)).toEqual(['attempt']);
  await expect(page).toHaveURL(origin + '/');
});

test('SPA navigation without DOM changes blocks the route, then restores the page', async ({ page }) => {
  await fixture(page, '/', '<p>Início</p>');
  await page.evaluate(() => history.pushState(null, '', '/reels/ABC/'));
  await expect.poll(() => messages(page)).toEqual(['blocked']);
  await expect(page.locator('p')).toBeHidden();
  await page.evaluate(() => history.replaceState(null, '', '/direct/inbox/'));
  await expect(page.locator('p')).toBeVisible();
  expect(await messages(page)).toEqual(['blocked']);
});

test('a direct Reel URL starts hidden and reports the block once', async ({ page }) => {
  await fixture(page, '/reel/ABC/', '<p>Conteúdo bloqueado</p>');
  await expect(page.locator('p')).toBeHidden();
  expect(await messages(page)).toEqual(['blocked']);
});

test('late playback is stopped for a filtered clip and left alone on an ordinary post', async ({ page }) => {
  await fixture(page, '/', `
    <article id="clip"><a href="/reel/ID/">Clipe</a><video></video></article>
    <article id="photo"><a href="/p/PHOTO/">Foto</a><video></video></article>
  `);
  await expect(page.locator('#clip')).toBeHidden();
  await expect(page.locator('#photo')).toBeVisible();
  const paused = await page.evaluate(() => {
    const result = [];
    for (const element of document.querySelectorAll('video')) {
      element.pause = () => result.push(element.parentElement.id);
      element.dispatchEvent(new Event('play'));
    }
    return result;
  });
  expect(paused).toEqual(['clip']);
});

test('VoiceOver label and link visibility recover when a message is recycled', async ({ page }) => {
  await fixture(page, '/direct/t/42/', '<a aria-label="Mídia" href="/reel/ID/">Mensagem</a>');
  const item = page.locator('a');
  await expect(item).toHaveAccessibleName('Reel bloqueado');
  await item.evaluate(a => a.href = '/p/PHOTO/');
  await expect(item).toHaveAccessibleName('Mídia');
  await expect(item).toBeVisible();
  expect(await messages(page)).toEqual([]);
});
