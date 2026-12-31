// WKUserScript runs at document start in an isolated world, main frame only.
(() => {
  "use strict";
  const appHosts = new Set(["instagram.com", "www.instagram.com", "m.instagram.com"]);
  if (location.protocol !== "https:" || !appHosts.has(location.hostname) || location.port) return;
  const shimHosts = new Set(["l.instagram.com", "lm.instagram.com"]);
  const reserved = new Set(["direct", "stories", "p", "tv", "accounts", "tags"]);
  const isReel = part => part === "reel" || part === "reels";

  function partsOf(url) {
    const parts = [];
    const path = decodeURIComponent(url.pathname).toLowerCase().replaceAll("\\", "/");
    for (const part of path.split("/")) {
      if (part === "..") parts.pop();
      else if (part && part !== ".") parts.push(part);
    }
    return parts;
  }

  function linksToReel(raw, depth = 0) {
    if (!raw) return false;
    try {
      const url = new URL(raw, document.baseURI);
      if (shimHosts.has(url.hostname)) {
        return depth < 2 && linksToReel(url.searchParams.get("u"), depth + 1);
      }
      if (!appHosts.has(url.hostname)) return false;
      const [first, second] = partsOf(url);
      return isReel(first) || (!reserved.has(first) && isReel(second));
    } catch {
      return false;
    }
  }

  const notify = event => window.webkit?.messageHandlers?.intervalo?.postMessage(event);
  const hidden = "data-intervalo-hidden";
  const shared = "data-intervalo-shared";
  const blocked = "data-intervalo-blocked";
  const style = document.createElement("style");
  style.textContent = [
    "[" + hidden + "] { display:none !important }",
    "html[" + blocked + "] { visibility:hidden !important }",
    "a[" + shared + "] > * { display:none !important }",
    "a[" + shared + "] { display:inline-block !important; color:inherit !important; font-size:0 !important; height:auto !important; background-image:none !important }",
    "a[" + shared + "]::before { content:'Reel bloqueado'; font:500 14px system-ui; padding:8px; display:block }"
  ].join("\n");

  let currentPath;
  let inDirect = false;
  let inStories = false;
  function checkRoute() {
    const root = document.documentElement;
    if (!root) return;
    if (!style.isConnected) (document.head || root).append(style);
    if (currentPath === location.pathname) return;
    currentPath = location.pathname;
    inDirect = /^\/direct(?:\/|$)/i.test(currentPath);
    inStories = /^\/stories(?:\/|$)/i.test(currentPath);
    const forbidden = linksToReel(location.href);
    root.toggleAttribute(blocked, forbidden);
    if (forbidden) {
      document.querySelectorAll("video").forEach(video => video.pause());
      notify("blocked");
      return;
    }
    scan(root);
  }

  // Restrict label heuristics to controls. Never examine conversation text.
  const control = 'button,[role="button"],[role="tab"],[role="link"],a[href]';
  const candidate = 'a[href],[aria-label],[' + shared + '],[' + hidden + ']';
  function markedControl(node) {
    if (!node.matches(control)) return false;
    const isLabel = label => /^(reels?|vídeos? do reels|watch reels|ver reels)$/i.test(label?.trim());
    if (isLabel(node.getAttribute("aria-label"))) return true;
    return Array.from(node.querySelectorAll("svg[aria-label]")).some(
      svg => isLabel(svg.getAttribute("aria-label")) && svg.closest(control) === node
    );
  }

  const previousLabels = new WeakMap();
  function filterLink(node) {
    const link = node.matches("a") && linksToReel(node.getAttribute("href"));
    const preview = link && inDirect && !node.closest('nav,[role="navigation"]') &&
      !/^\/reels?\/?$/i.test(node.pathname);
    node.toggleAttribute(shared, Boolean(preview));
    node.toggleAttribute(hidden, !preview && (link || markedControl(node)));
    // Give VoiceOver the same explanation as the visible placeholder. React
    // sometimes reuses the same link element for a different message.
    if (preview) {
      const label = node.getAttribute("aria-label");
      if (label !== "Reel bloqueado") {
        previousLabels.set(node, label);
        node.setAttribute("aria-label", "Reel bloqueado");
      }
    } else if (previousLabels.has(node)) {
      if (node.getAttribute("aria-label") === "Reel bloqueado") {
        const original = previousLabels.get(node);
        if (original === null) node.removeAttribute("aria-label");
        else node.setAttribute("aria-label", original);
      }
      previousLabels.delete(node);
    }
    if (preview || link) node.querySelectorAll("video").forEach(video => video.pause());
  }

  function filterPost(post) {
    let hide = false;
    if (!inDirect && !inStories) {
      const links = Array.from(post.querySelectorAll("a[href]"));
      // Prefer the timestamp permalink. A comment can link to an unrelated Reel.
      const timestamp = links.find(a => a.querySelector("time"));
      if (timestamp) {
        hide = linksToReel(timestamp.href);
      } else {
        const hasPost = links.some(a => /^\/(?:[^/]+\/)?p\/[^/]+/i.test(a.pathname));
        hide = !hasPost && links.some(a => linksToReel(a.href));
      }
    }
    post.toggleAttribute(hidden, hide);
    if (hide) post.querySelectorAll("video").forEach(video => video.pause());
  }

  function scan(root) {
    if (!(root instanceof Element)) return;
    const controls = new Set();
    const posts = new Set();
    const add = node => {
      const target = node.closest(control + ",[" + shared + "],[" + hidden + "]");
      if (target && !target.matches("article")) controls.add(target);
      const article = node.closest("article");
      if (article) posts.add(article);
    };
    add(root);
    root.querySelectorAll(candidate + ",article").forEach(add);
    controls.forEach(filterLink);
    posts.forEach(filterPost);
  }

  new MutationObserver(records => {
    checkRoute();
    const roots = new Set();
    for (const record of records) {
      if (record.type === "attributes") roots.add(record.target);
      for (const node of record.addedNodes) {
        if (node.nodeType === Node.ELEMENT_NODE) roots.add(node);
      }
      if (record.removedNodes.length && record.target instanceof Element) {
        const container = record.target.closest("article," + control);
        if (container) roots.add(container);
      }
    }
    for (const node of roots) {
      if (node.isConnected && !roots.has(node.parentElement)) scan(node);
    }
  }).observe(document, {
    childList: true, subtree: true, attributes: true,
    attributeFilter: ["href", "aria-label", "role"]
  });

  function guardLink(event) {
    const el = event.target instanceof Element ? event.target.closest(control) : null;
    if (!el || (!linksToReel(el.getAttribute("href")) && !markedControl(el))) return;
    event.preventDefault();
    event.stopImmediatePropagation();
    notify("attempt");
  }

  for (const name of ["click", "auxclick", "contextmenu"]) {
    window.addEventListener(name, guardLink, true);
  }
  document.addEventListener("play", event => {
    const video = event.target;
    if (!(video instanceof HTMLVideoElement)) return;
    if (linksToReel(location.href) || video.closest("[" + hidden + "],[" + shared + "]")) {
      video.pause();
    }
  }, true);
  // pushState/replaceState may have no associated mutation or popstate.
  // This isolated world cannot monkey-patch the page's History object.
  window.addEventListener("popstate", checkRoute);
  window.addEventListener("pageshow", checkRoute);
  document.addEventListener("visibilitychange", checkRoute);
  setInterval(() => { if (!document.hidden) checkRoute(); }, 300);
  checkRoute();
})();
