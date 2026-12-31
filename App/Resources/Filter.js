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

  function reelTarget(raw, depth = 0) {
    if (!raw) return false;
    try {
      const url = new URL(raw, document.baseURI);
      if (shimHosts.has(url.hostname)) {
        return depth < 2 && reelTarget(url.searchParams.get("u"), depth + 1);
      }
      if (!appHosts.has(url.hostname)) return false;
      const [first, second] = partsOf(url);
      return isReel(first) || (!reserved.has(first) && isReel(second)) ? url : null;
    } catch {
      return false;
    }
  }

  const linksToReel = raw => Boolean(reelTarget(raw));

  // Only the dedicated WKWebView sets this constant, in its isolated world.
  // The native delegate pins the URL. Stop vertical paging and secondary
  // players here too, including in-page transitions without a network load.
  if (typeof intervaloSinglePost !== "undefined" && intervaloSinglePost) {
    const cancel = event => {
      event.preventDefault();
      event.stopImmediatePropagation();
    };
    for (const name of ["wheel", "touchmove"]) {
      window.addEventListener(name, cancel, { capture: true, passive: false });
    }
    window.addEventListener("keydown", event => {
      if (["PageDown", "PageUp", "ArrowUp", "ArrowDown", "Home", "End"].includes(event.key)) cancel(event);
    }, true);
    window.addEventListener("click", event => {
      if (event.target instanceof Element && event.target.closest("a[href]")) cancel(event);
    }, true);
    let player;
    document.addEventListener("play", event => {
      const video = event.target;
      if (!(video instanceof HTMLVideoElement)) return;
      const post = video.closest("article");
      const code = location.pathname.split("/").filter(Boolean).at(-1);
      // Audio, profile and comment links need not refer to the playing post.
      const links = post ? Array.from(post.querySelectorAll("a[href]")) : [];
      const permalink = links.find(link => link.querySelector("time")) ||
        (links.length === 1 ? links[0] : null);
      const otherPost = permalink && linksToReel(permalink.href) &&
        /\/reels?\/[\w-]+\/?$/i.test(permalink.pathname) &&
        permalink.pathname.split("/").filter(Boolean).at(-1) !== code;
      if (otherPost || (player?.isConnected && player !== video)) video.pause();
      else player = video;
    }, true);
    return;
  }

  const notify = event => window.webkit?.messageHandlers?.intervalo?.postMessage(event);
  const hidden = "data-intervalo-hidden";
  const blocked = "data-intervalo-blocked";
  const style = document.createElement("style");
  style.textContent = [
    "[" + hidden + "] { display:none !important }",
    "html[" + blocked + "] { visibility:hidden !important }"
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
  const candidate = 'a[href],[aria-label],[' + hidden + ']';
  function markedControl(node) {
    if (!node.matches(control)) return false;
    const isLabel = label => /^(reels?|vídeos? do reels|watch reels|ver reels)$/i.test(label?.trim());
    if (isLabel(node.getAttribute("aria-label"))) return true;
    return Array.from(node.querySelectorAll("svg[aria-label]")).some(
      svg => isLabel(svg.getAttribute("aria-label")) && svg.closest(control) === node
    );
  }

  // Keep real message previews and their original accessible labels. Only a
  // direct tap on a post link can open the native single-post sheet.
  function messageLink(node) {
    if (!/^\/direct\/t\/[^/]+(?:\/|$)/i.test(location.pathname) ||
        !node.matches("a[href]") || node.closest('nav,[role="navigation"]')) return false;
    const url = reelTarget(node.getAttribute("href"));
    if (!url) return false;
    const parts = partsOf(url);
    return (parts.length === 2 || parts.length === 3) && isReel(parts.at(-2)) &&
      !["reels", "reel", "audio", "create", "topics", "trending"].includes(parts.at(-1));
  }

  function filterLink(node) {
    const link = node.matches("a") && linksToReel(node.getAttribute("href"));
    const anchor = node.closest("a[href]");
    const hide = (link || markedControl(node)) && !(anchor && messageLink(anchor));
    node.toggleAttribute(hidden, hide);
    if (hide) node.querySelectorAll("video").forEach(video => video.pause());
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
      const target = node.closest(control + ",[" + hidden + "]");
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
    const anchor = event.target instanceof Element ? event.target.closest("a[href]") : null;
    if (event.type === "click" && event.isTrusted && anchor && messageLink(anchor)) {
      // Suppress in-page routing but keep the default link activation. WebKit
      // passes the destination to the native navigation delegate, not the bridge.
      event.stopImmediatePropagation();
      return;
    }
    const el = anchor || (event.target instanceof Element ? event.target.closest(control) : null);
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
    if (linksToReel(location.href) || video.closest("[" + hidden + "]")) {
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
