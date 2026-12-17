// Nobuyomi website: latest release, copy button, screen tabs, accent picker.
(() => {
  "use strict";

  const REPO = "Shojoian/Nobu";
  const RELEASES = `https://github.com/${REPO}/releases/latest`;

  const toast = document.querySelector(".toast");
  let toastTimer;
  function showToast(text) {
    toast.textContent = text;
    toast.classList.add("show");
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => toast.classList.remove("show"), 2000);
  }

  // ---- Latest release: point the download buttons straight at the IPA ----
  function formatSize(bytes) {
    if (!bytes) return "";
    return `${(bytes / 1048576).toFixed(0)} MB`;
  }

  function applyRelease(release) {
    const ipa = (release.assets || []).find((a) => /\.ipa$/i.test(a.name));
    const version = (release.tag_name || "").replace(/^v/, "");
    const date = release.published_at
      ? new Date(release.published_at).toLocaleDateString(undefined, { year: "numeric", month: "long", day: "numeric" })
      : "";
    const pageURL = release.html_url && release.html_url.startsWith(`https://github.com/${REPO}/`) ? release.html_url : RELEASES;

    if (ipa && ipa.browser_download_url && ipa.browser_download_url.startsWith(`https://github.com/${REPO}/releases/download/`)) {
      document.querySelectorAll("[data-ipa-link]").forEach((a) => { a.href = ipa.browser_download_url; });
    }
    document.querySelectorAll("[data-release-link]").forEach((a) => { a.href = pageURL; });
    if (version) {
      document.querySelectorAll("[data-release-short]").forEach((el) => { el.textContent = `Version ${version}`; });
      document.querySelectorAll("[data-release-eyebrow]").forEach((el) => { el.textContent = `Version ${version} is out`; });
      document.querySelectorAll("[data-release-line]").forEach((el) => {
        el.textContent = "";
        const strong = document.createElement("strong");
        strong.textContent = `Version ${version}`;
        el.append(strong, date ? `, released ${date}. ` : ". ");
        const link = document.createElement("a");
        link.href = pageURL;
        link.textContent = "What's new";
        el.append(link);
      });
    }
    if (ipa) {
      document.querySelectorAll("[data-release-size]").forEach((el) => {
        el.textContent = `Unsigned · ${formatSize(ipa.size)}`;
      });
    }
  }

  fetch(`https://api.github.com/repos/${REPO}/releases/latest`, { headers: { Accept: "application/vnd.github+json" } })
    .then((r) => (r.ok ? r.json() : Promise.reject(r.status)))
    .then(applyRelease)
    .catch(() => { /* Buttons keep pointing at the Releases page. */ });

  // ---- Copy the source address ----
  document.querySelectorAll("[data-copy]").forEach((button) => {
    button.addEventListener("click", async () => {
      const text = document.querySelector(button.dataset.copy).textContent.trim();
      try {
        await navigator.clipboard.writeText(text);
        showToast("Source address copied");
      } catch {
        const range = document.createRange();
        range.selectNodeContents(document.querySelector(button.dataset.copy));
        const sel = window.getSelection();
        sel.removeAllRanges();
        sel.addRange(range);
        showToast("Selected. Copy it from the menu.");
      }
    });
  });

  // ---- Screen tabs ----
  const tabs = Array.from(document.querySelectorAll('.screens-tabs [role="tab"]'));
  function select(tab, focus) {
    tabs.forEach((t) => {
      const on = t === tab;
      t.setAttribute("aria-selected", String(on));
      t.tabIndex = on ? 0 : -1;
      const panel = document.getElementById(t.getAttribute("aria-controls"));
      panel.hidden = !on;
      if (on) panel.classList.add("in");
    });
    if (focus) tab.focus();
  }
  tabs.forEach((tab, i) => {
    tab.tabIndex = i === 0 ? 0 : -1;
    tab.addEventListener("click", () => select(tab, false));
    tab.addEventListener("keydown", (e) => {
      const d = e.key === "ArrowRight" ? 1 : e.key === "ArrowLeft" ? -1 : 0;
      if (d) { e.preventDefault(); select(tabs[(i + d + tabs.length) % tabs.length], true); }
    });
  });

  // ---- Accent color ----
  const root = document.documentElement;
  const swatches = document.querySelectorAll(".swatch");
  function setAccent(sw) {
    root.style.setProperty("--accent", sw.dataset.accent);
    root.style.setProperty("--accent-2", sw.dataset.accent2);
    swatches.forEach((s) => s.setAttribute("aria-pressed", String(s === sw)));
    try { localStorage.setItem("nobu-accent", sw.dataset.accent); } catch { /* private mode */ }
  }
  swatches.forEach((sw) => sw.addEventListener("click", () => setAccent(sw)));
  try {
    const saved = localStorage.getItem("nobu-accent");
    const match = saved && Array.from(swatches).find((s) => s.dataset.accent === saved);
    if (match) setAccent(match);
  } catch { /* ignore */ }

  // ---- Reveal on scroll ----
  const reveals = document.querySelectorAll(".reveal");
  if ("IntersectionObserver" in window) {
    const io = new IntersectionObserver((entries) => {
      entries.forEach((e) => { if (e.isIntersecting) { e.target.classList.add("in"); io.unobserve(e.target); } });
    }, { rootMargin: "0px 0px -8% 0px" });
    reveals.forEach((el) => io.observe(el));
  } else {
    reveals.forEach((el) => el.classList.add("in"));
  }
})();
