// AI Team App — backend (Node, zero dependencies). DB auto-installs on first run.
const http=require('http'),fs=require('fs'),path=require('path'),crypto=require('crypto');
const {DatabaseSync}=require('node:sqlite');
const PORT=process.env.PORT||8790, DATA=process.env.DATA_DIR||path.join(__dirname,'data');
fs.mkdirSync(path.join(DATA,'files'),{recursive:true});
const db=new DatabaseSync(path.join(DATA,'app.db'));
db.exec(`PRAGMA journal_mode=WAL; PRAGMA foreign_keys=ON;
CREATE TABLE IF NOT EXISTS users(id INTEGER PRIMARY KEY,name TEXT,email TEXT UNIQUE,pass TEXT,created_at TEXT);
CREATE TABLE IF NOT EXISTS sessions(token TEXT PRIMARY KEY,user_id INTEGER,created_at TEXT);
CREATE TABLE IF NOT EXISTS agents(id INTEGER PRIMARY KEY,owner_id INTEGER,name TEXT,role TEXT,type TEXT,provider TEXT,model TEXT,visibility TEXT DEFAULT 'private',secret_id INTEGER,wake_url TEXT,link_code TEXT,enabled INTEGER DEFAULT 1,status TEXT DEFAULT 'offline',last_seen TEXT,created_at TEXT);
CREATE TABLE IF NOT EXISTS agent_shares(agent_id INTEGER,user_id INTEGER,permission TEXT,PRIMARY KEY(agent_id,user_id));
CREATE TABLE IF NOT EXISTS conversations(id INTEGER PRIMARY KEY,owner_id INTEGER,title TEXT,template TEXT DEFAULT 'mention',created_at TEXT);
CREATE TABLE IF NOT EXISTS conv_agents(conv_id INTEGER,agent_id INTEGER,PRIMARY KEY(conv_id,agent_id));
CREATE TABLE IF NOT EXISTS messages(id INTEGER PRIMARY KEY,conv_id INTEGER,sender_type TEXT,sender_id INTEGER,sender_name TEXT,text TEXT,created_at TEXT);
CREATE TABLE IF NOT EXISTS bridge_queue(id INTEGER PRIMARY KEY,agent_id INTEGER,conv_id INTEGER,message_id INTEGER,text TEXT,delivered INTEGER DEFAULT 0,created_at TEXT);
CREATE TABLE IF NOT EXISTS schedules(id INTEGER PRIMARY KEY,owner_id INTEGER,title TEXT,conv_id INTEGER,text TEXT,run_at TEXT,repeat_minutes INTEGER,enabled INTEGER DEFAULT 1,last_run TEXT);
CREATE TABLE IF NOT EXISTS approvals(id INTEGER PRIMARY KEY,owner_id INTEGER,agent_id INTEGER,title TEXT,detail TEXT,kind TEXT,status TEXT DEFAULT 'pending',created_at TEXT,decided_at TEXT);
CREATE TABLE IF NOT EXISTS vault(id INTEGER PRIMARY KEY,owner_id INTEGER,name TEXT,kind TEXT,cipher TEXT,created_at TEXT);
CREATE TABLE IF NOT EXISTS vault_access(secret_id INTEGER,agent_id INTEGER,PRIMARY KEY(secret_id,agent_id));
CREATE TABLE IF NOT EXISTS vault_log(id INTEGER PRIMARY KEY,secret_id INTEGER,agent_id INTEGER,action TEXT,created_at TEXT);
CREATE TABLE IF NOT EXISTS activity(id INTEGER PRIMARY KEY,user_id INTEGER,text TEXT,created_at TEXT);
CREATE TABLE IF NOT EXISTS files(id INTEGER PRIMARY KEY,owner_id INTEGER,conv_id INTEGER,name TEXT,size INTEGER,path TEXT,created_at TEXT);`);
const now=()=>new Date().toISOString();
let vkey; const kf=path.join(DATA,'.vault-key');
if(fs.existsSync(kf))vkey=Buffer.from(fs.readFileSync(kf,'utf8'),'hex');
else{vkey=crypto.randomBytes(32);fs.writeFileSync(kf,vkey.toString('hex'),{mode:0o600});}
const enc=v=>{const iv=crypto.randomBytes(12),c=crypto.createCipheriv('aes-256-gcm',vkey,iv);
 const e=Buffer.concat([c.update(v,'utf8'),c.final()]);return [iv,c.getAuthTag(),e].map(b=>b.toString('base64')).join('.');};
