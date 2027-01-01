'use strict';
/* فريق الذكاء الاصطناعي — واجهة عربية RTL (بدون مكتبات خارجية) */

var TOKEN_KEY = 'ai_team_token';
var USER_KEY = 'ai_team_user';

var state = {
  token: localStorage.getItem(TOKEN_KEY) || '',
  user: null,
  agents: [],
  conversations: [],
  vaultItems: [],
  catalog: [],
  catalogLoaded: false,
  currentConversationId: null,
  currentView: 'chat',
  presence: {},          // agent_id -> status
  streaming: {},         // agent_id -> element (فقاعة البث المباشر)
  typingTimers: {},      // agent_name -> timeout
  ws: null,
  wsRetry: 0,
  wsTimer: null,
  authMode: 'login',
  notifications: [],
  notifUnread: 0,
  tasks: [],
  schedules: [],
  replying: false,
  loggingOut: false,
  readTimer: null
};

try { state.user = JSON.parse(localStorage.getItem(USER_KEY) || 'null'); } catch (e) { state.user = null; }

/* ================= أدوات عامة ================= */

function $(sel, root) { return (root || document).querySelector(sel); }
function $all(sel, root) { return Array.prototype.slice.call((root || document).querySelectorAll(sel)); }

function esc(s) {
  return String(s == null ? '' : s)
    .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;').replace(/'/g, '&#39;');
}

function asArray(data, keys) {
  if (Array.isArray(data)) return data;
  if (data && typeof data === 'object') {
    for (var i = 0; i < keys.length; i++) {
      if (Array.isArray(data[keys[i]])) return data[keys[i]];
    }
  }
  return [];
}

function fmtDate(v) {
  if (!v) return '';
  var d = new Date(v);
  if (isNaN(d.getTime())) return String(v);
  try {
    return d.toLocaleString('ar-EG', {
      day: 'numeric', month: 'short', hour: 'numeric', minute: '2-digit'
    });
  } catch (e) { return d.toLocaleString(); }
}

function initial(name) {
  var s = String(name || '؟').trim();
  return s ? s.charAt(0).toUpperCase() : '؟';
}

/* ================= المظهر (فاتح/ليلي/حسب الجهاز) ================= */
var THEME_KEY = 'ai_team_theme';
function themePref() { return localStorage.getItem(THEME_KEY) || 'system'; }
function applyTheme(pref) {
  pref = pref || themePref();
  var dark = pref === 'dark' ||
    (pref === 'system' && window.matchMedia &&
     window.matchMedia('(prefers-color-scheme: dark)').matches);
  document.documentElement.dataset.theme = dark ? 'dark' : 'light';
  document.documentElement.dataset.themePref = pref;
  $all('.theme-toggle').forEach(function (b) {
    b.textContent = dark ? '☀️' : '🌙';
    b.title = dark ? 'الوضع الفاتح' : 'الوضع الليلي';
    b.setAttribute('aria-label', b.title);
  });
  $all('[data-theme-pref]').forEach(function (b) {
    b.classList.toggle('active', b.getAttribute('data-theme-pref') === pref);
  });
}
function setTheme(pref) {
  localStorage.setItem(THEME_KEY, pref);
  applyTheme(pref);
}
function toggleTheme() {
  var dark = document.documentElement.dataset.theme === 'dark';
  setTheme(dark ? 'light' : 'dark');
}

/* ================= أفاتار لكل AI حسب الخدمة ================= */
var SERVICE_AVATARS = {
  muse: ['M', '#0f766e', '#2dd4bf'], claude: ['✳', '#d97757', '#b45309'],
  claude_code: ['✳', '#d97757', '#92400e'], chatgpt: ['◎', '#10a37f', '#065f46'],
  codex: ['</>', '#111827', '#4b5563'], gemini: ['✦', '#4285f4', '#9b72cb'],
  gemini_cli: ['✦', '#4285f4', '#7c3aed'], instinct: ['◆', '#7c3aed', '#db2777'],
  grok: ['𝕏', '#111827', '#374151'], manus: ['M', '#2563eb', '#06b6d4'],
  kimi: ['K', '#111827', '#6d28d9'], qwen: ['Q', '#6d28d9', '#2563eb'],
  cursor: ['⌁', '#111827', '#6b7280'], copilot: ['◉', '#2563eb', '#7c3aed'],
  openclaw: ['🦞', '#dc2626', '#f97316'], custom_api: ['⚙', '#475569', '#0f766e'],
  bridge: ['⇄', '#0f766e', '#2563eb'], demo: ['▶', '#b45309', '#f59e0b'],
  deepseek: ['🐋', '#2563eb', '#1e40af'], mistral: ['M', '#f97316', '#dc2626'],
  perplexity: ['P', '#0e7490', '#164e63'], openrouter: ['⇢', '#111827', '#7c3aed'],
  groq: ['⚡', '#f97316', '#b45309'], cohere: ['C', '#39594d', '#ff7759'],
  huggingface: ['🤗', '#f59e0b', '#facc15'], ollama: ['🦙', '#111827', '#4b5563'],
  n8n: ['n8n', '#ea4b71', '#be185d'], devin: ['D', '#111827', '#2563eb'],
  cline: ['C', '#2563eb', '#111827'], windsurf: ['W', '#0ea5e9', '#0369a1'],
  notion_ai: ['N', '#111827', '#374151'], poe: ['P', '#7c3aed', '#4c1d95'],
  replit_agent: ['R', '#f26207', '#c2410c'], lovable: ['♥', '#ec4899', '#f97316'],
  bolt: ['⚡', '#facc15', '#f97316'], v0: ['v0', '#111827', '#000000'],
  github_models: ['◐', '#111827', '#374151'], azure_openai: ['A', '#0078d4', '#005a9e'],
  bedrock: ['B', '#f97316', '#7c2d12'], vertex_ai: ['V', '#4285f4', '#34a853'],
  glm: ['G', '#2563eb', '#1d4ed8'], minimax: ['M', '#dc2626', '#7f1d1d']
};
function avatarInfo(serviceId, provider, name, serverAvatar) {
  if (serverAvatar && serverAvatar.symbol) return serverAvatar;
  var hit = SERVICE_AVATARS[serviceId] || SERVICE_AVATARS[provider];
  if (hit) {
    return { symbol: hit[0], color: hit[1],
      gradient: 'linear-gradient(135deg,' + hit[1] + ',' + hit[2] + ')' };
  }
  var seed = String(serviceId || provider || name || 'AI');
  var colors = ['#ea6a12', '#0f766e', '#2563eb', '#7c3aed', '#be185d', '#0369a1', '#4d7c0f', '#b45309'];
  var h = 0;
  for (var i = 0; i < seed.length; i++) h = (h * 31 + seed.charCodeAt(i)) >>> 0;
  var c = colors[h % colors.length];
  return { symbol: initial(name || seed), color: c,
    gradient: 'linear-gradient(135deg,' + c + ',' + c + 'cc)' };
}
function agentAvatarHtml(agent, cls) {
  if (!agent) return '<span class="avatar' + (cls ? ' ' + cls : '') + '">🤖</span>';
  var av = avatarInfo(agent.service, agent.provider, agent.name,
    agent.avatar_symbol ? { symbol: agent.avatar_symbol, color: agent.avatar_color,
      gradient: agent.avatar_gradient } : null);
  var small = av.symbol.length > 1 ? ' style="background:' + av.gradient + ';font-size:11px"'
    : ' style="background:' + av.gradient + '"';
  return '<span class="avatar' + (cls ? ' ' + cls : '') + '"' + small +
    ' title="' + esc(agent.service || agent.provider || agent.name || '') + '">' +
    esc(av.symbol) + '</span>';
}
function serviceAvatarHtml(service, cls) {
  var av = avatarInfo(service.id, service.provider, service.name,
    service.avatar_symbol ? { symbol: service.avatar_symbol,
      color: service.avatar_color, gradient: service.avatar_gradient } : null);
  return '<span class="service-avatar' + (cls ? ' ' + cls : '') +
    '" style="background:' + av.gradient +
    (av.symbol.length > 1 ? ';font-size:14px' : '') + '">' + esc(av.symbol) + '</span>';
}
function agentColor(agent) {
  if (!agent) return '';
  return avatarInfo(agent.service, agent.provider, agent.name,
    agent.avatar_symbol ? { symbol: agent.avatar_symbol, color: agent.avatar_color,
      gradient: agent.avatar_gradient } : null).color;
}

function toast(msg, kind) {
  var el = document.createElement('div');
  el.className = 'toast' + (kind ? ' toast-' + kind : '');
  el.textContent = msg;
  $('#toastRoot').appendChild(el);
  setTimeout(function () { el.remove(); }, 4200);
}

var TEMPLATES = {
  leader: { label: 'القائد', desc: 'قائد واحد ينسّق ويوزّع العمل على الباقين.' },
  mention: { label: 'المنشن', desc: 'يرد فقط من تناديه بعلامة @.' },
  executor_reviewer: { label: 'منفّذ ومراجع', desc: 'الأول ينفّذ والثاني يراجع ويصحّح.' },
  sequential: { label: 'بالتسلسل', desc: 'يرد المساعدون واحدًا بعد الآخر بالترتيب، وكلٌّ يبني على كلام من قبله.' },
  debate: { label: 'مناظرة', desc: 'يتناقش المساعدون في الموضوع من زوايا مختلفة ثم يصلون إلى خلاصة.' },
  all: { label: 'الكل يرد', desc: 'كل المساعدين يردّون على كل رسالة.' }
};
var AGENT_TYPES = { api: 'API مباشر', bridge: 'جسر (Bridge)', demo: 'تجريبي (Demo)' };
var PROVIDERS = { openai: 'OpenAI', claude: 'Claude', gemini: 'Gemini' };
var VISIBILITY = { private: 'خاص بي', shared: 'مشارك', team: 'الفريق كله' };
var PERMISSIONS = { view: 'عرض فقط', chat: 'محادثة', task: 'تنفيذ مهام' };

function agentById(id) {
  for (var i = 0; i < state.agents.length; i++) {
    if (String(state.agents[i].id) === String(id)) return state.agents[i];
  }
  return null;
}
function conversationById(id) {
  for (var i = 0; i < state.conversations.length; i++) {
    if (String(state.conversations[i].id) === String(id)) return state.conversations[i];
  }
  return null;
}
function convAgentIds(conv) {
  if (!conv) return [];
  var ids = conv.agent_ids || conv.agents || [];
  return ids.map(function (a) { return (a && typeof a === 'object') ? a.id : a; });
}
function presenceOf(agent) {
  var s = state.presence[agent.id] || agent.status || agent.presence || '';
  s = String(s).toLowerCase();
  if (['online', 'ready', 'available', 'joined', 'active'].indexOf(s) !== -1) return 'on';
  if (['busy', 'typing', 'working', 'waiting'].indexOf(s) !== -1) return 'busy';
  return 'off';
}
function presenceLabel(p) {
  return p === 'on' ? 'متصل' : (p === 'busy' ? 'مشغول' : 'غير متصل');
}

/* ================= الاتصال بالـ Backend ================= */

function api(path, options) {
  options = options || {};
  var headers = { 'Content-Type': 'application/json' };
  if (state.token) headers['Authorization'] = 'Bearer ' + state.token;
  return fetch(path, {
    method: options.method || 'GET',
    headers: headers,
    body: options.body !== undefined ? JSON.stringify(options.body) : undefined
  }).then(function (res) {
    return res.text().then(function (text) {
      var data = null;
      if (text) { try { data = JSON.parse(text); } catch (e) { data = { error: text }; } }
      if (res.status === 401 && state.token && path.indexOf('/api/auth/') !== 0) {
        logout(true);
        throw new Error('انتهت الجلسة، سجّل الدخول من جديد.');
      }
      if (!res.ok) {
        var msg = (data && (data.error || data.message)) || ('حدث خطأ (' + res.status + ')');
        var err = new Error(msg);
        err.status = res.status;
        throw err;
      }
      return data;
    });
  });
}

/* رفع ملف (multipart) مع نفس التوكن */
function apiUpload(path, formData) {
  var headers = {};
  if (state.token) headers['Authorization'] = 'Bearer ' + state.token;
  return fetch(path, { method: 'POST', headers: headers, body: formData })
    .then(function (res) {
      return res.text().then(function (text) {
        var data = null;
        if (text) { try { data = JSON.parse(text); } catch (e) { data = { error: text }; } }
        if (!res.ok) {
          var err = new Error((data && (data.error || data.message)) || ('حدث خطأ (' + res.status + ')'));
          err.status = res.status;
          throw err;
        }
        return data;
      });
    });
}

/* جرّب مسارات بديلة عند 404/405 فقط (توافق مع عقود السيرفر) */
function tryEndpoints(list) {
  var i = 0;
  function next() {
    var item = list[i++];
    var call = item.form
      ? apiUpload(item.path, item.form)
      : api(item.path, { method: item.method || 'GET', body: item.body });
    return call.catch(function (err) {
      if (i < list.length && (err.status === 404 || err.status === 405 || err.status === 501)) {
        return next();
      }
      throw err;
    });
  }
  return next();
}

function copyText(text, okMsg) {
  var done = function () { toast(okMsg || 'تم النسخ.', 'success'); };
  var fallback = function () {
    var ta = document.createElement('textarea');
    ta.value = String(text);
    ta.style.position = 'fixed'; ta.style.opacity = '0';
    document.body.appendChild(ta);
    ta.select();
    try {
      if (document.execCommand('copy')) { done(); }
      else toast('انسخ يدويًا من فضلك.', 'error');
    } catch (e) { toast('انسخ يدويًا من فضلك.', 'error'); }
    ta.remove();
  };
  if (navigator.clipboard && navigator.clipboard.writeText) {
    navigator.clipboard.writeText(String(text)).then(done).catch(fallback);
  } else {
    fallback();
  }
}
function shareText(title, text, url) {
  if (navigator.share) {
    navigator.share({ title: title, text: text, url: url || undefined })
      .catch(function (err) {
        if (err && err.name === 'AbortError') return;
        copyText(text, 'تم نسخ رابط المشاركة.');
      });
  } else {
    copyText(text, 'تم نسخ رابط المشاركة — ابعته للي تحب.');
  }
}

function fmtSize(n) {
  n = Number(n);
  if (!n || isNaN(n)) return '';
  if (n < 1024) return n + ' B';
  if (n < 1024 * 1024) return Math.round(n / 1024) + ' KB';
  return (n / (1024 * 1024)).toFixed(1) + ' MB';
}

/* ================= الدخول والتسجيل ================= */

function setAuthMode(mode) {
  state.authMode = mode;
  $('#tabLogin').classList.toggle('active', mode === 'login');
  $('#tabRegister').classList.toggle('active', mode === 'register');
  $('#nameField').hidden = mode !== 'register';
  $('#authSubmit').textContent = mode === 'register' ? 'إنشاء الحساب' : 'دخول';
  $('#authPassword').autocomplete = mode === 'register' ? 'new-password' : 'current-password';
  $('#authError').hidden = true;
}

function onAuthSubmit(ev) {
  ev.preventDefault();
  var email = $('#authEmail').value.trim();
  var password = $('#authPassword').value;
  var name = $('#authName').value.trim();
  var errEl = $('#authError');
  errEl.hidden = true;
  if (!email || !password || (state.authMode === 'register' && !name)) {
    errEl.textContent = 'املأ كل الحقول من فضلك.';
    errEl.hidden = false;
    return;
  }
  var btn = $('#authSubmit');
  btn.disabled = true;
  btn.textContent = 'جارٍ التنفيذ…';
  var path = state.authMode === 'register' ? '/api/auth/register' : '/api/auth/login';
  var body = state.authMode === 'register'
    ? { name: name, email: email, password: password }
    : { email: email, password: password };
  api(path, { method: 'POST', body: body }).then(function (data) {
    state.token = data.token;
    state.user = data.user;
    localStorage.setItem(TOKEN_KEY, state.token);
    localStorage.setItem(USER_KEY, JSON.stringify(state.user));
    enterApp();
  }).catch(function (err) {
    errEl.textContent = err.message;
    errEl.hidden = false;
  }).finally(function () {
    btn.disabled = false;
    setAuthMode(state.authMode);
  });
}

function logout(silent) {
  if (state.loggingOut) return;
  var hadToken = !!state.token;
  state.loggingOut = true;
  var finish = function () {
    state.loggingOut = false;
    state.token = '';
    state.user = null;
    state.agents = [];
    state.conversations = [];
    state.notifications = [];
    state.notifUnread = 0;
    state.tasks = [];
    state.currentConversationId = null;
    setReplying(false);
    localStorage.removeItem(TOKEN_KEY);
    localStorage.removeItem(USER_KEY);
    disconnectWs();
    $('#appScreen').hidden = true;
    $('#authScreen').hidden = false;
    if (!silent) toast('تم تسجيل الخروج.');
  };
  if (!hadToken || silent) { finish(); return; }
  /* تسجيل خروج فعلي من السيرفر، ثم التنظيف المحلي مهما كانت النتيجة */
  tryEndpoints([
    { path: '/api/auth/logout', method: 'POST', body: {} },
    { path: '/api/logout', method: 'POST', body: {} }
  ]).then(finish, finish);
}

function enterApp() {
  $('#authScreen').hidden = true;
  $('#appScreen').hidden = false;
  renderUser();
  loadCatalog().then(function () { state.catalogLoaded = true; });
  loadMe().then(function () {
    connectWs();
    loadApprovals(true);
    loadNotifications(true);
    maybeJoinFromLink();
  });
}

function renderUser() {
  var u = state.user || {};
  $('#userName').textContent = u.name || 'مستخدم';
  $('#userEmail').textContent = u.email || '';
  $('#userAvatar').textContent = initial(u.name || u.email);
}

function loadMe() {
  return api('/api/me').then(function (data) {
    if (data.user) {
      state.user = data.user;
      localStorage.setItem(USER_KEY, JSON.stringify(state.user));
      renderUser();
    }
    state.agents = asArray(data, ['agents']);
    state.conversations = asArray(data, ['conversations']);
    renderAgents();
    renderConversations();
  }).catch(function (err) {
    if (state.token) toast(err.message, 'error');
  });
}

function refreshAgents() {
  return api('/api/agents').then(function (data) {
    state.agents = asArray(data, ['agents', 'items']);
    renderAgents();
    renderChatHead();
  }).catch(function (err) { toast(err.message, 'error'); });
}

/* ================= WebSocket ================= */

function setWsStatus(on) {
  var el = $('#wsStatus');
  el.innerHTML = '<span class="dot ' + (on ? 'dot-on' : 'dot-off') + '"></span>' +
    '<span class="ws-label">' + (on ? 'متصل مباشرة' : 'غير متصل') + '</span>';
}

function connectWs() {
  if (!state.token) return;
  disconnectWs();
  var proto = location.protocol === 'https:' ? 'wss:' : 'ws:';
  var url = proto + '//' + location.host + '/ws?token=' + encodeURIComponent(state.token);
  var ws;
  try { ws = new WebSocket(url); } catch (e) { scheduleWsRetry(); return; }
  state.ws = ws;
  ws.onopen = function () { state.wsRetry = 0; setWsStatus(true); };
  ws.onmessage = function (ev) {
    var msg;
    try { msg = JSON.parse(ev.data); } catch (e) { return; }
    handleWsEvent(msg);
  };
  ws.onclose = function () {
    setWsStatus(false);
    if (state.ws === ws) { state.ws = null; scheduleWsRetry(); }
  };
  ws.onerror = function () { try { ws.close(); } catch (e) {} };
}

function scheduleWsRetry() {
  if (!state.token || state.wsTimer) return;
  var delay = Math.min(30000, 1500 * Math.pow(2, state.wsRetry++));
  state.wsTimer = setTimeout(function () {
    state.wsTimer = null;
    connectWs();
  }, delay);
}

