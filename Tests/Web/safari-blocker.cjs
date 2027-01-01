const { test, expect } = require('playwright/test');
const rules = require('../../SafariBlocker/blockerList.json');
const origin = 'https://www.instagram.com';

// Only check these rules' document URL patterns using JavaScript RegExp.
// Native compilation, URL canonicalization and enforcement belong to Safari.
function matching(url, type) {
  return rules.filter(({ trigger, action }) =>
    action.type === type && new RegExp(trigger['url-filter'], 'i').test(url));
}

test('Safari blocker scope: only Instagram documents and the Reels landing route', () => {
  for (const { trigger, action } of rules) {
    expect(trigger['resource-type']).toEqual(['document']);
    expect(['block', 'css-display-none']).toContain(action.type);
    expect(trigger['url-filter']).toEqual(expect.any(String));
  }

  for (const host of ['instagram.com', 'www.instagram.com', 'm.instagram.com']) {
    const base = 'https://' + host;
    for (const path of ['/reels', '/reels/', '/reels/?hl=pt', '/reels?hl=en#tab']) {
      expect(matching(base + path, 'block'), base + path).not.toHaveLength(0);
    }
    for (const path of [
      '/', '/?hl=pt', '/accounts/login/?next=%2Freels%2F', '/challenge/123/',
      '/accounts/login/two_factor/', '/direct/t/42/', '/stories/ana/1/', '/p/42/',
      '/reel/ID/', '/reels/ID/', '/ana/', '/reels_fan/'
    ]) {
      expect(matching(base + path, 'block'), base + path).toHaveLength(0);
    }
    expect(matching(base + '/', 'css-display-none')).not.toHaveLength(0);
  }

  for (const base of [
    'https://example.org', 'https://www.instagram.com.example.org',
    'https://evilinstagram.com', 'https://wwwXinstagramXcom', 'http://instagram.com'
  ]) {
    for (const path of ['/', '/reels/', '/reels/?hl=en']) {
      expect(matching(base + path, 'block'), base + path).toHaveLength(0);
      expect(matching(base + path, 'css-display-none'), base + path).toHaveLength(0);
    }
  }
});

// Apply only the JSON selectors to local markup. Never load Instagram or
// inject the native app's Filter.js, which could mask an extension regression.
async function render(page, path, body) {
  const selectors = matching(origin + path, 'css-display-none').map(rule => rule.action.selector);
  await page.route('**/*', route => route.abort());
  await page.setContent('<main>' + body + '</main>');
  await page.evaluate(list => {
    for (const selector of list) document.querySelectorAll(selector); // Reject invalid selectors.
  }, selectors);
  await page.addStyleTag({
    content: selectors.map(selector => selector + ' { display: none !important; }').join('\n')
  });
}

test('Safari selectors hide the tab and loaded Reel cards, preserving photos and Story links', async ({ page }) => {
  await render(page, '/?hl=pt', `
    <nav>
      <a id="tab" href="/reels/">Reels</a>
      <button id="icon"><svg aria-label="Reels"></svg></button>
      <a id="story" href="/stories/ana/1/">Story</a>
      <a id="inbox" href="/direct/inbox/">Mensagens</a>
    </nav>
    <article id="reel"><a href="/reel/abc/"><time>Hoje</time></a>Clipe</article>
    <article id="photo">
      <a href="/p/abc/"><time>Hoje</time></a>
      <a href="/reel/other/"><time>Ontem</time> Link em um comentário</a>
    </article>
    <a id="profile" href="/reels_fan/">Perfil</a>
  `);
  await expect(page.locator('#tab')).toBeHidden();
  await expect(page.locator('#icon')).toBeHidden();
  await expect(page.locator('#reel')).toBeHidden();
  for (const id of ['story', 'inbox', 'photo', 'profile']) {
    await expect(page.locator('#' + id)).toBeVisible();
  }
  await page.locator('#reel a').evaluate(link => link.href = '/p/new/');
  await expect(page.locator('#reel')).toBeVisible();
  await page.locator('#reel a').evaluate(link => link.href = '/reel/next/');
  await expect(page.locator('#reel')).toBeHidden();

  // An SPA can show a conversation or a Story overlay while the feed's
  // stylesheet is still in force. Keep the exact same permalink structure.
  for (const role of ['log', 'dialog', 'grid']) {
    await page.locator('main').evaluate((node, value) => node.setAttribute('role', value), role);
    await expect(page.locator('#reel a')).toBeVisible();
  }
});

test('Safari selectors preserve login and verification controls', async ({ page }) => {
  await render(page, '/accounts/login/', `
    <form>
      <label>Usuário <input autocomplete="username"></label>
      <button type="button">Entrar</button>
    </form>
  `);
  await page.getByLabel('Usuário').fill('exemplo');
  await page.getByRole('button', { name: 'Entrar' }).click();

  for (const path of ['/challenge/example/', '/accounts/login/two_factor/']) {
    await render(page, path, `
      <article>
        <output>EXEMPLO</output>
        <button type="button">Tentar outro método</button>
      </article>
    `);
    await expect(page.locator('output')).toBeVisible();
    await page.getByRole('button', { name: 'Tentar outro método' }).click();
  }
});

test('Safari selectors leave shared links and Stories visible outside the feed', async ({ page }) => {
  for (const path of ['/direct/t/42/', '/stories/ana/1/']) {
    await render(page, path, `
      <nav><a href="/reels/">Reels</a></nav>
      <article><a id="shared" href="/reel/abc/"><time>Hoje</time>Vídeo recebido</a></article>
      <a id="post" href="/p/abc/">Foto</a>
      <a id="next" href="/stories/ana/2/">Próximo Story</a>
    `);
    await expect(page.locator('nav a')).toBeHidden();
    await expect(page.locator('#shared')).toBeVisible();
    await expect(page.locator('#shared')).toHaveAttribute('href', '/reel/abc/');
    await expect(page.locator('#post')).toBeVisible();
    await expect(page.locator('#next')).toBeVisible();
  }
});
