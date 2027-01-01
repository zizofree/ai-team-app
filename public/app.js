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
  currentConversationId: null,
  currentView: 'chat',
  presence: {},          // agent_id -> status
  streaming: {},         // agent_id -> element (فقاعة البث المباشر)
  typingTimers: {},      // agent_name -> timeout
  ws: null,
  wsRetry: 0,
  wsTimer: null,
  authMode: 'login'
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
        throw new Error(msg);
      }
      return data;
    });
  });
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
  state.token = '';
  state.user = null;
  state.agents = [];
  state.conversations = [];
  state.currentConversationId = null;
  localStorage.removeItem(TOKEN_KEY);
  localStorage.removeItem(USER_KEY);
  disconnectWs();
  $('#appScreen').hidden = true;
  $('#authScreen').hidden = false;
  if (!silent) toast('تم تسجيل الخروج.');
}

function enterApp() {
  $('#authScreen').hidden = true;
  $('#appScreen').hidden = false;
  renderUser();
  loadMe().then(function () {
    connectWs();
    loadApprovals(true);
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
    } else {
      toast('رسالة جديدة من ' + (ev.message.sender_name || 'مساعد'));
    }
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
    return '<li><button type="button" class="side-item' + (active ? ' active' : '') +
      '" data-conv="' + esc(c.id) + '">' +
      '<span class="avatar">💬</span>' +
      '<span class="grow"><span class="title">' + esc(c.title || 'محادثة') + '</span>' +
      '<span class="sub">' + esc(tpl) + (count ? ' · ' + count + ' مساعد' : '') + '</span></span>' +
      '</button></li>';
  }).join('');
  $all('[data-conv]', list).forEach(function (btn) {
    btn.addEventListener('click', function () { openConversation(btn.getAttribute('data-conv')); });
  });
}