function disconnectWs() {
  if (state.wsTimer) { clearTimeout(state.wsTimer); state.wsTimer = null; }
  if (state.ws) {
    var ws = state.ws;
    state.ws = null;
    ws.onclose = null;
    try { ws.close(); } catch (e) {}
  }
  setWsStatus(false);
}

function handleWsEvent(ev) {
  if (!ev || !ev.type) return;
  if (ev.type === 'message' && ev.message) {
    if (String(ev.conversation_id) === String(state.currentConversationId)) {
      clearStreamingFor(ev.message);
      hideTyping(ev.message.sender_name);
      appendMessage(ev.message);
      if (!Object.keys(state.streaming).length) setReplying(false);
      markConversationRead(state.currentConversationId, true);
    } else {
      var conv = conversationById(ev.conversation_id);
      if (conv) {
        conv.unread_count = (Number(conv.unread_count) || 0) + 1;
        renderConversations();
      }
      toast('رسالة جديدة من ' + (ev.message.sender_name || 'مساعد'));
    }
  } else if (ev.type === 'message_updated' && ev.message) {
    if (String(ev.conversation_id) === String(state.currentConversationId)) {
      var el = $('[data-msg-id="' + CSS.escape(String(ev.message.id)) + '"]');
      if (el) {
        var wrap = document.createElement('div');
        wrap.innerHTML = messageHtml(ev.message);
        el.replaceWith(wrap.firstChild);
        bindMessageActions($('#messageList'));
      }
    }
  } else if (ev.type === 'message_deleted') {
    var del = $('[data-msg-id="' + CSS.escape(String(ev.message_id)) + '"]');
    if (del) del.remove();
  } else if (ev.type === 'conversation_deleted') {
    state.conversations = state.conversations.filter(function (c) {
      return String(c.id) !== String(ev.conversation_id);
    });
    if (String(state.currentConversationId) === String(ev.conversation_id)) {
      state.currentConversationId = null;
      renderChatHead();
    }
    renderConversations();
  } else if (ev.type === 'conversation_updated' && ev.conversation) {
    var idx = -1;
    state.conversations.forEach(function (c, i) {
      if (String(c.id) === String(ev.conversation.id)) idx = i;
    });
    if (idx !== -1) state.conversations[idx] = ev.conversation;
    renderConversations();
    renderChatHead();
  } else if (ev.type === 'notification') {
    onNotificationEvent(ev);
  } else if (ev.type === 'delta') {
    if (String(ev.conversation_id) === String(state.currentConversationId)) {
      appendDelta(ev);
    }
  } else if (ev.type === 'presence') {
    state.presence[ev.agent_id] = ev.status;
    renderAgents();
    renderChatHead();
  } else if (ev.type === 'approval') {
    toast('طلب موافقة جديد بانتظارك.');
    loadApprovals(true);
    if (state.currentView === 'approvals') loadApprovals(false);
  } else if (ev.type === 'typing') {
    if (String(ev.conversation_id) === String(state.currentConversationId)) {
      setReplying(true);
      showTyping(ev.agent_name);
    }
  }
}

/* ================= السايدبار والتنقّل ================= */

function renderConversations() {
  var list = $('#conversationList');
  $('#conversationEmpty').hidden = state.conversations.length > 0;
  list.innerHTML = state.conversations.map(function (c) {
    var active = String(c.id) === String(state.currentConversationId);
    var tpl = TEMPLATES[c.template] ? TEMPLATES[c.template].label : (c.template || '');
    var count = convAgentIds(c).length;
    var unread = active ? 0 : (Number(c.unread_count) || 0);
    return '<li><div class="side-item' + (active ? ' active' : '') + '">' +
      '<button type="button" class="conv-main" data-conv="' + esc(c.id) + '">' +
      '<span class="avatar avatar-conv">💬</span>' +
      '<span class="grow"><span class="title' + (unread ? ' has-unread' : '') + '">' +
      esc(c.title || 'محادثة') + '</span>' +
      '<span class="sub">' + esc(tpl) + (count ? ' · ' + count + ' مساعد' : '') + '</span></span>' +
      (unread ? '<span class="badge unread-badge" title="غير مقروء">' +
        (unread > 99 ? '99+' : unread) + '</span>' : '') +
      '</button>' +
      '<span class="row-actions">' +
      '<button type="button" data-conv-share="' + esc(c.id) + '" title="مشاركة برابط">🔗</button>' +
      '<button type="button" data-conv-edit="' + esc(c.id) + '" title="تعديل المحادثة">✎</button>' +
      '<button type="button" data-conv-delete="' + esc(c.id) + '" title="حذف المحادثة">🗑</button>' +
      '</span></div></li>';
  }).join('');
  $all('[data-conv]', list).forEach(function (btn) {
    btn.addEventListener('click', function () { openConversation(btn.getAttribute('data-conv')); });
  });
  $all('[data-conv-edit]', list).forEach(function (b) {
    b.addEventListener('click', function () { openConversationEditModal(b.getAttribute('data-conv-edit')); });
  });
  $all('[data-conv-share]', list).forEach(function (b) {
    b.addEventListener('click', function () { shareConversation(b.getAttribute('data-conv-share')); });
  });
  $all('[data-conv-delete]', list).forEach(function (b) {
    b.addEventListener('click', function () { deleteConversation(b.getAttribute('data-conv-delete')); });
  });
  renderTaskConvOptions();
}

function renderAgents() {
  var list = $('#agentList');
  $('#agentEmpty').hidden = state.agents.length > 0;
  list.innerHTML = state.agents.map(function (a) {
    var p = presenceOf(a);
    var svcName = a.service || '';
    var conn = connectionLabel(a);
    var sub = [a.role, svcName, AGENT_TYPES[a.type] || a.type].filter(Boolean).join(' · ');
    if (a.enabled === false || a.enabled === 0) sub += (sub ? ' · ' : '') + 'معطّل';
    return '<li><div class="side-item" data-agent-row="' + esc(a.id) + '">' +
      agentAvatarHtml(a) +
      '<span class="grow"><span class="title">' + esc(a.name) + '</span>' +
      '<span class="sub">' + esc(sub) + '</span></span>' +
      '<span class="conn-label conn-' + conn.state + '">' + conn.label + '</span>' +
      '<span class="dot dot-' + p + '" title="' + presenceLabel(p) + '"></span>' +
      '<span class="agent-actions">' +
      '<button type="button" data-agent-edit="' + esc(a.id) + '" title="تعديل">✎</button>' +
      '<button type="button" data-agent-share="' + esc(a.id) + '" title="مشاركة">⇪</button>' +
      '<button type="button" data-agent-delete="' + esc(a.id) + '" title="حذف">🗑</button>' +
      '</span></div></li>';
  }).join('');
  $all('[data-agent-edit]', list).forEach(function (b) {
    b.addEventListener('click', function () { openAgentEditModal(b.getAttribute('data-agent-edit')); });
  });
  $all('[data-agent-share]', list).forEach(function (b) {
    b.addEventListener('click', function () { openShareModal(b.getAttribute('data-agent-share')); });
  });
  $all('[data-agent-delete]', list).forEach(function (b) {
    b.addEventListener('click', function () { deleteAgent(b.getAttribute('data-agent-delete')); });
  });
}

var VIEW_TITLES = {
  chat: 'المحادثة', tasks: 'المهام', vault: 'الخزنة', schedule: 'الجدولة',
  approvals: 'الموافقات', search: 'البحث', notifications: 'الإشعارات',
  activity: 'النشاط', settings: 'الإعدادات'
};
function switchView(view) {
  state.currentView = view;
  $all('.side-nav-item').forEach(function (t) {
    t.classList.toggle('active', t.getAttribute('data-view') === view);
  });
  var title = $('#viewTitle');
  if (title) title.textContent = VIEW_TITLES[view] || view;
  $all('.view').forEach(function (v) {
    v.classList.toggle('active', v.id === 'view-' + view);
  });
  closeSidebarMobile();
  if (view === 'notifications') loadNotifications(false);
  else if (view === 'tasks') loadTasks();
  else if (view === 'schedule') loadSchedules();
  else if (view === 'approvals') loadApprovals(false);
  else if (view === 'vault') loadVault();
  else if (view === 'activity') loadActivity();
  else if (view === 'settings') loadSettings();
  else if (view === 'search') { var i = $('#searchInput'); if (i) i.focus(); }
}

function openSidebarMobile() {
  $('#sidebar').classList.add('open');
  $('#sidebarOverlay').hidden = false;
}
function closeSidebarMobile() {
  $('#sidebar').classList.remove('open');
  $('#sidebarOverlay').hidden = true;
}

/* ================= المحادثة والرسائل ================= */

function openConversation(id) {
  state.currentConversationId = id;
  state.streaming = {};
  setReplying(false);
  markConversationRead(id, false);
  renderConversations();
  switchView('chat');
  renderChatHead();
  var list = $('#messageList');
  list.innerHTML = '<p class="loading-note">جارٍ تحميل الرسائل…</p>';
  api('/api/conversations/' + encodeURIComponent(id) + '/messages').then(function (data) {
    if (String(state.currentConversationId) !== String(id)) return;
    var messages = asArray(data, ['messages', 'items']);
    list.innerHTML = '';
    if (!messages.length) {
      list.innerHTML = '<p class="loading-note">لا رسائل بعد — ابدأ الكلام مع فريقك.</p>';
    }
    messages.forEach(appendMessage);
    scrollMessages();
  }).catch(function (err) {
    list.innerHTML = '<p class="loading-note">' + esc(err.message) + '</p>';
  });
  $('#composerInput').focus();
}

function renderChatHead() {
  var conv = conversationById(state.currentConversationId);
  $('#chatEmpty').hidden = !!conv;
  $('#chatPane').hidden = !conv;
  if (!conv) return;
  $('#chatTitle').textContent = conv.title || 'محادثة';
  var tpl = TEMPLATES[conv.template];
  $('#chatTemplate').textContent = tpl ? tpl.label : (conv.template || '');
  var ids = convAgentIds(conv);
  var agents = ids.length
    ? ids.map(agentById).filter(Boolean)
    : state.agents;
  $('#chatAgents').innerHTML = agents.map(function (a) {
    var p = presenceOf(a);
    return '<span class="chip chip-gray agent-chip">' + agentAvatarHtml(a, 'avatar-sm') +
      '<span class="dot dot-' + p + '"></span>' + esc(a.name) + '</span>';
  }).join('');
}

function highlightMentions(text) {
  var html = esc(text);
  state.agents.forEach(function (a) {
    if (!a.name) return;
    var needle = '@' + esc(a.name);
    html = html.split(needle).join('<span class="mention">' + needle + '</span>');
  });
  return html;
}

function messageHtml(m) {
  var mine = m.sender_type === 'user' ||
    (state.user && String(m.sender_id) === String(state.user.id));
  if (m.sender_type === 'system') {
    return '<div class="msg msg-system"><div class="msg-body">' +
      esc(m.text || '') + '</div></div>';
  }
  var name = m.sender_name || (mine ? (state.user && state.user.name) : 'مساعد') || 'مساعد';
  var agent = (!mine && m.sender_type === 'agent' && m.sender_id != null)
    ? agentById(m.sender_id) : null;
  if (!agent && !mine && m.sender_type === 'agent') {
    agent = state.agents.filter(function (a) { return a.name === name; })[0] || null;
  }
  var avatar = mine
    ? '<span class="avatar avatar-user">' + esc(initial(name)) + '</span>'
    : agentAvatarHtml(agent || { name: name });
  var color = (!mine && agent) ? agentColor(agent) : '';
  var own = mine && m.id;
  return '<div class="msg' + (mine ? ' msg-mine' : '') + '" data-msg-id="' + esc(m.id || '') + '">' +
    avatar +
    '<div class="msg-body"><div class="msg-head">' +
    '<span class="msg-sender"' + (color ? ' style="color:' + color + '"' : '') + '>' +
    esc(name) + '</span>' +
    '<span class="msg-time">' + esc(fmtDate(m.created_at)) + '</span></div>' +
    '<div class="msg-text">' + highlightMentions(m.text || '') + '</div>' +
    '<div class="msg-actions">' +
    '<button type="button" data-msg-copy="' + esc(m.id || '') + '">نسخ</button>' +
    (own ? '<button type="button" data-msg-edit="' + esc(m.id) + '">تعديل</button>' +
      '<button type="button" data-msg-delete="' + esc(m.id) + '">حذف</button>' : '') +
    '</div></div></div>';
}

function appendMessage(m) {
  var list = $('#messageList');
  var placeholder = $('.loading-note', list);
  if (placeholder) placeholder.remove();
  if (m.id && $('[data-msg-id="' + CSS.escape(String(m.id)) + '"]', list)) return;
  var wrap = document.createElement('div');
  wrap.innerHTML = messageHtml(m);
  var el = wrap.firstChild;
  el._msgText = m.text || '';
  list.appendChild(el);
  bindMessageActions(list);
  scrollMessages();
}
function bindMessageActions(root) {
  if (!root) return;
  $all('[data-msg-copy]', root).forEach(function (b) {
    if (b._bound) return; b._bound = true;
    b.addEventListener('click', function () {
      var el = b.closest('.msg');
      var text = (el && el._msgText) ||
        (el && $('.msg-text', el) && $('.msg-text', el).textContent) || '';
      copyText(text, 'تم نسخ الرسالة.');
    });
  });
  $all('[data-msg-edit]', root).forEach(function (b) {
    if (b._bound) return; b._bound = true;
    b.addEventListener('click', function () {
      editMessage(b.getAttribute('data-msg-edit'), b.closest('.msg'));
    });
  });
  $all('[data-msg-delete]', root).forEach(function (b) {
    if (b._bound) return; b._bound = true;
    b.addEventListener('click', function () {
      deleteMessage(b.getAttribute('data-msg-delete'));
    });
  });
}
function editMessage(id, el) {
  var current = (el && el._msgText) ||
    (el && $('.msg-text', el) && $('.msg-text', el).textContent) || '';
  var m = openModal('تعديل الرسالة',
    '<form id="editMsgForm"><div class="field">' +
    '<textarea id="editMsgText" rows="4">' + esc(current) + '</textarea></div>' +
    '<p class="form-error" id="editMsgError" hidden></p>' +
    '<div class="modal-foot"><button type="submit" class="btn btn-primary">حفظ التعديل</button>' +
    '<button type="button" class="btn btn-ghost" data-close2>إلغاء</button></div></form>');
  $('[data-close2]', m).addEventListener('click', closeModal);
  $('#editMsgForm', m).addEventListener('submit', function (ev) {
    ev.preventDefault();
    var text = $('#editMsgText', m).value.trim();
    if (!text) return;
    api('/api/conversations/' + encodeURIComponent(state.currentConversationId) +
      '/messages/' + encodeURIComponent(id), { method: 'PATCH', body: { text: text } })
      .then(function (msg) {
        closeModal();
        toast('تم تعديل الرسالة.', 'success');
        var old = $('[data-msg-id="' + CSS.escape(String(id)) + '"]');
        if (old && msg) {
          var wrap = document.createElement('div');
          wrap.innerHTML = messageHtml(msg);
          var fresh = wrap.firstChild;
          fresh._msgText = msg.text || text;
          old.replaceWith(fresh);
          bindMessageActions($('#messageList'));
        }
      }).catch(function (err) {
        var e = $('#editMsgError', m);
        e.textContent = err.message; e.hidden = false;
      });
  });
}
function deleteMessage(id) {
  confirmModal('حذف الرسالة', 'ستُحذف هذه الرسالة نهائيًا. متأكد؟', 'حذف نهائي')
    .then(function (ok) {
      if (!ok) return;
      api('/api/conversations/' + encodeURIComponent(state.currentConversationId) +
        '/messages/' + encodeURIComponent(id), { method: 'DELETE' })
        .then(function () {
          var el = $('[data-msg-id="' + CSS.escape(String(id)) + '"]');
          if (el) el.remove();
          toast('تم حذف الرسالة.', 'success');
        }).catch(function (err) { toast(err.message, 'error'); });
    });
}

function scrollMessages() {
  var list = $('#messageList');
  list.scrollTop = list.scrollHeight;
}

/* بث مباشر (delta) */
function appendDelta(ev) {
  var key = String(ev.agent_id || ev.agent_name || 'agent');
  var el = state.streaming[key];
  if (!el || !document.body.contains(el)) {
    var list = $('#messageList');
    var placeholder = $('.loading-note', list);
    if (placeholder) placeholder.remove();
    var wrap = document.createElement('div');
    wrap.innerHTML = messageHtml({
      sender_type: 'agent', sender_id: ev.agent_id,
      sender_name: ev.agent_name || 'مساعد',
      text: '', created_at: new Date().toISOString()
    });
    el = wrap.firstChild;
    el.classList.add('msg-streaming');
    list.appendChild(el);
    state.streaming[key] = el;
  }
  var textEl = $('.msg-text', el);
  textEl.textContent += ev.text || '';
  showTyping(ev.agent_name);
  scrollMessages();
}

function clearStreamingFor(message) {
  Object.keys(state.streaming).forEach(function (key) {
    var el = state.streaming[key];
    var senderEl = el && $('.msg-sender', el);
    if (senderEl && message.sender_name && senderEl.textContent === message.sender_name) {
      el.remove();
      delete state.streaming[key];
    }
  });
}

function showTyping(name) {
  if (!name) return;
  var bar = $('#typingBar');
  bar.textContent = name + ' يكتب الآن…';
  bar.hidden = false;
  clearTimeout(state.typingTimers[name]);
  state.typingTimers[name] = setTimeout(function () { hideTyping(name); }, 6000);
}
function hideTyping(name) {
  if (name) clearTimeout(state.typingTimers[name]);
  $('#typingBar').hidden = true;
}

function sendMessage(ev) {
  ev.preventDefault();
  var input = $('#composerInput');
  var text = input.value.trim();
  if (!text || !state.currentConversationId) return;
  var btn = $('#sendBtn');
  btn.disabled = true;
  hideMentionMenu();
  api('/api/conversations/' + encodeURIComponent(state.currentConversationId) + '/messages', {
    method: 'POST', body: { text: text }
  }).then(function (data) {
    setReplying(true);
    input.value = '';
    autoGrow(input);
    var msg = (data && data.message) || data;
    if (msg && msg.text) appendMessage(msg);
    else appendMessage({
      sender_type: 'user', sender_name: state.user && state.user.name,
      text: text, created_at: new Date().toISOString()
    });
  }).catch(function (err) {
    setReplying(false);
    toast(err.message, 'error');
  }).finally(function () {
    btn.disabled = false;
    input.focus();
  });
}

function autoGrow(el) {
  el.style.height = 'auto';
  el.style.height = Math.min(140, el.scrollHeight) + 'px';
}

/* ================= المنشن @ ================= */

var mentionState = { start: -1, items: [], sel: 0 };

function mentionCandidates() {
  var conv = conversationById(state.currentConversationId);
  var ids = convAgentIds(conv);
  var pool = ids.length ? ids.map(agentById).filter(Boolean) : state.agents;
  return pool.filter(function (a) { return a.enabled !== false && a.enabled !== 0; });
}

function updateMentionMenu() {
  var input = $('#composerInput');
  var pos = input.selectionStart;
  var before = input.value.slice(0, pos);
  var match = before.match(/@([^\s@]*)$/);
  if (!match) { hideMentionMenu(); return; }
  var query = match[1].toLowerCase();
  mentionState.start = pos - match[0].length;
  mentionState.items = mentionCandidates().filter(function (a) {
    return String(a.name).toLowerCase().indexOf(query) !== -1;
  });
  mentionState.sel = 0;
  renderMentionMenu();
}

