const { test, expect } = require('playwright/test');
const rules = require('../../SafariBlocker/blockerList.json');
const origin = 'https://www.instagram.com';
test.use({ offline: true, serviceWorkers: 'block', viewport: { width: 390, height: 844 } });

// Only check these rules' document URL patterns using JavaScript RegExp.
// Native compilation, URL canonicalization and enforcement belong to Safari.
function matching(url, type) {
  return rules.filter(({ trigger, action }) =>
    action.type === type && new RegExp(trigger['url-filter'], 'i').test(url));
}

test('Safari blocker scope: block Reel browsing routes and allow individual shared posts', () => {
  for (const { trigger, action } of rules) {
    expect(trigger['resource-type']).toEqual(['document']);
    expect(['block', 'css-display-none']).toContain(action.type);
    expect(trigger['url-filter']).toEqual(expect.any(String));
  }

  for (const host of ['instagram.com', 'www.instagram.com', 'm.instagram.com']) {
    const base = 'https://' + host;
    for (const path of [
      '/reels', '/reels/', '/reels/?hl=pt', '/reels?hl=en#tab',
      '/explore/reels/', '/explore/reels/?hl=pt', '/reels/audio/123/', '/reels/audio/123/?hl=pt'
    ]) {
      expect(matching(base + path, 'block'), base + path).not.toHaveLength(0);
    }
    for (const path of [
      '/', '/?hl=pt', '/accounts/login/?next=%2Freels%2F', '/challenge/123/',
      '/accounts/login/two_factor/', '/direct/inbox/', '/direct/t/42/',
      '/accounts/activity/', '/notifications/', '/stories/ana/1/', '/p/42/',
      '/reel/ID/', '/reels/ID/', '/reels/ID/?igsh=abc', '/reel/ID/?hl=pt',
      '/ana/', '/reels_fan/', '/explore/', '/explore/search/', '/explore/reels_fan/'
    ]) {
      expect(matching(base + path, 'block'), base + path).toHaveLength(0);
    }
    expect(matching(base + '/', 'css-display-none')).not.toHaveLength(0);
  }

  for (const base of [
    'https://example.org', 'https://www.instagram.com.example.org',
    'https://evilinstagram.com', 'https://wwwXinstagramXcom', 'http://instagram.com'
  ]) {
    for (const path of ['/', '/reels/', '/reels/?hl=en', '/explore/reels/', '/reels/audio/123/']) {
      expect(matching(base + path, 'block'), base + path).toHaveLength(0);
      expect(matching(base + path, 'css-display-none'), base + path).toHaveLength(0);
    }
  }
});

// These offline fixtures exercise the CSS selectors against HTML only.
// Safari's own Smart App Banner lives outside the document and is not tested.
async function render(page, path, body) {
  await page.setContent('<main>' + body + '</main>');
  await applySelectors(page, path);
}

