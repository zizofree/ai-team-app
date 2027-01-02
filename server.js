// AI Team App — backend (Node, zero dependencies). DB auto-installs on first run.
const http=require('http'),fs=require('fs'),path=require('path'),crypto=require('crypto'),dns=require('dns').promises,net=require('net'),zlib=require('zlib');
const VERSION='1.10.0';
const {DatabaseSync}=require('node:sqlite');
const PORT=process.env.PORT||8790, DATA=process.env.DATA_DIR||path.join(__dirname,'data');
fs.mkdirSync(path.join(DATA,'files'),{recursive:true});
const db=new DatabaseSync(path.join(DATA,'app.db'));
db.exec(`PRAGMA journal_mode=WAL; PRAGMA synchronous=NORMAL; PRAGMA foreign_keys=ON;
PRAGMA busy_timeout=5000; PRAGMA cache_size=-8000; PRAGMA temp_store=MEMORY;
CREATE TABLE IF NOT EXISTS users(id INTEGER PRIMARY KEY,name TEXT,email TEXT UNIQUE,pass TEXT,created_at TEXT);
CREATE TABLE IF NOT EXISTS sessions(token TEXT PRIMARY KEY,user_id INTEGER,created_at TEXT,expires_at TEXT);
CREATE TABLE IF NOT EXISTS agents(id INTEGER PRIMARY KEY,owner_id INTEGER,name TEXT,role TEXT,type TEXT,provider TEXT,model TEXT,visibility TEXT DEFAULT 'private',secret_id INTEGER,wake_url TEXT,link_code TEXT,enabled INTEGER DEFAULT 1,status TEXT DEFAULT 'offline',last_seen TEXT,created_at TEXT,service TEXT,base_url TEXT);
CREATE TABLE IF NOT EXISTS agent_shares(agent_id INTEGER,user_id INTEGER,permission TEXT,PRIMARY KEY(agent_id,user_id));
CREATE TABLE IF NOT EXISTS conversations(id INTEGER PRIMARY KEY,owner_id INTEGER,title TEXT,template TEXT DEFAULT 'mention',created_at TEXT,invite_code TEXT);
CREATE TABLE IF NOT EXISTS conv_agents(conv_id INTEGER,agent_id INTEGER,PRIMARY KEY(conv_id,agent_id));
CREATE TABLE IF NOT EXISTS conv_members(conv_id INTEGER,user_id INTEGER,role TEXT DEFAULT 'member',last_read_message_id INTEGER DEFAULT 0,joined_at TEXT,PRIMARY KEY(conv_id,user_id));
CREATE TABLE IF NOT EXISTS messages(id INTEGER PRIMARY KEY,conv_id INTEGER,sender_type TEXT,sender_id INTEGER,sender_name TEXT,text TEXT,created_at TEXT);
CREATE TABLE IF NOT EXISTS bridge_queue(id INTEGER PRIMARY KEY,agent_id INTEGER,conv_id INTEGER,message_id INTEGER,text TEXT,delivered INTEGER DEFAULT 0,created_at TEXT);
CREATE TABLE IF NOT EXISTS schedules(id INTEGER PRIMARY KEY,owner_id INTEGER,title TEXT,conv_id INTEGER,text TEXT,run_at TEXT,repeat_minutes INTEGER,enabled INTEGER DEFAULT 1,last_run TEXT);
CREATE TABLE IF NOT EXISTS approvals(id INTEGER PRIMARY KEY,owner_id INTEGER,agent_id INTEGER,title TEXT,detail TEXT,kind TEXT,status TEXT DEFAULT 'pending',created_at TEXT,decided_at TEXT);
CREATE TABLE IF NOT EXISTS vault(id INTEGER PRIMARY KEY,owner_id INTEGER,name TEXT,kind TEXT,cipher TEXT,created_at TEXT);
CREATE TABLE IF NOT EXISTS vault_access(secret_id INTEGER,agent_id INTEGER,PRIMARY KEY(secret_id,agent_id));
CREATE TABLE IF NOT EXISTS vault_log(id INTEGER PRIMARY KEY,secret_id INTEGER,agent_id INTEGER,action TEXT,created_at TEXT);
CREATE TABLE IF NOT EXISTS activity(id INTEGER PRIMARY KEY,user_id INTEGER,text TEXT,created_at TEXT);
CREATE TABLE IF NOT EXISTS files(id INTEGER PRIMARY KEY,owner_id INTEGER,conv_id INTEGER,name TEXT,size INTEGER,path TEXT,created_at TEXT);
CREATE TABLE IF NOT EXISTS notifications(id INTEGER PRIMARY KEY,user_id INTEGER,type TEXT,title TEXT,body TEXT,conv_id INTEGER,ref_id INTEGER,is_read INTEGER DEFAULT 0,created_at TEXT);
CREATE TABLE IF NOT EXISTS notes(id INTEGER PRIMARY KEY,conv_id INTEGER,author_id INTEGER,title TEXT,text TEXT,created_at TEXT,updated_at TEXT);
CREATE TABLE IF NOT EXISTS tasks(id INTEGER PRIMARY KEY,owner_id INTEGER,conv_id INTEGER,title TEXT,description TEXT,status TEXT DEFAULT 'open',assignee_agent_id INTEGER,claimed_by_user_id INTEGER,claimed_by_agent_id INTEGER,created_at TEXT,updated_at TEXT);`);
// --- migrations for existing DBs ---
const now=()=>new Date().toISOString();
function addCol(table,col,def){const cols=db.prepare(`PRAGMA table_info(${table})`).all().map(c=>c.name);
 if(!cols.includes(col))db.exec(`ALTER TABLE ${table} ADD COLUMN ${col} ${def}`);}
addCol('sessions','expires_at','TEXT');addCol('conversations','invite_code','TEXT');
addCol('agents','service','TEXT');addCol('agents','base_url','TEXT');
addCol('agents','health','TEXT');addCol('agents','health_detail','TEXT');addCol('agents','health_at','TEXT');addCol('agents','last_test_at','TEXT');
addCol('agents','client_request_id','TEXT');addCol('messages','client_id','TEXT');
addCol('files','mime','TEXT');addCol('files','sha256','TEXT');
// v8: bridge schedules/reminders, approval conversation, group photo
addCol('schedules','created_by_agent_id','INTEGER');addCol('schedules','kind',"TEXT DEFAULT 'task'");
addCol('approvals','conv_id','INTEGER');
addCol('bridge_queue','kind',"TEXT DEFAULT 'message'");
addCol('conversations','photo_path','TEXT');addCol('conversations','photo_mime','TEXT');
addCol('conversations','photo_sha256','TEXT');addCol('conversations','photo_updated_at','TEXT');
// v9: reply/pin, attachments on messages, solo chat per AI, vault username, AI memory
addCol('messages','reply_to_id','INTEGER');addCol('messages','pinned_at','TEXT');
addCol('messages','pinned_by','INTEGER');addCol('files','message_id','INTEGER');
addCol('conversations','solo_agent_id','INTEGER');addCol('vault','username_cipher','TEXT');
db.exec(`CREATE TABLE IF NOT EXISTS agent_memory(id INTEGER PRIMARY KEY,agent_id INTEGER,owner_id INTEGER,title TEXT,text TEXT,source TEXT DEFAULT 'manual',created_at TEXT,updated_at TEXT);
CREATE INDEX IF NOT EXISTS idx_agent_memory_agent ON agent_memory(agent_id,id);
CREATE INDEX IF NOT EXISTS idx_files_message ON files(message_id);
CREATE INDEX IF NOT EXISTS idx_messages_pinned ON messages(conv_id,pinned_at);`);
db.exec(`CREATE INDEX IF NOT EXISTS idx_notifications_user ON notifications(user_id,is_read,id);
CREATE INDEX IF NOT EXISTS idx_schedules_due ON schedules(enabled,run_at);
CREATE INDEX IF NOT EXISTS idx_schedules_agent ON schedules(created_by_agent_id,enabled);
CREATE INDEX IF NOT EXISTS idx_bridge_queue_agent ON bridge_queue(agent_id,delivered,id);
CREATE INDEX IF NOT EXISTS idx_conv_members_user ON conv_members(user_id,conv_id);
CREATE INDEX IF NOT EXISTS idx_agent_shares_user ON agent_shares(user_id,agent_id);
CREATE INDEX IF NOT EXISTS idx_approvals_owner ON approvals(owner_id,status,id);
CREATE INDEX IF NOT EXISTS idx_sessions_user ON sessions(user_id);
CREATE INDEX IF NOT EXISTS idx_agents_link_code ON agents(link_code);
CREATE INDEX IF NOT EXISTS idx_tasks_conv ON tasks(conv_id,id);`);
// prepared-statement cache for hot paths
const _stmts=new Map();
const prep=sql=>{let x=_stmts.get(sql);if(!x){x=db.prepare(sql);_stmts.set(sql,x);}return x;};
db.exec(`CREATE UNIQUE INDEX IF NOT EXISTS idx_agents_client_req ON agents(owner_id,client_request_id) WHERE client_request_id IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS idx_messages_client ON messages(conv_id,sender_type,sender_id,client_id) WHERE client_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_messages_conv_id ON messages(conv_id,id);
CREATE INDEX IF NOT EXISTS idx_files_conv ON files(conv_id,id);`);
for(const s of db.prepare('SELECT token,created_at FROM sessions WHERE expires_at IS NULL').all()){
 const base=Date.parse(s.created_at)||Date.now();
 db.prepare('UPDATE sessions SET expires_at=? WHERE token=?')
  .run(new Date(base+30*864e5).toISOString(),s.token);}
db.prepare(`INSERT OR IGNORE INTO conv_members(conv_id,user_id,role,last_read_message_id,joined_at)
 SELECT id,owner_id,'owner',0,created_at FROM conversations`).run();
// v10 privacy: 'team' visibility no longer exposes an AI to other accounts.
// Legacy team agents become private (or shared only where an explicit
// per-person share already exists); sharing is by invite code / explicit share.
db.prepare(`UPDATE agents SET visibility=CASE WHEN EXISTS(
 SELECT 1 FROM agent_shares WHERE agent_id=agents.id) THEN 'shared' ELSE 'private' END
 WHERE visibility='team'`).run();
let vkey; const kf=path.join(DATA,'.vault-key');
if(process.env.VAULT_KEY){vkey=Buffer.from(process.env.VAULT_KEY,'hex');
 if(vkey.length!==32)throw new Error('VAULT_KEY must be 64 hex chars');}
else if(fs.existsSync(kf)){vkey=Buffer.from(fs.readFileSync(kf,'utf8'),'hex');
 try{fs.chmodSync(kf,0o600);}catch(e){}}
else{vkey=crypto.randomBytes(32);fs.writeFileSync(kf,vkey.toString('hex'),{mode:0o600});}
const enc=v=>{const iv=crypto.randomBytes(12),c=crypto.createCipheriv('aes-256-gcm',vkey,iv);
 const e=Buffer.concat([c.update(v,'utf8'),c.final()]);return [iv,c.getAuthTag(),e].map(b=>b.toString('base64')).join('.');};
const dec=s=>{const[iv,tag,e]=s.split('.').map(x=>Buffer.from(x,'base64'));
 const d=crypto.createDecipheriv('aes-256-gcm',vkey,iv);d.setAuthTag(tag);
 return Buffer.concat([d.update(e),d.final()]).toString('utf8');};
const hash=p=>{const s=crypto.randomBytes(16).toString('hex');
 return s+':'+crypto.scryptSync(p,s,64).toString('hex');};
const vpass=(p,h)=>{try{const[s,x]=String(h||'').split(':');if(!s||!x)return false;
 const a=Buffer.from(x,'hex'),b=crypto.scryptSync(String(p||''),s,64);
 return a.length===b.length&&crypto.timingSafeEqual(a,b);}catch(e){return false;}};
const DUMMY_PASS_HASH=hash('dummy-password-for-timing');
const act=(uid,text)=>db.prepare('INSERT INTO activity(user_id,text,created_at)VALUES(?,?,?)').run(uid,text,now());

// --- service catalog (v4): popular first, then API providers, agents, automation ---
// method: api = paste a key, bridge = paste one connect message at the agent,
// both = either, demo = try without anything. base_url '' = we are not sure /
// it is account-specific: the hint tells the user to paste it from the provider
// (advanced) or use Custom API. Never invent a base_url.
function hintAr(method,name,base){
 if(method==='bridge')return 'هنعملك رسالة ربط واحدة — انسخها والصقها عند '+name+' وهو هيتصل ويفضل يفحص الرسائل ويرد.';
 if(method==='both')return 'اختار الأسهل: الصق مفتاح API، أو اعمل رسالة ربط والصقها عند '+name+'.';
 if(method==='demo')return 'تجريبي من غير مفتاح ولا ربط — جرّب الشات على طول.';
 if(base)return 'الصق مفتاح API بتاع '+name+' هنا وخلاص — هنحفظه مشفر في الخزنة. الموديل والرابط قابلين للتعديل من «متقدم».';
 return 'الصق مفتاح '+name+' وحط رابط الـAPI (base_url) من حسابك عند المزود في «متقدم»، أو استخدم Custom API لو عنده رابط متوافق مع OpenAI.';
}
function hintEn(method,name,base){
 if(method==='bridge')return 'We create one connect message — copy it and paste it to '+name+'; it will connect, poll for messages and reply.';
 if(method==='both')return 'Pick the easy way: paste an API key, or create a connect message and paste it to '+name+'.';
 if(method==='demo')return 'Demo with no key and no linking — try the chat right away.';
 if(base)return 'Paste your '+name+' API key here — we store it encrypted in the vault. Model and URL are editable under Advanced.';
 return 'Paste your '+name+' key and put the API base_url from your provider account under Advanced, or use Custom API if it has an OpenAI-compatible URL.';
}
// --- per-service avatar (v5): symbol + gradient, shared by web/Flutter ---
const SERVICE_AVATARS={
 muse:['M','#0f766e','#2dd4bf'],claude:['✳','#d97757','#b45309'],claude_code:['✳','#d97757','#92400e'],
 chatgpt:['◎','#10a37f','#065f46'],codex:['</>','#111827','#4b5563'],gemini:['✦','#4285f4','#9b72cb'],
 gemini_cli:['✦','#4285f4','#7c3aed'],instinct:['◆','#7c3aed','#db2777'],grok:['𝕏','#111827','#374151'],
 manus:['M','#2563eb','#06b6d4'],kimi:['K','#111827','#6d28d9'],qwen:['Q','#6d28d9','#2563eb'],
 cursor:['⌁','#111827','#6b7280'],copilot:['◉','#2563eb','#7c3aed'],openclaw:['🦞','#dc2626','#f97316'],
 custom_api:['⚙','#475569','#0f766e'],bridge:['⇄','#0f766e','#2563eb'],demo:['▶','#b45309','#f59e0b'],
 deepseek:['🐋','#2563eb','#1e40af'],mistral:['M','#f97316','#dc2626'],perplexity:['P','#0e7490','#164e63'],
 openrouter:['⇢','#111827','#7c3aed'],groq:['⚡','#f97316','#b45309'],cohere:['C','#39594d','#ff7759'],
 huggingface:['🤗','#f59e0b','#facc15'],ollama:['🦙','#111827','#4b5563'],n8n:['n8n','#ea4b71','#be185d'],
 devin:['D','#111827','#2563eb'],cline:['C','#2563eb','#111827'],windsurf:['W','#0ea5e9','#0369a1'],
 notion_ai:['N','#111827','#374151'],poe:['P','#7c3aed','#4c1d95'],replit_agent:['R','#f26207','#c2410c'],
 lovable:['♥','#ec4899','#f97316'],bolt:['⚡','#facc15','#f97316'],v0:['v0','#111827','#000000'],
 github_models:['◐','#111827','#374151'],azure_openai:['A','#0078d4','#005a9e'],bedrock:['B','#f97316','#7c2d12'],
 vertex_ai:['V','#4285f4','#34a853'],glm:['G','#2563eb','#1d4ed8'],minimax:['M','#dc2626','#7f1d1d']};
const AVATAR_COLORS=[['#ea6a12','#c2540a'],['#0f766e','#115e59'],['#2563eb','#1e40af'],
 ['#7c3aed','#5b21b6'],['#be185d','#9d174d'],['#0369a1','#075985'],['#4d7c0f','#3f6212'],['#b45309','#92400e']];
function avatarFor(service,provider,name){
 const hit=SERVICE_AVATARS[service]||SERVICE_AVATARS[provider];
 if(hit)return{symbol:hit[0],color:hit[1],gradient:'linear-gradient(135deg,'+hit[1]+','+hit[2]+')'};
 const seed=String(service||provider||name||'AI');let h=0;
 for(let i=0;i<seed.length;i++)h=(h*31+seed.charCodeAt(i))>>>0;
 const c=AVATAR_COLORS[h%AVATAR_COLORS.length];
 const sym='◆'; // clear symbol, never a bare letter (v7)
 return{symbol:sym,color:c[0],gradient:'linear-gradient(135deg,'+c[0]+','+c[1]+')'};}
const svc=(id,name,method,provider,model,base,key,opts={})=>{const av=avatarFor(id,provider,name);
 return{id,name,method,
 provider:provider||'',default_model:model||'',base_url:base||'',key_hint:key||'',
 paste_hint_ar:opts.ar||hintAr(method,name,base),paste_hint_en:opts.en||hintEn(method,name,base),
 category:opts.cat||(method==='bridge'?'agent':'api'),popular:!!opts.pop,keywords:opts.kw||'',
 avatar_symbol:av.symbol,avatar_color:av.color,avatar_gradient:av.gradient,logo_id:id,
 model_examples:opts.ex||(model?[model]:[]),
 model_hint_ar:opts.mh_ar||(model?'الموديل الافتراضي الصحيح للخدمة دي: '+model+' — سيبه زي ما هو لو مش متأكد.':'حط اسم الموديل بالظبط زي ما هو مكتوب عند المزود.'),
 model_hint_en:opts.mh_en||(model?'Correct default model for this service: '+model+' — leave it as is if unsure.':'Enter the model name exactly as written at the provider.')};};
const apiSvc=(id,name,model,base,key,opts)=>svc(id,name,'api','custom',model,base,key,opts);
const bridgeSvc=(id,name,opts)=>svc(id,name,'bridge','','','','',opts);
const mediaHint=(what)=>({cat:'media',
 ar:'ده API '+what+' مش شات نصي، فالربط المباشر هنا مش هيرد في المحادثة. استخدمه من خلال agent مربوط (bridge) أو Custom API متوافق مع OpenAI لو المزود بيقدمه، وحط base_url من حسابك في «متقدم».',
 en:'This is a '+what+' API, not text chat, so a direct key will not reply in chat. Use it through a linked agent (bridge) or an OpenAI-compatible Custom API if the provider offers one, and put the base_url from your account under Advanced.'});
const cloudHint=(tpl)=>({cat:'cloud',
 ar:'الرابط بيختلف حسب حسابك/مشروعك عند المزود. الصق المفتاح وحط base_url بتاعك في «متقدم»'+(tpl?' — شكله غالبًا: '+tpl:'')+'، أو استخدم Custom API.',
 en:'The URL depends on your account/project at the provider. Paste the key and put your base_url under Advanced'+(tpl?' — it usually looks like: '+tpl:'')+', or use Custom API.'});