function renderMentionMenu() {
  var menu = $('#mentionMenu');
  if (!mentionState.items.length) { hideMentionMenu(); return; }
  menu.innerHTML = mentionState.items.map(function (a, i) {
    var p = presenceOf(a);
    return '<button type="button" class="mention-item' + (i === mentionState.sel ? ' sel' : '') +
      '" data-mention="' + i + '">' +
      '<span class="avatar">' + esc(initial(a.name)) + '</span>' +
      '<span class="grow"><span class="title">' + esc(a.name) + '</span>' +
      '<span class="sub">' + esc(a.role || '') + '</span></span>' +
      '<span class="dot dot-' + p + '"></span></button>';
  }).join('');
  menu.hidden = false;
  $all('[data-mention]', menu).forEach(function (b) {
    b.addEventListener('mousedown', function (ev) {
      ev.preventDefault();
      insertMention(mentionState.items[Number(b.getAttribute('data-mention'))]);
    });
  });
}

function hideMentionMenu() {
  $('#mentionMenu').hidden = true;
  mentionState.start = -1;
  mentionState.items = [];
}

function insertMention(agent) {
  if (!agent) return;
  var input = $('#composerInput');
  var pos = input.selectionStart;
  var start = mentionState.start >= 0 ? mentionState.start : pos;
  var insert = '@' + agent.name + ' ';
  input.value = input.value.slice(0, start) + insert + input.value.slice(pos);
  var caret = start + insert.length;
  input.focus();
  input.setSelectionRange(caret, caret);
  hideMentionMenu();
  autoGrow(input);
}

function onComposerKeydown(ev) {
  var menuOpen = !$('#mentionMenu').hidden && mentionState.items.length;
  if (menuOpen && (ev.key === 'ArrowDown' || ev.key === 'ArrowUp')) {
    ev.preventDefault();
    var dir = ev.key === 'ArrowDown' ? 1 : -1;
    mentionState.sel = (mentionState.sel + dir + mentionState.items.length) % mentionState.items.length;
    renderMentionMenu();
    return;
  }
  if (menuOpen && (ev.key === 'Enter' || ev.key === 'Tab')) {
    ev.preventDefault();
    insertMention(mentionState.items[mentionState.sel]);
    return;
  }
  if (menuOpen && ev.key === 'Escape') { hideMentionMenu(); return; }
  if (ev.key === 'Enter' && !ev.shiftKey) {
    ev.preventDefault();
    $('#composer').requestSubmit();
  }
}

/* ================= مودال عام ================= */

function openModal(title, bodyHtml) {
  closeModal();
  var backdrop = document.createElement('div');
  backdrop.className = 'modal-backdrop';
  backdrop.id = 'modalBackdrop';
  backdrop.innerHTML =
    '<div class="modal" role="dialog" aria-modal="true">' +
    '<div class="modal-head"><h2>' + esc(title) + '</h2>' +
    '<button type="button" class="icon-btn" data-close aria-label="إغلاق">✕</button></div>' +
    bodyHtml + '</div>';
  $('#modalRoot').appendChild(backdrop);
  backdrop.addEventListener('mousedown', function (ev) {
    if (ev.target === backdrop) closeModal();
  });
  $('[data-close]', backdrop).addEventListener('click', closeModal);
  var first = $('input, select, textarea', backdrop);
  if (first) first.focus();
  return backdrop;
}
function closeModal() {
  var b = $('#modalBackdrop');
  if (b) b.remove();
}
document.addEventListener('keydown', function (ev) {
  if (ev.key === 'Escape') closeModal();
});

function confirmModal(title, text, confirmLabel) {
  return new Promise(function (resolve) {
    var m = openModal(title,
      '<p style="margin-top:0;color:var(--muted)">' + esc(text) + '</p>' +
      '<div class="modal-foot">' +
      '<button type="button" class="btn btn-danger" id="confirmYes">' + esc(confirmLabel || 'تأكيد') + '</button>' +
      '<button type="button" class="btn btn-ghost" id="confirmNo">إلغاء</button></div>');
    $('#confirmYes', m).addEventListener('click', function () { closeModal(); resolve(true); });
    $('#confirmNo', m).addEventListener('click', function () { closeModal(); resolve(false); });
  });
}

function agentCheckList(name, selectedIds) {
  selectedIds = (selectedIds || []).map(String);
  if (!state.agents.length) {
    return '<p class="empty-note">لا يوجد مساعدون بعد — أضف مساعدًا أولًا من السايدبار.</p>';
  }
  return '<div class="check-list">' + state.agents.map(function (a) {
    var checked = selectedIds.indexOf(String(a.id)) !== -1 ? ' checked' : '';
    return '<label class="check-item"><input type="checkbox" name="' + name +
      '" value="' + esc(a.id) + '"' + checked + '>' +
      agentAvatarHtml(a, 'avatar-sm') +
      '<span><strong>' + esc(a.name) + '</strong> ' +
      '<span class="sub">' + esc(a.role || '') + '</span></span></label>';
  }).join('') + '</div>';
}

function checkedValues(root, name) {
  return $all('input[name="' + name + '"]:checked', root).map(function (i) {
    var n = Number(i.value);
    return isNaN(n) ? i.value : n;
  });
}

function optionsHtml(map, selected) {
  return Object.keys(map).map(function (k) {
    return '<option value="' + k + '"' + (k === selected ? ' selected' : '') + '>' +
      esc(map[k]) + '</option>';
  }).join('');
}

/* ================= إنشاء محادثة ================= */

function openConversationModal() {
  var templates = Object.keys(TEMPLATES).map(function (key, i) {
    return '<label class="radio-card"><input type="radio" name="tpl" value="' + key + '"' +
      (i === 1 ? ' checked' : '') + '><strong>' + TEMPLATES[key].label + '</strong>' +
      '<p>' + TEMPLATES[key].desc + '</p></label>';
  }).join('');
  var m = openModal('محادثة جماعية جديدة',
    '<form id="convForm">' +
    '<div class="field"><label for="convTitle">عنوان المحادثة</label>' +
    '<input id="convTitle" type="text" placeholder="مثال: فريق التسويق" required></div>' +
    '<div class="field"><label>طريقة عمل الفريق</label>' +
    '<div class="radio-cards">' + templates + '</div></div>' +
    '<div class="field"><label>المساعدون المشاركون</label>' +
    agentCheckList('convAgents', state.agents.map(function (a) { return a.id; })) + '</div>' +
    '<p class="form-error" id="convError" hidden></p>' +
    '<div class="modal-foot"><button type="submit" class="btn btn-primary">إنشاء المحادثة</button>' +
    '<button type="button" class="btn btn-ghost" data-close2>إلغاء</button></div></form>');
  $('[data-close2]', m).addEventListener('click', closeModal);
  $('#convForm', m).addEventListener('submit', function (ev) {
    ev.preventDefault();
    var title = $('#convTitle', m).value.trim();
    var tpl = ($('input[name="tpl"]:checked', m) || {}).value || 'mention';
    var agentIds = checkedValues(m, 'convAgents');
    var errEl = $('#convError', m);
    if (!title) {
      errEl.textContent = 'اكتب عنوانًا للمحادثة.';
      errEl.hidden = false;
      return;
    }
    var btn = $('button[type="submit"]', m);
    btn.disabled = true;
    api('/api/conversations', {
      method: 'POST',
      body: { title: title, template: tpl, agent_ids: agentIds }
    }).then(function (data) {
      var conv = (data && data.conversation) || data;
      if (conv && conv.id) {
        if (!conv.agent_ids) conv.agent_ids = agentIds;
        if (!conv.template) conv.template = tpl;
        if (!conv.title) conv.title = title;
        state.conversations.unshift(conv);
        closeModal();
        toast('تم إنشاء المحادثة.', 'success');
        openConversation(conv.id);
      } else {
        closeModal();
        return loadMe();
      }
    }).catch(function (err) {
      errEl.textContent = err.message;
      errEl.hidden = false;
      btn.disabled = false;
    });
  });
}

function openConversationEditModal(id) {
  var conv = conversationById(id);
  if (!conv) return;
  var templates = Object.keys(TEMPLATES).map(function (key) {
    return '<label class="radio-card"><input type="radio" name="tpl" value="' + key + '"' +
      (key === conv.template ? ' checked' : '') + '><strong>' + TEMPLATES[key].label + '</strong>' +
      '<p>' + TEMPLATES[key].desc + '</p></label>';
  }).join('');
  var m = openModal('تعديل المحادثة',
    '<form id="convEditForm">' +
    '<div class="field"><label for="convEditTitle">عنوان المحادثة</label>' +
    '<input id="convEditTitle" type="text" value="' + esc(conv.title || '') + '" required></div>' +
    '<div class="field"><label>طريقة عمل الفريق</label>' +
    '<div class="radio-cards">' + templates + '</div></div>' +
    '<div class="field"><label>المساعدون المشاركون</label>' +
    agentCheckList('convEditAgents', convAgentIds(conv)) + '</div>' +
    '<p class="form-error" id="convEditError" hidden></p>' +
    '<div class="modal-foot"><button type="submit" class="btn btn-primary">حفظ التعديلات</button>' +
    '<button type="button" class="btn btn-ghost" data-close2>إلغاء</button></div></form>');
  $('[data-close2]', m).addEventListener('click', closeModal);
  $('#convEditForm', m).addEventListener('submit', function (ev) {
    ev.preventDefault();
    var btn = $('button[type="submit"]', m);
    btn.disabled = true;
    api('/api/conversations/' + encodeURIComponent(id), {
      method: 'PATCH',
      body: {
        title: $('#convEditTitle', m).value.trim(),
        template: ($('input[name="tpl"]:checked', m) || {}).value || conv.template,
        agent_ids: checkedValues(m, 'convEditAgents')
      }
    }).then(function (updated) {
      var idx = -1;
      state.conversations.forEach(function (c, i) {
        if (String(c.id) === String(id)) idx = i;
      });
      if (idx !== -1 && updated && updated.id) state.conversations[idx] = updated;
      closeModal();
      toast('تم حفظ تعديلات المحادثة.', 'success');
      renderConversations();
      renderChatHead();
    }).catch(function (err) {
      var e = $('#convEditError', m);
      e.textContent = err.message; e.hidden = false;
      btn.disabled = false;
    });
  });
}
function deleteConversation(id) {
  var conv = conversationById(id);
  var mine = conv && state.user && String(conv.owner_id) === String(state.user.id);
  confirmModal(mine ? 'حذف المحادثة' : 'مغادرة المحادثة',
    mine
      ? 'ستُحذف «' + (conv.title || '') + '» وكل رسائلها وملاحظاتها وملفاتها نهائيًا. متأكد؟'
      : 'هتسيب «' + ((conv && conv.title) || '') + '» ومش هتشوفها تاني. متأكد؟',
    mine ? 'حذف نهائي' : 'مغادرة')
    .then(function (ok) {
      if (!ok) return;
      api('/api/conversations/' + encodeURIComponent(id), { method: 'DELETE' })
        .then(function () {
          state.conversations = state.conversations.filter(function (c) {
            return String(c.id) !== String(id);
          });
          if (String(state.currentConversationId) === String(id)) {
            state.currentConversationId = null;
            renderChatHead();
          }
          renderConversations();
          toast(mine ? 'تم حذف المحادثة.' : 'غادرت المحادثة.', 'success');
        }).catch(function (err) { toast(err.message, 'error'); });
    });
}
function shareConversation(id) {
  var conv = conversationById(id);
  if (!conv) return;
  fetchInviteCode(conv.id).then(function (info) {
    if (!info || !info.code) throw new Error('حدث خطأ');
    conv.invite_code = info.code;
    var text = info.share_text_ar ||
      ('انضم لمحادثة «' + conv.title + '» في فريق AI: ' + info.join_url +
       ' (كود الدعوة: ' + info.code + ')');
    shareText(conv.title || 'فريق AI', text, info.join_url);
  }).catch(function (err) { toast(err.message, 'error'); });
}

/* ================= المساعدون: إضافة / تعديل / مشاركة / حذف ================= */

/* ================= إضافة AI: اختر خدمة ثم خطوة واحدة ================= */

var FALLBACK_CATALOG = [
  { id: 'muse', name: 'Muse', method: 'bridge', provider: '', default_model: '', base_url: '', key_hint: '', popular: true, category: 'agent', keywords: '',
    paste_hint_ar: 'هنعملك رسالة ربط واحدة — انسخها والصقها عند Muse.', paste_hint_en: 'We create one connect message — copy and paste it to Muse.' },
  { id: 'claude', name: 'Claude / Anthropic', method: 'both', provider: 'claude', default_model: 'claude-sonnet-4-5', base_url: 'https://api.anthropic.com/v1', key_hint: 'sk-ant-…', popular: true, category: 'api', keywords: '',
    paste_hint_ar: 'الصق مفتاح API أو اعمل رسالة ربط.', paste_hint_en: 'Paste an API key or create a connect message.' },
  { id: 'chatgpt', name: 'ChatGPT / OpenAI', method: 'api', provider: 'openai', default_model: 'gpt-4o-mini', base_url: 'https://api.openai.com/v1', key_hint: 'sk-…', popular: true, category: 'api', keywords: '',
    paste_hint_ar: 'الصق مفتاح OpenAI. تطبيق ChatGPT ما يقدرش يفضل متصل، فالـbridge بتاعه Codex.', paste_hint_en: 'Paste your OpenAI key. The ChatGPT app cannot stay connected; its bridge is Codex.' },
  { id: 'custom_api', name: 'Custom API', method: 'api', provider: 'custom', default_model: '', base_url: '', key_hint: 'sk-…', popular: true, category: 'api', keywords: '',
    paste_hint_ar: 'الصق المفتاح وحط base_url والموديل في متقدم.', paste_hint_en: 'Paste the key and put base_url and model under Advanced.' },
  { id: 'bridge', name: 'Other agent (Bridge)', method: 'bridge', provider: '', default_model: '', base_url: '', key_hint: '', popular: true, category: 'agent', keywords: '',
    paste_hint_ar: 'رسالة ربط واحدة لأي agent.', paste_hint_en: 'One connect message for any agent.' },
  { id: 'demo', name: 'Demo', method: 'demo', provider: '', default_model: '', base_url: '', key_hint: '', popular: true, category: 'demo', keywords: '',
    paste_hint_ar: 'تجريبي من غير مفتاح.', paste_hint_en: 'Demo with no key.' }
];

function uiLang() { return localStorage.getItem('ai_team_lang') || 'ar'; }
function svcHint(s) { return uiLang() === 'en' ? (s.paste_hint_en || s.paste_hint_ar || '') : (s.paste_hint_ar || ''); }

function loadCatalog() {
  return api('/api/catalog').then(function (data) {
    var list = asArray(data, ['services', 'catalog', 'items']);
    if (list.length) state.catalog = list;
  }).catch(function () { /* fallback list stays */ });
}

function favServices() {
  try { return JSON.parse(localStorage.getItem('ai_team_fav_services') || '[]'); } catch (e) { return []; }
}
function toggleFav(id) {
  var favs = favServices();
  var i = favs.indexOf(id);
  if (i === -1) favs.push(id); else favs.splice(i, 1);
  localStorage.setItem('ai_team_fav_services', JSON.stringify(favs));
  return favs;
}
function recentServices() {
  try { return JSON.parse(localStorage.getItem('ai_team_recent_services') || '[]'); } catch (e) { return []; }
}
function markRecent(id) {
  var list = recentServices().filter(function (x) { return x !== id; });
  list.unshift(id);
  localStorage.setItem('ai_team_recent_services', JSON.stringify(list.slice(0, 8)));
}

var SVC_COLORS = ['#ea6a12', '#0f766e', '#b45309', '#0369a1', '#be185d', '#4d7c0f', '#7c3aed', '#0e7490'];
function svcColor(id) {
  var h = 0, s = String(id || '');
  for (var i = 0; i < s.length; i++) h = (h * 31 + s.charCodeAt(i)) >>> 0;
  return SVC_COLORS[h % SVC_COLORS.length];
}
function methodLabel(method) {
  if (method === 'api') return 'بمفتاح API';
  if (method === 'bridge') return 'برسالة ربط';
  if (method === 'both') return 'مفتاح أو ربط';
  return 'تجريبي';
}
function connectionLabel(a) {
  var cs = a.connection_state ||
    (a.type === 'demo' ? 'ready' : a.type === 'bridge'
      ? (presenceOf(a) === 'off' ? 'waiting_link' : 'connected')
      : (a.secret_id ? 'connected' : 'needs_key'));
  var labels = {
    connected: 'متصل', waiting_link: 'مستني الربط',
    needs_key: 'محتاج مفتاح', ready: 'جاهز'
  };
  return { state: cs, label: labels[cs] || cs };
}

/* تحقق فوري من الموديل: منع نموذج من عيلة تانية (سبب 400 الشائع) */
var MODEL_FAMILY_CLIENT = [
  { id: 'claude', label: 'Claude/Anthropic', re: /^(claude[-_]|anthropic\/)/i },
  { id: 'openai', label: 'OpenAI/ChatGPT', re: /^(gpt-|o[134](-|$)|chatgpt-|ft:gpt-|openai\/)/i },
  { id: 'gemini', label: 'Gemini/Google', re: /^(gemini-|google\/gemini)/i },
  { id: 'grok', label: 'Grok/xAI', re: /^grok-/i },
  { id: 'deepseek', label: 'DeepSeek', re: /^(deepseek[-/]|deepseek-ai\/)/i },
  { id: 'qwen', label: 'Qwen', re: /^qwen/i },
  { id: 'mistral', label: 'Mistral', re: /^(mistral-|codestral-|ministral-|open-mistral|open-mixtral)/i }
];
var SERVICE_FAMILY_CLIENT = { chatgpt: 'openai', claude: 'claude', gemini: 'gemini',
  grok: 'grok', deepseek: 'deepseek', qwen: 'qwen', mistral: 'mistral' };
function clientModelCheck(service, model) {
  if (!service) return { ok: true };
  var m = String(model || '').trim();
  var suggested = service.default_model || '';
  var examples = service.model_examples || (suggested ? [suggested] : []);
  if (!m) {
    if (suggested) return { ok: true, suggested: suggested };
    return { ok: false, suggested: suggested, examples: examples,
      message: 'لازم تكتب اسم الموديل لخدمة ' + service.name +
        ' (مفيش افتراضي معروف) وإلا المزود هيرد 400.' };
  }
  if (/\s/.test(m) || /^https?:\/\//i.test(m)) {
    return { ok: false, suggested: suggested, examples: examples,
      message: 'اسم الموديل شكله غلط (مسافات/رابط). اكتبه زي ما هو عند المزود' +
        (suggested ? ' أو استخدم الافتراضي الصحيح: ' + suggested : '') + '.' };
  }
  var fam = null;
  MODEL_FAMILY_CLIENT.forEach(function (f) { if (!fam && f.re.test(m)) fam = f; });
  var expected = SERVICE_FAMILY_CLIENT[service.id];
  if (fam && expected && fam.id !== expected) {
    return { ok: false, suggested: suggested, examples: examples,
      message: 'الموديل «' + m + '» بتاع ' + fam.label + ' مش ' + service.name +
        ' — عشان كده المزود بيرد 400. الافتراضي الصحيح: ' + suggested +
        (examples.length ? ' (أمثلة: ' + examples.join('، ') + ')' : '') + '.' };
  }
  return { ok: true, suggested: suggested, examples: examples };
}
function modelHintHtml(service) {
  if (!service) return '';
  var examples = service.model_examples ||
    (service.default_model ? [service.default_model] : []);
  var hint = uiLang() === 'en'
    ? (service.model_hint_en || service.model_hint_ar || '')
    : (service.model_hint_ar || '');
  return (hint ? '<p class="hint">' + esc(hint) + '</p>' : '') +
    (examples.length
      ? '<div class="model-examples">' + examples.map(function (ex) {
          return '<button type="button" class="model-example" data-model-example="' +
            esc(ex) + '">' + esc(ex) + '</button>';
        }).join('') + '</div>'
      : '') +
    '<div class="model-warning" data-model-warning hidden></div>';
}
function bindModelField(root, service, inputSel) {
  var input = $(inputSel, root);
  if (!input || !service) return;
  var warn = $('[data-model-warning]', root);
  var check = function () {
    var r = clientModelCheck(service, input.value);
    if (warn) {
      warn.hidden = r.ok;
      warn.textContent = r.ok ? '' : '⚠️ ' + r.message;
    }
    return r;
  };
  input.addEventListener('input', check);
  $all('[data-model-example]', root).forEach(function (b) {
    b.addEventListener('click', function () {
      input.value = b.getAttribute('data-model-example');
      check();
      input.focus();
    });
  });
  check();
}
function catalogService(id) {
  return state.catalog.filter(function (x) { return x.id === id; })[0] || null;
}