const dec=s=>{const[iv,tag,e]=s.split('.').map(x=>Buffer.from(x,'base64'));
 const d=crypto.createDecipheriv('aes-256-gcm',vkey,iv);d.setAuthTag(tag);
 return Buffer.concat([d.update(e),d.final()]).toString('utf8');};
const hash=p=>{const s=crypto.randomBytes(16).toString('hex');
 return s+':'+crypto.scryptSync(p,s,64).toString('hex');};
const vpass=(p,h)=>{const[s,x]=h.split(':');return crypto.timingSafeEqual(Buffer.from(x,'hex'),crypto.scryptSync(p,s,64));};
const act=(uid,text)=>db.prepare('INSERT INTO activity(user_id,text,created_at)VALUES(?,?,?)').run(uid,text,now());

// --- WebSocket (minimal RFC6455 server) ---
const clients=new Set();
function wsAccept(req,sock){
 const key=req.headers['sec-websocket-key'];if(!key)return sock.destroy();
 const acc=crypto.createHash('sha1').update(key+'258EAFA5-E914-47DA-95CA-C5AB0DC85B11').digest('base64');
 sock.write('HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: '+acc+'\r\n\r\n');
 const u=new URL(req.url,'http://x'),sess=db.prepare('SELECT user_id FROM sessions WHERE token=?').get(u.searchParams.get('token')||'');
 if(!sess)return sock.destroy();
 const c={sock,user_id:sess.user_id};clients.add(c);
 sock.on('data',buf=>{try{let off=0;while(off<buf.length){const op=buf[off]&15;let len=buf[off+1]&127;off+=2;
  if(len===126){len=buf.readUInt16BE(off);off+=2;}else if(len===127){len=Number(buf.readBigUInt64BE(off));off+=8;}
  const mask=buf.slice(off,off+4);off+=4;const payload=buf.slice(off,off+len);off+=len;
  if(op===8){sock.end();}else if(op===9){wsSend(c,null,10);}}}catch(e){}});
 sock.on('close',()=>clients.delete(c));sock.on('error',()=>clients.delete(c));
}
function wsSend(c,obj,op=1){try{const p=obj?Buffer.from(JSON.stringify(obj)):Buffer.alloc(0);
 let h;if(p.length<126)h=Buffer.from([0x80|op,p.length]);
 else if(p.length<65536){h=Buffer.alloc(4);h[0]=0x80|op;h[1]=126;h.writeUInt16BE(p.length,2);}
 else{h=Buffer.alloc(10);h[0]=0x80|op;h[1]=127;h.writeBigUInt64BE(BigInt(p.length),2);}
 c.sock.write(Buffer.concat([h,p]));}catch(e){clients.delete(c);}}
const broadcast=(userIds,obj)=>{for(const c of clients)if(userIds.includes(c.user_id))wsSend(c,obj);};
function convUsers(convId){const cv=db.prepare('SELECT owner_id FROM conversations WHERE id=?').get(convId);
 if(!cv)return[];const ids=new Set([cv.owner_id]);
 for(const r of db.prepare(`SELECT s.user_id FROM agent_shares s JOIN conv_agents ca ON ca.agent_id=s.agent_id WHERE ca.conv_id=?`).all(convId))ids.add(r.user_id);
 return[...ids];}