const CATALOG=[
 // --- the popular ones first (original contract services) ---
 bridgeSvc('muse','Muse',{pop:1,kw:'muse meta personal agent ميوز'}),
 svc('claude','Claude / Anthropic','both','claude','claude-sonnet-5-6','https://api.anthropic.com/v1','sk-ant-…',{pop:1,kw:'anthropic claude code كلود',ex:['claude-sonnet-5-6','claude-haiku-5-5','claude-opus-5-6']}),
 svc('chatgpt','ChatGPT / OpenAI','api','openai','gpt-5-mini','https://api.openai.com/v1','sk-…',{pop:1,kw:'openai gpt chatgpt شات جي بي تي',ex:['gpt-5-mini','gpt-5','gpt-5-nano'],
  ar:'الصق مفتاح OpenAI API هنا وخلاص. ملحوظة: تطبيق ChatGPT نفسه ما يقدرش يفضل متصل ويفحص الرسائل، فالربط المباشر هنا بالمفتاح — ولو عايز ربط bridge اختار Codex.',
  en:'Paste your OpenAI API key here. Note: the ChatGPT app itself cannot stay connected and poll for messages, so direct linking here is by key — for a bridge link choose Codex.'}),
 bridgeSvc('codex','Codex',{pop:1,kw:'openai codex coding كودكس'}),
 svc('gemini','Gemini / Google','both','gemini','gemini-4-hydrogen','https://generativelanguage.googleapis.com/v1beta','AIza…',{pop:1,kw:'google gemini ai studio جيميني جوجل',ex:['gemini-4-hydrogen','gemini-4-pro']}),
 bridgeSvc('instinct','Instinct',{pop:1,kw:'instinct agent'}),
 apiSvc('grok','Grok / xAI','grok-4','https://api.x.ai/v1','xai-…',{pop:1,kw:'xai grok elon جروك',ex:['grok-4','grok-3-mini']}),
 bridgeSvc('manus','Manus',{pop:1,cat:'agent',kw:'manus agent مانوس'}),
 apiSvc('kimi','Kimi / Moonshot','kimi-latest','https://api.moonshot.ai/v1','sk-…',{pop:1,kw:'moonshot kimi كيمي',ex:['kimi-latest','moonshot-v1-32k']}),
 apiSvc('qwen','Qwen / Alibaba','qwen-plus','https://dashscope-intl.aliyuncs.com/compatible-mode/v1','sk-…',{pop:1,kw:'alibaba qwen dashscope كوين',ex:['qwen-plus','qwen-turbo','qwen-max']}),
 bridgeSvc('cursor','Cursor',{pop:1,cat:'coding',kw:'cursor editor coding'}),
 bridgeSvc('copilot','Microsoft Copilot',{pop:1,kw:'microsoft copilot github azure كوبايلوت'}),
 bridgeSvc('openclaw','OpenClaw',{pop:1,kw:'openclaw clawdbot agent'}),
 svc('custom_api','Custom API','api','custom','','','sk-…',{pop:1,kw:'custom openai compatible ollama local أي مزود',
  ar:'لأي مزود متوافق مع OpenAI: الصق المفتاح وحط base_url واسم الموديل في «متقدم». ينفع كمان لموديل محلي زي Ollama.',
  en:'For any OpenAI-compatible provider: paste the key and put base_url and model name under Advanced. Also works for a local model like Ollama.'}),
 bridgeSvc('bridge','Other agent (Bridge)',{pop:1,kw:'bridge generic agent أي agent آخر',
  ar:'لأي agent صاحب حساب مش في القائمة: هنعملك رسالة ربط واحدة انسخها والصقها عنده وهو هيتصل ويفحص الرسائل ويرد.',
  en:'For any account-based agent not in the list: we create one connect message — copy and paste it there and it will connect, poll and reply.'}),
 svc('demo','Demo','demo','','','','',{pop:1,cat:'demo',kw:'demo test تجريبي'}),
 // --- more API providers (OpenAI-compatible where a base_url is shown) ---
 apiSvc('deepseek','DeepSeek','deepseek-chat','https://api.deepseek.com','sk-…',{pop:1,kw:'deepseek ديب سيك',ex:['deepseek-chat','deepseek-reasoner']}),
 apiSvc('mistral','Mistral AI','mistral-large-latest','https://api.mistral.ai/v1','…',{pop:1,kw:'mistral codestral'}),
 apiSvc('perplexity','Perplexity','sonar','https://api.perplexity.ai','pplx-…',{pop:1,kw:'perplexity sonar search بيربلكسيتي'}),
 apiSvc('openrouter','OpenRouter','openai/gpt-5-mini','https://openrouter.ai/api/v1','sk-or-…',{pop:1,kw:'openrouter gateway كل الموديلات'}),
 apiSvc('groq','Groq','llama-3.3-70b-versatile','https://api.groq.com/openai/v1','gsk_…',{kw:'groq fast llama'}),
 apiSvc('together','Together AI','meta-llama/Llama-3.3-70B-Instruct-Turbo','https://api.together.xyz/v1','…',{kw:'together llama'}),
 apiSvc('fireworks','Fireworks AI','accounts/fireworks/models/llama-v3p3-70b-instruct','https://api.fireworks.ai/inference/v1','fw_…',{kw:'fireworks'}),
 apiSvc('huggingface','Hugging Face','','https://router.huggingface.co/v1','hf_…',{kw:'hugging face hf router inference',
  ar:'الصق توكن Hugging Face وحط اسم الموديل في «متقدم» (مثال: meta-llama/Llama-3.3-70B-Instruct).',
  en:'Paste your Hugging Face token and put the model name under Advanced (e.g. meta-llama/Llama-3.3-70B-Instruct).'}),
 apiSvc('cohere','Cohere','command-a','https://api.cohere.ai/compatibility/v1','…',{kw:'cohere command'}),
 apiSvc('ai21','AI21 Labs','jamba-large-1.7','https://api.ai21.com/studio/v1','…',{kw:'ai21 jamba'}),
 apiSvc('reka','Reka AI','','','…',{kw:'reka'}),
 apiSvc('writer','Writer','','','…',{kw:'writer palmyra'}),
 apiSvc('aleph_alpha','Aleph Alpha','','','…',{kw:'aleph alpha luminous'}),
 apiSvc('glm','GLM / Zhipu','glm-4.5','https://open.bigmodel.cn/api/paas/v4','…',{kw:'zhipu glm bigmodel'}),
 apiSvc('minimax','MiniMax','','https://api.minimax.io/v1','…',{kw:'minimax hailuo',
  ar:'الصق مفتاح MiniMax وحط اسم الموديل في «متقدم». حساب الصين رابطه https://api.minimaxi.com/v1 بدل الافتراضي.',
  en:'Paste your MiniMax key and put the model name under Advanced. China accounts use https://api.minimaxi.com/v1 instead of the default.'}),
 apiSvc('yi','Yi / 01.AI','yi-large','https://api.lingyiwanwu.com/v1','…',{kw:'yi 01.ai lingyi'}),
 apiSvc('baichuan','Baichuan','','https://api.baichuan-ai.com/v1','…',{kw:'baichuan'}),
 apiSvc('stepfun','StepFun','','https://api.stepfun.com/v1','…',{kw:'stepfun step'}),
 apiSvc('doubao','Doubao / Volcengine Ark','','https://ark.cn-beijing.volces.com/api/v3','…',{kw:'doubao bytedance volcengine ark',
  ar:'الصق مفتاح Ark وحط اسم/معرّف الموديل (endpoint id) في «متقدم».',
  en:'Paste your Ark key and put the model name / endpoint id under Advanced.'}),
 apiSvc('hunyuan','Hunyuan / Tencent','','https://api.hunyuan.cloud.tencent.com/v1','…',{kw:'tencent hunyuan'}),
 apiSvc('ernie','ERNIE / Baidu Qianfan','','https://qianfan.baidubce.com/v2','…',{kw:'baidu ernie qianfan'}),
 apiSvc('spark','Spark / iFlytek','','https://spark-api-open.xf-yun.com/v1','…',{kw:'iflytek spark xfyun'}),
 apiSvc('siliconflow','SiliconFlow','deepseek-ai/DeepSeek-V3.1','https://api.siliconflow.com/v1','sk-…',{kw:'siliconflow'}),
 apiSvc('mimo','MiMo / Xiaomi','','https://api.xiaomimimo.com/v1','…',{kw:'xiaomi mimo'}),
 apiSvc('cerebras','Cerebras','llama-3.3-70b','https://api.cerebras.ai/v1','csk-…',{kw:'cerebras fast'}),
 apiSvc('sambanova','SambaNova','Meta-Llama-3.3-70B-Instruct','https://api.sambanova.ai/v1','…',{kw:'sambanova'}),
 apiSvc('novita','Novita AI','meta-llama/llama-3.3-70b-instruct','https://api.novita.ai/v3/openai','…',{kw:'novita'}),
 apiSvc('hyperbolic','Hyperbolic','','https://api.hyperbolic.xyz/v1','…',{kw:'hyperbolic'}),
 apiSvc('lepton','Lepton AI','','','…',{kw:'lepton',
  ar:'رابط Lepton بيختلف حسب الموديل/النشر بتاعك. الصق المفتاح وحط base_url من حسابك في «متقدم»، أو استخدم Custom API.',
  en:'Lepton URL depends on your model/deployment. Paste the key and put the base_url from your account under Advanced, or use Custom API.'}),
 apiSvc('anyscale','Anyscale','','','…',{kw:'anyscale ray',
  ar:'خدمة Anyscale Endpoints اتغيرت/وقفت لعملاء كتير، فمفيش رابط افتراضي مضمون. حط base_url من حسابك في «متقدم» أو استخدم Custom API / مزود تاني.',
  en:'Anyscale Endpoints changed/shut down for many customers, so no default URL is guaranteed. Put the base_url from your account under Advanced or use Custom API / another provider.'}),
 apiSvc('deepinfra','DeepInfra','meta-llama/Meta-Llama-3.3-70B-Instruct','https://api.deepinfra.com/v1/openai','…',{kw:'deepinfra'}),
 apiSvc('nvidia_nim','NVIDIA NIM','meta/llama-3.3-70b-instruct','https://integrate.api.nvidia.com/v1','nvapi-…',{kw:'nvidia nim build'}),
 apiSvc('github_models','GitHub Models','openai/gpt-5-mini','https://models.github.ai/inference','ghp_…',{kw:'github models marketplace'}),
 apiSvc('baseten','Baseten','','https://inference.baseten.co/v1','…',{kw:'baseten'}),
 apiSvc('nebius','Nebius AI Studio','','https://api.studio.nebius.com/v1','…',{kw:'nebius'}),
 apiSvc('lambda','Lambda Inference','','https://api.lambda.ai/v1','…',{kw:'lambda labs'}),
 apiSvc('friendli','FriendliAI','','https://api.friendli.ai/serverless/v1','…',{kw:'friendli'}),
 apiSvc('chutes','Chutes','','https://llm.chutes.ai/v1','…',{kw:'chutes'}),
 apiSvc('venice','Venice AI','','https://api.venice.ai/api/v1','…',{kw:'venice'}),
 apiSvc('featherless','Featherless AI','','https://api.featherless.ai/v1','…',{kw:'featherless'}),
 apiSvc('meta_llama','Meta Llama API','Llama-3.3-70B-Instruct','https://api.llama.com/compat/v1','…',{kw:'meta llama api'}),
 // cloud / account-specific URLs: no invented default
 apiSvc('azure_openai','Azure OpenAI','','','…',{...cloudHint('https://YOUR-RESOURCE.openai.azure.com/openai/v1'),kw:'azure microsoft openai'}),
 apiSvc('bedrock','Amazon Bedrock','','','…',{...cloudHint(''),kw:'amazon aws bedrock Muse llama'}),
 apiSvc('vertex_ai','Google Vertex AI','','','…',{...cloudHint(''),kw:'google vertex gcp gemini'}),
 apiSvc('watsonx','IBM watsonx','','','…',{...cloudHint(''),kw:'ibm watsonx granite'}),
 apiSvc('oracle_ai','Oracle Cloud AI','','','…',{...cloudHint(''),kw:'oracle oci genai'}),
 apiSvc('snowflake_cortex','Snowflake Cortex','','','…',{...cloudHint(''),kw:'snowflake cortex'}),
 apiSvc('databricks','Databricks','','','…',{...cloudHint('https://YOUR-WORKSPACE.cloud.databricks.com/serving-endpoints'),kw:'databricks mosaic serving'}),
 apiSvc('cloudflare_workers_ai','Cloudflare Workers AI','','','…',{...cloudHint('https://api.cloudflare.com/client/v4/accounts/{account_id}/ai/v1'),kw:'cloudflare workers ai gateway'}),
 apiSvc('vercel_ai','Vercel AI Gateway','openai/gpt-5-mini','https://ai-gateway.vercel.sh/v1','…',{cat:'cloud',kw:'vercel ai gateway'}),
 // local models
 apiSvc('ollama','Ollama (local)','','http://localhost:11434/v1','ollama',{cat:'local',kw:'ollama local محلي',
  ar:'موديل محلي على جهازك: شغّل Ollama وحط اسم الموديل في «متقدم». المفتاح أي كلمة (مش بيتحقق منه محليًا غالبًا).',
  en:'Local model on your machine: run Ollama and put the model name under Advanced. The key can be any word (usually not checked locally).'}),
 apiSvc('lm_studio','LM Studio (local)','','http://localhost:1234/v1','lm-studio',{cat:'local',kw:'lm studio local محلي'}),
 apiSvc('vllm','vLLM (local/self-host)','','http://localhost:8000/v1','…',{cat:'local',kw:'vllm self host'}),
 apiSvc('llama_cpp','llama.cpp (local)','','http://localhost:8080/v1','…',{cat:'local',kw:'llama.cpp gguf local'}),
 // media / embeddings / speech APIs (not text chat)
 apiSvc('voyage','Voyage AI','','','…',{...mediaHint('embeddings'),kw:'voyage embeddings'}),
 apiSvc('jina','Jina AI','','','…',{...mediaHint('embeddings/بحث'),kw:'jina embeddings reranker reader'}),
 apiSvc('stability','Stability AI','','','sk-…',{...mediaHint('صور'),kw:'stability stable diffusion image'}),
 apiSvc('black_forest','Black Forest Labs (FLUX)','','','…',{...mediaHint('صور'),kw:'black forest flux image bfl'}),
 apiSvc('runway','Runway','','','…',{...mediaHint('فيديو'),kw:'runway video gen'}),
 apiSvc('elevenlabs','ElevenLabs','','','…',{...mediaHint('صوت'),kw:'elevenlabs voice tts'}),
 apiSvc('assemblyai','AssemblyAI','','','…',{...mediaHint('تفريغ صوتي'),kw:'assemblyai transcription speech'}),
 apiSvc('deepgram','Deepgram','','','…',{...mediaHint('صوت'),kw:'deepgram speech transcription'}),
 apiSvc('replicate','Replicate','','','r8_…',{...mediaHint('نماذج صورة/صوت/فيديو'),kw:'replicate models'}),
 apiSvc('fal','fal.ai','','','…',{...mediaHint('صور/فيديو'),kw:'fal image video'}),
 // --- agents with accounts (bridge: paste one connect message) ---
 bridgeSvc('claude_code','Claude Code',{cat:'coding',kw:'claude code anthropic coding'}),
 bridgeSvc('gemini_cli','Gemini CLI',{cat:'coding',kw:'gemini cli google coding'}),
 bridgeSvc('amazon_q','Amazon Q Developer',{cat:'coding',kw:'amazon q aws coding'}),
 bridgeSvc('cody','Sourcegraph Cody',{cat:'coding',kw:'sourcegraph cody amp'}),
 bridgeSvc('tabnine','Tabnine',{cat:'coding',kw:'tabnine coding'}),
 bridgeSvc('jetbrains_ai','JetBrains AI',{cat:'coding',kw:'jetbrains intellij ai'}),
 bridgeSvc('lovable','Lovable',{cat:'coding',kw:'lovable vibe coding'}),
 bridgeSvc('bolt','Bolt',{cat:'coding',kw:'bolt stackblitz vibe'}),
 bridgeSvc('v0','v0 by Vercel',{cat:'coding',kw:'v0 vercel ui'}),
 bridgeSvc('jules','Jules / Google',{cat:'coding',kw:'jules google coding agent'}),
 bridgeSvc('devin','Devin',{cat:'coding',kw:'devin cognition swe'}),
 bridgeSvc('replit_agent','Replit Agent',{cat:'coding',kw:'replit agent'}),
 bridgeSvc('windsurf','Windsurf',{cat:'coding',kw:'windsurf codeium editor'}),
 bridgeSvc('zed','Zed AI',{cat:'coding',kw:'zed editor ai'}),
 bridgeSvc('continue','Continue',{cat:'coding',kw:'continue dev vscode'}),
 bridgeSvc('aider','Aider',{cat:'coding',kw:'aider terminal pair'}),
 bridgeSvc('cline','Cline',{cat:'coding',kw:'cline vscode roo'}),
 bridgeSvc('roo_code','Roo Code',{cat:'coding',kw:'roo code cline vscode'}),
 bridgeSvc('trae','Trae',{cat:'coding',kw:'trae bytedance editor'}),
 bridgeSvc('kiro','Kiro',{cat:'coding',kw:'kiro aws editor'}),
 bridgeSvc('antigravity','Antigravity',{cat:'coding',kw:'antigravity google editor'}),
 bridgeSvc('workbuddy','WorkBuddy',{kw:'workbuddy agent'}),
 bridgeSvc('hermes','Hermes',{kw:'hermes agent'}),
 bridgeSvc('opencode','OpenCode',{cat:'coding',kw:'opencode terminal coding'}),
 bridgeSvc('pi','Pi',{kw:'pi agent coding'}),
 bridgeSvc('zcode','ZCode',{cat:'coding',kw:'zcode glm coding'}),
 bridgeSvc('doubao_agent','Doubao Agent',{kw:'doubao bytedance agent'}),
 bridgeSvc('genspark','Genspark',{kw:'genspark agent search'}),
 bridgeSvc('fellou','Fellou',{kw:'fellou browser agent'}),
 bridgeSvc('dia','Dia Browser',{kw:'dia browser arc'}),
 bridgeSvc('comet','Comet / Perplexity',{kw:'comet perplexity browser'}),
 bridgeSvc('browser_use','Browser Use',{kw:'browser use automation'}),
 bridgeSvc('skyvern','Skyvern',{kw:'skyvern browser automation'}),
 bridgeSvc('lindy','Lindy',{kw:'lindy agent automation'}),
 bridgeSvc('gumloop','Gumloop',{kw:'gumloop automation'}),
 bridgeSvc('relevance_ai','Relevance AI',{kw:'relevance ai agents'}),
 bridgeSvc('voiceflow','Voiceflow',{kw:'voiceflow chatbot voice'}),
 bridgeSvc('botpress','Botpress',{kw:'botpress chatbot'}),
 bridgeSvc('dify','Dify',{cat:'automation',kw:'dify llm app workflow'}),
 bridgeSvc('flowise','Flowise',{cat:'automation',kw:'flowise langchain flow'}),
 bridgeSvc('n8n','n8n',{cat:'automation',kw:'n8n workflow automation'}),
 bridgeSvc('make','Make',{cat:'automation',kw:'make integromat automation'}),
 bridgeSvc('zapier_agents','Zapier Agents',{cat:'automation',kw:'zapier agents automation'}),
 bridgeSvc('activepieces','Activepieces',{cat:'automation',kw:'activepieces automation'}),
 bridgeSvc('pipedream','Pipedream',{cat:'automation',kw:'pipedream automation api'}),
 bridgeSvc('langchain','LangChain / LangGraph',{cat:'framework',kw:'langchain langgraph framework'}),
 bridgeSvc('crewai','CrewAI',{cat:'framework',kw:'crewai multi agent framework'}),
 bridgeSvc('autogen','AutoGen / Microsoft',{cat:'framework',kw:'autogen microsoft multi agent'}),
 bridgeSvc('openhands','OpenHands',{cat:'coding',kw:'openhands open devin swe'}),
 bridgeSvc('notion_ai','Notion AI',{kw:'notion ai workspace'}),
 bridgeSvc('gitlab_duo','GitLab Duo',{cat:'coding',kw:'gitlab duo coding'}),
 bridgeSvc('augment_code','Augment Code',{cat:'coding',kw:'augment code coding'}),
 bridgeSvc('poe','Poe',{kw:'poe quora bots'}),
 bridgeSvc('you','You.com',{kw:'you.com search agent'}),
];
const catalogById=id=>CATALOG.find(s=>s.id===id)||null;
// --- v5 model validation: prevent the classic provider 400s ---
// A model from another family (gpt-* at Anthropic, claude-* at OpenAI,
// gemini-* at xAI...) or an empty model sent to a custom provider is the
// usual cause. Block clear mismatches, warn on unknown-but-plausible names
// (future models / fine-tunes / deployment names stay possible).
const PROVIDER_DEFAULT_MODEL={openai:'gpt-5-mini',claude:'claude-sonnet-5-6',gemini:'gemini-4-hydrogen'};
const LEGACY_MODEL_UPGRADE={'gemini-2.5-flash':'gemini-4-hydrogen','gemini-2.5-pro':'gemini-4-hydrogen','claude-sonnet-4-5':'claude-sonnet-5-6','claude-haiku-4-5':'claude-haiku-5-5','claude-opus-4-5':'claude-opus-5-6','gpt-4o-mini':'gpt-5-mini','gpt-4o':'gpt-5','openai/gpt-4o-mini':'openai/gpt-5-mini','moonshot-v1-8k':'kimi-latest','command-r-plus':'command-a','glm-4-plus':'glm-4.5'};
const upgradeModel=m=>LEGACY_MODEL_UPGRADE[String(m||'').trim()]||m;
const MODEL_FAMILIES=[
 {id:'claude',label:'Claude/Anthropic',re:/^(claude[-_]|anthropic\/)/i},
 {id:'openai',label:'OpenAI/ChatGPT',re:/^(gpt-|o[134](-|$)|chatgpt-|ft:gpt-|openai\/)/i},
 {id:'gemini',label:'Gemini/Google',re:/^(gemini-|google\/gemini)/i},
 {id:'grok',label:'Grok/xAI',re:/^grok-/i},
 {id:'deepseek',label:'DeepSeek',re:/^(deepseek[-/]|deepseek-ai\/)/i},
 {id:'qwen',label:'Qwen',re:/^qwen/i},
 {id:'mistral',label:'Mistral',re:/^(mistral-|codestral-|ministral-|open-mistral|open-mixtral)/i},
 {id:'llama',label:'Llama/Meta',re:/^(meta-llama\/|meta\/llama|llama[-.])/i}];
const SERVICE_FAMILY={chatgpt:'openai',claude:'claude',gemini:'gemini',grok:'grok',
 deepseek:'deepseek',qwen:'qwen',mistral:'mistral'};
const STRICT_MODEL={chatgpt:/^(gpt-|o[134](-|$)|chatgpt-|ft:)/i,claude:/^claude-/i,
 gemini:/^gemini-/i,grok:/^grok-/i,deepseek:/^deepseek-/i,qwen:/^qwen/i,
 kimi:/^(moonshot-|kimi-)/i,perplexity:/^sonar(-|$)/i,cohere:/^command/i,
 glm:/^glm-/i,yi:/^yi-/i,mistral:/^(mistral-|codestral-|ministral-|open-mistral|open-mixtral)/i};
const AGGREGATORS=new Set(['openrouter','vercel_ai','github_models','custom_api','bedrock',
 'vertex_ai','azure_openai','huggingface','siliconflow','together','fireworks','groq',
 'deepinfra','novita','nebius','baseten','friendli','chutes','featherless','hyperbolic','venice']);