function openAgentModal() {
  if (!state.catalog.length) state.catalog = FALLBACK_CATALOG;
  var filter = 'popular';
  var query = '';
  var m = openModal('إضافة AI — اختر الخدمة',
    '<div class="catalog-tools">' +
    '<input id="catalogSearch" class="catalog-search" type="search" placeholder="ابحث بالاسم… مثال: DeepSeek أو Cursor">' +
    '<div class="filter-chips" id="catalogFilters">' +
    '<button type="button" class="filter-chip active" data-filter="popular">المشهورين</button>' +
    '<button type="button" class="filter-chip" data-filter="all">الكل</button>' +
    '<button type="button" class="filter-chip" data-filter="api">بمفتاح API</button>' +
    '<button type="button" class="filter-chip" data-filter="bridge">برسالة ربط</button>' +
    '<button type="button" class="filter-chip" data-filter="favorites">المفضلة ★</button>' +
    '<button type="button" class="filter-chip" data-filter="recent">أخيرًا</button>' +
    '</div>' +
    '<span class="catalog-count" id="catalogCount"></span>' +
    '</div>' +
    '<div id="serviceGrid" class="service-grid"></div>');
  var modalEl = $('.modal', m);
  if (modalEl) modalEl.classList.add('modal-wide');

  function visibleServices() {
    var list = state.catalog.slice();
    var favs = favServices(), recents = recentServices();
    if (filter === 'popular') list = list.filter(function (s) { return s.popular; });
    else if (filter === 'api') list = list.filter(function (s) { return s.method === 'api' || s.method === 'both'; });
    else if (filter === 'bridge') list = list.filter(function (s) { return s.method === 'bridge' || s.method === 'both'; });
    else if (filter === 'favorites') list = list.filter(function (s) { return favs.indexOf(s.id) !== -1; });
    else if (filter === 'recent') {
      list = recents.map(function (id) {
        return list.filter(function (s) { return s.id === id; })[0];
      }).filter(Boolean);
    }
    if (query) {
      var q = query.toLowerCase();
      list = state.catalog.filter(function (s) {
        return (s.id + ' ' + s.name + ' ' + (s.keywords || '') + ' ' + (s.category || ''))
          .toLowerCase().indexOf(q) !== -1;
      });
    }
    return list;
  }

  function renderGrid() {
    var list = visibleServices();
    var favs = favServices();
    $('#catalogCount', m).textContent = list.length + ' خدمة';
    var grid = $('#serviceGrid', m);
    if (!list.length) {
      grid.innerHTML = '<p class="empty-note">مفيش خدمة بالاسم ده. جرّب كلمة تانية أو اختر «الكل».</p>';
      return;
    }
    grid.innerHTML = list.map(function (s) {
      var fav = favs.indexOf(s.id) !== -1;
      return '<div class="service-card" role="button" tabindex="0" data-service="' + esc(s.id) + '">' +
        '<button type="button" class="fav-btn' + (fav ? ' on' : '') + '" data-fav="' + esc(s.id) +
        '" title="المفضلة" aria-label="المفضلة">' + (fav ? '★' : '☆') + '</button>' +
        serviceAvatarHtml(s) +
        '<span class="svc-name">' + esc(s.name) + '</span>' +
        '<span class="method-badge ' + esc(s.method) + '">' + methodLabel(s.method) + '</span>' +
        '</div>';
    }).join('');
    $all('[data-service]', grid).forEach(function (card) {
      var pick = function () {
        var s = state.catalog.filter(function (x) {
          return x.id === card.getAttribute('data-service');
        })[0];
        if (s) openAgentStep(s);
      };
      card.addEventListener('click', pick);
      card.addEventListener('keydown', function (ev) {
        if (ev.key === 'Enter' || ev.key === ' ') { ev.preventDefault(); pick(); }
      });
    });
    $all('[data-fav]', grid).forEach(function (b) {
      b.addEventListener('click', function (ev) {
        ev.stopPropagation();
        toggleFav(b.getAttribute('data-fav'));
        renderGrid();
      });
    });
  }

  $('#catalogSearch', m).addEventListener('input', function (ev) {
    query = ev.target.value.trim();
    renderGrid();
  });
  $all('[data-filter]', m).forEach(function (b) {
    b.addEventListener('click', function () {
      filter = b.getAttribute('data-filter');
      $all('[data-filter]', m).forEach(function (x) {
        x.classList.toggle('active', x === b);
      });
      renderGrid();
    });
  });
  renderGrid();
  if (!state.catalogLoaded) {
    loadCatalog().then(function () { state.catalogLoaded = true; renderGrid(); });
  }
}

function openAgentStep(service) {
  loadVault(true).then(function () {
    var method = service.method === 'both' ? 'api' : service.method;
    var secretOptions = '<option value="">— بدون سر موجود —</option>' +
      state.vaultItems.map(function (v) {
        return '<option value="' + esc(v.id) + '">' + esc(v.name) + '</option>';
      }).join('');
    var m = openModal('إضافة ' + service.name,
      '<form id="agentForm">' +
      '<div class="step-head">' +
      serviceAvatarHtml(service) +
      '<div><h3>' + esc(service.name) + '</h3>' +
      '<span class="method-badge ' + esc(service.method) + '">' + methodLabel(service.method) + '</span></div>' +
      '</div>' +
      '<p class="hint" style="color:var(--muted)">' + esc(svcHint(service)) + '</p>' +
      (service.method === 'both'
        ? '<div class="method-choice">' +
          '<button type="button" data-method="api" class="active">بمفتاح API</button>' +
          '<button type="button" data-method="bridge">برسالة ربط</button></div>'
        : '') +
      '<div id="apiStep">' +
      '<div class="field"><label for="agKey">مفتاح API</label>' +
      '<input id="agKey" type="password" autocomplete="off" dir="ltr" placeholder="' +
      esc(service.key_hint || 'الصق المفتاح هنا') + '">' +
      '<p class="hint">هنحفظه مشفر في الخزنة تلقائيًا — مش لازم تروح الخزنة الأول.</p></div>' +
      '</div>' +
      '<div id="bridgeStep" hidden>' +
      '<p class="hint" style="color:var(--muted)">اضغط إنشاء وهنطلعلك رسالة واحدة تنسخها وتلصقها عند الـagent.</p>' +
      '</div>' +
      '<div class="field"><label for="agName">الاسم (اختياري)</label>' +
      '<input id="agName" type="text" placeholder="' + esc(service.name) + '"></div>' +
      '<details class="advanced"><summary>متقدم (اختياري)</summary>' +
      '<div class="grid-2">' +
      '<div class="field"><label for="agRole">الدور</label>' +
      '<input id="agRole" type="text" placeholder="مثال: كاتب محتوى"></div>' +
      '<div class="field"><label for="agVisibility">الظهور</label>' +
      '<select id="agVisibility">' + optionsHtml(VISIBILITY, 'private') + '</select></div>' +
      '</div>' +
      '<div id="advancedApi">' +
      '<div class="grid-2">' +
      '<div class="field"><label for="agModel">الموديل</label>' +
      '<input id="agModel" type="text" dir="ltr" value="' + esc(service.default_model || '') + '">' +
      modelHintHtml(service) + '</div>' +
      '<div class="field"><label for="agBaseUrl">رابط الـAPI (base_url)</label>' +
      '<input id="agBaseUrl" type="url" dir="ltr" value="' + esc(service.base_url || '') +
      '" placeholder="https://…"></div>' +
      '</div>' +
      '<div class="field"><label for="agSecret">أو سر موجود في الخزنة</label>' +
      '<select id="agSecret">' + secretOptions + '</select></div>' +
      '</div>' +
      '<div id="advancedBridge" hidden>' +
      '<div class="field"><label for="agWake">رابط الإيقاظ (Wake URL)</label>' +
      '<input id="agWake" type="url" placeholder="https://…" dir="ltr"></div>' +
      '</div>' +
      '</details>' +
      '<p class="form-error" id="agError" hidden></p>' +
      '<div class="modal-foot">' +
      '<button type="submit" class="btn btn-primary" id="agSubmit">إضافة الـAI</button>' +
      '<button type="button" class="btn btn-ghost" id="agBack">رجوع للخدمات</button>' +
      '</div></form>');

    function syncMethod() {
      $('#apiStep', m).hidden = method !== 'api';
      $('#bridgeStep', m).hidden = method !== 'bridge';
      $('#advancedApi', m).hidden = method !== 'api';
      $('#advancedBridge', m).hidden = method !== 'bridge';
      $('#agSubmit', m).textContent = method === 'bridge'
        ? 'إنشاء رسالة الربط' : 'إضافة الـAI';
      $all('[data-method]', m).forEach(function (b) {
        b.classList.toggle('active', b.getAttribute('data-method') === method);
      });
    }
    $all('[data-method]', m).forEach(function (b) {
      b.addEventListener('click', function () {
        method = b.getAttribute('data-method');
        syncMethod();
      });
    });
    syncMethod();
    bindModelField(m, service, '#agModel');
    $('#agBack', m).addEventListener('click', openAgentModal);

    $('#agentForm', m).addEventListener('submit', function (ev) {
      ev.preventDefault();
      var errEl = $('#agError', m);
      errEl.hidden = true;
      var apiKey = $('#agKey', m).value.trim();
      var secretVal = $('#agSecret', m).value;
      if (method === 'api' && !apiKey && !secretVal) {
        errEl.textContent = 'الصق مفتاح API، أو اختر سرًا موجودًا من «متقدم».';
        errEl.hidden = false;
        return;
      }
      if (method === 'api') {
        var mc = clientModelCheck(service, $('#agModel', m).value);
        if (!mc.ok) {
          errEl.textContent = mc.message;
          errEl.hidden = false;
          return;
        }
      }
      var body = {
        service: service.id,
        name: $('#agName', m).value.trim() || service.name,
        role: $('#agRole', m).value.trim(),
        type: method,
        provider: service.provider || null,
        model: $('#agModel', m).value.trim() || null,
        base_url: $('#agBaseUrl', m).value.trim() || null,
        visibility: $('#agVisibility', m).value,
        wake_url: $('#agWake', m).value.trim() || null
      };
      if (method === 'api' && apiKey) body.api_key = apiKey;
      if (method === 'api' && !apiKey && secretVal) {
        body.secret_id = isNaN(Number(secretVal)) ? secretVal : Number(secretVal);
      }
      var btn = $('#agSubmit', m);
      btn.disabled = true;
      btn.textContent = 'جارٍ الإضافة…';
      api('/api/agents', { method: 'POST', body: body }).then(function (data) {
        var agent = (data && data.agent) || data;
        markRecent(service.id);
        closeModal();
        toast('تمت إضافة ' + (agent.name || service.name) + '.', 'success');
        if (data && data.model_warning) {
          toast('⚠️ ' + (data.model_warning.message_ar || ''), 'error');
        }
        if (data && data.key_warning) {
          toast('⚠️ ' + (data.key_warning.message_ar || ''), 'error');
        }
        return refreshAgents().then(function () {
          if (agent && agent.connect_message) showConnectMessage(agent);
          else if (agent && agent.link_code) showConnectMessage(agent);
        });
      }).catch(function (err) {
        errEl.textContent = err.message;
        errEl.hidden = false;
        btn.disabled = false;
        syncMethod();
      });
    });
  });
}

function fallbackConnectMessage(agent) {
  var origin = location.origin;
  return 'أنت «' + agent.name + '» في فريق AI. اربط نفسك بالسيرفر ده وافضل متصل:\n' +
    'السيرفر: ' + origin + '\nكود الربط: ' + agent.link_code + '\n' +
    '١) افحص الرسائل: GET ' + origin + '/api/bridge/poll بهيدر X-Agent-Code: ' + agent.link_code + '\n' +
    '٢) رد: POST ' + origin + '/api/bridge/reply بنفس الهيدر وJSON: {"conversation_id": <id>, "text": "<ردك>"}\n' +
    '٣) كرر الفحص كل دقيقة تقريبًا. ما تشاركش الكود مع حد.';
}

function showConnectMessage(agent) {
  var message = agent.connect_message || fallbackConnectMessage(agent);
  var m = openModal('رسالة الربط — انسخ والصق',
    '<p style="margin-top:0;color:var(--muted)">انسخ الرسالة دي كلها والصقها عند «' +
    esc(agent.name) + '». هو هيتصل ويفضل يفحص الرسائل ويرد. الحالة هتتغير لـ«متصل» أول ما يفحص.</p>' +
    '<textarea id="connectMessageText" class="connect-message" readonly dir="auto">' +
    esc(message) + '</textarea>' +
    '<div class="modal-foot">' +
    '<button type="button" class="btn btn-primary" id="copyConnect">نسخ رسالة الربط</button>' +
    '<button type="button" class="btn btn-soft" id="shareConnect">مشاركة</button>' +
    '<button type="button" class="btn btn-ghost" data-close2>تم</button></div>');
  $('[data-close2]', m).addEventListener('click', closeModal);
  $('#copyConnect', m).addEventListener('click', function () {
    copyText(message, 'تم نسخ رسالة الربط.');
  });
  $('#shareConnect', m).addEventListener('click', function () {
    shareText('رسالة ربط ' + agent.name, message);
  });
}

function showLinkCode(agent) { showConnectMessage(agent); }


function openAgentEditModal(id) {
  var a = agentById(id);
  if (!a) return;
  var enabled = !(a.enabled === false || a.enabled === 0);
  var m = openModal('تعديل المساعد',
    '<form id="agentEditForm">' +
    '<div class="grid-2">' +
    '<div class="field"><label for="edName">الاسم</label>' +
    '<input id="edName" type="text" value="' + esc(a.name) + '" required></div>' +
    '<div class="field"><label for="edRole">الدور</label>' +
    '<input id="edRole" type="text" value="' + esc(a.role || '') + '"></div>' +
    '</div>' +
    '<div class="field"><label for="edVisibility">الظهور</label>' +
    '<select id="edVisibility">' + optionsHtml(VISIBILITY, a.visibility || 'private') + '</select></div>' +
    (a.type === 'api'
      ? '<div class="grid-2">' +
        '<div class="field"><label for="edModel">الموديل</label>' +
        '<input id="edModel" type="text" dir="ltr" value="' + esc(a.model || '') + '">' +
        modelHintHtml(catalogService(a.service)) + '</div>' +
        '<div class="field"><label for="edBaseUrl">رابط الـAPI (base_url)</label>' +
        '<input id="edBaseUrl" type="url" dir="ltr" value="' + esc(a.base_url || '') + '"></div></div>' +
        '<div class="field"><label for="edKey">مفتاح API جديد (اختياري)</label>' +
        '<input id="edKey" type="password" autocomplete="off" dir="ltr" placeholder="سيبه فاضي لو مش هتغيره"></div>'
      : '') +
    '<p class="hint">الحالة: <span class="conn-label conn-' + connectionLabel(a).state + '">' +
    connectionLabel(a).label + '</span></p>' +
    '<div class="actions" style="display:flex;gap:8px;flex-wrap:wrap;margin-bottom:12px">' +
    '<button type="button" class="btn btn-soft btn-sm" id="edTest">اختبار الاتصال</button>' +
    (a.type === 'bridge'
      ? '<button type="button" class="btn btn-soft btn-sm" id="edConnect">رسالة الربط</button>' : '') +
    '</div><p class="hint" id="edTestResult" hidden></p>' +
    '<label class="switch-row"><span>المساعد مفعّل</span>' +
    '<input type="checkbox" id="edEnabled"' + (enabled ? ' checked' : '') + '></label>' +
    '' +
    '<p class="form-error" id="edError" hidden></p>' +
    '<div class="modal-foot"><button type="submit" class="btn btn-primary">حفظ التعديلات</button>' +
    '<button type="button" class="btn btn-ghost" data-close2>إلغاء</button></div></form>');
  $('[data-close2]', m).addEventListener('click', closeModal);
  bindModelField(m, catalogService(a.service), '#edModel');
  var testBtn = $('#edTest', m);
  if (testBtn) testBtn.addEventListener('click', function () {
    testBtn.disabled = true;
    var out = $('#edTestResult', m);
    out.hidden = false;
    out.textContent = 'جارٍ اختبار الاتصال…';
    api('/api/agents/' + encodeURIComponent(id) + '/test', { method: 'POST', body: {} })
      .then(function (r) {
        out.textContent = (r.ok ? '✔ ' : '✘ ') + (r.detail || '');
        refreshAgents();
      })
      .catch(function (err) { out.textContent = err.message; })
      .finally(function () { testBtn.disabled = false; });
  });
  var connectBtn = $('#edConnect', m);
  if (connectBtn) connectBtn.addEventListener('click', function () {
    connectBtn.disabled = true;
    api('/api/agents/' + encodeURIComponent(id) + '/connect-message', { method: 'POST', body: {} })
      .then(function (r) {
        showConnectMessage({ name: a.name, link_code: a.link_code, connect_message: r.connect_message });
      })
      .catch(function () { showConnectMessage(a); })
      .finally(function () { connectBtn.disabled = false; });
  });
  $('#agentEditForm', m).addEventListener('submit', function (ev) {
    ev.preventDefault();
    if (a.type === 'api' && $('#edModel', m)) {
      var mc2 = clientModelCheck(catalogService(a.service), $('#edModel', m).value);
      if (!mc2.ok) {
        var errEl2 = $('#edError', m);
        errEl2.textContent = mc2.message;
        errEl2.hidden = false;
        return;
      }
    }
    var btn = $('button[type="submit"]', m);
    btn.disabled = true;
    api('/api/agents/' + encodeURIComponent(id), {
      method: 'PATCH',
      body: {
        name: $('#edName', m).value.trim(),
        role: $('#edRole', m).value.trim(),
        visibility: $('#edVisibility', m).value,
        enabled: $('#edEnabled', m).checked,
        model: $('#edModel', m) ? $('#edModel', m).value.trim() : undefined,
        base_url: $('#edBaseUrl', m) ? $('#edBaseUrl', m).value.trim() : undefined,
        api_key: ($('#edKey', m) && $('#edKey', m).value.trim()) || undefined
      }
    }).then(function (data) {
      closeModal();
      toast('تم حفظ التعديلات.', 'success');
      if (data && data.model_warning) {
        toast('⚠️ ' + (data.model_warning.message_ar || ''), 'error');
      }
      if (data && data.key_warning) {
        toast('⚠️ ' + (data.key_warning.message_ar || ''), 'error');
      }
      refreshAgents();
    }).catch(function (err) {
      var errEl = $('#edError', m);
      errEl.textContent = err.message;
      errEl.hidden = false;
      btn.disabled = false;
    });
  });
}