// --- helpers ---
const send=(res,code,obj)=>{res.writeHead(code,{'Content-Type':'application/json; charset=utf-8'});res.end(JSON.stringify(obj));};
const body=req=>new Promise(r=>{let d='';req.on('data',c=>{d+=c;if(d.length>150e6)req.destroy();});req.on('end',()=>{try{r(JSON.parse(d||'{}'))}catch(e){r({})}});});
const auth=req=>{const t=(req.headers.authorization||'').replace('Bearer ','');
 const s=db.prepare('SELECT user_id FROM sessions WHERE token=?').get(t);
 return s?db.prepare('SELECT id,name,email FROM users WHERE id=?').get(s.user_id):null;};
function visibleAgents(user){return db.prepare(`SELECT a.*,CASE WHEN a.owner_id=? THEN 'owner'
 ELSE (SELECT permission FROM agent_shares WHERE agent_id=a.id AND user_id=?) END permission
 FROM agents a WHERE a.owner_id=? OR a.visibility='team'
 OR EXISTS(SELECT 1 FROM agent_shares WHERE agent_id=a.id AND user_id=?) ORDER BY a.id`)
 .all(user.id,user.id,user.id,user.id).map(a=>({...a,link_code:a.owner_id===user.id?a.link_code:undefined}));}
function canUseAgent(user,agentId,need){const a=db.prepare('SELECT * FROM agents WHERE id=?').get(agentId);if(!a)return null;
 if(a.owner_id===user.id)return a;
 const s=db.prepare('SELECT permission FROM agent_shares WHERE agent_id=? AND user_id=?').get(agentId,user.id);
 const rank={view:1,chat:2,task:3};
 if(a.visibility==='team'&&(!need||need==='view'||need==='chat'))return a;
 if(s&&rank[s.permission]>=rank[need||'view'])return a;return null;}
function addMessage(convId,type,sid,name,text){const r=db.prepare(
 'INSERT INTO messages(conv_id,sender_type,sender_id,sender_name,text,created_at)VALUES(?,?,?,?,?,?)')
 .run(convId,type,sid,name,text,now());
 const m={id:Number(r.lastInsertRowid),conversation_id:convId,sender_type:type,sender_id:sid,sender_name:name,text,created_at:now()};
 broadcast(convUsers(convId),{type:'message',conversation_id:convId,message:m});return m;}

// --- AI providers (streaming) ---
async function providerReply(agent,history,onDelta){
 const secret=agent.secret_id?db.prepare('SELECT * FROM vault WHERE id=?').get(agent.secret_id):null;
 if(!secret)throw new Error('لا يوجد مفتاح API في الخزنة لهذا الـAI');
 db.prepare('INSERT INTO vault_log(secret_id,agent_id,action,created_at)VALUES(?,?,?,?)')
  .run(secret.id,agent.id,'استخدام مفتاح API',now());
 const key=dec(secret.cipher);let url,headers,payload;
 const msgs=history.map(m=>({role:m.sender_type==='agent'?'assistant':'user',content:m.sender_name+': '+m.text}));
 const sys='أنت '+agent.name+'، دورك: '+(agent.role||'مساعد')+'. رد بلغة المستخدم.';
 if(agent.provider==='claude'){url='https://api.anthropic.com/v1/messages';
  headers={'x-api-key':key,'anthropic-version':'2023-06-01','content-type':'application/json'};
  payload={model:agent.model||'claude-sonnet-4-5',max_tokens:2048,stream:true,system:sys,messages:msgs};}
 else if(agent.provider==='gemini'){url='https://generativelanguage.googleapis.com/v1beta/models/'+(agent.model||'gemini-2.5-flash')+':streamGenerateContent?alt=sse&key='+key;
  headers={'content-type':'application/json'};
  payload={systemInstruction:{parts:[{text:sys}]},contents:msgs.map(m=>({role:m.role==='assistant'?'model':'user',parts:[{text:m.content}]}))};}
 else{url='https://api.openai.com/v1/chat/completions';
  headers={Authorization:'Bearer '+key,'content-type':'application/json'};
  payload={model:agent.model||'gpt-5-mini',stream:true,messages:[{role:'system',content:sys},...msgs]};}
 const r=await fetch(url,{method:'POST',headers,body:JSON.stringify(payload)});
 if(!r.ok)throw new Error('مزود الـAI رد بخطأ '+r.status);
 let full='';const decd=new TextDecoder();
 for await(const chunk of r.body){for(const line of decd.decode(chunk).split('\n')){
  if(!line.startsWith('data:'))continue;const d=line.slice(5).trim();if(!d||d==='[DONE]')continue;
  try{const j=JSON.parse(d);let t='';
   if(agent.provider==='claude')t=j.delta?.text||'';
   else if(agent.provider==='gemini')t=j.candidates?.[0]?.content?.parts?.map(p=>p.text||'').join('')||'';
   else t=j.choices?.[0]?.delta?.content||'';
   if(t){full+=t;onDelta(t);}}catch(e){}}}
 return full;}