function renderAgents() {
  var list = $('#agentList');
  $('#agentEmpty').hidden = state.agents.length > 0;
  list.innerHTML = state.agents.map(function (a) {
    var p = presenceOf(a);
    var sub = [a.role, AGENT_TYPES[a.type] || a.type].filter(Boolean).join(' · ');
    if (a.enabled === false || a.enabled === 0) sub += (sub ? ' · ' : '') + 'معطّل';
    return '<li><div class="side-item" data-agent-row="' + esc(a.id) + '">' +
      '<span class="avatar">' + esc(initial(a.name)) + '</span>' +
      '<span class="grow"><span class="title">' + esc(a.name) + '</span>' +
      '<span class="sub">' + esc(sub) + '</span></span>' +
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

function switchView(view) {
  state.currentView = view;
  $all('.tab').forEach(function (t) {
    t.classList.toggle('active', t.getAttribute('data-view') === view);
  });
  $all('.view').forEach(function (v) {
    v.classList.toggle('active', v.id === 'view-' + view);
  });
  closeSidebarMobile();
  if (view === 'schedule') loadSchedules();
  else if (view === 'approvals') loadApprovals(false);
  else if (view === 'vault') loadVault();
  else if (view === 'activity') loadActivity();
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
    return '<span class="chip chip-gray"><span class="dot dot-' + p + '"></span>' +
      esc(a.name) + '</span>';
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
  return '<div class="msg' + (mine ? ' msg-mine' : '') + '" data-msg-id="' + esc(m.id || '') + '">' +
    '<span class="avatar' + (mine ? ' avatar-user' : '') + '">' + esc(initial(name)) + '</span>' +
    '<div class="msg-body"><div class="msg-head">' +
    '<span class="msg-sender">' + esc(name) + '</span>' +
    '<span class="msg-time">' + esc(fmtDate(m.created_at)) + '</span></div>' +
    '<div class="msg-text">' + highlightMentions(m.text || '') + '</div>' +
    '</div></div>';
}

function appendMessage(m) {
  var list = $('#messageList');
  var placeholder = $('.loading-note', list);
  if (placeholder) placeholder.remove();
  if (m.id && $('[data-msg-id="' + CSS.escape(String(m.id)) + '"]', list)) return;
  var wrap = document.createElement('div');
  wrap.innerHTML = messageHtml(m);
  list.appendChild(wrap.firstChild);
  scrollMessages();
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
      sender_type: 'agent', sender_name: ev.agent_name || 'مساعد',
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
    input.value = '';
    autoGrow(input);
    var msg = (data && data.message) || data;
    if (msg && msg.text) appendMessage(msg);
    else appendMessage({
      sender_type: 'user', sender_name: state.user && state.user.name,
      text: text, created_at: new Date().toISOString()
    });
  }).catch(function (err) {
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
      '<span class="avatar" style="width:30px;height:30px;font-size:13px">' + esc(initial(a.name)) + '</span>' +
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

/* ================= المساعدون: إضافة / تعديل / مشاركة / حذف ================= */

function openAgentModal() {
  loadVault(true).then(function () {
    var secretOptions = '<option value="">— بدون سر —</option>' +
      state.vaultItems.map(function (v) {
        return '<option value="' + esc(v.id) + '">' + esc(v.name) +
          (v.kind ? ' (' + esc(v.kind) + ')' : '') + '</option>';
      }).join('');
    var m = openModal('إضافة مساعد ذكاء اصطناعي',
      '<form id="agentForm">' +
      '<div class="grid-2">' +
      '<div class="field"><label for="agName">الاسم</label>' +
      '<input id="agName" type="text" placeholder="مثال: نورو" required></div>' +
      '<div class="field"><label for="agRole">الدور</label>' +
      '<input id="agRole" type="text" placeholder="مثال: كاتب محتوى"></div>' +
      '</div>' +
      '<div class="grid-2">' +
      '<div class="field"><label for="agType">النوع</label>' +
      '<select id="agType">' + optionsHtml(AGENT_TYPES, 'api') + '</select></div>' +
      '<div class="field"><label for="agVisibility">الظهور</label>' +
      '<select id="agVisibility">' + optionsHtml(VISIBILITY, 'private') + '</select></div>' +
      '</div>' +
      '<div id="apiFields"><div class="grid-2">' +
      '<div class="field"><label for="agProvider">المزوّد</label>' +
      '<select id="agProvider">' + optionsHtml(PROVIDERS, 'openai') + '</select></div>' +
      '<div class="field"><label for="agModel">الموديل</label>' +
      '<input id="agModel" type="text" placeholder="مثال: gpt-4o" dir="ltr"></div>' +
      '</div>' +
      '<div class="field"><label for="agSecret">سر من الخزنة (مفتاح API)</label>' +
      '<select id="agSecret">' + secretOptions + '</select>' +
      '<p class="hint">أضف المفتاح أولًا في تبويب الخزنة، ثم اختره هنا. لا يُعرض السر أبدًا.</p></div></div>' +
      '<div id="bridgeFields" hidden>' +
      '<div class="field"><label for="agWake">رابط الإيقاظ (Wake URL)</label>' +
      '<input id="agWake" type="url" placeholder="https://…" dir="ltr">' +
      '<p class="hint">بعد الإنشاء سيظهر لك كود ربط (Link Code) لربط المساعد الخارجي.</p></div></div>' +
      '<p class="form-error" id="agError" hidden></p>' +
      '<div class="modal-foot"><button type="submit" class="btn btn-primary">إضافة المساعد</button>' +
      '<button type="button" class="btn btn-ghost" data-close2>إلغاء</button></div></form>');

    var typeSel = $('#agType', m);
    function syncType() {
      $('#apiFields', m).hidden = typeSel.value !== 'api';
      $('#bridgeFields', m).hidden = typeSel.value !== 'bridge';
    }
    typeSel.addEventListener('change', syncType);
    syncType();
    $('[data-close2]', m).addEventListener('click', closeModal);

    $('#agentForm', m).addEventListener('submit', function (ev) {
      ev.preventDefault();
      var errEl = $('#agError', m);
      var name = $('#agName', m).value.trim();
      if (!name) {
        errEl.textContent = 'اكتب اسم المساعد.';
        errEl.hidden = false;
        return;
      }
      var secretVal = $('#agSecret', m).value;
      var body = {
        name: name,
        role: $('#agRole', m).value.trim(),
        type: typeSel.value,
        provider: $('#agProvider', m).value,
        model: $('#agModel', m).value.trim(),
        visibility: $('#agVisibility', m).value,
        secret_id: secretVal ? (isNaN(Number(secretVal)) ? secretVal : Number(secretVal)) : null,
        wake_url: $('#agWake', m).value.trim() || null
      };
      var btn = $('button[type="submit"]', m);
      btn.disabled = true;
      api('/api/agents', { method: 'POST', body: body }).then(function (data) {
        var agent = (data && data.agent) || data;
        closeModal();
        toast('تمت إضافة المساعد.', 'success');
        return refreshAgents().then(function () {
          if (agent && agent.link_code) showLinkCode(agent);
        });
      }).catch(function (err) {
        errEl.textContent = err.message;
        errEl.hidden = false;
        btn.disabled = false;
      });
    });
  });
}

function showLinkCode(agent) {
  var m = openModal('كود ربط المساعد',
    '<p style="margin-top:0;color:var(--muted)">استخدم هذا الكود لربط «' + esc(agent.name) +
    '» بالتطبيق من جهة المساعد الخارجي. احتفظ به ولا تشاركه مع أحد.</p>' +
    '<div class="link-code" dir="ltr">' + esc(agent.link_code) + '</div>' +
    '<div class="modal-foot">' +
    '<button type="button" class="btn btn-primary" id="copyCode">نسخ الكود</button>' +
    '<button type="button" class="btn btn-ghost" data-close2>تم</button></div>');
  $('[data-close2]', m).addEventListener('click', closeModal);
  $('#copyCode', m).addEventListener('click', function () {
    var code = String(agent.link_code);
    if (navigator.clipboard && navigator.clipboard.writeText) {
      navigator.clipboard.writeText(code).then(function () {
        toast('تم نسخ الكود.', 'success');
      }).catch(function () { toast('انسخ الكود يدويًا من فضلك.', 'error'); });
    } else {
      toast('انسخ الكود يدويًا من فضلك.', 'error');
    }
  });
}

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
    '<label class="switch-row"><span>المساعد مفعّل</span>' +
    '<input type="checkbox" id="edEnabled"' + (enabled ? ' checked' : '') + '></label>' +
    (a.link_code
      ? '<div class="field"><label>كود الربط</label><div class="link-code" dir="ltr">' +
        esc(a.link_code) + '</div></div>'
      : '') +
    '<p class="form-error" id="edError" hidden></p>' +
    '<div class="modal-foot"><button type="submit" class="btn btn-primary">حفظ التعديلات</button>' +
    '<button type="button" class="btn btn-ghost" data-close2>إلغاء</button></div></form>');
  $('[data-close2]', m).addEventListener('click', closeModal);
  $('#agentEditForm', m).addEventListener('submit', function (ev) {
    ev.preventDefault();
    var btn = $('button[type="submit"]', m);
    btn.disabled = true;
    api('/api/agents/' + encodeURIComponent(id), {
      method: 'PATCH',
      body: {
        name: $('#edName', m).value.trim(),
        role: $('#edRole', m).value.trim(),
        visibility: $('#edVisibility', m).value,
        enabled: $('#edEnabled', m).checked
      }
    }).then(function () {
      closeModal();
      toast('تم حفظ التعديلات.', 'success');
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
  $('#shareForm', m).addEventListener('submit', function (ev) {
    ev.preventDefault();
    var email = $('#shareEmail', m).value.trim();
    var btn = $('button[type="submit"]', m);
    btn.disabled = true;
    api('/api/agents/' + encodeURIComponent(id) + '/share', {
      method: 'POST',
      body: { email: email, permission: $('#sharePerm', m).value }
    }).then(function () {
      closeModal();
      toast('تمت مشاركة المساعد مع ' + email + '.', 'success');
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
    box.innerHTML = items.map(function (s) {
      var conv = conversationById(s.conversation_id);
      var repeat = s.repeat_minutes
        ? 'يتكرر كل ' + s.repeat_minutes + ' دقيقة' : 'مرة واحدة';
      return '<article class="card"><div class="card-head"><div>' +
        '<h3>' + esc(s.title || 'مهمة مجدولة') + '</h3>' +
        '<p class="meta">' + esc(fmtDate(s.run_at)) + ' · ' + esc(repeat) +
        (conv ? ' · محادثة: ' + esc(conv.title) : '') + '</p></div>' +
        '<button type="button" class="btn btn-danger btn-sm" data-schedule-delete="' +
        esc(s.id) + '">حذف</button></div>' +
        (s.text ? '<div class="body-text">' + highlightMentions(s.text) + '</div>' : '') +
        '</article>';
    }).join('');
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

function openScheduleModal() {
  if (!state.conversations.length) {
    toast('أنشئ محادثة أولًا لتجدول رسائلها.', 'error');
    return;
  }
  var convOptions = state.conversations.map(function (c) {
    var sel = String(c.id) === String(state.currentConversationId) ? ' selected' : '';
    return '<option value="' + esc(c.id) + '"' + sel + '>' + esc(c.title || 'محادثة') + '</option>';
  }).join('');
  var now = new Date(Date.now() + 60 * 60 * 1000);
  var pad = function (n) { return String(n).padStart(2, '0'); };
  var defaultWhen = now.getFullYear() + '-' + pad(now.getMonth() + 1) + '-' + pad(now.getDate()) +
    'T' + pad(now.getHours()) + ':' + pad(now.getMinutes());
  var m = openModal('جدولة جديدة',
    '<form id="scheduleForm">' +
    '<div class="field"><label for="scTitle">العنوان</label>' +
    '<input id="scTitle" type="text" placeholder="مثال: تقرير الصباح" required></div>' +
    '<div class="field"><label for="scConv">المحادثة</label>' +
    '<select id="scConv">' + convOptions + '</select></div>' +
    '<div class="field"><label for="scText">نص الرسالة</label>' +
    '<textarea id="scText" rows="3" placeholder="اكتب الرسالة… يمكنك مناداة مساعد بـ @"></textarea></div>' +
    '<div class="grid-2">' +
    '<div class="field"><label for="scWhen">وقت التنفيذ</label>' +
    '<input id="scWhen" type="datetime-local" value="' + defaultWhen + '" required></div>' +
    '<div class="field"><label for="scRepeat">التكرار (بالدقائق)</label>' +
    '<input id="scRepeat" type="number" min="0" step="1" value="0">' +
    '<p class="hint">صفر يعني مرة واحدة فقط. 1440 = كل يوم.</p></div>' +
    '</div>' +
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
    api('/api/schedules', {
      method: 'POST',
      body: {
        title: $('#scTitle', m).value.trim(),
        conversation_id: isNaN(Number(convVal)) ? convVal : Number(convVal),
        text: $('#scText', m).value.trim(),
        run_at: when.toISOString(),
        repeat_minutes: repeat > 0 ? repeat : null
      }
    }).then(function () {
      closeModal();
      toast('تم حفظ الجدولة.', 'success');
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
        (isPending
          ? '<div class="actions">' +
            '<button type="button" class="btn btn-success" data-decide="approved" data-id="' + esc(a.id) + '">موافقة</button>' +
            '<button type="button" class="btn btn-danger" data-decide="rejected" data-id="' + esc(a.id) + '">رفض</button></div>'
          : '') +
        '</article>';
    }).join('');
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
        '<button type="button" class="btn btn-soft btn-sm" data-vault-log="' + esc(v.id) + '">سجل الاستخدام</button>' +
        '<button type="button" class="btn btn-danger btn-sm" data-vault-delete="' + esc(v.id) + '">حذف</button>' +
        '</div></article>';
    }).join('');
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

function openVaultModal() {
  var m = openModal('إضافة سر إلى الخزنة',
    '<form id="vaultForm">' +
    '<div class="grid-2">' +
    '<div class="field"><label for="vtName">الاسم</label>' +
    '<input id="vtName" type="text" placeholder="مثال: مفتاح OpenAI" required></div>' +
    '<div class="field"><label for="vtKind">النوع</label>' +
    '<input id="vtKind" type="text" placeholder="مثال: api_key" dir="ltr"></div>' +
    '</div>' +
    '<div class="field"><label for="vtValue">القيمة السرية</label>' +
    '<input id="vtValue" type="password" autocomplete="off" placeholder="الصق المفتاح هنا" dir="ltr" required>' +
    '<p class="hint">تُحفظ مشفّرة ولا تُعرض مرة أخرى أبدًا.</p></div>' +
    '<div class="field"><label>المساعدون المسموح لهم باستخدامه</label>' +
    agentCheckList('vaultAgents', []) + '</div>' +
    '<p class="form-error" id="vtError" hidden></p>' +
    '<div class="modal-foot"><button type="submit" class="btn btn-primary">حفظ في الخزنة</button>' +
    '<button type="button" class="btn btn-ghost" data-close2>إلغاء</button></div></form>');
  $('[data-close2]', m).addEventListener('click', closeModal);
  $('#vaultForm', m).addEventListener('submit', function (ev) {
    ev.preventDefault();
    var btn = $('button[type="submit"]', m);
    btn.disabled = true;
    api('/api/vault', {
      method: 'POST',
      body: {
        name: $('#vtName', m).value.trim(),
        kind: $('#vtKind', m).value.trim() || 'secret',
        value: $('#vtValue', m).value,
        agent_ids: checkedValues(m, 'vaultAgents')
      }
    }).then(function () {
      closeModal();
      toast('تم حفظ السر في الخزنة.', 'success');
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

/* ================= التهيئة وربط الأحداث ================= */

function init() {
  $('#tabLogin').addEventListener('click', function () { setAuthMode('login'); });
  $('#tabRegister').addEventListener('click', function () { setAuthMode('register'); });
  $('#authForm').addEventListener('submit', onAuthSubmit);
  setAuthMode('login');

  $('#logoutBtn').addEventListener('click', function () { logout(false); });
  $('#openSidebar').addEventListener('click', openSidebarMobile);
  $('#closeSidebar').addEventListener('click', closeSidebarMobile);
  $('#sidebarOverlay').addEventListener('click', closeSidebarMobile);

  $all('.tab').forEach(function (t) {
    t.addEventListener('click', function () { switchView(t.getAttribute('data-view')); });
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
      else if (action === 'refresh-approvals') loadApprovals(false);
      else if (action === 'refresh-activity') loadActivity();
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