function openShareModal(id) {
  var a = agentById(id);
  if (!a) return;
  var m = openModal('مشاركة «' + a.name + '»',
    '<h3 class="section-title">المشاركون الحاليون</h3>' +
    '<div id="sharesBody" class="list-rows"><p class="loading-note">جارٍ التحميل…</p></div>' +
    '<h3 class="section-title">مشاركة جديدة</h3>' +
    '<form id="shareForm">' +
    '<div class="field"><label for="shareEmail">بريد الشخص</label>' +
    '<input id="shareEmail" type="email" placeholder="name@example.com" dir="ltr" required></div>' +
    '<div class="field"><label for="sharePerm">الصلاحية</label>' +
    '<select id="sharePerm">' + optionsHtml(PERMISSIONS, 'chat') + '</select>' +
    '<p class="hint">عرض فقط: يرى المساعد. محادثة: يكلمه. تنفيذ مهام: يكلّفه بمهام.</p></div>' +
    '<p class="form-error" id="shareError" hidden></p>' +
    '<div class="modal-foot"><button type="submit" class="btn btn-primary">مشاركة</button>' +
    '<button type="button" class="btn btn-ghost" data-close2>إلغاء</button></div></form>');
  $('[data-close2]', m).addEventListener('click', closeModal);
  function loadShares() {
    api('/api/agents/' + encodeURIComponent(id) + '/share').then(function (data) {
      var shares = asArray(data, ['shares', 'items']);
      var box = $('#sharesBody', m);
      if (!box) return;
      if (!shares.length) {
        box.innerHTML = '<p class="empty-note">مش مشارك مع حد لسه.</p>';
        return;
      }
      box.innerHTML = shares.map(function (sh) {
        var name = sh.name || sh.email || 'مستخدم';
        return '<div class="list-row"><span class="avatar avatar-user">' +
          esc(initial(name)) + '</span>' +
          '<span class="grow"><span class="title">' + esc(name) + '</span>' +
          '<span class="sub" style="display:block">' + esc(sh.email || '') + '</span></span>' +
          '<select data-share-perm="' + esc(sh.user_id) + '" aria-label="الصلاحية" ' +
          'style="border:1px solid var(--border);border-radius:9px;padding:6px;background:var(--input-bg)">' +
          Object.keys(PERMISSIONS).map(function (k) {
            return '<option value="' + k + '"' +
              (k === sh.permission ? ' selected' : '') + '>' + PERMISSIONS[k] + '</option>';
          }).join('') + '</select>' +
          '<button type="button" class="btn btn-danger btn-sm" data-share-remove="' +
          esc(sh.user_id) + '">إزالة</button></div>';
      }).join('');
      $all('[data-share-perm]', box).forEach(function (sel) {
        sel.addEventListener('change', function () {
          api('/api/agents/' + encodeURIComponent(id) + '/share', {
            method: 'PATCH',
            body: { user_id: Number(sel.getAttribute('data-share-perm')),
              permission: sel.value }
          }).then(function () {
            toast('تم تغيير الصلاحية.', 'success');
          }).catch(function (err) { toast(err.message, 'error'); });
        });
      });
      $all('[data-share-remove]', box).forEach(function (b) {
        b.addEventListener('click', function () {
          confirmModal('إزالة المشاركة', 'هيتشال وصول الشخص ده للمساعد. متأكد؟', 'إزالة')
            .then(function (ok) {
              if (!ok) return;
              api('/api/agents/' + encodeURIComponent(id) + '/share', {
                method: 'DELETE',
                body: { user_id: Number(b.getAttribute('data-share-remove')) }
              }).then(function () {
                toast('تمت إزالة المشاركة.', 'success');
                loadShares();
              }).catch(function (err) { toast(err.message, 'error'); });
            });
        });
      });
    }).catch(function (err) {
      var box = $('#sharesBody', m);
      if (box) box.innerHTML = '<p class="empty-note">' + esc(err.message) + '</p>';
    });
  }
  loadShares();
  $('#shareForm', m).addEventListener('submit', function (ev) {
    ev.preventDefault();
    var email = $('#shareEmail', m).value.trim();
    var btn = $('button[type="submit"]', m);
    btn.disabled = true;
    api('/api/agents/' + encodeURIComponent(id) + '/share', {
      method: 'POST',
      body: { email: email, permission: $('#sharePerm', m).value }
    }).then(function () {
      $('#shareEmail', m).value = '';
      toast('تمت مشاركة المساعد مع ' + email + '.', 'success');
      loadShares();
    }).catch(function (err) {
      var errEl = $('#shareError', m);
      errEl.textContent = err.message;
      errEl.hidden = false;
      btn.disabled = false;
    });
  });
}

function deleteAgent(id) {
  var a = agentById(id);
  confirmModal('حذف المساعد',
    'سيُحذف «' + (a ? a.name : '') + '» نهائيًا. هل أنت متأكد؟', 'حذف نهائي'
  ).then(function (ok) {
    if (!ok) return;
    api('/api/agents/' + encodeURIComponent(id), { method: 'DELETE' }).then(function () {
      toast('تم حذف المساعد.', 'success');
      refreshAgents();
    }).catch(function (err) { toast(err.message, 'error'); });
  });
}

/* ================= الجدولة ================= */

function loadSchedules() {
  var box = $('#scheduleList');
  box.innerHTML = '<p class="loading-note">جارٍ التحميل…</p>';
  api('/api/schedules').then(function (data) {
    var items = asArray(data, ['schedules', 'items']);
    if (!items.length) {
      box.innerHTML = '<div class="empty-state">لا توجد مهام مجدولة بعد.<br>' +
        'جدول رسالة تُرسل لفريقك في وقت محدد.</div>';
      return;
    }
    state.schedules = items;
    box.innerHTML = items.map(function (s) {
      var conv = conversationById(s.conversation_id || s.conv_id);
      var repeat = s.repeat_minutes
        ? 'يتكرر كل ' + s.repeat_minutes + ' دقيقة' : 'مرة واحدة';
      return '<article class="card"><div class="card-head"><div>' +
        '<h3>' + esc(s.title || 'مهمة مجدولة') + '</h3>' +
        '<p class="meta">' + esc(fmtDate(s.run_at)) + ' · ' + esc(repeat) +
        (conv ? ' · محادثة: ' + esc(conv.title) : '') +
        (s.enabled === 0 || s.enabled === false ? ' · معطّلة' : '') + '</p></div>' +
        '<span class="row-actions">' +
        '<button type="button" class="btn btn-soft btn-sm" data-schedule-edit="' +
        esc(s.id) + '">✎ تعديل</button>' +
        '<button type="button" class="btn btn-danger btn-sm" data-schedule-delete="' +
        esc(s.id) + '">حذف</button></span></div>' +
        (s.text ? '<div class="body-text">' + highlightMentions(s.text) + '</div>' : '') +
        '</article>';
    }).join('');
    $all('[data-schedule-edit]', box).forEach(function (b) {
      b.addEventListener('click', function () {
        var item = (state.schedules || []).filter(function (x) {
          return String(x.id) === String(b.getAttribute('data-schedule-edit'));
        })[0];
        if (item) openScheduleModal(item);
      });
    });
    $all('[data-schedule-delete]', box).forEach(function (b) {
      b.addEventListener('click', function () {
        confirmModal('حذف الجدولة', 'ستُلغى هذه المهمة المجدولة. متأكد؟', 'حذف')
          .then(function (ok) {
            if (!ok) return;
            api('/api/schedules/' + encodeURIComponent(b.getAttribute('data-schedule-delete')),
              { method: 'DELETE' }).then(function () {
              toast('تم حذف الجدولة.', 'success');
              loadSchedules();
            }).catch(function (err) { toast(err.message, 'error'); });
          });
      });
    });
  }).catch(function (err) {
    box.innerHTML = '<div class="empty-state">' + esc(err.message) + '</div>';
  });
}

function openScheduleModal(existing) {
  if (!state.conversations.length) {
    toast('أنشئ محادثة أولًا لتجدول رسائلها.', 'error');
    return;
  }
  var editing = existing || null;
  var convOptions = state.conversations.map(function (c) {
    var selId = editing ? (editing.conversation_id || editing.conv_id)
      : state.currentConversationId;
    var sel = String(c.id) === String(selId) ? ' selected' : '';
    return '<option value="' + esc(c.id) + '"' + sel + '>' + esc(c.title || 'محادثة') + '</option>';
  }).join('');
  var when0 = editing && editing.run_at ? new Date(editing.run_at)
    : new Date(Date.now() + 60 * 60 * 1000);
  var pad = function (n) { return String(n).padStart(2, '0'); };
  var defaultWhen = when0.getFullYear() + '-' + pad(when0.getMonth() + 1) + '-' + pad(when0.getDate()) +
    'T' + pad(when0.getHours()) + ':' + pad(when0.getMinutes());
  var m = openModal(editing ? 'تعديل الجدولة' : 'جدولة جديدة',
    '<form id="scheduleForm">' +
    '<div class="field"><label for="scTitle">العنوان</label>' +
    '<input id="scTitle" type="text" placeholder="مثال: تقرير الصباح" required value="' +
    esc(editing ? (editing.title || '') : '') + '"></div>' +
    '<div class="field"><label for="scConv">المحادثة</label>' +
    '<select id="scConv">' + convOptions + '</select></div>' +
    '<div class="field"><label for="scText">نص الرسالة</label>' +
    '<textarea id="scText" rows="3" placeholder="اكتب الرسالة… يمكنك مناداة مساعد بـ @">' +
    esc(editing ? (editing.text || '') : '') + '</textarea></div>' +
    '<div class="grid-2">' +
    '<div class="field"><label for="scWhen">وقت التنفيذ</label>' +
    '<input id="scWhen" type="datetime-local" value="' + defaultWhen + '" required></div>' +
    '<div class="field"><label for="scRepeat">التكرار (بالدقائق)</label>' +
    '<input id="scRepeat" type="number" min="0" step="1" value="' +
    esc(editing && editing.repeat_minutes ? editing.repeat_minutes : 0) + '">' +
    '<p class="hint">صفر يعني مرة واحدة فقط. 1440 = كل يوم.</p></div>' +
    '</div>' +
    (editing
      ? '<label class="switch-row"><span>الجدولة مفعّلة</span>' +
        '<input type="checkbox" id="scEnabled"' +
        (editing.enabled === 0 || editing.enabled === false ? '' : ' checked') + '></label>'
      : '') +
    '<p class="form-error" id="scError" hidden></p>' +
    '<div class="modal-foot"><button type="submit" class="btn btn-primary">حفظ الجدولة</button>' +
    '<button type="button" class="btn btn-ghost" data-close2>إلغاء</button></div></form>');
  $('[data-close2]', m).addEventListener('click', closeModal);
  $('#scheduleForm', m).addEventListener('submit', function (ev) {
    ev.preventDefault();
    var errEl = $('#scError', m);
    var when = new Date($('#scWhen', m).value);
    if (isNaN(when.getTime())) {
      errEl.textContent = 'اختر وقت تنفيذ صحيحًا.';
      errEl.hidden = false;
      return;
    }
    var convVal = $('#scConv', m).value;
    var repeat = parseInt($('#scRepeat', m).value, 10) || 0;
    var btn = $('button[type="submit"]', m);
    btn.disabled = true;
    api(editing ? '/api/schedules/' + encodeURIComponent(editing.id) : '/api/schedules', {
      method: editing ? 'PATCH' : 'POST',
      body: {
        title: $('#scTitle', m).value.trim(),
        conversation_id: isNaN(Number(convVal)) ? convVal : Number(convVal),
        text: $('#scText', m).value.trim(),
        run_at: when.toISOString(),
        repeat_minutes: repeat > 0 ? repeat : null,
        enabled: editing ? $('#scEnabled', m).checked : undefined
      }
    }).then(function () {
      closeModal();
      toast(editing ? 'تم تعديل الجدولة.' : 'تم حفظ الجدولة.', 'success');
      if (state.currentView === 'schedule') loadSchedules();
    }).catch(function (err) {
      errEl.textContent = err.message;
      errEl.hidden = false;
      btn.disabled = false;
    });
  });
}

/* ================= الموافقات ================= */

function approvalStatusChip(status) {
  var s = String(status || 'pending').toLowerCase();
  if (s === 'approved') return '<span class="chip chip-green">تمت الموافقة</span>';
  if (s === 'rejected') return '<span class="chip chip-red">مرفوض</span>';
  return '<span class="chip chip-amber">بانتظار قرارك</span>';
}

function loadApprovals(silent) {
  var box = $('#approvalList');
  if (!silent) box.innerHTML = '<p class="loading-note">جارٍ التحميل…</p>';
  return api('/api/approvals').then(function (data) {
    var items = asArray(data, ['approvals', 'items']);
    var pending = items.filter(function (a) {
      return String(a.status || 'pending').toLowerCase() === 'pending';
    }).length;
    var badge = $('#approvalsBadge');
    badge.textContent = pending;
    badge.hidden = pending === 0;
    if (silent) return;
    if (!items.length) {
      box.innerHTML = '<div class="empty-state">لا توجد طلبات موافقة.<br>' +
        'عندما يحتاج مساعد إذنك قبل إجراء ما، سيظهر هنا.</div>';
      return;
    }
    box.innerHTML = items.map(function (a) {
      var agent = a.agent_id ? agentById(a.agent_id) : null;
      var who = a.agent_name || (agent && agent.name) || '';
      var isPending = String(a.status || 'pending').toLowerCase() === 'pending';
      var desc = a.description || a.text || a.action || a.title || '';
      return '<article class="card"><div class="card-head"><div>' +
        '<h3>' + esc(a.title || 'طلب موافقة') + '</h3>' +
        '<p class="meta">' + (who ? esc(who) + ' · ' : '') + esc(fmtDate(a.created_at)) + '</p></div>' +
        approvalStatusChip(a.status) + '</div>' +
        (desc && desc !== a.title ? '<div class="body-text">' + esc(desc) + '</div>' : '') +
        '<div class="actions">' +
        (isPending
          ? '<button type="button" class="btn btn-success" data-decide="approved" data-id="' + esc(a.id) + '">موافقة</button>' +
            '<button type="button" class="btn btn-danger" data-decide="rejected" data-id="' + esc(a.id) + '">رفض</button>'
          : '') +
        '<button type="button" class="btn btn-ghost btn-sm" data-approval-delete="' +
        esc(a.id) + '">🗑 حذف</button></div>' +
        '</article>';
    }).join('');
    $all('[data-approval-delete]', box).forEach(function (b) {
      b.addEventListener('click', function () {
        confirmModal('حذف طلب الموافقة', 'سيُحذف هذا الطلب نهائيًا. متأكد؟', 'حذف نهائي')
          .then(function (ok) {
            if (!ok) return;
            api('/api/approvals/' + encodeURIComponent(b.getAttribute('data-approval-delete')),
              { method: 'DELETE' }).then(function () {
              toast('تم حذف طلب الموافقة.', 'success');
              loadApprovals(false);
            }).catch(function (err) { toast(err.message, 'error'); });
          });
      });
    });
    $all('[data-decide]', box).forEach(function (b) {
      b.addEventListener('click', function () {
        b.disabled = true;
        api('/api/approvals/' + encodeURIComponent(b.getAttribute('data-id')) + '/decide', {
          method: 'POST', body: { decision: b.getAttribute('data-decide') }
        }).then(function () {
          toast(b.getAttribute('data-decide') === 'approved' ? 'تمت الموافقة.' : 'تم الرفض.', 'success');
          loadApprovals(false);
        }).catch(function (err) {
          toast(err.message, 'error');
          b.disabled = false;
        });
      });
    });
  }).catch(function (err) {
    if (!silent) box.innerHTML = '<div class="empty-state">' + esc(err.message) + '</div>';
  });
}

/* ================= الخزنة ================= */

function loadVault(silent) {
  var box = $('#vaultList');
  if (!silent) box.innerHTML = '<p class="loading-note">جارٍ التحميل…</p>';
  return api('/api/vault').then(function (data) {
    state.vaultItems = asArray(data, ['items', 'vault', 'secrets']);
    if (silent) return;
    if (!state.vaultItems.length) {
      box.innerHTML = '<div class="empty-state">الخزنة فارغة.<br>' +
        'احفظ مفاتيح API هنا واربطها بمساعديك بأمان.</div>';
      return;
    }
    box.innerHTML = state.vaultItems.map(function (v) {
      var names = (v.agent_ids || []).map(function (id) {
        var a = agentById(id);
        return a ? a.name : null;
      }).filter(Boolean);
      return '<article class="card"><div class="card-head"><div>' +
        '<h3>🔐 ' + esc(v.name) + '</h3>' +
        '<p class="meta">' + esc(v.kind || 'سر') + ' · أُضيف ' + esc(fmtDate(v.created_at)) + '</p></div>' +
        '<span class="chip chip-gray">القيمة مخفية</span></div>' +
        (names.length
          ? '<div class="chips-row">' + names.map(function (n) {
              return '<span class="chip">' + esc(n) + '</span>';
            }).join('') + '</div>'
          : '<p class="meta" style="margin-top:8px">غير مربوط بأي مساعد بعد.</p>') +
        '<div class="actions">' +
        '<button type="button" class="btn btn-soft btn-sm" data-vault-edit="' + esc(v.id) + '">✎ تعديل</button>' +
        '<button type="button" class="btn btn-soft btn-sm" data-vault-log="' + esc(v.id) + '">سجل الاستخدام</button>' +
        '<button type="button" class="btn btn-danger btn-sm" data-vault-delete="' + esc(v.id) + '">حذف</button>' +
        '</div></article>';
    }).join('');
    $all('[data-vault-edit]', box).forEach(function (b) {
      b.addEventListener('click', function () {
        var item = state.vaultItems.filter(function (x) {
          return String(x.id) === String(b.getAttribute('data-vault-edit'));
        })[0];
        if (item) openVaultModal(item);
      });
    });
    $all('[data-vault-log]', box).forEach(function (b) {
      b.addEventListener('click', function () { openVaultLog(b.getAttribute('data-vault-log')); });
    });
    $all('[data-vault-delete]', box).forEach(function (b) {
      b.addEventListener('click', function () {
        confirmModal('حذف السر', 'سيُحذف هذا السر نهائيًا ولن يستطيع المساعدون المرتبطون به استخدامه. متأكد؟', 'حذف نهائي')
          .then(function (ok) {
            if (!ok) return;
            api('/api/vault/' + encodeURIComponent(b.getAttribute('data-vault-delete')),
              { method: 'DELETE' }).then(function () {
              toast('تم حذف السر.', 'success');
              loadVault(false);
            }).catch(function (err) { toast(err.message, 'error'); });
          });
      });
    });
  }).catch(function (err) {
    if (!silent) box.innerHTML = '<div class="empty-state">' + esc(err.message) + '</div>';
  });
}

