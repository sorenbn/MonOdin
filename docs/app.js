(function () {
  const api = window.MONODIN_API || { totalSymbols: 0, generatedAt: '', modules: [] };
  const state = {
    view: 'overview',
    apiModule: null,
    kindFilter: 'all',
    search: '',
  };

  function escapeHtml(s) {
    return String(s || '')
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;');
  }

  function span(cls, text) {
    return `<span class="${cls}">${escapeHtml(text)}</span>`;
  }

  // Single-pass Odin tokenizer (strings & comments are never corrupted by keyword regexes).
  const ODIN_CTRL = new Set([
    'if', 'else', 'for', 'in', 'not_in', 'switch', 'case', 'return', 'break',
    'continue', 'defer', 'when', 'or_else', 'or_return', 'or_break', 'or_continue',
  ]);
  const ODIN_KW = new Set([
    'package', 'import', 'proc', 'struct', 'union', 'enum', 'distinct', 'bit_set',
    'map', 'dynamic', 'using', 'cast', 'auto_cast', 'transmute', 'foreign', 'nil',
    'true', 'false', 'context', 'size_of', 'typeid_of', 'len', 'cap', 'make', 'new', 'delete',
  ]);
  const ODIN_BUILTIN_TYPES = new Set([
    'bool', 'b8', 'b16', 'b32', 'b64', 'int', 'uint', 'uintptr', 'byte', 'rune',
    'i8', 'i16', 'i32', 'i64', 'u8', 'u16', 'u32', 'u64', 'f16', 'f32', 'f64',
    'string', 'cstring', 'rawptr', 'any', 'typeid', 'Maybe', 'Allocator',
  ]);

  function highlightOdin(src) {
    let out = '';
    let i = 0;
    const n = src.length;

    while (i < n) {
      const ch = src[i];

      // Line comment
      if (ch === '/' && src[i + 1] === '/') {
        const start = i;
        while (i < n && src[i] !== '\n') i++;
        out += span('tok-com', src.slice(start, i));
        continue;
      }

      // Block comment
      if (ch === '/' && src[i + 1] === '*') {
        const start = i;
        i += 2;
        while (i < n && !(src[i] === '*' && src[i + 1] === '/')) i++;
        i = Math.min(n, i + 2);
        out += span('tok-com', src.slice(start, i));
        continue;
      }

      // Strings & char literals
      if (ch === '"' || ch === '`' || ch === "'") {
        const quote = ch;
        const start = i++;
        while (i < n && src[i] !== quote) {
          if (quote !== '`' && src[i] === '\\' && i + 1 < n) i += 2;
          else i++;
        }
        if (i < n) i++;
        out += span('tok-str', src.slice(start, i));
        continue;
      }

      // Directives (#packed, #by_ptr) and attributes (@(private))
      if ((ch === '#' || ch === '@') && /[A-Za-z_(]/.test(src[i + 1] || '')) {
        const start = i++;
        while (i < n && /[A-Za-z0-9_]/.test(src[i])) i++;
        out += span('tok-flag', src.slice(start, i));
        continue;
      }

      // Enum shorthand (.Direct, .SFX, .Application)
      if (ch === '.' && /[A-Z]/.test(src[i + 1] || '')) {
        const prev = i > 0 ? src[i - 1] : ' ';
        if (!/[A-Za-z0-9_)\]]/.test(prev)) {
          const start = i++;
          while (i < n && /[A-Za-z0-9_]/.test(src[i])) i++;
          out += span('tok-enum', src.slice(start, i));
          continue;
        }
      }

      // Numbers (hex, float, int)
      if (/[0-9]/.test(ch)) {
        const start = i;
        if (ch === '0' && (src[i + 1] === 'x' || src[i + 1] === 'X')) {
          i += 2;
          while (i < n && /[0-9A-Fa-f_]/.test(src[i])) i++;
        } else {
          while (i < n && /[0-9_]/.test(src[i])) i++;
          if (src[i] === '.' && /[0-9]/.test(src[i + 1] || '')) {
            i++;
            while (i < n && /[0-9_]/.test(src[i])) i++;
          }
          if (src[i] === 'e' || src[i] === 'E') {
            i++;
            if (src[i] === '+' || src[i] === '-') i++;
            while (i < n && /[0-9]/.test(src[i])) i++;
          }
        }
        out += span('tok-num', src.slice(start, i));
        continue;
      }

      // Identifiers (keywords, built-in types, PascalCase types, proc calls)
      if (/[A-Za-z_$]/.test(ch)) {
        const start = i++;
        while (i < n && /[A-Za-z0-9_]/.test(src[i])) i++;
        const word = src.slice(start, i);

        // Look ahead past whitespace to detect calls or `:: proc`
        let k = i;
        while (k < n && (src[k] === ' ' || src[k] === '\t')) k++;
        const isCall = src[k] === '(';
        const isProcDecl = src.slice(k, k + 2) === '::' && /^\s*proc\b/.test(src.slice(k + 2));

        if (ODIN_CTRL.has(word)) {
          out += span('tok-ctrl', word);
        } else if (ODIN_KW.has(word)) {
          out += span('tok-kw', word);
        } else if (ODIN_BUILTIN_TYPES.has(word)) {
          out += span('tok-type', word);
        } else if (word[0] === '$') {
          out += span('tok-type', word);
        } else if (isProcDecl || isCall) {
          out += span('tok-fn', word);
        } else if (/^[A-Z][A-Za-z0-9_]*$/.test(word) && /[a-z]/.test(word)) {
          // PascalCase / Snake_Pascal type names (e.g. Entity_Pool, Sprite_Region, Host)
          out += span('tok-type', word);
        } else if (/^[A-Z][A-Z0-9_]{2,}$/.test(word)) {
          // ALL_CAPS constants (e.g. WHITE, MAX_AUDIO_VOICES)
          out += span('tok-num', word);
        } else {
          out += escapeHtml(word);
        }
        continue;
      }

      out += escapeHtml(ch);
      i++;
    }

    return out;
  }

  // PowerShell / CLI snippet highlighter
  function highlightPowerShell(src) {
    return src
      .split('\n')
      .map((line) => {
        if (/^\s*#/.test(line)) return span('tok-com', line);
        let out = '';
        let i = 0;
        const n = line.length;
        while (i < n) {
          const ch = line[i];
          if (ch === '#') {
            out += span('tok-com', line.slice(i));
            break;
          }
          if (ch === '"' || ch === "'") {
            const q = ch;
            const start = i++;
            while (i < n && line[i] !== q) i++;
            if (i < n) i++;
            out += span('tok-str', line.slice(start, i));
            continue;
          }
          if (ch === '$') {
            const start = i++;
            while (i < n && /[A-Za-z0-9_:]/.test(line[i])) i++;
            out += span('tok-enum', line.slice(start, i));
            continue;
          }
          if (ch === '-' && (i === 0 || /\s/.test(line[i - 1])) && /[A-Za-z]/.test(line[i + 1] || '')) {
            const start = i++;
            while (i < n && /[A-Za-z0-9_-]/.test(line[i])) i++;
            out += span('tok-flag', line.slice(start, i));
            continue;
          }
          if (ch === '.' && line[i + 1] === '\\') {
            const start = i;
            while (i < n && !/\s/.test(line[i])) i++;
            out += span('tok-fn', line.slice(start, i));
            continue;
          }
          out += escapeHtml(ch);
          i++;
        }
        return out;
      })
      .join('\n');
  }

  // MonOdin .cfg / .atlas / .font format highlighter
  function highlightConfig(src) {
    return src
      .split('\n')
      .map((line) => {
        const trimmed = line.trim();
        if (trimmed.startsWith('#') || trimmed.startsWith('//')) {
          return span('tok-com', line);
        }
        if (/^\[.*\]$/.test(trimmed)) {
          return span('tok-ctrl', line);
        }
        const colon = line.indexOf(':');
        if (colon > 0) {
          const key = line.slice(0, colon);
          const val = line.slice(colon + 1);
          if (val.trim().length === 0) {
            return span('tok-type', key) + ':';
          }
          let valHtml = escapeHtml(val)
            .replace(/("(?:[^"\\]|\\.)*")/g, '<span class="tok-str">$1</span>')
            .replace(/\b(true|false)\b/g, '<span class="tok-kw">$1</span>')
            .replace(/\b(\d+(?:\.\d+)?)\b/g, '<span class="tok-num">$1</span>');
          return span('tok-fn', key) + ':' + valHtml;
        }
        return escapeHtml(line);
      })
      .join('\n');
  }

  // Directory tree highlighter
  function highlightTree(src) {
    return src
      .split('\n')
      .map((line) => {
        const hashIdx = line.indexOf('#');
        const left = hashIdx >= 0 ? line.slice(0, hashIdx) : line;
        const right = hashIdx >= 0 ? line.slice(hashIdx) : '';
        const leftHtml = escapeHtml(left).replace(
          /([A-Za-z0-9_.-]+\/)/g,
          '<span class="tok-fn">$1</span>'
        );
        return leftHtml + (right ? span('tok-com', right) : '');
      })
      .join('\n');
  }

  function highlightStaticCodeBlocks() {
    document.querySelectorAll('pre > code').forEach((codeEl) => {
      const pre = codeEl.parentElement;
      if (!pre || pre.classList.contains('symbol-sig')) return;
      const raw = codeEl.textContent || '';

      let lang = '';
      if (codeEl.classList.contains('lang-odin')) lang = 'odin';
      else if (codeEl.classList.contains('lang-ps1')) lang = 'ps1';
      else if (codeEl.classList.contains('lang-cfg')) lang = 'cfg';
      else if (codeEl.classList.contains('lang-tree')) lang = 'tree';

      if (lang === 'odin') codeEl.innerHTML = highlightOdin(raw);
      else if (lang === 'ps1') codeEl.innerHTML = highlightPowerShell(raw);
      else if (lang === 'cfg') codeEl.innerHTML = highlightConfig(raw);
      else if (lang === 'tree') codeEl.innerHTML = highlightTree(raw);

      if (lang && !pre.querySelector('.code-lang')) {
        const badge = document.createElement('span');
        badge.className = 'code-lang';
        badge.textContent = lang === 'ps1' ? 'PowerShell' : lang === 'tree' ? 'Layout' : lang;
        pre.appendChild(badge);
      }
    });
  }

  function buildApiNav() {
    const nav = document.getElementById('api-nav-list');
    if (!nav) return;
    nav.innerHTML = '';

    const allBtn = document.createElement('button');
    allBtn.className = 'nav-item';
    allBtn.dataset.nav = 'api:all';
    allBtn.innerHTML = `<span>All Modules</span><span class="nav-count">${api.totalSymbols}</span>`;
    allBtn.onclick = () => navigate('api', 'all');
    nav.appendChild(allBtn);

    api.modules.forEach((m) => {
      const btn = document.createElement('button');
      btn.className = 'nav-item';
      btn.dataset.nav = 'api:' + m.id;
      btn.innerHTML = `<span>${escapeHtml(m.title)}</span><span class="nav-count">${m.symbols.length}</span>`;
      btn.onclick = () => navigate('api', m.id);
      nav.appendChild(btn);
    });

    const meta = document.getElementById('api-meta');
    if (meta) {
      meta.textContent = `${api.totalSymbols} symbols across ${api.modules.length} modules · synced ${api.generatedAt}`;
    }
  }

  function renderSymbolCard(sym, modId) {
    const kindClass = 'kind-' + sym.kind;
    const hasBody = sym.body && sym.body.length > 0;
    const docHtml = sym.doc ? `<p class="symbol-doc">${escapeHtml(sym.doc)}</p>` : '';
    const sigText = hasBody ? sym.body : sym.signature;
    const bodyHtml = hasBody
      ? `<details class="symbol-details" open><summary>Definition</summary><pre class="symbol-sig"><code>${highlightOdin(sigText)}</code></pre></details>`
      : `<pre class="symbol-sig"><code>${highlightOdin(sigText)}</code></pre>`;

    return `
      <article class="symbol-card" id="sym-${escapeHtml(modId)}-${escapeHtml(sym.name)}">
        <div class="symbol-header">
          <div class="symbol-title">
            <span class="kind-badge ${kindClass}">${escapeHtml(sym.kind)}</span>
            <span>${escapeHtml(sym.name)}</span>
          </div>
          <span class="source-loc">framework/${escapeHtml(sym.file)}:${sym.line}</span>
        </div>
        ${docHtml}
        ${bodyHtml}
      </article>
    `;
  }

  function renderApiView() {
    const container = document.getElementById('api-view-body');
    const titleEl = document.getElementById('api-view-title');
    const descEl = document.getElementById('api-view-desc');
    if (!container) return;

    const q = state.search.trim().toLowerCase();
    const targetModules =
      state.apiModule && state.apiModule !== 'all'
        ? api.modules.filter((m) => m.id === state.apiModule)
        : api.modules;

    if (targetModules.length === 1 && !q) {
      titleEl.textContent = targetModules[0].title;
      descEl.textContent = `${targetModules[0].desc} (${targetModules[0].files.map((f) => 'framework/' + f).join(', ')})`;
    } else if (q) {
      titleEl.textContent = `Search Results: "${state.search}"`;
      descEl.textContent = 'Matching framework procedures, types, structs, enums, and constants.';
    } else {
      titleEl.textContent = 'Framework API Reference';
      descEl.textContent = `Complete Doxygen-style reference generated directly from framework/*.odin (${api.totalSymbols} symbols). Run .\\scripts\\generate-docs.ps1 after modifying the framework.`;
    }

    const kinds = ['all', 'proc', 'struct', 'union', 'enum', 'type', 'const'];
    const toolbar = document.getElementById('api-kind-filters');
    if (toolbar) {
      toolbar.innerHTML = '';
      kinds.forEach((k) => {
        const pill = document.createElement('button');
        pill.className = 'filter-pill' + (state.kindFilter === k ? ' active' : '');
        pill.textContent = k === 'all' ? 'All Kinds' : k;
        pill.onclick = () => {
          state.kindFilter = k;
          renderApiView();
        };
        toolbar.appendChild(pill);
      });
    }

    let html = '';
    let matchCount = 0;

    targetModules.forEach((mod) => {
      const syms = mod.symbols.filter((s) => {
        if (state.kindFilter !== 'all' && s.kind !== state.kindFilter) return false;
        if (!q) return true;
        return (
          s.name.toLowerCase().includes(q) ||
          (s.doc && s.doc.toLowerCase().includes(q)) ||
          (s.signature && s.signature.toLowerCase().includes(q)) ||
          s.file.toLowerCase().includes(q)
        );
      });

      if (syms.length === 0) return;
      matchCount += syms.length;
      if (targetModules.length > 1) {
        html += `<h2>${escapeHtml(mod.title)} <span class="source-loc">(${syms.length})</span></h2>`;
      }
      syms.forEach((s) => {
        html += renderSymbolCard(s, mod.id);
      });
    });

    if (matchCount === 0) {
      html = `<div class="callout warn">No framework symbols matched your current filter or search query.</div>`;
    }

    container.innerHTML = html;
  }

  function setActiveNav(key) {
    document.querySelectorAll('.nav-item').forEach((el) => {
      el.classList.toggle('active', el.dataset.nav === key);
    });
  }

  function navigate(view, sub, updateHash = true) {
    state.view = view;
    state.apiModule = view === 'api' ? sub || 'all' : null;

    document.querySelectorAll('.section-view').forEach((sec) => {
      sec.classList.toggle('active', sec.id === 'view-' + view);
    });

    if (view === 'api') {
      setActiveNav('api:' + state.apiModule);
      renderApiView();
    } else {
      setActiveNav(view);
    }

    if (updateHash) {
      const nextHash = view === 'api' ? `#api/${state.apiModule}` : `#${view}`;
      if (window.location.hash !== nextHash) {
        history.replaceState(null, '', nextHash);
      }
    }

    window.scrollTo({ top: 0, behavior: 'instant' });
  }

  function handleHash() {
    const raw = (window.location.hash || '#overview').replace(/^#/, '');
    if (raw.startsWith('api/')) {
      const parts = raw.split('/');
      navigate('api', parts[1] || 'all', false);
      if (parts[2]) {
        const el = document.getElementById(`sym-${parts[1]}-${parts[2]}`);
        if (el) {
          el.classList.add('highlight');
          el.scrollIntoView({ behavior: 'smooth', block: 'center' });
        }
      }
    } else if (document.getElementById('view-' + raw)) {
      navigate(raw, null, false);
    } else {
      navigate('overview', null, false);
    }
  }

  function wireCopyButtons() {
    document.querySelectorAll('pre').forEach((pre) => {
      if (pre.classList.contains('symbol-sig') || pre.querySelector('.copy-btn')) return;
      const btn = document.createElement('button');
      btn.className = 'copy-btn';
      btn.textContent = 'Copy';
      btn.onclick = () => {
        const text = pre.querySelector('code')?.innerText || pre.innerText;
        navigator.clipboard?.writeText(text);
        btn.textContent = 'Copied!';
        setTimeout(() => (btn.textContent = 'Copy'), 1200);
      };
      pre.appendChild(btn);
    });
  }

  function wireThemeToggle() {
    const saved = localStorage.getItem('monodin-docs-theme');
    if (saved) document.documentElement.setAttribute('data-theme', saved);

    const btn = document.getElementById('theme-toggle');
    if (!btn) return;
    const syncLabel = () => {
      const isLight = document.documentElement.getAttribute('data-theme') === 'light';
      btn.textContent = isLight ? 'One Monokai Dark' : 'Light Theme';
    };
    syncLabel();
    btn.onclick = () => {
      const isLight = document.documentElement.getAttribute('data-theme') === 'light';
      const next = isLight ? 'dark' : 'light';
      document.documentElement.setAttribute('data-theme', next);
      localStorage.setItem('monodin-docs-theme', next);
      syncLabel();
    };
  }

  document.addEventListener('DOMContentLoaded', () => {
    highlightStaticCodeBlocks();
    buildApiNav();
    wireCopyButtons();
    wireThemeToggle();

    document.querySelectorAll('.nav-item[data-nav]').forEach((btn) => {
      if (btn.dataset.nav.startsWith('api:')) return;
      btn.onclick = () => {
        state.search = '';
        const si = document.getElementById('global-search');
        if (si) si.value = '';
        navigate(btn.dataset.nav);
      };
    });

    const searchInput = document.getElementById('global-search');
    if (searchInput) {
      searchInput.addEventListener('input', () => {
        state.search = searchInput.value;
        if (state.search.trim().length > 0) {
          navigate('api', 'all', false);
        } else if (state.view === 'api') {
          renderApiView();
        }
      });
    }

    document.addEventListener('keydown', (e) => {
      if (e.key === '/' && document.activeElement !== searchInput) {
        e.preventDefault();
        searchInput?.focus();
      } else if (e.key === 'Escape' && document.activeElement === searchInput) {
        searchInput.blur();
      }
    });

    window.addEventListener('hashchange', handleHash);
    handleHash();
  });

  window.monodinNavigate = navigate;
})();
