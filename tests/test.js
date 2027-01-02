const {spawn}=require('child_process'),fs=require('fs'),os=require('os'),path=require('path'),http=require('http');
const PORT=8799,B='http://localhost:'+PORT;
const data=fs.mkdtempSync(path.join(os.tmpdir(),'aiteam-'));
const srv=spawn('node',['server.js'],{cwd:path.join(__dirname,'..'),
 env:{...process.env,PORT,DATA_DIR:data,NODE_ENV:'test',
  PROVIDER_CONNECT_TIMEOUT_MS:'2500',PROVIDER_IDLE_TIMEOUT_MS:'2500',
  PROVIDER_TOTAL_TIMEOUT_MS:'30000',PROVIDER_RETRY_BASE_MS:'150',
  PROVIDER_WAITING_EVENT_MS:'500',MAX_PHOTO_BYTES:'1048576'},stdio:'pipe'});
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
 ok('v7 connection_state key_saved before test (no false Online)',grokAgent.j.connection_state==='key_saved');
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
  env:{...process.env,PORT:8801,DATA_DIR:oldData,NODE_ENV:'test'},stdio:'pipe'});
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
 ok('web onboarding (no More menu in v5)',indexHtml.includes('onboard-steps')
  &&!indexHtml.includes('moreMenu')&&!indexHtml.includes('moreBtn'));

 // ===== v5: model validation + provider 400 diagnosis =====
 const cat5=await (await fetch(B+'/api/catalog')).json();
 const svc5=id=>cat5.find(x=>x.id===id);
 ok('v5 correct default models',svc5('chatgpt').default_model==='gpt-5-mini'
  &&svc5('claude').default_model==='claude-sonnet-5-6'
  &&svc5('gemini').default_model==='gemini-4-hydrogen'
  &&svc5('kimi').default_model==='kimi-latest');
 ok('v5 catalog model examples + hints + avatars',cat5.every(x=>Array.isArray(x.model_examples)
  &&x.model_hint_ar&&x.model_hint_en&&x.avatar_symbol&&x.avatar_color&&x.avatar_gradient)
  &&svc5('chatgpt').model_examples.includes('gpt-5-mini')
  &&svc5('claude').avatar_symbol!==svc5('chatgpt').avatar_symbol);
 const mismatch1=await api('/api/agents','POST',{service:'chatgpt',name:'غلط',api_key:'sk-x',model:'claude-sonnet-4-5'},T);
 ok('v5 claude model at ChatGPT blocked 400 with suggestion',mismatch1.status===400
  &&mismatch1.j.code==='model_mismatch'&&mismatch1.j.suggested_model==='gpt-5-mini'
  &&mismatch1.j.error.includes('400'));
 const mismatch2=await api('/api/agents','POST',{service:'claude',type:'api',name:'غلط2',api_key:'sk-ant-x',model:'gpt-4o'},T);
 ok('v5 gpt model at Claude blocked',mismatch2.status===400&&mismatch2.j.code==='model_mismatch'
  &&mismatch2.j.suggested_model==='claude-sonnet-5-6');
 const mismatch3=await api('/api/agents','POST',{service:'gemini',type:'api',name:'غلط3',api_key:'AIza-x',model:'gpt-4o-mini'},T);
 ok('v5 gpt model at Gemini blocked',mismatch3.status===400&&mismatch3.j.code==='model_mismatch');
 ok('v5 malformed model blocked',(await api('/api/agents','POST',
  {service:'chatgpt',name:'غلط4',api_key:'sk-x',model:'gpt 4o'},T)).status===400);
 const noModel=await api('/api/agents','POST',{service:'huggingface',name:'من غير موديل',api_key:'hf-x'},T);
 ok('v5 missing model with no default blocked',noModel.status===400&&noModel.j.code==='model_required');
 const unknownModel=await api('/api/agents','POST',{service:'chatgpt',name:'موديل غريب',api_key:'sk-x',model:'my-custom-model'},T);
 ok('v5 unknown-but-plausible model warned, allowed',unknownModel.status===201
  &&!!unknownModel.j.model_warning&&unknownModel.j.model_warning.code==='model_unusual');
 const wrongKey=await api('/api/agents','POST',{service:'chatgpt',name:'مفتاح غلط',api_key:'sk-ant-123'},T);
 ok('v5 anthropic key at ChatGPT warned',wrongKey.status===201&&!!wrongKey.j.key_warning
  &&wrongKey.j.key_warning.code==='key_mismatch');
 ok('v5 base_url of another provider blocked',(await api('/api/agents','POST',
  {service:'chatgpt',name:'رابط غلط',api_key:'sk-x',base_url:'https://api.anthropic.com/v1'},T)).status===400);
 const patchMismatch=await api('/api/agents/'+unknownModel.j.id,'PATCH',{model:'claude-sonnet-4-5'},T);
 ok('v5 patch to wrong-family model blocked',patchMismatch.status===400
  &&patchMismatch.j.code==='model_mismatch');
 const patchOk=await api('/api/agents/'+unknownModel.j.id,'PATCH',{model:'gpt-4o'},T);
 ok('v5 patch to correct model ok + avatar fields',patchOk.status===200
  &&patchOk.j.model==='gpt-4o'&&!!patchOk.j.avatar_symbol&&!!patchOk.j.avatar_gradient);
 // provider 400 body surfaced as understandable message (mock provider)
 let mockMode='model400';
 const mock2=http.createServer((req,res)=>{let d='';req.on('data',c=>d+=c);req.on('end',()=>{
  if(req.url.endsWith('/models')){
   if(mockMode==='key401'){res.writeHead(401,{'content-type':'application/json'});
    return res.end(JSON.stringify({error:{message:'Incorrect API key provided',code:'invalid_api_key'}}));}
   res.writeHead(200,{'content-type':'application/json'});
   return res.end(JSON.stringify({data:[{id:'gpt-4o'}]}));}
  res.writeHead(400,{'content-type':'application/json'});
  res.end(JSON.stringify({error:{message:'The model `bad-model` does not exist or you do not have access to it.',code:'model_not_found',type:'invalid_request_error'}}));});});
 await new Promise(r=>mock2.listen(0,'127.0.0.1',r));
 const mock2Base='http://127.0.0.1:'+mock2.address().port+'/v1';
 const badAgent=await api('/api/agents','POST',{service:'custom_api',name:'مزود رافض',type:'api',
  api_key:'mock-key-2',base_url:mock2Base,model:'bad-model'},T);
 const badConv=await api('/api/conversations','POST',{title:'رفض المزود',agent_ids:[badAgent.j.id]},T);
 await api('/api/conversations/'+badConv.j.id+'/messages','POST',{text:'@مزود رافض سلام'},T);
 await sleep(800);
 const badMsgs=await api('/api/conversations/'+badConv.j.id+'/messages','GET',null,T);
 const sysErr=badMsgs.j.find(m=>m.sender_type==='system');
 ok('v6 provider error short + clear, no raw detail',!!sysErr
  &&sysErr.text.includes('مش متاح')&&!sysErr.text.includes('does not exist')
  &&sysErr.text.length<220);
 const gptMock=await api('/api/agents','POST',{service:'chatgpt',name:'جي بي تي وهمي',
  api_key:'sk-mock',base_url:mock2Base,model:'gpt-4o-mini'},T);
 const testMissing=await api('/api/agents/'+gptMock.j.id+'/test','POST',{},T);
 ok('v6 test auto-picks available model',testMissing.status===200
  &&testMissing.j.ok===true&&testMissing.j.model==='gpt-4o'
  &&testMissing.j.model_changed===true);
 mockMode='key401';
 const testKey=await api('/api/agents/'+gptMock.j.id+'/test','POST',{},T);
 ok('v6 test key error short + health',testKey.j.ok===false
  &&testKey.j.code==='key_error'&&testKey.j.detail.includes('المفتاح')
  &&!testKey.j.detail.includes('Incorrect'));
 mock2.close();

 // ===== v5: join code + copy/share links =====
 const inviteGet1=await api('/api/conversations/'+conv.j.id+'/invite-code','GET',null,T);
 const inviteGet2=await api('/api/conversations/'+conv.j.id+'/invite-code','GET',null,T);
 ok('v5 GET invite-code stable + share link',inviteGet1.status===200
  &&inviteGet1.j.invite_code===inviteGet2.j.invite_code
  &&inviteGet1.j.join_url.includes('/?join='+encodeURIComponent(inviteGet1.j.invite_code))
  &&inviteGet1.j.share_text_ar.includes(inviteGet1.j.join_url)
  &&inviteGet1.j.share_text_en.includes(inviteGet1.j.join_url));
 ok('v5 member cannot read invite code',(await api('/api/conversations/'+conv.j.id+'/invite-code','GET',null,T2)).status===403);
 const reg4=await api('/api/auth/register','POST',{name:'ضيف',email:'g@test.com',password:'secret1'});
 const joinByLink=await api('/api/conversations/join','POST',{code:inviteGet1.j.join_url},reg4.j.token);
 ok('v5 join by full share link',joinByLink.status===200&&joinByLink.j.member_role==='member');
 const rotated=await api('/api/conversations/'+conv.j.id+'/invite-code','POST',{},T);
 ok('v5 POST invite-code rotates',rotated.status===200
  &&rotated.j.invite_code!==inviteGet1.j.invite_code&&!!rotated.j.join_url);
 ok('v5 old invite code dead after rotate',(await api('/api/conversations/join','POST',
  {code:inviteGet1.j.invite_code},reg4.j.token)).status===404);
 const reg5=await api('/api/auth/register','POST',{name:'ضيف2',email:'g2@test.com',password:'secret1'});
 ok('v5 join by bare code still works',(await api('/api/conversations/join','POST',
  {code:rotated.j.invite_code},reg5.j.token)).status===200);
 await api('/api/conversations/'+conv.j.id+'/members/'+reg4.j.user.id,'DELETE',null,T);
 await api('/api/conversations/'+conv.j.id+'/members/'+reg5.j.user.id,'DELETE',null,T);

 // ===== v5: Edit/Delete for every Create =====
 // conversations + messages
 const crudConv=await api('/api/conversations','POST',{title:'قبل التعديل',template:'mention',agent_ids:[a1.j.id]},T);
 ok('v5 conversation create returns agent_ids',Array.isArray(crudConv.j.agent_ids)
  &&crudConv.j.agent_ids.includes(a1.j.id));
 const convPatch=await api('/api/conversations/'+crudConv.j.id,'PATCH',
  {title:'بعد التعديل',template:'all',agent_ids:[a1.j.id,a2.j.id]},T);
 ok('v5 conversation edit title/template/agents',convPatch.status===200
  &&convPatch.j.title==='بعد التعديل'&&convPatch.j.template==='all'
  &&convPatch.j.agent_ids.length===2);
 await api('/api/conversations/'+crudConv.j.id+'/members','POST',{email:'r@test.com'},T);
 ok('v5 plain member cannot edit conversation',(await api('/api/conversations/'+crudConv.j.id,
  'PATCH',{title:'تخريب'},T2)).status===403);
 const rolePatch=await api('/api/conversations/'+crudConv.j.id+'/members/'+reg2.j.user.id,
  'PATCH',{role:'admin'},T);
 ok('v5 member role edit to admin',rolePatch.status===200&&rolePatch.j.role==='admin');
 ok('v5 owner role cannot change',(await api('/api/conversations/'+crudConv.j.id+'/members/'
  +reg.j.user.id,'PATCH',{role:'member'},T)).status===400);
 const adminPatch=await api('/api/conversations/'+crudConv.j.id,'PATCH',{title:'تعديل المشرف'},T2);
 ok('v5 admin can edit conversation',adminPatch.status===200);
 const myMsg=await api('/api/conversations/'+crudConv.j.id+'/messages','POST',{text:'رسالة هتتعدل'},T);
 await sleep(400);
 const msgPatch=await api('/api/conversations/'+crudConv.j.id+'/messages/'+myMsg.j.id,
  'PATCH',{text:'رسالة اتعدلت'},T);
 ok('v5 message edit own',msgPatch.status===200&&msgPatch.j.text==='رسالة اتعدلت');
 ok('v5 message edit others blocked',(await api('/api/conversations/'+crudConv.j.id
  +'/messages/'+myMsg.j.id,'PATCH',{text:'تخريب'},T2)).status===403);
 ok('v5 message delete own',(await api('/api/conversations/'+crudConv.j.id
  +'/messages/'+myMsg.j.id,'DELETE',null,T)).status===200);
 const leaveRes=await api('/api/conversations/'+crudConv.j.id,'DELETE',null,T2);
 ok('v5 member delete conversation = leave',leaveRes.status===200&&leaveRes.j.left===true);
 const delConv=await api('/api/conversations/'+crudConv.j.id,'DELETE',null,T);
 ok('v5 owner delete conversation cascade',delConv.status===200&&delConv.j.deleted===true
  &&(await api('/api/conversations/'+crudConv.j.id+'/messages','GET',null,T)).status===404);
 // AI shares edit/delete
 const sharesList=await api('/api/agents/'+a1.j.id+'/share','GET',null,T);
 ok('v5 agent shares list',sharesList.status===200
  &&sharesList.j.some(x=>x.user_id===reg2.j.user.id&&x.permission==='chat'));
 const sharePatch=await api('/api/agents/'+a1.j.id+'/share','PATCH',
  {user_id:reg2.j.user.id,permission:'task'},T);
 ok('v5 agent share permission edit',sharePatch.status===200&&sharePatch.j.permission==='task');
 const shareDel=await api('/api/agents/'+a1.j.id+'/share','DELETE',
  {user_id:reg2.j.user.id},T);
 ok('v5 agent share delete',shareDel.status===200
  &&!(await api('/api/agents/'+a1.j.id+'/share','GET',null,T)).j
    .some(x=>x.user_id===reg2.j.user.id));
 // tasks edit/delete + in_progress alias
 const crudTask=await api('/api/tasks','POST',{title:'مهمة CRUD',conversation_id:conv.j.id},T);
 const taskPatch=await api('/api/tasks/'+crudTask.j.id,'PATCH',
  {title:'مهمة اتعدلت',description:'وصف جديد',assignee_agent_id:a2.j.id},T);
 ok('v5 task edit',taskPatch.status===200&&taskPatch.j.title==='مهمة اتعدلت'
  &&taskPatch.j.assignee_agent_id===a2.j.id);
 const aliasTask=await api('/api/tasks','POST',{title:'مهمة alias',conversation_id:conv.j.id},T);
 const aliasClaim=await api('/api/tasks/'+aliasTask.j.id,'PATCH',
  {status:'in_progress',action:'claim'},T);
 ok('v5 task in_progress alias claims without 400',aliasClaim.status===200
  &&aliasClaim.j.status==='claimed');
 const outsider=(await api('/api/auth/login','POST',{email:'x@test.com',password:'newpass1'})).j.token;
 ok('v5 task delete outsider blocked',(await api('/api/tasks/'+crudTask.j.id,'DELETE',null,outsider)).status===404);
 ok('v5 task delete owner',(await api('/api/tasks/'+crudTask.j.id,'DELETE',null,T)).status===200);
 await api('/api/tasks/'+aliasTask.j.id,'DELETE',null,T);
 // notes edit
 const crudNote=await api('/api/conversations/'+conv.j.id+'/notes','POST',
  {title:'عنوان',text:'نص قبل'},T);
 const notePatch=await api('/api/conversations/'+conv.j.id+'/notes/'+crudNote.j.id,
  'PATCH',{title:'عنوان جديد',text:'نص بعد'},T);
 ok('v5 note edit',notePatch.status===200&&notePatch.j.title==='عنوان جديد'
  &&notePatch.j.text==='نص بعد');
 ok('v5 note delete',(await api('/api/conversations/'+conv.j.id+'/notes/'
  +crudNote.j.id,'DELETE',null,T)).status===200);
 // schedules edit/delete
 const crudSched=await api('/api/schedules','POST',{title:'جدولة CRUD',conversation_id:conv.j.id,
  text:'نص قبل',run_at:new Date(Date.now()+3600000).toISOString()},T);
 const schedPatch=await api('/api/schedules/'+crudSched.j.id,'PATCH',
  {title:'جدولة اتعدلت',text:'نص بعد',repeat_minutes:1440,enabled:false,
   run_at:new Date(Date.now()+7200000).toISOString()},T);
 ok('v5 schedule edit',schedPatch.status===200&&schedPatch.j.title==='جدولة اتعدلت'
  &&schedPatch.j.repeat_minutes===1440&&schedPatch.j.enabled===0);
 ok('v5 schedule edit other user blocked',(await api('/api/schedules/'
  +crudSched.j.id,'PATCH',{title:'تخريب'},T2)).status===404);
 ok('v5 schedule delete',(await api('/api/schedules/'+crudSched.j.id,'DELETE',null,T)).status===200);
 // files rename/delete
 const crudFile=await api('/api/files','POST',{name:'قبل.txt',conversation_id:conv.j.id,
  data_base64:Buffer.from('crud-file').toString('base64')},T);
 const filePatch=await api('/api/files/'+crudFile.j.id,'PATCH',{name:'بعد.txt'},T);
 ok('v5 file rename',filePatch.status===200&&filePatch.j.name==='بعد.txt'
  &&!('path' in filePatch.j));
 ok('v5 file delete outsider blocked',(await api('/api/files/'+crudFile.j.id,'DELETE',null,outsider)).status===403);
 ok('v5 file delete',(await api('/api/files/'+crudFile.j.id,'DELETE',null,T)).status===200
  &&(await api('/api/files/'+crudFile.j.id+'/download','GET',null,T)).status===404);
 // vault edit/delete + agent secret cleared
 const crudVault=await api('/api/vault','POST',{name:'سر CRUD',kind:'api_key',value:'sk-crud-1'},T);
 const vaultAgent=await api('/api/agents','POST',{name:'مرتبط بسر',type:'api',secret_id:crudVault.j.id},T);
 const vaultPatch=await api('/api/vault/'+crudVault.j.id,'PATCH',
  {name:'سر اتعدل',kind:'token',value:'sk-crud-2',agent_ids:[vaultAgent.j.id]},T);
 ok('v5 vault edit masked',vaultPatch.status===200&&vaultPatch.j.name==='سر اتعدل'
  &&vaultPatch.j.agent_ids.includes(vaultAgent.j.id)
  &&!JSON.stringify(vaultPatch.j).includes('sk-crud'));
 ok('v5 vault delete',(await api('/api/vault/'+crudVault.j.id,'DELETE',null,T)).status===200);
 const agentsAfterVault=(await api('/api/agents','GET',null,T)).j;
 ok('v5 vault delete clears agent secret_id',
  agentsAfterVault.find(a=>a.id===vaultAgent.j.id).secret_id===null);
 // approvals + notifications delete
 const crudApproval=await api('/api/approvals','POST',{title:'موافقة هتتمسح'},T);
 ok('v5 approval delete',(await api('/api/approvals/'+crudApproval.j.id,'DELETE',null,T)).status===200);
 const notifDel=(await api('/api/notifications','GET',null,T2)).j[0];
 if(notifDel)ok('v5 notification delete',
  (await api('/api/notifications/'+notifDel.id,'DELETE',null,T2)).status===200);
 // profile / settings
 const profilePatch=await api('/api/me','PATCH',{name:'زياد المعدل',email:'z2@test.com'},T);
 ok('v5 profile edit',profilePatch.status===200&&profilePatch.j.user.name==='زياد المعدل'
  &&(await api('/api/me','GET',null,T)).j.user.email==='z2@test.com');
 ok('v5 profile email duplicate blocked',(await api('/api/me','PATCH',
  {email:'r@test.com'},T)).status===409);
 await api('/api/me','PATCH',{name:'زياد',email:'z@test.com'},T);
 // account delete (throwaway user)
 const reg6=await api('/api/auth/register','POST',{name:'هيتمسح',email:'del@test.com',password:'secret1'});
 ok('v5 account delete wrong password blocked',(await api('/api/me','DELETE',
  {password:'wrong-pass'},reg6.j.token)).status===401);
 ok('v5 account delete',(await api('/api/me','DELETE',
  {password:'secret1'},reg6.j.token)).status===200
  &&(await api('/api/me','GET',null,reg6.j.token)).status===401);
 // web v5: sidebar nav, settings, dark mode, avatars, CRUD + share UI
 const styleCss=fs.readFileSync(path.join(__dirname,'..','public','style.css'),'utf8');
 ok('v5 web sidebar nav always visible (tasks/vault/schedule/approvals/search/settings)',
  ['chat','tasks','vault','schedule','approvals','search','settings']
   .every(v=>indexHtml.includes('side-nav-item')&&indexHtml.includes('data-view="'+v+'"'))
  &&styleCss.includes('width:352px'));
 ok('v5 web dark mode toggle saved',indexHtml.includes('theme-toggle')
  &&indexHtml.includes('ai_team_theme')&&appJs.includes('ai_team_theme')
  &&appJs.includes('toggleTheme')&&styleCss.includes('data-theme="dark"'));
 ok('v5 web settings view',indexHtml.includes('view-settings')
  &&indexHtml.includes('data-theme-pref')&&indexHtml.includes('deleteAccountBtn')
  &&appJs.includes('loadSettings')&&appJs.includes('exportData'));
 ok('v5 web per-service avatars + chat bubbles',appJs.includes('SERVICE_AVATARS')
  &&appJs.includes('agentAvatarHtml')&&appJs.includes('msg-sender')
  &&styleCss.includes('.msg-body')&&styleCss.includes('--bubble-mine'));
 ok('v5 web edit/delete UI everywhere',['data-conv-edit','data-conv-delete','data-msg-edit',
  'data-msg-delete','data-task-edit','data-task-delete','data-note-edit','data-schedule-edit',
  'data-file-rename','data-file-delete','data-vault-edit','data-member-role',
  'data-member-remove','data-share-perm','data-share-remove']
  .every(x=>appJs.includes(x)));
 ok('v5 web copy/share + join link',appJs.includes('navigator.share')
  &&appJs.includes('shareText')&&appJs.includes('ai_team_pending_join')
  &&appJs.includes('rotateInviteCode')&&appJs.includes('clientModelCheck'));


 // ===== v6: no-credit health, dedupe, logos, enter, topbar =====
 let mode6='nocredit';
 const mock6=http.createServer((req,res)=>{let d='';req.on('data',c=>d+=c);req.on('end',()=>{
  if(req.url.endsWith('/models')){res.writeHead(200,{'content-type':'application/json'});
   return res.end(JSON.stringify({data:[{id:'claude-sonnet-5-6'},{id:'claude-haiku-5-5'}]}));}
  if(mode6==='nocredit'){res.writeHead(429,{'content-type':'application/json'});
   return res.end(JSON.stringify({error:{message:'You have no credits remaining. Add credits to continue using the API at https://platform.openai.com/settings/organization/billing/.',code:'insufficient_quota'}}));}
  res.writeHead(200,{'content-type':'text/event-stream'});
  res.end('data: '+JSON.stringify({choices:[{delta:{content:'تمام'}}]})+'\n\ndata: [DONE]\n\n');});});
 await new Promise(r=>mock6.listen(0,'127.0.0.1',r));
 const mock6Base='http://127.0.0.1:'+mock6.address().port+'/v1';
 const ncAgent=await api('/api/agents','POST',{service:'chatgpt',name:'بدون رصيد',
  api_key:'sk-mock6',base_url:mock6Base,model:'gpt-4o-mini'},T);
 const ncConv=await api('/api/conversations','POST',{title:'رصيد',agent_ids:[ncAgent.j.id]},T);
 await api('/api/conversations/'+ncConv.j.id+'/messages','POST',{text:'@بدون رصيد اهلا'},T);
 await sleep(700);
 await api('/api/conversations/'+ncConv.j.id+'/messages','POST',{text:'@بدون رصيد تاني'},T);
 await sleep(700);
 const ncMsgs=await api('/api/conversations/'+ncConv.j.id+'/messages','GET',null,T);
 const ncErrs=ncMsgs.j.filter(m=>m.sender_type==='system');
 ok('v6 no-credit short message once (deduped)',ncErrs.length===1
  &&ncErrs[0].text.includes('مفيش رصيد')&&ncErrs[0].text.length<200);
 const ncList=await api('/api/agents','GET',null,T);
 const ncSeen=ncList.j.find(a=>a.id===ncAgent.j.id);
 ok('v6 not Online when no credit',ncSeen.status==='no_credit'
  &&ncSeen.connection_state==='no_credit'&&ncSeen.health==='no_credit');
 // claude model auto-pick from account list
 const clAgent=await api('/api/agents','POST',{service:'claude',name:'كلود وهمي',
  api_key:'sk-ant-mock',base_url:mock6Base,model:'claude-sonnet-4-5'},T);
 const clTest=await api('/api/agents/'+clAgent.j.id+'/test','POST',{},T);
 ok('v6 claude picks available sonnet from account',clTest.j.ok===true
  &&clTest.j.model==='claude-sonnet-5-6'&&clTest.j.model_changed===true);
 const clList=await api('/api/agents','GET',null,T);
 ok('v6 picked model saved',clList.j.find(a=>a.id===clAgent.j.id).model==='claude-sonnet-5-6');
 mock6.close();
 ok('v6 web real logos + topbar shortcuts + enter hint',
  appJs.includes('SERVICE_LOGOS')&&appJs.includes('logoSvg')
  &&indexHtml.includes('topbar-actions')&&indexHtml.includes('logo.png')
  &&indexHtml.includes('Shift+Enter')&&appJs.includes("ev.key === 'Enter' && !ev.shiftKey"));
 const dartMain=fs.readFileSync(path.join(__dirname,'..','flutter','lib','main.dart'),'utf8');
 ok('v6 flutter real logos + enter/shift-enter + approved icon',
  dartMain.includes('kServiceLogoPaths')&&dartMain.includes('BrandLogo')
  &&dartMain.includes('isShiftPressed')&&dartMain.includes("assets/logo.png")
  &&dartMain.includes('مفيش رصيد'));


 // ===== v7: every catalog linking path (mock providers, fake keys only) =====
 let geminiSeen=null;
 const mockAll=http.createServer((req,res)=>{let d='';req.on('data',c=>d+=c);req.on('end',()=>{
  if(req.headers['x-goog-api-key'])geminiSeen={url:req.url,header:req.headers['x-goog-api-key']};
  if(req.url.endsWith('/models')){res.writeHead(200,{'content-type':'application/json'});
   return res.end(JSON.stringify({data:[],models:[]}));}
  if(req.url.includes(':generateContent')){res.writeHead(200,{'content-type':'application/json'});
   return res.end(JSON.stringify({candidates:[{content:{parts:[{text:'ok'}]}}]}));}
  if(req.url.endsWith('/messages')){res.writeHead(200,{'content-type':'application/json'});
   return res.end(JSON.stringify({content:[{type:'text',text:'ok'}]}));}
  res.writeHead(200,{'content-type':'application/json'});
  res.end(JSON.stringify({choices:[{message:{content:'ok'}}]}));});});
 await new Promise(r=>mockAll.listen(0,'127.0.0.1',r));
 const mockAllBase='http://127.0.0.1:'+mockAll.address().port+'/v1';
 let apiOk=0,apiTotal=0,bridgeOk=0,bridgeTotal=0;
 for(const svc of catalog){
  if(svc.method==='api'||svc.method==='both'){
   apiTotal++;
   const created=await api('/api/agents','POST',{service:svc.id,type:'api',
    name:'v7-'+svc.id,api_key:'fake-key-'+svc.id,base_url:mockAllBase,
    model:svc.default_model||'mock-model'},T);
   if(created.status!==201){console.log('v7 create failed',svc.id,created.status,created.j);continue;}
   const tested=await api('/api/agents/'+created.j.id+'/test','POST',{},T);
   if(tested.j.ok===true&&tested.j.connection_state==='connected')apiOk++;
   else console.log('v7 test failed',svc.id,tested.j);
  }
  if(svc.method==='bridge'||svc.method==='both'){
   bridgeTotal++;
   const created=await api('/api/agents','POST',{service:svc.id,type:'bridge',name:'v7b-'+svc.id},T);
   if(created.status===201&&created.j.connect_message
    &&created.j.connect_message.includes('/api/bridge/poll'))bridgeOk++;
   else console.log('v7 bridge failed',svc.id,created.status,created.j);
  }
 }
 ok('v7 all API catalog services link+test via mock ('+apiOk+'/'+apiTotal+')',apiOk===apiTotal&&apiTotal>50);
 ok('v7 all bridge catalog services connect message ('+bridgeOk+'/'+bridgeTotal+')',bridgeOk===bridgeTotal&&bridgeTotal>30);
 ok('v7 Gemini key sent in x-goog-api-key header, not URL',!!geminiSeen
  &&geminiSeen.header==='fake-key-gemini'&&!geminiSeen.url.includes('fake-key'));
 mockAll.close();
 // idempotency: retry after a gateway 502 must not duplicate agent/message
 const idemHeaders={'content-type':'application/json',Authorization:'Bearer '+T,'Idempotency-Key':'v7-agent-retry-1'};
 const idem1=await fetch(B+'/api/agents',{method:'POST',headers:idemHeaders,
  body:JSON.stringify({service:'gemini',type:'api',name:'Gemini retry',api_key:'AIza-fake'})}).then(r=>r.json());
 const idem2=await fetch(B+'/api/agents',{method:'POST',headers:idemHeaders,
  body:JSON.stringify({service:'gemini',type:'api',name:'Gemini retry',api_key:'AIza-fake'})}).then(r=>r.json());
 ok('v7 agent create idempotent on retry',idem1.id===idem2.id&&idem2.deduped===true);
 const msg1=await api('/api/conversations/'+conv.j.id+'/messages','POST',
  {text:'رسالة retry',client_id:'v7-msg-retry-1'},T);
 const msg2=await api('/api/conversations/'+conv.j.id+'/messages','POST',
  {text:'رسالة retry',client_id:'v7-msg-retry-1'},T);
 ok('v7 message send idempotent on retry',msg1.j.id===msg2.j.id&&msg2.j.deduped===true);
 // raw streaming upload (any type/size, no base64) + range download
 const big=Buffer.alloc(5*1024*1024,7);
 const rawUp=await fetch(B+'/api/files/raw?conversation_id='+conv.j.id+'&name='+encodeURIComponent('كبير.bin'),
  {method:'POST',headers:{Authorization:'Bearer '+T,'content-type':'application/octet-stream'},body:big});
 const rawJson=await rawUp.json();
 ok('v7 raw streaming upload 5MB + sha256',rawUp.status===201&&rawJson.size===big.length&&!!rawJson.sha256);
 const rangeDl=await fetch(B+'/api/files/'+rawJson.id+'/download',
  {headers:{Authorization:'Bearer '+T,Range:'bytes=0-9'}});
 ok('v7 download range 206',rangeDl.status===206&&(await rangeDl.arrayBuffer()).byteLength===10);
 const outsiderUp=await fetch(B+'/api/files/raw?conversation_id='+conv.j.id+'&name=x.bin',
  {method:'POST',headers:{Authorization:'Bearer '+outsider},body:Buffer.from('x')});
 ok('v7 raw upload outsider blocked',outsiderUp.status===403);
 const health7=await (await fetch(B+'/api/health')).json();
 ok('v10 health version',health7.version==='1.10.0');

 // ===== v8: bridge schedules/reminders + approvals warning =====
 const bridgeFetch=async(code,path,method='GET',body)=>{const r=await fetch(B+path,
  {method,headers:{'content-type':'application/json','X-Agent-Code':code},
   body:body?JSON.stringify(body):undefined});
  return{status:r.status,j:await r.json().catch(()=>({}))};};
 ok('v8 connect message explains schedules + approval warning, generic',
  museAgent.j.connect_message.includes('/api/bridge/schedules')
  &&museAgent.j.connect_message.includes('approval_decision')
  &&museAgent.j.connect_message.includes('تاب Approvals')
  &&museAgent.j.connect_message.includes('بادج')
  &&museAgent.j.connect_message.includes('تنبيه صوتي')
  &&museAgent.j.connect_message.includes('ما تبعتش رسالة شات')
  &&museAgent.j.connect_message.includes('ما تتنفذش على طول')
  &&museAgent.j.connect_message.includes('reminder')
  &&!museAgent.j.connect_message.includes('زياد'));
 const bSched=await bridgeFetch(bridge.j.link_code,'/api/bridge/schedules','POST',
  {conversation_id:conv.j.id,title:'تذكير بريدج',text:'اشرب مية',kind:'reminder',
   run_at:new Date(Date.now()+800).toISOString()});
 ok('v8 bridge creates reminder schedule',bSched.status===201
  &&bSched.j.conversation_id===conv.j.id&&bSched.j.kind==='reminder'
  &&bSched.j.created_by_agent_id===bridge.j.id);
 const uSched=await api('/api/schedules','POST',{title:'تذكير مستخدم',kind:'reminder',
  conversation_id:conv.j.id,text:'قوم اتحرك',run_at:new Date(Date.now()+800).toISOString()},T);
 ok('v8 user reminder schedule kind',uSched.status===201&&uSched.j.kind==='reminder');
 const bList=await bridgeFetch(bridge.j.link_code,'/api/bridge/schedules');
 ok('v8 bridge lists own schedules',bList.status===200
  &&bList.j.some(x=>x.id===bSched.j.id&&x.conversation_id===conv.j.id));
 ok('v8 bridge schedule in non-member conv blocked',
  (await bridgeFetch(bridge.j.link_code,'/api/bridge/schedules','POST',
   {conversation_id:convNoBridge.j.id,text:'x',run_at:new Date(Date.now()+60000).toISOString()})).status===403);
 ok('v8 bridge schedule list non-member conv blocked',
  (await bridgeFetch(bridge.j.link_code,'/api/bridge/schedules?conversation_id='+convNoBridge.j.id)).status===403);
 ok('v8 bridge schedule in the past rejected',
  (await bridgeFetch(bridge.j.link_code,'/api/bridge/schedules','POST',
   {conversation_id:conv.j.id,text:'فات',run_at:new Date(Date.now()-3600000).toISOString()})).status===400);
 ok('v8 bridge schedule bad repeat rejected',
  (await bridgeFetch(bridge.j.link_code,'/api/bridge/schedules','POST',
   {conversation_id:conv.j.id,text:'x',repeat_minutes:0,
    run_at:new Date(Date.now()+60000).toISOString()})).status===400);
 const bSched2=await bridgeFetch(bridge.j.link_code,'/api/bridge/schedules','POST',
  {conversation_id:conv.j.id,title:'هيتمسح',text:'امسحني',
   run_at:new Date(Date.now()+3600000).toISOString()});
 ok('v8 bridge cannot delete another agent schedule',
  (await bridgeFetch(bridge2.j.link_code,'/api/bridge/schedules/'+bSched2.j.id,'DELETE')).status===404);
 ok('v8 bridge deletes own schedule',
  (await bridgeFetch(bridge.j.link_code,'/api/bridge/schedules/'+bSched2.j.id,'DELETE')).status===200
  &&!(await bridgeFetch(bridge.j.link_code,'/api/bridge/schedules')).j.some(x=>x.id===bSched2.j.id));
 const ownerScheds=await api('/api/schedules','GET',null,T);
 ok('v8 owner sees bridge-created schedule with creator',
  ownerScheds.j.some(x=>x.id===bSched.j.id&&x.created_by_agent_id===bridge.j.id));
 await sleep(6500);
 const msgsRem=await api('/api/conversations/'+conv.j.id+'/messages','GET',null,T);
 ok('v8 reminder appears in conversation at its time',
  msgsRem.j.some(m=>m.sender_type==='system'&&m.text.includes('⏰ تذكير: تذكير بريدج')
   &&m.text.includes('اشرب مية'))
  &&msgsRem.j.some(m=>m.text.includes('⏰ تذكير: تذكير مستخدم')));
 ok('v8 reminder does not route agents',
  !msgsRem.j.some(m=>m.sender_type==='agent'&&m.text.includes('استلمت')&&m.text.includes('قوم اتحرك')));
 const pollRem=await bridgeFetch(bridge.j.link_code,'/api/bridge/poll');
 ok('v8 reminder delivered to creating agent via poll',
  pollRem.j.messages.some(m=>m.kind==='reminder'&&m.text.includes('اشرب مية')));
 const notifsRem=await api('/api/notifications','GET',null,T);
 ok('v8 reminder notification',notifsRem.j.some(n=>n.type==='reminder'&&n.conv_id===conv.j.id));
 // approvals: warning in chat before waiting + decision back to agent
 const pendingBefore=(await api('/api/approvals/pending-count','GET',null,T)).j.approvals_pending;
 const apprEventsBefore=events.length;
 const bAppr=await bridgeFetch(bridge.j.link_code,'/api/bridge/approval','POST',
  {conversation_id:conv.j.id,title:'نشر مقال تجريبي',detail:'هينشر على الموقع',kind:'publish'});
 ok('v8 bridge approval created pending + count',bAppr.status===201
  &&bAppr.j.status==='pending'&&bAppr.j.approvals_pending===pendingBefore+1);
 await sleep(400);
 const apprEvent=events.slice(apprEventsBefore).find(e=>e.type==='approval'
  &&e.approval&&e.approval.id===bAppr.j.id);
 ok('v8 approval WS event for Approvals badge+sound',!!apprEvent
  &&apprEvent.alert.tab==='approvals'&&apprEvent.alert.badge===true
  &&apprEvent.alert.sound===true&&apprEvent.approvals_pending===pendingBefore+1);
 ok('v8 approval notification event carries pending count',
  events.slice(apprEventsBefore).some(e=>e.type==='notification'
   &&e.notification.type==='approval'&&e.approvals_pending===pendingBefore+1));
 ok('v8 approvals pending-count endpoint',
  (await api('/api/approvals/pending-count','GET',null,T)).j.pending_count===pendingBefore+1);
 const msgsAppr=await api('/api/conversations/'+conv.j.id+'/messages','GET',null,T);
 ok('v8 approval alert is NOT a chat message',
  !msgsAppr.j.some(m=>m.text.includes('مستني موافقة')
   ||m.text.includes('نشر مقال تجريبي')));
 const bApprDup=await bridgeFetch(bridge.j.link_code,'/api/bridge/approval','POST',
  {conversation_id:conv.j.id,title:'نشر مقال تجريبي',detail:'هينشر على الموقع',kind:'publish'});
 ok('v8 duplicate pending approval deduped',bApprDup.status===200
  &&bApprDup.j.id===bAppr.j.id&&bApprDup.j.deduped===true);
 ok('v8 bridge approval in non-member conv blocked',
  (await bridgeFetch(bridge.j.link_code,'/api/bridge/approval','POST',
   {conversation_id:convNoBridge.j.id,title:'x'})).status===403);
 const decideEventsBefore=events.length;
 const decide=await api('/api/approvals/'+bAppr.j.id+'/decide','POST',{decision:'approved'},T);
 ok('v8 approval decide returns approval + pending back down',decide.status===200
  &&decide.j.approval.status==='approved'
  &&decide.j.approvals_pending===pendingBefore);
 await sleep(400);
 ok('v8 approval_decided WS event updates Approvals badge',
  events.slice(decideEventsBefore).some(e=>e.type==='approval_decided'
   &&e.approvals_pending===pendingBefore&&e.alert.tab==='approvals'));
 ok('v8 second decide conflict 409',
  (await api('/api/approvals/'+bAppr.j.id+'/decide','POST',{decision:'rejected'},T)).status===409);
 const pollDecision=await bridgeFetch(bridge.j.link_code,'/api/bridge/poll');
 ok('v8 approval decision delivered to agent via poll',
  pollDecision.j.messages.some(m=>m.kind==='approval_decision'&&m.text.includes('approved')));
 const msgsDecided=await api('/api/conversations/'+conv.j.id+'/messages','GET',null,T);
 ok('v8 approval decision is NOT a chat message',
  !msgsDecided.j.some(m=>m.text.includes('اتوافق على: نشر مقال تجريبي')));
 ok('v8 bridge code in URL query rejected (header only)',
  (await fetch(B+'/api/bridge/poll?code='+bridge.j.link_code)).status===401);

 // ===== v8: notifications badge backend =====
 ok('v8 WS hello carries badge counts',events.some(e=>e.type==='hello'
  &&typeof e.unread_count==='number'&&typeof e.conversations_unread==='number'
  &&typeof e.approvals_pending==='number'));
 const badge=await api('/api/notifications/unread-count','GET',null,T);
 ok('v8 unread-count endpoint',badge.status===200&&badge.j.unread_count>=1
  &&badge.j.badge_count===badge.j.unread_count
  &&typeof badge.j.conversations_unread==='number'
  &&typeof badge.j.approvals_pending==='number');
 const unreadList=await api('/api/notifications?unread=1&limit=5','GET',null,T);
 ok('v8 notifications unread filter + limit',unreadList.j.length>=1
  &&unreadList.j.length<=5&&unreadList.j.every(n=>n.is_read===0));
 const eventsBefore=events.length;
 const readAll=await api('/api/notifications/read-all','POST',{},T);
 await sleep(400);
 ok('v8 read-all returns + broadcasts zero badge',readAll.j.unread_count===0
  &&events.slice(eventsBefore).some(e=>e.type==='notifications_badge'&&e.unread_count===0)
  &&(await api('/api/notifications/unread-count','GET',null,T)).j.unread_count===0);

 // ===== v8: group photo =====
 const png=Buffer.from([0x89,0x50,0x4e,0x47,0x0d,0x0a,0x1a,0x0a,1,2,3,4,5,6]);
 const photoUp=await fetch(B+'/api/conversations/'+conv.j.id+'/photo',
  {method:'POST',headers:{Authorization:'Bearer '+T,'content-type':'image/png'},body:png});
 const photoJson=await photoUp.json();
 ok('v8 group photo upload raw',photoUp.status===201&&photoJson.has_photo===true
  &&photoJson.mime==='image/png'&&photoJson.photo_url.includes('/photo?v='));
 ok('v8 plain member cannot change group photo',
  (await fetch(B+'/api/conversations/'+conv.j.id+'/photo',
   {method:'POST',headers:{Authorization:'Bearer '+T2,'content-type':'image/png'},body:png})).status===403);
 ok('v8 fake image (magic bytes) rejected',
  (await fetch(B+'/api/conversations/'+conv.j.id+'/photo',
   {method:'POST',headers:{Authorization:'Bearer '+T,'content-type':'image/png'},
    body:Buffer.from('<svg onload=alert(1)>')})).status===400);
 const bigPhoto=Buffer.alloc(1048577);png.copy(bigPhoto);
 ok('v8 oversized photo rejected 413',
  (await fetch(B+'/api/conversations/'+conv.j.id+'/photo',
   {method:'POST',headers:{Authorization:'Bearer '+T,'content-type':'image/png'},
    body:bigPhoto})).status===413);
 const photoGet=await fetch(B+'/api/conversations/'+conv.j.id+'/photo',
  {headers:{Authorization:'Bearer '+T2}});
 const photoBytes=Buffer.from(await photoGet.arrayBuffer());
 ok('v8 member fetches group photo',photoGet.status===200
  &&photoGet.headers.get('content-type')==='image/png'&&photoBytes.equals(png)
  &&!!photoGet.headers.get('etag'));
 ok('v8 photo ETag 304',(await fetch(B+'/api/conversations/'+conv.j.id+'/photo',
  {headers:{Authorization:'Bearer '+T2,'if-none-match':photoGet.headers.get('etag')}})).status===304);
 ok('v8 outsider photo blocked',(await api('/api/conversations/'+conv.j.id+'/photo','GET',null,outsider)).status===404);
 const mePhoto=await api('/api/me','GET',null,T);
 const convPhoto=mePhoto.j.conversations.find(c=>c.id===conv.j.id);
 ok('v8 conversation carries photo_url, no path leak',!!convPhoto
  &&convPhoto.has_photo===true&&convPhoto.photo_url.includes('/photo?v=')
  &&!('photo_path' in convPhoto));
 const jpeg=Buffer.from([0xff,0xd8,0xff,0xe0,1,2,3,4]);
 const photoB64=await api('/api/conversations/'+conv.j.id+'/photo','POST',
  {data_base64:jpeg.toString('base64')},T);
 ok('v8 group photo upload base64 JSON',photoB64.status===201&&photoB64.j.mime==='image/jpeg');
 ok('v8 group photo delete',(await api('/api/conversations/'+conv.j.id+'/photo','DELETE',null,T)).status===200
  &&(await api('/api/conversations/'+conv.j.id+'/photo','GET',null,T)).status===404
  &&(await api('/api/me','GET',null,T)).j.conversations
    .find(c=>c.id===conv.j.id).has_photo===false);

 // ===== v8: Gemini slow / hang / retry / partial (mock, fake key) =====
 const geminiCounts={};
 const gemChunk=t=>'data: '+JSON.stringify(
  {candidates:[{content:{parts:[{text:t}]}}]})+'\n\n';
 const mockGemini=http.createServer((req,res)=>{let d='';req.on('data',c=>d+=c);
  req.on('end',()=>{
   const model=decodeURIComponent((req.url.split('/models/')[1]||'').split(':')[0]);
   geminiCounts[model]=(geminiCounts[model]||0)+1;
   if(model==='gemini-hang')return; // never responds
   if(model==='gemini-flaky'&&geminiCounts[model]===1){
    res.writeHead(503,{'content-type':'application/json'});
    return res.end(JSON.stringify({error:{message:'overloaded',status:'UNAVAILABLE'}}));}
   res.writeHead(200,{'content-type':'text/event-stream'});
   if(model==='gemini-slow'){
    const first=gemChunk('جزء١ ');
    setTimeout(()=>{res.write(first.slice(0,20)); // split mid-line on purpose
     setTimeout(()=>res.write(first.slice(20)),150);},1200);
    setTimeout(()=>res.write(gemChunk('جزء٢ ')),2200);
    setTimeout(()=>{res.write(gemChunk('جزء٣'));res.end();},3000);
   }else if(model==='gemini-stall'){
    res.write(gemChunk('بداية الرد ')); // then stalls forever
   }else{res.write(gemChunk('بعد إعادة المحاولة'));res.end();}
  });});
 await new Promise(r=>mockGemini.listen(0,'127.0.0.1',r));
 const gemBase='http://127.0.0.1:'+mockGemini.address().port+'/v1beta';
 const waitFor=async(fn,timeoutMs)=>{const t0=Date.now();
  while(Date.now()-t0<timeoutMs){const v=await fn();if(v)return v;await sleep(250);}
  return null;};
 const gemAgent=async(name,model)=>{
  const a=await api('/api/agents','POST',{service:'gemini',type:'api',name,
   api_key:'AIza-fake-v8',base_url:gemBase,model},T);
  const c=await api('/api/conversations','POST',{title:name,agent_ids:[a.j.id]},T);
  return{agent:a.j,conv:c.j};};
 const slow=await gemAgent('جيميني بطيء','gemini-slow');
 const demoConv=await api('/api/conversations','POST',{title:'شغل متوازي',agent_ids:[a1.j.id]},T);
 const postT0=Date.now();
 const slowPost=await api('/api/conversations/'+slow.conv.id+'/messages','POST',
  {text:'@جيميني بطيء احكي'},T);
 ok('v8 slow Gemini does not block message POST',slowPost.status===201
  &&Date.now()-postT0<700);
 await api('/api/conversations/'+demoConv.j.id+'/messages','POST',{text:'@نورو شغل تاني'},T);
 const demoDone=await waitFor(async()=>{
  const ms=await api('/api/conversations/'+demoConv.j.id+'/messages','GET',null,T);
  return ms.j.some(m=>m.sender_name==='نورو'&&m.text.includes('شغل تاني'))?ms.j:null;},4000);
 ok('v8 other chat replies while Gemini is slow',!!demoDone);
 const slowDone=await waitFor(async()=>{
  const ms=await api('/api/conversations/'+slow.conv.id+'/messages','GET',null,T);
  const m=ms.j.find(x=>x.sender_type==='agent');
  return m&&m.text==='جزء١ جزء٢ جزء٣'?m:null;},9000);
 ok('v8 slow Gemini streams to a complete reply',!!slowDone);
 const slowDeltas=events.filter(e=>e.type==='delta'&&e.conversation_id===slow.conv.id);
 ok('v8 real streaming deltas over WS',slowDeltas.length>=2
  &&slowDeltas.map(e=>e.text).join('').includes('جزء١'));
 ok('v8 agent_waiting heartbeat while provider is slow',
  events.some(e=>e.type==='agent_waiting'&&e.conversation_id===slow.conv.id
   &&typeof e.elapsed_ms==='number'));
 const flaky=await gemAgent('جيميني متقلب','gemini-flaky');
 await api('/api/conversations/'+flaky.conv.id+'/messages','POST',{text:'@جيميني متقلب سلام'},T);
 const flakyDone=await waitFor(async()=>{
  const ms=await api('/api/conversations/'+flaky.conv.id+'/messages','GET',null,T);
  return ms.j.some(m=>m.sender_type==='agent'&&m.text.includes('بعد إعادة المحاولة'))?ms.j:null;},6000);
 ok('v8 smart retry after 503 succeeds',!!flakyDone&&geminiCounts['gemini-flaky']===2);
 const hang=await gemAgent('جيميني معلق','gemini-hang');
 await api('/api/conversations/'+hang.conv.id+'/messages','POST',{text:'@جيميني معلق سلام'},T);
 const hangDone=await waitFor(async()=>{
  const ms=await api('/api/conversations/'+hang.conv.id+'/messages','GET',null,T);
  return ms.j.find(m=>m.sender_type==='system'&&m.text.includes('اتأخر'))||null;},14000);
 ok('v8 hanging Gemini times out with a clear message',!!hangDone
  &&hangDone.text.includes('ما يعلّقش')&&geminiCounts['gemini-hang']===2);
 const stall=await gemAgent('جيميني بيقطع','gemini-stall');
 await api('/api/conversations/'+stall.conv.id+'/messages','POST',{text:'@جيميني بيقطع سلام'},T);
 const stallDone=await waitFor(async()=>{
  const ms=await api('/api/conversations/'+stall.conv.id+'/messages','GET',null,T);
  return ms.j.find(m=>m.sender_type==='agent'&&m.text.includes('بداية الرد'))||null;},9000);
 ok('v8 mid-stream stall saves partial reply marked cut',!!stallDone
  &&stallDone.text.includes('اتقطع'));
 try{mockGemini.closeAllConnections&&mockGemini.closeAllConnections();}catch(e){}
 mockGemini.close();
 // gzip for large JSON (catalog)
 const gzipOk=await new Promise(resolve=>{
  http.get(B+'/api/catalog',{headers:{'accept-encoding':'gzip'}},res=>{
   res.resume();res.on('end',()=>resolve(res.headers['content-encoding']==='gzip'));})
   .on('error',()=>resolve(false));});
 ok('v8 catalog gzip + cache headers',gzipOk===true);


 // ===== v9 =====
 const cat9=await api('/api/catalog');
 const byId=id=>cat9.j.find(x=>x.id===id);
 ok('v9 current default models',byId('gemini').default_model==='gemini-4-hydrogen'
  &&byId('claude').default_model==='claude-sonnet-5-6'
  &&byId('chatgpt').default_model==='gpt-5-mini'
  &&byId('kimi').default_model==='kimi-latest'
  &&byId('cohere').default_model==='command-a');
 ok('v9 creating AI auto-creates solo chat',!!a1.j.conversation_id
  &&(await api('/api/conversations/'+a1.j.conversation_id+'/messages','GET',null,T)).status===200);
 const soloMsg=await api('/api/conversations/'+a1.j.conversation_id+'/messages','POST',
  {text:'افتكر: لوني المفضل أزرق'},T);await sleep(400);
 const mem9=await api('/api/agents/'+a1.j.id+'/memory','GET',null,T);
 ok('v9 auto memory captured',mem9.j.some(x=>x.text.includes('أزرق')));
 const memAdd=await api('/api/agents/'+a1.j.id+'/memory','POST',{text:'بيحب الشاي'},T);
 const memPatch=await api('/api/agents/'+a1.j.id+'/memory/'+memAdd.j.id,'PATCH',{text:'بيحب القهوة'},T);
 ok('v9 memory add/edit',memPatch.j.text.includes('القهوة'));
 ok('v9 memory owner only',(await api('/api/agents/'+a1.j.id+'/memory','GET',null,T2)).status===404);
 ok('v9 memory delete',(await api('/api/agents/'+a1.j.id+'/memory/'+memAdd.j.id,'DELETE',null,T)).status===200);
 const bridgeMem=await fetch(B+'/api/bridge/memory',{method:'POST',
  headers:{'content-type':'application/json','X-Agent-Code':bridge.j.link_code},
  body:JSON.stringify({text:'حقيقة من البريدج'})});
 ok('v9 bridge memory',bridgeMem.status===201);
 // reply + pin + @all
 const baseMsg=await api('/api/conversations/'+conv.j.id+'/messages','POST',{text:'رسالة أصلية للرد'},T);
 const replyMsg=await api('/api/conversations/'+conv.j.id+'/messages','POST',
  {text:'ده رد',reply_to_id:baseMsg.j.id},T);
 ok('v9 reply quote',replyMsg.j.reply_to&&replyMsg.j.reply_to.id===baseMsg.j.id);
 const pin9=await api('/api/messages/'+baseMsg.j.id+'/pin','POST',{},T);
 ok('v9 pin',pin9.j.pinned===true&&!!pin9.j.pinned_at);
 ok('v9 unpin',(await api('/api/messages/'+baseMsg.j.id+'/pin','DELETE',null,T)).j.pinned===false);
 const beforeAll=(await api('/api/conversations/'+conv.j.id+'/messages','GET',null,T)).j.length;
 await api('/api/conversations/'+conv.j.id+'/messages','POST',{text:'@all ردوا كلكم'},T);
 await sleep(700);
 const afterAll=(await api('/api/conversations/'+conv.j.id+'/messages','GET',null,T)).j;
 ok('v9 @all routes to all demo agents',afterAll.some(m=>m.sender_name==='نورو'&&m.text.includes('@all'))
  &&afterAll.some(m=>m.sender_name==='مساعد'&&m.text.includes('@all')));
 // attachments: upload does not auto-send, message carries image
 const png9=Buffer.from([0x89,0x50,0x4e,0x47,0x0d,0x0a,0x1a,0x0a,1,2,3]);
 const up9=await fetch(B+'/api/files/raw?conversation_id='+conv.j.id+'&name=pic.png',
  {method:'POST',headers:{Authorization:'Bearer '+T,'content-type':'image/png'},body:png9});
 const up9j=await up9.json();
 const msgsBeforeAtt=(await api('/api/conversations/'+conv.j.id+'/messages','GET',null,T)).j;
 ok('v9 upload does not auto-send',up9.status===201&&!!up9j.url
  &&!msgsBeforeAtt.some(m=>(m.attachments||[]).some(a=>a.id===up9j.id)));
 const attMsg=await api('/api/conversations/'+conv.j.id+'/messages','POST',
  {text:'',attachment_ids:[up9j.id]},T);
 ok('v9 attachment message without text',attMsg.status===201
  &&attMsg.j.attachments.length===1&&attMsg.j.attachments[0].mime==='image/png');
 const dl9=await fetch(B+attMsg.j.attachments[0].url,{headers:{Authorization:'Bearer '+T}});
 ok('v9 image served inline',dl9.status===200
  &&(dl9.headers.get('content-disposition')||'').startsWith('inline'));
 // vault username
 const sec9=await api('/api/vault','POST',{name:'حساب',kind:'password',username:'ziad-user',value:'pw-hidden-9'},T);
 const vault9=await api('/api/vault','GET',null,T);
 const sec9row=vault9.j.find(x=>x.id===sec9.j.id);
 ok('v9 vault password username, value hidden',sec9row.username==='ziad-user'
  &&!JSON.stringify(vault9.j).includes('pw-hidden-9'));
 const search9=await api('/api/search?q='+encodeURIComponent('رسالة أصلية'),'GET',null,T);
 ok('v9 search carries conversation+message id',search9.j.length>=1
  &&search9.j[0].conversation_id===conv.j.id&&search9.j[0].message_id===search9.j[0].id);
 // model unavailable -> pick available from account list (mock OpenAI-compatible)
 const mock9=http.createServer((req,res)=>{let d='';req.on('data',c=>d+=c);req.on('end',()=>{
  if(req.url.endsWith('/models')){res.writeHead(200,{'content-type':'application/json'});
   return res.end(JSON.stringify({data:[{id:'gemini-4-hydrogen'},{id:'gemini-9-flash'}]}));}
  let model='';try{model=JSON.parse(d).model||decodeURIComponent((req.url.split('/models/')[1]||'').split(':')[0]);}catch(e){}
  if(model!=='gemini-4-hydrogen'){res.writeHead(404,{'content-type':'application/json'});
   return res.end(JSON.stringify({error:{message:'model not found'}}));}
  res.writeHead(200,{'content-type':'text/event-stream'});
  res.write('data: '+JSON.stringify({candidates:[{content:{parts:[{text:'تمام بالموديل الجديد'}]}}]})+'\n\n');res.end();});});
 await new Promise(r=>mock9.listen(0,'127.0.0.1',r));
 const gem9=await api('/api/agents','POST',{service:'gemini',type:'api',name:'جيميني تسعة',
  api_key:'AIza-fake-9',model:'gemini-2.5-flash',
  base_url:'http://127.0.0.1:'+mock9.address().port+'/v1beta'},T);
 await api('/api/conversations/'+gem9.j.conversation_id+'/messages','POST',{text:'سلام'},T);
 const gem9done=await waitFor(async()=>{
  const ms=await api('/api/conversations/'+gem9.j.conversation_id+'/messages','GET',null,T);
  return ms.j.some(m=>m.sender_type==='agent'&&m.text.includes('الموديل الجديد'))?ms.j:null;},8000);
 ok('v9 legacy/unavailable model auto-upgraded and replies',!!gem9done);
 try{mock9.closeAllConnections&&mock9.closeAllConnections();}catch(e){}mock9.close();

 // ===== v10: vision reaches the model + mention-only scheduling (mock Gemini) =====
 let gem10Body=null;
 const runAt10=new Date(Date.now()+2*3600000).toISOString();
 const mock10=http.createServer((req,res)=>{let d='';req.on('data',c=>d+=c);req.on('end',()=>{
  try{gem10Body=JSON.parse(d||'{}');}catch(e){gem10Body=null;}
  res.writeHead(200,{'content-type':'text/event-stream'});
  const txt='شفت الصورة، كتاب مفتوح.\n```ai-team-schedule {"title":"مكالمة اختبار","text":"اتصل للاختبار","run_at":"'
   +runAt10+'","repeat_minutes":null,"kind":"reminder"}```';
  res.write('data: '+JSON.stringify({candidates:[{content:{parts:[{text:txt}]}}]})+'\n\n');res.end();});});
 await new Promise(r=>mock10.listen(0,'127.0.0.1',r));
 const gem10=await api('/api/agents','POST',{service:'gemini',type:'api',name:'جيميني عشرة',
  api_key:'AIza-fake-10',model:'gemini-helium',
  base_url:'http://127.0.0.1:'+mock10.address().port+'/v1beta'},T);
 const conv10=gem10.j.conversation_id;
 const up10=await fetch(B+'/api/files/raw?conversation_id='+conv10+'&name=book.png',
  {method:'POST',headers:{Authorization:'Bearer '+T,'content-type':'image/png'},body:png9});
 const up10j=await up10.json();
 await api('/api/conversations/'+conv10+'/messages','POST',
  {text:'@جيميني عشرة ايه رأيك في الصوره ده وجدولي مكالمة كمان ساعتين',
   attachment_ids:[up10j.id],tz_offset_minutes:120},T);
 const done10=await waitFor(async()=>{
  const ms=await api('/api/conversations/'+conv10+'/messages','GET',null,T);
  return ms.j.some(m=>m.sender_type==='agent'&&m.text.includes('اتجدول في التطبيق'))?ms.j:null;},8000);
 const parts10=((gem10Body&&gem10Body.contents)||[]).flatMap(c=>c.parts||[]);
 ok('v10 image actually sent to Gemini as inlineData',parts10.some(p=>
  p.inlineData&&p.inlineData.mimeType==='image/png'
  &&p.inlineData.data===png9.toString('base64')));
 ok('v10 mentioned API AI creates schedule in app',!!done10
  &&(await api('/api/schedules','GET',null,T)).j.some(s=>
   s.created_by_agent_id===gem10.j.id&&s.title==='مكالمة اختبار'));
 ok('v10 schedule block stripped from visible reply',!!done10
  &&!done10.some(m=>m.sender_type==='agent'&&m.text.includes('ai-team-schedule')));
 const schedCount10=(await api('/api/schedules','GET',null,T)).j
  .filter(s=>s.created_by_agent_id===gem10.j.id).length;
 await api('/api/conversations/'+conv10+'/messages','POST',
  {text:'جدولي مكالمة تانية من غير منشن',tz_offset_minutes:120},T);
 await sleep(1200);
 ok('v10 no schedule without mention',(await api('/api/schedules','GET',null,T)).j
  .filter(s=>s.created_by_agent_id===gem10.j.id).length===schedCount10);
 const notifs10=(await api('/api/notifications','GET',null,T)).j;
 const notifRows10=Array.isArray(notifs10)?notifs10:(notifs10.notifications||[]);
 ok('v10 notifications for AI reply + schedule (solo chat)',
  notifRows10.some(n=>n.type==='message'&&n.title.includes('جيميني عشرة'))
  &&notifRows10.some(n=>n.type==='schedule'&&n.title.includes('مكالمة اختبار')));
 await api('/api/conversations/'+conv10+'/read','POST',{},T);
 const notifs10b=(await api('/api/notifications','GET',null,T)).j;
 const notifRows10b=Array.isArray(notifs10b)?notifs10b:(notifs10b.notifications||[]);
 ok('v10 opening chat clears its message notifications',
  !notifRows10b.some(n=>n.type==='message'&&n.conv_id===conv10&&!n.is_read));
 try{mock10.closeAllConnections&&mock10.closeAllConnections();}catch(e){}mock10.close();

 // ===== v10 privacy: each account's AIs are private; share by code only =====
 const regA=await api('/api/auth/register','POST',{name:'مالك',email:'owner10@test.com',password:'secret1'});
 const TA=regA.j.token;
 const regB=await api('/api/auth/register','POST',{name:'تاني',email:'other10@test.com',password:'secret1'});
 const TB=regB.j.token;
 const regC=await api('/api/auth/register','POST',{name:'تالت',email:'third10@test.com',password:'secret1'});
 const TC=regC.j.token;
 // even asking for legacy 'team' visibility must not expose it to anyone
 const priv10=await api('/api/agents','POST',{name:'جيميني خاص',type:'demo',visibility:'team'},TA);
 ok('v10 team visibility coerced to private',priv10.j.visibility==='private');
 const bAgents0=(await api('/api/agents','GET',null,TB)).j;
 const bMe0=(await api('/api/me','GET',null,TB)).j;
 const bExport0=(await api('/api/export','GET',null,TB)).j;
 ok('v10 other account cannot see owner AI (list/me/export)',
  !bAgents0.some(a=>a.id===priv10.j.id)
  &&!bMe0.agents.some(a=>a.id===priv10.j.id)
  &&!bExport0.agents.some(a=>a.id===priv10.j.id));
 ok('v10 other account cannot read owner AI memory/vault',
  (await api('/api/agents/'+priv10.j.id+'/memory','GET',null,TB)).status===404
  &&(await api('/api/vault','GET',null,TB)).j.length===0);
 // each new account adds its own AI; the owner does not see it either
 const ownB=await api('/api/agents','POST',{name:'مساعد التاني',type:'demo'},TB);
 ok('v10 each account only sees its own AI',
  (await api('/api/agents','GET',null,TB)).j.some(a=>a.id===ownB.j.id)
  &&!(await api('/api/agents','GET',null,TA)).j.some(a=>a.id===ownB.j.id));
 // share by code: owner shares the AI's chat invite code
 const invite10=await api('/api/conversations/'+priv10.j.conversation_id+'/invite-code','GET',null,TA);
 const join10=await api('/api/conversations/join','POST',{code:invite10.j.invite_code},TB);
 ok('v10 join by share code works',join10.status===200);
 ok('v10 AI appears only to the person who joined by code',
  (await api('/api/agents','GET',null,TB)).j.some(a=>a.id===priv10.j.id)
  &&!(await api('/api/agents','GET',null,TC)).j.some(a=>a.id===priv10.j.id));
 await api('/api/conversations/'+priv10.j.conversation_id+'/messages','POST',
  {text:'@جيميني خاص سلام من الحساب التاني'},TB);
 const reply10=await waitFor(async()=>{
  const ms=await api('/api/conversations/'+priv10.j.conversation_id+'/messages','GET',null,TB);
  return ms.j.some(m=>m.sender_name==='جيميني خاص')?ms.j:null;},4000);
 ok('v10 code-joined member can mention the shared AI',!!reply10);

 console.log('\n'+pass+' passed, '+fail+' failed');
 srv.kill();process.exit(fail?1:0);})();