function openVaultModal(existing) {
  var editing = existing || null;
  var m = openModal(editing ? 'تعديل السر' : 'إضافة سر إلى الخزنة',
    '<form id="vaultForm">' +
    '<div class="grid-2">' +
    '<div class="field"><label for="vtName">الاسم</label>' +
    '<input id="vtName" type="text" placeholder="مثال: مفتاح OpenAI" required value="' +
    esc(editing ? (editing.name || '') : '') + '"></div>' +
    '<div class="field"><label for="vtKind">النوع</label>' +
    '<input id="vtKind" type="text" placeholder="مثال: api_key" dir="ltr" value="' +
    esc(editing ? (editing.kind || '') : '') + '"></div>' +
    '</div>' +
    '<div class="field"><label for="vtValue">' +
    (editing ? 'قيمة سرية جديدة (اختياري)' : 'القيمة السرية') + '</label>' +
    '<input id="vtValue" type="password" autocomplete="off" dir="ltr" ' +
    'placeholder="' + (editing ? 'سيبها فاضية لو مش هتغيرها' : 'الصق المفتاح هنا') + '"' +
    (editing ? '' : ' required') + '>' +
    '<p class="hint">تُحفظ مشفّرة ولا تُعرض مرة أخرى أبدًا.</p></div>' +
    '<div class="field"><label>المساعدون المسموح لهم باستخدامه</label>' +
    agentCheckList('vaultAgents', editing ? (editing.agent_ids || []) : []) + '</div>' +
    '<p class="form-error" id="vtError" hidden></p>' +
    '<div class="modal-foot"><button type="submit" class="btn btn-primary">حفظ في الخزنة</button>' +
    '<button type="button" class="btn btn-ghost" data-close2>إلغاء</button></div></form>');
  $('[data-close2]', m).addEventListener('click', closeModal);
  $('#vaultForm', m).addEventListener('submit', function (ev) {
    ev.preventDefault();
    var btn = $('button[type="submit"]', m);
    btn.disabled = true;
    var vaultBody = {
      name: $('#vtName', m).value.trim(),
      kind: $('#vtKind', m).value.trim() || 'secret',
      agent_ids: checkedValues(m, 'vaultAgents')
    };
    if ($('#vtValue', m).value) vaultBody.value = $('#vtValue', m).value;
    api(editing ? '/api/vault/' + encodeURIComponent(editing.id) : '/api/vault', {
      method: editing ? 'PATCH' : 'POST',
      body: vaultBody
    }).then(function () {
      closeModal();
      toast(editing ? 'تم تعديل السر.' : 'تم حفظ السر في الخزنة.', 'success');
      loadVault(false);
    }).catch(function (err) {
      var errEl = $('#vtError', m);
      errEl.textContent = err.message;
      errEl.hidden = false;
      btn.disabled = false;
    });
  });
}

function openVaultLog(id) {
  var item = null;
  state.vaultItems.forEach(function (v) { if (String(v.id) === String(id)) item = v; });
  var m = openModal('سجل استخدام' + (item ? ' «' + item.name + '»' : ''),
    '<div id="vaultLogBody"><p class="loading-note">جارٍ التحميل…</p></div>');
  api('/api/vault/' + encodeURIComponent(id) + '/log').then(function (data) {
    var entries = asArray(data, ['log', 'entries', 'items']);
    var body = $('#vaultLogBody', m);
    if (!body) return;
    if (!entries.length) {
      body.innerHTML = '<p class="empty-note">لم يُستخدم هذا السر بعد.</p>';
      return;
    }
    body.innerHTML = '<ul class="log-list">' + entries.map(function (e) {
      if (typeof e === 'string') return '<li>' + esc(e) + '</li>';
      var agent = e.agent_id ? agentById(e.agent_id) : null;
      var who = e.agent_name || (agent && agent.name) || '';
      var what = e.action || e.event || e.description || 'استخدام';
      return '<li><strong>' + esc(what) + '</strong>' +
        (who ? ' — ' + esc(who) : '') +
        '<div class="meta">' + esc(fmtDate(e.created_at || e.at)) + '</div></li>';
    }).join('') + '</ul>';
  }).catch(function (err) {
    var body = $('#vaultLogBody', m);
    if (body) body.innerHTML = '<p class="empty-note">' + esc(err.message) + '</p>';
  });
}

/* ================= إيقاف الرد + تعليم كمقروء ================= */

function setReplying(on) {
  state.replying = !!on;
  var btn = $('#stopBtn');
  if (btn) btn.hidden = !on || !state.currentConversationId;
}

function stopReply() {
  var id = state.currentConversationId;
  if (!id) return;
  var btn = $('#stopBtn');
  btn.disabled = true;
  btn.textContent = 'جارٍ الإيقاف…';
  api('/api/conversations/' + encodeURIComponent(id) + '/stop', {
    method: 'POST', body: {}
  }).then(function () {
    Object.keys(state.streaming).forEach(function (k) {
      if (state.streaming[k]) state.streaming[k].remove();
    });
    state.streaming = {};
    hideTyping();
    setReplying(false);
    toast('تم إيقاف الرد.', 'success');
  }).catch(function (err) {
    toast(err.message, 'error');
  }).finally(function () {
    btn.disabled = false;
    btn.textContent = '⏹ إيقاف';
  });
}

function markConversationRead(id, debounce) {
  if (!id) return;
  var conv = conversationById(id);
  if (conv && Number(conv.unread_count)) {
    conv.unread_count = 0;
    renderConversations();
  }
  var post = function () {
    if (!state.token) return;
    api('/api/conversations/' + encodeURIComponent(id) + '/read', {
      method: 'POST', body: {}
    }).catch(function () { /* تعليم القراءة لا يعطّل الواجهة */ });
  };
  if (debounce) {
    clearTimeout(state.readTimer);
    state.readTimer = setTimeout(post, 900);
  } else {
    post();
  }
}

/* ================= الإشعارات ================= */

function notifIsRead(n) {
  return !!(n.read || n.is_read || n.read_at);
}
function renderNotifBadge() {
  var badge = $('#notificationsBadge');
  if (!badge) return;
  badge.textContent = state.notifUnread > 99 ? '99+' : state.notifUnread;
  badge.hidden = !state.notifUnread;
}

function loadNotifications(silent) {
  var box = $('#notificationList');
  if (!silent && box) box.innerHTML = '<p class="loading-note">جارٍ التحميل…</p>';
  return api('/api/notifications').then(function (data) {
    state.notifications = asArray(data, ['notifications', 'items']);
    state.notifUnread = (data && data.unread_count != null)
      ? Number(data.unread_count) || 0
      : state.notifications.filter(function (n) { return !notifIsRead(n); }).length;
    renderNotifBadge();
    if (silent || !box) return;
    if (!state.notifications.length) {
      box.innerHTML = '<div class="empty-state">لا إشعارات بعد.<br>' +
        'ستظهر هنا تنبيهات فريقك أولًا بأول.</div>';
      return;
    }
    box.innerHTML = state.notifications.map(function (n, i) {
      var title = n.title || n.text || n.body || n.message || 'إشعار جديد';
      var body = (n.body && n.body !== title) ? n.body
        : ((n.text && n.text !== title) ? n.text : '');
      var unread = !notifIsRead(n);
      return '<article class="card notif-item' + (unread ? ' unread' : '') +
        '" data-notif="' + i + '" role="button" tabindex="0">' +
        '<div class="card-head"><div class="grow" style="flex:1;min-width:0">' +
        '<h3>' + esc(title) + '</h3>' +
        '<p class="meta">' + esc(fmtDate(n.created_at)) +
        (unread ? ' · غير مقروء' : '') + '</p></div>' +
        (unread ? '<span class="notif-dot"></span>' : '') +
        '<button type="button" class="btn btn-ghost btn-sm" data-notif-delete="' +
        esc(n.id) + '" title="حذف الإشعار">🗑</button></div>' +
        (body ? '<div class="body-text">' + esc(body) + '</div>' : '') +
        '</article>';
    }).join('');
    $all('[data-notif-delete]', box).forEach(function (b) {
      b.addEventListener('click', function (ev) {
        ev.stopPropagation();
        api('/api/notifications/' + encodeURIComponent(b.getAttribute('data-notif-delete')),
          { method: 'DELETE' }).then(function () {
          toast('تم حذف الإشعار.', 'success');
          loadNotifications(false);
        }).catch(function (err) { toast(err.message, 'error'); });
      });
    });
    $all('[data-notif]', box).forEach(function (el) {
      var open = function () {
        var n = state.notifications[Number(el.getAttribute('data-notif'))];
        if (!n) return;
        markNotificationRead(n);
        if (n.conversation_id && conversationById(n.conversation_id)) {
          openConversation(n.conversation_id);
        }
      };
      el.addEventListener('click', open);
      el.addEventListener('keydown', function (ev) {
        if (ev.key === 'Enter' || ev.key === ' ') { ev.preventDefault(); open(); }
      });
    });
  }).catch(function (err) {
    if (!silent && box) box.innerHTML = '<div class="empty-state">' + esc(err.message) + '</div>';
  });
}

function markNotificationRead(n) {
  if (!n || notifIsRead(n)) return;
  n.read = true;
  n.is_read = true;
  state.notifUnread = Math.max(0, state.notifUnread - 1);
  renderNotifBadge();
  if (state.currentView === 'notifications') loadNotifications(false);
  if (n.id == null) return;
  tryEndpoints([
    { path: '/api/notifications/' + encodeURIComponent(n.id) + '/read', method: 'POST', body: {} },
    { path: '/api/notifications/' + encodeURIComponent(n.id), method: 'PATCH', body: { read: true } }
  ]).catch(function () { /* العداد المحلي اتحدّث خلاص */ });
}

function readAllNotifications() {
  tryEndpoints([
    { path: '/api/notifications/read-all', method: 'POST', body: {} },
    { path: '/api/notifications/read_all', method: 'POST', body: {} }
  ]).then(function () {
    state.notifications.forEach(function (n) { n.read = true; n.is_read = true; });
    state.notifUnread = 0;
    renderNotifBadge();
    toast('تم تعليم الإشعارات كمقروءة.', 'success');
    if (state.currentView === 'notifications') loadNotifications(false);
  }).catch(function (err) { toast(err.message, 'error'); });
}

function onNotificationEvent(ev) {
  var n = ev.notification || ev;
  state.notifUnread += 1;
  renderNotifBadge();
  var title = (n && (n.title || n.text || n.body || n.message)) || 'إشعار جديد';
  toast(title);
  if (state.currentView === 'notifications') loadNotifications(false);
  else loadNotifications(true);
}

/* ================= الأعضاء والدعوات والانضمام ================= */

function extractInviteCode(data) {
  if (!data) return '';
  return data.invite_code || data.code ||
    (data.invite && (data.invite.code || data.invite.invite_code)) ||
    (data.conversation && data.conversation.invite_code) || '';
}

function inviteInfoFrom(data, conv) {
  var code = extractInviteCode(data);
  if (!code) return null;
  var joinUrl = (data && (data.join_url || data.share_url)) ||
    (location.origin + '/?join=' + encodeURIComponent(code));
  return {
    code: code,
    join_url: joinUrl,
    share_text_ar: (data && data.share_text_ar) ||
      ('انضم لمحادثة «' + ((conv && conv.title) || '') + '» في فريق AI: ' +
       joinUrl + ' (كود الدعوة: ' + code + ')'),
    share_text_en: (data && data.share_text_en) || ''
  };
}
function fetchInviteCode(convId) {
  var conv = conversationById(convId);
  return api('/api/conversations/' + encodeURIComponent(convId) + '/invite-code')
    .then(function (data) { return inviteInfoFrom(data, conv); });
}
function rotateInviteCode(convId) {
  var conv = conversationById(convId);
  return api('/api/conversations/' + encodeURIComponent(convId) + '/invite-code',
    { method: 'POST', body: {} })
    .then(function (data) { return inviteInfoFrom(data, conv); });
}

function memberRoleLabel(role) {
  var r = String(role || 'member').toLowerCase();
  if (r === 'owner') return 'صاحب المحادثة';
  if (r === 'admin') return 'مشرف';
  return 'عضو';
}

function openMembersModal() {
  var conv = conversationById(state.currentConversationId);
  if (!conv) { toast('اختر محادثة أولًا.', 'error'); return; }
  var code = conv.invite_code || '';
  var m = openModal('أعضاء المحادثة',
    '<h3 class="section-title">الأعضاء</h3>' +
    '<div id="membersBody" class="list-rows"><p class="loading-note">جارٍ التحميل…</p></div>' +
    '<h3 class="section-title">دعوة عضو بالإيميل</h3>' +
    '<form id="inviteForm" class="inline-form">' +
    '<div class="field"><input id="inviteEmail" type="email" dir="ltr" ' +
    'placeholder="name@example.com" aria-label="بريد العضو" required></div>' +
    '<button type="submit" class="btn btn-primary">دعوة</button></form>' +
    '<h3 class="section-title">كود الدعوة</h3>' +
    '<p class="hint" style="color:var(--muted);font-size:13px;margin:0">' +
    'شارك هذا الكود مع من تريد ضمّه للمحادثة.</p>' +
    '<div class="invite-code-row">' +
    '<div class="link-code" id="inviteCodeBox" dir="ltr">' + esc(code || '••••••') + '</div>' +
    '<button type="button" class="btn btn-primary" id="copyInviteBtn">نسخ رابط الدعوة</button>' +
    '<button type="button" class="btn btn-soft" id="shareInviteBtn">مشاركة</button>' +
    '<button type="button" class="btn btn-ghost" id="rotateInviteBtn">كود جديد</button>' +
    '</div>' +
    '<p class="hint" style="color:var(--muted);font-size:12.5px;margin:0" id="inviteLinkHint"></p>' +
    '<p class="form-error" id="membersError" hidden></p>');

  var errEl = $('#membersError', m);
  function showErr(err) { errEl.textContent = err.message; errEl.hidden = false; }

  function loadMembers() {
    api('/api/conversations/' + encodeURIComponent(conv.id) + '/members')
      .then(function (data) {
        var members = asArray(data, ['members', 'users', 'items']);
        var found = extractInviteCode(data);
        if (found && !code) {
          code = found;
          conv.invite_code = found;
          $('#inviteCodeBox', m).textContent = found;
        }
        var box = $('#membersBody', m);
        if (!box) return;
        if (!members.length) {
          box.innerHTML = '<p class="empty-note">لا أعضاء بعد.</p>';
          return;
        }
        var myRole = conv.member_role ||
          (state.user && String(conv.owner_id) === String(state.user.id) ? 'owner' : 'member');
        var canManage = myRole === 'owner' || myRole === 'admin';
        box.innerHTML = members.map(function (mem) {
          var u = mem.user || mem;
          var uid = mem.user_id != null ? mem.user_id : u.id;
          var name = u.name || u.email || 'عضو';
          var role = mem.role || u.role || 'member';
          var isOwner = role === 'owner' ||
            String(uid) === String(conv.owner_id);
          var isMe = state.user && String(uid) === String(state.user.id);
          var sub = [u.email, memberRoleLabel(role)].filter(Boolean).join(' · ');
          var controls = '';
          if (canManage && !isOwner && !isMe) {
            controls =
              '<select data-member-role="' + esc(uid) + '" aria-label="دور العضو" ' +
              'style="border:1px solid var(--border);border-radius:9px;padding:6px;background:var(--input-bg)">' +
              '<option value="member"' + (role === 'member' ? ' selected' : '') + '>عضو</option>' +
              '<option value="admin"' + (role === 'admin' ? ' selected' : '') + '>مشرف</option>' +
              '</select>' +
              '<button type="button" class="btn btn-danger btn-sm" data-member-remove="' +
              esc(uid) + '">إزالة</button>';
          } else if (isMe && !isOwner) {
            controls = '<button type="button" class="btn btn-danger btn-sm" ' +
              'data-member-remove="' + esc(uid) + '">مغادرة</button>';
          }
          return '<div class="list-row"><span class="avatar avatar-user">' + esc(initial(name)) +
            '</span><span class="grow"><span class="title">' + esc(name) +
            (isMe ? ' (أنت)' : '') + '</span>' +
            '<span class="sub" style="display:block">' + esc(sub) + '</span></span>' +
            controls + '</div>';
        }).join('');
        $all('[data-member-role]', box).forEach(function (sel) {
          sel.addEventListener('change', function () {
            api('/api/conversations/' + encodeURIComponent(conv.id) + '/members/' +
              encodeURIComponent(sel.getAttribute('data-member-role')),
              { method: 'PATCH', body: { role: sel.value } })
              .then(function () {
                toast('تم تغيير دور العضو.', 'success');
                loadMembers();
              }).catch(showErr);
          });
        });
        $all('[data-member-remove]', box).forEach(function (b) {
          b.addEventListener('click', function () {
            var uid = b.getAttribute('data-member-remove');
            var leaving = state.user && String(uid) === String(state.user.id);
            confirmModal(leaving ? 'مغادرة المحادثة' : 'إزالة العضو',
              leaving ? 'هتسيب المحادثة ومش هتشوفها تاني. متأكد؟'
                : 'هيتشال العضو من المحادثة. متأكد؟',
              leaving ? 'مغادرة' : 'إزالة')
              .then(function (ok) {
                if (!ok) return;
                api('/api/conversations/' + encodeURIComponent(conv.id) + '/members/' +
                  encodeURIComponent(uid), { method: 'DELETE' })
                  .then(function () {
                    if (leaving) {
                      closeModal();
                      state.conversations = state.conversations.filter(function (c) {
                        return String(c.id) !== String(conv.id);
                      });
                      state.currentConversationId = null;
                      renderConversations();
                      renderChatHead();
                    } else {
                      toast('تمت إزالة العضو.', 'success');
                      loadMembers();
                    }
                  }).catch(showErr);
              });
          });
        });
      })
      .catch(function (err) {
        var box = $('#membersBody', m);
        if (box) box.innerHTML = '<p class="empty-note">' + esc(err.message) + '</p>';
      });
  }
  loadMembers();

  $('#inviteForm', m).addEventListener('submit', function (ev) {
    ev.preventDefault();
    var email = $('#inviteEmail', m).value.trim();
    if (!email) return;
    var btn = $('button[type="submit"]', m);
    btn.disabled = true;
    errEl.hidden = true;
    var base = '/api/conversations/' + encodeURIComponent(conv.id);
    tryEndpoints([
      { path: base + '/members', method: 'POST', body: { email: email } },
      { path: base + '/invite', method: 'POST', body: { email: email } }
    ]).then(function () {
      $('#inviteEmail', m).value = '';
      toast('تمت دعوة العضو.', 'success');
      loadMembers();
    }).catch(showErr).finally(function () { btn.disabled = false; });
  });

  var inviteInfo = code ? inviteInfoFrom({ invite_code: code }, conv) : null;
  var syncInvite = function (info) {
    inviteInfo = info;
    code = info.code;
    conv.invite_code = info.code;
    $('#inviteCodeBox', m).textContent = info.code;
    var hint = $('#inviteLinkHint', m);
    if (hint) hint.textContent = info.join_url;
  };
  if (inviteInfo) syncInvite(inviteInfo);
  var ensureInvite = function () {
    if (inviteInfo) return Promise.resolve(inviteInfo);
    return fetchInviteCode(conv.id).then(function (info) {
      if (!info) throw new Error('حدث خطأ');
      syncInvite(info);
      return info;
    });
  };
  $('#copyInviteBtn', m).addEventListener('click', function () {
    ensureInvite().then(function (info) {
      copyText(info.join_url, 'تم نسخ رابط الدعوة — ابعته لصديقك.');
    }).catch(showErr);
  });
  $('#shareInviteBtn', m).addEventListener('click', function () {
    ensureInvite().then(function (info) {
      shareText(conv.title || 'فريق AI', info.share_text_ar, info.join_url);
    }).catch(showErr);
  });
  $('#rotateInviteBtn', m).addEventListener('click', function () {
    confirmModal('كود دعوة جديد',
      'الكود والرابط القدام هيبطلوا يشتغلوا. متأكد؟', 'إنشاء كود جديد')
      .then(function (ok) {
        if (!ok) return;
        rotateInviteCode(conv.id).then(function (info) {
          if (!info) throw new Error('حدث خطأ');
          syncInvite(info);
          toast('تم إنشاء كود دعوة جديد.', 'success');
        }).catch(showErr);
      });
  });
}