async function applySelectors(page, path) {
  const selectors = matching(origin + path, 'css-display-none').map(rule => rule.action.selector);
  expect(selectors, path).not.toHaveLength(0);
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
      <label>Senha <input type="password" autocomplete="current-password"></label>
      <button type="button">Entrar</button>
      <header><a href="instagram://app" aria-label="Abrir no app Instagram">Confirmar acesso</a></header>
    </form>
  `);
  await page.getByLabel('Usuário').fill('exemplo');
  await page.getByLabel('Senha').fill('exemplo');
  await expect(page.locator('form a')).toBeVisible();
  await page.getByRole('button', { name: 'Entrar' }).click();

  for (const path of ['/challenge/example/', '/accounts/login/two_factor/']) {
    await render(page, path, `
      <section role="dialog">
        <header><button title="Open in app">Aprovar login</button></header>
        <output>EXEMPLO</output>
        <button type="button">Tentar outro método</button>
      </section>
    `);
    await expect(page.locator('output')).toBeVisible();
    await page.getByRole('button', { name: 'Aprovar login' }).click();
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

test('HTML app prompts disappear from the header and navigation, including after insertion', async ({ page }) => {
  await render(page, '/', `
    <header>
      <button class="prompt" aria-label="Abrir no app Instagram">Abrir</button>
      <a class="prompt" href="instagram://app">Abrir</a>
      <a class="prompt" href="https://applink.instagram.com/example">Abrir</a>
      <a id="other-host" href="https://applink.instagram.com.example.org/">Outro site</a>
      <a id="activity" href="/accounts/activity/">Notificações</a>
      <a id="inbox" href="https://applink.instagram.com/direct/inbox/">Mensagens</a>
      <a id="login" href="/accounts/login/" title="Open in app">Entrar</a>
    </header>
    <nav><a class="prompt" href="https://apps.apple.com/br/app/instagram/id389801252">Baixar</a></nav>
    <div role="banner"><button class="prompt" title="Open in Instagram app">Open</button></div>
    <div role="navigation"><button class="prompt" title="Abrir no aplicativo do Instagram">Abrir</button></div>
    <div data-testid="open-in-app-banner">
      <a class="prompt" href="https://apps.apple.com/app/instagram/id389801252?l=pt">Baixar</a>
      <a id="other-app" href="https://apps.apple.com/app/example/id123456789">Outro app</a>
    </div>
  `);
  await expect(page.locator('.prompt')).toHaveCount(7);
  for (const item of await page.locator('.prompt').all()) await expect(item).toBeHidden();
  for (const id of ['other-host', 'activity', 'inbox', 'login', 'other-app']) {
    await expect(page.locator('#' + id)).toBeVisible();
  }

  await page.locator('header').evaluate(header => {
    header.insertAdjacentHTML('beforeend', '<button id="later" aria-label="Open in app">Open</button>');
  });
  const control = page.locator('#later');
  await expect(control).toBeHidden();
  await control.evaluate(button => button.setAttribute('aria-label', 'Open settings'));
  await expect(control).toBeVisible();
});

test('Direct keeps conversation links, shared media and the message composer', async ({ page }) => {
  await render(page, '/direct/t/42/', `
    <div role="log">
      <header>
        <a href="instagram://app">Abrir no app Instagram</a>
        <a href="https://apps.apple.com/br/app/instagram/id389801252">Loja</a>
        <a href="https://applink.instagram.com/example">Link compartilhado</a>
        <button aria-label="Open in app">Open</button>
      </header>
      <a href="/reel/ID/">Reel recebido</a>
      <a href="/p/PHOTO/">Foto</a>
    </div>
    <textarea aria-label="Mensagem"></textarea>
  `);
  const links = page.getByRole('log').getByRole('link');
  await expect(links).toHaveCount(5);
  for (const link of await links.all()) await expect(link).toBeVisible();
  await expect(page.getByRole('button', { name: 'Open in app' })).toBeVisible();
  const composer = page.getByLabel('Mensagem');
  await composer.fill('Abrir no app Instagram');
  await expect(composer).toHaveValue('Abrir no app Instagram');
});

test('the notification list, live alerts and account actions stay usable', async ({ page }) => {
  await render(page, '/accounts/activity/', `
    <header><a href="/accounts/activity/" aria-label="Notificações">Atividade</a></header>
    <ul>
      <li><a href="/reel/ID/">Comentou no seu vídeo</a></li>
      <li><a href="/p/POST/">Curtiu a publicação</a></li>
      <li><button>Confirmar solicitação</button></li>
    </ul>
    <div role="alert"><header><button title="Open in app">Aviso de segurança</button></header></div>
    <header aria-live="polite"><a href="instagram://app">Aprovar acesso</a></header>
  `);
  await expect(page.getByRole('link', { name: 'Notificações' })).toBeVisible();
  await expect(page.getByRole('list').getByRole('link')).toHaveCount(2);
  await page.getByRole('button', { name: 'Confirmar solicitação' }).click();
  await expect(page.getByRole('alert').getByRole('button')).toBeVisible();
  await expect(page.getByRole('link', { name: 'Aprovar acesso' })).toBeVisible();
});

test('the navigation bar hides Reel destinations and icon controls, preserving Search and Direct', async ({ page }) => {
  const shortcuts = `
    <a href="/explore/search/">Pesquisar</a>
    <a class="shortcut" href="/reels/ID/">Clipe</a>
    <a class="shortcut" href="/reel/ID/">Clipe</a>
    <a class="shortcut" href="/reels/#">Reels</a>
    <a class="shortcut" href="https://instagram.com/reels/">Reels</a>
    <a href="/direct/inbox/">Direct</a>
    <button class="shortcut" aria-label="Reels">Abrir</button>
    <div class="shortcut" role="link" aria-label="Reels">Abrir</div>
    <div class="shortcut" role="link" style="min-height:44px"><span><svg aria-label="Reels" width="24" height="24"></svg></span></div>
  `;
  for (const container of ['nav', 'div role="navigation"', 'div role="tablist"', 'footer']) {
    const tag = container.split(' ')[0];
    await render(page, '/', `<${container}>${shortcuts}</${tag}>`);
    const reelControls = page.locator('.shortcut');
    await expect(reelControls).toHaveCount(7);
    for (const control of await reelControls.all()) {
      await expect(control, container).toBeHidden();
    }
    await expect(page.getByRole('link', { name: 'Pesquisar' })).toBeVisible();
    await expect(page.getByRole('link', { name: 'Direct' })).toBeVisible();
  }
});

test('a plain shortcut row hides the whole Reels control even when the site moves it', async ({ page }) => {
  await render(page, '/direct/inbox/', `
    <div id="shortcuts">
      <a href="/explore/search/">Pesquisar</a>
      <div id="reels" role="link" tabindex="0" style="min-height:44px">
        <span><svg aria-label="Reels" width="24" height="24"></svg></span>
      </div>
      <a href="/direct/inbox/">Direct</a>
    </div>
  `);
  const target = page.locator('#reels');
  await expect(target).toBeHidden();
  await target.evaluate(node => node.parentElement.prepend(node));
  await expect(target).toBeHidden();
  await expect(page.locator('#shortcuts a:visible')).toHaveCount(2);
  // Recycling the same control for another destination must undo the hiding.
  await target.locator('svg').evaluate(icon => icon.setAttribute('aria-label', 'Pesquisar'));
  await expect(target).toBeVisible();
});

test('Reel icons inside messages, post links and notifications do not turn them into navigation shortcuts', async ({ page }) => {
  for (const path of ['/direct/t/42/', '/accounts/activity/', '/']) {
    await render(page, path, `
      <div role="log">
        <a href="/reel/ID/" role="link"><svg aria-label="Reels" width="24" height="24"></svg>Vídeo recebido</a>
      </div>
      <article>
        <a href="/p/ID/"><time>Hoje</time> Foto</a>
        <a href="/reels/ID/"><svg aria-label="Reels" width="24" height="24"></svg>Clipe no comentário</a>
      </article>
      <ul>
        <li><a href="/reel/ID/"><svg aria-label="Reels" width="24" height="24"></svg>Nova curtida</a></li>
      </ul>
    `);
    await expect(page.locator('a:visible')).toHaveCount(4);
    await expect(page.locator('a svg:visible')).toHaveCount(3);
  }
});

test('the five-item shortcut row only hides an unlabeled icon between Search and Direct', async ({ page }) => {
  await render(page, '/', `
    <div id="row">
      <div><a href="/">Início</a></div>
      <div><a href="/explore/">Pesquisar</a></div>
      <div><button style="min-height:44px"><svg width="24" height="24"></svg></button></div>
      <div><a href="/direct/inbox/">Direct</a></div>
      <div><a href="/ana/">Perfil</a></div>
    </div>
  `);
  const center = page.locator('#row button');
  await expect(center).toBeHidden();
  await expect(page.locator('#row a:visible')).toHaveCount(4);
  // The site sometimes places a different action in the same slot.
  await center.evaluate(button => button.setAttribute('aria-label', 'Criar'));
  await expect(page.getByRole('button', { name: 'Criar' })).toBeVisible();
});

test('profile and Explore hide Reel tabs without losing posts, search or Stories', async ({ page }) => {
  for (const suffix of ['', '?hl=pt']) {
    await render(page, '/ana/', `
      <header>
        <a class="reels" href="/ana/reels/${suffix}">Reels</a>
        <a id="story" href="/stories/ana/1/">Story</a>
      </header>
      <a class="reels" role="tab" href="/ana/reels/${suffix}">Reels</a>
      <a id="posts" role="tab" href="/ana/">Publicações</a>
      <nav>
        <a class="reels" href="/explore/reels/${suffix}">Clipes</a>
        <a id="search" href="/explore/search/">Pesquisa</a>
      </nav>
    `);
    await expect(page.locator('.reels')).toHaveCount(3);
    await expect(page.locator('.reels:visible')).toHaveCount(0);
    for (const id of ['posts', 'search', 'story']) {
      await expect(page.locator('#' + id)).toBeVisible();
    }
  }
});

test('Explore and profile grids hide Reel previews, keeping normal photo and video posts', async ({ page }) => {
  for (const role of ['grid', 'gridcell']) {
    await render(page, role === 'grid' ? '/explore/' : '/ana/', `
      <section role="${role}">
        <a href="/reel/ID/"><img width="60" height="60" alt="Reel"></a>
        <a href="/reels/ID/"><video width="60" height="60"></video></a>
        <a href="/ana/reel/ID/"><span><img width="60" height="60" alt="Reel"></span></a>
        <a href="/p/PHOTO/"><img width="60" height="60" alt="Foto"></a>
        <a href="/p/POST/"><video width="60" height="60"></video></a>
      </section>
    `);
    await expect(page.locator('section a:visible')).toHaveCount(2);
    await expect(page.locator('a[href="/p/PHOTO/"] img')).toBeVisible();
    await expect(page.locator('a[href="/p/POST/"] video')).toBeVisible();
  }
});

test('thumbnails in Direct and notifications remain visible, including a nested message grid', async ({ page }) => {
  await render(page, '/direct/t/42/', `
    <div role="log">
      <div role="grid"><div role="gridcell">
        <a href="/reel/ID/"><img width="60" height="60" alt="Recebido"></a>
        <a href="/reels/ID/"><video width="60" height="60"></video></a>
      </div></div>
    </div>
  `);
  await expect(page.locator('[role=log] a:visible')).toHaveCount(2);
  await expect(page.locator('[role=log] img')).toBeVisible();
  await expect(page.locator('[role=log] video')).toBeVisible();

  await render(page, '/accounts/activity/', `
    <ul><li><a href="/reel/ID/"><img width="60" height="60" alt="Clipe">Nova curtida</a></li></ul>
  `);
  await expect(page.getByRole('link', { name: /Nova curtida/ })).toBeVisible();
  await expect(page.locator('li img')).toBeVisible();
});

test('a feed mounted after Direct uses the original document stylesheet', async ({ page }) => {
  await render(page, '/direct/inbox/', `
    <button id="home">Início</button>
    <article id="outside"><a href="/reel/ID/"><time>Hoje</time></a>Mensagem</article>
  `);
  // Simulate an in-document transition. Do not reinstall the rules for "/".
  await page.evaluate(() => {
    document.querySelector('#home').onclick = () => {
      const feed = document.createElement('div');
      feed.setAttribute('role', 'feed');
      feed.innerHTML = `
        <article id="clip"><a href="/reel/ID/"><time>Hoje</time></a>Reel</article>
        <article id="photo"><a href="/p/ID/"><time>Hoje</time></a>Foto</article>
      `;
      document.querySelector('main').append(feed);
    };
  });
  await page.locator('#home').click();
  await expect(page.locator('#clip')).toHaveCount(1);
  await expect(page.locator('#clip')).toBeHidden();
  await expect(page.locator('#photo')).toBeVisible();
  await expect(page.locator('#outside a')).toBeVisible();
});

test.describe('mobile hit testing', () => {
  test.use({ hasTouch: true });

  test('tapping the old Reels position does not trigger its handler after filtering', async ({ page }) => {
    await page.setContent(`
      <meta name="viewport" content="width=device-width, initial-scale=1">
      <style>
        nav { position: fixed; bottom: 0; inset-inline: 0; display: flex; height: 56px; }
        button { flex: 1; }
      </style>
      <nav>
        <button>Pesquisar</button>
        <button id="reel"><svg aria-label="Reels" width="24" height="24"></svg></button>
        <button>Direct</button>
      </nav>
    `);
    const button = page.locator('#reel');
    await button.evaluate(node => {
      node.dataset.activations = '0';
      node.addEventListener('click', () => node.dataset.activations++);
      document.body.dataset.clicks = '0';
      document.addEventListener('click', () => document.body.dataset.clicks++);
    });
    const box = await button.boundingBox();
    expect(box).not.toBeNull();
    const x = box.x + box.width / 2;
    const y = box.y + box.height / 2;
    await page.mouse.click(x, y);
    await expect(button).toHaveAttribute('data-activations', '1');

    await applySelectors(page, '/');
    await expect(button).toBeHidden();
    await page.touchscreen.tap(x, y);
    await expect(page.locator('body')).toHaveAttribute('data-clicks', '2');
    await expect(button).toHaveAttribute('data-activations', '1');
  });
});
