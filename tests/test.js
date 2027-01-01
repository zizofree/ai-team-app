const {spawn}=require('child_process'),fs=require('fs'),os=require('os'),path=require('path');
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
 console.log('\n'+pass+' passed, '+fail+' failed');
 srv.kill();process.exit(fail?1:0);})();
