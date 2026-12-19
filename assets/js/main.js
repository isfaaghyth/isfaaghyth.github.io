(() => {
  const root = document.documentElement;

  // Theme toggle — the initial theme is set by an inline script in <head>.
  const toggle = document.getElementById("theme-toggle");
  if (toggle) {
    toggle.addEventListener("click", () => {
      const next = root.getAttribute("data-theme") === "dark" ? "light" : "dark";
      root.setAttribute("data-theme", next);
      try {
        localStorage.setItem("theme", next);
      } catch (e) {}
    });
  }

  // Time-boxed card badges: data-from / data-until are inclusive Jakarta dates
  const day = (d, end) => Date.parse(`${d}T${end ? "23:59:59.999" : "00:00:00"}+07:00`);
  const now = Date.now();
  document.querySelectorAll(".slide-badge[data-from], .slide-badge[data-until]").forEach((el) => {
    const { from, until } = el.dataset;
    el.hidden = (from && now < day(from, false)) || (until && now > day(until, true));
  });

  // Close the mobile menu after picking a link
  const menuTrigger = document.getElementById("menu-trigger");
  if (menuTrigger) {
    document.querySelectorAll(".menu-link").forEach((link) =>
      link.addEventListener("click", () => (menuTrigger.checked = false))
    );
  }

  // Table of contents for posts: built from h2/h3, highlights the section in view
  const toc = document.querySelector(".toc");
  const headings = toc
    ? [...document.querySelectorAll(".post .prose h2[id], .post .prose h3[id]")]
    : [];
  if (toc && headings.length >= 2) {
    const list = toc.querySelector(".toc-list");
    const links = headings.map((h) => {
      const li = document.createElement("li");
      li.className = `toc-item toc-${h.tagName.toLowerCase()}`;
      const a = document.createElement("a");
      a.className = "toc-link";
      a.href = `#${h.id}`;
      a.textContent = h.textContent.trim();
      li.appendChild(a);
      list.appendChild(li);
      return a;
    });
    toc.hidden = false;

    let pinned = -1; // index chosen by click, kept until the reader scrolls again

    const mark = (current) =>
      links.forEach((a, i) => {
        a.classList.toggle("active", i === current);
        if (i === current) a.setAttribute("aria-current", "location");
        else a.removeAttribute("aria-current");
      });

    const setActive = () => {
      if (pinned >= 0) return mark(pinned);
      const offset = 140;
      let current = 0;
      headings.forEach((h, i) => {
        if (h.getBoundingClientRect().top - offset <= 0) current = i;
      });
      // At the very bottom, the last heading may never reach the top
      if (window.innerHeight + window.scrollY >= document.documentElement.scrollHeight - 2) {
        current = headings.length - 1;
      }
      mark(current);
    };

    links.forEach((a, i) => a.addEventListener("click", () => {
      pinned = i;
      mark(i);
    }));
    const unpin = () => (pinned = -1);
    ["wheel", "touchmove", "keydown"].forEach((type) =>
      window.addEventListener(type, unpin, { passive: true })
    );
    window.addEventListener("scroll", setActive, { passive: true });
    window.addEventListener("resize", setActive);
    setActive();
  }

  // "Load more" for long card grids (e.g. home slides). Without JS everything shows.
  document.querySelectorAll(".load-more[data-target]").forEach((button) => {
    const grid = document.getElementById(button.dataset.target);
    if (!grid) return;
    const limit = Number(grid.dataset.collapse) || 3;
    const extra = [...grid.children].slice(limit);
    const setOpen = (open) => {
      extra.forEach((item) => (item.hidden = !open));
      button.textContent = open ? "Show less" : "Load more";
      button.setAttribute("aria-expanded", String(open));
    };
    button.addEventListener("click", () =>
      setOpen(button.getAttribute("aria-expanded") !== "true")
    );
    setOpen(false);
    button.hidden = false;
  });

  // Back to top button
  const backToTop = document.getElementById("back-to-top");
  if (backToTop) {
    const update = () => backToTop.classList.toggle("visible", window.scrollY > 400);
    window.addEventListener("scroll", update, { passive: true });
    update();
    backToTop.addEventListener("click", () => window.scrollTo({ top: 0, behavior: "smooth" }));
  }
})();