async function runAgent(agent,convId,triggerText){
 const users=convUsers(convId);
 db.prepare("UPDATE agents SET status='busy' WHERE id=?").run(agent.id);
 broadcast(users,{type:'presence',agent_id:agent.id,status:'busy'});
 broadcast(users,{type:'typing',conversation_id:convId,agent_name:agent.name});
 try{
  if(agent.type==='demo'){await new Promise(r=>setTimeout(r,50));
   addMessage(convId,'agent',agent.id,agent.name,'أنا '+agent.name+' ('+(agent.role||'مساعد')+') استلمت: «'+triggerText+'» وجاهز أشتغل عليها.');}
  else if(agent.type==='bridge'){
   const m=addMessage(convId,'system',null,'النظام','وصلت الرسالة إلى '+agent.name+' وبانتظار رده…');
   db.prepare('INSERT INTO bridge_queue(agent_id,conv_id,message_id,text,created_at)VALUES(?,?,?,?,?)')
    .run(agent.id,convId,m.id,triggerText,now());
   if(agent.wake_url)fetch(agent.wake_url,{method:'POST',headers:{'content-type':'application/json'},
    body:JSON.stringify({event:'new_message',agent:agent.name,conversation_id:convId})}).catch(()=>{});
  }else{
   const hist=db.prepare('SELECT * FROM messages WHERE conv_id=? ORDER BY id DESC LIMIT 30').all(convId).reverse();
   const full=await providerReply(agent,hist,t=>broadcast(users,
    {type:'delta',conversation_id:convId,agent_id:agent.id,agent_name:agent.name,text:t}));
   if(full)addMessage(convId,'agent',agent.id,agent.name,full);}
 }catch(e){addMessage(convId,'system',null,'النظام','تعذر رد '+agent.name+': '+e.message);}
 db.prepare("UPDATE agents SET status='online',last_seen=? WHERE id=?").run(now(),agent.id);
 broadcast(users,{type:'presence',agent_id:agent.id,status:'online'});}

function routeAgents(conv,user,text){
 const agents=db.prepare(`SELECT a.* FROM agents a JOIN conv_agents ca ON ca.agent_id=a.id
  WHERE ca.conv_id=? AND a.enabled=1 ORDER BY a.id`).all(conv.id)
  .filter(a=>canUseAgent(user,a.id,'chat'));
 const mentioned=agents.filter(a=>text.includes('@'+a.name));
 let targets=[];
 if(mentioned.length)targets=mentioned;
 else if(conv.template==='all')targets=agents;
 else if(conv.template==='leader')targets=agents.filter(a=>/قائد|leader/i.test(a.role||'')).slice(0,1);
 else if(conv.template==='executor_reviewer')targets=agents.slice(0,2);
 else targets=agents.length===1?agents:[];
 if(!targets.length&&agents.length)targets=[agents[0]];
 (async()=>{for(const a of targets)await runAgent(a,conv.id,text);})();}

