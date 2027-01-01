const {spawn}=require('child_process'),fs=require('fs'),os=require('os'),path=require('path'),http=require('http');
const PORT=8799,B='http://localhost:'+PORT;
const data=fs.mkdtempSync(path.join(os.tmpdir(),'aiteam-'));
const srv=spawn('node',['server.js'],{cwd:path.join(__dirname,'..'),
 env:{...process.env,PORT,DATA_DIR:data},stdio:'pipe'});
let pass=0,fail=0;const ok=(n,c)=>{c?pass++:fail++;console.log((c?'✔ ':'✘ ')+n);};
const sleep=ms=>new Promise(r=>setTimeout(r,ms));
async function api(p,m='GET',b,t){const r=await fetch(B+p,{method:m,
 headers:{'content-type':'application/json',...(t?{Authorization:'Bearer '+t}:{})},
 body:b?JSON.stringify(b):undefined});return{status:r.status,j:await r.json().catch(()=>({}))};}
(async()=>{await sleep(700);
 ok('DB auto-installed',fs.existsSync(path.join(data,'app.db')));
 const reg=await api('/api/auth/register','POST',{name:'زياد',email:'z@test.com',password:'secret1'});
 ok('register',reg.status===201&&reg.j.token);const T=reg.j.token;
 const reg2=await api('/api/auth/register','POST',{name:'ريم',email:'r@test.com',password:'secret1'});
 const T2=reg2.j.token;
 const v=await api('/api/vault','POST',{name:'مفتاح تجريبي',kind:'api_key',value:'sk-hidden-123',agent_ids:[]},T);
 ok('vault create masked',v.status===201&&!JSON.stringify(v.j).includes('sk-hidden'));
 const vl=await api('/api/vault','GET',null,T);
 ok('vault list no value',!JSON.stringify(vl.j).includes('sk-hidden'));
 const a1=await api('/api/agents','POST',{name:'نورو',role:'قائد',type:'demo',visibility:'private'},T);
 const a2=await api('/api/agents','POST',{name:'مساعد',role:'منفذ',type:'demo',visibility:'private'},T);
 ok('two agents same type',a1.status===201&&a2.status===201);
 const bridge=await api('/api/agents','POST',{name:'Instinct',type:'bridge'},T);
 ok('bridge link code',!!bridge.j.link_code);
 const seen2=await api('/api/agents','GET',null,T2);
 ok('private agent hidden from other user',seen2.j.length===0);
 await api('/api/agents/'+a1.j.id+'/share','POST',{email:'r@test.com',permission:'chat'},T);
 const seen3=await api('/api/agents','GET',null,T2);
 ok('shared agent visible with permission',seen3.j.length===1&&seen3.j[0].permission==='chat');
 const conv=await api('/api/conversations','POST',{title:'فريق',template:'mention',agent_ids:[a1.j.id,a2.j.id,bridge.j.id]},T);
 ok('conversation',conv.status===201);
 // WebSocket sync: two clients
 const events=[];const ws1=new WebSocket('ws://localhost:'+PORT+'/ws?token='+T);
 const ws2=new WebSocket('ws://localhost:'+PORT+'/ws?token='+T);
 ws1.onmessage=e=>events.push(JSON.parse(e.data));ws2.onmessage=e=>events.push(JSON.parse(e.data));
 await sleep(300);
 await api('/api/conversations/'+conv.j.id+'/messages','POST',{text:'@نورو اشتغل على المشروع'},T);
 await sleep(600);
 ok('WS sync both clients',events.filter(e=>e.type==='message').length>=4);
 const msgs=await api('/api/conversations/'+conv.j.id+'/messages','GET',null,T);
 ok('demo agent replied',msgs.j.some(m=>m.sender_name==='نورو'&&m.text.includes('استلمت')));
 ok('mention routed only to mentioned',!msgs.j.some(m=>m.sender_name==='مساعد'));
 // bridge poll/reply
 await api('/api/conversations/'+conv.j.id+'/messages','POST',{text:'@Instinct رد عليا'},T);
 await sleep(300);
 const poll=await fetch(B+'/api/bridge/poll',{headers:{'X-Agent-Code':bridge.j.link_code}}).then(r=>r.json());
 ok('bridge poll gets message',poll.messages.length===1);
 await fetch(B+'/api/bridge/reply',{method:'POST',headers:{'content-type':'application/json','X-Agent-Code':bridge.j.link_code},
  body:JSON.stringify({conversation_id:conv.j.id,text:'تمام، أنا Instinct ورديت'})});
 const msgs2=await api('/api/conversations/'+conv.j.id+'/messages','GET',null,T);
 ok('bridge reply in chat',msgs2.j.some(m=>m.text.includes('أنا Instinct')));
 // schedule
 await api('/api/schedules','POST',{title:'تذكير',conversation_id:conv.j.id,text:'@مساعد مهمة مجدولة',
  run_at:new Date(Date.now()-1000).toISOString()},T);
 await sleep(6000);
 const msgs3=await api('/api/conversations/'+conv.j.id+'/messages','GET',null,T);
 ok('schedule fired + agent replied',msgs3.j.some(m=>m.text.includes('مهمة مجدولة'))&&msgs3.j.some(m=>m.sender_name==='مساعد'));
 // approvals
 const ap=await api('/api/approvals','POST',{title:'نشر مقال',kind:'publish'},T);
 await api('/api/approvals/'+ap.j.id+'/decide','POST',{decision:'approved'},T);
 const aps=await api('/api/approvals','GET',null,T);
 ok('approval decided',aps.j[0].status==='approved');
 const search=await api('/api/search?q=Instinct','GET',null,T);
 ok('search',search.j.length>=1);
 const act=await api('/api/activity','GET',null,T);
 ok('activity log',act.j.length>=3);
 // ===== security + new features =====
 const reg3=await api('/api/auth/register','POST',{name:'خارجي',email:'x@test.com',password:'secret1'});
 const T3=reg3.j.token;
 const health=await fetch(B+'/api/health');
 ok('health no auth + security headers',health.status===200&&health.headers.get('x-content-type-options')==='nosniff'
  &&!!health.headers.get('x-frame-options'));
 const trav=await fetch(B+'/%2e%2e%2fserver.js');
 ok('static traversal blocked',trav.status===404&&!(await trav.text()).includes('DatabaseSync'));
 const badEmail=await api('/api/auth/register','POST',{name:'x',email:'not-an-email',password:'secret1'});
 ok('email validation',badEmail.status===400);
 let lastLogin;for(let i=0;i<11;i++)
  lastLogin=await api('/api/auth/login','POST',{email:'ghost@test.com',password:'wrong-pass'});
 ok('auth rate limit',lastLogin.status===429);
 ok('empty message rejected',(await api('/api/conversations/'+conv.j.id+'/messages','POST',{text:'   '},T)).status===400);
 ok('long message rejected',(await api('/api/conversations/'+conv.j.id+'/messages','POST',{text:'a'.repeat(10001)},T)).status===400);
 ok('oversized body rejected 413',(await api('/api/conversations/'+conv.j.id+'/messages','POST',{text:'a'.repeat(1100000)},T)).status===413);
 ok('wake_url metadata blocked',(await api('/api/agents','POST',{name:'شرير',type:'bridge',wake_url:'http://169.254.169.254/latest'},T)).status===400);
 ok('wake_url scheme blocked',(await api('/api/agents','POST',{name:'شرير2',type:'bridge',wake_url:'ftp://example.com'},T)).status===400);
 ok('agent with other user secret rejected',
  (await api('/api/agents','POST',{name:'سارق',type:'api',secret_id:v.j.id},T2)).status===403);
 const secretAgent=await api('/api/agents','POST',{name:'سري',type:'api',secret_id:v.j.id,wake_url:'https://example.com/wake'},T);
 ok('agent with own secret ok',secretAgent.status===201&&secretAgent.j.secret_id===v.j.id);
 await api('/api/agents/'+secretAgent.j.id+'/share','POST',{email:'r@test.com',permission:'chat'},T);
 const t2agents=await api('/api/agents','GET',null,T2);
 const sharedView=t2agents.j.find(a=>a.id===secretAgent.j.id);
 ok('visibleAgents strips secret_id/wake_url/link_code for non-owner',
  !!sharedView&&!('secret_id' in sharedView)&&!('wake_url' in sharedView)&&!('link_code' in sharedView));
 ok('vault log IDOR blocked',(await api('/api/vault/'+v.j.id+'/log','GET',null,T2)).status===404);
 ok('vault log owner ok',(await api('/api/vault/'+v.j.id+'/log','GET',null,T)).status===200);
 const convNoBridge=await api('/api/conversations','POST',{title:'من غير بريدج',agent_ids:[a1.j.id]},T);
 const bridgeWrong=await fetch(B+'/api/bridge/reply',{method:'POST',
  headers:{'content-type':'application/json','X-Agent-Code':bridge.j.link_code},
  body:JSON.stringify({conversation_id:convNoBridge.j.id,text:'رد في مكان غلط'})});
 ok('bridge reply to non-member conv blocked',bridgeWrong.status===403);
 ok('schedule in other user conv blocked',(await api('/api/schedules','POST',
  {title:'x',conversation_id:conv.j.id,text:'hi',run_at:new Date(Date.now()+60000).toISOString()},T3)).status===403);
 // members
 const invite=await api('/api/conversations/'+conv.j.id+'/members','POST',{email:'r@test.com',role:'member'},T);
 ok('invite member by email',invite.status===201&&invite.j.role==='member');
 const me2=await api('/api/me','GET',null,T2);
 const memberConv=me2.j.conversations.find(c=>c.id===conv.j.id);
 ok('member sees conversation in /api/me with role+unread',
  !!memberConv&&memberConv.member_role==='member'&&typeof memberConv.unread_count==='number');
 const members=await api('/api/conversations/'+conv.j.id+'/members','GET',null,T2);
 ok('members list for member',members.status===200&&members.j.length===2);
 ok('members list hidden from outsider',(await api('/api/conversations/'+conv.j.id+'/members','GET',null,T3)).status===404);
 ok('plain member cannot invite',(await api('/api/conversations/'+conv.j.id+'/members','POST',{email:'x@test.com'},T2)).status===403);
 ok('cannot remove owner',(await api('/api/conversations/'+conv.j.id+'/members/'+reg.j.user.id,'DELETE',null,T)).status===400);
 await api('/api/conversations/'+conv.j.id+'/messages','POST',{text:'@نورو كلمةسريةللبحث'},T);
 await sleep(500);
 const me2b=await api('/api/me','GET',null,T2);
 ok('unread_count for member',me2b.j.conversations.find(c=>c.id===conv.j.id).unread_count>=1);
 await api('/api/conversations/'+conv.j.id+'/read','POST',{},T2);
 const me2c=await api('/api/me','GET',null,T2);
 ok('read zeroes unread',me2c.j.conversations.find(c=>c.id===conv.j.id).unread_count===0);
 const search2=await api('/api/search?q='+encodeURIComponent('كلمةسريةللبحث'),'GET',null,T2);
 ok('search includes member conversations',search2.j.length>=1);
 // notes
 const note=await api('/api/conversations/'+conv.j.id+'/notes','POST',{title:'معرفة',text:'العميل بيحب الرد المختصر'},T2);
 ok('member adds note',note.status===201);
 const notes=await api('/api/conversations/'+conv.j.id+'/notes','GET',null,T);
 ok('owner lists notes',notes.j.some(n=>n.text.includes('الرد المختصر')));
 ok('outsider notes blocked',(await api('/api/conversations/'+conv.j.id+'/notes','GET',null,T3)).status===404);
 const note2=await api('/api/conversations/'+conv.j.id+'/notes','POST',{text:'ملاحظة هتتمسح'},T);
 await api('/api/conversations/'+conv.j.id+'/notes/'+note2.j.id,'DELETE',null,T2);
 const notes2=await api('/api/conversations/'+conv.j.id+'/notes','GET',null,T);
 ok('member deletes note',!notes2.j.some(n=>n.id===note2.j.id));
 // files
 const up=await api('/api/files','POST',{name:'تقرير "نهائي".txt',conversation_id:conv.j.id,
  data_base64:Buffer.from('hello-file').toString('base64')},T);
 ok('file upload to member conv',up.status===201);
 ok('outsider upload to conv blocked',(await api('/api/files','POST',
  {name:'x.txt',conversation_id:conv.j.id,data_base64:'aGk='},T3)).status===403);
 const fileList=await api('/api/files?conversation_id='+conv.j.id,'GET',null,T2);
 ok('member lists files',fileList.status===200&&fileList.j.some(f=>f.id===up.j.id&&!('path' in f)));
 ok('outsider file list blocked',(await api('/api/files?conversation_id='+conv.j.id,'GET',null,T3)).status===404);
 const dl=await fetch(B+'/api/files/'+up.j.id+'/download',{headers:{Authorization:'Bearer '+T2}});
 ok('member downloads file safely',dl.status===200&&(await dl.text())==='hello-file'
  &&(dl.headers.get('content-disposition')||'').startsWith('attachment;'));
 ok('outsider download blocked',(await api('/api/files/'+up.j.id+'/download','GET',null,T3)).status===404);
 // tasks + atomic claim
 const task=await api('/api/tasks','POST',{title:'راجع المقال',conversation_id:conv.j.id},T);
 ok('task create',task.status===201&&task.j.status==='open');
 const t2tasks=await api('/api/tasks','GET',null,T2);
 ok('conv participant sees task',t2tasks.j.some(t=>t.id===task.j.id));
 const claim=await api('/api/tasks/'+task.j.id,'PATCH',{status:'claimed'},T2);
 ok('task claim',claim.status===200&&claim.j.claimed_by_user_id===reg2.j.user.id);
 ok('second claim conflict 409',(await api('/api/tasks/'+task.j.id,'PATCH',{status:'claimed'},T)).status===409);
 const doneTask=await api('/api/tasks/'+task.j.id,'PATCH',{status:'done'},T2);
 ok('task done',doneTask.status===200&&doneTask.j.status==='done');
 ok('assignee without permission blocked',(await api('/api/tasks','POST',{title:'x',assignee_agent_id:a1.j.id},T3)).status===403);
 const assigned=await api('/api/tasks','POST',{title:'مهمة للوكيل',conversation_id:conv.j.id,assignee_agent_id:a1.j.id},T);
 ok('assignee with permission ok',assigned.status===201&&assigned.j.assignee_agent_id===a1.j.id);
 // notifications
 const notifs=await api('/api/notifications','GET',null,T2);
 ok('notifications generated (invite/share/message)',
  notifs.j.some(n=>n.type==='conv_invite')&&notifs.j.some(n=>n.type==='agent_share')
  &&notifs.j.some(n=>n.type==='message'));
 const oneNotif=notifs.j.find(n=>!n.is_read);
 if(oneNotif)await api('/api/notifications/'+oneNotif.id+'/read','POST',{},T2);
 await api('/api/notifications/read-all','POST',{},T2);
 const notifs2=await api('/api/notifications','GET',null,T2);
 ok('notifications read + read-all',notifs2.j.every(n=>n.is_read===1));
 await fetch(B+'/api/bridge/approval',{method:'POST',
  headers:{'content-type':'application/json','X-Agent-Code':bridge.j.link_code},
  body:JSON.stringify({title:'نشر من البريدج',detail:'تفاصيل'})});
 const notifsT=await api('/api/notifications','GET',null,T);
 ok('approval notification to owner',notifsT.j.some(n=>n.type==='approval'));
 // invite code join + remove
 const codeRes=await api('/api/conversations/'+conv.j.id+'/invite-code','POST',{},T);
 ok('invite code rotate',codeRes.status===200&&!!codeRes.j.invite_code);
 ok('join with wrong code blocked',(await api('/api/conversations/join','POST',{code:'wrong-code'},T3)).status===404);
 const joined=await api('/api/conversations/join','POST',{code:codeRes.j.invite_code},T3);
 ok('join with invite code',joined.status===200&&joined.j.member_role==='member'&&!('invite_code' in joined.j));
 const me3=await api('/api/me','GET',null,T3);
 ok('joined user sees conversation',me3.j.conversations.some(c=>c.id===conv.j.id));
 await api('/api/conversations/'+conv.j.id+'/members/'+reg3.j.user.id,'DELETE',null,T);
 const me3b=await api('/api/me','GET',null,T3);
 ok('removed member loses conversation',!me3b.j.conversations.some(c=>c.id===conv.j.id));
 // templates
 const seqConv=await api('/api/conversations','POST',{title:'متسلسل',template:'sequential',agent_ids:[a1.j.id,a2.j.id]},T);
 await api('/api/conversations/'+seqConv.j.id+'/messages','POST',{text:'مهمة متسلسلة'},T);
 await sleep(600);
 const seqMsgs=await api('/api/conversations/'+seqConv.j.id+'/messages','GET',null,T);
 const seqSecond=seqMsgs.j.find(m=>m.sender_name==='مساعد');
 ok('sequential: second sees first output',!!seqSecond&&seqSecond.text.includes('ردود اللي قبلك')&&seqSecond.text.includes('نورو'));
 const erConv=await api('/api/conversations','POST',{title:'منفذ ومراجع',template:'executor_reviewer',agent_ids:[a2.j.id,a1.j.id]},T);
 await api('/api/conversations/'+erConv.j.id+'/messages','POST',{text:'نفذ وراجع'},T);
 await sleep(600);
 const erMsgs=await api('/api/conversations/'+erConv.j.id+'/messages','GET',null,T);
 const reviewer=erMsgs.j.find(m=>m.sender_name==='نورو');
 ok('executor_reviewer: reviewer gets executor output',!!reviewer&&reviewer.text.includes('راجع ناتج المنفذ'));
 const debateConv=await api('/api/conversations','POST',{title:'نقاش',template:'debate',agent_ids:[a1.j.id,a2.j.id]},T);
 await api('/api/conversations/'+debateConv.j.id+'/messages','POST',{text:'ناقشوا الفكرة'},T);
 await sleep(900);
 const debateMsgs=await api('/api/conversations/'+debateConv.j.id+'/messages','GET',null,T);
 ok('debate: all reply + review round',
  debateMsgs.j.filter(m=>m.sender_type==='agent').length>=4
  &&debateMsgs.j.some(m=>m.text.includes('جولة مراجعة')));
 // stop
 const stopIds=[];
 for(let i=0;i<8;i++){const sa=await api('/api/agents','POST',{name:'Stop'+i,type:'demo'},T);stopIds.push(sa.j.id);}
 const stopConv=await api('/api/conversations','POST',{title:'إيقاف',template:'sequential',agent_ids:stopIds},T);
 await api('/api/conversations/'+stopConv.j.id+'/messages','POST',{text:'اشتغلوا كلكم'},T);
 const stopRes=await api('/api/conversations/'+stopConv.j.id+'/stop','POST',{},T);
 await sleep(900);
 const stopMsgs=await api('/api/conversations/'+stopConv.j.id+'/messages','GET',null,T);
 ok('stop halts running agents',stopRes.status===200
  &&stopMsgs.j.filter(m=>m.sender_type==='agent').length<8);
 // presence: fresh bridge never polled => offline for others, no link_code
 const bridge2=await api('/api/agents','POST',{name:'Bridge2',type:'bridge'},T);
 await api('/api/agents/'+bridge2.j.id+'/share','POST',{email:'r@test.com',permission:'view'},T);
 const t2agents2=await api('/api/agents','GET',null,T2);
 const b2view=t2agents2.j.find(a=>a.id===bridge2.j.id);
 ok('stale bridge presence offline + no link_code',!!b2view&&b2view.status==='offline'&&!('link_code' in b2view));
 // export
 const exp=await api('/api/export','GET',null,T);
 ok('export includes schedules/notes/tasks/notifications, no secrets',
  Array.isArray(exp.j.schedules)&&exp.j.notes.length>=1&&exp.j.tasks.length>=1
  &&Array.isArray(exp.j.notifications)&&!JSON.stringify(exp.j).includes('sk-hidden'));
 // change-password revokes other sessions + logout
 const login1=await api('/api/auth/login','POST',{email:'x@test.com',password:'secret1'});
 const login2=await api('/api/auth/login','POST',{email:'x@test.com',password:'secret1'});
 ok('change-password wrong current blocked',(await api('/api/auth/change-password','POST',
  {current_password:'nope-nope',new_password:'newpass1'},login1.j.token)).status===401);
 ok('change-password ok',(await api('/api/auth/change-password','POST',
  {current_password:'secret1',new_password:'newpass1'},login1.j.token)).status===200);
 ok('other session revoked after change-password',(await api('/api/me','GET',null,login2.j.token)).status===401);
 ok('current session survives change-password',(await api('/api/me','GET',null,login1.j.token)).status===200);
 ok('logout ok',(await api('/api/auth/logout','POST',{},login1.j.token)).status===200);
 ok('session dead after logout',(await api('/api/me','GET',null,login1.j.token)).status===401);
 ok('login with new password',(await api('/api/auth/login','POST',
  {email:'x@test.com',password:'newpass1'})).status===200);

 // ===== v4: catalog + one-step add =====
 const catRes=await fetch(B+'/api/catalog');
 const catalog=await catRes.json();
 ok('catalog public + large list',catRes.status===200&&Array.isArray(catalog)&&catalog.length>=100);
 const catIds=catalog.map(s=>s.id);
 ok('catalog ids unique',new Set(catIds).size===catIds.length);
 const required=['muse','claude','chatgpt','codex','gemini','instinct','grok','manus','kimi','qwen','cursor','copilot','openclaw','custom_api','bridge','demo'];
 ok('catalog has original 16 services',required.every(id=>catIds.includes(id)));
 ok('catalog has lesser-known services',['deepseek','mistral','cohere','perplexity','openrouter','glm','minimax','groq','cerebras','n8n','cline','devin','ollama','bedrock','cloudflare_workers_ai'].every(id=>catIds.includes(id)));
 ok('catalog entries have contract fields',catalog.every(s=>s.id&&s.name&&['api','bridge','both','demo'].includes(s.method)
  &&'provider' in s&&'default_model' in s&&'base_url' in s&&'key_hint' in s&&s.paste_hint_ar&&s.paste_hint_en));
 const chatgptSvc=catalog.find(s=>s.id==='chatgpt');
 ok('chatgpt hint explains Codex bridge',chatgptSvc.paste_hint_ar.includes('Codex')&&chatgptSvc.paste_hint_en.includes('Codex'));
 ok('popular first + popular filter',catalog[0].popular===true
  &&(await (await fetch(B+'/api/catalog?popular=1')).json()).every(s=>s.popular));
 const catSearch=await (await fetch(B+'/api/catalog?q=deepseek')).json();
 ok('catalog search q=deepseek',catSearch.length>=1&&catSearch[0].id==='deepseek');
 const catSearchAr=await (await fetch(B+'/api/catalog?q='+encodeURIComponent('ميوز'))).json();
 ok('catalog search by arabic keyword',catSearchAr.some(s=>s.id==='muse'));
 ok('unknown base_url left empty with hint',catalog.filter(s=>s.method==='api'&&!s.base_url)
  .every(s=>s.paste_hint_ar.includes('base_url')||s.paste_hint_ar.includes('Custom API')));
 // one-step create with api_key (no vault visit first)
 const grokAgent=await api('/api/agents','POST',{service:'grok',api_key:'xai-secret-999'},T);
 ok('create agent with service+api_key one step',grokAgent.status===201&&grokAgent.j.service==='grok'
  &&grokAgent.j.name==='Grok / xAI'&&grokAgent.j.provider==='custom'
  &&grokAgent.j.base_url==='https://api.x.ai/v1'&&!!grokAgent.j.model&&!!grokAgent.j.secret_id);
 ok('api_key never returned',!JSON.stringify(grokAgent.j).includes('xai-secret-999'));
 ok('connection_state connected for key agent',grokAgent.j.connection_state==='connected');
 const vaultAfter=await api('/api/vault','GET',null,T);
 ok('vault secret auto-created masked',vaultAfter.j.some(v=>v.id===grokAgent.j.secret_id)
  &&!JSON.stringify(vaultAfter.j).includes('xai-secret-999'));
 const claudeAgent=await api('/api/agents','POST',{service:'claude',type:'api',name:'كلودي',api_key:'sk-ant-secret-1'},T);
 ok('claude service provider/base_url',claudeAgent.j.provider==='claude'
  &&claudeAgent.j.base_url==='https://api.anthropic.com/v1'&&claudeAgent.j.service==='claude');
 const customAgent=await api('/api/agents','POST',{service:'custom_api',name:'مزودي',api_key:'k-1',
  base_url:'https://example.com/v1/',model:'my-model'},T);
 ok('custom base_url stored trimmed',customAgent.j.base_url==='https://example.com/v1'
  &&customAgent.j.provider==='custom'&&customAgent.j.model==='my-model');
 ok('invalid service rejected',(await api('/api/agents','POST',{service:'nope-nope',name:'x'},T)).status===400);
 ok('base_url metadata blocked',(await api('/api/agents','POST',
  {service:'custom_api',name:'شرير',api_key:'k',base_url:'http://169.254.169.254/v1'},T)).status===400);
 const noKeyAgent=await api('/api/agents','POST',{service:'deepseek',type:'api',name:'من غير مفتاح'},T);
 ok('connection_state needs_key',noKeyAgent.j.connection_state==='needs_key'&&noKeyAgent.j.base_url==='https://api.deepseek.com');
 // bridge connect message
 const museAgent=await api('/api/agents','POST',{service:'muse',name:'نورو'},T);
 ok('bridge derived from service + waiting_link',museAgent.j.type==='bridge'
  &&museAgent.j.service==='muse'&&museAgent.j.connection_state==='waiting_link');
 ok('connect_message complete',!!museAgent.j.connect_message
  &&museAgent.j.connect_message.includes('Muse')&&museAgent.j.connect_message.includes('نورو')
  &&museAgent.j.connect_message.includes('localhost:'+PORT)
  &&museAgent.j.connect_message.includes(museAgent.j.link_code)
  &&museAgent.j.connect_message.includes('/api/bridge/poll')
  &&museAgent.j.connect_message.includes('/api/bridge/reply'));
 const resend=await api('/api/agents/'+museAgent.j.id+'/connect-message','POST',{},T);
 ok('resend connect message owner',resend.status===200&&resend.j.connect_message.includes(museAgent.j.link_code));
 ok('resend connect message blocked for other',(await api('/api/agents/'+museAgent.j.id+'/connect-message','POST',{},T2)).status===404);
 const testBridge=await api('/api/agents/'+museAgent.j.id+'/test','POST',{},T);
 ok('test bridge waiting',testBridge.status===200&&testBridge.j.ok===false&&testBridge.j.connection_state==='waiting_link');
 // shared view: service/base_url visible, no key/secret
 await api('/api/agents/'+grokAgent.j.id+'/share','POST',{email:'r@test.com',permission:'chat'},T);
 const sharedGrok=(await api('/api/agents','GET',null,T2)).j.find(a=>a.id===grokAgent.j.id);
 ok('shared agent service/base_url, no secret leak',!!sharedGrok&&sharedGrok.service==='grok'
  &&sharedGrok.base_url==='https://api.x.ai/v1'&&!('secret_id' in sharedGrok)
  &&!JSON.stringify(sharedGrok).includes('xai-secret'));
 // providerReply honors base_url (mock OpenAI-compatible server)
 let mockSeen=null;
 const mock=http.createServer((req,res)=>{let d='';req.on('data',c=>d+=c);req.on('end',()=>{
  mockSeen={url:req.url,auth:req.headers.authorization,body:JSON.parse(d||'{}')};
  if(req.url.endsWith('/models')){res.writeHead(200,{'content-type':'application/json'});
   return res.end(JSON.stringify({data:[{id:'mock-model'}]}));}
  res.writeHead(200,{'content-type':'text/event-stream'});
  res.end('data: '+JSON.stringify({choices:[{delta:{content:'رد من المزود الوهمي'}}]})+'\n\ndata: [DONE]\n');});});
 await new Promise(r=>mock.listen(0,'127.0.0.1',r));
 const mockBase='http://127.0.0.1:'+mock.address().port+'/v1';
 const mockAgent=await api('/api/agents','POST',{service:'custom_api',name:'وهمي',type:'api',
  api_key:'mock-key-1',base_url:mockBase,model:'mock-model'},T);
 const testApi=await api('/api/agents/'+mockAgent.j.id+'/test','POST',{},T);
 ok('test api agent against base_url',testApi.status===200&&testApi.j.ok===true);
 const mockConv=await api('/api/conversations','POST',{title:'وهمي',template:'mention',agent_ids:[mockAgent.j.id]},T);
 await api('/api/conversations/'+mockConv.j.id+'/messages','POST',{text:'@وهمي سلام'},T);
 await sleep(800);
 const mockMsgs=await api('/api/conversations/'+mockConv.j.id+'/messages','GET',null,T);
 ok('providerReply used base_url + key',!!mockSeen&&mockSeen.url==='/v1/chat/completions'
  &&mockSeen.auth==='Bearer mock-key-1'&&mockSeen.body.model==='mock-model'
  &&mockMsgs.j.some(m=>m.text.includes('رد من المزود الوهمي')));
 mock.close();
 // migration: old DB without service/base_url columns
 const oldData=fs.mkdtempSync(path.join(os.tmpdir(),'aiteam-old-'));
 const {DatabaseSync}=require('node:sqlite');
 const oldDb=new DatabaseSync(path.join(oldData,'app.db'));
 oldDb.exec(`CREATE TABLE agents(id INTEGER PRIMARY KEY,owner_id INTEGER,name TEXT,role TEXT,type TEXT,provider TEXT,model TEXT,visibility TEXT DEFAULT 'private',secret_id INTEGER,wake_url TEXT,link_code TEXT,enabled INTEGER DEFAULT 1,status TEXT DEFAULT 'offline',last_seen TEXT,created_at TEXT);`);
 oldDb.close();
 const srv2=spawn('node',['server.js'],{cwd:path.join(__dirname,'..'),
  env:{...process.env,PORT:8801,DATA_DIR:oldData},stdio:'pipe'});
 await sleep(800);
 const regOld=await fetch('http://localhost:8801/api/auth/register',{method:'POST',
  headers:{'content-type':'application/json'},
  body:JSON.stringify({name:'قديم',email:'old@test.com',password:'secret1'})}).then(r=>r.json());
 const oldAgent=await fetch('http://localhost:8801/api/agents',{method:'POST',
  headers:{'content-type':'application/json',Authorization:'Bearer '+regOld.token},
  body:JSON.stringify({service:'deepseek',api_key:'sk-old-1'})}).then(r=>r.json());
 ok('migration adds service/base_url to old DB',oldAgent.service==='deepseek'
  &&oldAgent.base_url==='https://api.deepseek.com'&&!!oldAgent.secret_id);
 srv2.kill();
 // web: catalog search/filter/favorites present in app.js
 const appJs=fs.readFileSync(path.join(__dirname,'..','public','app.js'),'utf8');
 ok('web catalog search + filters + favorites',appJs.includes('catalogSearch')
  &&appJs.includes('data-filter')&&appJs.includes('ai_team_fav_services')
  &&appJs.includes('ai_team_recent_services')&&appJs.includes('quickTemplate'));
 const indexHtml=fs.readFileSync(path.join(__dirname,'..','public','index.html'),'utf8');
 ok('web more menu + onboarding',indexHtml.includes('moreMenu')&&indexHtml.includes('onboard-steps'));
 console.log('\n'+pass+' passed, '+fail+' failed');
 srv.kill();process.exit(fail?1:0);})();