function openJoinModal() {
  var m = openModal('انضمام بكود دعوة',
    '<form id="joinForm">' +
    '<div class="field"><label for="joinCode">كود الدعوة</label>' +
    '<input id="joinCode" type="text" dir="ltr" placeholder="الصق كود الدعوة أو رابطها هنا" required></div>' +
    '<p class="hint" style="color:var(--muted)">ينفع الكود نفسه أو رابط الدعوة الكامل.</p>' +
    '<p class="form-error" id="joinError" hidden></p>' +
    '<div class="modal-foot"><button type="submit" class="btn btn-primary">انضمام</button>' +
    '<button type="button" class="btn btn-ghost" data-close2>إلغاء</button></div></form>');
  $('[data-close2]', m).addEventListener('click', closeModal);
  $('#joinForm', m).addEventListener('submit', function (ev) {
    ev.preventDefault();
    var code = $('#joinCode', m).value.trim();
    if (!code) return;
    var btn = $('button[type="submit"]', m);
    btn.disabled = true;
    var body = { code: code, invite_code: code };
    tryEndpoints([
      { path: '/api/conversations/join', method: 'POST', body: body },
      { path: '/api/conversations/join-by-code', method: 'POST', body: body },
      { path: '/api/invites/join', method: 'POST', body: body }
    ]).then(function (data) {
      var conv = (data && data.conversation) || data;
      closeModal();
      toast('تم الانضمام إلى المحادثة.', 'success');
      return loadMe().then(function () {
        var id = (conv && conv.id) || (data && data.conversation_id);
        if (id && conversationById(id)) openConversation(id);
      });
    }).catch(function (err) {
      var errEl = $('#joinError', m);
      errEl.textContent = err.message;
      errEl.hidden = false;
      btn.disabled = false;
    });
  });
}

/* ================= ملاحظات المعرفة ================= */

function openNotesModal() {
  var conv = conversationById(state.currentConversationId);
  if (!conv) { toast('اختر محادثة أولًا.', 'error'); return; }
  var base = '/api/conversations/' + encodeURIComponent(conv.id) + '/notes';
  var m = openModal('ملاحظات المعرفة',
    '<p style="margin-top:0;color:var(--muted)">' +
    'معلومات ثابتة يعرفها الفريق عن هذه المحادثة.</p>' +
    '<div id="notesBody" class="list-rows"><p class="loading-note">جارٍ التحميل…</p></div>' +
    '<form id="noteForm">' +
    '<div class="field"><input id="noteTitle" type="text" ' +
    'placeholder="عنوان الملاحظة (اختياري)"></div>' +
    '<div class="inline-form">' +
    '<div class="field"><textarea id="noteText" rows="2" ' +
    'placeholder="اكتب ملاحظة مهمة للفريق…" required></textarea></div>' +
    '<button type="submit" class="btn btn-primary">حفظ الملاحظة</button></div></form>');

  function loadNotes() {
    api(base).then(function (data) {
      var notes = asArray(data, ['notes', 'items']);
      var box = $('#notesBody', m);
      if (!box) return;
      if (!notes.length) {
        box.innerHTML = '<p class="empty-note">لا ملاحظات بعد. ' +
          'أضف أول ملاحظة معرفة لهذه المحادثة.</p>';
        return;
      }
      box.innerHTML = notes.map(function (n) {
        var text = n.text || n.content || n.body || '';
        var who = n.author_name || n.sender_name || n.created_by_name || '';
        return '<div class="list-row"><span class="grow">' +
          (n.title ? '<span class="title" style="display:block">' + esc(n.title) + '</span>' : '') +
          '<span class="body-text">' + esc(text) + '</span>' +
          '<span class="sub" style="display:block">' +
          esc([who, fmtDate(n.updated_at || n.created_at)].filter(Boolean).join(' · ')) + '</span></span>' +
          '<button type="button" class="btn btn-soft btn-sm" data-note-edit="' +
          esc(n.id) + '">✎ تعديل</button>' +
          '<button type="button" class="btn btn-danger btn-sm" data-note-delete="' +
          esc(n.id) + '">حذف</button></div>';
      }).join('');
      $all('[data-note-edit]', box).forEach(function (b) {
        b.addEventListener('click', function () {
          var note = notes.filter(function (x) {
            return String(x.id) === String(b.getAttribute('data-note-edit'));
          })[0];
          if (!note) return;
          var em = openModal('تعديل الملاحظة',
            '<form id="noteEditForm">' +
            '<div class="field"><label for="noteEditTitle">العنوان</label>' +
            '<input id="noteEditTitle" type="text" value="' + esc(note.title || '') + '"></div>' +
            '<div class="field"><label for="noteEditText">الملاحظة</label>' +
            '<textarea id="noteEditText" rows="4" required>' +
            esc(note.text || note.content || '') + '</textarea></div>' +
            '<p class="form-error" id="noteEditError" hidden></p>' +
            '<div class="modal-foot"><button type="submit" class="btn btn-primary">حفظ التعديل</button>' +
            '<button type="button" class="btn btn-ghost" data-close2>إلغاء</button></div></form>');
          $('[data-close2]', em).addEventListener('click', openNotesModal);
          $('#noteEditForm', em).addEventListener('submit', function (ev) {
            ev.preventDefault();
            api(base + '/' + encodeURIComponent(note.id), {
              method: 'PATCH',
              body: { title: $('#noteEditTitle', em).value.trim(),
                text: $('#noteEditText', em).value.trim() }
            }).then(function () {
              toast('تم تعديل الملاحظة.', 'success');
              openNotesModal();
            }).catch(function (err) {
              var e = $('#noteEditError', em);
              e.textContent = err.message; e.hidden = false;
            });
          });
        });
      });
      $all('[data-note-delete]', box).forEach(function (b) {
        b.addEventListener('click', function () {
          confirmModal('حذف الملاحظة', 'ستُحذف هذه الملاحظة نهائيًا. متأكد؟', 'حذف نهائي')
            .then(function (ok) {
              if (!ok) return;
              var noteId = b.getAttribute('data-note-delete');
              tryEndpoints([
                { path: base + '/' + encodeURIComponent(noteId), method: 'DELETE' },
                { path: '/api/notes/' + encodeURIComponent(noteId), method: 'DELETE' }
              ]).then(function () {
                toast('تم حذف الملاحظة.', 'success');
                openNotesModal();
              }).catch(function (err) { toast(err.message, 'error'); });
            });
        });
      });
    }).catch(function (err) {
      var box = $('#notesBody', m);
      if (box) box.innerHTML = '<p class="empty-note">' + esc(err.message) + '</p>';
    });
  }
  loadNotes();

  $('#noteForm', m).addEventListener('submit', function (ev) {
    ev.preventDefault();
    var text = $('#noteText', m).value.trim();
    if (!text) return;
    var btn = $('button[type="submit"]', m);
    btn.disabled = true;
    api(base, { method: 'POST',
      body: { title: $('#noteTitle', m).value.trim(), text: text, content: text } })
      .then(function () {
        $('#noteText', m).value = '';
        $('#noteTitle', m).value = '';
        toast('تم حفظ الملاحظة.', 'success');
        loadNotes();
      })
      .catch(function (err) { toast(err.message, 'error'); })
      .finally(function () { btn.disabled = false; });
  });
}

/* ================= ملفات المحادثة ================= */

function fileName(f) {
  return f.name || f.filename || f.original_name || f.file_name || 'ملف';
}

function uploadFile(file) {
  var convId = state.currentConversationId;
  if (!convId) { toast('اختر محادثة أولًا.', 'error'); return Promise.resolve(); }
  if (!file) return Promise.resolve();
  toast('جارٍ رفع الملف…');
  return file.arrayBuffer().then(function (buf) {
    var bytes = new Uint8Array(buf), bin = '';
    for (var i = 0; i < bytes.length; i += 32768)
      bin += String.fromCharCode.apply(null, bytes.subarray(i, i + 32768));
    return api('/api/files', { method: 'POST', body: {
      name: file.name, conversation_id: Number(convId), data_base64: btoa(bin) } });
  }).then(function () {
    toast('تم رفع الملف.', 'success');
    if ($('#filesBody')) loadFilesInto($('#filesBody'));
  }).catch(function (err) { toast(err.message, 'error'); });
}

function downloadFile(f) {
  var url = f.download_url || f.url || '';
  var name = fileName(f);
  var save = function (blob) {
    var a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    a.download = name;
    document.body.appendChild(a);
    a.click();
    setTimeout(function () { URL.revokeObjectURL(a.href); a.remove(); }, 500);
  };
  var headers = {};
  if (state.token) headers['Authorization'] = 'Bearer ' + state.token;
  var convId = state.currentConversationId;
  var candidates = url ? [url] : [
    '/api/files/' + encodeURIComponent(f.id) + '/download',
    '/api/conversations/' + encodeURIComponent(convId) + '/files/' +
      encodeURIComponent(f.id) + '/download'
  ];
  var i = 0;
  (function next() {
    fetch(candidates[i], { headers: headers }).then(function (res) {
      if (!res.ok) throw new Error('حدث خطأ (' + res.status + ')');
      return res.blob();
    }).then(save).catch(function (err) {
      i += 1;
      if (i < candidates.length) next();
      else toast(err.message, 'error');
    });
  })();
}

function loadFilesInto(box) {
  var convId = state.currentConversationId;
  if (!box || !convId) return;
  box.innerHTML = '<p class="loading-note">جارٍ التحميل…</p>';
  api('/api/files?conversation_id=' + encodeURIComponent(convId))
    .then(function (data) {
      var files = asArray(data, ['files', 'items']);
      if (!document.body.contains(box)) return;
      if (!files.length) {
        box.innerHTML = '<p class="empty-note">لا ملفات بعد. ' +
          'ارفع أول ملف لهذه المحادثة.</p>';
        return;
      }
      box.innerHTML = files.map(function (f, i) {
        var sub = [fmtSize(f.size || f.size_bytes), fmtDate(f.created_at),
          f.uploaded_by_name || f.sender_name || ''].filter(Boolean).join(' · ');
        return '<div class="list-row"><span class="avatar">📄</span>' +
          '<span class="grow"><span class="title">' + esc(fileName(f)) + '</span>' +
          '<span class="sub" style="display:block">' + esc(sub) + '</span></span>' +
          '<button type="button" class="btn btn-soft btn-sm" data-file-download="' +
          i + '">تنزيل</button>' +
          '<button type="button" class="btn btn-soft btn-sm" data-file-rename="' +
          i + '">✎ إعادة تسمية</button>' +
          '<button type="button" class="btn btn-danger btn-sm" data-file-delete="' +
          i + '">حذف</button></div>';
      }).join('');
      $all('[data-file-download]', box).forEach(function (b) {
        b.addEventListener('click', function () {
          downloadFile(files[Number(b.getAttribute('data-file-download'))]);
        });
      });
      $all('[data-file-rename]', box).forEach(function (b) {
        b.addEventListener('click', function () {
          var f = files[Number(b.getAttribute('data-file-rename'))];
          var rm = openModal('إعادة تسمية الملف',
            '<form id="fileRenameForm"><div class="field">' +
            '<label for="fileNewName">اسم الملف</label>' +
            '<input id="fileNewName" type="text" value="' + esc(fileName(f)) + '" required></div>' +
            '<p class="form-error" id="fileRenameError" hidden></p>' +
            '<div class="modal-foot"><button type="submit" class="btn btn-primary">حفظ الاسم</button>' +
            '<button type="button" class="btn btn-ghost" data-close2>إلغاء</button></div></form>');
          $('[data-close2]', rm).addEventListener('click', openFilesModal);
          $('#fileRenameForm', rm).addEventListener('submit', function (ev) {
            ev.preventDefault();
            api('/api/files/' + encodeURIComponent(f.id), {
              method: 'PATCH', body: { name: $('#fileNewName', rm).value.trim() }
            }).then(function () {
              toast('تمت إعادة تسمية الملف.', 'success');
              openFilesModal();
            }).catch(function (err) {
              var e = $('#fileRenameError', rm);
              e.textContent = err.message; e.hidden = false;
            });
          });
        });
      });
      $all('[data-file-delete]', box).forEach(function (b) {
        b.addEventListener('click', function () {
          var f = files[Number(b.getAttribute('data-file-delete'))];
          confirmModal('حذف الملف',
            'سيُحذف «' + fileName(f) + '» نهائيًا. متأكد؟', 'حذف نهائي')
            .then(function (ok) {
              if (!ok) return;
              api('/api/files/' + encodeURIComponent(f.id), { method: 'DELETE' })
                .then(function () {
                  toast('تم حذف الملف.', 'success');
                  loadFilesInto(box);
                }).catch(function (err) { toast(err.message, 'error'); });
            });
        });
      });
    })
    .catch(function (err) {
      if (document.body.contains(box)) {
        box.innerHTML = '<p class="empty-note">' + esc(err.message) + '</p>';
      }
    });
}

function openFilesModal() {
  var conv = conversationById(state.currentConversationId);
  if (!conv) { toast('اختر محادثة أولًا.', 'error'); return; }
  var m = openModal('ملفات المحادثة',
    '<div id="filesBody" class="list-rows"></div>' +
    '<button type="button" class="btn btn-primary" id="uploadFileBtn">📎 رفع ملف</button>');
  loadFilesInto($('#filesBody', m));
  $('#uploadFileBtn', m).addEventListener('click', function () {
    $('#fileInput').click();
  });
}

/* ================= لوحة المهام ================= */

function renderTaskConvOptions() {
  var sel = $('#taskConv');
  if (!sel) return;
  var current = sel.value || state.currentConversationId || '';
  sel.innerHTML = '<option value="">بدون محادثة</option>' +
    state.conversations.map(function (c) {
      return '<option value="' + esc(c.id) + '">' + esc(c.title || 'محادثة') + '</option>';
    }).join('');
  sel.value = current;
  if (!sel.value && state.currentConversationId) sel.value = state.currentConversationId;
}

function taskStatusKey(t) {
  var s = String(t.status || 'open').toLowerCase();
  if (['done', 'completed', 'complete', 'closed'].indexOf(s) !== -1) return 'done';
  if (['claimed', 'in_progress', 'doing', 'working'].indexOf(s) !== -1) return 'doing';
  return 'open';
}

function loadTasks() {
  var board = $('#taskBoard');
  if (!board) return;
  renderTaskConvOptions();
  board.innerHTML = '<p class="loading-note">جارٍ التحميل…</p>';
  api('/api/tasks').then(function (data) {
    state.tasks = asArray(data, ['tasks', 'items']);
    renderTasks();
  }).catch(function (err) {
    board.innerHTML = '<div class="empty-state">' + esc(err.message) + '</div>';
  });
}

function renderTasks() {
  var board = $('#taskBoard');
  if (!board) return;
  var cols = [
    { key: 'open', label: 'جديدة' },
    { key: 'doing', label: 'قيد التنفيذ' },
    { key: 'done', label: 'منجزة' }
  ];
  board.innerHTML = cols.map(function (col) {
    var items = state.tasks.filter(function (t) { return taskStatusKey(t) === col.key; });
    var cards = items.length ? items.map(function (t) {
      var conv = t.conversation_id ? conversationById(t.conversation_id) : null;
      var claimedBy = t.claimed_by_name || t.assignee_name || t.owner_name || '';
      var createdBy = t.created_by_name || t.creator_name || '';
      var meta = [
        conv ? 'محادثة: ' + (conv.title || '') : '',
        claimedBy ? 'تولّاها: ' + claimedBy : '',
        createdBy ? 'أنشأها: ' + createdBy : '',
        fmtDate(t.created_at)
      ].filter(Boolean).join(' · ');
      var actions = '';
      if (col.key === 'open') {
        actions = '<button type="button" class="btn btn-soft btn-sm" data-task-claim="' +
          esc(t.id) + '">تولّي المهمة</button>' +
          '<button type="button" class="btn btn-success btn-sm" data-task-done="' +
          esc(t.id) + '">إنجاز</button>';
      } else if (col.key === 'doing') {
        actions = '<button type="button" class="btn btn-success btn-sm" data-task-done="' +
          esc(t.id) + '">إنجاز</button>' +
          '<button type="button" class="btn btn-ghost btn-sm" data-task-reopen="' +
          esc(t.id) + '">إعادة فتح</button>';
      } else {
        actions = '<button type="button" class="btn btn-ghost btn-sm" data-task-reopen="' +
          esc(t.id) + '">إعادة فتح</button>';
      }
      var assignee = t.assignee_agent_id ? agentById(t.assignee_agent_id) : null;
      return '<article class="card task-card' + (col.key === 'done' ? ' done' : '') + '">' +
        '<h4>' + esc(t.title || 'مهمة') + '</h4>' +
        (t.description ? '<div class="body-text">' + esc(t.description) + '</div>' : '') +
        (assignee ? '<p class="meta agent-chip">' + agentAvatarHtml(assignee, 'avatar-sm') +
          esc(assignee.name) + '</p>' : '') +
        (meta ? '<p class="meta">' + esc(meta) + '</p>' : '') +
        '<div class="actions">' + actions +
        '<button type="button" class="btn btn-soft btn-sm" data-task-edit="' +
        esc(t.id) + '">✎ تعديل</button>' +
        '<button type="button" class="btn btn-danger btn-sm" data-task-delete="' +
        esc(t.id) + '">حذف</button></div></article>';
    }).join('') : '<p class="task-empty">لا مهام هنا.</p>';
    return '<div class="task-col"><h3>' + col.label +
      ' <span class="count">' + items.length + '</span></h3>' + cards + '</div>';
  }).join('');
  $all('[data-task-claim]', board).forEach(function (b) {
    b.addEventListener('click', function () {
      updateTask(b.getAttribute('data-task-claim'),
        { status: 'in_progress', action: 'claim' });
    });
  });
  $all('[data-task-done]', board).forEach(function (b) {
    b.addEventListener('click', function () {
      updateTask(b.getAttribute('data-task-done'),
        { status: 'done', action: 'complete' });
    });
  });
  $all('[data-task-edit]', board).forEach(function (b) {
    b.addEventListener('click', function () {
      var t = state.tasks.filter(function (x) {
        return String(x.id) === String(b.getAttribute('data-task-edit'));
      })[0];
      if (t) openTaskEditModal(t);
    });
  });
  $all('[data-task-delete]', board).forEach(function (b) {
    b.addEventListener('click', function () {
      confirmModal('حذف المهمة', 'ستُحذف هذه المهمة نهائيًا. متأكد؟', 'حذف نهائي')
        .then(function (ok) {
          if (!ok) return;
          api('/api/tasks/' + encodeURIComponent(b.getAttribute('data-task-delete')),
            { method: 'DELETE' }).then(function () {
            toast('تم حذف المهمة.', 'success');
            loadTasks();
          }).catch(function (err) { toast(err.message, 'error'); });
        });
    });
  });
  $all('[data-task-reopen]', board).forEach(function (b) {
    b.addEventListener('click', function () {
      updateTask(b.getAttribute('data-task-reopen'),
        { status: 'open', action: 'reopen' });
    });
  });
}