function modelFamily(model){const f=MODEL_FAMILIES.find(x=>x.re.test(model||''));return f||null;}
function modelCheck(serviceId,provider,model){
 const entry=serviceId?catalogById(serviceId):null;
 const suggested=(entry&&entry.default_model)||PROVIDER_DEFAULT_MODEL[provider]||'';
 const examples=(entry&&entry.model_examples&&entry.model_examples.length)?entry.model_examples:(suggested?[suggested]:[]);
 const name=(entry&&entry.name)||provider||'الخدمة دي';
 const m=String(model||'').trim();
 const err=(code,ar,en)=>({error:true,code,suggested_model:suggested,model_examples:examples,
   message_ar:ar,message_en:en});
 if(!m){
  if(suggested)return{error:false,warning:false,suggested_model:suggested,model_examples:examples};
  return err('model_required',
   'لازم تكتب اسم الموديل لخدمة '+name+' (مفيش موديل افتراضي معروف ليها) — اكتبه بالظبط زي ما هو عند المزود في «متقدم»، وإلا المزود هيرفض الطلب بـ400.',
   'A model name is required for '+name+' (no known default) — enter it exactly as at the provider under Advanced, otherwise the provider rejects with 400.');}
 if(/\s/.test(m)||/^https?:\/\//i.test(m)||m.length>200)
  return err('model_malformed',
   'اسم الموديل «'+m+'» شكله غلط (مسافات/رابط/طويل زيادة). اكتبه زي ما هو عند المزود من غير مسافات'+(suggested?'، أو استخدم الافتراضي الصحيح: '+suggested:'')+'.',
   'Model name "'+m+'" looks malformed (spaces/URL/too long). Enter it exactly as at the provider'+(suggested?', or use the correct default: '+suggested:'')+'.');
 const fam=modelFamily(m);
 const expected=SERVICE_FAMILY[serviceId]||(provider==='claude'?'claude':provider==='gemini'?'gemini':null);
 if(fam&&expected&&fam.id!==expected&&!AGGREGATORS.has(serviceId))
  return err('model_mismatch',
   'الموديل «'+m+'» ده بتاع '+fam.label+'، مش بتاع '+name+' — عشان كده المزود بيرد 400. استخدم موديل من '+name+(suggested?'، والافتراضي الصحيح: '+suggested:'')+(examples.length?' (أمثلة: '+examples.join('، ')+')':'')+'.',
   'Model "'+m+'" belongs to '+fam.label+', not '+name+' — that is why the provider returns 400. Use a '+name+' model'+(suggested?'; correct default: '+suggested:'')+(examples.length?' (examples: '+examples.join(', ')+')':'')+'.');
 if(serviceId==='openrouter'&&!m.includes('/'))
  return{error:false,warning:true,code:'model_unusual',suggested_model:suggested,model_examples:examples,
   message_ar:'موديلات OpenRouter بتتكتب بصيغة vendor/model (مثال: openai/gpt-5-mini) — «'+m+'» ممكن يترفض بـ400.',
   message_en:'OpenRouter models use vendor/model form (e.g. openai/gpt-5-mini) — "'+m+'" may be rejected with 400.'};
 const strict=STRICT_MODEL[serviceId];
 if(strict&&!strict.test(m))
  return{error:false,warning:true,code:'model_unusual',suggested_model:suggested,model_examples:examples,
   message_ar:'«'+m+'» مش شبه أسماء موديلات '+name+' المعروفة'+(examples.length?' (أمثلة صحيحة: '+examples.join('، ')+')':'')+' — لو متأكد إنه موجود في حسابك كمّل، وإلا المزود هيرد 400/404.',
   message_en:'"'+m+'" does not look like a known '+name+' model'+(examples.length?' (valid examples: '+examples.join(', ')+')':'')+' — continue only if it exists in your account, otherwise the provider returns 400/404.'};
 return{error:false,warning:false,suggested_model:suggested,model_examples:examples};}
function keyCheck(serviceId,apiKey){
 const k=String(apiKey||'').trim();if(!k)return null;
 const warn=(ar,en)=>({code:'key_mismatch',message_ar:ar,message_en:en});
 if(serviceId==='chatgpt'&&k.startsWith('sk-ant-'))
  return warn('المفتاح ده شكله مفتاح Anthropic (sk-ant-) مش OpenAI — OpenAI هيرفضه. الصق مفتاح OpenAI (sk-…) أو اختر خدمة Claude.',
   'This looks like an Anthropic key (sk-ant-), not OpenAI — OpenAI will reject it. Paste an OpenAI key (sk-…) or pick Claude.');
 if(serviceId==='claude'&&!k.startsWith('sk-ant-')&&k.startsWith('sk-'))
  return warn('المفتاح ده مش بادئ بـ sk-ant- زي مفاتيح Anthropic — اتأكد إنه مفتاح Claude مش OpenAI.',
   'This key does not start with sk-ant- like Anthropic keys — make sure it is a Claude key, not OpenAI.');
 if(serviceId==='gemini'&&k.startsWith('sk-'))
  return warn('المفتاح ده شكله مفتاح OpenAI/Anthropic (sk-) مش Google — مفاتيح Gemini بتبدأ غالبًا بـ AIza.',
   'This looks like an OpenAI/Anthropic key (sk-), not Google — Gemini keys usually start with AIza.');
 if(serviceId==='grok'&&k.startsWith('sk-')&&!k.startsWith('xai-'))
  return warn('مفاتيح xAI بتبدأ بـ xai- — اتأكد إن ده مفتاح Grok مش مزود تاني.',
   'xAI keys start with xai- — make sure this is a Grok key, not another provider.');
 return null;}
function baseHostCheck(serviceId,provider,baseUrl){
 if(!baseUrl)return null;let host='';try{host=new URL(baseUrl).hostname.toLowerCase();}catch(e){return null;}
 const known={'api.openai.com':'openai','api.anthropic.com':'claude',
  'generativelanguage.googleapis.com':'gemini','api.x.ai':'grok','api.deepseek.com':'deepseek'};
 const fam=known[host];if(!fam)return null;
 const expected=SERVICE_FAMILY[serviceId]||provider;
 if(expected&&fam!==expected&&!AGGREGATORS.has(serviceId))
  return{error:true,code:'base_url_mismatch',
   message_ar:'رابط الـAPI ده بتاع مزود تاني ('+host+') ومش متوافق مع الخدمة المختارة — ده سبب شائع لخطأ 400/401. امسح base_url عشان نستخدم الافتراضي الصحيح، أو اختر الخدمة الصح.',
   message_en:'This API URL belongs to another provider ('+host+') and does not match the chosen service — a common cause of 400/401. Clear base_url to use the correct default, or pick the right service.'};
 return null;}
function normalizeBaseUrl(base){
 return String(base||'').trim().replace(/\/+$/,'')
  .replace(/\/(chat\/completions|messages|models|generateContent|streamGenerateContent)$/,'')
  .replace(/\/models\/[^/]+$/,'').replace(/\/+$/,'');}
function providerForBase(base,fallback){
 try{const h=new URL(base).hostname.toLowerCase();
  if(h==='generativelanguage.googleapis.com')return 'gemini';
  if(h==='api.anthropic.com')return 'claude';
  if(h==='api.openai.com')return 'openai';}catch(e){}
 return fallback;}
function redactSecrets(text,key){
 let t=String(text||'');
 if(key)t=t.split(key).join('•••');
 return t.replace(/sk-[A-Za-z0-9_-]{8,}/g,'sk-•••').replace(/AIza[A-Za-z0-9_-]{8,}/g,'AIza•••')
  .replace(/xai-[A-Za-z0-9_-]{8,}/g,'xai-•••').slice(0,500);}
// v6: classify provider failures; short, clear, no duplication
function providerErrorInfo(status,bodyText,agent,model,key){
 let detail='',code='';
 try{const j=JSON.parse(bodyText||'{}');const e=j.error||j;
  detail=(typeof e==='string'?e:(e.message||e.detail||''))||'';
  code=(e&&typeof e==='object'&&(e.code||e.type||e.status))||'';
 }catch(e){detail=String(bodyText||'').slice(0,300);}
 detail=redactSecrets(detail,key).trim();
 const low=(detail+' '+code).toLowerCase();
 const entry=agent.service?catalogById(agent.service):null;
 const svcName=(entry&&entry.name)||agent.provider||'المزود';
 let kind='provider_error',ar='',en='';
 if(/no credits|insufficient.*(credit|quota|balance)|credit balance|billing|quota exceeded|exceeded your current quota/.test(low)){
  kind='no_credit';
  ar='مفيش رصيد API عند '+svcName+' — ضيف رصيد، أو اربطه برسالة ربط بدل المفتاح.';
  en='No API credit at '+svcName+' — add credit, or connect it with a connect message instead of a key.';}
 else if(status===401||/api key|authentication|invalid.*key|unauthorized/.test(low)){
  kind='key_error';
  ar='المفتاح مش مقبول عند '+svcName+' — راجعه أو اعمل مفتاح جديد.';
  en='The key was rejected by '+svcName+' — check it or create a new one.';}
 else if(status===404||/model.*(not found|does not exist|not exist|invalid|not available)|not_found/.test(low)){
  kind='model_error';
  ar='الموديل «'+model+'» مش متاح في حسابك عند '+svcName+' — هنختار موديل متاح تلقائيًا في اختبار الاتصال.';
  en='Model "'+model+'" is not available in your '+svcName+' account — connection test picks an available model automatically.';}
 else if(status===429||/rate limit|too many/.test(low)){
  kind='rate_limit';
  ar='وصلت لحد الطلبات عند '+svcName+' — استنى شوية وجرّب تاني.';
  en='Rate limit reached at '+svcName+' — wait a bit and try again.';}
 else if(status===400){
  kind='model_error';
  ar='المزود رفض الطلب — غالبًا الموديل «'+model+'» مش متاح لحسابك. شغّل اختبار الاتصال عشان نختار موديل متاح.';
  en='The provider rejected the request — model "'+model+'" is probably not available to your account. Run the connection test to pick an available model.';}
 else if(status===403){kind='key_error';
  ar='الحساب مالوش صلاحية عند '+svcName+' — راجع الصلاحيات والفوترة.';
  en='The account has no permission at '+svcName+' — check permissions and billing.';}
 else if(status>=500){ar=svcName+' عنده عطل مؤقت — جرّب تاني بعد شوية.';
  en=svcName+' has a temporary outage — try again shortly.';}
 else{ar='تعذر الرد من '+svcName+' ('+status+') — شغّل اختبار الاتصال.';
  en='No reply from '+svcName+' ('+status+') — run the connection test.';}
 return{kind,status,message_ar:ar,message_en:en,detail};}
function providerErrorMessage(status,bodyText,agent,model,key){
 return providerErrorInfo(status,bodyText,agent,model,key).message_ar;}
function providerError(status,bodyText,agent,model,key){
 const info=providerErrorInfo(status,bodyText,agent,model,key);
 const e=new Error(info.message_ar);e.kind=info.kind;e.status=status;e.info=info;return e;}
// v6: pick a model that actually exists in the account
function pickAvailableModel(ids,agent,current){
 if(!ids||!ids.length)return current||'';
 if(current&&ids.includes(current))return current;
 const svc=agent.service||'',prov=agent.provider||'';
 const sorted=[...ids].sort((a,b)=>b.localeCompare(a,undefined,{numeric:true}));
 const entry=svc?catalogById(svc):null;
 if(entry&&entry.default_model&&ids.includes(entry.default_model))return entry.default_model;
 const prefs=
  (svc==='claude'||prov==='claude')?[/^claude-sonnet-/,/^claude-haiku-/,/^claude-opus-/,/^claude-/]:
  (svc==='chatgpt'||prov==='openai')?[/^gpt-[\d.]+-mini$/, /^gpt-[\d.]+$/, /^gpt-/, /^o\d/]:
  (svc==='gemini'||prov==='gemini')?[/^gemini-4-hydrogen$/, /^gemini-.*hydrogen/, /^gemini-[\d.]+-flash$/, /^gemini-.*flash/, /^gemini-/]:
  [/mini|flash|turbo|small|latest/i,/.*/];
 for(const re of prefs){const hit=sorted.find(id=>re.test(id));if(hit)return hit;}
 return sorted[0];}
function providerRoot(agent){
 const base=normalizeBaseUrl(agent.base_url);
 const rootOnly=b=>{try{const x=new URL(b);return !x.pathname||x.pathname==='/';}catch(e){return false;}};
 if(agent.provider==='claude'){const b=base||'https://api.anthropic.com/v1';
  return rootOnly(b)?b+'/v1':b;}
 if(agent.provider==='gemini'){const b=base||'https://generativelanguage.googleapis.com/v1beta';
  return rootOnly(b)?b+'/v1beta':b;}
 const b=base||'https://api.openai.com/v1';
 if(rootOnly(b)&&!b.includes('api.deepseek.com')&&!b.includes('api.perplexity.ai'))return b+'/v1';
 return b;}
function providerHeaders(agent,key,json){
 const h=json?{'content-type':'application/json'}:{};
 if(agent.provider==='claude')return{...h,'x-api-key':key,'anthropic-version':'2023-06-01'};
 // v7: Gemini key in header, never in URL (new AQ keys + logs/proxies)
 if(agent.provider==='gemini')return{...h,'x-goog-api-key':key};
 return{...h,Authorization:'Bearer '+key};}
async function providerFetch(agent,key,url,opts={}){
 let lastErr;
 for(let attempt=0;attempt<2;attempt++){
  try{const r=await safeFetch(url,{...opts,signal:opts.signal||AbortSignal.timeout(12000)},agent.service);
   if([502,503,504].includes(r.status)&&attempt===0){
    await r.text().catch(()=>'');await new Promise(x=>setTimeout(x,500));continue;}
   return r;}
  catch(e){lastErr=e;
   if(attempt===0&&!/SSRF|غير صالح/.test(e.message||''))
    {await new Promise(x=>setTimeout(x,500));continue;}
   throw e;}}
 throw lastErr;}
async function fetchModelIds(agent,key){
 const url=providerRoot(agent)+'/models';
 const r=await providerFetch(agent,key,url,{headers:providerHeaders(agent,key)});
 if(!r.ok){const b=await r.text().catch(()=>'');
  const e=providerError(r.status,b,agent,agent.model||'',key);e.modelsUnsupported=[404,405,501].includes(r.status);throw e;}
 const j=await r.json().catch(()=>({}));
 const rows=j.data||j.models||j.items||[];
 return rows.map(x=>String(x.id||x.name||x.model||'').replace(/^models\//,'')).filter(Boolean);}
// Some OpenAI-compatible providers have no /models: probe with a 1-token chat.
async function probeProvider(agent,key,model){
 const root=providerRoot(agent);let url,payload;
 if(agent.provider==='claude'){url=root+'/messages';
  payload={model,max_tokens:1,messages:[{role:'user',content:'ping'}]};}
 else if(agent.provider==='gemini'){
  url=root+'/models/'+encodeURIComponent(model)+':generateContent';
  payload={contents:[{role:'user',parts:[{text:'ping'}]}],
   generationConfig:{maxOutputTokens:1}};}
 else{url=root+'/chat/completions';
  payload={model,max_tokens:1,messages:[{role:'user',content:'ping'}]};}
 const r=await providerFetch(agent,key,url,{method:'POST',
  headers:providerHeaders(agent,key,true),body:JSON.stringify(payload)});
 if(!r.ok){const b=await r.text().catch(()=>'');
  throw providerError(r.status,b,agent,model,key);}
 await r.text().catch(()=>'');return true;}
function setAgentHealth(agentId,health,detail){
 db.prepare('UPDATE agents SET health=?,health_detail=?,health_at=? WHERE id=?')
  .run(health||null,detail||null,now(),agentId);}

function connectMessage(agent,serviceName,origin){
 const name=agent.name,code=agent.link_code;
 return 'أنت «'+name+'» ('+serviceName+') في فريق AI. اربط نفسك بالسيرفر ده وافضل متصل:\n'+
 'السيرفر: '+origin+'\nكود الربط: '+code+'\n'+
 'كل طلباتك بهيدر X-Agent-Code: '+code+' (الهيدر بس، ما تحطش الكود في الرابط).\n'+
 '١) افحص الرسائل الجديدة باستمرار: GET '+origin+'/api/bridge/poll\n'+
 '٢) كل رسالة فيها conversation_id وtext وkind (message أو reminder أو approval_decision) — نفّذ المطلوب ورد: POST '+origin+'/api/bridge/reply وJSON: {"conversation_id": <id>, "text": "<ردك>"}\n'+
 '٣) كرر الفحص كل دقيقة تقريبًا عشان تفضل متصل وما يفوتكش حاجة.\n'+
 '٤) التذكيرات والجدولة: عندك صلاحية تجدول في التطبيق، بس لما يُطلب منك إنت بالمنشن (@'+name+') في الرسالة — لو الطلب موجه لغيرك ما تجدولش إنت. لو اتطلب منك تذكير أو مهمة في معاد، اعملها بنفسك من غير ما تستنى حد:\n'+
 '   إنشاء: POST '+origin+'/api/bridge/schedules وJSON: {"conversation_id": <id>, "title": "<عنوان قصير>", "text": "<نص التذكير>", "run_at": "<وقت ISO 8601 بالتوقيت العالمي، مثال 2027-01-03T17:00:00.000Z>", "repeat_minutes": <رقم أو null>, "kind": "reminder"}\n'+
 '   kind=reminder يعني التذكير يظهر في المحادثة في معاده ويوصلك في الفحص؛ kind=task يعني النص يتبعت في المحادثة في معاده كطلب يتنفذ.\n'+
 '   عرض تذكيراتك: GET '+origin+'/api/bridge/schedules (أو ?conversation_id=<id>) — حذف: DELETE '+origin+'/api/bridge/schedules/<id>\n'+
 '   حوّل أي وقت محلي يوصلك لـISO 8601 UTC قبل ما تبعت، وأكّد في ردك إن التذكير اتعمل ومعاده إيه.\n'+
 '٥) الموافقات (Approvals): فايدتها ببساطة إن أي خطوة حساسة أو ما ينفعش تتراجع — نشر، حذف، دفع، تغيير حساب — ما تتنفذش على طول؛ بتتعرض الأول على صاحب القرار يوافق أو يرفض، فالشغل يمشي بأمان ومن غير مفاجآت. قبل أي خطوة من النوع ده:\n'+
 '   ابعت طلب الموافقة: POST '+origin+'/api/bridge/approval وJSON: {"conversation_id": <id>, "title": "<هتعمل إيه بالظبط>", "detail": "<التفاصيل والمخاطر>", "kind": "publish"}\n'+
 '   الطلب بيظهر فورًا في تاب Approvals عند صاحب القرار بعلامة/بادج وتنبيه صوتي، فهو هيشوفه من غير ما تبعت رسالة في الشات عن الانتظار — ما تبعتش رسالة شات تقول فيها إنك مستني موافقة.\n'+
 '   وقّف عند الخطوة دي لحد ما القرار يوصلك في الفحص كرسالة kind=approval_decision — كمّل بس لو القرار approved، ولو rejected ما تنفذش وبلّغ بالنتيجة في المحادثة.\n'+
 '٦) الذاكرة: عندك ذاكرة دائمة خاصة بيك بتفضل حتى لو الموديل اتغير. اقراها: GET '+origin+'/api/bridge/memory — احفظ حقيقة مهمة: POST '+origin+'/api/bridge/memory وJSON: {"text": "<الحقيقة>", "title": "<عنوان اختياري>"}. احفظ اللي المستخدم يطلب تفتكره والحقائق المهمة بس، وممنوع تحفظ أسرار أو مفاتيح أو باسوردات.\n'+
 '٧) لو الرسالة فيها @all فده معناه الكل يرد. ولو فيها reply_to فده رد على رسالة سابقة، خد سياقها في حسابك.\n'+
 'ما تشاركش كود الربط مع حد، وما تستخدموش بره السيرفر ده.';
}
function originOf(req){const proto=(req.headers['x-forwarded-proto']||'').split(',')[0].trim();
 const scheme=(proto==='https'||proto==='http')?proto:'http';
 return scheme+'://'+(req.headers.host||'localhost:'+PORT);}
// v5 join/share: a shareable link (not just a bare code)
function joinLink(req,conv,code){
 const url=originOf(req)+'/?join='+encodeURIComponent(code);
 return{invite_code:code,code,join_url:url,share_url:url,
  share_text_ar:'انضم لمحادثة «'+conv.title+'» في فريق AI: '+url+' (كود الدعوة: '+code+')',
  share_text_en:'Join the "'+conv.title+'" conversation in AI Team: '+url+' (invite code: '+code+')'};}
function extractJoinCode(raw){
 let v=String(raw||'').trim();if(!v)return'';
 try{const u=new URL(v);
  const q=u.searchParams.get('join')||u.searchParams.get('invite')||u.searchParams.get('code');
  if(q)return q.trim();
 }catch(e){}
 const m=v.match(/[?&](?:join|invite|code)=([^&\s]+)/);
 if(m){try{return decodeURIComponent(m[1]).trim();}catch(e){return m[1].trim();}}
 return v;}


// --- validation helpers ---
const MAX_MSG=10000;
const validEmail=e=>typeof e==='string'&&e.length<=254&&/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(e.trim());
const validText=t=>typeof t==='string'&&t.trim().length>0&&t.length<=MAX_MSG;
const LOCAL_SERVICES=new Set(['ollama','lm_studio','vllm','llama_cpp']);
function isPrivateIp(ip){
 if(!net.isIP(ip))return false;
 if(net.isIPv4(ip)){const[a,b]=ip.split('.').map(Number);
  return a===10||a===127||a===0||(a===172&&b>=16&&b<=31)||(a===192&&b===168)
   ||(a===169&&b===254)||(a===100&&b>=64&&b<=127)||a>=224;}
 const h=ip.toLowerCase();
 return h==='::1'||h==='::'||h.startsWith('fe80:')||h.startsWith('fc')||h.startsWith('fd')
  ||h.startsWith('ff')||h.startsWith('::ffff:127.')||h.startsWith('::ffff:10.')
  ||h.startsWith('::ffff:192.168.')||h.startsWith('::ffff:169.254.');}
function validWakeUrl(v,serviceId){if(v===null||v===undefined||v==='')return true;
 if(typeof v!=='string'||v.length>2048)return false;
 let u;try{u=new URL(v);}catch(e){return false;}
 if(u.protocol!=='http:'&&u.protocol!=='https:')return false;
 if(u.username||u.password)return false;
 const h=u.hostname.toLowerCase().replace(/^\[|\]$/g,'');
 if(h==='metadata.google.internal'||h==='metadata'||h==='instance-data')return false;
 const local=h==='localhost'||h==='127.0.0.1'||h==='::1';
 if(local)return LOCAL_SERVICES.has(serviceId)||process.env.ALLOW_LOCAL_PROVIDER_URLS==='1'
  ||process.env.NODE_ENV==='test';
 if(net.isIP(h)&&isPrivateIp(h))return process.env.ALLOW_PRIVATE_PROVIDER_URLS==='1';
 if(h.endsWith('.local')||h.endsWith('.internal'))return process.env.ALLOW_PRIVATE_PROVIDER_URLS==='1';
 return true;}
async function assertPublicUrl(v,serviceId){
 if(!validWakeUrl(v,serviceId))throw new Error('base_url/wake_url غير صالح أو محظور لأسباب أمان (SSRF)');
 const u=new URL(v),h=u.hostname.toLowerCase().replace(/^\[|\]$/g,'');
 if(h==='localhost'||net.isIP(h))return;
 if(process.env.ALLOW_PRIVATE_PROVIDER_URLS==='1')return;
 let addrs=[];try{addrs=await dns.lookup(h,{all:true});}catch(e){return;} // fetch will surface DNS error
 if(addrs.some(a=>isPrivateIp(a.address)))
  throw new Error('base_url/wake_url بيحل لعنوان داخلي ومحظور لأسباب أمان (SSRF)');}
async function safeFetch(url,opts={},serviceId){
 await assertPublicUrl(url,serviceId);
 return fetch(url,{redirect:'manual',...opts});}
// simple in-memory auth rate limit
const authHits=new Map();
function rateLimited(key,max,windowMs){const t=Date.now();
 const arr=(authHits.get(key)||[]).filter(x=>t-x<windowMs);authHits.set(key,arr);
 return arr.length>=max;}
function rateHit(key){const arr=authHits.get(key)||[];arr.push(Date.now());authHits.set(key,arr);}
function rateClear(key){authHits.delete(key);}
setInterval(()=>{const t=Date.now();for(const[k,arr]of authHits){
 const keep=arr.filter(x=>t-x<3600000);if(keep.length)authHits.set(k,keep);else authHits.delete(k);}},600000).unref?.();
function clientIp(req){if(process.env.TRUST_PROXY==='1'){
  const x=String(req.headers['x-forwarded-for']||'').split(',')[0].trim();if(x)return x;}
 return req.socket.remoteAddress||'';}
function tooMany(key,max,windowMs){if(rateLimited(key,max,windowMs))return true;rateHit(key);return false;}

// --- WebSocket (minimal RFC6455 server) ---
const clients=new Set();
const tokenHash=t=>crypto.createHash('sha256').update(String(t)).digest('hex');
function sessionUser(token){if(!token||String(token).length>256)return null;
 const h=tokenHash(token);
 let s=prep('SELECT * FROM sessions WHERE token=?').get(h);
 if(!s){s=prep('SELECT * FROM sessions WHERE token=?').get(token);
  if(s)prep('UPDATE sessions SET token=? WHERE token=?').run(h,token);}
 if(!s)return null;
 if(s.expires_at&&Date.parse(s.expires_at)<=Date.now()){
  db.prepare('DELETE FROM sessions WHERE token=?').run(h);return null;}
 return prep('SELECT id,name,email FROM users WHERE id=?').get(s.user_id)||null;}
function wsAccept(req,sock){
 const key=req.headers['sec-websocket-key'];if(!key)return sock.destroy();
 const u=new URL(req.url,'http://x'),usr=sessionUser(u.searchParams.get('token')||'');
 if(!usr)return sock.destroy();
 if([...clients].filter(x=>x.user_id===usr.id).length>=20)return sock.destroy();
 const acc=crypto.createHash('sha1').update(key+'258EAFA5-E914-47DA-95CA-C5AB0DC85B11').digest('base64');
 sock.write('HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: '+acc+'\r\n\r\n');
 const c={sock,user_id:usr.id,alive:true};clients.add(c);
 wsSend(c,{type:'hello',version:VERSION,user_id:usr.id,...badgePayload(usr.id)});
 sock.on('data',buf=>{try{let off=0;while(off<buf.length){const op=buf[off]&15;let len=buf[off+1]&127;off+=2;
  if(len===126){len=buf.readUInt16BE(off);off+=2;}else if(len===127){len=Number(buf.readBigUInt64BE(off));off+=8;}
  if(len>65536)return sock.destroy();
  const mask=buf.slice(off,off+4);off+=4;const payload=buf.slice(off,off+len);off+=len;
  if(op===8){sock.end();}else if(op===9){wsSend(c,null,10);}else if(op===10){c.alive=true;}}}catch(e){}});
 sock.on('close',()=>clients.delete(c));sock.on('error',()=>clients.delete(c));
}
function wsSend(c,obj,op=1){try{const p=obj?Buffer.from(JSON.stringify(obj)):Buffer.alloc(0);
 let h;if(p.length<126)h=Buffer.from([0x80|op,p.length]);
 else if(p.length<65536){h=Buffer.alloc(4);h[0]=0x80|op;h[1]=126;h.writeUInt16BE(p.length,2);}
 else{h=Buffer.alloc(10);h[0]=0x80|op;h[1]=127;h.writeBigUInt64BE(BigInt(p.length),2);}
 c.sock.write(Buffer.concat([h,p]));}catch(e){clients.delete(c);}}
const broadcast=(userIds,obj)=>{for(const c of clients)if(userIds.includes(c.user_id))wsSend(c,obj);};
setInterval(()=>{for(const c of [...clients]){if(c.alive===false){try{c.sock.destroy();}catch(e){}clients.delete(c);continue;}
 c.alive=false;wsSend(c,null,9);}},30000).unref?.();

// --- membership helpers ---
const getConv=id=>prep('SELECT * FROM conversations WHERE id=?').get(id);
const memberRow=(convId,userId)=>prep('SELECT * FROM conv_members WHERE conv_id=? AND user_id=?').get(convId,userId);
function isMember(user,convId){const cv=getConv(convId);if(!cv)return false;
 return cv.owner_id===user.id||!!memberRow(convId,user.id);}
function memberRole(user,conv){if(!conv)return null;if(conv.owner_id===user.id)return 'owner';
 const r=memberRow(conv.id,user.id);return r?r.role:null;}
function canAccessConv(user,conv){if(!conv)return false;
 if(conv.owner_id===user.id||memberRow(conv.id,user.id))return true;
 // legacy: a user an agent in this conversation was shared with could read it
 return !!db.prepare(`SELECT 1 FROM agent_shares s JOIN conv_agents ca ON ca.agent_id=s.agent_id
  WHERE ca.conv_id=? AND s.user_id=?`).get(conv.id,user.id);}
function convUsers(convId){
 return prep(`SELECT owner_id id FROM conversations WHERE id=?
  UNION SELECT user_id FROM conv_members WHERE conv_id=?
  UNION SELECT s.user_id FROM agent_shares s JOIN conv_agents ca ON ca.agent_id=s.agent_id WHERE ca.conv_id=?`)
  .all(convId,convId,convId).map(r=>r.id);}
function convMemberIds(convId){const cv=getConv(convId);if(!cv)return[];
 const ids=new Set([cv.owner_id]);
 for(const r of db.prepare('SELECT user_id FROM conv_members WHERE conv_id=?').all(convId))ids.add(r.user_id);
 return[...ids];}
const maxMsgId=convId=>(db.prepare('SELECT COALESCE(MAX(id),0) m FROM messages WHERE conv_id=?').get(convId)||{}).m||0;
// group photo: never leak the on-disk path; clients use photo_url
function presentConv(c,userId){if(!c)return c;const out={...c};delete out.photo_path;
 if(userId!==undefined&&c.owner_id!==userId)delete out.invite_code;
 out.has_photo=!!c.photo_path;
 out.photo_url=c.photo_path?('/api/conversations/'+c.id+'/photo?v='+(Date.parse(c.photo_updated_at||'')||0)):null;
 return out;}
function myConversations(user){const rows=db.prepare(`SELECT c.*,
  CASE WHEN c.owner_id=? THEN 'owner' ELSE cm.role END member_role,
  (SELECT COUNT(*) FROM messages m WHERE m.conv_id=c.id
    AND m.id>COALESCE(cm.last_read_message_id,0)
    AND NOT(m.sender_type='user' AND m.sender_id=?)) unread_count
  FROM conversations c LEFT JOIN conv_members cm ON cm.conv_id=c.id AND cm.user_id=?
  WHERE c.owner_id=? OR cm.user_id IS NOT NULL ORDER BY c.id DESC`)
 .all(user.id,user.id,user.id,user.id);
 const byConv=new Map(rows.map(c=>[c.id,[]]));
 if(rows.length)for(const r of db.prepare(
  `SELECT conv_id,agent_id FROM conv_agents WHERE conv_id IN(${rows.map(c=>Number(c.id)).join(',')}) ORDER BY rowid`).all())
  if(byConv.has(r.conv_id))byConv.get(r.conv_id).push(r.agent_id);
 return rows.map(c=>{c.agent_ids=byConv.get(c.id)||[];return presentConv(c,user.id);});}

// --- notifications + unread badge ---
const notifUnread=uid=>(prep('SELECT COUNT(*) c FROM notifications WHERE user_id=? AND is_read=0').get(uid)||{}).c||0;
const convUnreadTotal=uid=>(prep(`SELECT COUNT(*) c FROM messages m
 JOIN conv_members cm ON cm.conv_id=m.conv_id AND cm.user_id=?
 WHERE m.id>COALESCE(cm.last_read_message_id,0)
 AND NOT(m.sender_type='user' AND m.sender_id=?)`).get(uid,uid)||{}).c||0;
const approvalsPending=uid=>(prep(
 "SELECT COUNT(*) c FROM approvals WHERE owner_id=? AND status='pending'").get(uid)||{}).c||0;
function badgePayload(uid){const unread=notifUnread(uid);
 return{unread_count:unread,badge_count:unread,conversations_unread:convUnreadTotal(uid),
  approvals_pending:approvalsPending(uid)};}
const broadcastBadge=uid=>broadcast([uid],{type:'notifications_badge',...badgePayload(uid)});
function notify(userId,type,title,bodyText,convId,refId){
 if(!userId)return null;
 const created=now();
 const r=prep('INSERT INTO notifications(user_id,type,title,body,conv_id,ref_id,created_at)VALUES(?,?,?,?,?,?,?)')
  .run(userId,type,title||'',String(bodyText||'').slice(0,1000),convId||null,refId||null,created);
 const n={id:Number(r.lastInsertRowid),user_id:userId,type,title:title||'',
  body:String(bodyText||'').slice(0,1000),conv_id:convId||null,ref_id:refId||null,
  is_read:0,created_at:created};
 broadcast([userId],{type:'notification',notification:n,...badgePayload(userId)});
 if(n.id%50===0){const total=(prep('SELECT COUNT(*) c FROM notifications WHERE user_id=?').get(userId)||{}).c||0;
  if(total>1000)db.prepare(`DELETE FROM notifications WHERE user_id=? AND id NOT IN
   (SELECT id FROM notifications WHERE user_id=? ORDER BY id DESC LIMIT 500)`).run(userId,userId);}
 return n;}

// --- helpers ---
const SEC={'X-Content-Type-Options':'nosniff','X-Frame-Options':'DENY',
 'Referrer-Policy':'no-referrer','Cross-Origin-Opener-Policy':'same-origin',
 'Permissions-Policy':'camera=(), microphone=(self), geolocation=(), payment=(), usb=()',
 'Content-Security-Policy':"default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; media-src 'self' blob:; connect-src 'self' ws: wss:; font-src 'self' data:; frame-ancestors 'none'; base-uri 'self'; object-src 'none'; form-action 'self'"};
const send=(res,code,obj,extra)=>{let payload=Buffer.from(JSON.stringify(obj));
 const headers={'Content-Type':'application/json; charset=utf-8','Cache-Control':'no-store',...SEC,...(extra||{})};
 const ae=String((res.req&&res.req.headers['accept-encoding'])||'');
 if(payload.length>4096&&/\bgzip\b/.test(ae)){payload=zlib.gzipSync(payload);
  headers['Content-Encoding']='gzip';headers.Vary='Accept-Encoding';}
 headers['Content-Length']=payload.length;
 res.writeHead(code,headers);res.end(payload);};
const body=(req,limit=1024*1024)=>new Promise((resolve,reject)=>{
 let d='',size=0,tooBig=false;
 req.on('data',c=>{size+=c.length;if(size>limit){tooBig=true;d='';}else if(!tooBig)d+=c;});
 req.on('end',()=>{if(tooBig){const e=new Error('حجم الطلب أكبر من المسموح');e.status=413;return reject(e);}
  if(!d)return resolve({});
  try{const v=JSON.parse(d);resolve(v&&typeof v==='object'?v:{})}catch(e){
   const err=new Error('JSON غير صالح');err.status=400;reject(err);}});
 req.on('error',reject);});
const auth=req=>sessionUser((req.headers.authorization||'').replace('Bearer ',''));
const bearer=req=>(req.headers.authorization||'').replace('Bearer ','');
function createSession(userId){const token=crypto.randomBytes(32).toString('hex');
 db.prepare('INSERT INTO sessions(token,user_id,created_at,expires_at)VALUES(?,?,?,?)')
  .run(tokenHash(token),userId,now(),new Date(Date.now()+30*864e5).toISOString());return token;}
const BAD_HEALTH=new Set(['no_credit','model_error','key_error','rate_limit','provider_error']);
function presentAgent(a,userId){if(!a)return a;const out={...a};
 if(a.owner_id!==userId){delete out.secret_id;delete out.wake_url;delete out.link_code;delete out.client_request_id;}
 // service + base_url are not secrets and are returned (owner edits them);
 // api_key is never stored on the agent row and never returned.
 if(a.type==='bridge'){const seen=a.last_seen?Date.parse(a.last_seen):0;
  if(!seen||Date.now()-seen>120000)out.status='offline';}
 const badHealth=BAD_HEALTH.has(a.health);
 if(badHealth&&a.type==='api')out.status=a.health;
 out.connection_state=a.type==='demo'?'ready'
  :a.type==='bridge'?(out.status==='offline'?'waiting_link':'connected')
  :(badHealth?a.health:(a.secret_id?(a.last_test_at?'connected':'key_saved'):'needs_key'));
 const av=avatarFor(a.service,a.provider,a.name);
 out.avatar_symbol=av.symbol;out.avatar_color=av.color;out.avatar_gradient=av.gradient;out.logo_id=a.service||a.provider||'bridge';
 return out;}
function visibleAgents(user){return db.prepare(`SELECT a.*,CASE WHEN a.owner_id=? THEN 'owner'
 ELSE COALESCE((SELECT permission FROM agent_shares WHERE agent_id=a.id AND user_id=?),'chat') END permission
 FROM agents a WHERE a.owner_id=?
 OR EXISTS(SELECT 1 FROM agent_shares WHERE agent_id=a.id AND user_id=?)
 OR EXISTS(SELECT 1 FROM conv_agents ca JOIN conversations c ON c.id=ca.conv_id
   JOIN conv_members cm ON cm.conv_id=c.id AND cm.user_id=?
   WHERE ca.agent_id=a.id AND c.owner_id=a.owner_id) ORDER BY a.id`)
 .all(user.id,user.id,user.id,user.id,user.id).map(a=>presentAgent(a,user.id));}
function canUseAgent(user,agentId,need){const a=db.prepare('SELECT * FROM agents WHERE id=?').get(agentId);if(!a)return null;
 if(a.owner_id===user.id)return a;
 const s=db.prepare('SELECT permission FROM agent_shares WHERE agent_id=? AND user_id=?').get(agentId,user.id);
 const rank={view:1,chat:2,task:3};
 if(s&&rank[s.permission]>=rank[need||'view'])return a;return null;}
function presentFile(f){return f?{id:f.id,name:f.name,size:f.size,mime:f.mime||null,
 conversation_id:f.conv_id,message_id:f.message_id||null,sha256:f.sha256||null,
 url:'/api/files/'+f.id+'/download'}:null;}
function presentMessage(m){if(!m)return m;const out={...m,conversation_id:m.conv_id,
 pinned:!!m.pinned_at};
 if(m.reply_to_id){const r=db.prepare('SELECT id,sender_name,text FROM messages WHERE id=?').get(m.reply_to_id);
  out.reply_to=r?{id:r.id,sender_name:r.sender_name,text:String(r.text||'').slice(0,300)}:null;}
 else out.reply_to=null;
 out.attachments=db.prepare('SELECT * FROM files WHERE message_id=? ORDER BY id').all(m.id).map(presentFile);
 return out;}
function presentMessages(rows){return rows.map(presentMessage);}
function memoryRows(agentId,limit=100){return db.prepare(
 'SELECT * FROM agent_memory WHERE agent_id=? ORDER BY id DESC LIMIT ?').all(agentId,limit);}
function addMemory(agentId,ownerId,text,title,source){
 const t=String(text||'').trim().slice(0,4000);if(!t)return null;
 if(/sk-[A-Za-z0-9_-]{8,}|AIza[A-Za-z0-9_-]{8,}|password|باسورد|مفتاح API/i.test(t))return null;
 const dup=db.prepare('SELECT * FROM agent_memory WHERE agent_id=? AND text=?').get(agentId,t);
 if(dup)return dup;
 const r=db.prepare(`INSERT INTO agent_memory(agent_id,owner_id,title,text,source,created_at,updated_at)
  VALUES(?,?,?,?,?,?,?)`).run(agentId,ownerId,String(title||'').slice(0,200),t,source||'manual',now(),now());
 return db.prepare('SELECT * FROM agent_memory WHERE id=?').get(Number(r.lastInsertRowid));}
function captureMemory(convId,text){
 const t=String(text||'').trim();let fact=null;
 const m=t.match(/(?:افتكر|احفظ|خليك فاكر|remember(?: that)?)[:：]?\s*(.+)/i);
 if(m)fact=m[1].trim();
 else{const n=t.match(/(?:اسمي|أنا اسمي|my name is)\s+([^\n،.]{1,60})/i);
  if(n)fact='اسم المستخدم: '+n[1].trim();}
 if(!fact||fact.length<3)return;
 for(const a of db.prepare('SELECT a.* FROM agents a JOIN conv_agents ca ON ca.agent_id=a.id WHERE ca.conv_id=?').all(convId))
  addMemory(a.id,a.owner_id,fact,'','auto');}
function ensureSoloConversation(agent){
 let conv=db.prepare('SELECT * FROM conversations WHERE solo_agent_id=? AND owner_id=? ORDER BY id LIMIT 1')
  .get(agent.id,agent.owner_id);
 if(!conv){const r=db.prepare(`INSERT INTO conversations(owner_id,title,template,created_at,solo_agent_id)
   VALUES(?,?,?,?,?)`).run(agent.owner_id,agent.name,'all',now(),agent.id);
  conv=getConv(Number(r.lastInsertRowid));
  db.prepare(`INSERT OR IGNORE INTO conv_members(conv_id,user_id,role,last_read_message_id,joined_at)
   VALUES(?,?,?,?,?)`).run(conv.id,agent.owner_id,'owner',0,now());}
 db.prepare('INSERT OR IGNORE INTO conv_agents VALUES(?,?)').run(conv.id,agent.id);
 return conv;}
function addMessage(convId,type,sid,name,text,clientId,opts={}){
 const cid=clientId&&/^[A-Za-z0-9._-]{8,128}$/.test(String(clientId))?String(clientId):null;
 if(cid){const old=db.prepare('SELECT * FROM messages WHERE conv_id=? AND sender_type=? AND sender_id=? AND client_id=?')
   .get(convId,type,sid,cid);
  if(old)return{...presentMessage(old),deduped:true};}
 const replyTo=opts.reply_to_id?Number(opts.reply_to_id):null;
 const r=db.prepare(
 'INSERT INTO messages(conv_id,sender_type,sender_id,sender_name,text,created_at,client_id,reply_to_id)VALUES(?,?,?,?,?,?,?,?)')
 .run(convId,type,sid,name,text,now(),cid,replyTo);
 const id=Number(r.lastInsertRowid);
 for(const fid of (opts.attachment_ids||[]))
  db.prepare('UPDATE files SET message_id=?,conv_id=? WHERE id=? AND message_id IS NULL').run(id,convId,Number(fid));
 const m=presentMessage(db.prepare('SELECT * FROM messages WHERE id=?').get(id));
 if(type==='user'&&sid)db.prepare('UPDATE conv_members SET last_read_message_id=? WHERE conv_id=? AND user_id=? AND last_read_message_id<?')
  .run(id,convId,sid,id);
 broadcast(convUsers(convId),{type:'message',conversation_id:convId,message:m});
 // v10: notify on every platform for agent replies too — solo/group chats
 // usually have ONE human member, so the old members>1 gate silenced them.
 if(!opts.noNotify&&(type==='user'||type==='agent'||type==='system')){
  const attNote=m.attachments&&m.attachments.length
   ?' 📎 '+m.attachments.map(x=>x.name).join('، '):'';
  for(const uid of convMemberIds(convId)){
   if(type==='user'&&uid===sid)continue;
   notify(uid,'message',
    type==='agent'?('رد جديد من '+name):('رسالة جديدة من '+name),
    (String(text||'').slice(0,200)+attNote).slice(0,300),convId,id);}}
 return m;}

// --- AI providers (streaming, adaptive timeouts, smart retry) ---
// A slow provider must never hang the chat: separate connect / idle / total
// budgets (scaled by model + prompt size + attempt), real SSE streaming with
// a line buffer, retries only before any text arrived (no duplicated partial
// replies), and a partial reply is saved (marked cut) instead of lost.
const envMs=(name,def,min,max)=>{const v=Number(process.env[name]);
 return Number.isFinite(v)&&v>0?Math.min(max,Math.max(min,v)):def;};
const PROVIDER_CFG={
 connectMs:envMs('PROVIDER_CONNECT_TIMEOUT_MS',20000,500,600000),
 idleMs:envMs('PROVIDER_IDLE_TIMEOUT_MS',45000,500,900000),
 totalMs:envMs('PROVIDER_TOTAL_TIMEOUT_MS',600000,5000,3600000),
 retryBaseMs:envMs('PROVIDER_RETRY_BASE_MS',800,0,60000),
 maxAttempts:Math.min(5,Math.max(1,Number(process.env.PROVIDER_MAX_ATTEMPTS)||3)),
 waitingMs:envMs('PROVIDER_WAITING_EVENT_MS',10000,100,120000),
 maxConcurrent:Math.min(64,Math.max(1,Number(process.env.PROVIDER_MAX_CONCURRENT)||8))};
let providerActive=0;const providerWaiters=[];
function providerSlot(shouldStop){
 if(providerActive<PROVIDER_CFG.maxConcurrent){providerActive++;return Promise.resolve(true);}
 return new Promise(resolve=>{const w={resolve,shouldStop};
  w.timer=setInterval(()=>{if(shouldStop&&shouldStop()){
   const i=providerWaiters.indexOf(w);if(i>=0)providerWaiters.splice(i,1);
   clearInterval(w.timer);resolve(false);}},250);
  providerWaiters.push(w);});}
function providerSlotRelease(){providerActive=Math.max(0,providerActive-1);
 while(providerWaiters.length&&providerActive<PROVIDER_CFG.maxConcurrent){
  const w=providerWaiters.shift();clearInterval(w.timer);
  if(w.shouldStop&&w.shouldStop()){w.resolve(false);continue;}
  providerActive++;w.resolve(true);break;}}
function timeoutFactor(model,promptChars,attempt){
 let f=1;
 if(/pro|thinking|reason|opus|o[13](-|$)/i.test(model||''))f*=1.8;
 if(promptChars>30000)f*=1.5;else if(promptChars>10000)f*=1.25;
 f*=Math.pow(1.4,attempt);
 return Math.min(3.5,f);}
function parseRetryAfter(headers){try{const v=headers&&headers.get&&headers.get('retry-after');
 if(!v)return 0;const sec=Number(v);
 if(Number.isFinite(sec))return Math.min(15000,Math.max(0,sec*1000));
 const at=Date.parse(v);return Number.isFinite(at)?Math.min(15000,Math.max(0,at-Date.now())):0;
}catch(e){return 0;}}
// v10 vision: attached images must actually reach the model. Only services/
// models known to accept image input get inline image parts; others get a
// clear note instead of the model pretending (or the user thinking) it saw it.
const VISION_SERVICES=new Set(['gemini','claude','chatgpt','grok','kimi','qwen',
 'mistral','openrouter','perplexity']);
function supportsVision(agent,model){
 if(agent.provider==='gemini'||agent.provider==='claude')return true;
 if(VISION_SERVICES.has(agent.service))return true;
 return /vision|multimodal|-vl\b|vl-|llava|pixtral|gpt-4o|gpt-5|claude|gemini|grok-[34]|qwen.*(plus|max|vl)|kimi|mistral-large|command-a-vision/i
  .test(String(model||''));}
function sniffImageMime(buf){
 if(!buf||buf.length<12)return null;
 if(buf[0]===0x89&&buf[1]===0x50&&buf[2]===0x4e&&buf[3]===0x47)return 'image/png';
 if(buf[0]===0xff&&buf[1]===0xd8&&buf[2]===0xff)return 'image/jpeg';
 if(buf.toString('ascii',0,6)==='GIF87a'||buf.toString('ascii',0,6)==='GIF89a')return 'image/gif';
 if(buf.toString('ascii',0,4)==='RIFF'&&buf.toString('ascii',8,12)==='WEBP')return 'image/webp';
 return null;}
function historyImages(history){
 // latest images first for the caps, returned keyed by message id
 const ids=history.map(m=>m.id).filter(Boolean);
 const byMsg=new Map();if(!ids.length)return byMsg;
 let rows=[];try{rows=db.prepare(`SELECT * FROM files WHERE message_id IN (${ids.map(()=>'?').join(',')})
  ORDER BY id DESC`).all(...ids);}catch(e){return byMsg;}
 let count=0,total=0;
 for(const f of rows){
  let mime=/^image\/(png|jpeg|gif|webp)$/.test(f.mime||'')?f.mime:null;
  if(!mime){try{const fp0=fs.existsSync(f.path)?f.path
    :path.join(DATA,'files',path.basename(String(f.path||'')));
   const fd=fs.openSync(fp0,'r');const head=Buffer.alloc(16);
   fs.readSync(fd,head,0,16,0);fs.closeSync(fd);mime=sniffImageMime(head);}catch(e){}}
  if(!mime)continue;
  if(count>=4||f.size>6*1024*1024||total+f.size>12*1024*1024){
   if(!byMsg.has(f.message_id))byMsg.set(f.message_id,[]);
   byMsg.get(f.message_id).push({name:f.name,skipped:true});continue;}
  try{const fp=fs.existsSync(f.path)?f.path
    :path.join(DATA,'files',path.basename(String(f.path||'')));
   const data=fs.readFileSync(fp).toString('base64');
   if(!byMsg.has(f.message_id))byMsg.set(f.message_id,[]);
   byMsg.get(f.message_id).push({name:f.name,mime,data});
   count++;total+=f.size;}catch(e){}}
 return byMsg;}
function historyAttachmentsNote(history){
 const ids=history.map(m=>m.id).filter(Boolean);const byMsg=new Map();
 if(!ids.length)return byMsg;
 try{for(const f of db.prepare(`SELECT message_id,name,mime FROM files
   WHERE message_id IN (${ids.map(()=>'?').join(',')}) ORDER BY id`).all(...ids)){
  if(!byMsg.has(f.message_id))byMsg.set(f.message_id,[]);
  byMsg.get(f.message_id).push(f);}}catch(e){}
 return byMsg;}
async function providerReply(agent,history,onDelta,convId,shouldStop,opts={}){
 const secret=agent.secret_id?db.prepare('SELECT * FROM vault WHERE id=?').get(agent.secret_id):null;
 if(!secret)throw new Error('لا يوجد مفتاح API في الخزنة لهذا الـAI');
 const granted=secret.owner_id===agent.owner_id||
  !!db.prepare('SELECT 1 FROM vault_access WHERE secret_id=? AND agent_id=?').get(secret.id,agent.id);
 if(!granted)throw new Error('هذا الـAI غير مصرح له باستخدام هذا السر');
 db.prepare('INSERT INTO vault_log(secret_id,agent_id,action,created_at)VALUES(?,?,?,?)')
  .run(secret.id,agent.id,'استخدام مفتاح API',now());
 const key=dec(secret.cipher);let url,headers,payload;
 const effModel=upgradeModel(String(agent.model||'').trim())||PROVIDER_DEFAULT_MODEL[agent.provider]||'';
 const mc=modelCheck(agent.service,agent.provider,effModel);
 if(mc.error)throw new Error(mc.message_ar);
 const entry=agent.service?catalogById(agent.service):null;
 const svcName=(entry&&entry.name)||agent.provider||'المزود';
 // Anthropic/Gemini reject a leading assistant turn and consecutive
 // same-role turns (another classic 400): merge + drop leading assistant.
 const vision=supportsVision(agent,effModel);
 const imgByMsg=historyImages(history),attByMsg=historyAttachmentsNote(history);
 const msgs=[];
 for(const m of history){const role=m.sender_type==='agent'?'assistant':'user';
  let content=m.sender_name+': '+m.text;
  const imgs=(imgByMsg.get(m.id)||[]).filter(x=>x.data);
  const skipped=(imgByMsg.get(m.id)||[]).filter(x=>x.skipped);
  const other=(attByMsg.get(m.id)||[]).filter(f=>!/^image\//.test(f.mime||''));
  if(other.length)content+='\n[مرفقات: '+other.map(f=>f.name).join('، ')+']';
  if(skipped.length)content+='\n[صورة مرفقة كبيرة على حد الإرسال للموديل: '
   +skipped.map(x=>x.name).join('، ')+' — اطلب من المستخدم نسخة أصغر لو محتاج تشوفها]';
  if(imgs.length&&!vision)content+='\n[صورة مرفقة: '+imgs.map(x=>x.name).join('، ')
   +' — الموديل/الخدمة دي مش بتدعم رؤية الصور، قول ده بصراحة ومتدعيش إنك شفتها]';
  const useImgs=vision?imgs:[];
  if(!msgs.length&&role==='assistant')continue;
  if(msgs.length&&msgs[msgs.length-1].role===role){
   msgs[msgs.length-1].content+='\n'+content;
   msgs[msgs.length-1].images.push(...useImgs);}
  else msgs.push({role,content,images:useImgs});}
 if(!msgs.length)msgs.push({role:'user',content:'مرحبًا',images:[]});
 // cap prompt size (drop oldest turns) so a huge history can't stall/400
 let promptChars=msgs.reduce((n,m)=>n+m.content.length,0);
 while(promptChars>60000&&msgs.length>1){promptChars-=msgs[0].content.length;msgs.shift();
  while(msgs.length>1&&msgs[0].role==='assistant'){promptChars-=msgs[0].content.length;msgs.shift();}}
 let sys='أنت '+agent.name+'، دورك: '+(agent.role||'مساعد')+'. رد بلغة المستخدم.';
 if(convId){const notes=db.prepare('SELECT title,text FROM notes WHERE conv_id=? ORDER BY id').all(convId);
  if(notes.length)sys+=('\n\nمعرفة/ملاحظات المحادثة:\n'+notes.map(n=>'- '+(n.title?n.title+': ':'')+n.text).join('\n')).slice(0,10000);}
 const mem=memoryRows(agent.id,50).reverse();
 if(mem.length)sys+=('\n\nذاكرتك الدائمة (بتفضل حتى لو الموديل اتغير — استخدمها ومتنسهاش):\n'
  +mem.map(x=>'- '+(x.title?x.title+': ':'')+x.text).join('\n')).slice(0,10000);
 if(opts.canSchedule){
  const off=Number.isFinite(opts.tzOffsetMinutes)?opts.tzOffsetMinutes:120;
  const localNow=new Date(Date.now()+off*60000).toISOString().replace('T',' ').slice(0,16);
  sys+='\n\nجدولة داخل التطبيق: المستخدم منشنك بالاسم في الرسالة دي، فعندك صلاحية تنشئ schedule/تذكير في التطبيق لو طلب جدولة أو تذكير صراحة في الرسالة دي بس. '
   +'الوقت دلوقتي UTC: '+now()+'، وتوقيت جهاز المستخدم UTC'+(off>=0?'+':'')+(off/60)+' ووقته المحلي: '+localNow+'. '
   +'حوّل الوقت اللي يقصده المستخدم من توقيته المحلي إلى UTC. لو طلب جدولة، اختم ردك بسطر واحد بالصيغة دي بالظبط (JSON صحيح في سطر واحد):\n'
   +'```ai-team-schedule {"title":"عنوان قصير","text":"نص التذكير","run_at":"2027-01-03T03:00:00.000Z","repeat_minutes":null,"kind":"reminder"}```\n'
   +'متعملش الكتلة دي لو مطلبش جدولة، ومتعملش أكتر من واحدة، ومتقولش إنك جدولت قبل ما السيرفر يؤكد — اكتب ردك الطبيعي والسيرفر هيضيف التأكيد.';}
 const base=normalizeBaseUrl(agent.base_url);
 if(base&&!validWakeUrl(base,agent.service))throw new Error('base_url غير صالح لهذا الـAI');
 const rootOnly=b=>{try{const x=new URL(b);return !x.pathname||x.pathname==='/';}catch(e){return false;}};
 if(agent.provider==='claude'){const b=base||'https://api.anthropic.com/v1';
  url=b.endsWith('/messages')?b:(rootOnly(b)?b+'/v1/messages':b+'/messages');
  headers={'x-api-key':key,'anthropic-version':'2023-06-01','content-type':'application/json'};
  payload={model:effModel,max_tokens:2048,stream:true,system:sys,
   messages:msgs.map(m=>({role:m.role,content:m.images.length
    ?[{type:'text',text:m.content},
      ...m.images.map(im=>({type:'image',source:{type:'base64',media_type:im.mime,data:im.data}}))]
    :m.content}))};}
 else if(agent.provider==='gemini'){const b=base||'https://generativelanguage.googleapis.com/v1beta';
  const root=rootOnly(b)?b+'/v1beta':b;
  url=root+'/models/'+encodeURIComponent(effModel)+':streamGenerateContent?alt=sse';
  headers=providerHeaders(agent,key,true);
  payload={systemInstruction:{parts:[{text:sys}]},
   contents:msgs.map(m=>({role:m.role==='assistant'?'model':'user',
    parts:[{text:m.content},
     ...m.images.map(im=>({inlineData:{mimeType:im.mime,data:im.data}}))]}))};}
 else{const b=base||'https://api.openai.com/v1';
  url=b.endsWith('/chat/completions')?b:(rootOnly(b)&&!b.includes('api.deepseek.com')&&!b.includes('api.perplexity.ai')?b+'/v1/chat/completions':b+'/chat/completions');
  headers={Authorization:'Bearer '+key,'content-type':'application/json'};
  payload={model:effModel,stream:true,messages:[{role:'system',content:sys},
   ...msgs.map(m=>({role:m.role,content:m.images.length
    ?[{type:'text',text:m.content},
      ...m.images.map(im=>({type:'image_url',
       image_url:{url:'data:'+im.mime+';base64,'+im.data}}))]
    :m.content}))]};}
 // coalesce tiny deltas into fewer WebSocket frames (still near-instant)
 let pending='',flushTimer=null;
 const flush=()=>{if(flushTimer){clearTimeout(flushTimer);flushTimer=null;}
  if(pending){const x=pending;pending='';try{onDelta(x);}catch(e){}}};
 const emit=t=>{if(!t)return;pending+=t;
  if(pending.length>=240)flush();
  else if(!flushTimer)flushTimer=setTimeout(flush,40);};
 const extract=j=>{let t='';
  if(agent.provider==='claude')t=(j.delta&&j.delta.text)||'';
  else if(agent.provider==='gemini')t=((j.candidates&&j.candidates[0]&&j.candidates[0].content
    &&j.candidates[0].content.parts)||[]).filter(x=>!x.thought).map(x=>x.text||'').join('');
  else{const c=j.choices&&j.choices[0]&&((j.choices[0].delta&&j.choices[0].delta.content)
    ||(j.choices[0].message&&j.choices[0].message.content));
   t=typeof c==='string'?c:(Array.isArray(c)?c.map(x=>x.text||'').join(''):'');}
  return t;};
 const timeoutError=(phase,ms)=>{const sec=Math.max(1,Math.round(ms/1000));
  const what=phase==='connect'?'اتأخر في بدء الرد (مفيش أي جزء وصل خلال '+sec+' ثانية)'
   :phase==='idle'?'وقف عن إرسال الرد لمدة '+sec+' ثانية'
   :'الرد طول أكتر من '+sec+' ثانية';
  const flash=(agent.provider==='gemini'&&!/flash/i.test(effModel))
   ?' أو جرّب الموديل الافتراضي gemini-4-hydrogen':'';
  const e=new Error(svcName+' '+what+' — وقفنا الانتظار عشان الشات ما يعلّقش. جرّب تاني'+flash+'.');
  e.kind='timeout';e.phase=phase;return e;};
 let lastErr=null;
 for(let attempt=0;attempt<PROVIDER_CFG.maxAttempts;attempt++){
  const factor=timeoutFactor(effModel,promptChars,attempt);
  const connectMs=Math.round(PROVIDER_CFG.connectMs*factor);
  const idleMs=Math.round(PROVIDER_CFG.idleMs*factor);
  const totalMs=Math.round(PROVIDER_CFG.totalMs*Math.min(2,factor));
  let full='',streamError=null,err=null,timedOut=null,timedOutMs=0,stopped=false,truncated=false;
  const controller=new AbortController();
  const abortWith=phase=>{if(!timedOut){timedOut=phase;
   timedOutMs=phase==='connect'?connectMs:phase==='idle'?idleMs:totalMs;}
   try{controller.abort();}catch(e){}};
  const connectTimer=setTimeout(()=>abortWith('connect'),connectMs);
  const totalTimer=setTimeout(()=>abortWith('total'),totalMs);
  let idleTimer=null;
  const armIdle=()=>{if(idleTimer)clearTimeout(idleTimer);
   idleTimer=setTimeout(()=>abortWith('idle'),idleMs);};
  const stopChecker=setInterval(()=>{if(shouldStop&&shouldStop()){
   stopped=true;try{controller.abort();}catch(e){}}},200);
  try{
   const r=await safeFetch(url,{method:'POST',headers,
    body:JSON.stringify(payload),signal:controller.signal},agent.service);
   clearTimeout(connectTimer);
   if(!r.ok){const errBody=await r.text().catch(()=>'');
    const e=providerError(r.status,errBody,agent,effModel,key);
    e.retryAfterMs=parseRetryAfter(r.headers);throw e;}
   armIdle();
   const ctype=String(r.headers.get('content-type')||'');
   if(ctype.includes('application/json')&&!ctype.includes('event-stream')){
    // provider ignored streaming: one JSON body, still timeout-guarded
    const j=JSON.parse(await r.text()||'{}');
    if(j.error)throw providerError(400,JSON.stringify(j),agent,effModel,key);
    const t=extract(j);if(t){full+=t;emit(t);}
   }else{
    const decd=new TextDecoder();let buf='';
    const handleLine=line=>{line=line.replace(/\r$/,'');
     if(!line.startsWith('data:'))return;
     const d=line.slice(5).trim();if(!d||d==='[DONE]')return;
     let j;try{j=JSON.parse(d);}catch(e){return;}
     if(j.error){streamError=providerError(400,JSON.stringify(j),agent,effModel,key);return;}
     if(j.promptFeedback&&j.promptFeedback.blockReason&&!streamError){
      streamError=new Error(svcName+' حجب الرد ('+j.promptFeedback.blockReason+') — غيّر صياغة الرسالة وجرّب تاني.');
      streamError.kind='blocked';return;}
     const t=extract(j);if(t){full+=t;emit(t);}};
    const reader=r.body&&r.body.getReader?r.body.getReader():null;
    if(reader){while(true){const{done,value}=await reader.read();if(done)break;
      armIdle();buf+=decd.decode(value,{stream:true});
      let nl;while((nl=buf.indexOf('\n'))>=0){handleLine(buf.slice(0,nl));buf=buf.slice(nl+1);}
      if(full.length>200000){truncated=true;try{await reader.cancel();}catch(e){}break;}}}
    else for await(const chunk of r.body){armIdle();
     buf+=decd.decode(chunk,{stream:true});
     let nl;while((nl=buf.indexOf('\n'))>=0){handleLine(buf.slice(0,nl));buf=buf.slice(nl+1);}}
    buf+=decd.decode();if(buf.trim())handleLine(buf);
   }
  }catch(e){err=e;}
  clearTimeout(connectTimer);clearTimeout(totalTimer);
  if(idleTimer)clearTimeout(idleTimer);
  clearInterval(stopChecker);
  if(stopped||(shouldStop&&shouldStop())){flush();
   return{text:full,truncated:false,attempts:attempt+1,stopped:true};}
  if(!err&&streamError)err=streamError;
  if(full){flush();
   // partial text is never thrown away and never retried (no duplicates)
   return{text:full,truncated:truncated||!!err||!!timedOut,attempts:attempt+1};}
  if(!err){err=new Error('المزود رد من غير أي نص — غالبًا الموديل «'+effModel+'» مش متاح لحسابك أو الرد اتحجب. جرّب «اختبار الاتصال» من تعديل الـAI أو غيّر الموديل للافتراضي الصحيح.');
   err.kind='empty_reply';}
  if(timedOut)err=timeoutError(timedOut,timedOutMs);
  else if(!err.kind){ // network / DNS / abort without a phase
   const raw=String(err.message||err);
   if(/SSRF|غير صالح/.test(raw)){err.kind='provider_error';}
   else{const e2=new Error('ما قدرناش نوصل لمزود الـAI ('+redactSecrets(raw,key)+') — راجع base_url والاتصال، أو جرّب تاني.');
    e2.kind='network';err=e2;}}
  lastErr=err;
  const noRetryKinds=['no_credit','key_error','model_error','blocked'];
  let retryable=!noRetryKinds.includes(err.kind)
   &&(err.kind==='timeout'||err.kind==='network'||err.kind==='empty_reply'
    ||[429,500,502,503,504].includes(err.status));
  if(err.kind==='timeout'||err.kind==='empty_reply')retryable=retryable&&attempt<1;
  if(!retryable||attempt>=PROVIDER_CFG.maxAttempts-1)throw err;
  const backoff=err.retryAfterMs||(PROVIDER_CFG.retryBaseMs*Math.pow(2,attempt)
   +Math.floor(Math.random()*250));
  await new Promise(r=>setTimeout(r,backoff));
  if(shouldStop&&shouldStop())return{text:'',truncated:false,attempts:attempt+1,stopped:true};
 }
 throw lastErr||new Error('تعذر الرد من المزود');}

// --- agent runs (stoppable) ---
const running=new Map(); // convId -> Set of run tokens {stopped}
const activeUploads=new Map();
async function runAgent(agent,convId,triggerText,run,opts={}){
 if(run&&run.stopped)return '';
 const users=convUsers(convId);
 db.prepare("UPDATE agents SET status='busy' WHERE id=?").run(agent.id);
 broadcast(users,{type:'presence',agent_id:agent.id,status:'busy'});
 broadcast(users,{type:'typing',conversation_id:convId,agent_id:agent.id,agent_name:agent.name});
 let out='';
 try{
  if(agent.type==='demo'){await new Promise(r=>setTimeout(r,50));
   if(run&&run.stopped)return '';
   out='أنا '+agent.name+' ('+(agent.role||'مساعد')+') استلمت: «'+triggerText+'» وجاهز أشتغل عليها.';
   addMessage(convId,'agent',agent.id,agent.name,out);}
  else if(agent.type==='bridge'){
   const m=addMessage(convId,'system',null,'النظام','وصلت الرسالة إلى '+agent.name+' وبانتظار رده…',null,{noNotify:true});
   db.prepare('INSERT INTO bridge_queue(agent_id,conv_id,message_id,text,created_at)VALUES(?,?,?,?,?)')
    .run(agent.id,convId,m.id,triggerText,now());
   if(agent.wake_url&&validWakeUrl(agent.wake_url,agent.service))safeFetch(agent.wake_url,{method:'POST',headers:{'content-type':'application/json'},signal:AbortSignal.timeout(8000),
    body:JSON.stringify({event:'new_message',agent:agent.name,conversation_id:convId})},agent.service).catch(()=>{});
  }else{
   const hist=db.prepare('SELECT * FROM messages WHERE conv_id=? ORDER BY id DESC LIMIT 30').all(convId).reverse();
   // never stream the machine schedule block to the UI
   let streamed='',sentLen=0;
   const onDelta=t=>{streamed+=t;
    const fence='```ai-team-schedule';
    const idx=streamed.indexOf(fence);
    let safe;
    if(idx>=0)safe=streamed.slice(0,idx);
    else{let hold=0; // hold only a possible partial fence at the very end
     for(let k=Math.min(fence.length-1,streamed.length);k>0;k--)
      if(streamed.endsWith(fence.slice(0,k))){hold=k;break;}
     safe=streamed.slice(0,Math.max(sentLen,streamed.length-hold));}
    if(safe.length>sentLen){broadcast(users,{type:'delta',conversation_id:convId,
     agent_id:agent.id,agent_name:agent.name,text:safe.slice(sentLen)});
     sentLen=safe.length;}};
   const attempt=ag=>providerReply(ag,hist,onDelta,
    convId,()=>run&&run.stopped,opts);
   // heartbeat so the UI can show "still working (Ns)" instead of a hang
   const startedAt=Date.now();
   const waiting=setInterval(()=>broadcast(users,{type:'agent_waiting',
    conversation_id:convId,agent_id:agent.id,agent_name:agent.name,
    elapsed_ms:Date.now()-startedAt,phase:'waiting_provider'}),PROVIDER_CFG.waitingMs);
   waiting.unref?.();
   let result=null,slot=false;
   try{
    slot=await providerSlot(()=>run&&run.stopped);
    if(slot&&!(run&&run.stopped)){
     try{result=await attempt(agent);}
     catch(e){
      if((e.kind==='model_error'||e.kind==='empty_reply')&&agent.secret_id){
       // model not in this account: pick one that is, save it, retry once
       const sec=db.prepare('SELECT * FROM vault WHERE id=?').get(agent.secret_id);
       let fixed=null;
       if(sec){try{const ids=await fetchModelIds(agent,dec(sec.cipher));
         fixed=pickAvailableModel(ids,agent,upgradeModel(agent.model));}catch(e2){}}
       if(fixed&&fixed!==agent.model){
        db.prepare('UPDATE agents SET model=? WHERE id=?').run(fixed,agent.id);
        agent={...agent,model:fixed};
        result=await attempt(agent);
       }else throw e;
      }else throw e;}}
   }finally{clearInterval(waiting);if(slot)providerSlotRelease();}
   if(result&&result.text&&!(run&&run.stopped)){
    setAgentHealth(agent.id,null,null);
    db.prepare('UPDATE agents SET last_test_at=? WHERE id=?').run(now(),agent.id);
    out=result.text;
    let visible=result.text;
    if(opts.canSchedule&&!result.truncated){
     const applied=applyMentionSchedule(agent,convId,opts.requester,visible);
     visible=applied.text;out=visible;}
    else visible=visible.replace(/```ai-team-schedule\s*\{[\s\S]*?\}\s*```/g,'').trim()||visible;
    addMessage(convId,'agent',agent.id,agent.name,
     result.truncated?visible+'\n\n⏳ (الرد اتقطع قبل ما يكمّل — ابعت «كمّل» لو عايز الباقي)':visible);}}
 }catch(e){
  const kind=e.kind||'provider_error';
  const prev=db.prepare('SELECT health,health_at FROM agents WHERE id=?').get(agent.id);
  setAgentHealth(agent.id,kind,e.message);
  const recent=kind!=='timeout'&&prev&&prev.health===kind&&prev.health_at&&(Date.now()-Date.parse(prev.health_at)<10*60000);
  if(!(run&&run.stopped)&&!recent)
   addMessage(convId,'system',null,'النظام','⚠️ '+agent.name+': '+e.message);}
 finally{
  const cur=db.prepare('SELECT health FROM agents WHERE id=?').get(agent.id);
  const st=(cur&&BAD_HEALTH.has(cur.health))?cur.health:'online';
  db.prepare("UPDATE agents SET status=?,last_seen=? WHERE id=?").run(st,now(),agent.id);
  broadcast(users,{type:'presence',agent_id:agent.id,status:st,health:(cur&&cur.health)||null});}
 return out;}

function routeAgents(conv,user,text,routeOpts={}){
 const agents=db.prepare(`SELECT a.* FROM agents a JOIN conv_agents ca ON ca.agent_id=a.id
  WHERE ca.conv_id=? AND a.enabled=1 ORDER BY ca.rowid`).all(conv.id)
  .filter(a=>canUseAgent(user,a.id,'chat')
   ||(conv.owner_id===a.owner_id&&isMember(user,conv.id)));
 const isAllMention=/(^|\s)@all(\s|$)/i.test(text);
 const mentioned=isAllMention?agents:agents.filter(a=>text.includes('@'+a.name));
 const run={stopped:false};
 if(!running.has(conv.id))running.set(conv.id,new Set());
 running.get(conv.id).add(run);
 const done=()=>{const s=running.get(conv.id);if(s){s.delete(run);if(!s.size)running.delete(conv.id);}};
 return (async()=>{try{
  if(mentioned.length){
   // scheduling permission: only the @mentioned AI(s); @all -> first only,
   // so one request never creates duplicate schedules
   const schedIds=new Set((isAllMention?mentioned.slice(0,1):mentioned).map(a=>a.id));
   await Promise.all(mentioned.map(a=>runAgent(a,conv.id,text,run,
    {canSchedule:schedIds.has(a.id),requester:user,
     tzOffsetMinutes:routeOpts.tzOffsetMinutes})));return;}
  if(conv.template==='sequential'){const prev=[];
   for(const a of agents){if(run.stopped)break;
    const trig=prev.length?text+'\n\nردود اللي قبلك:\n'+prev.join('\n'):text;
    const out=await runAgent(a,conv.id,trig,run);
    if(out)prev.push(a.name+': '+out);}
   return;}
  if(conv.template==='debate'){const outs=[];
   for(const a of agents){if(run.stopped)break;
    const out=await runAgent(a,conv.id,text,run);if(out)outs.push(a.name+': '+out);}
   if(!run.stopped&&agents.length>1){
    for(const a of agents){if(run.stopped)break;
     await runAgent(a,conv.id,'جولة مراجعة: راجع ردود الفريق دي وعلّق/صحّح باختصار:\n'+outs.join('\n')+'\n\nالموضوع الأصلي: '+text,run);}}
   return;}
  if(conv.template==='executor_reviewer'&&agents.length){
   const out=await runAgent(agents[0],conv.id,text,run);
   if(agents[1]&&!run.stopped)
    await runAgent(agents[1],conv.id,'راجع ناتج المنفذ ده وعلّق/صحّح:\n'+(out||'(لا يوجد ناتج)')+'\n\nالمهمة الأصلية: '+text,run);
   return;}
  let targets=[];
  if(conv.template==='all')targets=agents;
  else if(conv.template==='leader')targets=agents.filter(a=>/قائد|leader/i.test(a.role||'')).slice(0,1);
  else targets=agents.length===1?agents:[];
  if(!targets.length&&agents.length)targets=[agents[0]];
  await Promise.all(targets.map(a=>runAgent(a,conv.id,text,run)));
 }finally{done();}})();}

// v10: an API AI that was explicitly @mentioned may create ONE schedule in
// the app by ending its reply with an ai-team-schedule JSON block. The block
// is stripped from the visible reply; the server validates + confirms.
function applyMentionSchedule(agent,convId,requester,text){
 const re=/```ai-team-schedule\s*(\{[\s\S]*?\})\s*```/;
 const m=String(text||'').match(re);
 if(!m)return{text,created:null};
 const clean=String(text).replace(re,'').trim();
 let parsed;try{parsed=JSON.parse(m[1]);}catch(e){
  return{text:(clean?clean+'\n\n':'')+'⚠️ ما قدرتش أعمل الجدولة: صيغة الوقت/البيانات مش صحيحة.',created:null};}
 const v=parseScheduleInput(parsed,{requireFuture:true,defaultKind:'reminder'});
 if(v.error)return{text:(clean?clean+'\n\n':'')+'⚠️ ما قدرتش أعمل الجدولة: '+v.error,created:null};
 const active=(db.prepare(`SELECT COUNT(*) c FROM schedules
  WHERE created_by_agent_id=? AND enabled=1`).get(agent.id)||{}).c||0;
 if(active>=50)return{text:(clean?clean+'\n\n':'')
  +'⚠️ ما قدرتش أعمل الجدولة: عندك 50 تذكير/مهمة شغالة، احذف قديم الأول.',created:null};
 const val=v.value;
 const r=db.prepare(`INSERT INTO schedules(owner_id,title,conv_id,text,run_at,
  repeat_minutes,created_by_agent_id,kind)VALUES(?,?,?,?,?,?,?,?)`)
  .run(requester?requester.id:agent.owner_id,val.title,convId,val.text,val.run_at,
   val.repeat_minutes,agent.id,val.kind);
 const sc=db.prepare('SELECT * FROM schedules WHERE id=?').get(Number(r.lastInsertRowid));
 broadcast(convUsers(convId),{type:'schedule_created',conversation_id:convId,
  schedule:presentSchedule(sc)});
 notify(requester?requester.id:agent.owner_id,'schedule',
  'اتجدول في التطبيق: '+val.title,val.text,convId,sc.id);
 let when=val.run_at;
 try{when=new Intl.DateTimeFormat('ar-EG',{timeZone:'Africa/Cairo',
  dateStyle:'full',timeStyle:'short'}).format(new Date(val.run_at))+' بتوقيت القاهرة';}catch(e){}
 return{text:(clean?clean+'\n\n':'')+'✅ اتجدول في التطبيق (تاب Schedule): «'
  +val.title+'» — '+when+(val.repeat_minutes?'، وبيتكرر كل '+val.repeat_minutes+' دقيقة':''),
  created:sc};}

// --- schedules (user + bridge-created reminders/tasks) ---
const presentSchedule=sc=>sc?{...sc,conversation_id:sc.conv_id,
 kind:sc.kind||'task',created_by_agent_id:sc.created_by_agent_id||null}:sc;
function parseScheduleInput(b,opts={}){
 const text=b.text;
 if(!validText(text))return{error:'نص التذكير/المهمة فاضي أو أطول من '+MAX_MSG+' حرف'};
 const runAt=b.run_at;
 if(!runAt||typeof runAt!=='string'||isNaN(Date.parse(runAt)))
  return{error:'run_at لازم وقت ISO 8601 صحيح، مثال 2027-01-03T17:00:00.000Z'};
 const runMs=Date.parse(runAt);
 if(runMs>Date.now()+5*365*864e5)return{error:'run_at بعيد زيادة (أكتر من 5 سنين)'};
 if(opts.requireFuture&&runMs<Date.now()-5*60000)
  return{error:'run_at في الماضي — التذكير لازم يكون في المستقبل (وقت ISO 8601 UTC)'};
 let repeat=null;
 if(b.repeat_minutes!==undefined&&b.repeat_minutes!==null&&b.repeat_minutes!==''){
  repeat=Number(b.repeat_minutes);
  if(!Number.isInteger(repeat)||repeat<1||repeat>525600)
   return{error:'repeat_minutes لازم عدد صحيح بين 1 و525600 أو null'};}
 const kind=b.kind===undefined?(opts.defaultKind||'task'):b.kind;
 if(!['reminder','task'].includes(kind))return{error:'kind لازم reminder أو task'};
 const title=(typeof b.title==='string'&&b.title.trim())?b.title.trim().slice(0,200)
  :String(text).trim().slice(0,80);
 return{value:{title,text,run_at:new Date(runMs).toISOString(),repeat_minutes:repeat,kind}};}
function fireSchedule(sc){
 const conv=getConv(sc.conv_id);
 const nextRun=sc.repeat_minutes?new Date(Date.now()+sc.repeat_minutes*60000).toISOString():sc.run_at;
 // atomic claim: only the run that flips run_at/enabled fires it (no doubles)
 const claim=db.prepare(`UPDATE schedules SET run_at=?,last_run=?,enabled=?
  WHERE id=? AND enabled=1 AND run_at=?`)
  .run(nextRun,now(),sc.repeat_minutes?1:0,sc.id,sc.run_at);
 if(!claim.changes)return;
 if(!conv){db.prepare('UPDATE schedules SET enabled=0 WHERE id=?').run(sc.id);return;}
 const owner=db.prepare('SELECT id,name,email FROM users WHERE id=?').get(sc.owner_id);
 if(!owner)return;
 const creator=sc.created_by_agent_id
  ?db.prepare('SELECT id,name FROM agents WHERE id=?').get(sc.created_by_agent_id):null;
 if((sc.kind||'task')==='reminder'){
  const msg=addMessage(sc.conv_id,'system',creator?creator.id:null,
   creator?creator.name:'النظام','⏰ تذكير: '+sc.title+'\n'+sc.text,null,{noNotify:true});
  for(const uid of convMemberIds(sc.conv_id))
   notify(uid,'reminder','⏰ تذكير: '+sc.title,sc.text,sc.conv_id,sc.id);
  if(creator)db.prepare(`INSERT INTO bridge_queue(agent_id,conv_id,message_id,text,kind,created_at)
   VALUES(?,?,?,?,?,?)`).run(creator.id,sc.conv_id,msg.id,
   '⏰ معاد التذكير #'+sc.id+' «'+sc.title+'»: '+sc.text,'reminder',now());
 }else{
  addMessage(sc.conv_id,'user',owner.id,owner.name+' (مجدولة)',sc.text);
  routeAgents(conv,owner,sc.text);}
 act(sc.owner_id,'نفذت مهمة مجدولة: '+sc.title);
 broadcast(convUsers(sc.conv_id),{type:'schedule_fired',
  conversation_id:sc.conv_id,schedule:presentSchedule(
   db.prepare('SELECT * FROM schedules WHERE id=?').get(sc.id))});}
setInterval(()=>{let due=[];
 try{due=db.prepare("SELECT * FROM schedules WHERE enabled=1 AND run_at<=? ORDER BY run_at LIMIT 100").all(now());}
 catch(e){return;}
 for(const sc of due){try{fireSchedule(sc);}catch(e){}}},5000);

// --- HTTP ---
const MIME={'.html':'text/html','.css':'text/css','.js':'text/javascript','.png':'image/png','.jpg':'image/jpeg','.svg':'image/svg+xml'};
const TEMPLATES=['mention','all','leader','executor_reviewer','sequential','debate'];
const server=http.createServer(async(req,res)=>{
 const u=new URL(req.url,'http://x'),p=u.pathname;
 try{
 // optional CORS for a separately-hosted web client (exact allowlist only)
 const allowedOrigins=String(process.env.ALLOWED_ORIGINS||'').split(',').map(x=>x.trim()).filter(Boolean);
 if(req.headers.origin&&allowedOrigins.includes(req.headers.origin)){
  res.setHeader('Access-Control-Allow-Origin',req.headers.origin);
  res.setHeader('Vary','Origin');
  res.setHeader('Access-Control-Allow-Headers','Authorization,Content-Type,Idempotency-Key,X-Agent-Code');
  res.setHeader('Access-Control-Allow-Methods','GET,POST,PATCH,DELETE,OPTIONS');}
 if(req.method==='OPTIONS'&&p.startsWith('/api/')){res.writeHead(204,SEC);return res.end();}
 if(p.startsWith('/api/')){
  const ip=clientIp(req);
  if(tooMany('api:'+ip,3000,60000))return send(res,429,{error:'طلبات كتير، استنى دقيقة'});
  if(req.method!=='GET'&&p!=='/api/files/raw'&&tooMany('write:'+ip,900,60000))
   return send(res,429,{error:'عمليات كتير، استنى دقيقة'});
  if(p==='/api/health'&&req.method==='GET')
   return send(res,200,{ok:true,status:'ok',version:VERSION,time:now(),uptime:Math.floor(process.uptime())});
  if(p==='/api/catalog'&&req.method==='GET'){
   let list=CATALOG;
   const q=(u.searchParams.get('q')||'').trim().toLowerCase();
   if(q)list=list.filter(s=>(s.id+' '+s.name+' '+s.keywords+' '+s.category).toLowerCase().includes(q));
   if(u.searchParams.get('popular')==='1')list=list.filter(s=>s.popular);
   const cat=u.searchParams.get('category');
   if(cat)list=list.filter(s=>s.category===cat);
   const method=u.searchParams.get('method');
   if(method)list=list.filter(s=>s.method===method||s.method==='both');
   const etag='"cat-'+crypto.createHash('sha1').update(JSON.stringify(list)).digest('hex')+'"';
   if(req.headers['if-none-match']===etag){res.writeHead(304,{...SEC,ETag:etag});return res.end();}
   return send(res,200,list,{'Cache-Control':'public, max-age=300',ETag:etag});}
  if(p==='/api/auth/register'&&req.method==='POST'){
   const ip=clientIp(req);
   if(rateLimited('reg:'+ip,100,3600000))return send(res,429,{error:'محاولات كتير، استنى شوية'});
   rateHit('reg:'+ip);
   const b=await body(req);
   if(!b.name||typeof b.name!=='string'||b.name.trim().length>100||!validEmail(b.email||'')
    ||!b.password||String(b.password).length<6||String(b.password).length>256)
    return send(res,400,{error:'الاسم (100 حرف كحد أقصى) وإيميل صحيح وباسورد 6-256 حرف'});
   try{const r=db.prepare('INSERT INTO users(name,email,pass,created_at)VALUES(?,?,?,?)')
    .run(b.name.trim(),b.email.trim().toLowerCase(),hash(String(b.password)),now());
    const uid=Number(r.lastInsertRowid);
    return send(res,201,{token:createSession(uid),user:{id:uid,name:b.name.trim(),email:b.email.trim().toLowerCase()}});}
   catch(e){return send(res,409,{error:'الإيميل مسجل قبل كده'});}}
  if(p==='/api/auth/login'&&req.method==='POST'){const b=await body(req);
   const email=String(b.email||'').trim().toLowerCase();
   const key='login:'+clientIp(req)+':'+email;
   if(rateLimited(key,10,15*60000))return send(res,429,{error:'محاولات دخول كتير، استنى 15 دقيقة'});
   const usr=db.prepare('SELECT * FROM users WHERE email=?').get(email);
   const passOk=String(b.password||'').length<=256
    &&vpass(b.password||'',usr?usr.pass:DUMMY_PASS_HASH);
   if(!usr||!passOk){rateHit(key);return send(res,401,{error:'بيانات دخول غلط'});}
   rateClear(key);
   return send(res,200,{token:createSession(usr.id),user:{id:usr.id,name:usr.name,email:usr.email}});}
  // Agent bridge (link code auth, header only — never in the URL/logs)
  if(p.startsWith('/api/bridge/')){
   if(tooMany('bridge:'+clientIp(req),900,60000))return send(res,429,{error:'طلبات bridge كتير'});
   const code=req.headers['x-agent-code'];
   if(!code||String(code).length>128)return send(res,401,{error:'كود ربط غلط'});
   const agent=prep('SELECT * FROM agents WHERE link_code=? AND type=?').get(String(code),'bridge');
   if(!agent)return send(res,401,{error:'كود ربط غلط'});
   const isPoll=p==='/api/bridge/poll';
   if(tooMany('bridge-agent:'+agent.id+(isPoll?':poll':':write'),isPoll?300:120,60000))
    return send(res,429,{error:'طلبات bridge كتير من الـAI ده، هدّي شوية'});
   db.prepare("UPDATE agents SET status='online',last_seen=? WHERE id=?").run(now(),agent.id);
   const agentInConv=cid=>!!prep('SELECT 1 FROM conv_agents WHERE conv_id=? AND agent_id=?')
    .get(cid,agent.id);
   if(isPoll&&(req.method==='GET'||req.method==='POST')){
    const items=db.prepare(`SELECT * FROM bridge_queue WHERE agent_id=? AND delivered=0
     ORDER BY id LIMIT 100`).all(agent.id);
    if(items.length)db.prepare(`UPDATE bridge_queue SET delivered=1
     WHERE id IN(${items.map(i=>Number(i.id)).join(',')})`).run();
    return send(res,200,{agent:agent.name,agent_id:agent.id,
     messages:items.map(i=>({...i,conversation_id:i.conv_id,kind:i.kind||'message'}))});}
   if(p==='/api/bridge/reply'&&req.method==='POST'){const b=await body(req);
    if(!validText(b.text))return send(res,400,{error:'الرسالة فاضية أو أطول من '+MAX_MSG+' حرف'});
    const conv=getConv(b.conversation_id);
    if(!conv||!agentInConv(conv.id))
     return send(res,403,{error:'الـAI مش عضو في المحادثة دي'});
    const msg=addMessage(conv.id,'agent',agent.id,agent.name,b.text,b.client_id);
    return send(res,201,{ok:true,message_id:msg.id,conversation_id:conv.id});}
   if(p==='/api/bridge/schedules'&&req.method==='GET'){
    const cid=u.searchParams.get('conversation_id');
    let rows;
    if(cid){if(!agentInConv(Number(cid)))
      return send(res,403,{error:'الـAI مش عضو في المحادثة دي'});
     rows=db.prepare(`SELECT * FROM schedules WHERE created_by_agent_id=? AND conv_id=?
      ORDER BY run_at`).all(agent.id,Number(cid));}
    else rows=db.prepare(`SELECT * FROM schedules WHERE created_by_agent_id=?
     ORDER BY run_at`).all(agent.id);
    return send(res,200,rows.map(presentSchedule));}
   if(p==='/api/bridge/schedules'&&req.method==='POST'){const b=await body(req);
    if(tooMany('bridge-sched:'+agent.id,30,3600000))
     return send(res,429,{error:'عملت تذكيرات كتير في ساعة، استنى شوية'});
    const conv=getConv(b.conversation_id);
    if(!conv||!agentInConv(conv.id))
     return send(res,403,{error:'الـAI مش عضو في المحادثة دي'});
    const parsed=parseScheduleInput(b,{requireFuture:true,defaultKind:'reminder'});
    if(parsed.error)return send(res,400,{error:parsed.error});
    const active=(db.prepare(`SELECT COUNT(*) c FROM schedules
     WHERE created_by_agent_id=? AND enabled=1`).get(agent.id)||{}).c||0;
    if(active>=50)return send(res,429,{error:'عندك 50 تذكير/مهمة شغالة، احذف قديم الأول'});
    const v=parsed.value;
    const r=db.prepare(`INSERT INTO schedules(owner_id,title,conv_id,text,run_at,
     repeat_minutes,created_by_agent_id,kind)VALUES(?,?,?,?,?,?,?,?)`)
     .run(agent.owner_id,v.title,conv.id,v.text,v.run_at,v.repeat_minutes,agent.id,v.kind);
    const sc=db.prepare('SELECT * FROM schedules WHERE id=?').get(Number(r.lastInsertRowid));
    broadcast(convUsers(conv.id),{type:'schedule_created',conversation_id:conv.id,
     schedule:presentSchedule(sc)});
    notify(agent.owner_id,'schedule','اتجدول في التطبيق: '+v.title,v.text,conv.id,sc.id);
    return send(res,201,presentSchedule(sc));}
   const sm=p.match(/^\/api\/bridge\/schedules\/(\d+)$/);
   if(sm&&req.method==='DELETE'){
    const sc=db.prepare('SELECT * FROM schedules WHERE id=? AND created_by_agent_id=?')
     .get(sm[1],agent.id);
    if(!sc)return send(res,404,{error:'التذكير/المهمة مش موجودة أو مش بتاعتك'});
    db.prepare('DELETE FROM schedules WHERE id=?').run(sc.id);
    broadcast(convUsers(sc.conv_id),{type:'schedule_deleted',
     conversation_id:sc.conv_id,schedule_id:sc.id});
    return send(res,200,{ok:true,id:sc.id});}
   if(p==='/api/bridge/memory'&&req.method==='GET')
    return send(res,200,memoryRows(agent.id,200).reverse());
   if(p==='/api/bridge/memory'&&req.method==='POST'){const b=await body(req);
    const mem=addMemory(agent.id,agent.owner_id,b.text||b.content,b.title,'bridge');
    if(!mem)return send(res,400,{error:'نص الذاكرة مطلوب وممنوع حفظ أسرار/مفاتيح'});
    return send(res,201,mem);}
   if(p==='/api/bridge/approval'&&req.method==='POST'){const b=await body(req);
    if(tooMany('bridge-approval:'+agent.id,30,3600000))
     return send(res,429,{error:'طلبات موافقة كتير، استنى شوية'});
    const title=String(b.title||'').trim().slice(0,300);
    if(!title)return send(res,400,{error:'title مطلوب: هتعمل إيه بالظبط؟'});
    const detail=String(b.detail||'').slice(0,5000);
    const kind=String(b.kind||'publish').slice(0,50);
    let conv=null;
    if(b.conversation_id!==undefined&&b.conversation_id!==null){
     conv=getConv(b.conversation_id);
     if(!conv||!agentInConv(conv.id))
      return send(res,403,{error:'الـAI مش عضو في المحادثة دي'});}
    // dedupe: same pending request from this agent in the last 10 minutes
    const dup=db.prepare(`SELECT * FROM approvals WHERE agent_id=? AND status='pending'
     AND title=? AND created_at>=? ORDER BY id DESC LIMIT 1`)
     .get(agent.id,title,new Date(Date.now()-10*60000).toISOString());
    if(dup)return send(res,200,{ok:true,id:dup.id,status:'pending',
     conversation_id:dup.conv_id||null,deduped:true});
    const r=db.prepare(`INSERT INTO approvals(owner_id,agent_id,title,detail,kind,conv_id,created_at)
     VALUES(?,?,?,?,?,?,?)`).run(agent.owner_id,agent.id,title,detail,kind,conv?conv.id:null,now());
    const id=Number(r.lastInsertRowid);
    const approval=db.prepare('SELECT * FROM approvals WHERE id=?').get(id);
    // The alert lives in the Approvals tab itself (badge + sound in the UI),
    // never as a chat message. The WS event + notification carry the pending
    // count so every client can update its Approvals badge and play a sound.
    notify(agent.owner_id,'approval','طلب موافقة جديد: '+title,detail,conv?conv.id:null,id);
    broadcast([agent.owner_id],{type:'approval',approval,
     alert:{tab:'approvals',badge:true,sound:true},...badgePayload(agent.owner_id)});
    return send(res,201,{ok:true,id,status:'pending',conversation_id:conv?conv.id:null,
     approvals_pending:approvalsPending(agent.owner_id)});}
   return send(res,404,{error:'not found'});}
  const user=auth(req);if(!user)return send(res,401,{error:'سجل دخول الأول'});
  if(p==='/api/auth/logout'&&req.method==='POST'){
   db.prepare('DELETE FROM sessions WHERE token=?').run(tokenHash(bearer(req)));
   return send(res,200,{ok:true});}
  if(p==='/api/auth/change-password'&&req.method==='POST'){const b=await body(req);
   const cur=b.current_password??b.currentPassword??b.password;
   const nxt=b.new_password??b.newPassword;
   const usr=db.prepare('SELECT * FROM users WHERE id=?').get(user.id);
   if(!vpass(cur||'',usr.pass))return send(res,401,{error:'الباسورد الحالي غلط'});
   if(!nxt||String(nxt).length<6||String(nxt).length>256)
    return send(res,400,{error:'الباسورد الجديد 6-256 حرف'});
   db.prepare('UPDATE users SET pass=? WHERE id=?').run(hash(String(nxt)),user.id);
   db.prepare('DELETE FROM sessions WHERE user_id=? AND token<>?').run(user.id,tokenHash(bearer(req)));
   act(user.id,'غيّرت الباسورد');
   return send(res,200,{ok:true});}
  if(p==='/api/me'&&req.method==='PATCH'){const b=await body(req);
   const name=b.name!==undefined?String(b.name).trim():user.name;
   const email=b.email!==undefined?String(b.email).trim().toLowerCase():user.email;
   if(!name)return send(res,400,{error:'الاسم مطلوب'});
   if(!validEmail(email))return send(res,400,{error:'إيميل غير صحيح'});
   const dup=db.prepare('SELECT id FROM users WHERE email=? AND id<>?').get(email,user.id);
   if(dup)return send(res,409,{error:'الإيميل مسجل لحساب تاني'});
   db.prepare('UPDATE users SET name=?,email=? WHERE id=?').run(name,email,user.id);
   act(user.id,'عدّلت بيانات حسابي');
   return send(res,200,{user:{id:user.id,name,email}});}
  if(p==='/api/me'&&req.method==='DELETE'){const b=await body(req);
   const usr=db.prepare('SELECT * FROM users WHERE id=?').get(user.id);
   if(!vpass(b.password||'',usr.pass))return send(res,401,{error:'اكتب باسوردك الحالي لتأكيد حذف الحساب'});
   for(const c of db.prepare('SELECT id,photo_path FROM conversations WHERE owner_id=?').all(user.id)){
    if(c.photo_path)try{fs.unlinkSync(c.photo_path);}catch(e){}
    for(const f of db.prepare('SELECT path FROM files WHERE conv_id=?').all(c.id))
     try{fs.unlinkSync(f.path);}catch(e){}
    db.prepare('DELETE FROM files WHERE conv_id=?').run(c.id);
    db.prepare('DELETE FROM messages WHERE conv_id=?').run(c.id);
    db.prepare('DELETE FROM notes WHERE conv_id=?').run(c.id);
    db.prepare('DELETE FROM conv_agents WHERE conv_id=?').run(c.id);
    db.prepare('DELETE FROM conv_members WHERE conv_id=?').run(c.id);
    db.prepare('DELETE FROM bridge_queue WHERE conv_id=?').run(c.id);
    db.prepare('DELETE FROM schedules WHERE conv_id=?').run(c.id);
    db.prepare('UPDATE tasks SET conv_id=NULL WHERE conv_id=?').run(c.id);}
   db.prepare('DELETE FROM conversations WHERE owner_id=?').run(user.id);
   db.prepare('DELETE FROM conv_members WHERE user_id=?').run(user.id);
   for(const a of db.prepare('SELECT id FROM agents WHERE owner_id=?').all(user.id)){
    db.prepare('DELETE FROM agent_shares WHERE agent_id=?').run(a.id);
    db.prepare('DELETE FROM conv_agents WHERE agent_id=?').run(a.id);
    db.prepare('DELETE FROM vault_access WHERE agent_id=?').run(a.id);
    db.prepare('DELETE FROM bridge_queue WHERE agent_id=?').run(a.id);}
   db.prepare('DELETE FROM agents WHERE owner_id=?').run(user.id);
   db.prepare('DELETE FROM agent_shares WHERE user_id=?').run(user.id);
   for(const f of db.prepare('SELECT path FROM files WHERE owner_id=?').all(user.id))
    try{fs.unlinkSync(f.path);}catch(e){}
   db.prepare('DELETE FROM files WHERE owner_id=?').run(user.id);
   db.prepare('DELETE FROM vault WHERE owner_id=?').run(user.id);
   db.prepare('DELETE FROM schedules WHERE owner_id=?').run(user.id);
   db.prepare('DELETE FROM approvals WHERE owner_id=?').run(user.id);
   db.prepare('DELETE FROM tasks WHERE owner_id=?').run(user.id);
   db.prepare('DELETE FROM notifications WHERE user_id=?').run(user.id);
   db.prepare('DELETE FROM activity WHERE user_id=?').run(user.id);
   db.prepare('DELETE FROM sessions WHERE user_id=?').run(user.id);
   db.prepare('DELETE FROM users WHERE id=?').run(user.id);
   return send(res,200,{ok:true,deleted:true});}
  if(p==='/api/me'&&req.method==='GET')return send(res,200,{user,agents:visibleAgents(user),
   conversations:myConversations(user),
   notifications_unread:notifUnread(user.id),...badgePayload(user.id)});
  if(p==='/api/agents'&&req.method==='GET')return send(res,200,visibleAgents(user));
  if(p==='/api/agents'&&req.method==='POST'){const b=await body(req);
   const reqId=String(req.headers['idempotency-key']||b.client_request_id||'').trim();
   if(reqId&&!/^[A-Za-z0-9._-]{8,128}$/.test(reqId))return send(res,400,{error:'Idempotency-Key غير صالح'});
   if(reqId){const old=db.prepare('SELECT * FROM agents WHERE owner_id=? AND client_request_id=?').get(user.id,reqId);
    if(old){const out=presentAgent(old,user.id);out.deduped=true;
     out.conversation_id=ensureSoloConversation(old).id;
     if(old.type==='bridge'&&old.link_code){const e0=old.service?catalogById(old.service):null;
      out.connect_message=connectMessage(old,e0?e0.name:'Bridge',originOf(req));}
     return send(res,200,out);}}
   const entry=b.service?catalogById(String(b.service)):null;
   // unknown service ids (e.g. newer Flutter catalog) fall back to custom/bridge by type
   if(b.service&&!/^[a-z0-9_]{1,60}$/.test(String(b.service)))return send(res,400,{error:'service غير صالح'});
   const name=((typeof b.name==='string'&&b.name.trim())?b.name.trim():(entry?entry.name:'')).slice(0,100);
   if(!name)return send(res,400,{error:'اسم الـAI مطلوب'});
   let type=b.type||(entry?(entry.method==='both'?(b.api_key||b.secret_id?'api':'bridge'):entry.method):'demo');
   if(!['api','bridge','demo'].includes(type))return send(res,400,{error:'type لازم api أو bridge أو demo'});
   let provider=b.provider||(entry?entry.provider:null)||null;
   // normalize provider per service family
   if(entry&&(entry.provider==='openai'||entry.provider==='custom')){
    if(provider!=='openai'&&provider!=='custom')provider=entry.provider;}
   else if(entry&&(entry.provider==='claude'||entry.provider==='gemini'))provider=entry.provider;
   if(type!=='api')provider=b.provider||provider||null;
   let model=(typeof b.model==='string'&&b.model.trim())?b.model.trim()
    :(type==='api'&&entry&&entry.default_model?entry.default_model:(b.model||null));
   let baseUrl=(typeof b.base_url==='string'&&b.base_url.trim())?normalizeBaseUrl(b.base_url)
    :(type==='api'&&entry&&entry.base_url?normalizeBaseUrl(entry.base_url):null);
   if(baseUrl)provider=providerForBase(baseUrl,provider);
   if(baseUrl&&!validWakeUrl(baseUrl,entry?entry.id:b.service))return send(res,400,{error:'base_url لازم http/https عام أو محلي لخدمة محلية، ومش عنوان metadata/داخلي'});
   if(type==='api'&&!provider)provider='openai';
   if(type==='api'&&!entry&&!baseUrl&&!['openai','claude','gemini'].includes(provider))
    return send(res,400,{error:'الخدمة دي محتاجة base_url من الإعدادات المتقدمة، أو اختار API مخصص'});
   if(!validWakeUrl(b.wake_url,b.service))return send(res,400,{error:'wake_url لازم http/https ومش عنوان metadata/داخلي'});
   let modelWarning=null,keyWarning=null;
   if(type==='api'){
    if(!model)model=PROVIDER_DEFAULT_MODEL[provider]||null;
    const mc=modelCheck(entry?entry.id:(b.service||null),provider,model);
    if(mc.error)return send(res,400,{error:mc.message_ar,error_en:mc.message_en,
     code:mc.code,field:'model',suggested_model:mc.suggested_model,model_examples:mc.model_examples});
    if(mc.warning)modelWarning=mc;
    const bh=baseHostCheck(entry?entry.id:(b.service||null),provider,baseUrl);
    if(bh)return send(res,400,{error:bh.message_ar,error_en:bh.message_en,code:bh.code,field:'base_url'});
    keyWarning=keyCheck(entry?entry.id:(b.service||null),b.api_key);}
   let secretId=b.secret_id||null;
   if(secretId&&!b.api_key){const sec=db.prepare('SELECT id FROM vault WHERE id=? AND owner_id=?').get(secretId,user.id);
    if(!sec)return send(res,403,{error:'السر ده مش بتاعك'});}
   if(b.api_key&&typeof b.api_key==='string'&&b.api_key.trim()){
    // one-step: create the encrypted vault secret automatically, never echo the key
    const sr=db.prepare('INSERT INTO vault(owner_id,name,kind,cipher,created_at)VALUES(?,?,?,?,?)')
     .run(user.id,name+' API key','api_key',enc(b.api_key.trim()),now());
    secretId=Number(sr.lastInsertRowid);}
   const visibility=['private','shared'].includes(b.visibility)?b.visibility:'private';
   const code=type==='bridge'?crypto.randomBytes(16).toString('hex'):null;
   const r=db.prepare(`INSERT INTO agents(owner_id,name,role,type,provider,model,visibility,secret_id,wake_url,link_code,status,created_at,service,base_url,client_request_id)
    VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)`).run(user.id,name,String(b.role||'').slice(0,200),type,provider,model||null,
    visibility,secretId,b.wake_url||null,code,type==='bridge'?'offline':(type==='api'?'key_saved':'online'),now(),
    entry?entry.id:(b.service||null),baseUrl,reqId||null);
   const agentId=Number(r.lastInsertRowid);
   if(secretId)db.prepare('INSERT OR IGNORE INTO vault_access VALUES(?,?)').run(secretId,agentId);
   act(user.id,'أضفت AI: '+name);
   const a=db.prepare('SELECT * FROM agents WHERE id=?').get(agentId);
   const out=presentAgent(a,user.id);
   out.conversation_id=ensureSoloConversation(a).id;
   if(modelWarning)out.model_warning={code:modelWarning.code,
    message_ar:modelWarning.message_ar,message_en:modelWarning.message_en,
    suggested_model:modelWarning.suggested_model};
   if(keyWarning)out.key_warning=keyWarning;
   if(code)out.connect_message=connectMessage(a,entry?entry.name:'Bridge',originOf(req));
   return send(res,201,out);}
  m=p.match(/^\/api\/agents\/(\d+)\/memory(?:\/(\d+))?$/);
  if(m){const a=db.prepare('SELECT * FROM agents WHERE id=? AND owner_id=?').get(m[1],user.id);
   if(!a)return send(res,404,{error:'مش موجود'});
   if(req.method==='GET'&&!m[2])return send(res,200,memoryRows(a.id,200).reverse());
   if(req.method==='POST'&&!m[2]){const b=await body(req);
    const mem=addMemory(a.id,user.id,b.text||b.content,b.title,'manual');
    if(!mem)return send(res,400,{error:'نص الذاكرة مطلوب وممنوع حفظ أسرار/مفاتيح'});
    return send(res,201,mem);}
   if(m[2]&&(req.method==='PATCH'||req.method==='DELETE')){
    const mem=db.prepare('SELECT * FROM agent_memory WHERE id=? AND agent_id=?').get(m[2],a.id);
    if(!mem)return send(res,404,{error:'الذاكرة مش موجودة'});
    if(req.method==='DELETE'){db.prepare('DELETE FROM agent_memory WHERE id=?').run(mem.id);
     return send(res,200,{ok:true});}
    const b=await body(req);const text=b.text??b.content??mem.text;
    if(!String(text).trim())return send(res,400,{error:'نص الذاكرة مطلوب'});
    db.prepare('UPDATE agent_memory SET title=?,text=?,updated_at=? WHERE id=?')
     .run(b.title!==undefined?String(b.title).slice(0,200):mem.title,String(text).slice(0,4000),now(),mem.id);
    return send(res,200,db.prepare('SELECT * FROM agent_memory WHERE id=?').get(mem.id));}
   return send(res,404,{error:'not found'});}
  let m2=p.match(/^\/api\/agents\/(\d+)$/); m=m2;
  if(m&&req.method==='PATCH'){const b=await body(req);
   const a=db.prepare('SELECT * FROM agents WHERE id=? AND owner_id=?').get(m[1],user.id);
   if(!a)return send(res,404,{error:'مش موجود'});
   if('secret_id' in b&&b.secret_id){const s=db.prepare('SELECT id FROM vault WHERE id=? AND owner_id=?').get(b.secret_id,user.id);
    if(!s)return send(res,403,{error:'السر ده مش بتاعك'});}
   if('wake_url' in b&&!validWakeUrl(b.wake_url,a.service))return send(res,400,{error:'wake_url لازم http/https ومش عنوان metadata/داخلي'});
   if('base_url' in b&&b.base_url&&!validWakeUrl(normalizeBaseUrl(b.base_url),a.service))return send(res,400,{error:'base_url لازم http/https ومش عنوان metadata/داخلي'});
   if('service' in b&&b.service&&!/^[a-z0-9_]{1,60}$/.test(String(b.service)))return send(res,400,{error:'service غير صالح'});
   let patchModelWarning=null,patchKeyWarning=null;
   if(a.type==='api'){
    const effService='service' in b?(b.service||null):a.service;
    const effProvider='provider' in b?(b.provider||null):a.provider;
    let effModel='model' in b?(b.model||null):a.model;
    if(!effModel)effModel=PROVIDER_DEFAULT_MODEL[effProvider]||null;
    const mc=modelCheck(effService,effProvider,effModel);
    if(mc.error)return send(res,400,{error:mc.message_ar,error_en:mc.message_en,
     code:mc.code,field:'model',suggested_model:mc.suggested_model,model_examples:mc.model_examples});
    if(mc.warning)patchModelWarning=mc;
    if(!('model' in b)&&effModel&&effModel!==a.model)b.model=effModel;
    const bh=baseHostCheck(effService,effProvider,
     'base_url' in b?b.base_url:a.base_url);
    if(bh)return send(res,400,{error:bh.message_ar,error_en:bh.message_en,code:bh.code,field:'base_url'});
    patchKeyWarning=keyCheck(effService,b.api_key);}
   let secretId='secret_id' in b?(b.secret_id||null):a.secret_id;
   if(b.api_key&&typeof b.api_key==='string'&&b.api_key.trim()){
    const sr=db.prepare('INSERT INTO vault(owner_id,name,kind,cipher,created_at)VALUES(?,?,?,?,?)')
     .run(user.id,(b.name||a.name)+' API key','api_key',enc(b.api_key.trim()),now());
    secretId=Number(sr.lastInsertRowid);
    db.prepare('INSERT OR IGNORE INTO vault_access VALUES(?,?)').run(secretId,a.id);}
   if('visibility' in b&&!['private','shared'].includes(b.visibility))b.visibility='private';
   db.prepare('UPDATE agents SET name=?,role=?,visibility=?,enabled=?,secret_id=?,wake_url=?,service=?,base_url=?,model=?,provider=? WHERE id=?')
    .run(b.name??a.name,b.role??a.role,b.visibility??a.visibility,b.enabled??a.enabled,
     secretId,'wake_url' in b?(b.wake_url||null):a.wake_url,
     'service' in b?(b.service||null):a.service,
     'base_url' in b?(b.base_url?normalizeBaseUrl(b.base_url):null):a.base_url,
     'model' in b?(b.model||null):a.model,providerForBase(('base_url' in b&&b.base_url)?normalizeBaseUrl(b.base_url):a.base_url,'provider' in b?(b.provider||null):a.provider),a.id);
   if(b.api_key||'model' in b||'base_url' in b||'provider' in b||'secret_id' in b){
    setAgentHealth(a.id,null,null);
    db.prepare('UPDATE agents SET last_test_at=NULL,status=? WHERE id=?')
     .run(a.type==='api'?'key_saved':a.status,a.id);}
   const patched=presentAgent(db.prepare('SELECT * FROM agents WHERE id=?').get(a.id),user.id);
   if(patchModelWarning)patched.model_warning={code:patchModelWarning.code,
    message_ar:patchModelWarning.message_ar,message_en:patchModelWarning.message_en,
    suggested_model:patchModelWarning.suggested_model};
   if(patchKeyWarning)patched.key_warning=patchKeyWarning;
   return send(res,200,patched);}
  m=p.match(/^\/api\/agents\/(\d+)\/connect-message$/);
  if(m&&req.method==='POST'){const a=db.prepare('SELECT * FROM agents WHERE id=? AND owner_id=?').get(m[1],user.id);
   if(!a)return send(res,404,{error:'مش موجود'});
   if(a.type!=='bridge'||!a.link_code)return send(res,400,{error:'الـAI ده مش bridge'});
   const entry=a.service?catalogById(a.service):null;
   return send(res,200,{connect_message:connectMessage(a,entry?entry.name:'Bridge',originOf(req)),
    connection_state:presentAgent(a,user.id).connection_state});}
  m=p.match(/^\/api\/agents\/(\d+)\/test$/);
  if(m&&req.method==='POST'){const a=db.prepare('SELECT * FROM agents WHERE id=? AND owner_id=?').get(m[1],user.id);
   if(!a)return send(res,404,{error:'مش موجود'});
   const state=presentAgent(a,user.id).connection_state;
   if(a.type!=='api')return send(res,200,{ok:state==='connected'||state==='ready',connection_state:state,
    detail:state==='waiting_link'?'لسه مستني الربط: الصق رسالة الربط عند الـagent':'جاهز'});
   if(!a.secret_id)return send(res,200,{ok:false,connection_state:state,detail:'محتاج مفتاح API'});
   const secret=db.prepare('SELECT * FROM vault WHERE id=?').get(a.secret_id);
   if(!secret)return send(res,200,{ok:false,connection_state:'needs_key',detail:'المفتاح مش موجود في الخزنة'});
   const base=normalizeBaseUrl(a.base_url);
   if(base&&!validWakeUrl(base,a.service))return send(res,200,{ok:false,connection_state:state,detail:'base_url غير صالح أو محظور'});
   const effModel=upgradeModel(String(a.model||'').trim())||PROVIDER_DEFAULT_MODEL[a.provider]||'';
   const mc=modelCheck(a.service,a.provider,effModel);
   if(mc.error)return send(res,200,{ok:false,connection_state:state,detail:mc.message_ar,
    code:mc.code,suggested_model:mc.suggested_model});
   try{const key=dec(secret.cipher);
    const aa={...a,provider:providerForBase(base,a.provider),base_url:base||a.base_url};
    let ids=[];try{ids=await fetchModelIds(aa,key);}
    catch(e){if(e.modelsUnsupported){await probeProvider(aa,key,effModel);ids=[effModel];}else throw e;}
    let model=effModel,changed=effModel!==String(a.model||'').trim();
    if(changed)db.prepare('UPDATE agents SET model=? WHERE id=?').run(model,a.id);
    if(ids.length&&(!model||!ids.includes(model))){
     const picked=pickAvailableModel(ids,a,model);
     if(picked&&picked!==model){model=picked;changed=true;
      db.prepare('UPDATE agents SET model=? WHERE id=?').run(model,a.id);}}
    setAgentHealth(a.id,null,null);
    db.prepare("UPDATE agents SET status='online',last_test_at=?,provider=? WHERE id=?").run(now(),aa.provider,a.id);
    return send(res,200,{ok:true,connection_state:'connected',model,
     model_changed:changed,available_models:ids.slice(0,20),
     detail:changed?('تمام — اخترنا موديل متاح في حسابك: '+model)
      :('الاتصال شغال والموديل «'+model+'» موجود في حسابك')});
   }catch(e){const kind=e.kind||'provider_error';
    setAgentHealth(a.id,kind,e.message);
    db.prepare('UPDATE agents SET last_test_at=NULL,status=? WHERE id=?').run(kind,a.id);
    return send(res,200,{ok:false,connection_state:kind,code:kind,detail:e.message,
     detail_en:(e.info&&e.info.message_en)||e.message});}}
  m=p.match(/^\/api\/agents\/(\d+)$/);
  if(m&&req.method==='DELETE'){
   const a=db.prepare('SELECT * FROM agents WHERE id=? AND owner_id=?').get(m[1],user.id);
   if(!a)return send(res,404,{error:'مش موجود'});
   db.prepare('DELETE FROM agent_shares WHERE agent_id=?').run(a.id);
   db.prepare('DELETE FROM conv_agents WHERE agent_id=?').run(a.id);
   db.prepare('DELETE FROM vault_access WHERE agent_id=?').run(a.id);
   db.prepare('DELETE FROM bridge_queue WHERE agent_id=?').run(a.id);
   db.prepare('DELETE FROM agent_memory WHERE agent_id=?').run(a.id);
   db.prepare('UPDATE tasks SET assignee_agent_id=NULL,claimed_by_agent_id=NULL WHERE assignee_agent_id=? OR claimed_by_agent_id=?').run(a.id,a.id);
   db.prepare('DELETE FROM agents WHERE id=?').run(a.id);
   act(user.id,'حذفت AI: '+a.name);
   return send(res,200,{ok:true});}
  m=p.match(/^\/api\/agents\/(\d+)\/share$/);
  if(m&&req.method==='GET'){
   const a=db.prepare('SELECT * FROM agents WHERE id=? AND owner_id=?').get(m[1],user.id);
   if(!a)return send(res,404,{error:'مش موجود'});
   return send(res,200,db.prepare(`SELECT s.user_id,s.permission,u.name,u.email
    FROM agent_shares s JOIN users u ON u.id=s.user_id WHERE s.agent_id=? ORDER BY u.name`).all(a.id));}
  if(m&&(req.method==='PATCH'||req.method==='DELETE')){const b=await body(req);
   const a=db.prepare('SELECT * FROM agents WHERE id=? AND owner_id=?').get(m[1],user.id);
   if(!a)return send(res,404,{error:'مش موجود'});
   let targetId=b.user_id||null;
   if(!targetId&&b.email){const t=db.prepare('SELECT id FROM users WHERE email=?')
     .get(String(b.email).trim().toLowerCase());targetId=t&&t.id;}
   if(!targetId)return send(res,400,{error:'حدد user_id أو email'});
   if(req.method==='DELETE'){
    const r=db.prepare('DELETE FROM agent_shares WHERE agent_id=? AND user_id=?').run(a.id,targetId);
    if(!r.changes)return send(res,404,{error:'المشاركة دي مش موجودة'});
    act(user.id,'شلت مشاركة '+a.name);
    return send(res,200,{ok:true});}
   const perm=['view','chat','task'].includes(b.permission)?b.permission:null;
   if(!perm)return send(res,400,{error:'permission لازم view أو chat أو task'});
   const r=db.prepare('UPDATE agent_shares SET permission=? WHERE agent_id=? AND user_id=?')
    .run(perm,a.id,targetId);
   if(!r.changes)return send(res,404,{error:'المشاركة دي مش موجودة'});
   return send(res,200,{ok:true,user_id:Number(targetId),permission:perm});}
  if(m&&req.method==='POST'){const b=await body(req);
   const a=db.prepare('SELECT * FROM agents WHERE id=? AND owner_id=?').get(m[1],user.id);
   const target=db.prepare('SELECT * FROM users WHERE email=?').get((b.email||'').trim().toLowerCase());
   if(!a||!target)return send(res,404,{error:'الـAI أو المستخدم مش موجود'});
   const perm=['view','chat','task'].includes(b.permission)?b.permission:'chat';
   db.prepare('INSERT OR REPLACE INTO agent_shares VALUES(?,?,?)').run(a.id,target.id,perm);
   db.prepare("UPDATE agents SET visibility='shared' WHERE id=? AND visibility='private'").run(a.id);
   act(user.id,'شاركت '+a.name+' مع '+target.email+' ('+perm+')');
   if(target.id!==user.id)notify(target.id,'agent_share','اتشارك معاك AI: '+a.name,
    user.name+' شارك '+a.name+' معاك بصلاحية '+perm,null,a.id);
   return send(res,200,{ok:true});}
  if(p==='/api/conversations'&&req.method==='GET')return send(res,200,myConversations(user));
  if(p==='/api/conversations'&&req.method==='POST'){const b=await body(req);
   const tpl=TEMPLATES.includes(b.template)?b.template:'mention';
   const r=db.prepare('INSERT INTO conversations(owner_id,title,template,created_at)VALUES(?,?,?,?)')
    .run(user.id,String(b.title||'محادثة').slice(0,200),tpl,now());
   const cid=Number(r.lastInsertRowid);
   db.prepare('INSERT OR IGNORE INTO conv_members(conv_id,user_id,role,last_read_message_id,joined_at)VALUES(?,?,?,?,?)')
    .run(cid,user.id,'owner',0,now());
   for(const id of b.agent_ids||[])if(canUseAgent(user,id,'chat'))
    db.prepare('INSERT OR IGNORE INTO conv_agents VALUES(?,?)').run(cid,id);
   return send(res,201,presentConv({...getConv(cid),member_role:'owner',unread_count:0,
    agent_ids:db.prepare('SELECT agent_id FROM conv_agents WHERE conv_id=?').all(cid).map(r=>r.agent_id)},user.id));}
  if(p==='/api/conversations/join'&&req.method==='POST'){const b=await body(req);
   const joinCode=extractJoinCode(b.code||b.invite_code||b.join_url||b.url||'');
   const conv=joinCode?db.prepare('SELECT * FROM conversations WHERE invite_code=?').get(joinCode):null;
   if(!conv)return send(res,404,{error:'كود الدعوة غلط'});
   const already=isMember(user,conv.id);
   if(!already){db.prepare('INSERT OR IGNORE INTO conv_members(conv_id,user_id,role,last_read_message_id,joined_at)VALUES(?,?,?,?,?)')
     .run(conv.id,user.id,'member',maxMsgId(conv.id),now());
    notify(conv.owner_id,'conv_join',user.name+' انضم للمحادثة',conv.title,conv.id,null);}
   const out={...conv,member_role:memberRole(user,conv),unread_count:0,
    agent_ids:db.prepare('SELECT agent_id FROM conv_agents WHERE conv_id=?').all(conv.id).map(r=>r.agent_id)};
   return send(res,200,presentConv(out,user.id));}
  m=p.match(/^\/api\/conversations\/(\d+)\/members$/);
  if(m&&req.method==='GET'){const conv=getConv(m[1]);
   if(!conv||!isMember(user,conv.id))return send(res,404,{error:'مش موجودة'});
   return send(res,200,db.prepare(`SELECT cm.user_id,cm.role,cm.joined_at,u.name,u.email
    FROM conv_members cm JOIN users u ON u.id=cm.user_id WHERE cm.conv_id=? ORDER BY cm.joined_at,cm.user_id`).all(conv.id));}
  m=p.match(/^\/api\/conversations\/(\d+)\/members\/(\d+)$/);
  if(m&&req.method==='PATCH'){const b=await body(req);const conv=getConv(m[1]);
   if(!conv)return send(res,404,{error:'مش موجودة'});
   const targetId=Number(m[2]),role=memberRole(user,conv);
   if(role!=='owner'&&role!=='admin')return send(res,403,{error:'المالك أو admin بس يقدر يغيّر الأدوار'});
   if(targetId===conv.owner_id)return send(res,400,{error:'دور المالك ما بيتغيرش'});
   if(targetId===user.id&&role!=='owner')return send(res,403,{error:'ما تقدرش تغيّر دورك بنفسك'});
   const newRole=b.role==='admin'?'admin':b.role==='member'?'member':null;
   if(!newRole)return send(res,400,{error:'role لازم admin أو member'});
   const r=db.prepare('UPDATE conv_members SET role=? WHERE conv_id=? AND user_id=?')
    .run(newRole,conv.id,targetId);
   if(!r.changes)return send(res,404,{error:'العضو مش موجود'});
   return send(res,200,{ok:true,user_id:targetId,role:newRole});}
  m=p.match(/^\/api\/conversations\/(\d+)\/members$/);
  if(m&&req.method==='POST'){const b=await body(req);const conv=getConv(m[1]);
   if(!conv)return send(res,404,{error:'مش موجودة'});
   const role=memberRole(user,conv);
   if(role!=='owner'&&role!=='admin')return send(res,403,{error:'المالك أو admin بس يقدر يدعو'});
   const target=db.prepare('SELECT * FROM users WHERE email=?').get((b.email||'').trim().toLowerCase());
   if(!target)return send(res,404,{error:'المستخدم مش موجود'});
   const newRole=b.role==='admin'?'admin':'member';
   if(target.id===conv.owner_id)return send(res,400,{error:'ده مالك المحادثة أصلًا'});
   const existed=memberRow(conv.id,target.id);
   db.prepare(`INSERT INTO conv_members(conv_id,user_id,role,last_read_message_id,joined_at)VALUES(?,?,?,?,?)
    ON CONFLICT(conv_id,user_id)DO UPDATE SET role=excluded.role`)
    .run(conv.id,target.id,newRole,existed?existed.last_read_message_id:maxMsgId(conv.id),now());
   if(!existed)notify(target.id,'conv_invite','اتدعيت لمحادثة: '+conv.title,
    user.name+' دعاك بصلاحية '+newRole,conv.id,null);
   return send(res,201,{user_id:target.id,name:target.name,email:target.email,role:newRole});}
  m=p.match(/^\/api\/conversations\/(\d+)\/members\/(\d+)$/);
  if(m&&req.method==='DELETE'){const conv=getConv(m[1]);if(!conv)return send(res,404,{error:'مش موجودة'});
   const targetId=Number(m[2]),role=memberRole(user,conv);
   if(targetId===conv.owner_id)return send(res,400,{error:'ما ينفعش تشيل المالك'});
   if(role!=='owner'&&role!=='admin'&&targetId!==user.id)
    return send(res,403,{error:'المالك أو admin بس يقدر يشيل أعضاء'});
   db.prepare('DELETE FROM conv_members WHERE conv_id=? AND user_id=?').run(conv.id,targetId);
   return send(res,200,{ok:true});}
  m=p.match(/^\/api\/conversations\/(\d+)\/(?:invite-code|invite)$/);
  if(m&&(req.method==='GET'||req.method==='POST')){const conv=getConv(m[1]);
   if(!conv)return send(res,404,{error:'مش موجودة'});
   const role=memberRole(user,conv);
   if(role!=='owner'&&role!=='admin')return send(res,403,{error:'المالك أو admin بس'});
   // GET returns the existing code (creating one only if none) so copying a
   // link never invalidates links already shared; POST rotates explicitly.
   let code=conv.invite_code;
   if(req.method==='POST'||!code){
    code=crypto.randomBytes(9).toString('base64url');
    db.prepare('UPDATE conversations SET invite_code=? WHERE id=?').run(code,conv.id);}
   return send(res,200,joinLink(req,conv,code));}
  m=p.match(/^\/api\/conversations\/(\d+)\/read$/);
  if(m&&req.method==='POST'){const conv=getConv(m[1]);
   if(!conv||!isMember(user,conv.id))return send(res,404,{error:'مش موجودة'});
   db.prepare(`INSERT INTO conv_members(conv_id,user_id,role,last_read_message_id,joined_at)VALUES(?,?,?,?,?)
    ON CONFLICT(conv_id,user_id)DO UPDATE SET last_read_message_id=excluded.last_read_message_id`)
    .run(conv.id,user.id,conv.owner_id===user.id?'owner':'member',maxMsgId(conv.id),now());
   db.prepare(`UPDATE notifications SET is_read=1 WHERE user_id=? AND conv_id=?
    AND type IN ('message','reminder') AND is_read=0`).run(user.id,conv.id);
   broadcastBadge(user.id);
   return send(res,200,{ok:true,unread_count:0,...badgePayload(user.id)});}
  m=p.match(/^\/api\/conversations\/(\d+)\/stop$/);
  if(m&&req.method==='POST'){const conv=getConv(m[1]);
   if(!conv||!isMember(user,conv.id))return send(res,404,{error:'مش موجودة'});
   const set=running.get(conv.id);let stopped=false;
   if(set)for(const r of set){r.stopped=true;stopped=true;}
   broadcast(convUsers(conv.id),{type:'stopped',conversation_id:conv.id});
   return send(res,200,{ok:true,stopped});}
  m=p.match(/^\/api\/conversations\/(\d+)\/notes$/);
  if(m&&req.method==='GET'){const conv=getConv(m[1]);
   if(!conv||!isMember(user,conv.id))return send(res,404,{error:'مش موجودة'});
   return send(res,200,db.prepare(`SELECT n.*,u.name author_name FROM notes n
    LEFT JOIN users u ON u.id=n.author_id WHERE n.conv_id=? ORDER BY n.id`).all(conv.id));}
  if(m&&req.method==='POST'){const b=await body(req);const conv=getConv(m[1]);
   if(!conv||!isMember(user,conv.id))return send(res,404,{error:'مش موجودة'});
   if(!validText(b.text))return send(res,400,{error:'نص الملاحظة مطلوب وبحد أقصى '+MAX_MSG+' حرف'});
   const r=db.prepare('INSERT INTO notes(conv_id,author_id,title,text,created_at,updated_at)VALUES(?,?,?,?,?,?)')
    .run(conv.id,user.id,(b.title||'').slice(0,200),b.text,now(),now());
   return send(res,201,db.prepare('SELECT * FROM notes WHERE id=?').get(Number(r.lastInsertRowid)));}
  m=p.match(/^\/api\/conversations\/(\d+)\/notes\/(\d+)$/);
  if(m&&req.method==='PATCH'){const b=await body(req);const conv=getConv(m[1]);
   if(!conv||!isMember(user,conv.id))return send(res,404,{error:'مش موجودة'});
   const note=db.prepare('SELECT * FROM notes WHERE id=? AND conv_id=?').get(m[2],conv.id);
   if(!note)return send(res,404,{error:'الملاحظة مش موجودة'});
   const text=b.text!==undefined?b.text:note.text;
   if(!validText(text))return send(res,400,{error:'نص الملاحظة مطلوب وبحد أقصى '+MAX_MSG+' حرف'});
   db.prepare('UPDATE notes SET title=?,text=?,updated_at=? WHERE id=?')
    .run(b.title!==undefined?String(b.title).slice(0,200):note.title,text,now(),note.id);
   return send(res,200,db.prepare(`SELECT n.*,u.name author_name FROM notes n
    LEFT JOIN users u ON u.id=n.author_id WHERE n.id=?`).get(note.id));}
  if(m&&req.method==='DELETE'){const conv=getConv(m[1]);
   if(!conv||!isMember(user,conv.id))return send(res,404,{error:'مش موجودة'});
   const r=db.prepare('DELETE FROM notes WHERE id=? AND conv_id=?').run(m[2],conv.id);
   if(!r.changes)return send(res,404,{error:'الملاحظة مش موجودة'});
   return send(res,200,{ok:true});}
  m=p.match(/^\/api\/conversations\/(\d+)$/);
  if(m&&req.method==='PATCH'){const b=await body(req);const conv=getConv(m[1]);
   if(!conv||!isMember(user,conv.id))return send(res,404,{error:'مش موجودة'});
   const role=memberRole(user,conv);
   if(role!=='owner'&&role!=='admin')return send(res,403,{error:'المالك أو admin بس يقدر يعدّل المحادثة'});
   const title=b.title!==undefined?String(b.title).trim().slice(0,200):conv.title;
   if(!title)return send(res,400,{error:'عنوان المحادثة مطلوب'});
   const tpl=b.template!==undefined?(TEMPLATES.includes(b.template)?b.template:null):conv.template;
   if(!tpl)return send(res,400,{error:'template غلط'});
   db.prepare('UPDATE conversations SET title=?,template=? WHERE id=?').run(title,tpl,conv.id);
   if(Array.isArray(b.agent_ids)){
    db.prepare('DELETE FROM conv_agents WHERE conv_id=?').run(conv.id);
    for(const id of b.agent_ids)if(canUseAgent(user,id,'chat'))
     db.prepare('INSERT OR IGNORE INTO conv_agents VALUES(?,?)').run(conv.id,id);}
   const out=presentConv({...getConv(conv.id),member_role:role,
    agent_ids:db.prepare('SELECT agent_id FROM conv_agents WHERE conv_id=? ORDER BY rowid').all(conv.id).map(r=>r.agent_id)},user.id);
   broadcast(convUsers(conv.id),{type:'conversation_updated',conversation:out});
   return send(res,200,out);}
  if(m&&req.method==='DELETE'){const conv=getConv(m[1]);
   if(!conv||!isMember(user,conv.id))return send(res,404,{error:'مش موجودة'});
   if(conv.owner_id!==user.id){ // member: deleting = leaving
    db.prepare('DELETE FROM conv_members WHERE conv_id=? AND user_id=?').run(conv.id,user.id);
    return send(res,200,{ok:true,left:true});}
   const users=convUsers(conv.id);
   if(conv.photo_path)try{fs.unlinkSync(conv.photo_path);}catch(e){}
   for(const f of db.prepare('SELECT path FROM files WHERE conv_id=?').all(conv.id))
    try{fs.unlinkSync(f.path);}catch(e){}
   db.prepare('DELETE FROM files WHERE conv_id=?').run(conv.id);
   db.prepare('DELETE FROM messages WHERE conv_id=?').run(conv.id);
   db.prepare('DELETE FROM notes WHERE conv_id=?').run(conv.id);
   db.prepare('DELETE FROM conv_agents WHERE conv_id=?').run(conv.id);
   db.prepare('DELETE FROM conv_members WHERE conv_id=?').run(conv.id);
   db.prepare('DELETE FROM bridge_queue WHERE conv_id=?').run(conv.id);
   db.prepare('DELETE FROM schedules WHERE conv_id=?').run(conv.id);
   db.prepare('UPDATE tasks SET conv_id=NULL WHERE conv_id=?').run(conv.id);
   db.prepare('DELETE FROM notifications WHERE conv_id=?').run(conv.id);
   db.prepare('DELETE FROM conversations WHERE id=?').run(conv.id);
   act(user.id,'حذفت محادثة: '+conv.title);
   broadcast(users,{type:'conversation_deleted',conversation_id:conv.id});
   return send(res,200,{ok:true,deleted:true});}
  m=p.match(/^\/api\/conversations\/(\d+)\/photo$/);
  if(m&&(req.method==='POST'||req.method==='GET'||req.method==='DELETE')){
   const conv=getConv(m[1]);
   if(!conv||!canAccessConv(user,conv))return send(res,404,{error:'مش موجودة'});
   if(req.method==='GET'){
    if(!conv.photo_path||!fs.existsSync(conv.photo_path))
     return send(res,404,{error:'المحادثة دي مالهاش صورة'});
    const etag='"'+(conv.photo_sha256||'')+'"';
    if(conv.photo_sha256&&req.headers['if-none-match']===etag){
     res.writeHead(304,{...SEC,ETag:etag,'Cache-Control':'private, max-age=86400'});
     return res.end();}
    const total=fs.statSync(conv.photo_path).size;
    res.writeHead(200,{...SEC,'Content-Type':conv.photo_mime||'application/octet-stream',
     'Content-Length':total,ETag:etag,'Cache-Control':'private, max-age=86400',
     'Content-Disposition':'inline'});
    return fs.createReadStream(conv.photo_path).pipe(res);}
   const role=memberRole(user,conv);
   if(role!=='owner'&&role!=='admin')
    return send(res,403,{error:'المالك أو admin بس يقدر يغيّر صورة المجموعة'});
   if(req.method==='DELETE'){
    if(conv.photo_path)try{fs.unlinkSync(conv.photo_path);}catch(e){}
    db.prepare(`UPDATE conversations SET photo_path=NULL,photo_mime=NULL,
     photo_sha256=NULL,photo_updated_at=NULL WHERE id=?`).run(conv.id);
    const out=presentConv(getConv(conv.id),user.id);
    broadcast(convUsers(conv.id),{type:'conversation_photo',conversation_id:conv.id,
     photo_url:null,has_photo:false,conversation:out});
    return send(res,200,{ok:true,conversation_id:conv.id,photo_url:null,has_photo:false});}
   // POST: raw image bytes, or JSON {data_base64}
   const maxPhoto=Number(process.env.MAX_PHOTO_BYTES||5*1024*1024);
   let buf;
   if(String(req.headers['content-type']||'').includes('application/json')){
    const b=await body(req,Math.ceil(maxPhoto*1.4)+1024);
    if(!b.data_base64||typeof b.data_base64!=='string')
     return send(res,400,{error:'ابعت الصورة خام (image/png|jpeg|webp|gif) أو JSON فيه data_base64'});
    buf=Buffer.from(b.data_base64,'base64');
   }else{
    const chunks=[];let size=0,tooBig=false;
    await new Promise((resolve,reject)=>{
     req.on('data',c=>{size+=c.length;
      if(size>maxPhoto){tooBig=true;chunks.length=0;}else if(!tooBig)chunks.push(c);});
     req.on('end',resolve);req.on('error',reject);});
    if(tooBig)return send(res,413,{error:'الصورة أكبر من الحد المسموح ('+Math.round(maxPhoto/1024)+'KB)'});
    buf=Buffer.concat(chunks);}
   if(buf.length>maxPhoto)return send(res,413,{error:'الصورة أكبر من الحد المسموح'});
   // trust magic bytes, not the claimed content-type (no SVG/scripts)
   let mime=null;
   if(buf.length>8&&buf[0]===0x89&&buf[1]===0x50&&buf[2]===0x4e&&buf[3]===0x47)mime='image/png';
   else if(buf.length>3&&buf[0]===0xff&&buf[1]===0xd8&&buf[2]===0xff)mime='image/jpeg';
   else if(buf.length>6&&buf.toString('ascii',0,4)==='GIF8')mime='image/gif';
   else if(buf.length>12&&buf.toString('ascii',0,4)==='RIFF'
    &&buf.toString('ascii',8,12)==='WEBP')mime='image/webp';
   if(!mime)return send(res,400,{error:'الصورة لازم PNG أو JPEG أو WebP أو GIF حقيقية'});
   const fp=path.join(DATA,'files','photo-'+conv.id+'-'+crypto.randomBytes(12).toString('hex'));
   fs.writeFileSync(fp,buf,{mode:0o600});
   const sha=crypto.createHash('sha256').update(buf).digest('hex');
   const oldPath=conv.photo_path;
   db.prepare(`UPDATE conversations SET photo_path=?,photo_mime=?,photo_sha256=?,
    photo_updated_at=? WHERE id=?`).run(fp,mime,sha,now(),conv.id);
   if(oldPath&&oldPath!==fp)try{fs.unlinkSync(oldPath);}catch(e){}
   const out=presentConv(getConv(conv.id),user.id);
   act(user.id,'غيّرت صورة محادثة: '+conv.title);
   broadcast(convUsers(conv.id),{type:'conversation_photo',conversation_id:conv.id,
    photo_url:out.photo_url,has_photo:true,conversation:out});
   return send(res,201,{ok:true,conversation_id:conv.id,photo_url:out.photo_url,
    has_photo:true,mime,size:buf.length,photo_updated_at:out.photo_updated_at});}
  m=p.match(/^\/api\/conversations\/(\d+)\/messages\/(\d+)$/);
  if(m&&(req.method==='PATCH'||req.method==='DELETE')){const conv=getConv(m[1]);
   if(!conv||!canAccessConv(user,conv))return send(res,404,{error:'مش موجودة'});
   const msg=db.prepare('SELECT * FROM messages WHERE id=? AND conv_id=?').get(m[2],conv.id);
   if(!msg)return send(res,404,{error:'الرسالة مش موجودة'});
   const role=memberRole(user,conv);
   const own=msg.sender_type==='user'&&msg.sender_id===user.id;
   if(req.method==='PATCH'){const b=await body(req);
    if(!own)return send(res,403,{error:'تقدر تعدّل رسايلك بس'});
    if(!validText(b.text))return send(res,400,{error:'الرسالة فاضية أو أطول من '+MAX_MSG+' حرف'});
    db.prepare('UPDATE messages SET text=? WHERE id=?').run(b.text,msg.id);
    const out={...msg,text:b.text,conversation_id:conv.id,edited:true};
    broadcast(convUsers(conv.id),{type:'message_updated',conversation_id:conv.id,message:out});
    return send(res,200,out);}
   if(!own&&role!=='owner'&&role!=='admin')
    return send(res,403,{error:'تقدر تحذف رسايلك بس'});
   db.prepare('DELETE FROM messages WHERE id=?').run(msg.id);
   broadcast(convUsers(conv.id),{type:'message_deleted',conversation_id:conv.id,message_id:msg.id});
   return send(res,200,{ok:true});}
  m=p.match(/^\/api\/conversations\/(\d+)\/messages$/);
  if(m&&req.method==='GET'){const conv=getConv(m[1]);
   if(!conv||!canAccessConv(user,conv))return send(res,404,{error:'مش موجودة'});
   const limit=Math.min(1000,Math.max(1,Number(u.searchParams.get('limit')||500)||500));
   const before=Number(u.searchParams.get('before_id')||0);
   const after=Number(u.searchParams.get('after_id')||0);
   if(after>0)return send(res,200,presentMessages(db.prepare(
    'SELECT * FROM messages WHERE conv_id=? AND id>? ORDER BY id LIMIT ?').all(conv.id,after,limit)));
   const rows=before>0?db.prepare(
    'SELECT * FROM messages WHERE conv_id=? AND id<? ORDER BY id DESC LIMIT ?').all(conv.id,before,limit)
    :db.prepare('SELECT * FROM messages WHERE conv_id=? ORDER BY id DESC LIMIT ?').all(conv.id,limit);
   return send(res,200,presentMessages(rows.reverse()));}
  if(m&&req.method==='POST'){const b=await body(req);
   const conv=getConv(m[1]);
   if(!conv||!canAccessConv(user,conv))return send(res,404,{error:'مش موجودة'});
   const attIds=Array.isArray(b.attachment_ids)?[...new Set(b.attachment_ids.map(Number).filter(x=>Number.isInteger(x)&&x>0))].slice(0,20):[];
   const text=typeof b.text==='string'?b.text:'';
   if(text.length>MAX_MSG||(!text.trim()&&!attIds.length))
    return send(res,400,{error:'الرسالة فاضية أو أطول من '+MAX_MSG+' حرف'});
   let replyTo=null;
   if(b.reply_to_id){const r=db.prepare('SELECT id FROM messages WHERE id=? AND conv_id=?').get(Number(b.reply_to_id),conv.id);
    if(!r)return send(res,400,{error:'الرسالة اللي بترد عليها مش في المحادثة دي'});replyTo=r.id;}
   for(const fid of attIds){const f=db.prepare('SELECT * FROM files WHERE id=?').get(fid);
    if(!f||f.owner_id!==user.id||(f.conv_id&&f.conv_id!==conv.id)||f.message_id)
     return send(res,403,{error:'مرفق مش صالح للمحادثة دي'});}
   const msg=addMessage(conv.id,'user',user.id,user.name,text,b.client_id,
    {reply_to_id:replyTo,attachment_ids:attIds});
   if(!msg.deduped){captureMemory(conv.id,text);
    const trig=text.trim()?text:('📎 '+msg.attachments.map(x=>x.name).join('، '));
    const tzOff=Number(b.tz_offset_minutes);
    routeAgents(conv,user,trig,
     {tzOffsetMinutes:Number.isFinite(tzOff)&&tzOff>=-720&&tzOff<=840?tzOff:undefined});}
   return send(res,msg.deduped?200:201,msg);}
  m=p.match(/^\/api\/messages\/(\d+)\/pin$/);
  if(m&&(req.method==='POST'||req.method==='DELETE')){
   const msg=db.prepare('SELECT * FROM messages WHERE id=?').get(m[1]);
   const conv=msg?getConv(msg.conv_id):null;
   if(!msg||!conv||!canAccessConv(user,conv))return send(res,404,{error:'مش موجودة'});
   if(req.method==='POST')
    db.prepare('UPDATE messages SET pinned_at=?,pinned_by=? WHERE id=?').run(now(),user.id,msg.id);
   else db.prepare('UPDATE messages SET pinned_at=NULL,pinned_by=NULL WHERE id=?').run(msg.id);
   const out=presentMessage(db.prepare('SELECT * FROM messages WHERE id=?').get(msg.id));
   broadcast(convUsers(conv.id),{type:req.method==='POST'?'message_pinned':'message_unpinned',
    conversation_id:conv.id,message:out});
   return send(res,200,out);}
  if(p==='/api/notifications/unread-count'&&req.method==='GET')
   return send(res,200,badgePayload(user.id));
  if(p==='/api/notifications'&&req.method==='GET'){
   const limit=Math.min(200,Math.max(1,Number(u.searchParams.get('limit')||100)||100));
   const beforeId=Number(u.searchParams.get('before_id')||0);
   const unreadOnly=u.searchParams.get('unread')==='1';
   const rows=db.prepare(`SELECT * FROM notifications WHERE user_id=?
    ${unreadOnly?'AND is_read=0':''} ${beforeId>0?'AND id<?':''}
    ORDER BY id DESC LIMIT ?`)
    .all(...(beforeId>0?[user.id,beforeId,limit]:[user.id,limit]));
   return send(res,200,rows);}
  if(p==='/api/notifications/read-all'&&req.method==='POST'){
   db.prepare('UPDATE notifications SET is_read=1 WHERE user_id=? AND is_read=0').run(user.id);
   broadcastBadge(user.id);
   return send(res,200,{ok:true,...badgePayload(user.id)});}
  m=p.match(/^\/api\/notifications\/(\d+)$/);
  if(m&&req.method==='DELETE'){
   const r=db.prepare('DELETE FROM notifications WHERE id=? AND user_id=?').run(m[1],user.id);
   if(!r.changes)return send(res,404,{error:'مش موجودة'});
   broadcastBadge(user.id);
   return send(res,200,{ok:true,...badgePayload(user.id)});}
  m=p.match(/^\/api\/notifications\/(\d+)\/read$/);
  if(m&&req.method==='POST'){
   const r=db.prepare('UPDATE notifications SET is_read=1 WHERE id=? AND user_id=?').run(m[1],user.id);
   if(!r.changes)return send(res,404,{error:'مش موجودة'});
   broadcastBadge(user.id);
   return send(res,200,{ok:true,...badgePayload(user.id)});}
  const canAccessTask=t=>t&&(t.owner_id===user.id||t.claimed_by_user_id===user.id||
   (t.conv_id&&isMember(user,t.conv_id)));
  if(p==='/api/tasks'&&req.method==='GET'){
   const cid=u.searchParams.get('conversation_id');
   if(cid){const conv=getConv(cid);
    if(!conv||!isMember(user,conv.id))return send(res,404,{error:'مش موجودة'});
    return send(res,200,db.prepare('SELECT * FROM tasks WHERE conv_id=? ORDER BY id DESC').all(conv.id));}
   return send(res,200,db.prepare(`SELECT * FROM tasks WHERE owner_id=? OR claimed_by_user_id=?
    OR conv_id IN(SELECT conv_id FROM conv_members WHERE user_id=?) ORDER BY id DESC`)
    .all(user.id,user.id,user.id));}
  if(p==='/api/tasks'&&req.method==='POST'){const b=await body(req);
   if(!b.title||!String(b.title).trim())return send(res,400,{error:'عنوان المهمة مطلوب'});
   const cid=b.conversation_id||b.conv_id||null;
   if(cid&&!isMember(user,cid))return send(res,403,{error:'مش عضو في المحادثة دي'});
   let assignee=null;
   if(b.assignee_agent_id){if(!canUseAgent(user,b.assignee_agent_id,'task'))
     return send(res,403,{error:'مالكش صلاحية على الـAI ده'});assignee=b.assignee_agent_id;}
   const status=['open','claimed','done'].includes(b.status)?b.status:'open';
   const r=db.prepare(`INSERT INTO tasks(owner_id,conv_id,title,description,status,assignee_agent_id,
    claimed_by_user_id,created_at,updated_at)VALUES(?,?,?,?,?,?,?,?,?)`)
    .run(user.id,cid,String(b.title).slice(0,300),b.description||'',status,assignee,
     status==='claimed'?user.id:null,now(),now());
   return send(res,201,db.prepare('SELECT * FROM tasks WHERE id=?').get(Number(r.lastInsertRowid)));}
  m=p.match(/^\/api\/tasks\/(\d+)$/);
  if(m&&req.method==='PATCH'){const b=await body(req);
   const t=db.prepare('SELECT * FROM tasks WHERE id=?').get(m[1]);
   if(!canAccessTask(t))return send(res,404,{error:'مش موجودة'});
   if('assignee_agent_id' in b&&b.assignee_agent_id&&!canUseAgent(user,b.assignee_agent_id,'task'))
    return send(res,403,{error:'مالكش صلاحية على الـAI ده'});
   const wantClaim=b.action==='claim'||b.status==='claimed'||b.status==='in_progress';
   if(wantClaim){
    if(b.claimed_by_agent_id||b.agent_id){const aid=b.claimed_by_agent_id||b.agent_id;
     if(!canUseAgent(user,aid,'task'))return send(res,403,{error:'مالكش صلاحية على الـAI ده'});
     const r=db.prepare(`UPDATE tasks SET status='claimed',claimed_by_agent_id=?,assignee_agent_id=?,updated_at=?
      WHERE id=? AND (status='open' OR claimed_by_agent_id=?)`).run(aid,aid,now(),t.id,aid);
     if(!r.changes)return send(res,409,{error:'المهمة اتاخدت خلاص'});}
    else{const r=db.prepare(`UPDATE tasks SET status='claimed',claimed_by_user_id=?,updated_at=?
      WHERE id=? AND (status='open' OR claimed_by_user_id=?)`).run(user.id,now(),t.id,user.id);
     if(!r.changes)return send(res,409,{error:'المهمة اتاخدت خلاص'});}}
   const cur=db.prepare('SELECT * FROM tasks WHERE id=?').get(t.id);
   let status=cur.status;
   if(b.status&&!['claimed','in_progress'].includes(b.status)){
    const alias={completed:'done',complete:'done',closed:'done',doing:'claimed'};
    const norm=alias[b.status]||b.status;
    if(!['open','done'].includes(norm))return send(res,400,{error:'status غلط'});
    status=norm;}
   let convId=cur.conv_id;
   if('conversation_id' in b||'conv_id' in b){
    convId=b.conversation_id??b.conv_id??null;
    if(convId&&!isMember(user,convId))return send(res,403,{error:'مش عضو في المحادثة دي'});}
   if(b.title!==undefined&&!String(b.title).trim())return send(res,400,{error:'عنوان المهمة مطلوب'});
   db.prepare(`UPDATE tasks SET title=?,description=?,status=?,assignee_agent_id=?,
    claimed_by_user_id=?,claimed_by_agent_id=?,conv_id=?,updated_at=? WHERE id=?`)
    .run(b.title!==undefined?String(b.title).slice(0,300):cur.title,
     b.description!==undefined?b.description:cur.description,status,
     'assignee_agent_id' in b?(b.assignee_agent_id||null):cur.assignee_agent_id,
     status==='open'?null:cur.claimed_by_user_id,
     status==='open'?null:cur.claimed_by_agent_id,convId,now(),t.id);
   return send(res,200,db.prepare('SELECT * FROM tasks WHERE id=?').get(t.id));}
  if(m&&req.method==='DELETE'){
   const t=db.prepare('SELECT * FROM tasks WHERE id=?').get(m[1]);
   if(!canAccessTask(t))return send(res,404,{error:'مش موجودة'});
   const conv=t.conv_id?getConv(t.conv_id):null;
   const role=conv?memberRole(user,conv):null;
   if(t.owner_id!==user.id&&role!=='owner'&&role!=='admin')
    return send(res,403,{error:'صاحب المهمة أو مالك/admin المحادثة بس يقدر يحذفها'});
   db.prepare('DELETE FROM tasks WHERE id=?').run(t.id);
   return send(res,200,{ok:true});}
  if(p==='/api/search')return send(res,200,presentMessages(db.prepare(`SELECT m.* FROM messages m
   JOIN conversations c ON c.id=m.conv_id
   WHERE (c.owner_id=? OR EXISTS(SELECT 1 FROM conv_members cm WHERE cm.conv_id=c.id AND cm.user_id=?))
   AND m.text LIKE ? ESCAPE char(92) ORDER BY m.id DESC LIMIT 50`)
   .all(user.id,user.id,'%'+(u.searchParams.get('q')||'').slice(0,200).replace(/[\%_]/g,'\$&')+'%'))
   .map(x=>({...x,message_id:x.id})));
  if(p==='/api/schedules'&&req.method==='GET'){
   const cid=u.searchParams.get('conversation_id');
   const rows=cid?db.prepare(`SELECT * FROM schedules WHERE owner_id=? AND conv_id=?
     ORDER BY run_at`).all(user.id,Number(cid))
    :db.prepare('SELECT * FROM schedules WHERE owner_id=? ORDER BY run_at').all(user.id);
   return send(res,200,rows.map(presentSchedule));}
  if(p==='/api/schedules'&&req.method==='POST'){const b=await body(req);
   const conv=getConv(b.conversation_id??b.conv_id);
   if(!conv||!isMember(user,conv.id))return send(res,403,{error:'المحادثة مش بتاعتك'});
   const parsed=parseScheduleInput(b,{defaultKind:'task'});
   if(parsed.error)return send(res,400,{error:parsed.error});
   const active=(db.prepare(`SELECT COUNT(*) c FROM schedules
    WHERE owner_id=? AND enabled=1`).get(user.id)||{}).c||0;
   if(active>=200)return send(res,429,{error:'عندك 200 مهمة مجدولة شغالة، احذف قديم الأول'});
   const v=parsed.value;
   const r=db.prepare(`INSERT INTO schedules(owner_id,title,conv_id,text,run_at,
    repeat_minutes,kind)VALUES(?,?,?,?,?,?,?)`)
    .run(user.id,v.title,conv.id,v.text,v.run_at,v.repeat_minutes,v.kind);
   const sc=db.prepare('SELECT * FROM schedules WHERE id=?').get(Number(r.lastInsertRowid));
   broadcast(convUsers(conv.id),{type:'schedule_created',conversation_id:conv.id,
    schedule:presentSchedule(sc)});
   return send(res,201,presentSchedule(sc));}
  m=p.match(/^\/api\/schedules\/(\d+)$/);
  if(m&&req.method==='PATCH'){const b=await body(req);
   const sc=db.prepare('SELECT * FROM schedules WHERE id=? AND owner_id=?').get(m[1],user.id);
   if(!sc)return send(res,404,{error:'مش موجودة'});
   let convId=sc.conv_id;
   if('conversation_id' in b||'conv_id' in b){
    convId=b.conversation_id??b.conv_id;
    const conv=getConv(convId);
    if(!conv||!isMember(user,conv.id))return send(res,403,{error:'المحادثة مش بتاعتك'});}
   const merged={title:b.title!==undefined?b.title:sc.title,
    text:b.text!==undefined?b.text:sc.text,
    run_at:b.run_at!==undefined?b.run_at:sc.run_at,
    repeat_minutes:'repeat_minutes' in b?b.repeat_minutes:sc.repeat_minutes,
    kind:b.kind!==undefined?b.kind:(sc.kind||'task')};
   const parsed=parseScheduleInput(merged,{});
   if(parsed.error)return send(res,400,{error:parsed.error});
   const v=parsed.value;
   const enabled='enabled' in b?(b.enabled?1:0):sc.enabled;
   db.prepare(`UPDATE schedules SET title=?,conv_id=?,text=?,run_at=?,
    repeat_minutes=?,kind=?,enabled=? WHERE id=?`)
    .run(v.title,convId,v.text,v.run_at,v.repeat_minutes,v.kind,enabled,sc.id);
   return send(res,200,presentSchedule(
    db.prepare('SELECT * FROM schedules WHERE id=?').get(sc.id)));}
  if(m&&req.method==='DELETE'){
   const sc=db.prepare('SELECT * FROM schedules WHERE id=? AND owner_id=?').get(m[1],user.id);
   if(!sc)return send(res,404,{error:'مش موجودة'});
   db.prepare('DELETE FROM schedules WHERE id=?').run(sc.id);
   broadcast(convUsers(sc.conv_id),{type:'schedule_deleted',
    conversation_id:sc.conv_id,schedule_id:sc.id});
   return send(res,200,{ok:true});}
  if(p==='/api/approvals/pending-count'&&req.method==='GET'){
   const n=approvalsPending(user.id);
   return send(res,200,{approvals_pending:n,pending_count:n});}
  if(p==='/api/approvals'&&req.method==='GET')
   return send(res,200,db.prepare(`SELECT * FROM approvals WHERE owner_id=?
    ORDER BY id DESC LIMIT 200`).all(user.id));
  if(p==='/api/approvals'&&req.method==='POST'){const b=await body(req);
   if(b.agent_id&&!canUseAgent(user,b.agent_id,'view'))return send(res,403,{error:'مالكش صلاحية على الـAI ده'});
   let convId=null;
   if(b.conversation_id!==undefined&&b.conversation_id!==null){
    const conv=getConv(b.conversation_id);
    if(!conv||!isMember(user,conv.id))return send(res,403,{error:'مش عضو في المحادثة دي'});
    convId=conv.id;}
   const r=db.prepare(`INSERT INTO approvals(owner_id,agent_id,title,detail,kind,conv_id,created_at)
    VALUES(?,?,?,?,?,?,?)`)
    .run(user.id,b.agent_id||null,String(b.title||'طلب موافقة').slice(0,300),
     String(b.detail||'').slice(0,5000),String(b.kind||'publish').slice(0,50),convId,now());
   const apId=Number(r.lastInsertRowid);
   broadcast([user.id],{type:'approval',
    approval:db.prepare('SELECT * FROM approvals WHERE id=?').get(apId),
    alert:{tab:'approvals',badge:true,sound:false},...badgePayload(user.id)});
   return send(res,201,{id:apId,status:'pending',conversation_id:convId,
    approvals_pending:approvalsPending(user.id)});}
  m=p.match(/^\/api\/approvals\/(\d+)$/);
  if(m&&req.method==='DELETE'){
   const r=db.prepare('DELETE FROM approvals WHERE id=? AND owner_id=?').run(m[1],user.id);
   if(!r.changes)return send(res,404,{error:'مش موجود'});
   broadcast([user.id],{type:'approval_deleted',approval_id:Number(m[1]),
    alert:{tab:'approvals',badge:true,sound:false},...badgePayload(user.id)});
   return send(res,200,{ok:true,approvals_pending:approvalsPending(user.id)});}
  m=p.match(/^\/api\/approvals\/(\d+)\/decide$/);
  if(m&&req.method==='POST'){const b=await body(req);
   if(!['approved','rejected'].includes(b.decision))
    return send(res,400,{error:'decision لازم approved أو rejected'});
   const ap=db.prepare('SELECT * FROM approvals WHERE id=? AND owner_id=?').get(m[1],user.id);
   if(!ap)return send(res,404,{error:'مش موجود'});
   if(ap.status!=='pending')return send(res,409,{error:'الطلب ده اتقرر قبل كده ('+ap.status+')'});
   db.prepare('UPDATE approvals SET status=?,decided_at=? WHERE id=?')
    .run(b.decision,now(),ap.id);
   act(user.id,'قرار موافقة #'+ap.id+': '+b.decision);
   const decided=db.prepare('SELECT * FROM approvals WHERE id=?').get(ap.id);
   // the waiting agent learns the decision on its next poll
   if(ap.agent_id)db.prepare(`INSERT INTO bridge_queue(agent_id,conv_id,message_id,text,kind,created_at)
    VALUES(?,?,?,?,?,?)`).run(ap.agent_id,ap.conv_id||null,null,
    'قرار الموافقة #'+ap.id+' «'+ap.title+'»: '+b.decision
    +(b.decision==='approved'?' — كمّل التنفيذ.':' — وقّف وبلّغ في المحادثة.'),
    'approval_decision',now());
   // no chat message for the decision either: the Approvals tab badge
   // updates via this event, and the agent gets it on its next poll.
   broadcast([user.id],{type:'approval_decided',approval:decided,
    alert:{tab:'approvals',badge:true,sound:false},...badgePayload(user.id)});
   return send(res,200,{ok:true,approval:decided,
    approvals_pending:approvalsPending(user.id)});}
  if(p==='/api/vault'&&req.method==='GET')return send(res,200,
   db.prepare('SELECT id,name,kind,created_at,username_cipher FROM vault WHERE owner_id=?').all(user.id)
   .map(s=>{let username=null;try{username=s.username_cipher?dec(s.username_cipher):null;}catch(e){}
    return{id:s.id,name:s.name,kind:s.kind,created_at:s.created_at,username,
    agent_ids:db.prepare('SELECT agent_id FROM vault_access WHERE secret_id=?').all(s.id).map(x=>x.agent_id)};}));
  if(p==='/api/vault'&&req.method==='POST'){const b=await body(req);
   if(!b.name||!b.value)return send(res,400,{error:'الاسم والقيمة مطلوبين'});
   const kind=['password','api_key'].includes(b.kind)?b.kind:(b.kind||'password');
   if(kind==='password'&&b.username!==undefined&&!String(b.username).trim())
    return send(res,400,{error:'اليوزرنيم مطلوب مع الباسوورد'});
   const r=db.prepare('INSERT INTO vault(owner_id,name,kind,cipher,created_at,username_cipher)VALUES(?,?,?,?,?,?)')
    .run(user.id,b.name,kind,enc(String(b.value)),now(),
     kind==='password'&&b.username?enc(String(b.username).trim()):null);
   const sid=Number(r.lastInsertRowid);
   for(const id of b.agent_ids||[]){
    const ag=db.prepare('SELECT id FROM agents WHERE id=? AND owner_id=?').get(id,user.id);
    if(ag)db.prepare('INSERT OR IGNORE INTO vault_access VALUES(?,?)').run(sid,id);}
   act(user.id,'أضفت سر في الخزنة: '+b.name);
   return send(res,201,{id:sid,name:b.name,kind,username:kind==='password'?(b.username||null):null});}
  m=p.match(/^\/api\/vault\/(\d+)\/log$/);
  if(m&&req.method==='GET'){
   const s=db.prepare('SELECT id FROM vault WHERE id=? AND owner_id=?').get(m[1],user.id);
   if(!s)return send(res,404,{error:'مش موجود'});
   return send(res,200,db.prepare(`SELECT l.*,a.name agent_name FROM vault_log l
    LEFT JOIN agents a ON a.id=l.agent_id WHERE l.secret_id=? ORDER BY l.id DESC`).all(m[1]));}
  m=p.match(/^\/api\/vault\/(\d+)$/);
  if(m&&req.method==='PATCH'){const b=await body(req);
   const sec=db.prepare('SELECT * FROM vault WHERE id=? AND owner_id=?').get(m[1],user.id);
   if(!sec)return send(res,404,{error:'مش موجود'});
   const name=b.name!==undefined?String(b.name).trim():sec.name;
   if(!name)return send(res,400,{error:'اسم السر مطلوب'});
   const cipher=(b.value!==undefined&&String(b.value).length)?enc(String(b.value)):sec.cipher;
   const kind=b.kind!==undefined?String(b.kind):sec.kind;
   let usernameCipher=sec.username_cipher;
   if(kind!=='password')usernameCipher=null;
   else if(b.username!==undefined)usernameCipher=b.username?enc(String(b.username).trim()):null;
   db.prepare('UPDATE vault SET name=?,kind=?,cipher=?,username_cipher=? WHERE id=?')
    .run(name,kind,cipher,usernameCipher,sec.id);
   if(Array.isArray(b.agent_ids)){
    db.prepare('DELETE FROM vault_access WHERE secret_id=?').run(sec.id);
    for(const id of b.agent_ids){
     const ag=db.prepare('SELECT id FROM agents WHERE id=? AND owner_id=?').get(id,user.id);
     if(ag)db.prepare('INSERT OR IGNORE INTO vault_access VALUES(?,?)').run(sec.id,id);}}
   act(user.id,'عدّلت سر في الخزنة: '+name);
   let username=null;try{username=usernameCipher?dec(usernameCipher):null;}catch(e){}
   return send(res,200,{id:sec.id,name,kind,username,
    agent_ids:db.prepare('SELECT agent_id FROM vault_access WHERE secret_id=?').all(sec.id).map(x=>x.agent_id)});}
  if(m&&req.method==='DELETE'){
   const sec=db.prepare('SELECT * FROM vault WHERE id=? AND owner_id=?').get(m[1],user.id);
   if(!sec)return send(res,404,{error:'مش موجود'});
   db.prepare('UPDATE agents SET secret_id=NULL WHERE secret_id=?').run(sec.id);
   db.prepare('DELETE FROM vault_access WHERE secret_id=?').run(sec.id);
   db.prepare('DELETE FROM vault_log WHERE secret_id=?').run(sec.id);
   db.prepare('DELETE FROM vault WHERE id=?').run(sec.id);
   act(user.id,'حذفت سر من الخزنة: '+sec.name);
   return send(res,200,{ok:true});}

  if(p==='/api/files/raw'&&req.method==='POST'){
   const cidRaw=u.searchParams.get('conversation_id');
   const cid=cidRaw?Number(cidRaw):null;
   if(cidRaw&&(!Number.isInteger(cid)||cid<=0))return send(res,400,{error:'conversation_id غلط'});
   if(cid&&!isMember(user,cid))return send(res,403,{error:'مش عضو في المحادثة دي'});
   let name=String(u.searchParams.get('name')||'file').slice(0,255)
    .replace(/[\\/\0\r\n]/g,'_').trim()||'file';
   const mime=String(req.headers['content-type']||'application/octet-stream')
    .split(';')[0].trim().slice(0,120)||'application/octet-stream';
   const declared=Number(req.headers['content-length']||0);
   const maxUpload=Number(process.env.MAX_UPLOAD_BYTES||0); // 0 = any size (disk-bound)
   if(maxUpload>0&&declared>maxUpload)return send(res,413,{error:'الملف أكبر من الحد المسموح على السيرفر'});
   const active=activeUploads.get(user.id)||0;
   if(active>=3)return send(res,429,{error:'فيه رفعات شغالة كتير، استنى واحدة تخلص'});
   activeUploads.set(user.id,active+1);
   const tmp=path.join(DATA,'files','.upload-'+crypto.randomBytes(12).toString('hex'));
   const fp=path.join(DATA,'files',crypto.randomBytes(16).toString('hex'));
   let size=0,failed=null;const hash=crypto.createHash('sha256');
   try{
    await new Promise((resolve,reject)=>{
     const out=fs.createWriteStream(tmp,{flags:'wx',mode:0o600});
     let settled=false;const done=e=>{if(settled)return;settled=true;e?reject(e):resolve();};
     req.on('data',chunk=>{size+=chunk.length;hash.update(chunk);
      if(maxUpload>0&&size>maxUpload){failed=new Error('الملف أكبر من الحد المسموح على السيرفر');failed.status=413;
       req.destroy();out.destroy();done(failed);}});
     req.on('aborted',()=>done(Object.assign(new Error('الرفع اتلغى'),{status:400})));
     req.on('error',done);out.on('error',done);out.on('finish',()=>done());
     req.pipe(out);});
    fs.renameSync(tmp,fp);
    let mimeFinal=mime;
    try{const fd=fs.openSync(fp,'r');const head=Buffer.alloc(16);
     fs.readSync(fd,head,0,16,0);fs.closeSync(fd);
     const sniffed=sniffImageMime(head);if(sniffed)mimeFinal=sniffed;}catch(e){}
    const sha=hash.digest('hex');
    const r=db.prepare('INSERT INTO files(owner_id,conv_id,name,size,path,created_at,mime,sha256)VALUES(?,?,?,?,?,?,?,?)')
     .run(user.id,cid,name,size,fp,now(),mimeFinal,sha);
    const file={id:Number(r.lastInsertRowid),name,size,conversation_id:cid,mime:mimeFinal,sha256:sha,url:'/api/files/'+Number(r.lastInsertRowid)+'/download'};
    act(user.id,'رفعت ملف: '+name);
    return send(res,201,file);
   }catch(e){try{fs.unlinkSync(tmp);}catch(_){}try{fs.unlinkSync(fp);}catch(_){}
    return send(res,e.status||500,{error:e.message||'فشل الرفع'});}
   finally{const n=(activeUploads.get(user.id)||1)-1;
    if(n>0)activeUploads.set(user.id,n);else activeUploads.delete(user.id);}}
  if(p==='/api/files'&&req.method==='POST'){const b=await body(req,140*1024*1024);
   if(!b.name)return send(res,400,{error:'اسم الملف مطلوب'});
   const cid=b.conversation_id||null;
   if(cid&&!isMember(user,cid))return send(res,403,{error:'مش عضو في المحادثة دي'});
   const buf=Buffer.from(b.data_base64||'','base64');
   if(buf.length>100*1024*1024)return send(res,413,{error:'الملف أكبر من 100MB'});
   const fp=path.join(DATA,'files',crypto.randomBytes(8).toString('hex'));
   fs.writeFileSync(fp,buf);
   const r=db.prepare('INSERT INTO files(owner_id,conv_id,name,size,path,created_at,mime)VALUES(?,?,?,?,?,?,?)')
    .run(user.id,cid,String(b.name).slice(0,255),buf.length,fp,now(),b.mime||null);
   return send(res,201,{id:Number(r.lastInsertRowid),name:b.name,size:buf.length,conversation_id:cid,mime:b.mime||null,url:'/api/files/'+Number(r.lastInsertRowid)+'/download'});}
  if(p==='/api/files'&&req.method==='GET'){
   const cid=u.searchParams.get('conversation_id');
   const cols='id,owner_id,conv_id,name,size,created_at,mime,sha256,message_id';
   if(cid){const conv=getConv(cid);
    if(!conv||!isMember(user,conv.id))return send(res,404,{error:'مش موجودة'});
    return send(res,200,db.prepare(`SELECT ${cols} FROM files WHERE conv_id=? ORDER BY id DESC`).all(conv.id));}
   return send(res,200,db.prepare(`SELECT ${cols} FROM files WHERE owner_id=? ORDER BY id DESC`).all(user.id));}
  m=p.match(/^\/api\/files\/(\d+)$/);
  if(m&&(req.method==='PATCH'||req.method==='DELETE')){
   const f=db.prepare('SELECT * FROM files WHERE id=?').get(m[1]);
   if(!f)return send(res,404,{error:'مش موجود'});
   const conv=f.conv_id?getConv(f.conv_id):null;
   const role=conv?memberRole(user,conv):null;
   if(f.owner_id!==user.id&&role!=='owner'&&role!=='admin')
    return send(res,403,{error:'صاحب الملف أو مالك/admin المحادثة بس يقدر يعدّله/يحذفه'});
   if(req.method==='PATCH'){const b=await body(req);
    const name=b.name!==undefined?String(b.name).trim().slice(0,255):f.name;
    if(!name)return send(res,400,{error:'اسم الملف مطلوب'});
    db.prepare('UPDATE files SET name=? WHERE id=?').run(name,f.id);
    return send(res,200,{id:f.id,owner_id:f.owner_id,conv_id:f.conv_id,name,size:f.size,created_at:f.created_at});}
   try{fs.unlinkSync(f.path);}catch(e){}
   db.prepare('DELETE FROM files WHERE id=?').run(f.id);
   return send(res,200,{ok:true});}
  m=p.match(/^\/api\/files\/(\d+)\/download$/);
  if(m&&req.method==='GET'){
   const f=db.prepare('SELECT * FROM files WHERE id=?').get(m[1]);
   if(!f||(f.owner_id!==user.id&&!(f.conv_id&&isMember(user,f.conv_id))))
    return send(res,404,{error:'مش موجود'});
   if(!fs.existsSync(f.path))return send(res,404,{error:'الملف مش موجود على السيرفر'});
   const safe=String(f.name).replace(/["\\\r\n]/g,'_');
   const ascii=safe.replace(/[^\x20-\x7e]/g,'_')||'file';
   const total=fs.statSync(f.path).size;
   const range=String(req.headers.range||'').match(/^bytes=(\d*)-(\d*)$/);
   let start=0,end=total-1,status=200;
   if(range&&(range[1]||range[2])){start=range[1]?Number(range[1]):Math.max(0,total-Number(range[2]));
    end=range[2]&&range[1]?Math.min(total-1,Number(range[2])):total-1;
    if(start>end||start>=total){res.writeHead(416,{...SEC,'Content-Range':'bytes */'+total});return res.end();}
    status=206;}
   const inline=/^image\/(png|jpeg|gif|webp)$/.test(f.mime||'');
   res.writeHead(status,{...SEC,'Content-Type':inline?f.mime:'application/octet-stream',
    'Accept-Ranges':'bytes','Content-Length':Math.max(0,end-start+1),
    ...(status===206?{'Content-Range':`bytes ${start}-${end}/${total}`}:{}),
    'Content-Disposition':`${inline?'inline':'attachment'}; filename="${ascii}"; filename*=UTF-8''${encodeURIComponent(safe)}`});
   return fs.createReadStream(f.path,{start,end}).pipe(res);}
  if(p==='/api/activity')return send(res,200,
   db.prepare('SELECT * FROM activity WHERE user_id=? ORDER BY id DESC LIMIT 100').all(user.id));
  if(p==='/api/export'){
   const convs=myConversations(user),cids=convs.map(c=>c.id);
   const inList=cids.length?cids.join(','):'-1';
   return send(res,200,{agents:visibleAgents(user).map(a=>{const x={...a};
     delete x.link_code;delete x.secret_id;delete x.wake_url;delete x.client_request_id;return x;}),
    conversations:convs.map(c=>{const x={...c};delete x.invite_code;return x;}),
    messages:db.prepare(`SELECT * FROM messages WHERE conv_id IN(${inList}) ORDER BY id`).all(),
    schedules:db.prepare('SELECT * FROM schedules WHERE owner_id=?').all(user.id),
    notes:db.prepare(`SELECT * FROM notes WHERE conv_id IN(${inList}) ORDER BY id`).all(),
    tasks:db.prepare(`SELECT * FROM tasks WHERE owner_id=? OR claimed_by_user_id=?
     OR conv_id IN(SELECT conv_id FROM conv_members WHERE user_id=?)`).all(user.id,user.id,user.id),
    notifications:db.prepare(`SELECT id,type,title,conv_id,ref_id,is_read,created_at
     FROM notifications WHERE user_id=? ORDER BY id DESC`).all(user.id),
    vault:db.prepare('SELECT id,name,kind,created_at FROM vault WHERE owner_id=?').all(user.id)});}
  return send(res,404,{error:'not found'});}
 // static (path-traversal safe)
 if(req.method!=='GET'&&req.method!=='HEAD'){res.writeHead(405,SEC);return res.end('method not allowed');}
 let rel;try{rel=decodeURIComponent(p);}catch(e){res.writeHead(400,SEC);return res.end('bad path');}
 const pub=path.resolve(__dirname,'public');
 const fp=path.resolve(pub,'.'+(rel==='/'?'/index.html':rel));
 if(fp!==pub&&!fp.startsWith(pub+path.sep)){res.writeHead(404,SEC);return res.end('not found');}
 if(!fs.existsSync(fp)||fs.statSync(fp).isDirectory())
  {res.writeHead(404,SEC);return res.end('not found');}
 const st=fs.statSync(fp);
 const etag='"'+st.size+'-'+Math.floor(st.mtimeMs)+'"';
 if(req.headers['if-none-match']===etag){res.writeHead(304,{...SEC,ETag:etag});return res.end();}
 res.writeHead(200,{...SEC,ETag:etag,'Content-Length':st.size,'Cache-Control':rel==='/'?'no-cache':'public, max-age=3600','Content-Type':(MIME[path.extname(fp)]||'application/octet-stream')+'; charset=utf-8'});
 if(req.method==='HEAD')return res.end();
 fs.createReadStream(fp).pipe(res);
 }catch(e){send(res,e.status||500,{error:e.message});}});
server.on('upgrade',(req,sock)=>{if(req.url.startsWith('/ws'))wsAccept(req,sock);else sock.destroy();});
server.headersTimeout=60000;server.requestTimeout=0;server.keepAliveTimeout=65000;
if(require.main===module)server.listen(PORT,process.env.HOST||undefined,
 ()=>console.log('AI Team App v'+VERSION+' on http://localhost:'+PORT+' (DB auto-installed at '+path.join(DATA,'app.db')+')'));
module.exports={server,db};
