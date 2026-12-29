(() => {
  // Click-to-copy buttons for snippets and code tabs
  const copyText = (text, btn) => {
    const label = btn.getAttribute('data-label') || 'Copy';
    const done = () => {
      btn.textContent = 'Copied';
      btn.classList.add('is-copied');
      window.setTimeout(() => {
        btn.textContent = label;
        btn.classList.remove('is-copied');
      }, 1300);
    };
    if (navigator.clipboard && navigator.clipboard.writeText) {
      navigator.clipboard.writeText(text).then(done).catch(done);
    } else {
      done();
    }
  };

  document.querySelectorAll('[data-copy]').forEach((btn) => {
    btn.addEventListener('click', () => {
      copyText(btn.getAttribute('data-copy') || '', btn);
    });
  });

  // Mascot click-to-dash micro-interaction
  const mascotBtn = document.querySelector('[data-mascot-dash]');
  const quipEl = document.querySelector('[data-mascot-quip]');
  const quips = [
    '~1 µs fuzzy rank!',
    '0% idle CPU. Nap mode engaged.',
    'Halo engaged',
    'Zoom! Apps open before you blink.',
    'Pure Blood. Zero Electron.',
    'Click me again, I dare you.',
  ];
  let quipIndex = 0;
  if (mascotBtn) {
    mascotBtn.addEventListener('click', () => {
      mascotBtn.classList.remove('is-dashing');
      void mascotBtn.offsetWidth;
      mascotBtn.classList.add('is-dashing');
      if (quipEl) {
        quipEl.textContent = quips[quipIndex % quips.length];
        quipIndex += 1;
        quipEl.classList.add('is-flash');
        window.setTimeout(() => quipEl.classList.remove('is-flash'), 900);
      }
      window.setTimeout(() => mascotBtn.classList.remove('is-dashing'), 560);
    });
  }

  // Extensions tabbed code showcase
  document.querySelectorAll('[data-code-tabs]').forEach((root) => {
    const tabs = root.querySelectorAll('[data-tab]');
    const panels = root.querySelectorAll('[data-panel]');
    const copyBtn = root.querySelector('[data-tab-copy]');

    const activate = (id) => {
      tabs.forEach((tab) => {
        const active = tab.getAttribute('data-tab') === id;
        tab.classList.toggle('is-active', active);
        tab.setAttribute('aria-selected', active ? 'true' : 'false');
      });
      panels.forEach((panel) => {
        panel.hidden = panel.getAttribute('data-panel') !== id;
      });
    };

    tabs.forEach((tab) => {
      tab.addEventListener('click', () => activate(tab.getAttribute('data-tab') || ''));
    });

    if (copyBtn) {
      copyBtn.addEventListener('click', () => {
        const visible = root.querySelector('[data-panel]:not([hidden]) code');
        copyText(visible ? visible.textContent || '' : '', copyBtn);
      });
    }
  });

  // Mobile docs sidebar toggle
  const navToggle = document.querySelector('[data-nav-toggle]');
  const sidebar = document.querySelector('[data-docs-sidebar]');
  if (navToggle && sidebar) {
    navToggle.addEventListener('click', () => {
      const open = sidebar.classList.toggle('is-open');
      navToggle.setAttribute('aria-expanded', open ? 'true' : 'false');
    });
    sidebar.querySelectorAll('a').forEach((link) => {
      link.addEventListener('click', () => {
        sidebar.classList.remove('is-open');
        navToggle.setAttribute('aria-expanded', 'false');
      });
    });
  }

  // Interactive Heme Launcher Demo
  const launcher = document.querySelector('[data-launcher]');
  if (launcher) {
    const input = launcher.querySelector('[data-launcher-input]');
    const list = launcher.querySelector('[data-launcher-results]');
    const toast = launcher.querySelector('[data-launcher-toast]');
    const footLeft = launcher.querySelector('[data-launcher-hint]');
    const chips = launcher.querySelectorAll('[data-demo-query]');

    const apps = [
      { id: 'safari', title: 'Safari', sub: 'Applications', badge: 'S', kind: 'app', running: true, score: 90, keywords: ['saf', 'browser', 'web'] },
      { id: 'finder', title: 'Finder', sub: 'System', badge: 'F', kind: 'app', running: true, score: 86, keywords: ['find', 'files'] },
      { id: 'vscode', title: 'Visual Studio Code', sub: 'Applications', badge: 'V', kind: 'app', running: true, score: 84, keywords: ['vsc', 'code', 'editor'] },
      { id: 'activity', title: 'Activity Monitor', sub: 'System/Applications/Utilities', badge: 'A', kind: 'app', running: false, score: 70, keywords: ['am', 'cpu', 'mem'] },
      { id: 'terminal', title: 'Terminal', sub: 'System/Applications/Utilities', badge: '>', kind: 'app', running: true, score: 82, keywords: ['term', 'shell', 'zsh'] },
      { id: 'notes', title: 'Notes', sub: 'Applications', badge: 'N', kind: 'app', running: false, score: 66, keywords: ['notes', 'write'] },
      { id: 'settings', title: 'System Settings', sub: 'System', badge: 'Sy', kind: 'app', running: false, score: 64, keywords: ['prefs', 'config'] },
      { id: 'mail', title: 'Mail', sub: 'Applications', badge: 'M', kind: 'app', running: false, score: 58, keywords: ['email'] },
      { id: 'messages', title: 'Messages', sub: 'Applications', badge: 'Ms', kind: 'app', running: false, score: 60, keywords: ['sms', 'chat'] },
      { id: 'ext-bm', title: 'Search Bookmarks', sub: 'Bookmarks · Lua extension', badge: 'bm', kind: 'ext', tag: 'Lua', score: 75, fill: 'bm ', keywords: ['bm', 'bookmark', 'links'] },
      { id: 'ext-gh', title: 'Search GitHub Repositories', sub: 'GitHub · Built in', badge: 'gh', kind: 'ext', tag: 'gh', score: 72, fill: 'gh ', keywords: ['gh', 'github', 'repo'] },
      { id: 'clip', title: 'Clipboard History', sub: 'Heme', badge: 'Cl', kind: 'ext', tag: 'clip', score: 74, fill: 'clip ', keywords: ['clip', 'clipboard', 'paste', 'history'] },
    ];

    const bookmarks = [
      { id: 'bm-1', title: 'Heme Handbook', sub: 'https://heme.srcery.computer/docs/', badge: 'H', kind: 'ext', tag: 'Open', toast: 'Opened Heme Handbook in browser' },
      { id: 'bm-2', title: 'Blood Language', sub: 'https://blood-lang.org', badge: 'B', kind: 'ext', tag: 'Open', toast: 'Opened blood-lang.org in browser' },
      { id: 'bm-3', title: 'Rubric SSG', sub: 'https://rubric.srcery.computer/', badge: 'R', kind: 'ext', tag: 'Open', toast: 'Opened rubric.srcery.computer in browser' },
      { id: 'bm-4', title: 'xchrisbailey/heme', sub: 'https://github.com/xchrisbailey/heme', badge: 'G', kind: 'ext', tag: 'Copy URL', toast: 'Copied https://github.com/xchrisbailey/heme' },
    ];

    const repos = [
      { id: 'gh-1', title: 'xchrisbailey/heme', sub: 'Native Liquid Glass macOS launcher in Blood', badge: 'H', kind: 'ext', tag: 'Blood', toast: 'Opened xchrisbailey/heme detail view' },
      { id: 'gh-2', title: 'xchrisbailey/rubric', sub: 'Fast single-binary static site generator in Blood', badge: 'R', kind: 'ext', tag: 'Blood', toast: 'Opened xchrisbailey/rubric detail view' },
      { id: 'gh-3', title: 'xchrisbailey/bsparkle', sub: 'Pure-Blood Ed25519 self-updater for macOS apps', badge: 'b', kind: 'ext', tag: 'Blood', toast: 'Opened xchrisbailey/bsparkle detail view' },
    ];

    const clips = [
      { id: 'clip-1', title: 'git rebase -i origin/main', sub: 'Terminal', badge: 'Cl', kind: 'ext', tag: 'Pinned', toast: 'Pasted into the app you were using' },
      { id: 'clip-2', title: 'https://heme.srcery.computer/docs/', sub: 'Safari', badge: 'U', kind: 'ext', tag: '2m ago', toast: 'Pasted into the app you were using' },
      { id: 'clip-3', title: 'Image 1440×900', sub: 'Preview', badge: 'Im', kind: 'ext', tag: '5m ago', toast: 'Pasted into the app you were using' },
      { id: 'clip-4', title: '2 files: README.md…', sub: 'Finder', badge: 'Fi', kind: 'ext', tag: '6m ago', toast: 'Pasted into the app you were using' },
    ];

    const unitFactors = {
      mm: ['len', 0.001], cm: ['len', 0.01], m: ['len', 1], km: ['len', 1000],
      in: ['len', 0.0254], ft: ['len', 0.3048], yd: ['len', 0.9144], mi: ['len', 1609.344],
      g: ['mass', 1], kg: ['mass', 1000], oz: ['mass', 28.349523], lb: ['mass', 453.59237],
      b: ['data', 1], kb: ['data', 1000], mb: ['data', 1e6], gb: ['data', 1e9], tb: ['data', 1e12],
    };

    const convertUnits = (expr) => {
      const m = expr.trim().toLowerCase().match(/^(-?\d+(?:\.\d+)?)\s*([a-z]+)\s+(?:to|in)\s+([a-z]+)$/);
      if (!m) return null;
      const val = parseFloat(m[1]);
      const from = m[2];
      const to = m[3];
      if (['c', 'f', 'k'].includes(from) && ['c', 'f', 'k'].includes(to)) {
        const c = from === 'c' ? val : from === 'f' ? (val - 32) * (5 / 9) : val - 273.15;
        const out = to === 'c' ? c : to === 'f' ? c * (9 / 5) + 32 : c + 273.15;
        return `${Number(out.toPrecision(7))} ${to === 'k' ? 'K' : `°${to.toUpperCase()}`}`;
      }
      const f = unitFactors[from];
      const t = unitFactors[to];
      if (!f || !t || f[0] !== t[0]) return null;
      const out = (val * f[1]) / t[1];
      return `${Number(out.toPrecision(7)).toLocaleString('en-US', { maximumFractionDigits: 10 })} ${f[0] === 'data' ? to.toUpperCase() : to}`;
    };

    // Arithmetic for the demo only; Heme's own calculator does more.
    const calculate = (text) => {
      const src = text.toLowerCase().replace(/\s+of\s+/g, '*').replace(/[,\s]/g, '');
      if (!/^[\d.(-][\d.+\-*/^%()]*$/.test(src) || !/\d[+\-*/^%]+[\d(.]/.test(src)) return null;
      let at = 0;
      const eat = (ch) => src[at] === ch && (at += 1) > 0;
      const atom = () => {
        if (eat('(')) {
          const inner = sum();
          eat(')');
          return inner;
        }
        const num = src.slice(at).match(/^(\d+\.?\d*|\.\d+)/);
        if (!num) return { v: NaN };
        at += num[0].length;
        return eat('%') ? { v: parseFloat(num[0]) / 100, percent: true } : { v: parseFloat(num[0]) };
      };
      const power = () => {
        const base = atom();
        return eat('^') ? { v: base.v ** signed().v } : base;
      };
      const signed = () => (eat('-') ? { v: -signed().v } : power());
      const product = () => {
        let left = signed();
        for (;;) {
          if (eat('*')) left = { v: left.v * signed().v };
          else if (eat('/')) left = { v: left.v / signed().v };
          else return left;
        }
      };
      function sum() {
        let left = product();
        for (;;) {
          const sign = eat('+') ? 1 : eat('-') ? -1 : 0;
          if (!sign) return left;
          const right = product();
          // As on a pocket calculator, 200 + 10% adds a tenth of 200.
          const part = right.percent && !left.percent ? left.v * right.v : right.v;
          left = { v: left.v + sign * part, percent: left.percent && right.percent };
        }
      }
      const { v } = sum();
      if (at !== src.length || !Number.isFinite(v)) return null;
      return Number(v.toPrecision(12)).toLocaleString('en-US', { maximumFractionDigits: 10 });
    };

    const fuzzyScore = (needle, text) => {
      const q = needle.toLowerCase();
      const s = text.toLowerCase();
      if (!q) return 1;
      if (s === q) return 120;
      if (s.startsWith(q)) return 100 - (s.length - q.length) * 0.2;
      const words = s.split(/\s+/);
      const initials = words.map((w) => w[0] || '').join('');
      if (initials.startsWith(q)) return 88;
      const idx = s.indexOf(q);
      if (idx >= 0) return 72 - idx * 0.5;
      let qi = 0;
      let score = 0;
      for (let i = 0; i < s.length && qi < q.length; i += 1) {
        if (s[i] === q[qi]) {
          score += i === 0 || s[i - 1] === ' ' ? 8 : 4;
          qi += 1;
        }
      }
      return qi === q.length ? score : -1;
    };

    let currentRows = [];
    let selected = 0;
    let toastTimer = null;

    const showToast = (msg) => {
      if (!toast) return;
      toast.textContent = msg;
      toast.hidden = false;
      window.clearTimeout(toastTimer);
      toastTimer = window.setTimeout(() => {
        toast.hidden = true;
      }, 2400);
    };

    const setHints = (hints) => {
      if (!footLeft) return;
      footLeft.textContent = '';
      hints.forEach((h) => {
        const span = document.createElement('span');
        span.textContent = h;
        footLeft.appendChild(span);
      });
    };

    const computeRows = (raw) => {
      const q = raw.trimStart();
      const lower = q.toLowerCase();

      if (lower.startsWith('bm ') || lower === 'bm') {
        const sub = q.slice(2).trim();
        const hits = bookmarks.filter((b) => !sub || fuzzyScore(sub, `${b.title} ${b.sub}`) > 0);
        setHints(['Bookmarks (Lua)', '↵ Open', 'Esc Back']);
        return hits;
      }

      if (lower.startsWith('gh ') || lower === 'gh') {
        const sub = q.slice(2).trim();
        const hits = repos.filter((r) => !sub || fuzzyScore(sub, `${r.title} ${r.sub}`) > 0);
        setHints(['GitHub', '↵ Open', 'Esc Back']);
        return hits;
      }

      if (lower.startsWith('clip ') || lower === 'clip') {
        const sub = q.slice(4).trim();
        setHints(['Clipboard History', '↵ Paste', '⌘↵ Copy']);
        return clips.filter((c) => !sub || fuzzyScore(sub, `${c.title} ${c.sub}`) > 0);
      }

      const answer = convertUnits(q) || calculate(q);
      if (answer) {
        setHints(['↵ Copy answer', 'Esc Clear']);
        return [{ id: 'calc', title: answer, sub: q.trim(), badge: '=', kind: 'ext', tag: 'Copy', toast: `Copied ${answer}` }];
      }

      setHints(['↑↓ Move', '↵ Launch', 'Esc Clear']);

      const scored = apps
        .map((a) => {
          const hay = [a.title, ...(a.keywords || [])];
          let best = -1;
          hay.forEach((h) => {
            const sc = fuzzyScore(lower, h);
            if (sc > best) best = sc;
          });
          if (!lower) best = a.score;
          return { ...a, rank: best + (a.running ? 4 : 0) + a.score * 0.05 };
        })
        .filter((a) => a.rank > 0)
        .sort((a, b) => b.rank - a.rank)
        .slice(0, 5);

      if (lower.includes('dash') || lower.includes('heme') || lower.includes('halo')) {
        scored.unshift({
          id: 'easter-dash',
          title: 'Erythro-Dash Turbo Mode',
          sub: 'Halo polished · ~1 µs median · 0% idle CPU',
          badge: 'HD',
          kind: 'dash',
          tag: 'Zoom!',
          toast: 'Erythro-Dash engages halo overdrive',
        });
      }

      return scored.slice(0, 5);
    };

    const activateRow = (row) => {
      if (!row) return;
      if (row.fill) {
        input.value = row.fill;
        render();
        input.focus();
        return;
      }
      if (row.id === 'easter-dash' && mascotBtn) {
        mascotBtn.click();
      }
      showToast(row.toast || `Launched ${row.title}`);
    };

    const render = () => {
      currentRows = computeRows(input.value);
      if (selected >= currentRows.length) selected = Math.max(0, currentRows.length - 1);
      list.innerHTML = '';
      if (currentRows.length === 0) {
        const empty = document.createElement('li');
        empty.className = 'launcher-empty';
        empty.textContent = 'No matching apps or commands. Try “vsc”, “20% of 50”, or “clip”.';
        list.appendChild(empty);
        return;
      }
      currentRows.forEach((row, ix) => {
        const li = document.createElement('li');
        li.className = `launcher-row${ix === selected ? ' is-selected' : ''}`;
        li.setAttribute('role', 'option');
        li.setAttribute('aria-selected', ix === selected ? 'true' : 'false');

        const icon = document.createElement('div');
        icon.className = `launcher-icon${row.kind === 'ext' ? ' is-ext' : row.kind === 'dash' ? ' is-dash' : ''}`;
        icon.textContent = row.badge;

        const text = document.createElement('div');
        text.className = 'launcher-row-text';
        const title = document.createElement('div');
        title.className = 'launcher-row-title';
        title.textContent = row.title;
        const sub = document.createElement('div');
        sub.className = 'launcher-row-sub';
        sub.textContent = row.sub;
        text.appendChild(title);
        text.appendChild(sub);

        const meta = document.createElement('div');
        meta.className = 'launcher-row-meta';
        if (row.running) {
          const dot = document.createElement('span');
          dot.className = 'launcher-dot';
          dot.title = 'Running';
          meta.appendChild(dot);
        }
        if (row.tag) {
          const tag = document.createElement('span');
          tag.className = 'launcher-tag';
          tag.textContent = row.tag;
          meta.appendChild(tag);
        } else if (ix === selected) {
          const tag = document.createElement('span');
          tag.className = 'launcher-tag';
          tag.textContent = '↵';
          meta.appendChild(tag);
        }

        li.appendChild(icon);
        li.appendChild(text);
        li.appendChild(meta);

        li.addEventListener('mouseenter', () => {
          selected = ix;
          list.querySelectorAll('.launcher-row').forEach((el, j) => {
            el.classList.toggle('is-selected', j === selected);
            el.setAttribute('aria-selected', j === selected ? 'true' : 'false');
          });
        });
        li.addEventListener('click', () => activateRow(row));
        list.appendChild(li);
      });
    };

    input.addEventListener('input', () => {
      selected = 0;
      render();
    });

    input.addEventListener('keydown', (e) => {
      if (e.key === 'ArrowDown') {
        e.preventDefault();
        if (currentRows.length > 0) {
          selected = (selected + 1) % currentRows.length;
          render();
        }
      } else if (e.key === 'ArrowUp') {
        e.preventDefault();
        if (currentRows.length > 0) {
          selected = (selected - 1 + currentRows.length) % currentRows.length;
          render();
        }
      } else if (e.key === 'Enter') {
        e.preventDefault();
        activateRow(currentRows[selected]);
      } else if (e.key === 'Escape') {
        e.preventDefault();
        input.value = '';
        selected = 0;
        render();
      }
    });

    chips.forEach((chip) => {
      chip.addEventListener('click', () => {
        input.value = chip.getAttribute('data-demo-query') || '';
        selected = 0;
        render();
        input.focus();
      });
    });

    render();
  }
  // Extensions directory live search & category filter (synced with URL)
  const extDir = document.querySelector('[data-ext-directory]');
  if (extDir) {
    const searchInput = extDir.querySelector('[data-ext-search]');
    const chips = extDir.querySelectorAll('[data-ext-category]');
    const cards = extDir.querySelectorAll('[data-ext-card]');
    const emptyEl = extDir.querySelector('[data-ext-empty]');
    const resetBtn = extDir.querySelector('[data-ext-reset]');
    const validCategories = new Set(Array.from(chips, (c) => c.getAttribute('data-ext-category') || 'all'));
    let activeCategory = 'all';

    const syncChips = () => {
      chips.forEach((c) => {
        const on = (c.getAttribute('data-ext-category') || 'all') === activeCategory;
        c.classList.toggle('is-active', on);
        c.setAttribute('aria-selected', on ? 'true' : 'false');
      });
    };

    const writeUrl = () => {
      const params = new URLSearchParams();
      const q = (searchInput ? searchInput.value : '').trim();
      if (activeCategory && activeCategory !== 'all') params.set('category', activeCategory);
      if (q) params.set('q', q);
      const qs = params.toString();
      const next = qs ? `${window.location.pathname}?${qs}` : window.location.pathname;
      window.history.replaceState(null, '', next);
    };

    const applyFilter = () => {
      const q = (searchInput ? searchInput.value : '').trim().toLowerCase();
      let visible = 0;
      cards.forEach((card) => {
        const cat = card.getAttribute('data-category') || '';
        const haystack = (card.getAttribute('data-search') || '').toLowerCase();
        const catMatch = activeCategory === 'all' || cat === activeCategory;
        const textMatch = !q || haystack.includes(q);
        const show = catMatch && textMatch;
        card.hidden = !show;
        if (show) visible += 1;
      });
      if (emptyEl) emptyEl.hidden = visible > 0;
    };

    const readUrl = () => {
      const params = new URLSearchParams(window.location.search);
      const cat = params.get('category') || 'all';
      activeCategory = validCategories.has(cat) ? cat : 'all';
      if (searchInput) searchInput.value = params.get('q') || '';
      syncChips();
      applyFilter();
    };

    if (searchInput) {
      searchInput.addEventListener('input', () => {
        applyFilter();
        writeUrl();
      });
    }
    chips.forEach((chip) => {
      chip.addEventListener('click', () => {
        activeCategory = chip.getAttribute('data-ext-category') || 'all';
        syncChips();
        applyFilter();
        writeUrl();
      });
    });
    if (resetBtn) {
      resetBtn.addEventListener('click', () => {
        activeCategory = 'all';
        if (searchInput) searchInput.value = '';
        syncChips();
        applyFilter();
        writeUrl();
        if (searchInput) searchInput.focus();
      });
    }
    window.addEventListener('popstate', readUrl);
    readUrl();
  }

  // Show an explicit empty state when handbook search returns no hits
  document.querySelectorAll('.rubric-search').forEach((root) => {
    const inp = root.querySelector('input');
    const ul = root.querySelector('ul');
    if (!inp || !ul) return;
    const syncEmpty = () => {
      const q = inp.value.trim();
      const existing = ul.querySelector('.rubric-search-empty');
      if (!q) {
        if (existing) existing.remove();
        return;
      }
      const hasLinks = ul.querySelector('li a') !== null;
      if (!hasLinks && !existing) {
        const li = document.createElement('li');
        li.className = 'rubric-search-empty';
        li.textContent = 'No matching pages';
        ul.appendChild(li);
      } else if (hasLinks && existing) {
        existing.remove();
      }
    };
    const observer = new MutationObserver(syncEmpty);
    observer.observe(ul, { childList: true });
    inp.addEventListener('input', () => {
      window.setTimeout(syncEmpty, 60);
    });
  });

  // Keyboard accessibility for generated heading anchors & scrollable code blocks
  document.querySelectorAll('.heading-anchor[aria-hidden="true"]').forEach((el) => {
    el.setAttribute('tabindex', '-1');
  });
  document.querySelectorAll('.prose pre').forEach((pre) => {
    if (pre.scrollWidth > pre.clientWidth && !pre.hasAttribute('tabindex')) {
      pre.setAttribute('tabindex', '0');
    }
  });
})();