// --- scheduler ---
setInterval(()=>{const due=db.prepare("SELECT * FROM schedules WHERE enabled=1 AND run_at<=?").all(now());
 for(const s of due){const conv=db.prepare('SELECT * FROM conversations WHERE id=?').get(s.conv_id);if(!conv)continue;
  const owner=db.prepare('SELECT id,name,email FROM users WHERE id=?').get(s.owner_id);
  addMessage(s.conv_id,'user',owner.id,owner.name+' (مجدولة)',s.text);
  routeAgents(conv,owner,s.text);act(s.owner_id,'نفذت مهمة مجدولة: '+s.title);
  if(s.repeat_minutes)db.prepare('UPDATE schedules SET run_at=?,last_run=? WHERE id=?')
   .run(new Date(Date.now()+s.repeat_minutes*60000).toISOString(),now(),s.id);
  else db.prepare('UPDATE schedules SET enabled=0,last_run=? WHERE id=?').run(now(),s.id);}},5000);

// --- HTTP ---
const MIME={'.html':'text/html','.css':'text/css','.js':'text/javascript','.png':'image/png','.jpg':'image/jpeg','.svg':'image/svg+xml'};
const server=http.createServer(async(req,res)=>{
 const u=new URL(req.url,'http://x'),p=u.pathname;
 try{
 if(p.startsWith('/api/')){
  if(p==='/api/auth/register'&&req.method==='POST'){const b=await body(req);
   if(!b.name||!b.email||!b.password||b.password.length<6)return send(res,400,{error:'الاسم والإيميل وباسورد 6 حروف على الأقل'});
   try{const r=db.prepare('INSERT INTO users(name,email,pass,created_at)VALUES(?,?,?,?)')
    .run(b.name,b.email.toLowerCase(),hash(b.password),now());
    const token=crypto.randomBytes(32).toString('hex');
    db.prepare('INSERT INTO sessions VALUES(?,?,?)').run(token,Number(r.lastInsertRowid),now());
    return send(res,201,{token,user:{id:Number(r.lastInsertRowid),name:b.name,email:b.email.toLowerCase()}});}
   catch(e){return send(res,409,{error:'الإيميل مسجل قبل كده'});}}
  if(p==='/api/auth/login'&&req.method==='POST'){const b=await body(req);
   const usr=db.prepare('SELECT * FROM users WHERE email=?').get((b.email||'').toLowerCase());
   if(!usr||!vpass(b.password||'',usr.pass))return send(res,401,{error:'بيانات دخول غلط'});
   const token=crypto.randomBytes(32).toString('hex');
   db.prepare('INSERT INTO sessions VALUES(?,?,?)').run(token,usr.id,now());
   return send(res,200,{token,user:{id:usr.id,name:usr.name,email:usr.email}});}
  // Agent bridge (link code auth)
  if(p.startsWith('/api/bridge/')){const code=req.headers['x-agent-code']||u.searchParams.get('code');
   const agent=db.prepare('SELECT * FROM agents WHERE link_code=? AND type=?').get(code||'','bridge');
   if(!agent)return send(res,401,{error:'كود ربط غلط'});
   db.prepare("UPDATE agents SET status='online',last_seen=? WHERE id=?").run(now(),agent.id);
   if(p==='/api/bridge/poll'){const items=db.prepare('SELECT * FROM bridge_queue WHERE agent_id=? AND delivered=0').all(agent.id);
    db.prepare('UPDATE bridge_queue SET delivered=1 WHERE agent_id=?').run(agent.id);
    return send(res,200,{agent:agent.name,messages:items});}
   if(p==='/api/bridge/reply'&&req.method==='POST'){const b=await body(req);
    addMessage(b.conversation_id,'agent',agent.id,agent.name,b.text||'');
    return send(res,201,{ok:true});}
   if(p==='/api/bridge/approval'&&req.method==='POST'){const b=await body(req);
    const r=db.prepare('INSERT INTO approvals(owner_id,agent_id,title,detail,kind,created_at)VALUES(?,?,?,?,?,?)')
     .run(agent.owner_id,agent.id,b.title||'طلب موافقة',b.detail||'',b.kind||'publish',now());
    broadcast([agent.owner_id],{type:'approval',approval:{id:Number(r.lastInsertRowid),title:b.title}});
    return send(res,201,{ok:true,id:Number(r.lastInsertRowid)});}
   return send(res,404,{error:'not found'});}
  const user=auth(req);if(!user)return send(res,401,{error:'سجل دخول الأول'});
  if(p==='/api/me')return send(res,200,{user,agents:visibleAgents(user),
   conversations:db.prepare('SELECT * FROM conversations WHERE owner_id=? ORDER BY id DESC').all(user.id)});
  if(p==='/api/agents'&&req.method==='GET')return send(res,200,visibleAgents(user));
  if(p==='/api/agents'&&req.method==='POST'){const b=await body(req);
   const code=b.type==='bridge'?crypto.randomBytes(12).toString('hex'):null;
   const r=db.prepare(`INSERT INTO agents(owner_id,name,role,type,provider,model,visibility,secret_id,wake_url,link_code,status,created_at)
    VALUES(?,?,?,?,?,?,?,?,?,?,?,?)`).run(user.id,b.name,b.role||'',b.type||'demo',b.provider||null,b.model||null,
    b.visibility||'private',b.secret_id||null,b.wake_url||null,code,b.type==='bridge'?'offline':'online',now());
   act(user.id,'أضفت AI: '+b.name);
   const a=db.prepare('SELECT * FROM agents WHERE id=?').get(Number(r.lastInsertRowid));
   return send(res,201,{...a,connect_message:code?('اربط نفسك ببرنامج فريق الـAI: افحص GET /api/bridge/poll بهيدر X-Agent-Code: '+code+' ورد بـ POST /api/bridge/reply'):undefined});}
  let m=p.match(/^\/api\/agents\/(\d+)$/);
  if(m&&req.method==='PATCH'){const b=await body(req);
   const a=db.prepare('SELECT * FROM agents WHERE id=? AND owner_id=?').get(m[1],user.id);
   if(!a)return send(res,404,{error:'مش موجود'});
   db.prepare('UPDATE agents SET name=?,role=?,visibility=?,enabled=? WHERE id=?')
    .run(b.name??a.name,b.role??a.role,b.visibility??a.visibility,b.enabled??a.enabled,a.id);
   return send(res,200,db.prepare('SELECT * FROM agents WHERE id=?').get(a.id));}
  if(m&&req.method==='DELETE'){db.prepare('DELETE FROM agents WHERE id=? AND owner_id=?').run(m[1],user.id);
   return send(res,200,{ok:true});}
  m=p.match(/^\/api\/agents\/(\d+)\/share$/);
  if(m&&req.method==='POST'){const b=await body(req);
   const a=db.prepare('SELECT * FROM agents WHERE id=? AND owner_id=?').get(m[1],user.id);
   const target=db.prepare('SELECT * FROM users WHERE email=?').get((b.email||'').toLowerCase());
   if(!a||!target)return send(res,404,{error:'الـAI أو المستخدم مش موجود'});
   db.prepare('INSERT OR REPLACE INTO agent_shares VALUES(?,?,?)').run(a.id,target.id,b.permission||'chat');
   db.prepare("UPDATE agents SET visibility='shared' WHERE id=? AND visibility='private'").run(a.id);
   act(user.id,'شاركت '+a.name+' مع '+target.email+' ('+(b.permission||'chat')+')');
   return send(res,200,{ok:true});}
  if(p==='/api/conversations'&&req.method==='POST'){const b=await body(req);
   const r=db.prepare('INSERT INTO conversations(owner_id,title,template,created_at)VALUES(?,?,?,?)')
    .run(user.id,b.title||'محادثة',b.template||'mention',now());
   for(const id of b.agent_ids||[])if(canUseAgent(user,id,'chat'))
    db.prepare('INSERT OR IGNORE INTO conv_agents VALUES(?,?)').run(Number(r.lastInsertRowid),id);
   return send(res,201,db.prepare('SELECT * FROM conversations WHERE id=?').get(Number(r.lastInsertRowid)));}
  m=p.match(/^\/api\/conversations\/(\d+)\/messages$/);
  if(m&&req.method==='GET'){const conv=db.prepare('SELECT * FROM conversations WHERE id=?').get(m[1]);
   if(!conv||!convUsers(conv.id).includes(user.id))return send(res,404,{error:'مش موجودة'});
   return send(res,200,db.prepare('SELECT * FROM messages WHERE conv_id=? ORDER BY id').all(conv.id));}
  if(m&&req.method==='POST'){const b=await body(req);
   const conv=db.prepare('SELECT * FROM conversations WHERE id=?').get(m[1]);
   if(!conv||!convUsers(conv.id).includes(user.id))return send(res,404,{error:'مش موجودة'});
   const msg=addMessage(conv.id,'user',user.id,user.name,b.text||'');
   routeAgents(conv,user,b.text||'');return send(res,201,msg);}
  if(p==='/api/search')return send(res,200,db.prepare(`SELECT m.* FROM messages m
   JOIN conversations c ON c.id=m.conv_id WHERE c.owner_id=? AND m.text LIKE ? ORDER BY m.id DESC LIMIT 50`)
   .all(user.id,'%'+(u.searchParams.get('q')||'')+'%'));
  if(p==='/api/schedules'&&req.method==='GET')
   return send(res,200,db.prepare('SELECT * FROM schedules WHERE owner_id=? ORDER BY run_at').all(user.id));
  if(p==='/api/schedules'&&req.method==='POST'){const b=await body(req);
   const r=db.prepare('INSERT INTO schedules(owner_id,title,conv_id,text,run_at,repeat_minutes)VALUES(?,?,?,?,?,?)')
    .run(user.id,b.title||'مهمة',b.conversation_id,b.text,b.run_at,b.repeat_minutes||null);
   return send(res,201,db.prepare('SELECT * FROM schedules WHERE id=?').get(Number(r.lastInsertRowid)));}
  m=p.match(/^\/api\/schedules\/(\d+)$/);
  if(m&&req.method==='DELETE'){db.prepare('DELETE FROM schedules WHERE id=? AND owner_id=?').run(m[1],user.id);
   return send(res,200,{ok:true});}
  if(p==='/api/approvals'&&req.method==='GET')
   return send(res,200,db.prepare('SELECT * FROM approvals WHERE owner_id=? ORDER BY id DESC').all(user.id));
  if(p==='/api/approvals'&&req.method==='POST'){const b=await body(req);
   const r=db.prepare('INSERT INTO approvals(owner_id,agent_id,title,detail,kind,created_at)VALUES(?,?,?,?,?,?)')
    .run(user.id,b.agent_id||null,b.title,b.detail||'',b.kind||'publish',now());
   return send(res,201,{id:Number(r.lastInsertRowid)});}
  m=p.match(/^\/api\/approvals\/(\d+)\/decide$/);
  if(m&&req.method==='POST'){const b=await body(req);
   db.prepare('UPDATE approvals SET status=?,decided_at=? WHERE id=? AND owner_id=?')
    .run(b.decision==='approved'?'approved':'rejected',now(),m[1],user.id);
   act(user.id,'قرار موافقة #'+m[1]+': '+b.decision);return send(res,200,{ok:true});}
  if(p==='/api/vault'&&req.method==='GET')return send(res,200,
   db.prepare('SELECT id,name,kind,created_at FROM vault WHERE owner_id=?').all(user.id)
   .map(s=>({...s,agent_ids:db.prepare('SELECT agent_id FROM vault_access WHERE secret_id=?').all(s.id).map(x=>x.agent_id)})));
  if(p==='/api/vault'&&req.method==='POST'){const b=await body(req);
   if(!b.name||!b.value)return send(res,400,{error:'الاسم والقيمة مطلوبين'});
   const r=db.prepare('INSERT INTO vault(owner_id,name,kind,cipher,created_at)VALUES(?,?,?,?,?)')
    .run(user.id,b.name,b.kind||'password',enc(b.value),now());
   for(const id of b.agent_ids||[])db.prepare('INSERT OR IGNORE INTO vault_access VALUES(?,?)').run(Number(r.lastInsertRowid),id);
   act(user.id,'أضفت سر في الخزنة: '+b.name);
   return send(res,201,{id:Number(r.lastInsertRowid),name:b.name,kind:b.kind||'password'});}
  m=p.match(/^\/api\/vault\/(\d+)$/);
  if(m&&req.method==='DELETE'){db.prepare('DELETE FROM vault WHERE id=? AND owner_id=?').run(m[1],user.id);
   return send(res,200,{ok:true});}
  m=p.match(/^\/api\/vault\/(\d+)\/log$/);
  if(m)return send(res,200,db.prepare(`SELECT l.*,a.name agent_name FROM vault_log l
   LEFT JOIN agents a ON a.id=l.agent_id WHERE l.secret_id=? ORDER BY l.id DESC`).all(m[1]));
  if(p==='/api/files'&&req.method==='POST'){const b=await body(req);
   const buf=Buffer.from(b.data_base64||'','base64');
   if(buf.length>100*1024*1024)return send(res,413,{error:'الملف أكبر من 100MB'});
   const fp=path.join(DATA,'files',crypto.randomBytes(8).toString('hex'));
   fs.writeFileSync(fp,buf);
   const r=db.prepare('INSERT INTO files(owner_id,conv_id,name,size,path,created_at)VALUES(?,?,?,?,?,?)')
    .run(user.id,b.conversation_id||null,b.name,buf.length,fp,now());
   if(b.conversation_id)addMessage(b.conversation_id,'user',user.id,user.name,'📎 '+b.name);
   return send(res,201,{id:Number(r.lastInsertRowid),name:b.name,size:buf.length});}
  if(p==='/api/activity')return send(res,200,
   db.prepare('SELECT * FROM activity WHERE user_id=? ORDER BY id DESC LIMIT 100').all(user.id));
  if(p==='/api/export')return send(res,200,{agents:visibleAgents(user),
   conversations:db.prepare('SELECT * FROM conversations WHERE owner_id=?').all(user.id),
   messages:db.prepare(`SELECT m.* FROM messages m JOIN conversations c ON c.id=m.conv_id WHERE c.owner_id=?`).all(user.id)});
  return send(res,404,{error:'not found'});}
 // static
 const fp=path.join(__dirname,'public',p==='/'?'index.html':p);
 if(!fp.startsWith(path.join(__dirname,'public'))||!fs.existsSync(fp)||fs.statSync(fp).isDirectory())
  {res.writeHead(404);return res.end('not found');}
 res.writeHead(200,{'Content-Type':(MIME[path.extname(fp)]||'application/octet-stream')+'; charset=utf-8'});
 fs.createReadStream(fp).pipe(res);
 }catch(e){send(res,500,{error:e.message});}});
server.on('upgrade',(req,sock)=>{if(req.url.startsWith('/ws'))wsAccept(req,sock);else sock.destroy();});
if(require.main===module)server.listen(PORT,()=>console.log('AI Team App on http://localhost:'+PORT+' (DB auto-installed at '+path.join(DATA,'app.db')+')'));
module.exports={server,db};