function openTaskEditModal(t) {
  var convOptions = '<option value="">بدون محادثة</option>' +
    state.conversations.map(function (c) {
      return '<option value="' + esc(c.id) + '"' +
        (String(c.id) === String(t.conv_id || t.conversation_id || '') ? ' selected' : '') +
        '>' + esc(c.title || 'محادثة') + '</option>';
    }).join('');
  var agentOptions = '<option value="">بدون مساعد</option>' +
    state.agents.map(function (a) {
      return '<option value="' + esc(a.id) + '"' +
        (String(a.id) === String(t.assignee_agent_id || '') ? ' selected' : '') +
        '>' + esc(a.name) + '</option>';
    }).join('');
  var status = taskStatusKey(t) === 'done' ? 'done'
    : taskStatusKey(t) === 'doing' ? 'claimed' : 'open';
  var m = openModal('تعديل المهمة',
    '<form id="taskEditForm">' +
    '<div class="field"><label for="teTitle">عنوان المهمة</label>' +
    '<input id="teTitle" type="text" value="' + esc(t.title || '') + '" required></div>' +
    '<div class="field"><label for="teDesc">وصف المهمة</label>' +
    '<textarea id="teDesc" rows="3">' + esc(t.description || '') + '</textarea></div>' +
    '<div class="grid-2">' +
    '<div class="field"><label for="teConv">المحادثة</label>' +
    '<select id="teConv">' + convOptions + '</select></div>' +
    '<div class="field"><label for="teAgent">المساعد المسؤول</label>' +
    '<select id="teAgent">' + agentOptions + '</select></div></div>' +
    '<div class="field"><label for="teStatus">الحالة</label><select id="teStatus">' +
    '<option value="open"' + (status === 'open' ? ' selected' : '') + '>جديدة</option>' +
    '<option value="claimed"' + (status === 'claimed' ? ' selected' : '') + '>قيد التنفيذ</option>' +
    '<option value="done"' + (status === 'done' ? ' selected' : '') + '>منجزة</option>' +
    '</select></div>' +
    '<p class="form-error" id="teError" hidden></p>' +
    '<div class="modal-foot"><button type="submit" class="btn btn-primary">حفظ التعديلات</button>' +
    '<button type="button" class="btn btn-ghost" data-close2>إلغاء</button></div></form>');
  $('[data-close2]', m).addEventListener('click', closeModal);
  $('#taskEditForm', m).addEventListener('submit', function (ev) {
    ev.preventDefault();
    var convVal = $('#teConv', m).value;
    var agentVal = $('#teAgent', m).value;
    api('/api/tasks/' + encodeURIComponent(t.id), {
      method: 'PATCH',
      body: {
        title: $('#teTitle', m).value.trim(),
        description: $('#teDesc', m).value.trim(),
        conversation_id: convVal ? Number(convVal) : null,
        assignee_agent_id: agentVal ? Number(agentVal) : null,
        status: $('#teStatus', m).value
      }
    }).then(function () {
      closeModal();
      toast('تم تعديل المهمة.', 'success');
      loadTasks();
    }).catch(function (err) {
      var e = $('#teError', m);
      e.textContent = err.message; e.hidden = false;
    });
  });
}
function updateTask(id, body) {
  api('/api/tasks/' + encodeURIComponent(id), { method: 'PATCH', body: body })
    .then(function () {
      toast('تم تحديث المهمة.', 'success');
      loadTasks();
    })
    .catch(function (err) { toast(err.message, 'error'); });
}

function onTaskSubmit(ev) {
  ev.preventDefault();
  var title = $('#taskTitle').value.trim();
  if (!title) return;
  var convVal = $('#taskConv').value;
  var body = {
    title: title,
    description: $('#taskDesc').value.trim() || null,
    conversation_id: convVal
      ? (isNaN(Number(convVal)) ? convVal : Number(convVal)) : null
  };
  var btn = $('#taskForm button[type="submit"]');
  btn.disabled = true;
  api('/api/tasks', { method: 'POST', body: body }).then(function () {
    $('#taskTitle').value = '';
    $('#taskDesc').value = '';
    toast('تمت إضافة المهمة.', 'success');
    loadTasks();
  }).catch(function (err) {
    toast(err.message, 'error');
  }).finally(function () { btn.disabled = false; });
}

/* ================= تغيير كلمة المرور ================= */

function openPasswordModal() {
  var m = openModal('تغيير كلمة المرور',
    '<form id="passwordForm">' +
    '<div class="field"><label for="pwCurrent">كلمة المرور الحالية</label>' +
    '<input id="pwCurrent" type="password" autocomplete="current-password" required></div>' +
    '<div class="field"><label for="pwNew">كلمة المرور الجديدة</label>' +
    '<input id="pwNew" type="password" autocomplete="new-password" required></div>' +
    '<div class="field"><label for="pwConfirm">تأكيد كلمة المرور الجديدة</label>' +
    '<input id="pwConfirm" type="password" autocomplete="new-password" required></div>' +
    '<p class="form-error" id="pwError" hidden></p>' +
    '<div class="modal-foot"><button type="submit" class="btn btn-primary">حفظ كلمة المرور</button>' +
    '<button type="button" class="btn btn-ghost" data-close2>إلغاء</button></div></form>');
  $('[data-close2]', m).addEventListener('click', closeModal);
  $('#passwordForm', m).addEventListener('submit', function (ev) {
    ev.preventDefault();
    var errEl = $('#pwError', m);
    var current = $('#pwCurrent', m).value;
    var next = $('#pwNew', m).value;
    if (next !== $('#pwConfirm', m).value) {
      errEl.textContent = 'كلمتا المرور غير متطابقتين.';
      errEl.hidden = false;
      return;
    }
    var btn = $('button[type="submit"]', m);
    btn.disabled = true;
    var body = {
      current_password: current, old_password: current,
      new_password: next, password: next
    };
    tryEndpoints([
      { path: '/api/auth/change-password', method: 'POST', body: body },
      { path: '/api/me/change-password', method: 'POST', body: body },
      { path: '/api/auth/password', method: 'POST', body: body }
    ]).then(function () {
      closeModal();
      toast('تم تغيير كلمة المرور.', 'success');
    }).catch(function (err) {
      errEl.textContent = err.message;
      errEl.hidden = false;
      btn.disabled = false;
    });
  });
}

/* ================= النشاط والبحث ================= */

function loadActivity() {
  var box = $('#activityList');
  box.innerHTML = '<p class="loading-note">جارٍ التحميل…</p>';
  api('/api/activity').then(function (data) {
    var items = asArray(data, ['activity', 'items', 'events']);
    if (!items.length) {
      box.innerHTML = '<div class="empty-state">لا نشاط مسجل بعد.</div>';
      return;
    }
    box.innerHTML = items.map(function (e) {
      if (typeof e === 'string') return '<article class="card">' + esc(e) + '</article>';
      var title = e.title || e.description || e.text || e.action || e.type || 'نشاط';
      var agent = e.agent_id ? agentById(e.agent_id) : null;
      var who = e.agent_name || e.actor_name || (agent && agent.name) || '';
      return '<article class="card"><div class="card-head"><div>' +
        '<h3>' + esc(title) + '</h3>' +
        '<p class="meta">' + (who ? esc(who) + ' · ' : '') +
        esc(fmtDate(e.created_at || e.at)) + '</p></div>' +
        (e.type ? '<span class="chip chip-gray">' + esc(e.type) + '</span>' : '') +
        '</div></article>';
    }).join('');
  }).catch(function (err) {
    box.innerHTML = '<div class="empty-state">' + esc(err.message) + '</div>';
  });
}

function runSearch(ev) {
  ev.preventDefault();
  var q = $('#searchInput').value.trim();
  var box = $('#searchResults');
  if (!q) { box.innerHTML = ''; return; }
  box.innerHTML = '<p class="loading-note">جارٍ البحث…</p>';
  api('/api/search?q=' + encodeURIComponent(q)).then(function (data) {
    var results = asArray(data, ['results', 'items', 'messages']);
    if (!results.length) {
      box.innerHTML = '<div class="empty-state">لا نتائج عن «' + esc(q) + '».</div>';
      return;
    }
    box.innerHTML = results.map(function (r) {
      if (typeof r === 'string') return '<article class="card">' + esc(r) + '</article>';
      var title = r.title || r.sender_name || r.name || 'نتيجة';
      var text = r.text || r.snippet || r.description || '';
      var convId = r.conversation_id || (r.type === 'conversation' ? r.id : null);
      return '<article class="card"><div class="card-head"><div>' +
        '<h3>' + esc(title) + '</h3>' +
        '<p class="meta">' + esc(fmtDate(r.created_at)) + '</p></div>' +
        (r.type ? '<span class="chip chip-gray">' + esc(r.type) + '</span>' : '') +
        '</div>' +
        (text ? '<div class="body-text">' + highlightMentions(text) + '</div>' : '') +
        (convId && conversationById(convId)
          ? '<div class="actions"><button type="button" class="btn btn-soft btn-sm" ' +
            'data-open-conv="' + esc(convId) + '">فتح المحادثة</button></div>'
          : '') +
        '</article>';
    }).join('');
    $all('[data-open-conv]', box).forEach(function (b) {
      b.addEventListener('click', function () {
        openConversation(b.getAttribute('data-open-conv'));
      });
    });
  }).catch(function (err) {
    box.innerHTML = '<div class="empty-state">' + esc(err.message) + '</div>';
  });
}


/* ================= دعوة صديق + قوالب جاهزة ================= */

function inviteFriend() {
  var conv = conversationById(state.currentConversationId);
  if (!conv) {
    toast('افتح أو اعمل محادثة الأول، وبعدين انسخ دعوتها لصديقك.');
    openConversationModal();
    return;
  }
  fetchInviteCode(conv.id).then(function (info) {
    if (!info) throw new Error('حدث خطأ');
    conv.invite_code = info.code;
    shareText(conv.title || 'فريق AI', info.share_text_ar, info.join_url);
  }).catch(function (err) { toast(err.message, 'error'); });
}

var QUICK_TEMPLATES = {
  marketing: { title: 'فريق تسويق', template: 'all' },
  code: { title: 'مراجعة كود', template: 'executor_reviewer' },
  content: { title: 'كتابة محتوى', template: 'sequential' },
  research: { title: 'بحث وتلخيص', template: 'debate' }
};

function quickTemplate(key) {
  var preset = QUICK_TEMPLATES[key];
  if (!preset) return;
  if (!state.agents.length) {
    toast('ضيف AI الأول وبعدين ابدأ بقالب جاهز.');
    openAgentModal();
    return;
  }
  var agentIds = state.agents.map(function (a) { return a.id; });
  api('/api/conversations', {
    method: 'POST',
    body: { title: preset.title, template: preset.template, agent_ids: agentIds }
  }).then(function (data) {
    var conv = (data && data.conversation) || data;
    if (conv && conv.id) {
      if (!conv.agent_ids) conv.agent_ids = agentIds;
      state.conversations.unshift(conv);
      toast('تم إنشاء محادثة «' + preset.title + '».', 'success');
      openConversation(conv.id);
    }
  }).catch(function (err) { toast(err.message, 'error'); });
}

/* ================= الإعدادات ================= */

function loadSettings() {
  var u = state.user || {};
  var nameEl = $('#profileName'), emailEl = $('#profileEmail');
  if (nameEl) nameEl.value = u.name || '';
  if (emailEl) emailEl.value = u.email || '';
  applyTheme();
  var lang = uiLang();
  $all('[data-lang-pref]').forEach(function (b) {
    b.classList.toggle('active', b.getAttribute('data-lang-pref') === lang);
  });
}
function onProfileSubmit(ev) {
  ev.preventDefault();
  var errEl = $('#profileError');
  errEl.hidden = true;
  api('/api/me', {
    method: 'PATCH',
    body: { name: $('#profileName').value.trim(),
      email: $('#profileEmail').value.trim() }
  }).then(function (data) {
    if (data && data.user) {
      state.user = data.user;
      localStorage.setItem(USER_KEY, JSON.stringify(state.user));
      renderUser();
    }
    toast('تم حفظ بيانات الحساب.', 'success');
  }).catch(function (err) {
    errEl.textContent = err.message;
    errEl.hidden = false;
  });
}
function exportData() {
  api('/api/export').then(function (data) {
    var blob = new Blob([JSON.stringify(data, null, 2)],
      { type: 'application/json' });
    var a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    a.download = 'ai-team-export.json';
    document.body.appendChild(a);
    a.click();
    setTimeout(function () { URL.revokeObjectURL(a.href); a.remove(); }, 500);
    toast('تم تصدير البيانات.', 'success');
  }).catch(function (err) { toast(err.message, 'error'); });
}
function deleteAccount() {
  var m = openModal('حذف الحساب نهائيًا',
    '<form id="deleteAccountForm">' +
    '<p style="margin-top:0;color:var(--muted)">هيتمسح حسابك ومحادثاتك ومساعدينك ' +
    'وخزنتك ومهامك نهائيًا ومفيش رجوع. اكتب باسوردك للتأكيد.</p>' +
    '<div class="field"><label for="deleteAccountPassword">كلمة المرور</label>' +
    '<input id="deleteAccountPassword" type="password" autocomplete="current-password" required></div>' +
    '<p class="form-error" id="deleteAccountError" hidden></p>' +
    '<div class="modal-foot"><button type="submit" class="btn btn-danger">حذف حسابي نهائيًا</button>' +
    '<button type="button" class="btn btn-ghost" data-close2>إلغاء</button></div></form>');
  $('[data-close2]', m).addEventListener('click', closeModal);
  $('#deleteAccountForm', m).addEventListener('submit', function (ev) {
    ev.preventDefault();
    api('/api/me', {
      method: 'DELETE',
      body: { password: $('#deleteAccountPassword', m).value }
    }).then(function () {
      closeModal();
      toast('تم حذف الحساب.', 'success');
      logout(true);
    }).catch(function (err) {
      var e = $('#deleteAccountError', m);
      e.textContent = err.message; e.hidden = false;
    });
  });
}

/* انضمام من رابط دعوة ?join=CODE */
function pendingJoinCode() {
  try {
    var q = new URLSearchParams(location.search);
    var code = q.get('join') || q.get('invite') || q.get('code');
    if (code) {
      sessionStorage.setItem('ai_team_pending_join', code);
      history.replaceState(null, '', location.pathname);
      return code;
    }
  } catch (e) {}
  return sessionStorage.getItem('ai_team_pending_join') || '';
}
function maybeJoinFromLink() {
  var code = pendingJoinCode();
  if (!code || !state.token) return;
  sessionStorage.removeItem('ai_team_pending_join');
  api('/api/conversations/join', { method: 'POST', body: { code: code } })
    .then(function (conv) {
      toast('تم الانضمام إلى المحادثة.', 'success');
      return loadMe().then(function () {
        if (conv && conv.id && conversationById(conv.id)) {
          openConversation(conv.id);
        }
      });
    }).catch(function (err) { toast(err.message, 'error'); });
}

/* ================= التهيئة وربط الأحداث ================= */

function init() {
  applyTheme();
  if (window.matchMedia) {
    window.matchMedia('(prefers-color-scheme: dark)')
      .addEventListener('change', function () {
        if (themePref() === 'system') applyTheme('system');
      });
  }
  $all('.theme-toggle').forEach(function (b) {
    b.addEventListener('click', toggleTheme);
  });
  $all('[data-theme-pref]').forEach(function (b) {
    b.addEventListener('click', function () {
      setTheme(b.getAttribute('data-theme-pref'));
      toast('تم حفظ المظهر.', 'success');
    });
  });
  $all('[data-lang-pref]').forEach(function (b) {
    b.addEventListener('click', function () {
      localStorage.setItem('ai_team_lang', b.getAttribute('data-lang-pref'));
      location.reload();
    });
  });
  pendingJoinCode();
  $('#tabLogin').addEventListener('click', function () { setAuthMode('login'); });
  $('#tabRegister').addEventListener('click', function () { setAuthMode('register'); });
  $('#authForm').addEventListener('submit', onAuthSubmit);
  setAuthMode('login');

  $('#logoutBtn').addEventListener('click', function () { logout(false); });
  $('#passwordBtn').addEventListener('click', openPasswordModal);
  $('#joinCodeBtn').addEventListener('click', openJoinModal);
  $('#membersBtn').addEventListener('click', openMembersModal);
  $('#notesBtn').addEventListener('click', openNotesModal);
  $('#filesBtn').addEventListener('click', openFilesModal);
  $('#stopBtn').addEventListener('click', stopReply);
  $('#attachBtn').addEventListener('click', function () {
    if (!state.currentConversationId) { toast('اختر محادثة أولًا.', 'error'); return; }
    $('#fileInput').click();
  });
  $('#fileInput').addEventListener('change', function (ev) {
    var file = ev.target.files && ev.target.files[0];
    ev.target.value = '';
    if (file) uploadFile(file);
  });
  $('#taskForm').addEventListener('submit', onTaskSubmit);
  $('#openSidebar').addEventListener('click', openSidebarMobile);
  $('#closeSidebar').addEventListener('click', closeSidebarMobile);
  $('#sidebarOverlay').addEventListener('click', closeSidebarMobile);

  $all('.side-nav-item').forEach(function (t) {
    t.addEventListener('click', function () { switchView(t.getAttribute('data-view')); });
  });
  $('#editConvBtn').addEventListener('click', function () {
    if (state.currentConversationId) {
      openConversationEditModal(state.currentConversationId);
    }
  });
  $('#shareConvBtn').addEventListener('click', function () {
    if (state.currentConversationId) {
      shareConversation(state.currentConversationId);
    }
  });
  $('#deleteConvBtn').addEventListener('click', function () {
    if (state.currentConversationId) {
      deleteConversation(state.currentConversationId);
    }
  });
  var profileForm = $('#profileForm');
  if (profileForm) profileForm.addEventListener('submit', onProfileSubmit);
  var exportBtn = $('#exportBtn');
  if (exportBtn) exportBtn.addEventListener('click', exportData);
  var deleteAccountBtn = $('#deleteAccountBtn');
  if (deleteAccountBtn) deleteAccountBtn.addEventListener('click', deleteAccount);
  var settingsLogoutBtn = $('#settingsLogoutBtn');
  if (settingsLogoutBtn) {
    settingsLogoutBtn.addEventListener('click', function () { logout(false); });
  }
  var inviteBtn = $('#inviteFriendBtn');
  if (inviteBtn) inviteBtn.addEventListener('click', inviteFriend);
  $all('[data-quick-template]').forEach(function (b) {
    b.addEventListener('click', function () {
      quickTemplate(b.getAttribute('data-quick-template'));
    });
  });
  $('#newConversationBtn').addEventListener('click', openConversationModal);
  $('#newAgentBtn').addEventListener('click', openAgentModal);
  $('#newScheduleBtn').addEventListener('click', openScheduleModal);
  $('#newVaultBtn').addEventListener('click', openVaultModal);
  $('#searchForm').addEventListener('submit', runSearch);

  $all('[data-action]').forEach(function (b) {
    b.addEventListener('click', function () {
      var action = b.getAttribute('data-action');
      if (action === 'new-conversation') openConversationModal();
      else if (action === 'add-agent') openAgentModal();
      else if (action === 'refresh-approvals') loadApprovals(false);
      else if (action === 'refresh-activity') loadActivity();
      else if (action === 'refresh-notifications') loadNotifications(false);
      else if (action === 'read-all-notifications') readAllNotifications();
      else if (action === 'refresh-tasks') loadTasks();
      else if (action === 'change-password') openPasswordModal();
    });
  });

  $('#composer').addEventListener('submit', sendMessage);
  var input = $('#composerInput');
  input.addEventListener('input', function () { autoGrow(input); updateMentionMenu(); });
  input.addEventListener('keydown', onComposerKeydown);
  input.addEventListener('blur', function () {
    setTimeout(hideMentionMenu, 150);
  });
  $('#mentionBtn').addEventListener('click', function () {
    var pos = input.selectionStart || input.value.length;
    var needsSpace = pos > 0 && !/\s/.test(input.value.charAt(pos - 1));
    var insert = (needsSpace ? ' ' : '') + '@';
    input.value = input.value.slice(0, pos) + insert + input.value.slice(pos);
    input.focus();
    input.setSelectionRange(pos + insert.length, pos + insert.length);
    autoGrow(input);
    updateMentionMenu();
  });

  if (state.token) {
    enterApp();
  }
}

document.addEventListener('DOMContentLoaded', init);
