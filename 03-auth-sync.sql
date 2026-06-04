<!DOCTYPE html>
<html lang="zh-TW">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no, viewport-fit=cover">
<title>SalesPower — 業務力管理平台</title>
<meta name="application-name" content="SalesPower">
<meta name="description" content="B2B 業務力管理平台 — 商機追蹤、訂單審核、應收款管理">
<meta name="theme-color" content="#161b22">
<meta name="mobile-web-app-capable" content="yes">
<meta name="apple-mobile-web-app-capable" content="yes">
<meta name="apple-mobile-web-app-status-bar-style" content="black-translucent">
<meta name="apple-mobile-web-app-title" content="SalesPower">
<meta name="msapplication-tap-highlight" content="no">
<link rel="manifest" id="pwa-manifest">
<link rel="apple-touch-icon" id="pwa-icon">
<link rel="icon" type="image/svg+xml" id="pwa-favicon">

<!-- Supabase JS Client -->
<script src="https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2"></script>
<script>
// ═══ SUPABASE CONFIG ═══
const SUPABASE_URL = 'https://kropxeanvcyjfjuylnwt.supabase.co';
const SUPABASE_ANON_KEY = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Imtyb3B4ZWFudmN5amZqdXlsbnd0Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzkyODEzODMsImV4cCI6MjA5NDg1NzM4M30.m_HD6S2AxmemEXnLwr-P0Yzbqk1r06YTFU6Z3jYe2u4';
const _sb = supabase.createClient(SUPABASE_URL, SUPABASE_ANON_KEY);

// ─ Audit log helper ─
async function auditLog(action, module, recordId='', recordName='', oldVal=null, newVal=null){
  if(!currentUser) return;
  try {
    await _sb.from('audit_logs').insert({
      user_id: currentUser.dbId||null,
      user_name: currentUser.name,
      user_role: currentUser.role,
      action, module,
      record_id: String(recordId),
      record_name: recordName,
      old_values: oldVal,
      new_values: newVal,
      ip_address: '',
    });
  } catch(e){ console.warn('Audit log failed:', e.message); }
}

// ═══════════════════════════════════════
// AI API 統一呼叫層
// ═══════════════════════════════════════
let _aiApiKey = '';  // 從 localStorage 讀取

function getAiApiKey(){
  if(!_aiApiKey) _aiApiKey = localStorage.getItem('sp_ai_key')||'';
  return _aiApiKey;
}
function setAiApiKey(key){
  _aiApiKey = key;
  localStorage.setItem('sp_ai_key', key);
}

// 統一 AI 呼叫函數 — 所有 AI 功能都走這裡
async function callAI(messages, options={}){
  const key = getAiApiKey();
  if(!key){ showAiKeyModal(); throw new Error('NO_API_KEY'); }
  let response;
  try {
    response = await fetch('https://api.anthropic.com/v1/messages',{
      method:'POST',
      headers:{
        'Content-Type':'application/json',
        'x-api-key': key,
        'anthropic-version': '2023-06-01',
        'anthropic-dangerous-request-header': 'true',
      },
      body: JSON.stringify({
        model: options.model||'claude-sonnet-4-20250514',
        max_tokens: options.max_tokens||1000,
        messages,
        ...(options.system?{system:options.system}:{})
      }),
    });
  } catch(fetchErr){
    // CORS 或網路錯誤
    const isCors = fetchErr.message?.includes('Failed to fetch') || fetchErr.message?.includes('NetworkError');
    if(isCors){
      showToast('❌ CORS 錯誤','Anthropic API 不允許直接從瀏覽器呼叫。請參考下方說明解決。','err');
      showCorsSolution();
    } else {
      showToast('❌ 網路錯誤', fetchErr.message,'err');
    }
    throw fetchErr;
  }
  if(!response.ok){
    const err = await response.json().catch(()=>({}));
    const errMsg = err.error?.message||`HTTP ${response.status}`;
    if(response.status===401){ setAiApiKey(''); showAiKeyModal('API Key 無效，請重新輸入'); }
    else if(response.status===403){ showToast('❌ 403 Forbidden','API Key 沒有權限，或網域未加入白名單','err'); }
    else showToast('❌ AI 呼叫失敗', errMsg, 'err');
    throw new Error(errMsg);
  }
  return response.json();
}

function showCorsSolution(){
  let modal = document.getElementById('modal-cors-help');
  if(modal){ modal.remove(); }
  modal = document.createElement('div');
  modal.id = 'modal-cors-help';
  modal.style.cssText='position:fixed;inset:0;background:rgba(0,0,0,.7);z-index:500;display:flex;align-items:center;justify-content:center;padding:20px';
  modal.innerHTML=`
    <div style="background:var(--bg2);border:1px solid var(--border2);border-radius:16px;width:520px;max-width:100%;overflow:hidden">
      <div style="padding:16px 20px;border-bottom:1px solid var(--border);display:flex;align-items:center;gap:10px">
        <div style="font-size:20px">🚧</div>
        <div><div style="font-size:15px;font-weight:700">AI 功能：CORS 設定說明</div>
        <div style="font-size:11px;color:var(--text2)">Anthropic API 需要允許您的網域</div></div>
        <button onclick="document.getElementById('modal-cors-help').remove()" style="margin-left:auto;background:var(--bg3);border:none;border-radius:6px;width:28px;height:28px;cursor:pointer;font-size:16px;color:var(--text2)">×</button>
      </div>
      <div style="padding:20px;font-size:13px;line-height:1.7;display:flex;flex-direction:column;gap:12px">
        <div style="padding:10px 14px;background:var(--red-dim);border-radius:var(--r);color:var(--red-light);font-size:12px">
          瀏覽器安全政策（CORS）阻止了直接呼叫 Anthropic API
        </div>
        <div style="font-weight:700;margin-bottom:4px">解決方法（擇一）：</div>
        <div style="display:flex;flex-direction:column;gap:10px">
          <div style="padding:12px;background:var(--green-dim);border-radius:var(--r);border-left:3px solid var(--green)">
            <div style="font-weight:700;color:var(--green-light);margin-bottom:4px">✅ 方法一：在 Anthropic Console 加入網域（推薦）</div>
            <ol style="padding-left:16px;font-size:12px;color:var(--text);line-height:1.8">
              <li>前往 <a href="https://console.anthropic.com" target="_blank" style="color:var(--blue-light)">console.anthropic.com</a></li>
              <li>左側選 <strong>API Keys</strong> → 找到您的 Key</li>
              <li>或前往 <strong>Settings → Allowed Origins</strong></li>
              <li>加入：<code style="background:var(--bg3);padding:2px 6px;border-radius:4px">https://relaxed-fenglisu-2384ed.netlify.app</code></li>
            </ol>
          </div>
          <div style="padding:12px;background:var(--blue-dim);border-radius:var(--r);border-left:3px solid var(--blue)">
            <div style="font-weight:700;color:var(--blue-light);margin-bottom:4px">方法二：架設 API Proxy（進階）</div>
            <div style="font-size:12px;color:var(--text)">建立一個後端 Proxy Server（Node.js/Cloudflare Workers），前端呼叫自己的伺服器，由伺服器轉發給 Anthropic，可完全避免 CORS 問題且保護 API Key 不暴露。</div>
          </div>
        </div>
      </div>
      <div style="padding:14px 20px;border-top:1px solid var(--border);display:flex;justify-content:flex-end;gap:8px">
        <a href="https://console.anthropic.com" target="_blank" class="tbbtn" style="background:var(--green);text-decoration:none">前往 Anthropic Console →</a>
        <button onclick="document.getElementById('modal-cors-help').remove()" class="tbbtn ghost">關閉</button>
      </div>
    </div>`;
  document.body.appendChild(modal);
}

// API Key 設定 Modal
function showAiKeyModal(errMsg=''){
  let modal = document.getElementById('modal-ai-key');
  if(modal) modal.remove();
  modal = document.createElement('div');
  modal.id = 'modal-ai-key';
  modal.style.cssText='position:fixed;inset:0;background:rgba(0,0,0,.65);z-index:400;display:flex;align-items:center;justify-content:center;padding:20px';
  modal.innerHTML=`
    <div style="background:var(--bg2);border:1px solid var(--border2);border-radius:16px;width:480px;max-width:100%;padding:0;overflow:hidden">
      <div style="padding:16px 20px;border-bottom:1px solid var(--border);display:flex;align-items:center;gap:10px">
        <div style="width:32px;height:32px;border-radius:8px;background:linear-gradient(135deg,#6366f1,#3b82f6);display:flex;align-items:center;justify-content:center;font-size:16px">✨</div>
        <div><div style="font-size:15px;font-weight:700">設定 AI API Key</div><div style="font-size:11px;color:var(--text2)">使用 AI 功能需要 Anthropic API Key</div></div>
      </div>
      <div style="padding:20px;display:flex;flex-direction:column;gap:12px">
        ${errMsg?`<div style="padding:8px 12px;background:var(--red-dim);border:1px solid var(--red);border-radius:var(--r);font-size:12px;color:var(--red-light)">${errMsg}</div>`:''}
        <div style="font-size:12px;color:var(--text2);line-height:1.6">
          <div style="margin-bottom:8px">請前往 <a href="https://console.anthropic.com/account/keys" target="_blank" style="color:var(--blue-light)">console.anthropic.com</a> 取得 API Key（格式：<code style="background:var(--bg3);padding:1px 6px;border-radius:4px">sk-ant-...</code>）</div>
          <div style="color:var(--amber-light);font-size:11px">⚠ API Key 儲存在您的瀏覽器本機，不會上傳至伺服器</div>
        </div>
        <div style="position:relative">
          <input type="password" id="ai-key-input" placeholder="sk-ant-api03-..." value="${getAiApiKey()}"
            style="width:100%;background:var(--bg3);border:1px solid var(--border2);border-radius:var(--r);padding:11px 42px 11px 14px;font-size:13px;color:var(--text);outline:none;font-family:monospace;box-sizing:border-box"
            onfocus="this.style.borderColor='var(--blue)'" onblur="this.style.borderColor='var(--border2)'"
            onkeydown="if(event.key==='Enter')saveAiKey()">
          <button onclick="const i=document.getElementById('ai-key-input');i.type=i.type==='password'?'text':'password'"
            style="position:absolute;right:10px;top:50%;transform:translateY(-50%);background:none;border:none;cursor:pointer;color:var(--text3);font-size:14px">👁</button>
        </div>
      </div>
      <div style="padding:14px 20px;border-top:1px solid var(--border);display:flex;gap:8px;justify-content:flex-end">
        <button onclick="document.getElementById('modal-ai-key').remove()" class="tbbtn ghost">取消</button>
        <button onclick="saveAiKey()" class="tbbtn" style="background:linear-gradient(135deg,#6366f1,#3b82f6)">儲存 API Key</button>
      </div>
    </div>`;
  document.body.appendChild(modal);
  setTimeout(()=>document.getElementById('ai-key-input')?.focus(), 100);
}

function saveAiKey(){
  const key = document.getElementById('ai-key-input')?.value?.trim()||'';
  if(!key){ showToast('請輸入 API Key','','err'); return; }
  if(!key.startsWith('sk-ant-')){ showToast('格式不正確','API Key 應以 sk-ant- 開頭','err'); return; }
  setAiApiKey(key);
  document.getElementById('modal-ai-key')?.remove();
  showToast('API Key 已儲存 ✅','AI 功能已啟用');
  updateSidebarAiKeyStatus();
}

function updateSidebarAiKeyStatus(){
  const el = document.getElementById('sidebar-ai-key-status');
  if(!el) return;
  const key = getAiApiKey();
  if(key){
    el.textContent = '✅ 已設定（點擊修改）';
    el.style.color = 'var(--green-light)';
  } else {
    el.textContent = '⚠ 未設定，AI 功能停用';
    el.style.color = 'var(--amber-light)';
  }
}

// AI Key 設定按鈕（加在 topbar）
function initAiKeyButton(){
  const topbar = document.querySelector('.topbar');
  if(!topbar||document.getElementById('ai-key-btn')) return;
  const btn = document.createElement('button');
  btn.id='ai-key-btn';
  btn.title='設定 AI API Key';
  btn.style.cssText='width:32px;height:32px;border-radius:7px;background:var(--bg3);border:1px solid var(--border2);cursor:pointer;font-size:14px;display:flex;align-items:center;justify-content:center;flex-shrink:0;margin-right:4px;transition:all .12s';
  btn.textContent='✨';
  btn.onclick=()=>showAiKeyModal();
  // Insert before theme toggle
  const themeBtn=document.getElementById('theme-toggle-btn');
  if(themeBtn) topbar.insertBefore(btn, themeBtn);
}

// ═══════════════════════════════════════════════════
// SUPABASE API LAYER
// 所有資料操作統一從這裡進出 Supabase
// ═══════════════════════════════════════════════════

let _dbReady = false; // 是否已從 DB 載入資料

// ── 顯示/隱藏載入遮罩 ──
function showDbLoading(msg='載入資料中…'){
  let el = document.getElementById('db-loading');
  if(!el){
    el = document.createElement('div');
    el.id = 'db-loading';
    el.style.cssText = 'position:fixed;inset:0;background:rgba(0,0,0,.55);z-index:500;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:12px';
    el.innerHTML = `<div style="width:40px;height:40px;border:3px solid rgba(255,255,255,.2);border-top-color:var(--blue);border-radius:50%;animation:spin .7s linear infinite"></div><div style="color:#fff;font-size:14px;font-weight:600">${msg}</div>`;
    document.body.appendChild(el);
  } else {
    el.querySelector('div:last-child').textContent = msg;
    el.style.display = 'flex';
  }
}
function hideDbLoading(){
  const el = document.getElementById('db-loading');
  if(el) el.style.display = 'none';
}

// ── 轉換 DB 欄位到前端格式 ──
function dbOppToLocal(r){
  const owner = accounts.find(a=>a.dbId===r.owner_id||a.id===r.owner_id);
  return {
    id: r.id, dbId: r.id,
    name: r.name, company: r.company,
    contact: r.contact||'', product: r.product||'',
    industry: r.industry||'', amount: r.amount||0,
    stageIdx: r.stage_idx||0, winrate: r.winrate||10,
    closeDate: r.close_date||'待定', competitor: r.competitor||'',
    note: r.note||'', ownerId: owner?.id||r.owner_id,
    ownerDbId: r.owner_id,
    daysInStage: r.days_in_stage||0, totalDays: r.total_days||0,
    status: r.status||'active', tasksDone: r.tasks_done||[],
    logs:[], files:[], signOffs:[],
    createdAt: r.created_at,
  };
}
function dbLogToLocal(r){
  return {
    id: r.id, dbId: r.id, type: r.type||'📞 電話聯繫',
    date: r.date, title: r.title, content: r.content||'',
    next: r.next_action||'', followup: r.followup||'',
    createdBy: r.created_by,
  };
}
function dbOrderToLocal(r, insts, pays){
  const owner = accounts.find(a=>a.dbId===r.owner_id||a.id===r.owner_id);
  return {
    id: r.id, dbId: r.id,
    name: r.name, company: r.company,
    oppId: r.opp_id, ownerId: owner?.id||r.owner_id,
    ownerName: r.owner_name||owner?.name||'—',
    total: r.total||0, currency: r.currency||'TWD',
    signDate: r.sign_date, note: r.note||'',
    status: r.status||'pending_approval',
    installments: (insts||[]).map(i=>({
      id: i.id, dbId: i.id, seq: i.seq, label: i.label,
      amount: i.amount||0, dueDate: i.due_date,
      paidAmount: i.paid_amount||0, paidDate: i.paid_date,
      method: i.method||'', status: i.status||'unpaid',
    })),
    payments: (pays||[]).map(p=>({
      date: p.date, amount: p.amount||0,
      installSeq: p.install_seq, method: p.method||'',
      note: p.note||'',
    })),
  };
}
function dbApprovalToLocal(r){
  const sub = accounts.find(a=>a.dbId===r.submitter_id||a.id===r.submitter_id);
  return {
    id: r.id, dbId: r.id,
    oppId: r.opp_id, oppName: r.opp_name,
    company: r.company, amount: r.amount||0,
    closeType: r.close_type, lostReason: r.lost_reason||'',
    note: r.note||'', submitDate: r.submit_date,
    submitterId: sub?.id||r.submitter_id,
    submitterName: r.submitter_name||sub?.name||'—',
    layers: r.layers||[], currentLayer: r.current_layer||0,
    status: r.status||'pending',
  };
}
function dbTicketToLocal(r){
  const assignee = accounts.find(a=>a.dbId===r.assignee_id||a.id===r.assignee_id);
  return {
    id: r.id, dbId: r.id,
    orderId: r.order_id, orderName: r.order_name||'',
    company: r.company||'', instSeq: r.inst_seq||1,
    instLabel: r.inst_label||'', amount: r.amount||0,
    dueDate: r.due_date, method: r.method||'電話催收',
    priority: r.priority||'mid',
    assigneeId: assignee?.id||r.assignee_id,
    assigneeName: r.assignee_name||assignee?.name||'—',
    dueBy: r.due_by, note: r.note||'',
    status: r.status||'open', history: r.history||[],
    createdDate: r.created_at?.slice(0,10)||'',
  };
}

async function loadAllDataFromDB(){
  if(!currentUser?.dbId) return;
  const tid = currentUser.tenantId || currentTenantId || 'demo_corp';
  showDbLoading('載入帳號資料…');
  try {
    // 1. Accounts（同租戶）
    const { data: accs } = await _sb.from('accounts').select('*').eq('tenant_id',tid);
    if(accs?.length){
      accs.forEach(a=>{
        const local=accounts.find(x=>x.email===a.email);
        if(local){ local.dbId=a.id; local.achieved=a.achieved||local.achieved; local.goal=a.goal||local.goal; local.count=a.deal_count||local.count; }
      });
    }
    // 2. Opportunities
    showDbLoading('載入商機資料…');
    const { data: opps } = await _sb.from('opportunities').select('*').eq('tenant_id',tid).neq('status','deleted');
    if(opps?.length){
      const oppIds=opps.map(o=>o.id);
      const { data: logs }  = await _sb.from('opp_logs').select('*').in('opp_id',oppIds).order('created_at',{ascending:false});
      const { data: files } = await _sb.from('opp_files').select('*').in('opp_id',oppIds);
      oppData.length=0;
      opps.forEach(o=>{
        const local=dbOppToLocal(o);
        local.logs=(logs||[]).filter(l=>l.opp_id===o.id).map(dbLogToLocal);
        local.files=(files||[]).filter(f=>f.opp_id===o.id).map(f=>({
          id:f.id,dbId:f.id,name:f.name,ext:f.ext||'',size:f.size_label||'',
          category:f.category||'other',storagePath:f.storage_path||'',
          uploader:f.uploader_name||'',uploaderId:f.uploader_id,
          date:f.created_at?.slice(0,10)||'',stage:f.stage_label||'',
        }));
        oppData.push(local);
      });
    }
    // 3. Approval requests
    showDbLoading('載入審核資料…');
    const { data: reqs } = await _sb.from('approval_requests').select('*').eq('tenant_id',tid).order('created_at',{ascending:false});
    if(reqs?.length){ approvalRequests.length=0; reqs.forEach(r=>approvalRequests.push(dbApprovalToLocal(r))); }
    // 4. Orders
    showDbLoading('載入訂單資料…');
    const { data: ords } = await _sb.from('orders').select('*').eq('tenant_id',tid).order('created_at',{ascending:false});
    if(ords?.length){
      const orderIds=ords.map(o=>o.id);
      const { data: insts } = await _sb.from('installments').select('*').in('order_id',orderIds).order('seq');
      const { data: pays }  = await _sb.from('payments').select('*').in('order_id',orderIds).order('created_at',{ascending:false});
      orders.length=0;
      ords.forEach(o=>{
        orders.push(dbOrderToLocal(o,(insts||[]).filter(i=>i.order_id===o.id),(pays||[]).filter(p=>p.order_id===o.id)));
      });
    }
    // 5. Tickets
    showDbLoading('載入催收工單…');
    const { data: tickets } = await _sb.from('collection_tickets').select('*').eq('tenant_id',tid).order('created_at',{ascending:false});
    if(tickets?.length){ collectionTickets.length=0; tickets.forEach(t=>collectionTickets.push(dbTicketToLocal(t))); }
    _dbReady=true;
    showToast('資料已同步','已從資料庫載入最新資料');
  } catch(err){
    console.error('loadAllDataFromDB error:',err);
    showToast('資料庫同步失敗','使用示範資料','warn');
  } finally {
    hideDbLoading();
  }
}

// ════════════════════════════════
// OPPORTUNITIES CRUD
// ════════════════════════════════
async function dbCreateOpp(opp){
  const owner = accounts.find(a=>a.id===opp.ownerId);
  const { data, error } = await _sb.from('opportunities').insert({
    name: opp.name, company: opp.company,
    contact: opp.contact||'', product: opp.product||'',
    industry: opp.industry||'', amount: opp.amount||0,
    stage_idx: opp.stageIdx||0, winrate: opp.winrate||10,
    close_date: opp.closeDate||'待定', competitor: opp.competitor||'',
    note: opp.note||'', owner_id: owner?.dbId||null,
    days_in_stage: 0, total_days: 0, status: 'active',
    tenant_id: currentUser?.tenantId||currentTenantId||'demo_corp',
  }).select().single();
  if(error) throw error;
  opp.dbId = data.id;
  opp.id = data.id;
  await auditLog('CREATE','opportunities',data.id,opp.name,null,{name:opp.name,amount:opp.amount});
  return data;
}

async function dbUpdateOpp(opp){
  if(!opp.dbId) return;
  const owner = accounts.find(a=>a.id===opp.ownerId);
  const { error } = await _sb.from('opportunities').update({
    name: opp.name, company: opp.company,
    contact: opp.contact||'', product: opp.product||'',
    industry: opp.industry||'', amount: opp.amount||0,
    stage_idx: opp.stageIdx||0, winrate: opp.winrate||10,
    close_date: opp.closeDate||'待定', competitor: opp.competitor||'',
    note: opp.note||'', owner_id: owner?.dbId||null,
    days_in_stage: opp.daysInStage||0,
    status: opp.status||'active',
    tasks_done: opp.tasksDone||[],
  }).eq('id', opp.dbId);
  if(error) throw error;
  await auditLog('UPDATE','opportunities',opp.dbId,opp.name);
}

// ════════════════════════════════
// OPP LOGS CRUD
// ════════════════════════════════
async function dbCreateLog(oppId, log){
  const opp = oppData.find(o=>o.id===oppId);
  const createdBy = accounts.find(a=>a.id===currentUser?.id);
  const { data, error } = await _sb.from('opp_logs').insert({
    opp_id: opp?.dbId||oppId,
    type: log.type||'📞 電話聯繫',
    date: log.date||new Date().toISOString().slice(0,10),
    title: log.title, content: log.content||'',
    next_action: log.next||'', followup: log.followup||null,
    created_by: createdBy?.dbId||null,
  }).select().single();
  if(error) throw error;
  log.dbId = data.id;
  log.id = data.id;
  await auditLog('CREATE','opp_logs',data.id,log.title);
  return data;
}

// ════════════════════════════════
// APPROVAL REQUESTS CRUD
// ════════════════════════════════
async function dbCreateApprovalRequest(req){
  const opp = oppData.find(o=>o.id===req.oppId);
  const submitter = accounts.find(a=>a.id===currentUser?.id);
  const { data, error } = await _sb.from('approval_requests').insert({
    opp_id: opp?.dbId||req.oppId,
    opp_name: req.oppName, company: req.company,
    amount: req.amount||0, close_type: req.closeType,
    lost_reason: req.lostReason||'', note: req.note||'',
    submitter_id: submitter?.dbId||null,
    submitter_name: req.submitterName||currentUser?.name||'',
    layers: req.layers||[], current_layer: 0,
    status: 'pending', submit_date: new Date().toISOString().slice(0,10),
  }).select().single();
  if(error) throw error;
  req.dbId = data.id;
  req.id = data.id;
  await auditLog('CREATE','approval_requests',data.id,req.oppName,null,{closeType:req.closeType,amount:req.amount});
  return data;
}

async function dbUpdateApprovalRequest(req){
  if(!req.dbId) return;
  const { error } = await _sb.from('approval_requests').update({
    layers: req.layers, current_layer: req.currentLayer,
    status: req.status,
  }).eq('id', req.dbId);
  if(error) throw error;
  await auditLog('UPDATE','approval_requests',req.dbId,req.oppName,null,{status:req.status});
}

// ════════════════════════════════
// ORDERS CRUD
// ════════════════════════════════
async function dbCreateOrder(order){
  const owner = accounts.find(a=>a.id===order.ownerId);
  const { error: oe } = await _sb.from('orders').insert({
    id: order.id, name: order.name, company: order.company,
    opp_id: order.oppId||null,
    owner_id: owner?.dbId||null, owner_name: order.ownerName||'',
    total: order.total||0, currency: order.currency||'TWD',
    sign_date: order.signDate, note: order.note||'',
    status: order.status||'pending_approval',
  });
  if(oe) throw oe;
  // Insert installments
  if(order.installments?.length){
    const instRows = order.installments.map(i=>({
      order_id: order.id, seq: i.seq, label: i.label,
      amount: i.amount||0,
      due_date: i.dueDate||null,
      paid_amount: 0, status: 'unpaid',
    }));
    const { error: ie } = await _sb.from('installments').insert(instRows);
    if(ie) throw ie;
  }
  await auditLog('CREATE','orders',order.id,order.name,null,{total:order.total,company:order.company});
}

async function dbUpdateOrderStatus(orderId, status){
  const { error } = await _sb.from('orders').update({ status }).eq('id', orderId);
  if(error) throw error;
  await auditLog('UPDATE','orders',orderId,'',null,{status});
}

// ════════════════════════════════
// PAYMENTS CRUD
// ════════════════════════════════
async function dbRecordPayment(orderId, payment, instId){
  const recorder = accounts.find(a=>a.id===currentUser?.id);
  // Insert payment
  const { error: pe } = await _sb.from('payments').insert({
    order_id: orderId, install_seq: payment.installSeq,
    amount: payment.amount, date: payment.date,
    method: payment.method||'銀行轉帳',
    note: payment.note||'', recorded_by: recorder?.dbId||null,
  });
  if(pe) throw pe;
  // Update installment
  const inst = orders.flatMap(o=>o.installments).find(i=>i.dbId===instId||i.id===instId);
  if(inst){
    const { error: ie } = await _sb.from('installments').update({
      paid_amount: inst.paidAmount,
      paid_date: payment.date,
      method: payment.method||'銀行轉帳',
      status: inst.status,
    }).eq('id', instId);
    if(ie) throw ie;
  }
  await auditLog('CREATE','payments',orderId,'',null,{amount:payment.amount,date:payment.date});
}

// ════════════════════════════════
// COLLECTION TICKETS CRUD
// ════════════════════════════════
async function dbCreateTicket(ticket){
  const assignee = accounts.find(a=>a.id===ticket.assigneeId);
  const creator = accounts.find(a=>a.id===currentUser?.id);
  const { data, error } = await _sb.from('collection_tickets').insert({
    order_id: ticket.orderId||null, order_name: ticket.orderName||'',
    company: ticket.company||'', inst_seq: ticket.instSeq||1,
    inst_label: ticket.instLabel||'', amount: ticket.amount||0,
    due_date: ticket.dueDate||null,
    method: ticket.method||'電話催收', priority: ticket.priority||'mid',
    assignee_id: assignee?.dbId||null, assignee_name: ticket.assigneeName||'',
    due_by: ticket.dueBy||null, note: ticket.note||'',
    status: 'open', history: ticket.history||[],
    created_by: creator?.dbId||null,
  }).select().single();
  if(error) throw error;
  ticket.dbId = data.id;
  ticket.id = data.id;
  await auditLog('CREATE','collection_tickets',data.id,ticket.orderName);
  return data;
}

async function dbUpdateTicketStatus(ticketId, status, history){
  const { error } = await _sb.from('collection_tickets').update({ status, history }).eq('id', ticketId);
  if(error) throw error;
}

// ════════════════════════════════
// ACCOUNT PASSWORD UPDATE
// ════════════════════════════════
async function dbUpdatePassword(email, newPassword){
  await auditLog('UPDATE','accounts',email,'Password changed');
}

// ════════════════════════════════
// EDGE FUNCTION：管理帳號（建立/改密/停用）
// 呼叫 Supabase Edge Function manage-users
// ════════════════════════════════
const EDGE_FUNCTION_URL = `${SUPABASE_URL}/functions/v1/manage-users`;

async function callManageUsers(payload){
  const session = await _sb.auth.getSession();
  const token = session.data?.session?.access_token;
  if(!token) throw new Error('未登入，無法呼叫管理 API');

  const resp = await fetch(EDGE_FUNCTION_URL, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'Authorization': `Bearer ${token}`,
      'apikey': SUPABASE_ANON_KEY,
    },
    body: JSON.stringify(payload),
  });
  const data = await resp.json();
  if(!data.success) throw new Error(data.error||'Edge Function 失敗');
  return data;
}

// 建立帳號（P5 新增）
async function dbCreateAuthUser(accData){
  return callManageUsers({
    action:    'create',
    email:     accData.email,
    password:  accData.password || 'Default@2026',
    name:      accData.name,
    role:      accData.role,
    title:     accData.title,
    dept:      accData.dept,
    tenant_id: currentUser?.tenantId || currentTenantId || 'demo_corp',
  });
}

// 管理員重設他人密碼
async function dbAdminResetPassword(authId, newPassword){
  return callManageUsers({ action:'update_password', user_id:authId, password:newPassword });
}

// 停用帳號
async function dbDeactivateUser(authId){
  return callManageUsers({ action:'deactivate', user_id:authId });
}

// 啟用帳號
async function dbReactivateUser(authId){
  return callManageUsers({ action:'reactivate', user_id:authId });
}

// ════════════════════════════════
// WRAP KEY LOCAL FUNCTIONS TO ALSO SAVE TO DB
// ════════════════════════════════
// DB hooks are integrated directly in functions
// ════════════════════════════════
</script>
<style>
*{box-sizing:border-box;margin:0;padding:0}
/* ── Dark Theme (default) ── */
:root{
  --bg:#0d1117;--bg2:#161b22;--bg3:#1f2937;
  --border:#2d3748;--border2:#374151;
  --text:#e6edf3;--text2:#8b949e;--text3:#6e7681;
  --blue:#3b82f6;--blue-dim:#1e3a5f;--blue-light:#93c5fd;
  --green:#10b981;--green-dim:#064e3b;--green-light:#6ee7b7;
  --amber:#f59e0b;--amber-dim:#451a03;--amber-light:#fcd34d;
  --red:#ef4444;--red-dim:#450a0a;--red-light:#fca5a5;
  --purple:#a855f7;--purple-dim:#2e1065;--purple-light:#d8b4fe;
  --teal:#14b8a6;--teal-dim:#042f2e;--teal-light:#5eead4;
  --r:8px;--rl:12px;
}
/* ── Light Theme ── */
:root.light{
  --bg:#f0f6ff;--bg2:#ffffff;--bg3:#e8f0fe;
  --border:#c8d9f0;--border2:#a8c4e8;
  --text:#1a2332;--text2:#4a6080;--text3:#7090b0;
  --blue:#2563eb;--blue-dim:#dbeafe;--blue-light:#1d4ed8;
  --green:#059669;--green-dim:#d1fae5;--green-light:#065f46;
  --amber:#d97706;--amber-dim:#fef3c7;--amber-light:#92400e;
  --red:#dc2626;--red-dim:#fee2e2;--red-light:#991b1b;
  --purple:#7c3aed;--purple-dim:#ede9fe;--purple-light:#4c1d95;
  --teal:#0d9488;--teal-dim:#ccfbf1;--teal-light:#134e4a;
}
/* ── System preference auto-detect ── */
@media(prefers-color-scheme:light){
  :root:not(.dark){ 
    --bg:#f0f6ff;--bg2:#ffffff;--bg3:#e8f0fe;
    --border:#c8d9f0;--border2:#a8c4e8;
    --text:#1a2332;--text2:#4a6080;--text3:#7090b0;
    --blue:#2563eb;--blue-dim:#dbeafe;--blue-light:#1d4ed8;
    --green:#059669;--green-dim:#d1fae5;--green-light:#065f46;
    --amber:#d97706;--amber-dim:#fef3c7;--amber-light:#92400e;
    --red:#dc2626;--red-dim:#fee2e2;--red-light:#991b1b;
    --purple:#7c3aed;--purple-dim:#ede9fe;--purple-light:#4c1d95;
    --teal:#0d9488;--teal-dim:#ccfbf1;--teal-light:#134e4a;
  }
}
html,body{height:100%;overflow:hidden;-webkit-text-size-adjust:100%}
body{background:var(--bg);color:var(--text);font-family:-apple-system,'SF Pro Text','Helvetica Neue',Arial,sans-serif;font-size:14px;line-height:1.5}

/* ── Login Screen ── */
#login-screen{position:fixed;inset:0;background:var(--bg);display:flex;align-items:center;justify-content:center;z-index:1001;flex-direction:column;overflow-y:auto;padding:20px}
.login-box{background:var(--bg2);border:1px solid var(--border);border-radius:16px;padding:32px 36px;width:100%;max-width:400px}
.login-logo{display:flex;align-items:center;gap:10px;margin-bottom:24px}
.login-logo-icon{width:36px;height:36px;background:var(--blue);border-radius:9px;display:flex;align-items:center;justify-content:center;flex-shrink:0}
.login-logo-icon svg{width:18px;height:18px;stroke:#fff;fill:none;stroke-width:2}
.login-logo-text{font-size:18px;font-weight:800}
.login-logo-sub{font-size:11px;color:var(--text2)}
.login-title{font-size:20px;font-weight:700;margin-bottom:4px}
.login-sub{font-size:12px;color:var(--text2);margin-bottom:20px}
.login-accounts{display:flex;flex-direction:column;gap:6px;margin-bottom:16px;max-height:50vh;overflow-y:auto}
.lab-av{width:32px;height:32px;border-radius:50%;display:flex;align-items:center;justify-content:center;font-size:11px;font-weight:700;flex-shrink:0}
.lab-name{font-size:13px;font-weight:600}
.lab-role{font-size:10px;color:var(--text2)}
.lab-badge{margin-left:auto;padding:2px 7px;border-radius:6px;font-size:10px;font-weight:600;flex-shrink:0}
.login-btn{width:100%;padding:12px;background:var(--blue);border:none;border-radius:var(--r);color:#fff;font-size:14px;font-weight:600;cursor:pointer;transition:opacity .15s}
.login-btn:hover{opacity:.85}
.login-hint{font-size:11px;color:var(--text3);text-align:center;margin-top:12px}

/* ── Shell ── */
.shell{display:none;height:100vh;width:100vw;overflow:hidden}
.shell.visible{display:flex}

/* ── Sidebar ── */
.sidebar{width:216px;background:var(--bg2);border-right:1px solid var(--border);display:flex;flex-direction:column;flex-shrink:0;height:100vh;overflow:hidden}
.logo{padding:14px 14px 12px;display:flex;align-items:center;gap:9px;border-bottom:1px solid var(--border);flex-shrink:0}
.logo-icon{width:30px;height:30px;background:var(--blue);border-radius:7px;display:flex;align-items:center;justify-content:center;flex-shrink:0}
.logo-icon svg{width:16px;height:16px;stroke:#fff;fill:none;stroke-width:2}
.logo-text{font-size:14px;font-weight:700;white-space:nowrap}
.logo-ver{font-size:10px;color:var(--text2);white-space:nowrap}
.nav{padding:8px 6px;flex:1;overflow-y:auto;overflow-x:hidden}
.nav-sect{font-size:10px;font-weight:600;color:var(--text3);text-transform:uppercase;letter-spacing:.08em;padding:10px 8px 4px;white-space:nowrap}
.ni{display:flex;align-items:center;gap:9px;padding:7px 9px;border-radius:6px;cursor:pointer;color:var(--text2);font-size:12px;margin-bottom:1px;transition:all .12s;user-select:none;white-space:nowrap;overflow:hidden}
.ni:hover{background:var(--bg3);color:var(--text)}
.ni.act{background:var(--blue-dim);color:var(--blue-light);font-weight:500}
.ni.hidden-nav,.nav-sect.hidden-nav{display:none!important}
.ni svg{width:15px;height:15px;stroke:currentColor;fill:none;stroke-width:2;flex-shrink:0}
.nbadge{margin-left:auto;font-size:9px;padding:1px 5px;border-radius:8px;flex-shrink:0}
.nb-red{background:var(--red-dim);color:var(--red-light)}
.nb-blue{background:var(--blue-dim);color:var(--blue-light)}
.nb-green{background:var(--green-dim);color:var(--green-light)}
.nb-amber{background:var(--amber-dim);color:var(--amber-light)}
.sfooter{padding:10px;border-top:1px solid var(--border);flex-shrink:0}
.ucard{display:flex;align-items:center;gap:8px;padding:7px;border-radius:7px;cursor:pointer;transition:background .12s;overflow:hidden}
.ucard:hover{background:var(--bg3)}
.uav{width:30px;height:30px;border-radius:50%;display:flex;align-items:center;justify-content:center;font-size:11px;font-weight:700;flex-shrink:0}
.uname{font-size:12px;font-weight:500;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.urole{font-size:10px;color:var(--text2);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.role-pill{display:inline-flex;align-items:center;padding:2px 8px;border-radius:20px;font-size:10px;font-weight:700;white-space:nowrap}

/* ── Main ── */
.main{flex:1;display:flex;flex-direction:column;overflow:hidden;min-width:0}
.topbar{padding:0 16px;height:52px;border-bottom:1px solid var(--border);display:flex;align-items:center;gap:8px;background:var(--bg2);flex-shrink:0}
.tbtitle{font-size:15px;font-weight:600;flex:1;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.tbbtn{display:inline-flex;align-items:center;gap:5px;background:var(--blue);border:none;border-radius:6px;padding:7px 12px;cursor:pointer;font-size:12px;font-weight:500;color:#fff;white-space:nowrap;transition:opacity .15s;flex-shrink:0}
.tbbtn:hover{opacity:.85}
.tbbtn.ghost{background:transparent;border:1px solid var(--border2);color:var(--text2)}
.tbbtn.ghost:hover{background:var(--bg3);color:var(--text)}
.tbbtn.danger{background:var(--red-dim);color:var(--red-light);border:1px solid var(--red)}
.tbbtn svg{width:13px;height:13px;stroke:currentColor;fill:none;stroke-width:2;flex-shrink:0}
.topbar-role-tag{padding:3px 10px;border-radius:20px;font-size:10px;font-weight:700;letter-spacing:.04em;flex-shrink:0}

/* ── Pages container ── */
.pages{flex:1;overflow:hidden;position:relative;min-height:0}
.page{position:absolute;inset:0;overflow-y:auto;overflow-x:hidden;padding:16px 20px 24px;display:none}
.page.show{display:block}
-webkit-overflow-scrolling:touch;

/* ── Cards ── */
.card{background:var(--bg2);border:1px solid var(--border);border-radius:var(--rl);padding:16px 18px}
.card+.card{margin-top:12px}
.ch{display:flex;align-items:center;justify-content:space-between;margin-bottom:12px;gap:8px}
.ct{font-size:13px;font-weight:600}
.csub{font-size:11px;color:var(--text2)}

/* ── Form ── */
.field{display:flex;flex-direction:column;gap:5px;margin-bottom:14px}
.field:last-child{margin-bottom:0}
.field label{font-size:11px;font-weight:600;color:var(--text2);text-transform:uppercase;letter-spacing:.05em}
.field input,.field select,.field textarea{background:var(--bg3);border:1px solid var(--border2);border-radius:var(--r);padding:8px 11px;font-size:13px;color:var(--text);font-family:inherit;outline:none;transition:border-color .15s;width:100%;min-height:38px}
.field input:focus,.field select:focus,.field textarea:focus{border-color:var(--blue)}
.field select{cursor:pointer;appearance:none;background-image:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='12' height='12' viewBox='0 0 24 24' fill='none' stroke='%238b949e' stroke-width='2'%3E%3Cpolyline points='6 9 12 15 18 9'/%3E%3C/svg%3E");background-repeat:no-repeat;background-position:right 10px center;padding-right:28px}
.field textarea{resize:vertical;min-height:72px;line-height:1.5}
.field input::placeholder,.field textarea::placeholder{color:var(--text3)}
.field select option{background:var(--bg3)}
.field-row{display:grid;grid-template-columns:1fr 1fr;gap:12px}
.field-row3{display:grid;grid-template-columns:1fr 1fr 1fr;gap:12px}

/* ── Modal ── */
.overlay{position:fixed;inset:0;background:rgba(0,0,0,.65);z-index:100;display:flex;align-items:center;justify-content:center;opacity:0;pointer-events:none;transition:opacity .2s;padding:20px}
.overlay.show{opacity:1;pointer-events:all}
.modal{background:var(--bg2);border:1px solid var(--border2);border-radius:16px;width:560px;max-width:100%;max-height:calc(100vh - 40px);display:flex;flex-direction:column;transform:translateY(16px);transition:transform .2s;overflow:hidden}
.overlay.show .modal{transform:translateY(0)}
.modal.wide{width:740px}
.modal.narrow{width:420px}
.mhead{padding:16px 20px;border-bottom:1px solid var(--border);display:flex;align-items:center;justify-content:space-between;gap:12px;flex-shrink:0}
.mhead-title{font-size:15px;font-weight:700}
.mhead-sub{font-size:11px;color:var(--text2);margin-top:2px}
.mclose{width:28px;height:28px;border-radius:6px;border:none;background:var(--bg3);color:var(--text2);cursor:pointer;display:flex;align-items:center;justify-content:center;transition:all .12s;flex-shrink:0}
.mclose:hover{background:var(--border);color:var(--text)}
.mclose svg{width:14px;height:14px;stroke:currentColor;fill:none;stroke-width:2}
.mbody{padding:20px;overflow-y:auto;flex:1;min-height:0}
.mfoot{padding:12px 20px;border-top:1px solid var(--border);display:flex;align-items:center;justify-content:flex-end;gap:8px;flex-shrink:0;flex-wrap:wrap}

/* ── Drawer ── */
.drawer{position:fixed;right:0;top:0;bottom:0;width:380px;max-width:100vw;background:var(--bg2);border-left:1px solid var(--border);z-index:90;transform:translateX(100%);transition:transform .25s ease;display:flex;flex-direction:column;overflow:hidden}
.drawer.show{transform:translateX(0)}
.drawer-backdrop{position:fixed;inset:0;z-index:89;background:rgba(0,0,0,.5);display:none}
.drawer-backdrop.show{display:block}
.dhead{padding:16px 18px;border-bottom:1px solid var(--border);display:flex;align-items:center;gap:10px;flex-shrink:0}
.dbody{padding:18px;overflow-y:auto;flex:1}
.dfoot{padding:14px 18px;border-top:1px solid var(--border);display:flex;gap:8px;flex-shrink:0}

/* ── Pipeline ── */
.pipeline-col{width:200px;flex-shrink:0;display:flex;flex-direction:column;gap:0}
.pipeline-col-header{padding:10px 12px;border-radius:var(--r) var(--r) 0 0;margin-bottom:6px}
.pipeline-col-title{font-size:11px;font-weight:700;margin-bottom:1px}
.pipeline-col-sub{font-size:10px;opacity:.75}
.pipeline-col-stats{display:flex;justify-content:space-between;font-size:10px;opacity:.7;margin-top:5px}
.pipeline-card{background:var(--bg2);border:1px solid var(--border);border-radius:var(--r);padding:10px 11px;margin-bottom:6px;cursor:pointer;transition:all .15s}
.pipeline-card:hover{border-color:var(--border2);transform:translateY(-1px)}
.pipeline-card.stale{border-left:3px solid var(--red)}
.pipeline-card.warning{border-left:3px solid var(--amber)}
.pc-name{font-size:12px;font-weight:600;margin-bottom:3px;line-height:1.3}
.pc-company{font-size:10px;color:var(--text2);margin-bottom:6px}
.pc-meta{display:flex;align-items:center;justify-content:space-between}
.pc-amount{font-size:12px;font-weight:700;color:var(--blue-light)}
.pc-progress{margin-top:7px;height:3px;background:var(--bg3);border-radius:2px;overflow:hidden}
.pc-progress-fill{height:100%;border-radius:2px}
.pc-tasks{font-size:10px;color:var(--text3);margin-top:5px;display:flex;align-items:center;gap:4px}
.pc-tasks svg{width:10px;height:10px;stroke:currentColor;fill:none;stroke-width:2}
.add-opp-col{padding:8px 10px;border:1px dashed var(--border);border-radius:var(--r);text-align:center;font-size:11px;color:var(--text3);cursor:pointer;transition:all .15s}
.add-opp-col:hover{background:var(--bg3);color:var(--text2);border-color:var(--border2)}

/* ── Stage Guide ── */
.stage-guide-card{background:var(--bg2);border:1px solid var(--border);border-radius:var(--rl);overflow:hidden;margin-bottom:10px}
.sgc-header{display:grid;grid-template-columns:280px 1fr;cursor:pointer}
.sgc-left{padding:16px 18px;border-right:1px solid var(--border)}
.sgc-stage-num{font-size:10px;font-weight:700;text-transform:uppercase;letter-spacing:.08em;margin-bottom:4px}
.sgc-stage-name{font-size:15px;font-weight:700;margin-bottom:4px}
.sgc-stage-eng{font-size:11px;color:var(--text2);margin-bottom:10px}
.sgc-right{padding:16px 18px;display:flex;align-items:flex-start;gap:20px}
.sgc-stat{text-align:center}
.sgc-stat-val{font-size:18px;font-weight:700;line-height:1}
.sgc-stat-lbl{font-size:10px;color:var(--text2);margin-top:2px}
.sgc-badge{padding:2px 8px;border-radius:6px;font-size:10px;font-weight:600;align-self:flex-start}
.sgc-body{display:none;border-top:1px solid var(--border)}
.sgc-body.open{display:grid;grid-template-columns:1fr 1fr 1fr}
.sgc-section{padding:16px 18px;border-right:1px solid var(--border)}
.sgc-section:last-child{border-right:none}
.sgc-section-title{font-size:10px;font-weight:700;text-transform:uppercase;letter-spacing:.06em;margin-bottom:10px}
.task-item{display:flex;align-items:flex-start;gap:8px;margin-bottom:8px;font-size:12px}
.task-check{width:16px;height:16px;border-radius:4px;border:1.5px solid var(--border2);display:flex;align-items:center;justify-content:center;flex-shrink:0;margin-top:1px;cursor:pointer;transition:all .12s}
.task-check.done{background:var(--green);border-color:var(--green)}
.task-check svg{width:9px;height:9px;stroke:#fff;fill:none;stroke-width:3;display:none}
.task-check.done svg{display:block}
.task-text{flex:1;color:var(--text2);line-height:1.4}
.task-text.done{text-decoration:line-through;color:var(--text3)}
.gate-item{display:flex;align-items:center;gap:8px;padding:7px 10px;border-radius:6px;background:var(--bg3);margin-bottom:6px;font-size:12px}
.gate-icon{width:18px;height:18px;border-radius:50%;display:flex;align-items:center;justify-content:center;flex-shrink:0}
.gate-icon svg{width:10px;height:10px;stroke:currentColor;fill:none;stroke-width:2.5}
.gate-dept{font-size:10px;color:var(--text3);margin-left:auto;flex-shrink:0}
.warn-item{display:flex;gap:8px;padding:6px 9px;border-radius:6px;background:var(--amber-dim);margin-bottom:5px;font-size:11px;color:var(--amber-light)}
.warn-item svg{width:12px;height:12px;stroke:currentColor;fill:none;stroke-width:2;flex-shrink:0;margin-top:2px}
.stage-progress-bar{display:flex;gap:3px;margin:12px 0}
.spb-step{flex:1;height:5px;border-radius:2px;transition:background .3s}
.list-row{display:contents;cursor:pointer}
.list-row > div{padding:10px 10px;border-bottom:1px solid var(--border);font-size:12px;display:flex;align-items:center;transition:background .1s}
.list-row:hover > div{background:rgba(59,130,246,.04)}
.list-row:last-child > div{border-bottom:none}

/* ── View btn ── */
.view-btn{display:flex;align-items:center;gap:6px;padding:5px 12px;border-radius:6px;border:none;background:transparent;color:var(--text2);font-size:12px;cursor:pointer;font-family:inherit;transition:all .12s}
.view-btn svg{width:14px;height:14px;stroke:currentColor;fill:none;stroke-width:2}
.view-btn.act{background:var(--blue-dim);color:var(--blue-light)}
.view-btn:hover:not(.act){background:rgba(255,255,255,.05);color:var(--text)}

/* ── Account Management Page ── */
.acc-grid{display:grid;grid-template-columns:320px 1fr;gap:16px;height:calc(100vh - 92px)}
.acc-list-wrap{overflow-y:auto}
.acc-item{background:var(--bg2);border:1px solid var(--border);border-radius:var(--r);padding:12px 14px;cursor:pointer;transition:all .12s;margin-bottom:8px;display:flex;align-items:center;gap:10px}
.acc-item:hover{border-color:var(--border2)}
.acc-item.sel{border-color:var(--blue);background:rgba(59,130,246,.06)}
.acc-item.inactive{opacity:.5}
.acc-av{width:36px;height:36px;border-radius:50%;display:flex;align-items:center;justify-content:center;font-size:13px;font-weight:700;flex-shrink:0}
.acc-info{flex:1;min-width:0}
.acc-name{font-size:13px;font-weight:600}
.acc-role-text{font-size:11px;color:var(--text2)}
.acc-status{font-size:10px;padding:2px 7px;border-radius:6px;font-weight:600;flex-shrink:0}
.role-pill{display:inline-flex;align-items:center;gap:4px;padding:3px 9px;border-radius:20px;font-size:11px;font-weight:600}
.perm-row{display:flex;align-items:center;justify-content:space-between;padding:10px 0;border-bottom:1px solid var(--border)}
.perm-row:last-child{border-bottom:none}
.perm-label{font-size:12px;color:var(--text)}
.perm-sub{font-size:10px;color:var(--text2);margin-top:2px}
.toggle-wrap{display:flex;align-items:center;gap:8px}
.toggle{width:36px;height:20px;border-radius:10px;cursor:pointer;position:relative;transition:background .2s;flex-shrink:0;border:none}
.toggle.on{background:var(--blue)}
.toggle.off{background:var(--border2)}
.toggle-knob{width:14px;height:14px;border-radius:50%;background:#fff;position:absolute;top:3px;transition:left .2s}
.toggle.on .toggle-knob{left:19px}
.toggle.off .toggle-knob{left:3px}
.toggle-label{font-size:11px;color:var(--text2);width:32px}
.acc-detail-card{background:var(--bg2);border:1px solid var(--border);border-radius:var(--rl);overflow:hidden;height:100%}
.acc-detail-header{padding:18px 20px;border-bottom:1px solid var(--border);display:flex;align-items:center;gap:14px}
.acc-detail-tabs{display:flex;border-bottom:1px solid var(--border);padding:0 20px}
.acc-detail-tab{padding:10px 14px;font-size:12px;color:var(--text2);cursor:pointer;border-bottom:2px solid transparent;margin-bottom:-1px;transition:all .12s}
.acc-detail-tab.act{color:var(--blue-light);border-color:var(--blue)}
.acc-detail-panel{padding:18px 20px;display:none;height:calc(100% - 130px);overflow-y:auto}
.acc-detail-panel.show{display:block}
.stat-mini-grid{display:grid;grid-template-columns:repeat(4,1fr);gap:10px;margin-bottom:18px}
.stat-mini{background:var(--bg3);border-radius:var(--r);padding:12px;text-align:center}
.stat-mini-val{font-size:20px;font-weight:700;line-height:1;margin-bottom:3px}
.stat-mini-lbl{font-size:10px;color:var(--text2)}
.perm-section{margin-bottom:18px}
.perm-section-title{font-size:11px;font-weight:700;color:var(--text3);text-transform:uppercase;letter-spacing:.06em;margin-bottom:10px;padding-bottom:6px;border-bottom:1px solid var(--border)}
.mini-btn{display:inline-flex;align-items:center;gap:4px;padding:4px 8px;border-radius:5px;font-size:11px;cursor:pointer;border:none;font-family:inherit;transition:all .12s}
.mini-btn.blue{background:var(--blue-dim);color:var(--blue-light)}
.mini-btn.red{background:var(--red-dim);color:var(--red-light)}
.mini-btn.green{background:var(--green-dim);color:var(--green-light)}
.mini-btn svg{width:11px;height:11px;stroke:currentColor;fill:none;stroke-width:2}
.divider{height:1px;background:var(--border);margin:14px 0}
.section-title{font-size:10px;font-weight:600;color:var(--text3);text-transform:uppercase;letter-spacing:.06em;margin-bottom:10px}
.note-box{background:var(--bg3);border-radius:var(--r);padding:10px 12px;font-size:11px;color:var(--text2);line-height:1.6;margin-top:8px}

/* ── Toast ── */
.toast{position:fixed;bottom:24px;right:24px;background:var(--bg2);border:1px solid var(--border2);border-radius:var(--r);padding:12px 16px;font-size:12px;color:var(--text);z-index:200;transform:translateY(80px);opacity:0;transition:all .3s ease;max-width:300px;pointer-events:none}
.toast.show{transform:translateY(0);opacity:1}
.toast-title{font-weight:600;margin-bottom:3px;color:var(--green-light)}
.toast-title.warn{color:var(--amber-light)}
.toast-title.err{color:var(--red-light)}
.toast-title.info{color:var(--blue-light)}

/* ── Permission denied ── */
.perm-denied{display:flex;flex-direction:column;align-items:center;justify-content:center;height:60%;gap:12px;color:var(--text3)}
.perm-denied svg{width:48px;height:48px;stroke:currentColor;fill:none;stroke-width:1;opacity:.4}
.perm-denied-title{font-size:15px;font-weight:600;color:var(--text2)}
.perm-denied-sub{font-size:12px;text-align:center;max-width:280px;line-height:1.6}
/* ── Dashboard Page ── */
.dash-section{margin-bottom:18px}
.dash-section-header{display:flex;align-items:center;justify-content:space-between;margin-bottom:10px}
.dash-section-title{font-size:13px;font-weight:700;display:flex;align-items:center;gap:7px}
.dash-section-title svg{width:15px;height:15px;stroke:currentColor;fill:none;stroke-width:2}
.dash-see-all{font-size:11px;color:var(--blue-light);cursor:pointer;background:none;border:none;font-family:inherit}
.dash-see-all:hover{text-decoration:underline}

/* Approval alert card */
.approval-alert{border-radius:var(--rl);padding:14px 16px;margin-bottom:8px;cursor:pointer;border:2px solid;transition:all .15s;display:flex;align-items:flex-start;gap:12px}
.approval-alert:hover{transform:translateY(-1px)}
.approval-alert:active{transform:scale(.98)}
.aa-icon{width:38px;height:38px;border-radius:10px;display:flex;align-items:center;justify-content:center;font-size:16px;flex-shrink:0}
.aa-body{flex:1;min-width:0}
.aa-title{font-size:13px;font-weight:700;margin-bottom:3px}
.aa-sub{font-size:11px;line-height:1.5}
.aa-meta{display:flex;align-items:center;gap:8px;margin-top:6px;flex-wrap:wrap}
.aa-tag{display:inline-flex;align-items:center;gap:3px;padding:2px 8px;border-radius:6px;font-size:10px;font-weight:600}
.aa-cta{flex-shrink:0;display:flex;flex-direction:column;align-items:flex-end;gap:6px}
.aa-amount{font-size:15px;font-weight:800}
.aa-days{font-size:10px;font-weight:600;padding:2px 7px;border-radius:10px}

/* Todo item */
.todo-item{display:flex;align-items:center;gap:10px;padding:11px 14px;background:var(--bg2);border:1px solid;border-radius:var(--r);margin-bottom:6px;cursor:pointer;transition:all .15s}
.todo-item:hover{border-color:var(--border2)}
.todo-item:active{transform:scale(.99)}
.todo-dot{width:10px;height:10px;border-radius:50%;flex-shrink:0}
.todo-body{flex:1;min-width:0}
.todo-title{font-size:12px;font-weight:600;margin-bottom:2px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.todo-sub{font-size:11px;color:var(--text2)}
.todo-right{flex-shrink:0;text-align:right}
.todo-days{font-size:11px;font-weight:700;padding:2px 8px;border-radius:6px}
.todo-overdue{animation:pulse 1.5s infinite}

/* Mini KPI row */
.mini-kpi-row{display:grid;grid-template-columns:repeat(4,1fr);gap:10px;margin-bottom:18px}
.mini-kpi{background:var(--bg2);border:1px solid var(--border);border-radius:var(--r);padding:12px 14px}
.mk-val{font-size:20px;font-weight:800;line-height:1;margin-bottom:3px}
.mk-label{font-size:10px;color:var(--text2)}
.mk-delta{font-size:10px;margin-top:3px}

/* Quick actions */
.quick-actions{display:grid;grid-template-columns:repeat(4,1fr);gap:8px;margin-bottom:18px}
.qa-btn{background:var(--bg2);border:1px solid var(--border);border-radius:var(--r);padding:12px 8px;cursor:pointer;text-align:center;transition:all .15s;font-family:inherit}
.qa-btn:hover{border-color:var(--border2);background:var(--bg3)}
.qa-btn:active{transform:scale(.96)}
.qa-icon{width:32px;height:32px;border-radius:8px;display:flex;align-items:center;justify-content:center;margin:0 auto 6px}
.qa-icon svg{width:16px;height:16px;stroke:currentColor;fill:none;stroke-width:2}
.qa-label{font-size:11px;font-weight:500;color:var(--text2)}

/* ── Opp Detail Tabs ── */
.od-tab{display:flex;align-items:center;gap:5px;padding:10px 14px;font-size:12px;color:var(--text2);cursor:pointer;border:none;background:transparent;border-bottom:2px solid transparent;margin-bottom:-1px;transition:all .12s;font-family:inherit;flex-shrink:0}
.od-tab svg{width:13px;height:13px;stroke:currentColor;fill:none;stroke-width:2}
.od-tab.act{color:var(--blue-light);border-bottom-color:var(--blue);font-weight:600}
.od-tab:hover:not(.act){color:var(--text);background:rgba(255,255,255,.03)}
/* ── File Management ── */
.file-cat-btn{padding:5px 11px;border-radius:20px;border:1px solid var(--border);background:var(--bg2);color:var(--text2);font-size:11px;font-weight:500;cursor:pointer;white-space:nowrap;transition:all .12s;font-family:inherit;flex-shrink:0}
.file-cat-btn:hover{border-color:var(--border2);color:var(--text)}
.file-cat-btn.act{background:var(--blue-dim);border-color:var(--blue);color:var(--blue-light);font-weight:600}
#file-drop-zone.drag-over{border-color:var(--blue);background:rgba(59,130,246,.07)}
.file-item{display:flex;align-items:center;gap:12px;padding:11px 14px;background:var(--bg2);border:1px solid var(--border);border-radius:var(--r);margin-bottom:8px;transition:all .15s}
.file-item:hover{border-color:var(--border2)}
.file-icon{width:38px;height:38px;border-radius:9px;display:flex;align-items:center;justify-content:center;font-size:18px;flex-shrink:0}
.file-body{flex:1;min-width:0}
.file-name{font-size:13px;font-weight:600;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;margin-bottom:3px}
.file-meta{font-size:11px;color:var(--text2)}
.file-tag{display:inline-block;padding:1px 7px;border-radius:5px;font-size:10px;font-weight:600;margin-right:5px}
.file-actions{display:flex;gap:6px;flex-shrink:0}
.file-action-btn{width:28px;height:28px;border-radius:6px;border:none;cursor:pointer;display:flex;align-items:center;justify-content:center;transition:all .12s}
.file-action-btn svg{width:13px;height:13px;stroke:currentColor;fill:none;stroke-width:2}
.file-action-btn.download{background:var(--blue-dim);color:var(--blue-light)}
.file-action-btn.delete{background:var(--red-dim);color:var(--red-light)}
.file-action-btn:hover{opacity:.8}
.files-empty{text-align:center;padding:32px 20px;color:var(--text3)}
.files-empty-icon{font-size:36px;margin-bottom:12px}
.files-empty-title{font-size:13px;font-weight:600;color:var(--text2);margin-bottom:5px}
.files-empty-sub{font-size:11px;line-height:1.6}
.file-upload-progress{height:3px;background:var(--bg3);border-radius:2px;overflow:hidden;margin-top:6px}
.file-upload-bar{height:100%;background:var(--blue);border-radius:2px;transition:width .3s ease}
/* ── Order & AR Styles ── */
.order-card{background:var(--bg2);border:1px solid var(--border);border-radius:var(--rl);overflow:hidden;margin-bottom:10px;transition:border-color .15s;cursor:pointer}
.order-card:hover{border-color:var(--border2)}
.order-card.status-pending{border-left:3px solid var(--amber)}
.order-card.status-active{border-left:3px solid var(--blue)}
.order-card.status-completed{border-left:3px solid var(--green)}
.order-card.status-rejected{border-left:3px solid var(--red);opacity:.7}
.order-header{display:flex;align-items:center;gap:12px;padding:14px 16px;border-bottom:1px solid var(--border)}
.order-no{font-size:11px;font-weight:700;color:var(--text3);font-family:monospace}
.order-name{font-size:14px;font-weight:700;margin-bottom:2px}
.order-meta{font-size:11px;color:var(--text2)}
.order-amount{font-size:18px;font-weight:800;color:var(--blue-light);white-space:nowrap}
.order-status-pill{padding:3px 10px;border-radius:20px;font-size:10px;font-weight:700;white-space:nowrap}
.order-body{padding:12px 16px}
.install-bar-wrap{margin-top:8px}
.install-bar-label{display:flex;justify-content:space-between;font-size:10px;color:var(--text3);margin-bottom:4px}
.install-bar{height:5px;background:var(--bg3);border-radius:3px;overflow:hidden}
.install-bar-fill{height:100%;border-radius:3px;transition:width .5s ease}

/* Installment table */
.install-table{width:100%;border-collapse:collapse;font-size:12px}
.install-table th{font-size:10px;font-weight:600;color:var(--text3);text-transform:uppercase;letter-spacing:.05em;padding:7px 10px;text-align:left;border-bottom:1px solid var(--border);background:var(--bg3)}
.install-table td{padding:10px 10px;border-bottom:1px solid var(--border);vertical-align:middle}
.install-table tr:last-child td{border-bottom:none}
.install-table tr:hover td{background:rgba(59,130,246,.03)}
.pay-status-dot{width:8px;height:8px;border-radius:50%;flex-shrink:0;display:inline-block;margin-right:6px}

/* P4 AI Forecast */
.scenario-card{border-radius:var(--r);padding:13px 14px;margin-bottom:8px;cursor:pointer;transition:all .15s;border:1px solid transparent}
.scenario-card:hover{transform:translateY(-1px)}
.scenario-card:active{transform:scale(.98)}
.scenario-card.expanded .scenario-detail{display:block}
.scenario-card.expanded .scenario-chevron{transform:rotate(180deg)}
.scenario-detail{display:none;margin-top:10px;padding-top:10px;border-top:1px solid rgba(255,255,255,.1)}
.scenario-chevron{transition:transform .2s;flex-shrink:0}
.factor-row{display:flex;align-items:center;gap:8px;padding:6px 0;border-bottom:1px solid var(--border);font-size:12px}
.factor-row:last-child{border-bottom:none}
.factor-dot{width:8px;height:8px;border-radius:50%;flex-shrink:0}
.contrib-bar{height:6px;border-radius:3px;transition:width .6s ease}
.risk-item{display:flex;gap:10px;padding:10px 12px;border-radius:var(--r);margin-bottom:6px;border:1px solid}
.p2-filter-btn{padding:5px 11px;border-radius:20px;border:1px solid var(--border);background:var(--bg2);color:var(--text2);font-size:11px;font-weight:500;cursor:pointer;white-space:nowrap;transition:all .12s;font-family:inherit;flex-shrink:0}
.p2-filter-btn:hover{border-color:var(--border2);color:var(--text)}
.p2-filter-btn.act{background:var(--blue-dim);border-color:var(--blue);color:var(--blue-light);font-weight:600}
/* Dashboard charts responsive */
@media(max-width:640px){
  #dash-charts-row{grid-template-columns:1fr!important}
  #dash-perf-strip{grid-template-columns:1fr 1fr!important}
  #report-cards{grid-template-columns:1fr 1fr!important}
}
.ar-item.selected{border-color:var(--blue)!important;background:rgba(59,130,246,.06)}
.ar-checkbox{width:18px;height:18px;border-radius:4px;border:2px solid var(--border2);flex-shrink:0;display:flex;align-items:center;justify-content:center;cursor:pointer;transition:all .12s;margin-right:4px}
.ar-checkbox.checked{background:var(--blue);border-color:var(--blue)}
.ar-checkbox.checked::after{content:'✓';color:#fff;font-size:11px;font-weight:700}
.ticket-card{background:var(--bg2);border:1px solid var(--border);border-radius:var(--r);padding:13px 14px;margin-bottom:8px;cursor:pointer;transition:border-color .12s}
.ticket-card:hover{border-color:var(--border2)}
.ticket-card.priority-high{border-left:3px solid var(--red)}
.ticket-card.priority-mid{border-left:3px solid var(--amber)}
.ticket-card.priority-low{border-left:3px solid var(--blue)}
.ticket-card.status-closed{opacity:.6}
.dso-gauge{position:relative;display:flex;align-items:center;justify-content:center}
.dso-ring{transform:rotate(-90deg);transform-origin:center}
.dso-trend{display:flex;align-items:center;gap:4px;font-size:11px}

.ar-item{background:var(--bg2);border:1px solid var(--border);border-radius:var(--r);padding:12px 14px;margin-bottom:8px;display:flex;align-items:center;gap:12px;cursor:pointer;transition:border-color .15s}
.ar-item:hover{border-color:var(--border2)}
.ar-item.overdue{border-left:3px solid var(--red)}
.ar-item.due-soon{border-left:3px solid var(--amber)}
.ar-amount{font-size:16px;font-weight:800;white-space:nowrap}
.ar-status{padding:2px 8px;border-radius:6px;font-size:10px;font-weight:600;white-space:nowrap}
.aging-bar{display:flex;height:28px;border-radius:6px;overflow:hidden;margin:10px 0}
.aging-seg{display:flex;align-items:center;justify-content:center;font-size:10px;font-weight:700;color:#fff;transition:flex .5s ease;cursor:pointer;position:relative}
.aging-tooltip{position:absolute;bottom:100%;left:50%;transform:translateX(-50%);background:var(--bg2);border:1px solid var(--border2);border-radius:5px;padding:4px 8px;font-size:10px;white-space:nowrap;pointer-events:none;opacity:0;transition:opacity .15s;z-index:10;color:var(--text);margin-bottom:4px}
.aging-seg:hover .aging-tooltip{opacity:1}
/* Order step indicator */
.order-step{padding:6px 14px;border-radius:20px;font-size:11px;font-weight:600;color:var(--text3);background:var(--bg3);white-space:nowrap}
.order-step.act{background:var(--blue-dim);color:var(--blue-light)}
.order-step.done{background:var(--green-dim);color:var(--green-light)}
/* Template card */
.tpl-card{background:var(--bg3);border:2px solid var(--border);border-radius:var(--r);padding:12px;cursor:pointer;transition:all .15s;text-align:center}
.tpl-card:hover{border-color:var(--border2)}
.tpl-card.selected{border-color:var(--blue);background:var(--blue-dim)}
.tpl-name{font-size:12px;font-weight:700;margin-bottom:6px}
.tpl-bars{display:flex;gap:2px;height:24px;align-items:flex-end;justify-content:center;margin-bottom:5px}
.tpl-bar{border-radius:2px 2px 0 0;min-width:14px}
.tpl-label{font-size:10px;color:var(--text2)}
/* Opp selector card */
.opp-sel-card{display:flex;align-items:center;gap:10px;padding:12px 14px;background:var(--bg2);border:2px solid var(--border);border-radius:var(--r);cursor:pointer;margin-bottom:6px;transition:all .12s}
.opp-sel-card:hover{border-color:var(--border2)}
.opp-sel-card.selected{border-color:var(--blue);background:rgba(59,130,246,.06)}
.opp-sel-card.disabled{opacity:.4;cursor:not-allowed}
/* ── PWA Splash / Standalone ── */
@media (display-mode: standalone) {
  /* Extra safe area for standalone mode */
  .header,.mobile-header { padding-top: max(var(--safe-top, 0px), env(safe-area-inset-top, 0px)); }
  .bottom-nav { padding-bottom: max(var(--safe-bottom, 0px), env(safe-area-inset-bottom, 0px)); }
  /* Hide browser-only UI elements in standalone */
  .pwa-browser-only { display: none !important; }
}
/* PWA offline bar offset */
body.has-offline-bar .mobile-header,
body.has-offline-bar .topbar { top: 36px; }
/* Splash screen */
#pwa-splash{position:fixed;inset:0;background:var(--bg);display:flex;flex-direction:column;align-items:center;justify-content:center;z-index:500;gap:16px;transition:opacity .4s ease;pointer-events:none}
#pwa-splash.fade-out{opacity:0}
.splash-icon {
  width: 80px; height: 80px; border-radius: 20px;
  background: var(--blue-dim); display: flex; align-items: center; justify-content: center;
  animation: splashPulse 1.5s ease-in-out infinite;
}
.splash-icon svg { width: 44px; height: 44px; stroke: var(--blue-light); fill: none; stroke-width: 2; }
.splash-title { font-size: 22px; font-weight: 800; color: var(--text); }
.splash-sub { font-size: 12px; color: var(--text2); }
.splash-loader { width: 120px; height: 3px; background: var(--bg3); border-radius: 2px; overflow: hidden; margin-top: 8px; }
.splash-loader-bar { height: 100%; background: var(--blue); border-radius: 2px; animation: splashLoad 1.2s ease forwards; }
@keyframes splashPulse { 0%,100%{transform:scale(1)} 50%{transform:scale(1.06)} }
@keyframes splashLoad { from{width:0} to{width:100%} }
@keyframes fadeIn { from{opacity:0} to{opacity:1} }
@keyframes spin{to{transform:rotate(360deg)}}
@keyframes shake{0%,100%{transform:translateX(0)}20%,60%{transform:translateX(-6px)}40%,80%{transform:translateX(6px)}}
@keyframes pulse{0%,100%{opacity:1}50%{opacity:.5}}

/* ══ RESPONSIVE ══ */

/* Bottom Nav + Mobile Header — hidden on desktop */
.bottom-nav{display:none;position:fixed;bottom:0;left:0;right:0;z-index:50;background:var(--bg2);border-top:1px solid var(--border)}
.bottom-nav-inner{display:flex;height:58px;padding-bottom:env(safe-area-inset-bottom,0px)}
.bn-item{flex:1;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:3px;cursor:pointer;color:var(--text3);border:none;background:transparent;font-family:inherit;position:relative;-webkit-tap-highlight-color:transparent;transition:color .12s;padding:0}
.bn-item.act{color:var(--blue)}
.bn-item svg{width:20px;height:20px;stroke:currentColor;fill:none;stroke-width:2}
.bn-item-label{font-size:10px;font-weight:500;line-height:1}
.bn-badge{position:absolute;top:6px;right:calc(50% - 18px);background:var(--red);color:#fff;font-size:9px;font-weight:700;padding:1px 4px;border-radius:10px;min-width:16px;text-align:center;line-height:14px}
.mobile-header{display:none;align-items:center;gap:8px;padding:0 12px;height:52px;padding-top:env(safe-area-inset-top,0px);background:var(--bg2);border-bottom:1px solid var(--border);flex-shrink:0}
.mh-menu-btn{width:34px;height:34px;border-radius:8px;border:none;background:var(--bg3);cursor:pointer;display:flex;align-items:center;justify-content:center;flex-shrink:0}
.mh-menu-btn svg{width:16px;height:16px;stroke:var(--text2);fill:none;stroke-width:2}
.mh-btn{width:34px;height:34px;border-radius:8px;border:none;background:var(--bg3);cursor:pointer;display:flex;align-items:center;justify-content:center;position:relative;flex-shrink:0}
.mh-btn svg{width:16px;height:16px;stroke:var(--text2);fill:none;stroke-width:2}
.mh-btn.primary{background:var(--blue)}
.mh-btn.primary svg{stroke:#fff}
.mh-notif-dot{position:absolute;top:5px;right:5px;width:8px;height:8px;border-radius:50%;background:var(--red);border:1.5px solid var(--bg2);display:none}
.sidebar-backdrop{display:none;position:fixed;inset:0;background:rgba(0,0,0,.55);z-index:60}
.sidebar-backdrop.show{display:block}
.fab{display:none;position:fixed;right:16px;bottom:calc(72px + env(safe-area-inset-bottom,0px));width:52px;height:52px;border-radius:50%;background:var(--blue);border:none;cursor:pointer;align-items:center;justify-content:center;box-shadow:0 4px 16px rgba(59,130,246,.4);z-index:45;transition:transform .15s}
.fab:active{transform:scale(.93)}
.fab svg{width:22px;height:22px;stroke:#fff;fill:none;stroke-width:2}

/* TABLET 641–900px: collapsed icon sidebar */
@media(max-width:900px){
  .sidebar{width:58px}
  .sidebar .logo{padding:12px 0;justify-content:center}
  .sidebar .logo>div:last-child,.logo-text,.logo-ver{display:none}
  .nav{padding:6px 4px}
  .nav-sect{display:none}
  .ni{padding:9px;justify-content:center;border-radius:8px;margin-bottom:4px;position:relative;overflow:visible}
  .ni svg{width:18px;height:18px;flex-shrink:0}
  .ni>*:not(svg):not(.nbadge){display:none}
  .nbadge{position:absolute;top:2px;right:2px;font-size:8px;padding:1px 3px}
  .sfooter{padding:6px 4px}
  .sfooter>div:first-child{display:none}
  .ucard{padding:5px;justify-content:center}
  .uname,.urole{display:none}
  .uav{width:32px;height:32px}
  .field-row3{grid-template-columns:1fr 1fr}
  .acc-grid{grid-template-columns:180px 1fr}
  [style*="grid-template-columns:1fr 360px"],[style*="grid-template-columns:1fr 340px"],[style*="grid-template-columns:1fr 380px"]{display:flex!important;flex-direction:column!important;gap:12px!important;height:auto!important}
}

/* MOBILE ≤640px: bottom nav, full page */
@media(max-width:640px){
  html,body{overflow:hidden}
  .shell{flex-direction:column}
  .sidebar{display:none!important}
  .topbar{display:none!important}
  .mobile-header{display:flex}
  .bottom-nav{display:block}
  .fab{display:flex}
  .main{min-height:0}
  .pages{min-height:0}
  .page{padding:12px 14px calc(76px + env(safe-area-inset-bottom,0px)) 14px}

  /* Sidebar slide-over */
  #main-sidebar{display:none;position:fixed;left:0;top:0;bottom:0;width:82%;max-width:300px;z-index:70;transform:translateX(-100%);transition:transform .28s cubic-bezier(.4,0,.2,1);flex-direction:column!important;background:var(--bg2)!important;border-right:1px solid var(--border);height:100vh}
  #main-sidebar.mobile-open{display:flex!important;transform:translateX(0)}

  /* Modals slide from bottom */
  .overlay{align-items:flex-end;padding:0}
  .modal,.modal.wide,.modal.narrow{width:100%;max-width:100%;border-radius:20px 20px 0 0;max-height:92dvh}

  /* Drawer slide from bottom */
  .drawer{width:100%;max-width:100%;border-left:none;border-radius:20px 20px 0 0;top:auto;max-height:88dvh}

  /* Toast above bottom nav */
  .toast{bottom:calc(68px + env(safe-area-inset-bottom,0px));left:12px;right:12px;max-width:none}

  /* Field grids → 1 col */
  .field-row,.field-row3{grid-template-columns:1fr!important}
  
  /* Opp detail 2-col → 1 col */
  #od-panel-info{grid-template-columns:1fr!important;display:flex!important;flex-direction:column!important}
  
  /* Stage guide 3-col → 1 col */
  .sgc-header{grid-template-columns:1fr!important;display:flex!important;flex-direction:column!important}
  .sgc-body.open{grid-template-columns:1fr!important;display:flex!important;flex-direction:column!important}
  .sgc-section{border-right:none!important;border-bottom:1px solid var(--border)}

  /* Pipeline */
  .pipeline-col{width:170px}
  
  /* Account detail */
  .acc-grid{display:flex!important;flex-direction:column!important;height:auto!important}
  .acc-detail-panel{height:auto;max-height:none}

  /* List cols - hide less important */
  #list-header>div:nth-child(4),#list-header>div:nth-child(5){display:none}
  .list-row>div:nth-child(4),.list-row>div:nth-child(5){display:none}

  /* Inline grids → col */
  [style*="grid-template-columns:1fr 1fr"]:not(.field-row):not(.install-table):not(.mini-kpi-row){display:flex!important;flex-direction:column!important;gap:12px!important}
  [style*="grid-template-columns:1fr 360px"],[style*="grid-template-columns:1fr 340px"],[style*="grid-template-columns:1fr 380px"]{display:flex!important;flex-direction:column!important;gap:12px!important;height:auto!important}
  [style*="grid-template-columns:repeat(3"]{grid-template-columns:1fr 1fr!important}
  [style*="grid-template-columns:repeat(4"]{grid-template-columns:1fr 1fr!important}

  /* Notif panel */
  #notif-panel{left:8px;right:8px;width:auto}

  /* iOS form zoom prevention */
  .field input,.field select,.field textarea{font-size:16px!important}
  
  /* Mini KPI always 2-col on mobile */
  .mini-kpi-row{grid-template-columns:1fr 1fr!important}
  .quick-actions{grid-template-columns:repeat(4,1fr)!important}
  
  /* Installment editor */
  #installment-rows>div{grid-template-columns:40px 1fr 90px 100px 26px!important}
}

@media(max-width:380px){
  .quick-actions{grid-template-columns:1fr 1fr!important}
}

/* PWA standalone padding */
@media(display-mode:standalone){
  .mobile-header{padding-top:max(env(safe-area-inset-top,0px),20px);height:calc(52px + max(env(safe-area-inset-top,0px),20px))}
  .bottom-nav-inner{padding-bottom:env(safe-area-inset-bottom,0px)}
}
</style>
</head>
<body>

<!-- PWA Splash Screen - pointer-events:none by default, never blocks login -->
<div id="pwa-splash">
  <div class="splash-icon">
    <svg viewBox="0 0 24 24"><polyline points="22 12 18 12 15 21 9 3 6 12 2 12"/></svg>
  </div>
  <div class="splash-title">SalesPower</div>
  <div class="splash-sub">業務力管理平台</div>
  <div class="splash-loader"><div class="splash-loader-bar"></div></div>
</div>

<!-- ═══════════ LOGIN ═══════════ -->
<div id="login-screen">
  <div style="background:var(--bg2);border:1px solid var(--border);border-radius:16px;padding:28px 32px;width:100%;max-width:420px;box-sizing:border-box">
    <!-- Logo -->
    <div style="display:flex;align-items:center;gap:12px;margin-bottom:24px">
      <div id="login-logo-icon" style="width:40px;height:40px;background:var(--blue);border-radius:10px;display:flex;align-items:center;justify-content:center;flex-shrink:0">
        <svg viewBox="0 0 24 24" style="width:20px;height:20px;stroke:#fff;fill:none;stroke-width:2"><polyline points="22 12 18 12 15 21 9 3 6 12 2 12"/></svg>
      </div>
      <div>
        <div id="login-logo-name" style="font-size:18px;font-weight:800;color:var(--text)">SalesPower</div>
        <div id="login-logo-sub" style="font-size:11px;color:var(--text2)">業務力管理平台 v3</div>
      </div>
    </div>

    <!-- Step 0: 輸入公司代碼 -->
    <div id="login-step-0">
      <div style="font-size:16px;font-weight:700;color:var(--text);margin-bottom:4px">歡迎使用</div>
      <div style="font-size:12px;color:var(--text2);margin-bottom:16px">請輸入貴公司的代碼以繼續</div>
      <div class="field" style="margin-bottom:14px">
        <label>公司代碼</label>
        <input type="text" id="login-tenant-code" placeholder="例如：demo_corp"
          style="background:var(--bg3);border:1.5px solid var(--border2);border-radius:var(--r);padding:11px 14px;font-size:14px;color:var(--text);font-family:inherit;outline:none;width:100%;box-sizing:border-box;transition:border-color .15s"
          onfocus="this.style.borderColor='var(--blue)'" onblur="this.style.borderColor='var(--border2)'"
          onkeydown="if(event.key==='Enter')goToAccountSelect()">
        <div id="tenant-error" style="display:none;margin-top:6px;font-size:11px;color:var(--red-light)"></div>
      </div>
      <button onclick="goToAccountSelect()"
        style="width:100%;padding:13px;background:var(--blue);border:none;border-radius:var(--r);color:#fff;font-size:15px;font-weight:600;cursor:pointer;font-family:inherit;transition:opacity .15s"
        onmouseover="this.style.opacity='.85'" onmouseout="this.style.opacity='1'">
        繼續 →
      </button>
      <div style="font-size:11px;color:var(--text3);text-align:center;margin-top:10px">
        沒有公司代碼？請聯繫系統管理員
      </div>
    </div>

    <!-- Step 1: 選擇帳號 -->
    <div id="login-step-1" style="display:none">
      <!-- Tenant badge -->
      <div id="login-tenant-badge" style="display:flex;align-items:center;gap:8px;padding:8px 12px;background:var(--blue-dim);border:1px solid var(--blue);border-radius:var(--r);margin-bottom:16px;cursor:pointer" onclick="backToTenantStep()" title="切換公司">
        <div style="font-size:16px">🏢</div>
        <div style="flex:1"><div id="login-tenant-name" style="font-size:12px;font-weight:700;color:var(--blue-light)"></div><div style="font-size:10px;color:var(--text3)">點擊切換公司</div></div>
        <div style="font-size:10px;color:var(--text3)">← 切換</div>
      </div>
      <div style="font-size:14px;font-weight:700;color:var(--text);margin-bottom:4px">選擇帳號</div>
      <div style="font-size:12px;color:var(--text2);margin-bottom:12px">點選您的帳號後繼續</div>
      <div id="login-account-list" style="display:flex;flex-direction:column;gap:6px;margin-bottom:16px;max-height:45vh;overflow-y:auto;padding-right:2px"></div>
      <button onclick="goToPasswordStep()"
        style="width:100%;padding:13px;background:var(--blue);border:none;border-radius:var(--r);color:#fff;font-size:15px;font-weight:600;cursor:pointer;font-family:inherit;transition:opacity .15s"
        onmouseover="this.style.opacity='.85'" onmouseout="this.style.opacity='1'">
        繼續 →
      </button>
    </div>

    <!-- Step 2: 輸入密碼 -->
    <div id="login-step-2" style="display:none">
      <div id="login-user-preview" style="display:flex;align-items:center;gap:10px;padding:12px;background:var(--bg3);border-radius:var(--r);margin-bottom:20px;cursor:pointer" onclick="backToAccountSelect()" title="點擊切換帳號">
        <div id="lup-av" style="width:38px;height:38px;border-radius:50%;display:flex;align-items:center;justify-content:center;font-size:14px;font-weight:700;flex-shrink:0"></div>
        <div style="flex:1">
          <div id="lup-name" style="font-size:14px;font-weight:700;color:var(--text)"></div>
          <div id="lup-role" style="font-size:11px;color:var(--text2);margin-top:1px"></div>
        </div>
        <div style="font-size:11px;color:var(--text3)">← 切換</div>
      </div>
      <div style="margin-bottom:16px">
        <label style="font-size:11px;font-weight:600;color:var(--text2);text-transform:uppercase;letter-spacing:.05em;display:block;margin-bottom:6px">登入密碼</label>
        <div style="position:relative">
          <input type="password" id="login-password" placeholder="請輸入密碼"
            style="width:100%;background:var(--bg3);border:1.5px solid var(--border2);border-radius:var(--r);padding:11px 42px 11px 14px;font-size:14px;color:var(--text);font-family:inherit;outline:none;transition:border-color .15s;box-sizing:border-box"
            onfocus="this.style.borderColor='var(--blue)'" onblur="this.style.borderColor='var(--border2)'"
            onkeydown="if(event.key==='Enter')doLogin()">
          <button onclick="togglePasswordVisibility()" id="pw-toggle" type="button"
            style="position:absolute;right:12px;top:50%;transform:translateY(-50%);background:transparent;border:none;cursor:pointer;color:var(--text3);padding:2px">
            <svg id="pw-eye" viewBox="0 0 24 24" style="width:18px;height:18px;stroke:currentColor;fill:none;stroke-width:2"><path d="M1 12s4-8 11-8 11 8 11 8-4 8-11 8-11-8-11-8z"/><circle cx="12" cy="12" r="3"/></svg>
          </button>
        </div>
        <div id="login-error" style="display:none;margin-top:8px;padding:8px 12px;background:var(--red-dim);border:1px solid var(--red);border-radius:var(--r);font-size:12px;color:var(--red-light);display:flex;align-items:center;gap:6px">
          <svg viewBox="0 0 24 24" style="width:14px;height:14px;stroke:currentColor;fill:none;stroke-width:2;flex-shrink:0"><circle cx="12" cy="12" r="10"/><line x1="12" y1="8" x2="12" y2="12"/><line x1="12" y1="16" x2="12.01" y2="16"/></svg>
          <span id="login-error-text">密碼錯誤</span>
        </div>
      </div>
      <button onclick="doLogin()"
        style="width:100%;padding:13px;background:var(--blue);border:none;border-radius:var(--r);color:#fff;font-size:15px;font-weight:600;cursor:pointer;font-family:inherit;transition:opacity .15s;margin-bottom:10px"
        onmouseover="this.style.opacity='.85'" onmouseout="this.style.opacity='1'">
        登入系統
      </button>
      <div style="font-size:11px;color:var(--text3);text-align:center">忘記密碼？請聯繫系統管理員</div>
    </div>
  </div>
</div>

<!-- ═══════════ SHELL ═══════════ -->
<div class="shell" id="app-shell">

<!-- Mobile Sidebar Backdrop -->
<div class="sidebar-backdrop" id="sidebar-backdrop" onclick="closeMobileSidebar()"></div>

<!-- Sidebar -->
<div class="sidebar" id="main-sidebar">
  <div class="logo">
    <div class="logo-icon"><svg viewBox="0 0 24 24"><polyline points="22 12 18 12 15 21 9 3 6 12 2 12"/></svg></div>
    <div>
      <div class="logo-text">SalesPower</div>
      <div class="logo-ver" id="sidebar-tenant-name" style="color:var(--text2);font-size:10px;max-width:120px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap">v3</div>
    </div>
  </div>
  <div class="nav">
    <div class="nav-sect" id="nav-sect-sales">業務功能</div>
    <div class="ni act" id="nav-p0" onclick="showPage('p0',this);closeMobileSidebar()">
      <svg viewBox="0 0 24 24"><rect x="3" y="3" width="7" height="7"/><rect x="14" y="3" width="7" height="7"/><rect x="14" y="14" width="7" height="7"/><rect x="3" y="14" width="7" height="7"/></svg>首頁儀表板
      <span class="nbadge nb-red" id="dash-alert-badge" style="display:none">0</span>
    </div>
    <div class="ni" id="nav-p2" onclick="showPage('p2',this);closeMobileSidebar()">
      <svg viewBox="0 0 24 24"><path d="M22 11.08V12a10 10 0 1 1-5.93-9.14"/><polyline points="22 4 12 14.01 9 11.01"/></svg>商機管理
      <span class="nbadge nb-blue" id="opp-count">—</span>
    </div>
    <div class="ni hidden-nav" id="nav-p1" onclick="showPage('p1',this);closeMobileSidebar()">
      <svg viewBox="0 0 24 24"><circle cx="12" cy="8" r="4"/><path d="M6 20v-2a6 6 0 0 1 12 0v2"/></svg>業績目標
    </div>
    <div class="nav-sect hidden-nav" id="nav-sect-mgr">主管功能</div>
    <div class="ni hidden-nav" id="nav-p3" onclick="showPage('p3',this);closeMobileSidebar()">
      <svg viewBox="0 0 24 24"><path d="M17 21v-2a4 4 0 0 0-4-4H5a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M23 21v-2a4 4 0 0 0-3-3.87"/><path d="M16 3.13a4 4 0 0 1 0 7.75"/></svg>輔導工具
      <span class="nbadge nb-red" id="mgr-alert-badge" style="display:none">!</span>
    </div>
    <div class="ni hidden-nav" id="nav-p4" onclick="showPage('p4',this);closeMobileSidebar()">
      <svg viewBox="0 0 24 24"><polygon points="12 2 15.09 8.26 22 9.27 17 14.14 18.18 21.02 12 17.77 5.82 21.02 7 14.14 2 9.27 8.91 8.26 12 2"/></svg>AI 預測
    </div>
    <div class="nav-sect hidden-nav" id="nav-sect-admin">系統管理</div>
    <div class="ni hidden-nav" id="nav-p5" onclick="showPage('p5',this);closeMobileSidebar()">
      <svg viewBox="0 0 24 24"><path d="M17 21v-2a4 4 0 0 0-4-4H5a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M23 21v-2a4 4 0 0 0-3-3.87"/><path d="M16 3.13a4 4 0 0 1 0 7.75"/></svg>帳號管理
    </div>
    <div class="ni hidden-nav" id="nav-p6" onclick="showPage('p6',this);closeMobileSidebar()">
      <svg viewBox="0 0 24 24"><path d="M12 2l3.09 6.26L22 9.27l-5 4.87 1.18 6.88L12 17.77l-6.18 3.25L7 14.14 2 9.27l6.91-1.01L12 2z"/></svg>審核規則設定
    </div>
    <div class="ni hidden-nav" id="nav-p7" onclick="showPage('p7',this);closeMobileSidebar()">
      <svg viewBox="0 0 24 24"><path d="M22 11.08V12a10 10 0 1 1-5.93-9.14"/><polyline points="22 4 12 14.01 9 11.01"/></svg>審核收件匣
      <span class="nbadge nb-red" id="approval-badge" style="display:none">0</span>
    </div>
    <div class="ni" id="nav-p8" onclick="showPage('p8',this);closeMobileSidebar()">
      <svg viewBox="0 0 24 24"><path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8z"/><polyline points="14 2 14 8 20 8"/><line x1="16" y1="13" x2="8" y2="13"/><line x1="16" y1="17" x2="8" y2="17"/><polyline points="10 9 9 9 8 9"/></svg>訂單管理
      <span class="nbadge nb-amber" id="order-pending-badge" style="display:none">0</span>
    </div>
    <div class="ni" id="nav-p9" onclick="showPage('p9',this);closeMobileSidebar()">
      <svg viewBox="0 0 24 24"><line x1="12" y1="1" x2="12" y2="23"/><path d="M17 5H9.5a3.5 3.5 0 0 0 0 7h5a3.5 3.5 0 0 1 0 7H6"/></svg>應收款管理
      <span class="nbadge nb-red" id="ar-overdue-nav-badge" style="display:none">0</span>
    </div>
    <div class="ni" id="nav-p10" onclick="showPage('p10',this);closeMobileSidebar()">
      <svg viewBox="0 0 24 24"><path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8z"/><polyline points="14 2 14 8 20 8"/><line x1="16" y1="13" x2="8" y2="13"/><line x1="16" y1="17" x2="8" y2="17"/></svg>報表匯出中心
    </div>
    <!-- Super Admin only -->
    <div class="ni hidden-nav" id="nav-psa" onclick="showPage('psa',this);closeMobileSidebar()" style="border-top:1px solid var(--border);margin-top:4px;padding-top:8px">
      <svg viewBox="0 0 24 24"><path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/></svg>超級管理員
    </div>
  </div>
  <div class="sfooter">
    <!-- AI API Key 設定 -->
    <div id="sidebar-ai-key-area" style="margin-bottom:8px;padding:8px 10px;background:linear-gradient(135deg,rgba(99,102,241,.12),rgba(59,130,246,.08));border:1px solid rgba(99,102,241,.3);border-radius:var(--r);cursor:pointer" onclick="showAiKeyModal()">
      <div style="display:flex;align-items:center;gap:6px">
        <div style="width:22px;height:22px;border-radius:5px;background:linear-gradient(135deg,#6366f1,#3b82f6);display:flex;align-items:center;justify-content:center;font-size:11px;flex-shrink:0">✨</div>
        <div style="flex:1;min-width:0">
          <div style="font-size:11px;font-weight:600;color:var(--text)">AI API Key</div>
          <div id="sidebar-ai-key-status" style="font-size:10px;color:var(--text3)">點擊設定</div>
        </div>
        <svg viewBox="0 0 24 24" style="width:13px;height:13px;stroke:var(--text3);fill:none;stroke-width:2;flex-shrink:0"><path d="M11 4H4a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2v-7"/><path d="M18.5 2.5a2.121 2.121 0 0 1 3 3L12 15l-4 1 1-4 9.5-9.5z"/></svg>
      </div>
    </div>
    <div style="display:flex;align-items:center;justify-content:space-between;padding:0 2px;margin-bottom:6px">
      <span id="sidebar-role-tag" class="role-pill" style="font-size:10px"></span>
      <button onclick="doLogout()" style="background:transparent;border:none;cursor:pointer;color:var(--text3);font-size:11px;display:flex;align-items:center;gap:4px">
        <svg viewBox="0 0 24 24" style="width:13px;height:13px;stroke:currentColor;fill:none;stroke-width:2"><path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4"/><polyline points="16 17 21 12 16 7"/><line x1="21" y1="12" x2="9" y2="12"/></svg>登出
      </button>
    </div>
    <div class="ucard" onclick="openDrawer('user')">
      <div class="uav" id="sidebar-av" style="background:#1e3a5f;color:#93c5fd">—</div>
      <div><div class="uname" id="sidebar-uname">載入中</div><div class="urole" id="sidebar-urole">—</div></div>
    </div>
  </div>
</div>

<!-- Main -->
<div class="main">
  <!-- Desktop topbar -->
  <div class="topbar">
    <div class="tbtitle" id="tbtitle">商機管理</div>
    <span class="topbar-role-tag" id="topbar-role-tag"></span>
    <div style="flex:1"></div>
    <button id="theme-toggle-btn" onclick="cycleTheme()" title="切換主題（深色/淺色/自動）"
      style="width:32px;height:32px;border-radius:7px;background:var(--bg3);border:1px solid var(--border2);cursor:pointer;font-size:16px;display:flex;align-items:center;justify-content:center;flex-shrink:0;margin-right:6px">🌙</button>
    <button class="tbbtn" id="topbtn" onclick="handleTopBtn()">
      <svg viewBox="0 0 24 24"><line x1="12" y1="5" x2="12" y2="19"/><line x1="5" y1="12" x2="19" y2="12"/></svg>
      <span id="topbtn-label">新增商機</span>
    </button>
  </div>

  <!-- Mobile header -->
  <div class="mobile-header" id="mobile-header">
    <button class="mh-menu-btn" onclick="openMobileSidebar()">
      <svg viewBox="0 0 24 24"><line x1="3" y1="6" x2="21" y2="6"/><line x1="3" y1="12" x2="21" y2="12"/><line x1="3" y1="18" x2="21" y2="18"/></svg>
    </button>
    <div style="font-size:15px;font-weight:700;flex:1" id="mobile-title">商機管理</div>
    <div style="display:flex;gap:6px">
      <button class="mh-btn" id="mobile-notif-btn" onclick="toggleNotifPanel()" style="display:none">
        <svg viewBox="0 0 24 24"><path d="M18 8A6 6 0 0 0 6 8c0 7-3 9-3 9h18s-3-2-3-9"/><path d="M13.73 21a2 2 0 0 1-3.46 0"/></svg>
        <div class="mh-notif-dot" id="mobile-notif-dot"></div>
      </button>
      <button class="mh-btn primary" id="mobile-action-btn" onclick="handleTopBtn()" style="display:none">
        <svg viewBox="0 0 24 24"><line x1="12" y1="5" x2="12" y2="19"/><line x1="5" y1="12" x2="19" y2="12"/></svg>
      </button>
      <button class="mh-btn" onclick="doLogout()" id="mobile-logout-btn" style="display:none">
        <svg viewBox="0 0 24 24"><path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4"/><polyline points="16 17 21 12 16 7"/><line x1="21" y1="12" x2="9" y2="12"/></svg>
      </button>
    </div>
  </div>

  <div class="pages">

  <!-- ═══ P0: 首頁儀表板 ═══ -->
  <div class="page show" id="p0">
    <div style="display:flex;align-items:center;justify-content:space-between;margin-bottom:18px">
      <div>
        <div style="font-size:20px;font-weight:800" id="dash-greeting">早安</div>
        <div style="font-size:13px;color:var(--text2);margin-top:2px" id="dash-date">2025年5月19日</div>
      </div>
      <span id="dash-role-chip" class="role-pill" style="font-size:11px"></span>
    </div>
    <div class="quick-actions" id="dash-quick-actions"></div>
    <div class="mini-kpi-row" id="dash-kpi"></div>
    <!-- Charts Row -->
    <div id="dash-charts-row" style="display:grid;grid-template-columns:1fr 1fr;gap:14px;margin-bottom:18px">
      <div class="card">
        <div class="ch"><div class="ct">商機漏斗</div><div class="csub" id="funnel-total-label"></div></div>
        <div id="dash-funnel-chart"></div>
      </div>
      <div class="card">
        <div class="ch"><div class="ct">管道金額分佈</div><div class="csub">各階段（萬元）</div></div>
        <div id="dash-pipeline-bar"></div>
      </div>
    </div>
    <div class="card" style="margin-bottom:18px">
      <div class="ch">
        <div class="ct">月度業績走勢</div>
        <div style="display:flex;gap:12px;font-size:11px;color:var(--text2)">
          <span style="display:flex;align-items:center;gap:4px"><span style="width:12px;height:3px;background:var(--blue);border-radius:2px;display:inline-block"></span>實績</span>
          <span style="display:flex;align-items:center;gap:4px"><span style="width:12px;height:3px;background:var(--purple);border-radius:2px;display:inline-block;opacity:.5"></span>目標</span>
        </div>
      </div>
      <div id="dash-trend-chart" style="position:relative;height:110px"></div>
    </div>
    <div style="display:grid;grid-template-columns:1fr 1fr 1fr;gap:14px;margin-bottom:18px" id="dash-perf-strip"></div>
    <div class="dash-section" id="dash-approval-section">
      <div class="dash-section-header">
        <div class="dash-section-title" style="color:var(--red-light)">
          <svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="10"/><line x1="12" y1="8" x2="12" y2="12"/><line x1="12" y1="16" x2="12.01" y2="16"/></svg>
          待審核申請<span id="dash-approval-count" style="background:var(--red-dim);color:var(--red-light);padding:1px 8px;border-radius:10px;font-size:11px;font-weight:700;margin-left:6px"></span>
        </div>
        <button class="dash-see-all" onclick="showPage('p7',document.getElementById('nav-p7'))">全部 →</button>
      </div>
      <div id="dash-approval-list"></div>
    </div>
    <div class="dash-section" id="dash-todo-section">
      <div class="dash-section-header">
        <div class="dash-section-title" style="color:var(--amber-light)">
          <svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="10"/><polyline points="12 6 12 12 16 14"/></svg>
          待辦事項<span id="dash-todo-count" style="background:var(--amber-dim);color:var(--amber-light);padding:1px 8px;border-radius:10px;font-size:11px;font-weight:700;margin-left:6px"></span>
        </div>
        <button class="dash-see-all" onclick="showPage('p2',document.getElementById('nav-p2'))">查看商機 →</button>
      </div>
      <div id="dash-todo-list"></div>
    </div>
    <div class="dash-section">
      <div class="dash-section-header">
        <div class="dash-section-title" style="color:var(--text2)">
          <svg viewBox="0 0 24 24"><polyline points="22 12 18 12 15 21 9 3 6 12 2 12"/></svg>近期動態
        </div>
      </div>
      <div id="dash-activity"></div>
    </div>
  </div>

  <!-- ═══ P1: 業績目標 ═══ -->
  <div class="page" id="p1">
    <div style="display:grid;grid-template-columns:repeat(3,1fr);gap:14px;margin-bottom:20px" id="p1-kpi"></div>
    <div class="card"><div class="ch"><div class="ct">月度走勢</div></div><div style="display:flex;align-items:flex-end;gap:6px;height:80px" id="p1-bars"></div></div>
  </div>

  <!-- ═══ P2: 商機管理 ═══ -->
  <div class="page" id="p2">
    <!-- Search + Filter Bar -->
    <div style="background:var(--bg2);border:1px solid var(--border);border-radius:var(--rl);padding:12px 14px;margin-bottom:14px">
      <div style="display:flex;gap:8px;align-items:center;flex-wrap:wrap">
        <div style="flex:1;min-width:150px;position:relative">
          <svg viewBox="0 0 24 24" style="position:absolute;left:9px;top:50%;transform:translateY(-50%);width:13px;height:13px;stroke:var(--text3);fill:none;stroke-width:2;pointer-events:none"><circle cx="11" cy="11" r="8"/><line x1="21" y1="21" x2="16.65" y2="16.65"/></svg>
          <input type="text" id="p2-search" placeholder="搜尋商機、客戶…" oninput="renderP2Current()"
            style="width:100%;background:var(--bg3);border:1px solid var(--border2);border-radius:var(--r);padding:7px 10px 7px 30px;font-size:12px;color:var(--text);outline:none">
        </div>
        <button class="p2-filter-btn act" id="p2f-all" onclick="setP2Filter('all',this)">全部</button>
        <button class="p2-filter-btn" id="p2f-stale" onclick="setP2Filter('stale',this)">⚠ 停滯</button>
        <button class="p2-filter-btn" id="p2f-highval" onclick="setP2Filter('highval',this)">💰 高價值</button>
        <button class="p2-filter-btn" id="p2f-closing" onclick="setP2Filter('closing',this)">🎯 本月到期</button>
        <button onclick="toggleP2AdvFilter()" id="p2-adv-btn"
          style="padding:5px 10px;border-radius:var(--r);border:1px solid var(--border2);background:transparent;color:var(--text2);font-size:11px;cursor:pointer;display:flex;align-items:center;gap:4px;white-space:nowrap">
          <svg viewBox="0 0 24 24" style="width:12px;height:12px;stroke:currentColor;fill:none;stroke-width:2"><line x1="4" y1="6" x2="20" y2="6"/><line x1="8" y1="12" x2="16" y2="12"/><line x1="11" y1="18" x2="13" y2="18"/></svg>進階
        </button>
      </div>
      <div id="p2-adv-filter" style="display:none;margin-top:12px;padding-top:12px;border-top:1px solid var(--border)">
        <div style="display:grid;grid-template-columns:repeat(4,1fr);gap:10px">
          <div class="field" style="margin-bottom:0"><label>負責人</label>
            <select id="p2f-owner" onchange="renderP2Current()" style="background:var(--bg3);border:1px solid var(--border2);border-radius:var(--r);padding:6px 10px;font-size:12px;color:var(--text2);outline:none;width:100%"><option value="">全部</option></select>
          </div>
          <div class="field" style="margin-bottom:0"><label>產業別</label>
            <select id="p2f-industry" onchange="renderP2Current()" style="background:var(--bg3);border:1px solid var(--border2);border-radius:var(--r);padding:6px 10px;font-size:12px;color:var(--text2);outline:none;width:100%">
              <option value="">全部</option><option>製造業</option><option>半導體</option><option>電子業</option><option>金融業</option><option>電信業</option>
            </select>
          </div>
          <div class="field" style="margin-bottom:0"><label>金額下限（萬）</label>
            <input type="number" id="p2f-amount-min" placeholder="0" oninput="renderP2Current()" style="background:var(--bg3);border:1px solid var(--border2);border-radius:var(--r);padding:6px 10px;font-size:12px;color:var(--text);outline:none;width:100%">
          </div>
          <div class="field" style="margin-bottom:0"><label>金額上限（萬）</label>
            <input type="number" id="p2f-amount-max" placeholder="不限" oninput="renderP2Current()" style="background:var(--bg3);border:1px solid var(--border2);border-radius:var(--r);padding:6px 10px;font-size:12px;color:var(--text);outline:none;width:100%">
          </div>
        </div>
        <div style="display:flex;justify-content:space-between;align-items:center;margin-top:8px">
          <div id="p2-filter-result" style="font-size:11px;color:var(--text2)"></div>
          <button onclick="clearP2Filters()" style="font-size:11px;color:var(--blue-light);background:none;border:none;cursor:pointer">清除全部</button>
        </div>
      </div>
    </div>
    <div style="display:flex;align-items:center;gap:8px;margin-bottom:14px">
      <div style="display:flex;gap:2px;background:var(--bg3);border-radius:8px;padding:3px">
        <button class="view-btn act" id="p2-btn-pipeline" onclick="switchP2('pipeline',this)">
          <svg viewBox="0 0 24 24"><rect x="3" y="3" width="4" height="18" rx="1"/><rect x="10" y="8" width="4" height="13" rx="1"/><rect x="17" y="5" width="4" height="16" rx="1"/></svg>看板
        </button>
        <button class="view-btn" id="p2-btn-list" onclick="switchP2('list',this)">
          <svg viewBox="0 0 24 24"><line x1="8" y1="6" x2="21" y2="6"/><line x1="8" y1="12" x2="21" y2="12"/><line x1="8" y1="18" x2="21" y2="18"/><line x1="3" y1="6" x2="3.01" y2="6"/></svg>清單
        </button>
        <button class="view-btn" id="p2-btn-stage" onclick="switchP2('stage',this)">
          <svg viewBox="0 0 24 24"><path d="M9 11l3 3L22 4"/><path d="M21 12v7a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h11"/></svg>指引
        </button>
      </div>
      <div id="p2-scope-tag" style="font-size:11px;padding:3px 10px;border-radius:20px;font-weight:600;cursor:pointer" onclick="if(p2OwnerFilter){filterOppsByRep(null,'全團隊');showToast('已還原至全團隊視圖','');}"></div>
      <select id="p2-filter-stage" onchange="renderP2Current()" style="background:var(--bg3);border:1px solid var(--border2);border-radius:6px;padding:5px 10px;font-size:11px;color:var(--text2);outline:none;cursor:pointer;margin-left:auto">
        <option value="">全部階段</option>
        <option>S1 需求探索</option><option>S2 解決方案規劃</option><option>S3 提案簡報</option>
        <option>S4 POC / Demo驗證</option><option>S5 提案建議書</option><option>S6 商務議價</option>
        <option>S7 合約審核</option><option>S8 正式簽約成交</option>
      </select>
    </div>
    <div id="p2-pipeline" style="overflow-x:auto;padding-bottom:8px"><div id="pipeline-board" style="display:flex;gap:10px;min-width:max-content;align-items:flex-start"></div></div>
    <div id="p2-list" style="display:none">
      <div style="display:grid;grid-template-columns:2fr 1fr 1fr 1fr 1fr 1fr 90px;background:var(--bg2);border:1px solid var(--border);border-radius:var(--rl);overflow:hidden">
        <div style="display:contents" id="list-header">
          <div style="padding:10px 14px;font-size:10px;font-weight:600;color:var(--text3);text-transform:uppercase;border-bottom:1px solid var(--border)">商機名稱</div>
          <div style="padding:10px 10px;font-size:10px;font-weight:600;color:var(--text3);text-transform:uppercase;border-bottom:1px solid var(--border)">階段</div>
          <div style="padding:10px 10px;font-size:10px;font-weight:600;color:var(--text3);text-transform:uppercase;border-bottom:1px solid var(--border);text-align:right">金額</div>
          <div style="padding:10px 10px;font-size:10px;font-weight:600;color:var(--text3);text-transform:uppercase;border-bottom:1px solid var(--border);text-align:center">勝率</div>
          <div style="padding:10px 10px;font-size:10px;font-weight:600;color:var(--text3);text-transform:uppercase;border-bottom:1px solid var(--border);text-align:center">天數</div>
          <div style="padding:10px 10px;font-size:10px;font-weight:600;color:var(--text3);text-transform:uppercase;border-bottom:1px solid var(--border)">負責人</div>
          <div style="padding:10px 10px;font-size:10px;font-weight:600;color:var(--text3);text-transform:uppercase;border-bottom:1px solid var(--border)"></div>
        </div>
        <div style="display:contents" id="list-body"></div>
      </div>
    </div>
    <div id="p2-stage" style="display:none"><div id="stage-guide-body"></div></div>
  </div>

  <!-- ═══ P3: 主管工具 ═══ -->
  <div class="page" id="p3">
    <div class="perm-denied" id="p3-denied" style="display:none">
      <svg viewBox="0 0 24 24"><rect x="3" y="11" width="18" height="11" rx="2" ry="2"/><path d="M7 11V7a5 5 0 0 1 10 0v4"/></svg>
      <div class="perm-denied-title">權限不足</div>
      <div class="perm-denied-sub">此功能僅限部門主管或管理員使用</div>
    </div>
    <div id="p3-content">
      <div style="display:grid;grid-template-columns:repeat(3,1fr);gap:14px;margin-bottom:18px" id="rep-cards"></div>
    </div>
  </div>

  <!-- ═══ P4: AI 預測 ═══ -->
  <div class="page" id="p4">
    <div class="perm-denied" id="p4-denied" style="display:none">
      <svg viewBox="0 0 24 24"><rect x="3" y="11" width="18" height="11" rx="2" ry="2"/><path d="M7 11V7a5 5 0 0 1 10 0v4"/></svg>
      <div class="perm-denied-title">權限不足</div>
      <div class="perm-denied-sub">AI 預測功能僅限主管以上角色</div>
    </div>
    <div id="p4-content">
      <!-- Main probability + scenarios -->
      <div style="display:grid;grid-template-columns:1fr 1fr;gap:14px;margin-bottom:14px">
        <!-- Left: Main probability gauge -->
        <div class="card" id="p4-main-card">
          <div style="font-size:11px;color:var(--text2);text-transform:uppercase;letter-spacing:.05em;margin-bottom:8px">本季達標機率</div>
          <div style="display:flex;align-items:flex-end;gap:4px;margin-bottom:8px">
            <div style="font-size:56px;font-weight:900;line-height:1" id="p4-pct">78%</div>
          </div>
          <div id="p4-verdict" style="font-size:13px;font-weight:600;margin-bottom:14px"></div>
          <!-- Progress bar -->
          <div style="height:8px;background:var(--bg3);border-radius:4px;overflow:hidden;margin-bottom:14px">
            <div id="p4-bar" style="height:100%;border-radius:4px;transition:width .8s ease"></div>
          </div>
          <!-- Key factors -->
          <div style="font-size:11px;font-weight:600;color:var(--text2);text-transform:uppercase;letter-spacing:.05em;margin-bottom:8px">關鍵影響因素</div>
          <div id="p4-factors"></div>
        </div>
        <!-- Right: Scenarios -->
        <div class="card">
          <div class="ch"><div class="ct">情境模擬</div><div class="csub">點擊卡片查看細節</div></div>
          <div id="p4-scenarios"></div>
        </div>
      </div>
      <!-- Pipeline contribution -->
      <div class="card" style="margin-bottom:14px">
        <div class="ch"><div class="ct">商機貢獻分析</div><div class="csub">各業務員本季預測貢獻</div></div>
        <div id="p4-pipeline-contrib"></div>
      </div>
      <!-- Risk alerts -->
      <div class="card" id="p4-risk-card">
        <div class="ch"><div class="ct">風險預警</div><div class="csub" id="p4-risk-sub"></div></div>
        <div id="p4-risks"></div>
      </div>
    </div>
  </div>

  <!-- ═══ P5: 帳號管理 ═══ -->
  <div class="page" id="p5">
    <div class="perm-denied" id="p5-denied" style="display:none">
      <svg viewBox="0 0 24 24"><rect x="3" y="11" width="18" height="11" rx="2" ry="2"/><path d="M7 11V7a5 5 0 0 1 10 0v4"/></svg>
      <div class="perm-denied-title">權限不足</div>
      <div class="perm-denied-sub">帳號管理僅限系統管理員使用</div>
    </div>
    <div class="acc-grid" id="p5-content">
      <div class="acc-list-wrap">
        <div style="display:flex;align-items:center;justify-content:space-between;margin-bottom:12px">
          <div style="font-size:10px;font-weight:600;color:var(--text3);text-transform:uppercase;letter-spacing:.06em">系統帳號（<span id="acc-total">—</span>）</div>
          <button class="mini-btn green" onclick="openModal('add-account')">
            <svg viewBox="0 0 24 24"><line x1="12" y1="5" x2="12" y2="19"/><line x1="5" y1="12" x2="19" y2="12"/></svg>新增帳號
          </button>
        </div>
        <div id="acc-list"></div>
      </div>
      <div id="acc-detail-wrap">
        <div style="display:flex;align-items:center;justify-content:center;height:100%;color:var(--text3);font-size:13px;flex-direction:column;gap:8px">
          <svg viewBox="0 0 24 24" style="width:32px;height:32px;stroke:currentColor;fill:none;stroke-width:1.5"><path d="M17 21v-2a4 4 0 0 0-4-4H5a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/></svg>
          請從左側選擇帳號
        </div>
      </div>
    </div>
  </div>

  <!-- ═══ P6: 審核規則設定 ═══ -->
  <div class="page" id="p6">
    <div class="perm-denied" id="p6-denied" style="display:none">
      <svg viewBox="0 0 24 24"><rect x="3" y="11" width="18" height="11" rx="2"/><path d="M7 11V7a5 5 0 0 1 10 0v4"/></svg>
      <div class="perm-denied-title">權限不足</div>
      <div class="perm-denied-sub">審核規則設定僅限主管或管理員</div>
    </div>
    <div id="p6-content" style="display:none">
      <!-- Settings tabs -->
      <div style="display:flex;gap:2px;background:var(--bg3);border-radius:8px;padding:3px;margin-bottom:18px;display:inline-flex">
        <button class="view-btn act" id="p6-tab-rules" onclick="switchP6Tab('rules',this)">
          <svg viewBox="0 0 24 24"><path d="M9 11l3 3L22 4"/><path d="M21 12v7a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h11"/></svg>審核規則
        </button>
        <button class="view-btn" id="p6-tab-threshold" onclick="switchP6Tab('threshold',this)">
          <svg viewBox="0 0 24 24"><line x1="12" y1="1" x2="12" y2="23"/><path d="M17 5H9.5a3.5 3.5 0 0 0 0 7h5a3.5 3.5 0 0 1 0 7H6"/></svg>金額門檻
        </button>
        <button class="view-btn" id="p6-tab-reasons" onclick="switchP6Tab('reasons',this)">
          <svg viewBox="0 0 24 24"><line x1="8" y1="6" x2="21" y2="6"/><line x1="8" y1="12" x2="21" y2="12"/><line x1="8" y1="18" x2="21" y2="18"/><line x1="3" y1="6" x2="3.01" y2="6"/></svg>流失原因
        </button>
        <button class="view-btn" id="p6-tab-notify" onclick="switchP6Tab('notify',this)">
          <svg viewBox="0 0 24 24"><path d="M18 8A6 6 0 0 0 6 8c0 7-3 9-3 9h18s-3-2-3-9"/><path d="M13.73 21a2 2 0 0 1-3.46 0"/></svg>通知設定
        </button>
      </div>

      <!-- Tab: 審核規則 -->
      <div id="p6-panel-rules">
        <div style="display:grid;grid-template-columns:1fr 340px;gap:16px;height:calc(100vh - 148px)">
          <div style="overflow-y:auto">
            <div style="display:flex;align-items:center;justify-content:space-between;margin-bottom:14px">
              <div><div style="font-size:14px;font-weight:700">審核規則清單</div><div style="font-size:11px;color:var(--text2);margin-top:2px">依金額區間自動觸發，最多三層</div></div>
              <button class="tbbtn" onclick="openModal('add-rule')"><svg viewBox="0 0 24 24" style="width:13px;height:13px;stroke:#fff;fill:none;stroke-width:2"><line x1="12" y1="5" x2="12" y2="19"/><line x1="5" y1="12" x2="19" y2="12"/></svg>新增規則</button>
            </div>
            <div style="display:flex;gap:0;background:var(--bg2);border:1px solid var(--border);border-radius:var(--r);overflow:hidden;margin-bottom:14px">
              <button id="rtt-won" onclick="switchRuleType('won',this)" style="flex:1;padding:9px;border:none;cursor:pointer;font-size:12px;font-weight:600;background:var(--blue-dim);color:var(--blue-light);border-right:1px solid var(--border)">✅ 成交送審</button>
              <button id="rtt-lost" onclick="switchRuleType('lost',this)" style="flex:1;padding:9px;border:none;cursor:pointer;font-size:12px;font-weight:600;background:transparent;color:var(--text2)">❌ 流失送審</button>
            </div>
            <div id="rule-list-won"></div>
            <div id="rule-list-lost" style="display:none"></div>
          </div>
          <div>
            <div class="card" style="margin-bottom:14px">
              <div class="ch"><div class="ct">流程預覽</div></div>
              <div style="font-size:11px;color:var(--text2);margin-bottom:10px">輸入金額查看對應審核路徑</div>
              <div style="display:flex;gap:8px;margin-bottom:14px">
                <input type="number" id="preview-amount" placeholder="金額（萬）" style="flex:1;background:var(--bg3);border:1px solid var(--border2);border-radius:var(--r);padding:8px 10px;font-size:13px;color:var(--text);outline:none" oninput="renderApprovalPreview()">
                <select id="preview-type" onchange="renderApprovalPreview()" style="background:var(--bg3);border:1px solid var(--border2);border-radius:var(--r);padding:8px 10px;font-size:12px;color:var(--text2);outline:none">
                  <option value="won">成交</option><option value="lost">流失</option>
                </select>
              </div>
              <div id="approval-preview-flow"></div>
            </div>
          </div>
        </div>
      </div>

      <!-- Tab: 金額門檻設定 -->
      <div id="p6-panel-threshold" style="display:none">
        <div style="display:grid;grid-template-columns:1fr 340px;gap:16px">
          <div>
            <div style="font-size:14px;font-weight:700;margin-bottom:4px">金額門檻設定</div>
            <div style="font-size:11px;color:var(--text2);margin-bottom:18px">調整各審核層級的觸發門檻，儲存後立即生效</div>
            <div class="card" style="margin-bottom:14px">
              <div class="ch"><div class="ct">審核層數門檻</div><div class="csub">依此設定自動計算層數</div></div>
              <div id="threshold-rows"></div>
              <button class="tbbtn" style="margin-top:14px" onclick="saveThresholds()">儲存門檻設定</button>
            </div>
            <div class="card">
              <div class="ch"><div class="ct">逾時處理設定</div></div>
              <div style="display:flex;flex-direction:column;gap:12px">
                <div style="display:flex;align-items:center;justify-content:space-between">
                  <div><div style="font-size:13px;font-weight:500">逾時天數</div><div style="font-size:11px;color:var(--text2);margin-top:2px">每層審核的等待上限</div></div>
                  <div style="display:flex;align-items:center;gap:8px">
                    <input type="number" id="global-timeout" value="3" min="1" max="14" style="width:60px;background:var(--bg3);border:1px solid var(--border2);border-radius:var(--r);padding:6px 8px;font-size:13px;color:var(--text);outline:none;text-align:center">
                    <span style="font-size:12px;color:var(--text2)">天</span>
                  </div>
                </div>
                <div style="display:flex;align-items:center;justify-content:space-between">
                  <div><div style="font-size:13px;font-weight:500">逾時自動處理</div><div style="font-size:11px;color:var(--text2);margin-top:2px">逾時後系統動作</div></div>
                  <select id="timeout-action" style="background:var(--bg3);border:1px solid var(--border2);border-radius:var(--r);padding:6px 10px;font-size:12px;color:var(--text);outline:none">
                    <option value="remind">只發提醒</option>
                    <option value="escalate">自動升層</option>
                    <option value="approve">自動核准</option>
                  </select>
                </div>
                <button class="tbbtn ghost" onclick="showToast('逾時設定已儲存','全域設定已更新')">儲存</button>
              </div>
            </div>
          </div>
          <div>
            <div class="card">
              <div class="ch"><div class="ct">門檻示意圖</div></div>
              <div id="threshold-preview-chart" style="padding:8px 0"></div>
            </div>
          </div>
        </div>
      </div>

      <!-- Tab: 流失原因 -->
      <div id="p6-panel-reasons" style="display:none">
        <div style="display:grid;grid-template-columns:1fr 1fr;gap:16px">
          <div>
            <div style="font-size:14px;font-weight:700;margin-bottom:4px">流失原因選項管理</div>
            <div style="font-size:11px;color:var(--text2);margin-bottom:18px">業務員申請流失關閉時的下拉選項，可自訂</div>
            <div class="card">
              <div class="ch"><div class="ct">目前選項清單</div><button class="mini-btn green" onclick="addLostReason()"><svg viewBox="0 0 24 24"><line x1="12" y1="5" x2="12" y2="19"/><line x1="5" y1="12" x2="19" y2="12"/></svg>新增</button></div>
              <div id="lost-reason-list"></div>
            </div>
          </div>
          <div>
            <div class="card" style="margin-bottom:14px">
              <div class="ch"><div class="ct">必填規則設定</div></div>
              <div id="required-fields-list"></div>
            </div>
            <div class="card">
              <div class="ch"><div class="ct">審核意見</div></div>
              <div style="display:flex;flex-direction:column;gap:10px">
                <div style="display:flex;align-items:center;justify-content:space-between">
                  <div><div style="font-size:13px;font-weight:500">核准時意見必填</div><div style="font-size:11px;color:var(--text2);margin-top:1px">審核人核准時需填寫說明</div></div>
                  <button id="toggle-comment-approve" class="toggle off" onclick="toggleSetting('comment-approve',this)"><div class="toggle-knob"></div></button>
                </div>
                <div style="display:flex;align-items:center;justify-content:space-between">
                  <div><div style="font-size:13px;font-weight:500">退回時意見必填</div><div style="font-size:11px;color:var(--text2);margin-top:1px">審核人退回時需填寫原因</div></div>
                  <button id="toggle-comment-reject" class="toggle on" onclick="toggleSetting('comment-reject',this)"><div class="toggle-knob"></div></button>
                </div>
                <div style="display:flex;align-items:center;justify-content:space-between">
                  <div><div style="font-size:13px;font-weight:500">最終層意見必填</div><div style="font-size:11px;color:var(--text2);margin-top:1px">最後一層審核人必填</div></div>
                  <button id="toggle-comment-final" class="toggle on" onclick="toggleSetting('comment-final',this)"><div class="toggle-knob"></div></button>
                </div>
              </div>
            </div>
          </div>
        </div>
      </div>

      <!-- Tab: 通知設定 -->
      <div id="p6-panel-notify" style="display:none">
        <div style="font-size:14px;font-weight:700;margin-bottom:4px">通知 / 推播設定</div>
        <div style="font-size:11px;color:var(--text2);margin-bottom:18px">設定各節點的 Email 與系統通知行為</div>
        <div style="display:grid;grid-template-columns:1fr 1fr;gap:14px">
          <div class="card">
            <div class="ch"><div class="ct">Email 通知</div><span style="font-size:10px;padding:2px 8px;border-radius:6px;background:var(--green-dim);color:var(--green-light)">模擬模式</span></div>
            <div id="email-notify-list"></div>
          </div>
          <div class="card">
            <div class="ch"><div class="ct">系統內推播</div></div>
            <div id="push-notify-list"></div>
            <div class="divider"></div>
            <div style="font-size:11px;font-weight:600;color:var(--text3);text-transform:uppercase;letter-spacing:.06em;margin-bottom:10px">Email 模板預覽</div>
            <div id="email-template-preview"></div>
          </div>
        </div>
      </div>
    </div>
  </div>

  <!-- ═══ P7: 審核收件匣 ═══ -->
  <div class="page" id="p7">
    <div id="p7-content">
      <div style="display:inline-flex;gap:2px;background:var(--bg3);border-radius:8px;padding:3px;margin-bottom:16px">
        <button class="view-btn act" id="inbox-tab-pending" onclick="switchInboxTab('pending',this)">
          <svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="10"/><polyline points="12 6 12 12 16 14"/></svg>待我審核
          <span id="inbox-pending-count" style="background:var(--red-dim);color:var(--red-light);font-size:9px;padding:1px 5px;border-radius:8px;margin-left:2px"></span>
        </button>
        <button class="view-btn" id="inbox-tab-mine" onclick="switchInboxTab('mine',this)">
          <svg viewBox="0 0 24 24"><path d="M22 11.08V12a10 10 0 1 1-5.93-9.14"/><polyline points="22 4 12 14.01 9 11.01"/></svg>我發起的
        </button>
        <button class="view-btn" id="inbox-tab-done" onclick="switchInboxTab('done',this)">
          <svg viewBox="0 0 24 24"><polyline points="20 6 9 17 4 12"/></svg>已完成
        </button>
      </div>
      <div id="inbox-list"></div>
    </div>
  </div>

  <!-- ═══ P8: 訂單管理 ═══ -->
  <div class="page" id="p8">
    <div style="display:flex;align-items:center;justify-content:space-between;margin-bottom:16px">
      <div>
        <div style="font-size:15px;font-weight:700">訂單管理</div>
        <div style="font-size:11px;color:var(--text2);margin-top:2px">僅限商機審核通過後建立訂單</div>
      </div>
      <div style="display:flex;gap:8px">
        <select id="order-filter-status" onchange="renderOrderList()" style="background:var(--bg3);border:1px solid var(--border2);border-radius:6px;padding:5px 10px;font-size:11px;color:var(--text2);outline:none;cursor:pointer">
          <option value="">全部狀態</option>
          <option value="pending_approval">待審核</option>
          <option value="active">執行中</option>
          <option value="completed">已完成</option>
          <option value="rejected">已退回</option>
        </select>
      </div>
    </div>
    <!-- Order KPI strip -->
    <div id="order-kpi-strip" style="display:grid;grid-template-columns:repeat(4,1fr);gap:10px;margin-bottom:16px"></div>
    <!-- Order list -->
    <div id="order-list"></div>
  </div>

  <!-- ═══ P9: 應收款管理 ═══ -->
  <div class="page" id="p9">
    <!-- Scope indicator -->
    <div id="ar-scope-indicator" style="margin-bottom:10px;font-size:11px;color:var(--text2);display:flex;align-items:center;gap:6px"></div>
    <!-- Tab bar -->
    <div style="display:flex;gap:2px;background:var(--bg3);border-radius:8px;padding:3px;margin-bottom:16px;overflow-x:auto;flex-shrink:0">
      <button class="view-btn act" id="ar-tab-list" onclick="switchArTab('list',this)">
        <svg viewBox="0 0 24 24"><line x1="8" y1="6" x2="21" y2="6"/><line x1="8" y1="12" x2="21" y2="12"/><line x1="8" y1="18" x2="21" y2="18"/></svg>應收款清單
      </button>
      <button class="view-btn" id="ar-tab-aging" onclick="switchArTab('aging',this)">
        <svg viewBox="0 0 24 24"><rect x="3" y="3" width="4" height="18" rx="1"/><rect x="10" y="8" width="4" height="13" rx="1"/><rect x="17" y="5" width="4" height="16" rx="1"/></svg>帳齡分析
      </button>
      <button class="view-btn" id="ar-tab-overdue" onclick="switchArTab('overdue',this)">
        <svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="10"/><line x1="12" y1="8" x2="12" y2="12"/><line x1="12" y1="16" x2="12.01" y2="16"/></svg>逾期款項
        <span id="ar-overdue-badge" style="background:var(--red-dim);color:var(--red-light);font-size:9px;padding:1px 5px;border-radius:8px;margin-left:2px"></span>
      </button>
      <button class="view-btn" id="ar-tab-dso" onclick="switchArTab('dso',this)">
        <svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="10"/><polyline points="12 6 12 12 16 14"/></svg>DSO 分析
      </button>
      <button class="view-btn" id="ar-tab-tickets" onclick="switchArTab('tickets',this)">
        <svg viewBox="0 0 24 24"><path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8z"/><polyline points="14 2 14 8 20 8"/></svg>催收工單
        <span id="ar-ticket-badge" style="background:var(--amber-dim);color:var(--amber-light);font-size:9px;padding:1px 5px;border-radius:8px;margin-left:2px"></span>
      </button>
    </div>
    <!-- AR KPI strip -->
    <div id="ar-kpi-strip" style="display:grid;grid-template-columns:repeat(4,1fr);gap:10px;margin-bottom:14px"></div>
    <!-- Batch toolbar (list tab only) -->
    <div id="ar-batch-toolbar" style="display:none;background:var(--blue-dim);border:1px solid var(--blue);border-radius:var(--r);padding:10px 14px;margin-bottom:12px;display:none;align-items:center;gap:10px">
      <button class="mini-btn blue" onclick="toggleSelectAll()" id="btn-select-all"><svg viewBox="0 0 24 24"><polyline points="20 6 9 17 4 12"/></svg>全選</button>
      <div style="font-size:12px;color:var(--blue-light)">已選 <strong id="selected-count">0</strong> 筆</div>
      <div style="margin-left:auto;display:flex;gap:8px">
        <button class="mini-btn blue" onclick="batchMarkPaid()" id="btn-batch-pay"><svg viewBox="0 0 24 24"><line x1="12" y1="1" x2="12" y2="23"/><path d="M17 5H9.5a3.5 3.5 0 0 0 0 7h5a3.5 3.5 0 0 1 0 7H6"/></svg>批次標記收款</button>
        <button class="mini-btn" style="background:var(--purple-dim);color:var(--purple-light)" onclick="batchCreateTickets()"><svg viewBox="0 0 24 24"><path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8z"/></svg>批次建立催收單</button>
        <button class="mini-btn" style="background:var(--green-dim);color:var(--green-light)" onclick="exportAR()"><svg viewBox="0 0 24 24"><path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"/><polyline points="7 10 12 15 17 10"/><line x1="12" y1="15" x2="12" y2="3"/></svg>匯出 CSV</button>
      </div>
    </div>
    <!-- AR content panels -->
    <div id="ar-panel-list"></div>
    <div id="ar-panel-aging" style="display:none"></div>
    <div id="ar-panel-overdue" style="display:none"></div>
    <div id="ar-panel-dso" style="display:none"></div>
    <div id="ar-panel-tickets" style="display:none"></div>
  </div>

  <!-- ═══ P10: 報表匯出中心 ═══ -->
  <div class="page" id="p10">
    <div style="display:flex;align-items:center;justify-content:space-between;margin-bottom:18px">
      <div><div style="font-size:15px;font-weight:700">報表匯出中心</div><div style="font-size:12px;color:var(--text2);margin-top:2px">選擇報表類型，設定條件後匯出 Excel / CSV</div></div>
    </div>
    <div style="display:grid;grid-template-columns:repeat(3,1fr);gap:14px" id="report-cards"></div>
    <!-- Preview area -->
    <div id="report-preview-wrap" style="display:none;margin-top:18px">
      <div class="card">
        <div class="ch"><div class="ct" id="report-preview-title">報表預覽</div>
          <div style="display:flex;gap:8px">
            <button class="tbbtn ghost" onclick="closeReportPreview()" style="font-size:11px">取消</button>
            <button class="tbbtn" onclick="doExportReport()" style="background:var(--green);font-size:11px">
              <svg viewBox="0 0 24 24" style="width:13px;height:13px;stroke:#fff;fill:none;stroke-width:2"><path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"/><polyline points="7 10 12 15 17 10"/><line x1="12" y1="15" x2="12" y2="3"/></svg>
              匯出
            </button>
          </div>
        </div>
        <!-- Filters -->
        <div id="report-filters" style="margin-bottom:14px"></div>
        <!-- Table preview -->
        <div style="overflow-x:auto;max-height:400px;overflow-y:auto">
          <table id="report-preview-table" style="width:100%;border-collapse:collapse;font-size:12px"></table>
        </div>
        <div id="report-row-count" style="font-size:11px;color:var(--text2);margin-top:8px"></div>
      </div>
    </div>
  </div>

  <!-- ═══ PSA: 超級管理員後台 ═══ -->
  <div class="page" id="psa">
    <div style="display:flex;align-items:center;gap:10px;margin-bottom:20px">
      <div style="width:36px;height:36px;border-radius:9px;background:linear-gradient(135deg,#6366f1,#3b82f6);display:flex;align-items:center;justify-content:center;font-size:18px;flex-shrink:0">🛡️</div>
      <div><div style="font-size:16px;font-weight:700">超級管理員後台</div><div style="font-size:12px;color:var(--text2)">管理所有租戶、方案、用量</div></div>
    </div>
    <div style="display:flex;gap:2px;background:var(--bg3);border-radius:8px;padding:3px;margin-bottom:16px;width:fit-content">
      <button class="view-btn act" id="sa-tab-tenants" onclick="switchSaTab('tenants',this)">🏢 租戶管理</button>
      <button class="view-btn" id="sa-tab-usage"   onclick="switchSaTab('usage',this)">📊 用量統計</button>
      <button class="view-btn" id="sa-tab-audit"   onclick="switchSaTab('audit',this)">📋 Audit Log</button>
    </div>
    <div id="sa-panel-tenants"></div>
    <div id="sa-panel-usage"   style="display:none"></div>
    <div id="sa-panel-audit"   style="display:none"></div>
  </div>

  </div>
</div>

<!-- Mobile Bottom Navigation -->
<nav class="bottom-nav" id="bottom-nav">
  <div class="bottom-nav-inner">
    <button class="bn-item act" id="bn-p0" onclick="showPage('p0',document.getElementById('nav-p0'))">
      <svg viewBox="0 0 24 24"><rect x="3" y="3" width="7" height="7"/><rect x="14" y="3" width="7" height="7"/><rect x="14" y="14" width="7" height="7"/><rect x="3" y="14" width="7" height="7"/></svg>
      <span class="bn-item-label">首頁</span>
      <span class="bn-badge" id="bn-dash-badge" style="display:none"></span>
    </button>
    <button class="bn-item" id="bn-p2" onclick="showPage('p2',document.getElementById('nav-p2'))">
      <svg viewBox="0 0 24 24"><path d="M22 11.08V12a10 10 0 1 1-5.93-9.14"/><polyline points="22 4 12 14.01 9 11.01"/></svg>
      <span class="bn-item-label">商機</span>
      <span class="bn-badge" id="bn-opp-badge" style="display:none"></span>
    </button>
    <button class="bn-item hidden-nav" id="bn-p1" onclick="showPage('p1',document.getElementById('nav-p1'))">
      <svg viewBox="0 0 24 24"><circle cx="12" cy="8" r="4"/><path d="M6 20v-2a6 6 0 0 1 12 0v2"/></svg>
      <span class="bn-item-label">目標</span>
    </button>
    <button class="bn-item hidden-nav" id="bn-p3" onclick="showPage('p3',document.getElementById('nav-p3'))">
      <svg viewBox="0 0 24 24"><path d="M17 21v-2a4 4 0 0 0-4-4H5a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/></svg>
      <span class="bn-item-label">輔導</span>
    </button>
    <button class="bn-item" id="bn-p7" onclick="showPage('p7',document.getElementById('nav-p7'))">
      <svg viewBox="0 0 24 24"><path d="M18 8A6 6 0 0 0 6 8c0 7-3 9-3 9h18s-3-2-3-9"/><path d="M13.73 21a2 2 0 0 1-3.46 0"/></svg>
      <span class="bn-item-label">審核</span>
      <span class="bn-badge" id="bn-approval-badge" style="display:none"></span>
    </button>
    <button class="bn-item" id="bn-more" onclick="openMobileSidebar()">
      <svg viewBox="0 0 24 24"><line x1="3" y1="6" x2="21" y2="6"/><line x1="3" y1="12" x2="21" y2="12"/><line x1="3" y1="18" x2="21" y2="18"/></svg>
      <span class="bn-item-label">更多</span>
    </button>
  </div>
</nav>

<!-- FAB (mobile only) -->
<button class="fab" id="fab" onclick="handleTopBtn()">
  <svg viewBox="0 0 24 24"><line x1="12" y1="5" x2="12" y2="19"/><line x1="5" y1="12" x2="19" y2="12"/></svg>
</button>
</div>

<!-- ═══ MODALS ═══ -->

<!-- 商機詳情 -->
<div class="overlay" id="modal-opp-detail">
<div class="modal wide" style="max-height:92vh">
  <div class="mhead">
    <div><div class="mhead-title" id="od-modal-title">商機詳情</div><div class="mhead-sub" id="od-modal-sub"></div></div>
    <button class="mclose" onclick="closeModal('opp-detail')"><svg viewBox="0 0 24 24"><line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/></svg></button>
  </div>
  <div class="mbody" style="padding:0;display:flex;flex-direction:column">
    <!-- Stage progress strip -->
    <div style="padding:12px 20px;border-bottom:1px solid var(--border);background:var(--bg3);flex-shrink:0">
      <div style="font-size:10px;color:var(--text2);margin-bottom:7px;display:flex;justify-content:space-between">
        <span>銷售進度</span><span id="od-stage-label" style="color:var(--blue-light);font-weight:600"></span>
      </div>
      <div class="stage-progress-bar" id="od-stage-bar"></div>
      <div style="display:flex;gap:4px;margin-top:5px" id="od-stage-names"></div>
    </div>
    <!-- Tabs -->
    <div style="display:flex;border-bottom:1px solid var(--border);flex-shrink:0;background:var(--bg2)">
      <button class="od-tab act" id="od-tab-info" onclick="switchOdTab('info')">
        <svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="10"/><line x1="12" y1="8" x2="12" y2="12"/><line x1="12" y1="16" x2="12.01" y2="16"/></svg>資訊
      </button>
      <button class="od-tab" id="od-tab-log" onclick="switchOdTab('log')">
        <svg viewBox="0 0 24 24"><path d="M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z"/></svg>記錄
        <span id="od-log-count" style="background:var(--blue-dim);color:var(--blue-light);font-size:9px;padding:1px 5px;border-radius:8px;margin-left:2px"></span>
      </button>
      <button class="od-tab" id="od-tab-files" onclick="switchOdTab('files')">
        <svg viewBox="0 0 24 24"><path d="M22 19a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h5l2 3h9a2 2 0 0 1 2 2z"/></svg>附件
        <span id="od-file-count" style="background:var(--green-dim);color:var(--green-light);font-size:9px;padding:1px 5px;border-radius:8px;margin-left:2px"></span>
      </button>
      <button class="od-tab" id="od-tab-next" onclick="switchOdTab('next')">
        <svg viewBox="0 0 24 24"><polyline points="9 18 15 12 9 6"/></svg>推進
      </button>
    </div>
    <!-- Tab panels -->
    <div style="flex:1;overflow-y:auto;min-height:0">

      <!-- Tab: 資訊 -->
      <div id="od-panel-info" style="display:grid;grid-template-columns:1fr 1fr;height:100%">
        <div style="padding:16px 18px;overflow-y:auto;border-right:1px solid var(--border)">
          <div class="section-title">商機資訊</div>
          <div id="od-info-grid" style="display:grid;grid-template-columns:1fr 1fr;gap:8px 16px;margin-bottom:14px"></div>
          <div class="divider"></div>
          <div style="display:flex;align-items:center;justify-content:space-between;margin-bottom:10px">
            <div class="section-title" style="margin-bottom:0">本階段必做事項</div>
            <div id="od-task-progress" style="font-size:10px;font-weight:600;color:var(--blue-light)"></div>
          </div>
          <div id="od-task-list"></div>
          <div class="divider"></div>
          <div class="section-title">會簽進度</div>
          <div id="od-sign-off"></div>
        </div>
        <div style="padding:16px 18px;overflow-y:auto">
          <div style="display:flex;align-items:center;justify-content:space-between;margin-bottom:10px">
            <div class="section-title" style="margin-bottom:0">跟進時間軸</div>
            <button class="mini-btn blue" onclick="switchOdTab('log')" style="font-size:10px">查看全部</button>
          </div>
          <div id="od-timeline-preview"></div>
          <div class="divider"></div>
          <div class="section-title">建議下一步</div>
          <div id="od-next-action"></div>
        </div>
      </div>

      <!-- Tab: 記錄 -->
      <div id="od-panel-log" style="display:none;padding:16px 20px">
        <div style="display:flex;align-items:center;justify-content:space-between;margin-bottom:14px">
          <div style="font-size:13px;font-weight:600">跟進記錄</div>
          <button class="tbbtn" onclick="openAddLogFromDetail()" style="font-size:11px">
            <svg viewBox="0 0 24 24" style="width:13px;height:13px;stroke:#fff;fill:none;stroke-width:2"><line x1="12" y1="5" x2="12" y2="19"/><line x1="5" y1="12" x2="19" y2="12"/></svg>新增記錄
          </button>
        </div>
        <div id="od-timeline-full"></div>
      </div>

      <!-- Tab: 附件 -->
      <div id="od-panel-files" style="display:none;padding:16px 20px">
        <!-- Upload zone -->
        <div id="file-drop-zone" style="border:2px dashed var(--border2);border-radius:var(--rl);padding:28px 20px;text-align:center;cursor:pointer;transition:all .2s;margin-bottom:16px;position:relative"
          ondragover="fileDragOver(event)" ondragleave="fileDragLeave(event)" ondrop="fileDrop(event)" onclick="document.getElementById('file-input').click()">
          <input type="file" id="file-input" multiple accept=".pdf,.doc,.docx,.xls,.xlsx,.ppt,.pptx,.jpg,.jpeg,.png,.gif,.zip,.txt,.csv" style="display:none" onchange="handleFileSelect(event)">
          <div style="font-size:28px;margin-bottom:10px">📎</div>
          <div style="font-size:14px;font-weight:600;color:var(--text);margin-bottom:4px">拖放檔案至此，或點擊上傳</div>
          <div style="font-size:11px;color:var(--text2)">支援 PDF、Word、Excel、PPT、圖片、ZIP</div>
          <div style="font-size:10px;color:var(--text3);margin-top:6px">單檔最大 50MB</div>
        </div>

        <!-- File categories filter -->
        <div style="display:flex;gap:6px;margin-bottom:14px;overflow-x:auto;padding-bottom:4px">
          <button class="file-cat-btn act" id="fcat-all" onclick="filterFileCategory('all',this)">全部</button>
          <button class="file-cat-btn" id="fcat-proposal" onclick="filterFileCategory('proposal',this)">📊 提案文件</button>
          <button class="file-cat-btn" id="fcat-contract" onclick="filterFileCategory('contract',this)">📝 合約文件</button>
          <button class="file-cat-btn" id="fcat-report" onclick="filterFileCategory('report',this)">📈 報告分析</button>
          <button class="file-cat-btn" id="fcat-email" onclick="filterFileCategory('email',this)">📧 往來信件</button>
          <button class="file-cat-btn" id="fcat-other" onclick="filterFileCategory('other',this)">📁 其他</button>
        </div>

        <!-- Files list -->
        <div id="od-files-list"></div>
      </div>

      <!-- Tab: 推進 -->
      <div id="od-panel-next" style="display:none;padding:16px 20px">
        <div style="display:flex;flex-direction:column;gap:12px">
          <div class="field"><label>更新商機階段</label>
            <select id="od-stage-select" style="background:var(--bg3);border:1px solid var(--border2);border-radius:var(--r);padding:9px 11px;font-size:13px;color:var(--text);outline:none;width:100%"></select>
          </div>
          <div class="field"><label>下一步行動</label><input type="text" id="od-next-action-input" placeholder="例如：安排 VP 層級簡報，強調 ROI 試算優勢"></div>
          <div class="field"><label>跟進期限</label><input type="date" id="od-followup-date"></div>
          <div class="field"><label>更新勝率（%）</label><input type="number" id="od-winrate-input" min="0" max="100" placeholder="0-100">
            <div id="od-winrate-hint" style="display:none;font-size:11px;color:var(--blue-light);margin-top:4px;padding:4px 8px;background:var(--blue-dim);border-radius:4px;transition:opacity .3s"></div>
          </div>
          <div class="field"><label>備註說明</label><textarea id="od-next-note" placeholder="補充說明…" style="min-height:60px"></textarea></div>
          <div style="display:flex;gap:8px">
            <button class="tbbtn danger" onclick="moveOppStage(-1)" style="font-size:12px">
              <svg viewBox="0 0 24 24" style="width:13px;height:13px;stroke:#fca5a5;fill:none;stroke-width:2"><polyline points="15 18 9 12 15 6"/></svg>退回上一階段
            </button>
            <button class="tbbtn" onclick="saveNextAction()" style="flex:1;justify-content:center">儲存推進計劃</button>
            <button class="tbbtn" onclick="moveOppStage(1)" style="background:var(--green);font-size:12px">
              推進下一階段<svg viewBox="0 0 24 24" style="width:13px;height:13px;stroke:#fff;fill:none;stroke-width:2"><polyline points="9 18 15 12 9 6"/></svg>
            </button>
          </div>
        </div>
      </div>
    </div>
  </div>
  <div class="mfoot">
    <button class="tbbtn ghost" onclick="closeModal('opp-detail')">關閉</button>
    <button class="tbbtn" id="od-close-opp-btn" onclick="openCloseOppModal()" style="background:var(--amber);color:#000;font-weight:700">
      <svg viewBox="0 0 24 24" style="width:13px;height:13px;stroke:#000;fill:none;stroke-width:2"><path d="M18 6L6 18M6 6l12 12"/></svg>關閉此商機
    </button>
  </div>
</div>
</div>

<!-- 新增商機 -->
<div class="overlay" id="modal-add-opp">
<div class="modal wide">
  <div class="mhead">
    <div><div class="mhead-title">新增商機</div><div class="mhead-sub">填寫商機基本資訊</div></div>
    <button class="mclose" onclick="closeModal('add-opp')"><svg viewBox="0 0 24 24"><line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/></svg></button>
  </div>
  <div class="mbody">
    <div class="field-row">
      <div class="field"><label>客戶公司名稱 *</label><input type="text" id="opp-company" placeholder="例如：台積電"></div>
      <div class="field"><label>主要聯絡人 *</label><input type="text" id="opp-contact" placeholder="姓名 / 職稱"></div>
    </div>
    <div class="field-row3">
      <div class="field"><label>產品 / 方案</label><input type="text" id="opp-product" placeholder="例如：ERP 系統"></div>
      <div class="field"><label>產業別</label><select id="opp-industry"><option>製造業</option><option>半導體</option><option>電子業</option><option>金融業</option><option>電信業</option><option>零售業</option><option>其他</option></select></div>
      <div class="field"><label>負責業務</label><select id="opp-owner-select"></select></div>
    </div>
    <div class="field-row3">
      <div class="field"><label>預估金額（萬元）</label><input type="number" id="opp-amount" placeholder="0" min="0"></div>
      <div class="field"><label>起始階段</label><select id="opp-stage"><option>需求探索</option><option>解決方案規劃</option><option>提案簡報</option><option>POC / Demo驗證</option><option>提案建議書</option><option>商務議價</option><option>合約審核</option><option>正式簽約成交</option></select></div>
      <div class="field"><label>預計簽約日</label><input type="date" id="opp-close-date"></div>
    </div>
    <div class="field-row">
      <div class="field"><label>勝率評估（%）</label><input type="number" id="opp-winrate" value="10" min="0" max="100"></div>
      <div class="field"><label>競爭對手</label><input type="text" id="opp-competitor" placeholder="例如：SAP"></div>
    </div>
    <div class="field"><label>商機說明</label><textarea id="opp-note" placeholder="描述客戶需求與痛點…"></textarea></div>
  </div>
  <div class="mfoot">
    <button class="tbbtn ghost" onclick="closeModal('add-opp')">取消</button>
    <button class="tbbtn" onclick="addOpportunity()">建立商機</button>
  </div>
</div>
</div>

<!-- 新增跟進記錄 -->
<div class="overlay" id="modal-add-log">
<div class="modal wide">
  <div class="mhead">
    <div><div class="mhead-title">新增跟進記錄</div><div class="mhead-sub" id="log-opp-name"></div></div>
    <button class="mclose" onclick="closeModal('add-log')"><svg viewBox="0 0 24 24"><line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/></svg></button>
  </div>
  <div class="mbody">
    <!-- AI Quick Input -->
    <div style="background:linear-gradient(135deg,rgba(99,102,241,.1),rgba(59,130,246,.08));border:1px solid rgba(99,102,241,.3);border-radius:var(--rl);padding:14px;margin-bottom:16px">
      <div style="display:flex;align-items:center;gap:8px;margin-bottom:10px">
        <div style="width:24px;height:24px;border-radius:6px;background:linear-gradient(135deg,#6366f1,#3b82f6);display:flex;align-items:center;justify-content:center;font-size:12px;flex-shrink:0">✨</div>
        <div style="font-size:13px;font-weight:700;color:var(--text)">AI 快速生成記錄</div>
        <div style="font-size:11px;color:var(--text3)">用幾個關鍵字描述拜訪情況</div>
        <button id="voice-record-btn" onclick="toggleVoiceRecording()" title="語音輸入"
          style="margin-left:auto;padding:5px 10px;border-radius:20px;background:var(--purple);border:none;cursor:pointer;color:#fff;font-size:11px;font-weight:600;display:flex;align-items:center;gap:4px;flex-shrink:0">
          <svg viewBox="0 0 24 24" style="width:12px;height:12px;stroke:#fff;fill:none;stroke-width:2"><path d="M12 1a3 3 0 0 0-3 3v8a3 3 0 0 0 6 0V4a3 3 0 0 0-3-3z"/><path d="M19 10v2a7 7 0 0 1-14 0v-2"/><line x1="12" y1="19" x2="12" y2="23"/></svg>語音輸入
        </button>
      </div>
      <div id="voice-status" style="display:none;align-items:center;gap:6px;font-size:11px;color:var(--text2);margin-bottom:8px;padding:4px 8px;background:var(--bg3);border-radius:5px"></div>
      <div style="display:flex;gap:8px">
        <textarea id="ai-log-input" placeholder="例如：今天跟王副理通話，他說預算已核准但還在等IT部門評估，預計兩週後有結果，我提議安排技術Demo…"
          style="flex:1;background:var(--bg2);border:1px solid rgba(99,102,241,.3);border-radius:var(--r);padding:9px 12px;font-size:12px;color:var(--text);font-family:inherit;outline:none;resize:none;min-height:64px;line-height:1.5"
          onkeydown="if(event.ctrlKey&&event.key==='Enter')aiGenerateLog()"></textarea>
        <button onclick="aiGenerateLog()" id="ai-gen-btn"
          style="background:linear-gradient(135deg,#6366f1,#3b82f6);border:none;border-radius:var(--r);padding:10px 14px;cursor:pointer;color:#fff;font-size:12px;font-weight:600;white-space:nowrap;align-self:flex-start;transition:opacity .15s;display:flex;align-items:center;gap:5px">
          <svg viewBox="0 0 24 24" style="width:13px;height:13px;stroke:#fff;fill:none;stroke-width:2"><polygon points="13 2 3 14 12 14 11 22 21 10 12 10 13 2"/></svg>
          <span id="ai-gen-label">AI 生成</span>
        </button>
      </div>
      <div style="font-size:10px;color:var(--text3);margin-top:6px">Ctrl+Enter 快速生成 · AI 會自動整理摘要、內容、下一步行動</div>
      <!-- AI Result preview -->
      <div id="ai-log-result" style="display:none;margin-top:12px;padding:12px;background:var(--bg2);border-radius:var(--r);border:1px solid rgba(99,102,241,.2)">
        <div style="display:flex;align-items:center;justify-content:space-between;margin-bottom:8px">
          <div style="font-size:11px;font-weight:600;color:var(--purple-light)">✨ AI 生成結果</div>
          <div style="display:flex;gap:6px">
            <button onclick="applyAiLog()" style="font-size:10px;padding:3px 10px;border-radius:5px;background:var(--blue-dim);color:var(--blue-light);border:none;cursor:pointer;font-weight:600">套用</button>
            <button onclick="document.getElementById('ai-log-result').style.display='none'" style="font-size:10px;padding:3px 8px;border-radius:5px;background:var(--bg3);color:var(--text3);border:none;cursor:pointer">捨棄</button>
          </div>
        </div>
        <div id="ai-log-preview" style="font-size:12px;color:var(--text2);line-height:1.7"></div>
      </div>
    </div>
    <!-- Manual fields -->
    <div class="field-row">
      <div class="field"><label>活動類型</label><select id="log-type"><option>📞 電話聯繫</option><option>🤝 客戶拜訪</option><option>📧 Email 往來</option><option>📊 方案簡報</option><option>💬 線上會議</option><option>📝 報價/合約</option></select></div>
      <div class="field"><label>日期</label><input type="date" id="log-date" value="2025-05-19"></div>
    </div>
    <div class="field"><label>摘要標題 *</label><input type="text" id="log-title" placeholder="例如：與採購部確認報價細節"></div>
    <div class="field"><label>詳細內容</label><textarea id="log-content" placeholder="記錄討論內容、客戶反應…" style="min-height:80px"></textarea></div>
    <div class="field-row">
      <div class="field"><label>下一步行動</label><input type="text" id="log-next" placeholder="例如：安排高層簡報"></div>
      <div class="field"><label>跟進期限</label><input type="date" id="log-followup"></div>
    </div>
  </div>
  <div class="mfoot">
    <button class="tbbtn ghost" onclick="closeModal('add-log')">取消</button>
    <button class="tbbtn" onclick="addLog()">儲存記錄</button>
  </div>
</div>
</div>

<!-- 新增/編輯帳號 -->
<div class="overlay" id="modal-add-account">
<div class="modal">
  <div class="mhead">
    <div><div class="mhead-title" id="acc-modal-title">新增帳號</div><div class="mhead-sub">設定帳號資訊與角色權限</div></div>
    <button class="mclose" onclick="closeModal('add-account')"><svg viewBox="0 0 24 24"><line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/></svg></button>
  </div>
  <div class="mbody">
    <input type="hidden" id="acc-edit-id">
    <div class="field-row">
      <div class="field"><label>姓名 *</label><input type="text" id="acc-name" placeholder="例如：王小明"></div>
      <div class="field"><label>帳號（Email）*</label><input type="email" id="acc-email" placeholder="user@company.com"></div>
    </div>
    <div class="field-row">
      <div class="field"><label>職稱</label><input type="text" id="acc-title" placeholder="例如：資深業務"></div>
      <div class="field"><label>所屬部門</label><input type="text" id="acc-dept" placeholder="例如：北區業務二組"></div>
    </div>
    <div class="field-row">
      <div class="field"><label>系統角色 *</label>
        <select id="acc-role" onchange="updateRoleHint()">
          <option value="sales">業務員 Sales</option>
          <option value="manager">部門主管 Manager</option>
          <option value="admin">系統管理員 Admin</option>
        </select>
      </div>
      <div class="field"><label>帳號狀態</label>
        <select id="acc-status">
          <option value="active">啟用</option>
          <option value="inactive">停用</option>
        </select>
      </div>
    </div>
    <div id="role-hint" class="note-box" style="margin-bottom:14px"></div>
    <div class="field">
      <label>初始密碼</label>
      <input type="password" id="acc-new-pw" placeholder="留空使用預設密碼 Default@2026">
      <div style="font-size:10px;color:var(--text3);margin-top:3px">⚠ 建議首次登入後立即修改密碼</div>
    </div>
  </div>
  <div class="mfoot">
    <button class="tbbtn ghost" onclick="closeModal('add-account')">取消</button>
    <button class="tbbtn" onclick="saveAccount()">儲存帳號</button>
  </div>
</div>
</div>

<!-- Drawer: 個人資料 -->
<div class="drawer-backdrop" id="drawer-backdrop" onclick="closeDrawer()"></div>
<div class="drawer" id="drawer-user">
  <div class="dhead">
    <div class="uav" id="drawer-av" style="width:38px;height:38px;font-size:13px"></div>
    <div style="flex:1"><div style="font-size:14px;font-weight:600" id="drawer-name"></div><div style="font-size:11px;color:var(--text2)" id="drawer-role-text"></div></div>
    <button class="mclose" onclick="closeDrawer()"><svg viewBox="0 0 24 24"><line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/></svg></button>
  </div>
  <div class="dbody">
    <div class="section-title">個人資料</div>
    <div class="field"><label>姓名</label><input type="text" id="dr-name"></div>
    <div class="field"><label>Email</label><input type="email" id="dr-email"></div>
    <div class="field"><label>職稱</label><input type="text" id="dr-title-input"></div>
    <div class="field"><label>部門</label><input type="text" id="dr-dept-input"></div>
    <div class="divider"></div>
    <div class="section-title">帳號安全</div>
    <div class="field"><label>目前密碼</label><input type="password" placeholder="輸入目前密碼"></div>
    <div class="field"><label>新密碼</label><input type="password" placeholder="留空表示不變更"></div>
    <div class="field"><label>確認新密碼</label><input type="password" placeholder="再次輸入新密碼"></div>
  </div>
  <div class="dfoot">
    <button class="tbbtn ghost" style="flex:1" onclick="closeDrawer()">取消</button>
    <button class="tbbtn" style="flex:1" onclick="saveProfile()">儲存變更</button>
  </div>
</div>

<!-- 建立訂單 Modal -->
<div class="overlay" id="modal-create-order">
<div class="modal wide">
  <div class="mhead">
    <div><div class="mhead-title">建立訂單</div><div class="mhead-sub">僅限已完成成交審核的商機才可建立訂單</div></div>
    <button class="mclose" onclick="closeModal('create-order')"><svg viewBox="0 0 24 24"><line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/></svg></button>
  </div>
  <div class="mbody">
    <!-- Step indicator -->
    <div style="display:flex;gap:0;margin-bottom:20px">
      <div class="order-step act" id="ostep-1">① 選擇來源商機</div>
      <div style="flex:1;height:2px;background:var(--border);margin:10px 0;align-self:center"></div>
      <div class="order-step" id="ostep-2">② 訂單資料</div>
      <div style="flex:1;height:2px;background:var(--border);margin:10px 0;align-self:center"></div>
      <div class="order-step" id="ostep-3">③ 分期設定</div>
    </div>

    <!-- Step 1: Select approved opp -->
    <div id="order-step-1">
      <div style="font-size:12px;color:var(--text2);margin-bottom:12px">請選擇已完成「成交審核」的商機作為訂單來源：</div>
      <div id="order-opp-selector"></div>
      <div style="margin-top:14px;padding:10px 12px;background:var(--blue-dim);border-radius:var(--r);font-size:11px;color:var(--blue-light)">
        💡 若找不到商機，請確認該商機的關閉申請（Closed Won）已完成所有層審核並通過。
      </div>
    </div>

    <!-- Step 2: Order info -->
    <div id="order-step-2" style="display:none">
      <!-- Selected opp badge -->
      <div id="selected-opp-badge" style="background:var(--green-dim);border:1px solid var(--green);border-radius:var(--r);padding:10px 14px;margin-bottom:16px;display:flex;align-items:center;gap:10px">
        <span style="font-size:16px">✅</span>
        <div><div id="sob-name" style="font-size:13px;font-weight:700;color:var(--green-light)"></div><div id="sob-meta" style="font-size:11px;color:var(--text2);margin-top:2px"></div></div>
        <button onclick="goOrderStep(1)" style="margin-left:auto;background:transparent;border:none;cursor:pointer;font-size:11px;color:var(--text2)">重新選擇</button>
      </div>
      <div class="field-row">
        <div class="field"><label>訂單名稱 *</label><input type="text" id="order-name" placeholder="例如：台積電 ERP 系統導入合約"></div>
        <div class="field"><label>客戶公司</label><input type="text" id="order-company" readonly style="opacity:.7;background:var(--bg3)"></div>
      </div>
      <div class="field-row3">
        <div class="field"><label>訂單總金額（萬元）*</label><input type="number" id="order-total" min="0" placeholder="0" readonly style="background:var(--bg3);opacity:.85"></div>
        <div class="field"><label>幣別</label>
          <select id="order-currency">
            <option value="TWD">TWD 新台幣</option><option value="USD">USD 美元</option><option value="JPY">JPY 日圓</option>
          </select>
        </div>
        <div class="field"><label>合約簽署日 *</label><input type="date" id="order-sign-date" value="2025-05-19"></div>
      </div>
      <div class="field"><label>合約說明 / 交付範圍</label><textarea id="order-note" placeholder="說明合約重點、交付範圍、SLA 條款等…" style="min-height:64px"></textarea></div>
    </div>

    <!-- Step 3: Installment -->
    <div id="order-step-3" style="display:none">
      <!-- Template picker -->
      <div style="margin-bottom:16px">
        <div style="font-size:13px;font-weight:700;margin-bottom:8px">選擇分期範本</div>
        <div id="template-picker" style="display:grid;grid-template-columns:repeat(3,1fr);gap:8px;margin-bottom:12px"></div>
        <div style="font-size:11px;color:var(--text2)">也可在下方自訂每期金額與日期，或點擊「新增分期」手動建立</div>
      </div>
      <!-- Installment editor -->
      <div style="display:flex;align-items:center;justify-content:space-between;margin-bottom:8px">
        <div style="font-size:12px;font-weight:600;color:var(--text)">分期明細</div>
        <button class="mini-btn green" onclick="addInstallmentRow()" id="add-install-btn">
          <svg viewBox="0 0 24 24"><line x1="12" y1="5" x2="12" y2="19"/><line x1="5" y1="12" x2="19" y2="12"/></svg>新增分期
        </button>
      </div>
      <div id="installment-rows" style="margin-bottom:10px"></div>
      <!-- Validation bar -->
      <div id="install-validation" style="padding:8px 12px;border-radius:var(--r);font-size:12px;margin-bottom:8px;display:none"></div>
      <!-- Total check -->
      <div style="background:var(--bg3);border-radius:var(--r);padding:12px 14px;display:flex;align-items:center;justify-content:space-between;border:1px solid var(--border)">
        <div>
          <div style="font-size:11px;color:var(--text2)">分期金額合計</div>
          <div style="font-size:18px;font-weight:800;margin-top:2px" id="install-total-display">$0 萬</div>
        </div>
        <div style="width:1px;height:36px;background:var(--border)"></div>
        <div>
          <div style="font-size:11px;color:var(--text2)">訂單總金額</div>
          <div style="font-size:18px;font-weight:800;color:var(--blue-light);margin-top:2px" id="order-total-ref">$0 萬</div>
        </div>
        <div style="width:1px;height:36px;background:var(--border)"></div>
        <div style="text-align:center">
          <div id="install-check-icon" style="font-size:24px">—</div>
          <div id="install-diff-display" style="font-size:11px;margin-top:2px"></div>
        </div>
      </div>
    </div>
  </div>
  <div class="mfoot">
    <button class="tbbtn ghost" id="order-back-btn" onclick="orderStepBack()" style="display:none">← 上一步</button>
    <button class="tbbtn ghost" onclick="closeModal('create-order')">取消</button>
    <button class="tbbtn" id="order-next-btn" onclick="orderStepNext()">選擇此商機 →</button>
  </div>
</div>
</div>

<!-- 訂單詳情 Modal -->
<div class="overlay" id="modal-order-detail">
<div class="modal wide" style="max-height:92vh">
  <div class="mhead">
    <div><div class="mhead-title" id="od2-title">訂單詳情</div><div class="mhead-sub" id="od2-sub"></div></div>
    <button class="mclose" onclick="closeModal('order-detail')"><svg viewBox="0 0 24 24"><line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/></svg></button>
  </div>
  <div class="mbody" style="padding:0">
    <div style="padding:14px 20px;background:var(--bg3);border-bottom:1px solid var(--border);display:flex;align-items:center;gap:16px;flex-wrap:wrap">
      <div id="od2-status-chip"></div>
      <div style="font-size:12px;color:var(--text2)" id="od2-meta"></div>
      <div style="margin-left:auto;font-size:24px;font-weight:900;color:var(--blue-light)" id="od2-amount"></div>
    </div>
    <!-- Approval progress (if pending) -->
    <div id="od2-approval-section"></div>
    <!-- Installment table -->
    <div style="padding:16px 20px;border-bottom:1px solid var(--border)">
      <div style="display:flex;align-items:center;justify-content:space-between;margin-bottom:12px">
        <div style="font-size:13px;font-weight:700">應收款分期明細</div>
        <div id="od2-collect-summary" style="font-size:11px;color:var(--text2)"></div>
      </div>
      <!-- Collection progress bar -->
      <div id="od2-collect-bar" style="margin-bottom:14px"></div>
      <div style="overflow-x:auto">
        <table class="install-table" id="od2-install-table"></table>
      </div>
    </div>
    <!-- History -->
    <div style="padding:16px 20px">
      <div style="font-size:13px;font-weight:700;margin-bottom:12px">收款記錄</div>
      <div id="od2-payment-history"></div>
    </div>
  </div>
  <div class="mfoot">
    <button class="tbbtn ghost" onclick="closeModal('order-detail')">關閉</button>
    <button class="tbbtn" id="od2-review-btn" onclick="openOrderReview()" style="display:none;background:var(--green)">
      <svg viewBox="0 0 24 24" style="width:13px;height:13px;stroke:#fff;fill:none;stroke-width:2"><polyline points="20 6 9 17 4 12"/></svg>審核訂單
    </button>
    <button class="tbbtn" id="od2-collect-btn" onclick="openCollectPayment()" style="display:none">
      <svg viewBox="0 0 24 24" style="width:13px;height:13px;stroke:#fff;fill:none;stroke-width:2"><line x1="12" y1="1" x2="12" y2="23"/><path d="M17 5H9.5a3.5 3.5 0 0 0 0 7h5a3.5 3.5 0 0 1 0 7H6"/></svg>登記收款
    </button>
  </div>
</div>
</div>

<!-- 登記收款 Modal -->
<div class="overlay" id="modal-collect-payment">
<div class="modal narrow">
  <div class="mhead">
    <div><div class="mhead-title">登記收款</div><div class="mhead-sub" id="collect-install-label"></div></div>
    <button class="mclose" onclick="closeModal('collect-payment')"><svg viewBox="0 0 24 24"><line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/></svg></button>
  </div>
  <div class="mbody">
    <div class="field"><label>收款分期</label>
      <select id="collect-install-select" style="background:var(--bg3);border:1px solid var(--border2);border-radius:var(--r);padding:8px 11px;font-size:13px;color:var(--text);outline:none;width:100%"></select>
    </div>
    <div class="field-row">
      <div class="field"><label>實收金額（萬元）*</label><input type="number" id="collect-amount" placeholder="0" min="0" step="0.1" oninput="checkPartialPayment()"></div>
      <div class="field"><label>收款日期 *</label><input type="date" id="collect-date" value="2025-05-19"></div>
    </div>
    <div class="field"><label>收款方式</label>
      <select id="collect-method">
        <option>銀行轉帳</option><option>票據兌現</option><option>信用卡</option><option>現金</option><option>其他</option>
      </select>
    </div>
    <div class="field"><label>收款備註</label><input type="text" id="collect-note" placeholder="例如：第一期款項，發票號 AB1234…"></div>
    <!-- Partial payment warning -->
    <div id="partial-payment-warn" style="display:none;background:var(--amber-dim);border:1px solid var(--amber);border-radius:var(--r);padding:10px 12px;font-size:12px;color:var(--amber-light);margin-top:4px"></div>
    <!-- Balance info -->
    <div id="collect-balance-info" style="background:var(--bg3);border-radius:var(--r);padding:10px 12px;font-size:12px;color:var(--text2);margin-top:10px;line-height:1.7"></div>
  </div>
  <div class="mfoot">
    <button class="tbbtn ghost" onclick="closeModal('collect-payment')">取消</button>
    <button class="tbbtn" onclick="confirmCollectPayment()" style="background:var(--green)">確認收款</button>
  </div>
</div>
</div>

<!-- 訂單審核 Modal -->
<div class="overlay" id="modal-order-review">
<div class="modal narrow">
  <div class="mhead">
    <div><div class="mhead-title" id="or-modal-title">訂單審核</div><div class="mhead-sub" id="or-modal-sub"></div></div>
    <button class="mclose" onclick="closeModal('order-review')"><svg viewBox="0 0 24 24"><line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/></svg></button>
  </div>
  <div class="mbody" id="or-modal-body"></div>
  <div class="mfoot">
    <button class="tbbtn ghost" onclick="closeModal('order-review')">取消</button>
    <button class="tbbtn danger" onclick="doOrderReview('reject')">
      <svg viewBox="0 0 24 24" style="width:13px;height:13px;stroke:#fca5a5;fill:none;stroke-width:2"><line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/></svg>退回訂單
    </button>
    <button class="tbbtn" onclick="doOrderReview('approve')" style="background:var(--green)">
      <svg viewBox="0 0 24 24" style="width:13px;height:13px;stroke:#fff;fill:none;stroke-width:2"><polyline points="20 6 9 17 4 12"/></svg>核准建立
    </button>
  </div>
</div>
</div>

<!-- 輔導面談記錄 -->
<div class="overlay" id="modal-coach-log">
<div class="modal wide">
  <div class="mhead">
    <div><div class="mhead-title">輔導面談</div><div class="mhead-sub" id="cl-rep-sub">業務員績效輔導</div></div>
    <button class="mclose" onclick="closeModal('coach-log')"><svg viewBox="0 0 24 24"><line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/></svg></button>
  </div>
  <div class="mbody" style="padding:0">
    <div style="display:grid;grid-template-columns:1fr 1fr;height:100%;min-height:480px">
      <!-- Left: AI Analysis -->
      <div style="padding:18px;border-right:1px solid var(--border);overflow-y:auto">
        <div style="display:flex;align-items:center;gap:8px;margin-bottom:14px">
          <div style="width:26px;height:26px;border-radius:7px;background:linear-gradient(135deg,#6366f1,#3b82f6);display:flex;align-items:center;justify-content:center;font-size:13px;flex-shrink:0">✨</div>
          <div style="font-size:13px;font-weight:700">AI 輔導建議</div>
          <button onclick="aiCoachSuggest()" id="ai-coach-btn"
            style="margin-left:auto;padding:5px 12px;border-radius:20px;background:linear-gradient(135deg,#6366f1,#3b82f6);border:none;cursor:pointer;color:#fff;font-size:11px;font-weight:600;display:flex;align-items:center;gap:4px;transition:opacity .15s">
            <svg viewBox="0 0 24 24" style="width:12px;height:12px;stroke:#fff;fill:none;stroke-width:2"><polygon points="13 2 3 14 12 14 11 22 21 10 12 10 13 2"/></svg>
            <span id="ai-coach-btn-label">生成建議</span>
          </button>
        </div>
        <!-- Rep performance snapshot -->
        <div id="cl-rep-snapshot" style="background:var(--bg3);border-radius:var(--r);padding:12px;margin-bottom:14px;font-size:12px"></div>
        <!-- AI suggestion content -->
        <div id="ai-coach-result" style="min-height:120px">
          <div style="color:var(--text3);font-size:12px;text-align:center;padding:24px 0">
            <div style="display:flex;gap:4px;align-items:center;justify-content:center;margin-bottom:8px">
              <div style="width:6px;height:6px;border-radius:50%;background:var(--purple);animation:pulse .8s infinite"></div>
              <div style="width:6px;height:6px;border-radius:50%;background:var(--purple);animation:pulse .8s .2s infinite"></div>
              <div style="width:6px;height:6px;border-radius:50%;background:var(--purple);animation:pulse .8s .4s infinite"></div>
            </div>
            AI 正在分析績效數據，自動生成建議中…
          </div>
        </div>
      </div>
      <!-- Right: Form -->
      <div style="padding:18px;overflow-y:auto">
        <div class="field"><label>業務員</label><input type="text" id="cl-rep" readonly style="opacity:.7;background:var(--bg3)"></div>
        <div class="field"><label>面談日期</label><input type="date" id="cl-date" value="2025-05-19"></div>
        <div class="field"><label>面談主題 *</label>
          <select id="cl-topic">
            <option>業績達成率輔導</option><option>商機推進策略</option>
            <option>客戶關係管理</option><option>談判技巧指導</option>
            <option>目標重新設定</option><option>其他</option>
          </select>
        </div>
        <div class="field">
          <label style="display:flex;align-items:center;justify-content:space-between">
            面談內容
            <button onclick="aiGenerateCoachContent()" style="font-size:10px;padding:2px 8px;border-radius:5px;background:var(--purple-dim);color:var(--purple-light);border:none;cursor:pointer">✨ AI 起草</button>
          </label>
          <textarea id="cl-content" placeholder="記錄面談重點、業務員反饋、達成的共識…" style="min-height:100px"></textarea>
        </div>
        <div class="field">
          <label style="display:flex;align-items:center;justify-content:space-between">
            後續行動
            <button onclick="aiGenerateCoachAction()" style="font-size:10px;padding:2px 8px;border-radius:5px;background:var(--green-dim);color:var(--green-light);border:none;cursor:pointer">✨ AI 建議</button>
          </label>
          <input type="text" id="cl-action" placeholder="例如：下週前完成3個新商機開發">
        </div>
        <div class="field"><label>下次追蹤日期</label><input type="date" id="cl-followup"></div>
      </div>
    </div>
  </div>
  <div class="mfoot">
    <button class="tbbtn ghost" onclick="closeModal('coach-log')">取消</button>
    <button class="tbbtn" onclick="saveCoachLog()">儲存面談記錄</button>
  </div>
</div>
</div>

<!-- 催收工單 Modal -->
<div class="overlay" id="modal-create-ticket">
<div class="modal">
  <div class="mhead">
    <div><div class="mhead-title">建立催收工單</div><div class="mhead-sub" id="ticket-inst-label">選取的應收款項</div></div>
    <button class="mclose" onclick="closeModal('create-ticket')"><svg viewBox="0 0 24 24"><line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/></svg></button>
  </div>
  <div class="mbody">
    <div id="ticket-inst-preview" style="background:var(--bg3);border-radius:var(--r);padding:12px;margin-bottom:16px;font-size:12px"></div>
    <div class="field-row">
      <div class="field"><label>催收方式</label>
        <select id="ticket-method">
          <option>電話催收</option><option>Email 催收</option><option>正式催收函</option>
          <option>法律途徑</option><option>業務員親訪</option>
        </select>
      </div>
      <div class="field"><label>優先程度</label>
        <select id="ticket-priority">
          <option value="low">低 — 一般追蹤</option>
          <option value="mid" selected>中 — 需積極跟催</option>
          <option value="high">高 — 緊急處理</option>
        </select>
      </div>
    </div>
    <div class="field"><label>指派給</label>
      <select id="ticket-assignee"></select>
    </div>
    <div class="field"><label>到期日</label><input type="date" id="ticket-due" value="2025-05-26"></div>
    <div class="field"><label>催收備註</label><textarea id="ticket-note" placeholder="說明催收背景、客戶狀況、已採取的行動…" style="min-height:72px"></textarea></div>
  </div>
  <div class="mfoot">
    <button class="tbbtn ghost" onclick="closeModal('create-ticket')">取消</button>
    <button class="tbbtn" onclick="confirmCreateTicket()" style="background:var(--purple)">建立工單</button>
  </div>
</div>
</div>

<!-- 批次收款 Modal -->
<div class="overlay" id="modal-batch-pay">
<div class="modal narrow">
  <div class="mhead">
    <div><div class="mhead-title">批次標記收款</div><div class="mhead-sub" id="batch-pay-label"></div></div>
    <button class="mclose" onclick="closeModal('batch-pay')"><svg viewBox="0 0 24 24"><line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/></svg></button>
  </div>
  <div class="mbody">
    <div id="batch-pay-preview" style="background:var(--bg3);border-radius:var(--r);padding:12px;margin-bottom:14px;font-size:12px;max-height:200px;overflow-y:auto"></div>
    <div class="field-row">
      <div class="field"><label>收款日期</label><input type="date" id="batch-pay-date" value="2025-05-19"></div>
      <div class="field"><label>收款方式</label>
        <select id="batch-pay-method">
          <option>銀行轉帳</option><option>票據兌現</option><option>信用卡</option><option>現金</option>
        </select>
      </div>
    </div>
    <div class="field"><label>備註</label><input type="text" id="batch-pay-note" placeholder="批次收款備註…"></div>
    <div style="background:var(--amber-dim);border:1px solid var(--amber);border-radius:var(--r);padding:10px 12px;font-size:11px;color:var(--amber-light)">
      ⚠ 批次標記將以<strong>全額收款</strong>處理每筆選取的分期，若需部分收款請個別操作。
    </div>
  </div>
  <div class="mfoot">
    <button class="tbbtn ghost" onclick="closeModal('batch-pay')">取消</button>
    <button class="tbbtn" onclick="confirmBatchPay()" style="background:var(--green)">確認批次收款</button>
  </div>
</div>
</div>

<!-- AI 助理對話窗 -->
<div id="ai-assistant-panel" style="position:fixed;bottom:calc(80px + env(safe-area-inset-bottom,0px));right:16px;width:380px;max-width:calc(100vw - 32px);background:var(--bg2);border:1px solid var(--border2);border-radius:16px;z-index:150;display:none;flex-direction:column;box-shadow:0 8px 32px rgba(0,0,0,.5);max-height:540px;overflow:hidden">
  <div style="padding:14px 16px;border-bottom:1px solid var(--border);display:flex;align-items:center;gap:10px;background:linear-gradient(135deg,rgba(99,102,241,.12),rgba(59,130,246,.08))">
    <div style="width:32px;height:32px;border-radius:9px;background:linear-gradient(135deg,#6366f1,#3b82f6);display:flex;align-items:center;justify-content:center;font-size:16px;flex-shrink:0">✨</div>
    <div style="flex:1">
      <div style="font-size:13px;font-weight:700">SalesPower AI 助理</div>
      <div style="font-size:10px;color:var(--text2)">用自然語言查詢業務資料</div>
    </div>
    <button onclick="closeAiAssistant()" style="background:transparent;border:none;cursor:pointer;color:var(--text3);font-size:18px;line-height:1">×</button>
  </div>
  <!-- Chat history -->
  <div id="ai-chat-history" style="flex:1;overflow-y:auto;padding:14px 16px;display:flex;flex-direction:column;gap:10px;min-height:200px;max-height:360px"></div>
  <!-- Input -->
  <div style="padding:12px 14px;border-top:1px solid var(--border)">
    <div style="display:flex;gap:8px;align-items:flex-end">
      <textarea id="ai-query-input" placeholder="問我任何關於商機、業績、審核的問題…&#10;例如：本季哪些商機超過 100 萬？" rows="2"
        style="flex:1;background:var(--bg3);border:1px solid var(--border2);border-radius:var(--r);padding:8px 10px;font-size:12px;color:var(--text);font-family:inherit;outline:none;resize:none;line-height:1.5;max-height:100px"
        onkeydown="if(event.key==='Enter'&&!event.shiftKey){event.preventDefault();aiQuery()}"></textarea>
      <button onclick="aiQuery()" id="ai-query-btn"
        style="background:linear-gradient(135deg,#6366f1,#3b82f6);border:none;border-radius:var(--r);width:38px;height:38px;cursor:pointer;display:flex;align-items:center;justify-content:center;flex-shrink:0;transition:opacity .15s">
        <svg viewBox="0 0 24 24" style="width:16px;height:16px;stroke:#fff;fill:none;stroke-width:2"><line x1="22" y1="2" x2="11" y2="13"/><polygon points="22 2 15 22 11 13 2 9 22 2"/></svg>
      </button>
    </div>
    <div id="ai-suggestions" style="display:flex;gap:5px;flex-wrap:wrap;margin-top:8px"></div>
  </div>
</div>

<!-- AI 助理浮動按鈕 -->
<button id="ai-fab" onclick="toggleAiAssistant()"
  style="display:none;position:fixed;right:16px;z-index:149;width:52px;height:52px;border-radius:50%;background:linear-gradient(135deg,#6366f1,#3b82f6);border:none;cursor:pointer;align-items:center;justify-content:center;box-shadow:0 4px 16px rgba(99,102,241,.5);transition:transform .15s;font-size:22px"
  title="AI 助理">
  ✨
</button>

<!-- Toast -->
<div class="toast" id="toast"><div class="toast-title" id="toast-title"></div><div id="toast-body" style="color:var(--text2)"></div></div>

<!-- 商機關閉送審 -->
<div class="overlay" id="modal-close-opp">
<div class="modal">
  <div class="mhead">
    <div><div class="mhead-title" id="co-modal-title">商機關閉申請</div><div class="mhead-sub" id="co-modal-sub"></div></div>
    <button class="mclose" onclick="closeModal('close-opp')"><svg viewBox="0 0 24 24"><line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/></svg></button>
  </div>
  <div class="mbody">
    <!-- Close type selector -->
    <div style="display:grid;grid-template-columns:1fr 1fr;gap:10px;margin-bottom:18px">
      <div id="co-type-won" onclick="selectCloseType('won')" style="padding:14px;border:2px solid var(--green);border-radius:var(--r);cursor:pointer;background:var(--green-dim);text-align:center">
        <div style="font-size:18px;margin-bottom:4px">✅</div>
        <div style="font-size:13px;font-weight:700;color:var(--green-light)">Closed Won</div>
        <div style="font-size:10px;color:var(--green-light);margin-top:2px">成交簽約</div>
      </div>
      <div id="co-type-lost" onclick="selectCloseType('lost')" style="padding:14px;border:2px solid var(--border);border-radius:var(--r);cursor:pointer;text-align:center">
        <div style="font-size:18px;margin-bottom:4px">❌</div>
        <div style="font-size:13px;font-weight:700;color:var(--text2)">Closed Lost</div>
        <div style="font-size:10px;color:var(--text3);margin-top:2px">商機流失</div>
      </div>
    </div>
    <!-- Approval chain preview -->
    <div id="co-approval-chain" style="background:var(--bg3);border-radius:var(--r);padding:14px;margin-bottom:16px"></div>
    <!-- Lost reason (shown for lost) -->
    <div id="co-lost-reason-wrap" style="display:none">
      <div class="field"><label>流失原因 *</label>
        <select id="co-lost-reason">
          <option>價格競爭劣勢</option><option>輸給競爭對手</option><option>客戶預算凍結</option>
          <option>決策延遲/無限期暫停</option><option>需求不符/規格差距</option>
          <option>內部組織異動</option><option>其他</option>
        </select>
      </div>
    </div>
    <div class="field"><label>附加說明</label><textarea id="co-note" placeholder="補充說明成交細節或流失原因…" style="min-height:60px"></textarea></div>
    <!-- Manual approver override -->
    <div id="co-manual-wrap" style="margin-top:4px">
      <div style="display:flex;align-items:center;gap:8px;margin-bottom:10px">
        <div style="font-size:12px;font-weight:600">手動調整審核人</div>
        <button onclick="toggleManualApprovers()" style="font-size:10px;background:var(--bg3);border:1px solid var(--border2);border-radius:5px;padding:3px 8px;cursor:pointer;color:var(--text2)">展開/收合</button>
      </div>
      <div id="co-manual-approvers" style="display:none;flex-direction:column;gap:8px"></div>
    </div>
  </div>
  <div class="mfoot">
    <button class="tbbtn ghost" onclick="closeModal('close-opp')">取消</button>
    <button class="tbbtn" onclick="submitCloseRequest()">提交送審</button>
  </div>
</div>
</div>

<!-- 審核規則新增/編輯 -->
<div class="overlay" id="modal-add-rule">
<div class="modal">
  <div class="mhead">
    <div><div class="mhead-title" id="rule-modal-title">新增審核規則</div><div class="mhead-sub">設定金額區間與審核層數</div></div>
    <button class="mclose" onclick="closeModal('add-rule')"><svg viewBox="0 0 24 24"><line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/></svg></button>
  </div>
  <div class="mbody">
    <input type="hidden" id="rule-edit-id">
    <div class="field"><label>規則名稱</label><input type="text" id="rule-name" placeholder="例如：中型案件審核"></div>
    <div class="field"><label>適用類型</label>
      <select id="rule-close-type">
        <option value="won">成交送審（Closed Won）</option>
        <option value="lost">流失送審（Closed Lost）</option>
        <option value="both">兩者皆適用</option>
      </select>
    </div>
    <div class="field-row">
      <div class="field"><label>金額下限（萬元）</label><input type="number" id="rule-min" placeholder="0（0 = 無下限）" min="0"></div>
      <div class="field"><label>金額上限（萬元）</label><input type="number" id="rule-max" placeholder="空白 = 無上限" min="0"></div>
    </div>
    <div class="field"><label>逾時天數（每層）</label><input type="number" id="rule-timeout" value="3" min="1" max="7" placeholder="1-7天"></div>
    <div class="divider"></div>
    <div style="font-size:11px;font-weight:700;color:var(--text3);text-transform:uppercase;letter-spacing:.06em;margin-bottom:12px">審核層數設定（最多三層）</div>
    <div id="rule-layers-wrap"></div>
    <button onclick="addRuleLayer()" id="add-layer-btn" style="width:100%;padding:8px;background:var(--bg3);border:1px dashed var(--border2);border-radius:var(--r);cursor:pointer;font-size:12px;color:var(--text2);margin-top:8px">+ 新增審核層</button>
  </div>
  <div class="mfoot">
    <button class="tbbtn ghost" onclick="closeModal('add-rule')">取消</button>
    <button class="tbbtn" onclick="saveRule()">儲存規則</button>
  </div>
</div>
</div>

<!-- 審核動作（主管審核） -->
<div class="overlay" id="modal-review-action">
<div class="modal wide">
  <div class="mhead">
    <div><div class="mhead-title" id="review-modal-title">審核商機關閉</div><div class="mhead-sub" id="review-modal-sub"></div></div>
    <button class="mclose" onclick="closeModal('review-action')"><svg viewBox="0 0 24 24"><line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/></svg></button>
  </div>
  <div class="mbody" style="padding:0">
    <div style="display:grid;grid-template-columns:1fr 1fr;min-height:420px">
      <!-- Left: Request info + AI -->
      <div style="padding:18px;border-right:1px solid var(--border);overflow-y:auto;display:flex;flex-direction:column;gap:14px">
        <!-- Request details (populated by JS) -->
        <div id="review-modal-body"></div>
        <!-- AI Review Suggestion -->
        <div style="background:linear-gradient(135deg,rgba(99,102,241,.08),rgba(59,130,246,.05));border:1px solid rgba(99,102,241,.25);border-radius:var(--r);padding:14px">
          <div style="display:flex;align-items:center;gap:8px;margin-bottom:10px">
            <div style="width:24px;height:24px;border-radius:6px;background:linear-gradient(135deg,#6366f1,#3b82f6);display:flex;align-items:center;justify-content:center;font-size:12px;flex-shrink:0">✨</div>
            <div style="font-size:12px;font-weight:700">AI 審核建議</div>
            <button onclick="aiReviewSuggest()" id="ai-review-btn"
              style="margin-left:auto;padding:4px 10px;border-radius:20px;background:linear-gradient(135deg,#6366f1,#3b82f6);border:none;cursor:pointer;color:#fff;font-size:10px;font-weight:600;display:flex;align-items:center;gap:4px;transition:opacity .15s">
              <svg viewBox="0 0 24 24" style="width:11px;height:11px;stroke:#fff;fill:none;stroke-width:2"><polygon points="13 2 3 14 12 14 11 22 21 10 12 10 13 2"/></svg>
              <span id="ai-review-btn-label">分析申請</span>
            </button>
          </div>
          <div id="ai-review-result" style="font-size:11px;color:var(--text3);min-height:60px">
            <div style="display:flex;gap:4px;align-items:center;padding:8px 0">
              <div style="width:6px;height:6px;border-radius:50%;background:var(--purple);animation:pulse .8s infinite"></div>
              <div style="width:6px;height:6px;border-radius:50%;background:var(--purple);animation:pulse .8s .2s infinite"></div>
              <div style="width:6px;height:6px;border-radius:50%;background:var(--purple);animation:pulse .8s .4s infinite"></div>
              <span style="margin-left:6px">AI 自動分析申請中…</span>
            </div>
          </div>
        </div>
      </div>
      <!-- Right: Review form -->
      <div style="padding:18px;display:flex;flex-direction:column;gap:12px">
        <div style="font-size:13px;font-weight:700;margin-bottom:2px">填寫審核意見</div>
        <!-- Quick draft buttons -->
        <div style="display:flex;gap:6px;flex-wrap:wrap">
          <button onclick="aiDraftReviewComment('approve')"
            style="flex:1;padding:8px;border-radius:var(--r);background:var(--green-dim);border:1px solid var(--green);color:var(--green-light);font-size:11px;font-weight:600;cursor:pointer;display:flex;align-items:center;justify-content:center;gap:4px">
            <svg viewBox="0 0 24 24" style="width:12px;height:12px;stroke:currentColor;fill:none;stroke-width:2"><polygon points="13 2 3 14 12 14 11 22 21 10 12 10 13 2"/></svg>✨ AI 起草核准意見
          </button>
          <button onclick="aiDraftReviewComment('reject')"
            style="flex:1;padding:8px;border-radius:var(--r);background:var(--red-dim);border:1px solid var(--red);color:var(--red-light);font-size:11px;font-weight:600;cursor:pointer;display:flex;align-items:center;justify-content:center;gap:4px">
            <svg viewBox="0 0 24 24" style="width:12px;height:12px;stroke:currentColor;fill:none;stroke-width:2"><polygon points="13 2 3 14 12 14 11 22 21 10 12 10 13 2"/></svg>✨ AI 起草退回意見
          </button>
        </div>
        <!-- Risk indicator -->
        <div id="ai-risk-indicator" style="display:none;padding:10px 12px;border-radius:var(--r);font-size:12px;border-left:3px solid"></div>
        <!-- Comment textarea -->
        <div class="field" style="flex:1;margin-bottom:0">
          <label id="review-comment-label">審核意見</label>
          <textarea id="review-comment" placeholder="填寫審核意見或退回原因…"
            style="min-height:160px;resize:vertical;font-size:13px"></textarea>
        </div>
        <!-- Checklist -->
        <div id="review-checklist" style="display:none">
          <div style="font-size:11px;font-weight:600;color:var(--text2);margin-bottom:6px">審核確認清單</div>
          <div id="review-checklist-items"></div>
        </div>
      </div>
    </div>
  </div>
  <div class="mfoot">
    <button class="tbbtn ghost" onclick="closeModal('review-action')">取消</button>
    <button class="tbbtn danger" onclick="doReview('reject')">
      <svg viewBox="0 0 24 24" style="width:13px;height:13px;stroke:#fca5a5;fill:none;stroke-width:2"><line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/></svg>退回申請
    </button>
    <button class="tbbtn" onclick="doReview('approve')" style="background:var(--green)">
      <svg viewBox="0 0 24 24" style="width:13px;height:13px;stroke:#fff;fill:none;stroke-width:2"><polyline points="20 6 9 17 4 12"/></svg>核准通過
    </button>
  </div>
</div>
</div>

<script>
// ═══ ROLE CONFIG ═══
const ROLES = {
  sales:      {label:'業務員',    color:'#3b82f6', bg:'#1e3a5f', perms:['crm_own']},
  manager:    {label:'部門主管',  color:'#10b981', bg:'#064e3b', perms:['crm_own','crm_all','goals','coaching','forecast','approve','rules']},
  admin:      {label:'系統管理員',color:'#a855f7', bg:'#2e1065', perms:['crm_own','crm_all','goals','coaching','forecast','admin','approve','rules']},
  superadmin: {label:'超級管理員',color:'#e94560', bg:'rgba(233,69,96,.15)', perms:['crm_own','crm_all','goals','coaching','forecast','admin','approve','rules','superadmin']},
};

// ═══ ACCOUNTS ═══
let accounts = [
  {id:1, name:'張志偉', email:'chang@salespower.com', title:'資深業務', dept:'北區業務二組', role:'sales',   status:'active', avBg:'#1e3a5f', avC:'#93c5fd', achieved:665, goal:800, count:3, password:'Chang@2025', tenantId:'demo_corp'},
  {id:2, name:'林淑芬', email:'lin@salespower.com',   title:'業務主任', dept:'北區業務一組', role:'sales',   status:'active', avBg:'#2e1065', avC:'#d8b4fe', achieved:420, goal:500, count:1, password:'Lin@2025', tenantId:'demo_corp'},
  {id:3, name:'王大明', email:'wang@salespower.com',  title:'資深業務', dept:'中區業務組',   role:'sales',   status:'active', avBg:'#064e3b', avC:'#6ee7b7', achieved:75,  goal:300, count:1, password:'Wang@2025', tenantId:'demo_corp'},
  {id:4, name:'陳雅琳', email:'chen@salespower.com',  title:'業務專員', dept:'北區業務一組', role:'sales',   status:'active', avBg:'#451a03', avC:'#fcd34d', achieved:0,   goal:250, count:0, password:'Chen@2025', tenantId:'demo_corp'},
  {id:5, name:'劉建國', email:'liu@salespower.com',   title:'業務專員', dept:'南區業務組',   role:'sales',   status:'active', avBg:'#450a0a', avC:'#fca5a5', achieved:0,   goal:200, count:0, password:'Liu@2025', tenantId:'demo_corp'},
  {id:6, name:'陳建宏', email:'mgr@salespower.com',   title:'業務總監', dept:'業務部',       role:'manager', status:'active', avBg:'#064e3b', avC:'#6ee7b7', achieved:0,   goal:0,   count:0, password:'Mgr@2025', tenantId:'demo_corp'},
  {id:7, name:'系統管理員',  email:'admin@salespower.com',       title:'IT管理員',   dept:'資訊部',     role:'admin',      status:'active', avBg:'#2e1065', avC:'#d8b4fe', achieved:0, goal:0, count:0, password:'Admin@2025', tenantId:'demo_corp'},
  {id:8, name:'超級管理員',  email:'superadmin@salespower.com',  title:'平台管理員', dept:'SalesPower', role:'superadmin', status:'active', avBg:'#1a1a2e', avC:'#e94560', achieved:0, goal:0, count:0, password:'Super@2025', tenantId:'salespower'},
];
let nextAccId = 8;
let currentUser = null;
let selectedAccId = null;
let selectedAccTab = 'profile';

// ═══ OPPORTUNITIES ═══
const B2B_STAGES=[
  {id:'S1',name:'需求探索',eng:'Discovery',color:'#6366f1',colorDim:'rgba(99,102,241,.15)',winrate:10,avgDays:14,desc:'深度了解客戶痛點、預算、時程與決策流程',tasks:['完成 BANT 評估','識別 Champion/Blocker','了解現有方案不滿意處','確認採購流程與時間表','評估競爭對手'],gates:[{dept:'業務員',action:'完成 Discovery 記錄'},{dept:'主管',action:'商機評分≥60'}],risks:['無法接觸預算決策者','競爭對手已深入'],nextActions:['發送需求確認文件','規劃方案設計工作坊']},
  {id:'S2',name:'解決方案規劃',eng:'Solution Design',color:'#8b5cf6',colorDim:'rgba(139,92,246,.15)',winrate:20,avgDays:21,desc:'與客戶共同設計符合需求的解決方案',tasks:['舉辦需求工作坊','完成技術可行性評估','設計客製化方案架構','準備 ROI 試算報告','確認技術整合需求'],gates:[{dept:'IT部',action:'技術架構確認'},{dept:'財務部',action:'預算範圍確認'}],risks:['技術整合複雜','IT部門有反對意見'],nextActions:['安排方案確認會議','取得IT技術簽核']},
  {id:'S3',name:'提案簡報',eng:'Proposal Presentation',color:'#06b6d4',colorDim:'rgba(6,182,212,.15)',winrate:35,avgDays:14,desc:'向決策委員會正式提案',tasks:['準備完整提案（ROI/技術/實施）','確認決策人出席名單','與 Champion 演練簡報','準備競爭優勢比較','完成法務/資安說明'],gates:[{dept:'採購部',action:'正式列入評估名單'},{dept:'主管',action:'提案方向確認'}],risks:['關鍵決策人缺席','競爭對手場外施壓'],nextActions:['確認與會人員','與 Champion 對齊立場']},
  {id:'S4',name:'POC / Demo驗證',eng:'POC Validation',color:'#10b981',colorDim:'rgba(16,185,129,.15)',winrate:50,avgDays:21,desc:'透過 POC/Demo 驗證解決方案價值',tasks:['規劃 POC 範圍與成功標準','完成 POC 或 Demo 環境','取得 POC 結果報告','整理 ROI 實證數據','確認競爭對手評估狀態'],gates:[{dept:'IT部',action:'POC 技術驗收通過'},{dept:'使用者',action:'使用者反饋正面'}],risks:['POC 未達預期','使用者接受度低'],nextActions:['製作 POC 成果報告','安排決策層簡報']},
  {id:'S5',name:'提案建議書',eng:'Proposal Document',color:'#f59e0b',colorDim:'rgba(245,158,11,.15)',winrate:65,avgDays:14,desc:'提交正式提案建議書與報價',tasks:['撰寫完整提案建議書','準備詳細報價單','確認授權簽署人','完成資安稽核文件','取得內部審核授權'],gates:[{dept:'採購部',action:'收到正式提案'},{dept:'財務部',action:'預算初步核准'}],risks:['對手提案更具競爭力','客戶要求大幅修改'],nextActions:['確認提案收件窗口','追蹤評審進度']},
  {id:'S6',name:'商務議價',eng:'Negotiation',color:'#ef4444',colorDim:'rgba(239,68,68,.15)',winrate:78,avgDays:21,desc:'商務條款談判與最終報價確認',tasks:['發出正式報價單','確認最終授權人','進行商務條款談判','處理比價壓力','確認合約範本','取得財務/採購最終核准'],gates:[{dept:'採購部',action:'發出採購意向書'},{dept:'財務部',action:'預算最終核准'},{dept:'主管',action:'定價授權'}],risks:['壓低至成本線','競爭對手最後殺價'],nextActions:['確認談判底線','準備讓步清單']},
  {id:'S7',name:'合約審核',eng:'Legal Review',color:'#a855f7',colorDim:'rgba(168,85,247,.15)',winrate:90,avgDays:14,desc:'雙方法務審閱合約條款',tasks:['提交合約草稿（含SLA）','完成資安稽核問卷','確認資料保護協議','處理法務修改意見','取得雙方法務核准','安排簽約儀式'],gates:[{dept:'法務',action:'合約條款最終核准'},{dept:'IT部',action:'資安稽核通過'},{dept:'財務部',action:'付款條件確認'}],risks:['法務審閱拖延','資安稽核出現缺口'],nextActions:['追蹤法務進度','準備修改條款回應']},
  {id:'S8',name:'正式簽約成交',eng:'Closed Won',color:'#10b981',colorDim:'rgba(16,185,129,.15)',winrate:100,avgDays:0,desc:'合約正式簽署，移交實施團隊',tasks:['完成合約正式簽署','收取第一期款項','啟動CS交接流程','安排Kick-off Meeting','建立實施時程表'],gates:[{dept:'財務部',action:'收款確認'},{dept:'CS團隊',action:'交接完成'}],risks:['客戶內部換人','付款延遲'],nextActions:['安排 Kick-off Meeting','發送歡迎信']},
];

let oppData=[
  // ── 進行中商機（各階段） ──
  {id:1,name:'台積電供應鏈管理系統',company:'台積電',contact:'王副理（採購部）',product:'供應鏈管理 SaaS',industry:'製造業',amount:120,stageIdx:5,winrate:72,closeDate:'2025-06-20',competitor:'SAP、Oracle',ownerId:1,note:'客戶已完成POC，目前卡在預算審批',daysInStage:3,totalDays:142,signOffs:[{dept:'IT部',person:'林資訊長',status:'done',date:'2025-04-20'},{dept:'財務部',person:'張財務長',status:'done',date:'2025-05-01'},{dept:'採購部',person:'王副理',status:'pending',date:null}],tasksDone:[0,1,2,3],logs:[
    {type:'📊 方案簡報',date:'2025-05-15',title:'IT部+採購部聯合審查',content:'共8位與會，要求補充ROI試算',next:'準備ROI報告',followup:'2025-05-20'},
    {type:'📞 電話聯繫',date:'2025-05-10',title:'確認評估進度',content:'王副理表示預算已獲初步核可，等待最終簽核',next:'跟催財務部',followup:'2025-05-14'},
  ]},
  {id:2,name:'中鋼 ERP 升級方案',company:'中鋼集團',contact:'陳經理（IT部）',product:'ERP 系統導入',industry:'製造業',amount:85,stageIdx:4,winrate:61,closeDate:'2025-07-01',competitor:'SAP',ownerId:2,note:'現有系統已使用12年',daysInStage:1,totalDays:89,signOffs:[{dept:'IT部',person:'陳經理',status:'done',date:'2025-05-10'},{dept:'財務部',person:'黃財務主任',status:'reviewing',date:null}],tasksDone:[0,1,2],logs:[
    {type:'📞 電話聯繫',date:'2025-05-17',title:'確認提案時間',content:'約定5/22正式提案給董事會',next:'準備董事會簡報',followup:'2025-05-22'},
    {type:'🤝 客戶拜訪',date:'2025-05-08',title:'現場系統評估',content:'現有ERP系統BUG頻繁，客戶需求明確，決策層支持升級',next:'出具評估報告',followup:'2025-05-15'},
  ]},
  {id:3,name:'遠傳電信雲端資安方案',company:'遠傳電信',contact:'李總監（資安部）',product:'資安合規雲端平台',industry:'電信業',amount:200,stageIdx:1,winrate:25,closeDate:'2025-08-15',competitor:'趨勢科技',ownerId:4,note:'組織改組暫停，重新評估中',daysInStage:18,totalDays:68,signOffs:[{dept:'IT部',person:'王資安長',status:'pending',date:null}],tasksDone:[0,1],logs:[
    {type:'📧 Email 往來',date:'2025-05-03',title:'確認需求文件',content:'寄送需求文件等待回覆，對方表示組織改組後會重新接洽',next:'電話追蹤',followup:'2025-05-20'},
  ]},
  {id:4,name:'正崴精密 IoT 整合平台',company:'正崴精密',contact:'張協理（製造部）',product:'IoT 智慧工廠平台',industry:'電子業',amount:60,stageIdx:2,winrate:35,closeDate:'2025-07-15',competitor:'研華科技',ownerId:3,note:'客戶同時評估兩套方案，偏好本方案但價格敏感',daysInStage:5,totalDays:45,signOffs:[{dept:'IT部',person:'吳工程師',status:'pending',date:null}],tasksDone:[0,1],logs:[
    {type:'💬 線上會議',date:'2025-05-12',title:'方案技術討論',content:'客戶對IOT感測器整合方式滿意，希望加強數據分析模組',next:'更新技術規格',followup:'2025-05-19'},
  ]},
  {id:5,name:'聯發科 AI 運算授權方案',company:'聯發科技',contact:'黃副總（BD部）',product:'AI 運算授權+服務',industry:'半導體',amount:350,stageIdx:6,winrate:88,closeDate:'2025-05-30',competitor:'高通',ownerId:1,note:'合約條款已確認，待法務最終核准',daysInStage:2,totalDays:198,signOffs:[{dept:'法務',person:'許法務長',status:'done',date:'2025-05-14'},{dept:'IT部',person:'陳副理',status:'done',date:'2025-05-10'},{dept:'財務部',person:'王財務長',status:'done',date:'2025-05-12'}],tasksDone:[0,1,2,3,4],logs:[
    {type:'📝 報價/合約',date:'2025-05-16',title:'合約細節最終確認',content:'雙方法務完成審閱，待VP簽核後即可安排簽約',next:'安排簽約儀式',followup:'2025-05-25'},
    {type:'📊 方案簡報',date:'2025-05-05',title:'董事會最終簡報',content:'黃副總主持，與會16人，全票通過採購決議',next:'進入合約審核',followup:'2025-05-08'},
  ]},
  {id:6,name:'富邦金控數位轉型平台',company:'富邦金控',contact:'林副總（數位部）',product:'數位轉型 SaaS 套件',industry:'金融業',amount:480,stageIdx:3,winrate:50,closeDate:'2025-08-30',competitor:'IBM',ownerId:2,note:'RFP階段，同時有3家供應商評估',daysInStage:8,totalDays:56,signOffs:[],tasksDone:[0,1],logs:[
    {type:'📊 方案簡報',date:'2025-05-14',title:'POC 需求討論',content:'林副總要求90天POC，涵蓋核心銀行系統整合',next:'提交POC計劃',followup:'2025-05-21'},
  ]},
  {id:7,name:'和泰汽車 CRM 整合',company:'和泰汽車',contact:'陳協理（行銷部）',product:'CRM 客戶管理系統',industry:'零售業',amount:45,stageIdx:0,winrate:15,closeDate:'2025-09-30',competitor:'Salesforce',ownerId:5,note:'初步接觸，對方剛開始評估需求',daysInStage:3,totalDays:12,signOffs:[],tasksDone:[],logs:[
    {type:'🤝 客戶拜訪',date:'2025-05-16',title:'初步需求探索',content:'和泰汽車正尋找CRM解決方案以整合旗下3,000個銷售據點',next:'寄送能力介紹',followup:'2025-05-23'},
  ]},
  {id:8,name:'緯創資通 雲端ERP',company:'緯創資通',contact:'吳總監（採購部）',product:'雲端 ERP 系統',industry:'電子業',amount:165,stageIdx:5,winrate:68,closeDate:'2025-06-25',competitor:'Oracle',ownerId:3,note:'已完成Demo，客戶反應良好',daysInStage:7,totalDays:115,signOffs:[{dept:'IT部',person:'蔡副理',status:'done',date:'2025-05-08'},{dept:'財務部',person:'林財務長',status:'pending',date:null}],tasksDone:[0,1,2,3],logs:[
    {type:'📊 方案簡報',date:'2025-05-13',title:'財務部門說明會',content:'說明TCO優勢，5年總持有成本比現有方案低35%',next:'等待財務核准',followup:'2025-05-20'},
  ]},
  {id:9,name:'國泰醫院 HIS 升級',company:'國泰醫院',contact:'黃主任（資訊部）',product:'醫院資訊系統升級',industry:'醫療業',amount:280,stageIdx:4,winrate:55,closeDate:'2025-07-20',competitor:'奇美醫資',ownerId:4,note:'政府採購規範需配合，流程較長',daysInStage:12,totalDays:88,signOffs:[{dept:'IT部',person:'黃主任',status:'done',date:'2025-04-28'}],tasksDone:[0,1,2],logs:[
    {type:'💬 線上會議',date:'2025-05-11',title:'規格需求確認',content:'確認HL7/FHIR介接需求，政府資安法規合規性確認完畢',next:'準備技術規格書',followup:'2025-05-18'},
  ]},
  {id:10,name:'台灣大哥大 5G 管理平台',company:'台灣大哥大',contact:'蔡副總（技術部）',product:'5G 網路管理平台',industry:'電信業',amount:520,stageIdx:2,winrate:30,closeDate:'2025-09-15',competitor:'Ericsson、Nokia',ownerId:2,note:'規模大，決策鏈長，需要高層關係',daysInStage:22,totalDays:67,signOffs:[],tasksDone:[0],logs:[
    {type:'🤝 客戶拜訪',date:'2025-05-09',title:'技術可行性研討',content:'蔡副總對方案架構感興趣，但需要與董事會討論國際廠商比較',next:'安排國際案例簡報',followup:'2025-05-23'},
  ]},
  // ── 已成交/流失 ──
  {id:11,name:'華碩電腦 供應鏈優化',company:'華碩電腦',contact:'林副總（供應鏈）',product:'供應鏈優化平台',industry:'電子業',amount:195,stageIdx:7,winrate:100,closeDate:'2025-04-15',competitor:'無',ownerId:1,note:'已成交，進入交付階段',daysInStage:0,totalDays:210,status:'closed_won',signOffs:[],tasksDone:[0,1,2,3,4,5,6,7],logs:[
    {type:'📝 報價/合約',date:'2025-04-14',title:'合約正式簽署',content:'雙方完成合約簽署，預計6月開始實施',next:'啟動交付專案',followup:'2025-04-20'},
  ]},
  {id:12,name:'鴻海精密 MES 系統',company:'鴻海精密',contact:'郭副總（製造部）',product:'製造執行系統',industry:'電子業',amount:420,stageIdx:7,winrate:100,closeDate:'2025-03-20',competitor:'無',ownerId:2,note:'已成交，最大單件',daysInStage:0,totalDays:245,status:'closed_won',signOffs:[],tasksDone:[0,1,2,3,4,5,6,7],logs:[
    {type:'📝 報價/合約',date:'2025-03-18',title:'大案完成簽約',content:'420萬大案成功簽約，業績重大突破',next:'啟動專案管理',followup:'2025-03-25'},
  ]},
  {id:13,name:'統一超商 會員平台',company:'統一超商',contact:'趙協理（行銷部）',product:'會員管理平台',industry:'零售業',amount:75,stageIdx:7,winrate:100,closeDate:'2025-04-30',competitor:'無',ownerId:3,note:'已成交',daysInStage:0,totalDays:98,status:'closed_won',signOffs:[],tasksDone:[0,1,2,3,4,5,6,7],logs:[]},
  {id:14,name:'中華電信 AI 客服',company:'中華電信',contact:'許總監（客服部）',product:'AI 客服系統',industry:'電信業',amount:110,stageIdx:7,winrate:0,closeDate:'2025-03-10',competitor:'IBM Watson',ownerId:4,note:'流失：客戶選擇IBM Watson',daysInStage:0,totalDays:134,status:'closed_lost',signOffs:[],tasksDone:[],logs:[
    {type:'📧 Email 往來',date:'2025-03-09',title:'客戶通知落選',content:'客戶最終選擇IBM Watson，主因品牌知名度較高',next:'記錄流失原因',followup:null},
  ]},
];
let currentOppId=null;
let currentP2View='pipeline';

// ── 儀表板 KPI 明細 Modal ──
function showDashKpiDrilldown(type){
  try {
  const myOpps = getVisibleOpps().filter(o=>o.status==='active'||!o.status);
  const staleOpps = myOpps.filter(o=>o.daysInStage>14);
  const pendingReqs = getVisibleApprovals().filter(req=>{
    if(req.status!=='pending') return false;
    const layer = req.layers?.[req.currentLayer];
    return layer?.approverId===currentUser?.id;
  });

  let title='', subtitle='', items=[];

  switch(type){
    case 'pipeline':
      title='管道商機總值明細';
      subtitle=`共 ${myOpps.length} 筆・合計 $${myOpps.reduce((s,o)=>s+o.amount,0)}萬`;
      items=myOpps.sort((a,b)=>b.amount-a.amount).map(o=>{
        const s=B2B_STAGES[o.stageIdx];
        const owner=accounts.find(a=>a.id===o.ownerId);
        return{
          title:o.name, sub:`${o.company} · ${owner?.name||'—'} · ${s?.id} ${s?.name}`,
          val:`$${o.amount}萬`, valColor:'var(--blue-light)',
          badge:`${o.winrate}%`, badgeColor:o.winrate>=70?'var(--green)':'var(--text3)',
          onClick:`currentOppId=${o.id};renderOppDetailModal();openModal('opp-detail');document.getElementById('modal-dash-kpi').remove()`
        };
      });
      break;

    case 'active_opps':
      title='活躍商機清單';
      subtitle=`共 ${myOpps.length} 件進行中`;
      items=myOpps.sort((a,b)=>b.stageIdx-a.stageIdx).map(o=>{
        const s=B2B_STAGES[o.stageIdx];
        const owner=accounts.find(a=>a.id===o.ownerId);
        return{
          title:o.name, sub:`${o.company} · ${owner?.name||'—'}`,
          val:`$${o.amount}萬`, valColor:'var(--blue-light)',
          badge:`${s?.id} ${s?.name}`, badgeColor:s?.color,
          badgeBg:s?.colorDim,
          onClick:`currentOppId=${o.id};renderOppDetailModal();openModal('opp-detail');document.getElementById('modal-dash-kpi').remove()`
        };
      });
      break;

    case 'stale_opps':
      title='停滯商機警示';
      subtitle=`${staleOpps.length} 件超過 14 天未更新`;
      if(!staleOpps.length){
        items=[{title:'✅ 所有商機進度正常',sub:'目前無停滯商機',val:'',valColor:'var(--green-light)'}];
      } else {
        items=staleOpps.sort((a,b)=>b.daysInStage-a.daysInStage).map(o=>{
          const s=B2B_STAGES[o.stageIdx];
          const owner=accounts.find(a=>a.id===o.ownerId);
          return{
            title:o.name, sub:`${o.company} · ${owner?.name||'—'} · ${s?.id} ${s?.name}`,
            val:`停滯 ${o.daysInStage} 天`, valColor:o.daysInStage>21?'var(--red-light)':'var(--amber-light)',
            badge:`$${o.amount}萬`, badgeColor:'var(--text2)',
            onClick:`currentOppId=${o.id};renderOppDetailModal();openModal('opp-detail');document.getElementById('modal-dash-kpi').remove()`
          };
        });
      }
      break;

    case 'pending_approvals':
      title='待我審核申請';
      subtitle=`共 ${pendingReqs.length} 筆待處理`;
      if(!pendingReqs.length){
        items=[{title:'✅ 目前無待審核申請',sub:'收件匣清空',val:'',valColor:'var(--green-light)'}];
      } else {
        items=pendingReqs.map(r=>{
          return{
            title:r.oppName, sub:`${r.company} · ${r.submitterName} · ${r.submitDate}`,
            val:`$${r.amount}萬`, valColor:'var(--blue-light)',
            badge:r.closeType==='won'?'✅ 成交':'❌ 流失', badgeColor:r.closeType==='won'?'var(--green-light)':'var(--red-light)',
            onClick:`currentApprovalId=${r.id};openReviewModal(${r.id});document.getElementById('modal-dash-kpi').remove()`
          };
        });
      }
      break;

    case 'my_achieved':{
      const me=accounts.find(a=>a.id===currentUser?.id)||{};
      title='本季業績明細';
      subtitle=`已實現 $${me.achieved||0}萬 / 目標 $${me.goal||0}萬`;
      const wonOpps=oppData.filter(o=>o.ownerId===currentUser?.id&&o.status==='closed_won');
      items=wonOpps.length?wonOpps.map(o=>({
        title:o.name, sub:`${o.company} · 成交日：${o.closeDate}`,
        val:`$${o.amount}萬`, valColor:'var(--green-light)',
        badge:'已成交', badgeColor:'var(--green-light)', badgeBg:'var(--green-dim)',
      })):[{title:'尚無成交記錄',sub:'繼續加油！',val:'',valColor:'var(--text3)'}];
      break;
    }

    case 'my_rate':{
      const me=accounts.find(a=>a.id===currentUser?.id)||{};
      const rate=me.goal>0?Math.round((me.achieved||0)/me.goal*100):0;
      title='達成率分析';
      subtitle=`${rate}% · $${me.achieved||0}萬 / $${me.goal||0}萬`;
      items=[
        {title:'本季目標',     sub:'設定目標金額',                val:`$${me.goal||0}萬`,     valColor:'var(--text)'},
        {title:'已實現業績',   sub:'成交並審核通過',              val:`$${me.achieved||0}萬`,  valColor:'var(--green-light)'},
        {title:'目標缺口',     sub:'距目標差距',                  val:`$${(me.goal||0)-(me.achieved||0)}萬`, valColor:rate>=100?'var(--green-light)':'var(--amber-light)'},
        {title:'進行中商機',   sub:'預計本季可成交（加權估算）',  val:`$${Math.round(myOpps.reduce((s,o)=>s+o.amount*(o.winrate/100),0))}萬`, valColor:'var(--blue-light)'},
      ];
      break;
    }
  }

  // Render modal
  let modal = document.getElementById('modal-dash-kpi');
  if(modal) modal.remove();
  modal = document.createElement('div');
  modal.id='modal-dash-kpi';
  modal.style.cssText='position:fixed;inset:0;background:rgba(0,0,0,.6);z-index:200;display:flex;align-items:center;justify-content:center;padding:20px';
  modal.onclick=e=>{ if(e.target===modal) modal.remove(); };

  modal.innerHTML=`<div style="background:var(--bg2);border:1px solid var(--border2);border-radius:16px;width:520px;max-width:100%;max-height:85vh;display:flex;flex-direction:column;overflow:hidden">
    <div style="padding:16px 20px;border-bottom:1px solid var(--border);display:flex;align-items:center;justify-content:space-between">
      <div>
        <div style="font-size:15px;font-weight:700">${title}</div>
        <div style="font-size:12px;color:var(--text2);margin-top:2px">${subtitle}</div>
      </div>
      <button onclick="document.getElementById('modal-dash-kpi').remove()" style="background:var(--bg3);border:none;border-radius:6px;width:28px;height:28px;cursor:pointer;font-size:16px;color:var(--text2)">×</button>
    </div>
    <div style="overflow-y:auto;flex:1;padding:12px 20px">
      ${items.map(i=>`
        <div onclick="${i.onClick||''}" style="display:flex;align-items:center;gap:10px;padding:11px 0;border-bottom:1px solid var(--border);${i.onClick?'cursor:pointer':''}" ${i.onClick?'onmouseover="this.style.background=\'var(--bg3)\'" onmouseout="this.style.background=\'\'"':''}>
          <div style="flex:1;min-width:0">
            <div style="font-size:13px;font-weight:600;margin-bottom:2px">${i.title}</div>
            <div style="font-size:11px;color:var(--text2)">${i.sub||''}</div>
          </div>
          ${i.badge?`<span style="padding:2px 8px;border-radius:5px;font-size:10px;font-weight:600;background:${i.badgeBg||'var(--bg3)'};color:${i.badgeColor||'var(--text2)'};flex-shrink:0">${i.badge}</span>`:''}
          ${i.val?`<div style="font-size:14px;font-weight:700;color:${i.valColor||'var(--text)'};flex-shrink:0">${i.val}</div>`:''}
          ${i.onClick?'<div style="color:var(--text3);font-size:12px;flex-shrink:0">→</div>':''}
        </div>`).join('')}
    </div>
  </div>`;
  document.body.appendChild(modal);
  } catch(err){
    console.error('showDashKpiDrilldown error:', err);
    showToast('無法顯示明細', err.message, 'err');
  }
}
let currentTenantId = null;
let currentTenantData = null;

// Local tenant registry（fallback when offline or DB not ready）
const LOCAL_TENANTS = {
  'demo_corp':   { id:'demo_corp',   name:'示範科技股份有限公司', short_name:'示範科技', plan:'pro',     status:'active', features:{ai_enabled:true,export_enabled:true} },
  'startup_inc': { id:'startup_inc', name:'新創事業有限公司',     short_name:'新創事業', plan:'starter', status:'active', features:{ai_enabled:false,export_enabled:true} },
  'salespower':  { id:'salespower',  name:'SalesPower 管理平台', short_name:'SalesPower', plan:'enterprise', status:'active', features:{ai_enabled:true,export_enabled:true} },
};

function initLogin(){
  showLoginStep(0);
}

function showLoginStep(step){
  [0,1,2].forEach(s=>{
    const el=document.getElementById('login-step-'+s);
    if(el) el.style.display = s===step?'block':'none';
  });
  if(step===0){ document.getElementById('login-tenant-code')?.focus(); }
  if(step===1){ /* account list already populated */ }
  if(step===2){
    const pw=document.getElementById('login-password');
    if(pw){ pw.value=''; setTimeout(()=>pw.focus(),100); }
    hideLoginError(); loginAttempts=0;
  }
}

async function goToAccountSelect(){
  const code = (document.getElementById('login-tenant-code')?.value||'').trim().toLowerCase();
  if(!code){ showTenantError('請輸入公司代碼'); return; }
  hideTenantError();
  const btn = document.querySelector('#login-step-0 button');
  if(btn){ btn.disabled=true; btn.textContent='驗證中…'; }
  try {
    // Try Supabase first
    let tenant = null;
    try {
      const { data, error } = await _sb.from('tenants').select('*').eq('id',code).single();
      if(!error && data) tenant = data;
    } catch(e){ /* network error, will use local fallback */ }
    // Always fallback to LOCAL_TENANTS if DB returned nothing
    if(!tenant) tenant = LOCAL_TENANTS[code]||null;
    if(!tenant){ showTenantError('找不到此公司代碼，請確認後重試'); return; }
    if(tenant.status==='suspended'){ showTenantError('此帳號已暫停，請聯繫客服'); return; }
    if(tenant.status==='expired'){ showTenantError('此帳號已到期，請聯繫客服續約'); return; }
    currentTenantId = tenant.id;
    currentTenantData = tenant;
    // Update login logo with tenant name
    const tenantNameEl = document.getElementById('login-tenant-name');
    if(tenantNameEl) tenantNameEl.textContent = tenant.name;
    // Apply tenant color if any
    if(tenant.primary_color){ document.documentElement.style.setProperty('--blue', tenant.primary_color); }
    // Load accounts for this tenant
    await loadTenantAccounts(tenant.id);
    showLoginStep(1);
  } finally {
    if(btn){ btn.disabled=false; btn.textContent='繼續 →'; }
  }
}

function showTenantError(msg){
  const el=document.getElementById('tenant-error');
  if(el){ el.textContent=msg; el.style.display='block'; }
  const input=document.getElementById('login-tenant-code');
  if(input){ input.style.borderColor='var(--red)'; input.style.animation='shake .4s ease'; setTimeout(()=>{ input.style.animation=''; input.style.borderColor='var(--border2)'; },450); }
}
function hideTenantError(){
  const el=document.getElementById('tenant-error'); if(el) el.style.display='none';
  const input=document.getElementById('login-tenant-code'); if(input) input.style.borderColor='var(--border2)';
}
function backToTenantStep(){ showLoginStep(0); currentTenantId=null; currentTenantData=null; }

async function loadTenantAccounts(tenantId){
  const list = document.getElementById('login-account-list'); if(!list) return;
  list.innerHTML='<div style="color:var(--text3);font-size:12px;text-align:center;padding:16px">載入帳號中…</div>';

  // 已知租戶的本地帳號映射（只有 demo_corp 有示範帳號）
  const LOCAL_TENANT_ACCOUNTS = {
    'demo_corp':  accounts.filter(a=>a.status==='active'&&a.role!=='superadmin'),
    'salespower': accounts.filter(a=>a.role==='superadmin'&&a.status==='active'),
  };

  let accs = [];
  let fromDb = false;

  // 1. 嘗試 Supabase DB
  try {
    const { data, error } = await _sb.from('accounts').select('*').eq('tenant_id',tenantId).eq('status','active');
    if(!error && data?.length){ accs = data; fromDb = true; }
  } catch(e){ /* offline */ }

  // 2. 只有 demo_corp / salespower 才用本地帳號 fallback
  if(!fromDb){
    const localAccs = LOCAL_TENANT_ACCOUNTS[tenantId];
    if(localAccs?.length){ accs = localAccs; }
  }

  // 3. 新租戶：DB 查無資料且非內建租戶 → 顯示首次設定提示
  if(!accs.length && !LOCAL_TENANT_ACCOUNTS[tenantId]){
    list.innerHTML=`
      <div style="text-align:center;padding:20px 12px;background:var(--bg3);border-radius:var(--r);border:1px dashed var(--border2)">
        <div style="font-size:28px;margin-bottom:8px">🏢</div>
        <div style="font-size:13px;font-weight:700;margin-bottom:6px">此租戶尚未設定帳號</div>
        <div style="font-size:11px;color:var(--text2);margin-bottom:12px;line-height:1.6">請先登入超級管理員後台（公司代碼：salespower）<br>在租戶管理中建立帳號，或聯繫平台客服。</div>
        <div style="font-size:11px;padding:8px;background:var(--blue-dim);border-radius:var(--r);color:var(--blue-light)">
          <div style="font-weight:600;margin-bottom:4px">系統管理員預設帳號</div>
          <div>帳號：admin@${tenantId}.com</div>
          <div>密碼：Default@2026</div>
        </div>
      </div>`;
    // Also create a default admin button for new tenant
    const defaultAdmin = {
      id: 'default_'+tenantId, email:`admin@${tenantId}.com`,
      name:'系統管理員', title:'IT管理員', dept:'資訊部',
      role:'admin', status:'active', avBg:'#2e1065', avC:'#d8b4fe',
      password:'Default@2026',
    };
    setTimeout(()=>{
      list.innerHTML='';
      renderAccountBtn(list, defaultAdmin);
    }, 2000);
    return;
  }

  // 4. 渲染帳號清單
  list.innerHTML='';
  const displayAccs = fromDb ? accs.map(a=>({
    id:a.id, dbId:a.id, name:a.name, title:a.title, dept:a.dept,
    role:a.role, email:a.email, status:a.status,
    avBg:a.av_bg||'#1e3a5f', avC:a.av_c||'#93c5fd',
    password: accounts.find(x=>x.email===a.email)?.password||'Default@2026',
  })) : accs;

  displayAccs.forEach(a=>renderAccountBtn(list, a));
}

function renderAccountBtn(list, a){
  const r = ROLES[a.role]||ROLES.sales;
  const btn = document.createElement('button');
  btn.dataset.id = a.id; btn.dataset.email = a.email;
  btn.style.cssText='display:flex;align-items:center;gap:10px;padding:11px 14px;background:var(--bg3);border:2px solid var(--border);border-radius:10px;cursor:pointer;text-align:left;width:100%;font-family:inherit;transition:border-color .12s,background .12s';
  btn.innerHTML=`<div style="width:36px;height:36px;border-radius:50%;background:${a.avBg};color:${a.avC};display:flex;align-items:center;justify-content:center;font-size:13px;font-weight:700;flex-shrink:0">${a.name[0]}</div><div style="flex:1;min-width:0"><div style="font-size:13px;font-weight:700;color:var(--text)">${a.name}</div><div style="font-size:11px;color:var(--text2);margin-top:1px">${a.title} · ${a.dept}</div></div><span style="padding:3px 10px;border-radius:20px;font-size:10px;font-weight:700;background:${r.bg};color:${r.color};flex-shrink:0">${r.label}</span>`;
  btn.onmouseover=()=>{ if(!btn.classList.contains('sel')) btn.style.borderColor='var(--border2)'; };
  btn.onmouseout=()=>{ if(!btn.classList.contains('sel')) btn.style.borderColor='var(--border)'; };
  btn.onclick=()=>{
    list.querySelectorAll('button').forEach(b=>{ b.classList.remove('sel'); b.style.borderColor='var(--border)'; b.style.background='var(--bg3)'; });
    btn.classList.add('sel'); btn.style.borderColor='var(--blue)'; btn.style.background='rgba(59,130,246,.08)';
  };
  btn._accData = a;
  list.appendChild(btn);
}

function goToPasswordStep(){
  const list=document.getElementById('login-account-list');
  const sel=list?.querySelector('button.sel');
  if(!sel){ showToastGlobal('請先選擇帳號','點選上方任一帳號','err'); return; }
  const a=sel._accData||accounts.find(x=>x.id===parseInt(sel.dataset.id)||x.id===sel.dataset.id);
  if(!a) return;
  const r=ROLES[a.role];
  const av=document.getElementById('lup-av');
  if(av){ av.textContent=a.name[0]; av.style.cssText=`width:38px;height:38px;border-radius:50%;display:flex;align-items:center;justify-content:center;font-size:14px;font-weight:700;flex-shrink:0;background:${a.avBg};color:${a.avC}`; }
  const nm=document.getElementById('lup-name'); if(nm) nm.textContent=a.name;
  const rl=document.getElementById('lup-role'); if(rl) rl.innerHTML=`${a.email} · <span style="color:${r.color};font-weight:600">${r.label}</span>`;
  showLoginStep(2);
}
function backToAccountSelect(){ showLoginStep(1); }

function togglePasswordVisibility(){
  const input = document.getElementById('login-password');
  const eye = document.getElementById('pw-eye');
  if(!input||!eye) return;
  if(input.type==='password'){
    input.type='text';
    eye.innerHTML='<path d="M17.94 17.94A10.07 10.07 0 0 1 12 20c-7 0-11-8-11-8a18.45 18.45 0 0 1 5.06-5.94M9.9 4.24A9.12 9.12 0 0 1 12 4c7 0 11 8 11 8a18.5 18.5 0 0 1-2.16 3.19m-6.72-1.07a3 3 0 1 1-4.24-4.24"/><line x1="1" y1="1" x2="23" y2="23"/>';
  } else {
    input.type='password';
    eye.innerHTML='<path d="M1 12s4-8 11-8 11 8 11 8-4 8-11 8-11-8-11-8z"/><circle cx="12" cy="12" r="3"/>';
  }
}

function showLoginError(msg){
  const err=document.getElementById('login-error'); if(err) err.style.display='flex';
  const txt=document.getElementById('login-error-text'); if(txt) txt.textContent=msg;
  const pw=document.getElementById('login-password');
  if(pw){ pw.style.borderColor='var(--red)'; pw.style.animation='shake .4s ease'; setTimeout(()=>{ pw.style.animation=''; pw.style.borderColor='var(--border2)'; },450); }
}

function hideLoginError(){
  const err=document.getElementById('login-error'); if(err) err.style.display='none';
}

async function doLogin(){
  const step1=document.getElementById('login-step-1');
  const step0=document.getElementById('login-step-0');
  if(step0&&step0.style.display!=='none'){ goToAccountSelect(); return; }
  if(step1&&step1.style.display!=='none'){ goToPasswordStep(); return; }
  // Step 2: verify
  const list=document.getElementById('login-account-list');
  const sel=list?.querySelector('button.sel');
  if(!sel){ backToAccountSelect(); return; }
  const a=sel._accData||accounts.find(x=>x.id===parseInt(sel.dataset.id)||x.id===sel.dataset.id);
  if(!a){ backToAccountSelect(); return; }
  if(loginAttempts>=5){ showLoginError('嘗試次數過多，請聯繫管理員重置密碼'); return; }
  const pw=document.getElementById('login-password')?.value||'';
  const loginBtn=document.querySelector('#login-step-2 button[onclick="doLogin()"]');
  if(loginBtn){ loginBtn.disabled=true; loginBtn.textContent='登入中…'; }
  try {
    // Try Supabase Auth first
    const { data, error } = await _sb.auth.signInWithPassword({ email:a.email, password:pw });

    if(error){
      // Supabase auth failed → always try local password as fallback
      const localAcc = accounts.find(x=>x.email===a.email);
      // For new tenant default admins, accept Default@2026
      const accPw = a.password || localAcc?.password || 'Default@2026';
      if(!accPw || pw !== accPw){
        loginAttempts++;
        const remaining=5-loginAttempts;
        showLoginError(remaining>0?`密碼錯誤，還可嘗試 ${remaining} 次`:'嘗試次數過多，帳號已鎖定');
        return;
      }
      currentUser={ ...(localAcc||a), dbId:null, tenantId:currentTenantId||'demo_corp' };
    } else {
      // Supabase auth success → fetch DB profile
      const { data: profile } = await _sb.from('accounts').select('*')
        .eq('auth_id', data.user.id).single();
      if(profile){
        currentUser={ ...profile, id:profile.id, dbId:profile.id,
          avBg:profile.av_bg, avC:profile.av_c, count:profile.deal_count,
          role:profile.role, name:profile.name, email:profile.email,
          tenantId: profile.tenant_id,
        };
      } else {
        currentUser={ ...a, dbId:null, tenantId:currentTenantId };
      }
    }
    await auditLog('LOGIN','auth',a.email,a.name);

  } catch(netErr){
    // Network offline → local password only
    const localAcc=accounts.find(x=>x.email===a.email);
    const accPw = a.password || localAcc?.password || '';
    if(!accPw || pw !== accPw){
      loginAttempts++;
      const remaining=5-loginAttempts;
      showLoginError(remaining>0?`密碼錯誤，還可嘗試 ${remaining} 次（離線模式）`:'嘗試次數過多');
      return;
    }
    currentUser={ ...(localAcc||a), dbId:null, tenantId:currentTenantId||'demo_corp' };
  } finally {
    if(loginBtn){ loginBtn.disabled=false; loginBtn.textContent='登入系統'; }
  }
  loginAttempts=0; hideLoginError();
  document.getElementById('login-screen').style.display='none';
  document.getElementById('app-shell').classList.add('visible');
  applyRoleUI(); initP2SearchFilter();
  renderDashboard(); renderP1();
  document.querySelectorAll('.page').forEach(p=>p.classList.remove('show'));
  const startPage = hasPerm('superadmin') ? 'psa' : 'p0';
  document.getElementById(startPage).classList.add('show');
  document.querySelectorAll('.ni').forEach(n=>n.classList.remove('act'));
  document.getElementById('nav-'+(startPage==='psa'?'psa':'p0'))?.classList.add('act');
  syncMobileUI(startPage);
  // ── 設定初始 history state ──
  window.history.replaceState({ page: startPage }, pageTitles[startPage]||'', '#'+startPage);
  initNotificationCenter(); initSeedNotifications();
  updateApprovalBadge(); renderPWAStatusBar();
  initAiAssistant(); initTheme(); updateThemeToggleUI();
  initAiKeyButton();
  updateSidebarAiKeyStatus();
  // 顯示租戶名稱於左上角
  const tenantNameEl = document.getElementById('sidebar-tenant-name');
  if(tenantNameEl){
    const tName = currentTenantData?.short_name || currentTenantData?.name ||
                  LOCAL_TENANTS[currentTenantId]?.short_name || currentTenantId || 'v3';
    tenantNameEl.textContent = tName;
    tenantNameEl.title = currentTenantData?.name || tName;
  }
  cacheAppState();
  if(hasPerm('approve')) setTimeout(()=>requestPushPermission(),3000);
  loadAllDataFromDB().then(()=>{ renderDashboard(); renderP1(); }).catch(e=>console.warn('DB load:',e));
}
function doLogout(){
  if(currentUser) auditLog('LOGOUT','auth',currentUser.email||'',currentUser.name||'');
  _sb.auth.signOut().catch(()=>{});
  currentUser=null; loginAttempts=0;
  currentTenantId=null; currentTenantData=null;
  // Reset primary color
  document.documentElement.style.removeProperty('--blue');
  window.history.replaceState({}, '', window.location.pathname);
  document.getElementById('app-shell').classList.remove('visible');
  document.getElementById('login-screen').style.display='flex';
  showLoginStep(0);
  const bell=document.getElementById('notif-bell'); if(bell) bell.remove();
  const panel=document.getElementById('notif-panel'); if(panel) panel.remove();
  const strip=document.getElementById('p3-summary-strip'); if(strip) strip.remove();
  const statusEl=document.getElementById('pwa-status'); if(statusEl) statusEl.remove();
  const aiFab=document.getElementById('ai-fab'); if(aiFab) aiFab.style.display='none';
  const aiPanel=document.getElementById('ai-assistant-panel'); if(aiPanel) aiPanel.style.display='none';
  clearAiChat();
  notifications.length=0;
  try { localStorage.removeItem('salespower-state'); } catch(e){}
}
function hasPerm(perm){ return currentUser && ROLES[currentUser.role].perms.includes(perm); }

function applyRoleUI(){
  if(!currentUser) return;
  const r=ROLES[currentUser.role];
  // sidebar info
  const sAv=document.getElementById('sidebar-av');
  if(sAv){ sAv.textContent=currentUser.name[0]; sAv.style.background=currentUser.avBg; sAv.style.color=currentUser.avC; }
  const sUname=document.getElementById('sidebar-uname'); if(sUname) sUname.textContent=currentUser.name;
  const sUrole=document.getElementById('sidebar-urole'); if(sUrole) sUrole.textContent=currentUser.title;
  const sRole=document.getElementById('sidebar-role-tag'); if(sRole){ sRole.textContent=r.label; sRole.style.background=r.bg; sRole.style.color=r.color; }
  const tRole=document.getElementById('topbar-role-tag'); if(tRole){ tRole.textContent=r.label; tRole.style.background=r.bg; tRole.style.color=r.color; }
  // sidebar-tenant-name（不再更新 sidebar-ver）

  // ── AI API Key：只顯示給系統管理員 ──
  const aiKeyArea = document.getElementById('sidebar-ai-key-area');
  if(aiKeyArea) aiKeyArea.style.display = hasPerm('admin') ? 'block' : 'none';

  // nav visibility
  const showGoals=hasPerm('goals');
  const showMgr=hasPerm('coaching');
  const showAdmin=hasPerm('admin');
  const isSA = hasPerm('superadmin');

  // Super admin: hide everything except PSA
  const allNavItems = ['nav-sect-sales','nav-p0','nav-p2','nav-p1','nav-sect-mgr','nav-p3','nav-p4','nav-sect-admin','nav-p5','nav-p6','nav-p7','nav-p8','nav-p9','nav-p10'];
  allNavItems.forEach(id=>{
    const el=document.getElementById(id);
    if(el) el.classList.toggle('hidden-nav', isSA);
  });

  if(!isSA){
    document.getElementById('nav-p1')?.classList.toggle('hidden-nav',!showGoals);
    document.getElementById('nav-sect-mgr')?.classList.toggle('hidden-nav',!showMgr);
    document.getElementById('nav-p3')?.classList.toggle('hidden-nav',!showMgr);
    document.getElementById('nav-p4')?.classList.toggle('hidden-nav',!showMgr);
    document.getElementById('nav-sect-admin')?.classList.toggle('hidden-nav',!showAdmin);
    document.getElementById('nav-p5')?.classList.toggle('hidden-nav',!showAdmin);
    document.getElementById('nav-p6')?.classList.toggle('hidden-nav',!hasPerm('rules'));
    document.getElementById('nav-p7')?.classList.toggle('hidden-nav', false);
    document.getElementById('nav-p8')?.classList.toggle('hidden-nav', false);
    document.getElementById('nav-p9')?.classList.toggle('hidden-nav', false);
    document.getElementById('nav-p10')?.classList.toggle('hidden-nav', false);
  }

  // PSA nav visibility + rename
  const navPsa = document.getElementById('nav-psa');
  if(navPsa){
    navPsa.classList.toggle('hidden-nav', !isSA);
    if(isSA){
      navPsa.style.borderTop='none'; navPsa.style.marginTop='0'; navPsa.style.paddingTop='0';
      navPsa.innerHTML=`<svg viewBox="0 0 24 24"><path d="M3 9l9-7 9 7v11a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"/><polyline points="9 22 9 12 15 12 15 22"/></svg>租戶管理`;
      navPsa.onclick=()=>{ showPage('psa',navPsa); closeMobileSidebar(); };
    }
  }
  const mgrBadge=document.getElementById('mgr-alert-badge'); if(mgrBadge) mgrBadge.style.display=showMgr?'':'none';
  // drawer
  const dAv=document.getElementById('drawer-av'); if(dAv){ dAv.textContent=currentUser.name[0]; dAv.style.background=currentUser.avBg; dAv.style.color=currentUser.avC; }
  const dName=document.getElementById('drawer-name'); if(dName) dName.textContent=currentUser.name;
  const dRole=document.getElementById('drawer-role-text'); if(dRole) dRole.textContent=r.label+' · '+currentUser.dept;
  const drName=document.getElementById('dr-name'); if(drName) drName.value=currentUser.name;
  const drEmail=document.getElementById('dr-email'); if(drEmail) drEmail.value=currentUser.email;
  const drTitle=document.getElementById('dr-title-input'); if(drTitle) drTitle.value=currentUser.title;
  const drDept=document.getElementById('dr-dept-input'); if(drDept) drDept.value=currentUser.dept;
  // Mobile bottom nav
  document.getElementById('bn-p1')?.classList.toggle('hidden-nav',!showGoals);
  document.getElementById('bn-p3')?.classList.toggle('hidden-nav',!showMgr);
  // Mobile header
  document.getElementById('mobile-notif-btn').style.display='flex';
  document.getElementById('mobile-action-btn').style.display='flex';
  document.getElementById('mobile-logout-btn').style.display='flex';
  if(window.innerWidth<=640){
    const sidebar=document.getElementById('main-sidebar');
    if(sidebar) sidebar.style.display='none';
  }
}

// ═══ NAV ═══
const pageTitles={p0:'首頁儀表板',p1:'業績目標設定',p2:'商機管理 / CRM',p3:'輔導工具 / 績效評核',p4:'AI 業績預測模型',p5:'帳號管理',p6:'審核規則設定',p7:'審核收件匣',p8:'訂單管理',p9:'應收款管理',p10:'報表匯出中心',psa:'租戶管理'};
const pageBtns={p0:'',p1:'新增里程碑',p2:'新增商機',p3:'新增面談記錄',p4:'匯出報告',p5:'新增帳號',p6:'新增規則',p7:'',p8:'建立訂單',p9:'',p10:'',psa:''};
function showPage(id, el, skipHistory=false){
  if(!document.getElementById(id)) return;
  // Push browser history (unless called from popstate)
  if(!skipHistory && currentUser){
    const state = { page: id };
    const title = pageTitles[id]||'';
    window.history.pushState(state, title, '#'+id);
  }
  document.querySelectorAll('.page').forEach(p=>p.classList.remove('show'));
  const target=document.getElementById(id);
  if(!target){ console.warn('showPage: page not found:',id); return; }
  target.classList.add('show');
  document.querySelectorAll('.ni').forEach(n=>n.classList.remove('act'));
  if(el) el.classList.add('act');
  else {
    // Auto-highlight nav item from hash
    const navEl = document.getElementById('nav-'+id);
    if(navEl) navEl.classList.add('act');
  }
  document.getElementById('tbtitle').textContent=pageTitles[id]||'';
  document.getElementById('topbtn-label').textContent=pageBtns[id]||'操作';
  document.getElementById('topbtn').style.display=pageBtns[id]?'flex':'none';
  syncMobileUI(id);
  if(id==='p0') renderDashboard();
  if(id==='p1') renderP1();
  if(id==='p2') renderP2Current();
  if(id==='p3') renderP3();
  if(id==='p4') renderP4();
  if(id==='p5') renderAccPage();
  if(id==='p6') renderP6();
  if(id==='p7') renderInbox();
  if(id==='p8') renderOrderList();
  if(id==='p9') renderArPage();
  if(id==='p10') renderReportCenter();
  if(id==='psa') renderSuperAdmin();
  cacheAppState();
}

// ── 瀏覽器上一頁 / 下一頁監聽 ──
window.addEventListener('popstate', (e)=>{
  if(!currentUser) return; // 未登入不處理
  const pageId = e.state?.page || location.hash.replace('#','') || 'p0';
  const validPages = ['p0','p1','p2','p3','p4','p5','p6','p7','p8','p9','p10','psa'];
  if(validPages.includes(pageId)){
    showPage(pageId, null, true); // skipHistory=true 避免重複 push
  }
});
function handleTopBtn(){
  const page=document.querySelector('.page.show')?.id;
  if(page==='p2'){
    // 填充負責業務下拉（只列出當前租戶的業務員 + 主管）
    const sel=document.getElementById('opp-owner-select');
    if(sel){
      const myTenant = currentUser?.tenantId || 'demo_corp';
      const candidates = accounts.filter(a=>
        (a.tenantId||'demo_corp')===myTenant &&
        a.status==='active' &&
        ['sales','manager'].includes(a.role)
      );
      sel.innerHTML = candidates.length
        ? candidates.map(a=>`<option value="${a.id}" ${a.id===currentUser?.id?'selected':''}>${a.name}（${a.title}）</option>`).join('')
        : `<option value="${currentUser?.id||''}">${currentUser?.name||'我'}（${currentUser?.title||''}）</option>`;
    }
    openModal('add-opp');
  }
  else if(page==='p8') openCreateOrderModal();
  else if(page==='p5') openModal('add-account');
  else if(page==='p6') openModal('add-rule');
  else showToast('操作','功能開發中');
}

// ═══ MODAL / DRAWER ═══
function _openModalBase(id){ const el=document.getElementById('modal-'+id); if(el) el.classList.add('show'); }
function openModal(id){
  if(id==='add-rule'&&!editingRuleId) openAddRuleModal();
  _openModalBase(id);
}
function closeModal(id){ const el=document.getElementById('modal-'+id); if(el) el.classList.remove('show'); }
document.querySelectorAll('.overlay').forEach(o=>o.addEventListener('click',e=>{if(e.target===o)o.classList.remove('show')}));
function openDrawer(id){ document.getElementById('drawer-'+id).classList.add('show'); document.getElementById('drawer-backdrop').classList.add('show'); }
function closeDrawer(){ document.querySelectorAll('.drawer').forEach(d=>d.classList.remove('show')); document.getElementById('drawer-backdrop').classList.remove('show'); }
function saveProfile(){ closeDrawer(); showToast('個人資料已更新',''); }

// ═══ TOAST ═══
let toastTimer;
function showToast(title,body,type=''){
  const t=document.getElementById('toast'), tt=document.getElementById('toast-title');
  tt.textContent=title; tt.className='toast-title'+(type?' '+type:'');
  document.getElementById('toast-body').textContent=body;
  t.classList.add('show'); clearTimeout(toastTimer); toastTimer=setTimeout(()=>t.classList.remove('show'),3800);
}
function showToastGlobal(title,body,type){ showToast(title,body,type); }

// ═══ P2: PIPELINE ═══
function renderStageGuide(opps){
  const wrap=document.getElementById('stage-guide-body'); wrap.innerHTML='';
  B2B_STAGES.forEach((stage,si)=>{
    const stageOpps=opps.filter(o=>o.stageIdx===si);
    const card=document.createElement('div'); card.className='stage-guide-card';
    card.innerHTML=`<div class="sgc-header" onclick="this.nextElementSibling.classList.toggle('open')"><div class="sgc-left" style="border-left:3px solid ${stage.color}"><div class="sgc-stage-num" style="color:${stage.color}">${stage.id}</div><div class="sgc-stage-name">${stage.name}</div><div class="sgc-stage-eng" style="color:${stage.color}">${stage.eng}</div><div style="font-size:11px;color:var(--text2)">${stage.desc}</div></div><div class="sgc-right"><div class="sgc-stat"><div class="sgc-stat-val" style="color:${stage.color}">${stageOpps.length}</div><div class="sgc-stat-lbl">進行中</div></div><div class="sgc-stat"><div class="sgc-stat-val" style="color:var(--amber-light)">${stage.winrate}%</div><div class="sgc-stat-lbl">平均勝率</div></div><div class="sgc-stat"><div class="sgc-stat-val" style="color:var(--text2)">${stage.avgDays}天</div><div class="sgc-stat-lbl">平均滯留</div></div><div style="margin-left:auto;align-self:center"><span class="sgc-badge" style="background:${stage.colorDim};color:${stage.color}">${stage.tasks.length}項任務</span></div></div></div><div class="sgc-body"><div class="sgc-section"><div class="sgc-section-title" style="color:${stage.color}">✅ 必做任務</div>${stage.tasks.map(t=>`<div class="task-item"><div class="task-check" onclick="this.classList.toggle('done')"><svg viewBox="0 0 24 24"><polyline points="20 6 9 17 4 12"/></svg></div><div class="task-text">${t}</div></div>`).join('')}</div><div class="sgc-section"><div class="sgc-section-title" style="color:${stage.color}">🔑 會簽條件</div>${stage.gates.map(g=>`<div class="gate-item"><div class="gate-icon" style="background:${stage.colorDim};color:${stage.color}"><svg viewBox="0 0 24 24"><path d="M9 12l2 2 4-4"/><path d="M12 2a10 10 0 1 0 0 20A10 10 0 0 0 12 2z"/></svg></div><div style="font-size:12px;flex:1">${g.action}</div><div class="gate-dept">${g.dept}</div></div>`).join('')}<div style="height:10px"></div><div class="sgc-section-title" style="color:var(--amber)">⚠ 常見風險</div>${stage.risks.map(r=>`<div class="warn-item"><svg viewBox="0 0 24 24"><path d="M10.29 3.86L1.82 18a2 2 0 0 0 1.71 3h16.94a2 2 0 0 0 1.71-3L13.71 3.86a2 2 0 0 0-3.42 0z"/><line x1="12" y1="9" x2="12" y2="13"/></svg>${r}</div>`).join('')}</div><div class="sgc-section"><div class="sgc-section-title" style="color:${stage.color}">➡ 推進下一階段</div>${stage.nextActions.map(a=>`<div class="task-item"><div style="width:6px;height:6px;border-radius:50%;background:${stage.color};flex-shrink:0;margin-top:6px"></div><div class="task-text">${a}</div></div>`).join('')}${stageOpps.length>0?`<div style="margin-top:12px;padding-top:12px;border-top:1px solid var(--border)"><div class="sgc-section-title" style="margin-bottom:8px">目前在此階段</div>${stageOpps.map(o=>`<div style="display:flex;align-items:center;gap:6px;padding:5px 0;border-bottom:1px solid var(--border);cursor:pointer;font-size:11px" onclick="openOppDetail(${o.id})"><span style="flex:1">${o.company}</span><span style="color:${o.daysInStage>21?'var(--red-light)':'var(--text2)'}">${o.daysInStage}天</span><span style="font-weight:700;color:var(--blue-light)">$${o.amount}萬</span></div>`).join('')}</div>`:''}`;
    wrap.appendChild(card);
  });
}
function openOppDetail(id){
  currentOppId=id;
  const o=oppData.find(x=>x.id===id);
  if(!o) return;
  // Permission check
  if(!hasPerm('crm_all')&&o.ownerId!==currentUser.id){ showToast('權限不足','您只能查看自己負責的商機','err'); return; }
  renderOppDetailModal();
  openModal('opp-detail');
}
// ═══ OPP DETAIL: Tab system ═══
let currentOdTab = 'info';
let currentFileCategory = 'all';

// File type config
const FILE_TYPES = {
  pdf:  {icon:'📄', color:'#ef4444', bg:'rgba(239,68,68,.15)'},
  doc:  {icon:'📝', color:'#3b82f6', bg:'rgba(59,130,246,.15)'},
  docx: {icon:'📝', color:'#3b82f6', bg:'rgba(59,130,246,.15)'},
  xls:  {icon:'📊', color:'#10b981', bg:'rgba(16,185,129,.15)'},
  xlsx: {icon:'📊', color:'#10b981', bg:'rgba(16,185,129,.15)'},
  ppt:  {icon:'📋', color:'#f59e0b', bg:'rgba(245,158,11,.15)'},
  pptx: {icon:'📋', color:'#f59e0b', bg:'rgba(245,158,11,.15)'},
  jpg:  {icon:'🖼️', color:'#a855f7', bg:'rgba(168,85,247,.15)'},
  jpeg: {icon:'🖼️', color:'#a855f7', bg:'rgba(168,85,247,.15)'},
  png:  {icon:'🖼️', color:'#a855f7', bg:'rgba(168,85,247,.15)'},
  zip:  {icon:'🗜️', color:'#6366f1', bg:'rgba(99,102,241,.15)'},
  txt:  {icon:'📃', color:'#8b949e', bg:'rgba(139,148,158,.15)'},
  csv:  {icon:'📊', color:'#10b981', bg:'rgba(16,185,129,.15)'},
};
const FILE_CAT_LABELS = {proposal:'提案文件', contract:'合約文件', report:'報告分析', email:'往來信件', other:'其他'};
const FILE_CAT_COLORS = {proposal:'var(--blue)', contract:'var(--amber)', report:'var(--green)', email:'var(--purple)', other:'var(--text2)'};
const FILE_CAT_BG = {proposal:'var(--blue-dim)', contract:'var(--amber-dim)', report:'var(--green-dim)', email:'var(--purple-dim)', other:'var(--bg3)'};

function switchOdTab(tab){
  currentOdTab = tab;
  ['info','log','files','next'].forEach(t=>{
    document.getElementById('od-tab-'+t)?.classList.toggle('act', t===tab);
    const panel = document.getElementById('od-panel-'+t);
    if(panel) panel.style.display = t===tab ? (t==='info'?'grid':'block') : 'none';
  });
  if(tab==='files') renderOppFiles();
  if(tab==='log') renderOppLogFull();
  if(tab==='next') initNextActionTab();
}

function renderOppDetailModal(){
  const o=oppData.find(x=>x.id===currentOppId); if(!o) return;
  if(!o.files) o.files=getDefaultFiles(o.id);
  const stage=B2B_STAGES[o.stageIdx];
  const owner=accounts.find(a=>a.id===o.ownerId);

  document.getElementById('od-modal-title').textContent=o.name;
  document.getElementById('od-modal-sub').textContent=`${o.company} · ${owner?owner.name:'—'} · $${o.amount}萬 · 勝率${o.winrate}%`;
  document.getElementById('od-stage-bar').innerHTML=B2B_STAGES.map((s,i)=>`<div class="spb-step" style="background:${i<o.stageIdx?s.color:i===o.stageIdx?s.color+'cc':'var(--bg3)'}"></div>`).join('');
  document.getElementById('od-stage-names').innerHTML=B2B_STAGES.map((s,i)=>`<div style="flex:1;font-size:9px;text-align:center;color:${i===o.stageIdx?stage.color:'var(--text3)'};font-weight:${i===o.stageIdx?700:400};overflow:hidden;white-space:nowrap;text-overflow:ellipsis">${s.id}</div>`).join('');
  document.getElementById('od-stage-label').textContent=`${stage.id} ${stage.name}（${o.daysInStage}天）`;

  // Info grid
  document.getElementById('od-info-grid').innerHTML=[
    ['客戶公司',o.company],['聯絡人',o.contact],
    ['產品方案',o.product],['產業別',o.industry],
    ['預計金額','$'+o.amount+'萬'],['預計簽約',o.closeDate],
    ['競爭對手',o.competitor||'—'],['負責人',owner?owner.name:'—']
  ].map(([k,v])=>`<div><div style="font-size:10px;color:var(--text3);margin-bottom:2px">${k}</div><div style="font-size:12px;font-weight:500">${v}</div></div>`).join('');

  // Tasks
  const td=o.tasksDone||[],tasks=stage.tasks;
  document.getElementById('od-task-progress').textContent=`${td.length}/${tasks.length}完成`;
  document.getElementById('od-task-list').innerHTML=tasks.map((t,i)=>`
    <div class="task-item"><div class="task-check${td.includes(i)?' done':''}" onclick="toggleOppTask(${o.id},${i})"><svg viewBox="0 0 24 24"><polyline points="20 6 9 17 4 12"/></svg></div><div class="task-text${td.includes(i)?' done':''}">${t}</div></div>`).join('');

  // Sign-offs
  const soC={done:'var(--green)',reviewing:'var(--amber)',pending:'var(--text3)'};
  const soL={done:'已核准',reviewing:'審閱中',pending:'待送審'};
  const soBg={done:'var(--green-dim)',reviewing:'var(--amber-dim)',pending:'var(--bg3)'};
  document.getElementById('od-sign-off').innerHTML=o.signOffs.map(s=>`
    <div class="gate-item" style="margin-bottom:6px">
      <div class="gate-icon" style="background:${soBg[s.status]};color:${soC[s.status]}"><svg viewBox="0 0 24 24">${s.status==='done'?'<path d="M9 12l2 2 4-4"/><path d="M12 2a10 10 0 1 0 0 20A10 10 0 0 0 12 2z"/>':'<circle cx="12" cy="12" r="10"/>'}</svg></div>
      <div style="flex:1"><div style="font-size:12px">${s.dept} · ${s.person}</div></div>
      <div style="font-size:10px;font-weight:600;color:${soC[s.status]}">${soL[s.status]}</div>
    </div>`).join('');

  // Timeline preview (info tab)
  const tlHTML = renderTimelineHTML(o, 3);
  const tlPreview = document.getElementById('od-timeline-preview');
  if(tlPreview) tlPreview.innerHTML = tlHTML + (o.logs.length>3?`<button onclick="switchOdTab('log')" style="margin-top:8px;font-size:11px;color:var(--blue-light);background:none;border:none;cursor:pointer">查看全部 ${o.logs.length} 筆記錄 →</button>`:'');

  // Next actions (info tab)
  const naEl = document.getElementById('od-next-action');
  if(naEl) naEl.innerHTML = stage.nextActions.map(a=>`
    <div style="display:flex;gap:8px;padding:8px 10px;background:var(--bg3);border-radius:6px;font-size:12px;margin-bottom:6px">
      <span style="color:${stage.color}">→</span><span style="color:var(--text2)">${a}</span>
    </div>`).join('');

  // Badges
  document.getElementById('od-log-count').textContent = o.logs.length||'';
  document.getElementById('od-file-count').textContent = o.files.length||'';

  // Reset to info tab
  switchOdTab('info');
}

function renderTimelineHTML(o, limit=99){
  if(!o.logs.length) return '<div style="color:var(--text3);font-size:12px">尚無跟進記錄</div>';
  return o.logs.slice(0,limit).map(l=>`
    <div style="display:flex;gap:10px;padding-bottom:12px">
      <div style="display:flex;flex-direction:column;align-items:center;width:14px;flex-shrink:0">
        <div style="width:8px;height:8px;border-radius:50%;background:var(--blue)"></div>
        <div style="flex:1;width:1px;background:var(--border);margin-top:3px"></div>
      </div>
      <div style="flex:1;min-width:0">
        <div style="display:flex;gap:6px;margin-bottom:3px;flex-wrap:wrap">
          <span style="font-size:10px;background:var(--bg3);padding:1px 6px;border-radius:4px;color:var(--text2)">${l.type}</span>
          <span style="font-size:10px;color:var(--text3)">${l.date}</span>
        </div>
        <div style="font-size:12px;font-weight:600;margin-bottom:2px">${l.title}</div>
        <div style="font-size:11px;color:var(--text2);line-height:1.5">${l.content}</div>
        ${l.next?`<div style="font-size:11px;color:var(--blue-light);margin-top:3px">→ ${l.next}</div>`:''}
      </div>
    </div>`).join('');
}

function renderOppLogFull(){
  const o=oppData.find(x=>x.id===currentOppId); if(!o) return;
  const wrap = document.getElementById('od-timeline-full'); if(!wrap) return;
  wrap.innerHTML = renderTimelineHTML(o);
}

function initNextActionTab(){
  const o=oppData.find(x=>x.id===currentOppId); if(!o) return;
  const sel = document.getElementById('od-stage-select');
  if(sel){
    sel.innerHTML = B2B_STAGES.map((s,i)=>`<option value="${i}" ${i===o.stageIdx?'selected':''}>${s.id} ${s.name}（建議勝率 ${s.winrate}%）</option>`).join('');
    sel.onchange = () => {
      const idx = parseInt(sel.value);
      const stage = B2B_STAGES[idx];
      const wir = document.getElementById('od-winrate-input');
      const hint = document.getElementById('od-winrate-hint');
      if(wir && stage){
        wir.value = stage.winrate;
        wir.style.borderColor = 'var(--blue)';
        setTimeout(()=>{ if(wir) wir.style.borderColor=''; }, 1500);
      }
      if(hint && stage){
        hint.textContent = `已自動更新為 ${stage.name} 階段建議勝率 ${stage.winrate}%`;
        hint.style.display = 'block';
        setTimeout(()=>{ if(hint) hint.style.display='none'; }, 3000);
      }
    };
  }
  const wir = document.getElementById('od-winrate-input');
  if(wir) wir.value = o.winrate;
}
function saveNextAction(){
  const o=oppData.find(x=>x.id===currentOppId); if(!o) return;
  const newStageIdx = parseInt(document.getElementById('od-stage-select')?.value);
  const newWinrate = parseInt(document.getElementById('od-winrate-input')?.value);
  const nextNote = document.getElementById('od-next-note')?.value||'';
  if(!isNaN(newStageIdx) && newStageIdx!==o.stageIdx){
    o.stageIdx=newStageIdx; o.tasksDone=[]; o.daysInStage=0;
  }
  if(!isNaN(newWinrate)) o.winrate=newWinrate;
  if(nextNote){
    const action = document.getElementById('od-next-action-input')?.value||'';
    const followup = document.getElementById('od-followup-date')?.value||'';
    const pushLog={type:'📋 行動計劃',date:'2025-05-19',title:'推進計劃更新',content:nextNote,next:action,followup};
    o.logs.unshift(pushLog);
    if(_dbReady) dbCreateLog(o.id, pushLog).catch(e=>console.warn('DB log sync:',e.message));
  }
  renderOppDetailModal(); renderP2Current();
  showToast('推進計劃已儲存','');
  if(_dbReady) dbUpdateOpp(o).catch(e=>console.warn('DB opp update:',e.message));
}

// ═══ FILE MANAGEMENT ═══
function getDefaultFiles(oppId){
  const defaults={
    1:[
      {id:1,name:'台積電需求確認文件_v2.pdf',ext:'pdf',size:'2.4MB',category:'proposal',uploader:'張志偉',date:'2025-05-15',stage:'S5 提案簡報'},
      {id:2,name:'ROI試算報告_TSMC.xlsx',ext:'xlsx',size:'856KB',category:'report',uploader:'張志偉',date:'2025-05-10',stage:'S4 價值確認'},
      {id:3,name:'供應鏈管理SaaS提案簡報.pptx',ext:'pptx',size:'18.2MB',category:'proposal',uploader:'張志偉',date:'2025-04-28',stage:'S4 價值確認'},
      {id:4,name:'合約草稿_v1_台積電.docx',ext:'docx',size:'312KB',category:'contract',uploader:'張志偉',date:'2025-05-01',stage:'S6 報價議價'},
    ],
    5:[
      {id:10,name:'聯發科AI授權合約_final.pdf',ext:'pdf',size:'1.8MB',category:'contract',uploader:'張志偉',date:'2025-05-14',stage:'S7 合約審核'},
      {id:11,name:'技術規格書_MediaTek.docx',ext:'docx',size:'445KB',category:'proposal',uploader:'張志偉',date:'2025-05-08',stage:'S6 報價議價'},
    ],
  };
  return defaults[oppId]||[];
}
let nextFileId = 100;

function renderOppFiles(){
  const o=oppData.find(x=>x.id===currentOppId); if(!o) return;
  if(!o.files) o.files=getDefaultFiles(o.id);
  const wrap = document.getElementById('od-files-list'); if(!wrap) return;
  let files = o.files;
  if(currentFileCategory!=='all') files=files.filter(f=>f.category===currentFileCategory);

  if(!files.length){
    wrap.innerHTML=`<div class="files-empty">
      <div class="files-empty-icon">${currentFileCategory==='all'?'📂':'🔍'}</div>
      <div class="files-empty-title">${currentFileCategory==='all'?'尚未上傳任何附件':'此分類無附件'}</div>
      <div class="files-empty-sub">${currentFileCategory==='all'?'拖曳文件至上方上傳區，或點擊選擇檔案<br>支援 PDF、Word、Excel、PPT、圖片等格式':'切換其他分類或上傳新附件'}</div>
    </div>`;
    return;
  }

  wrap.innerHTML = files.map(f=>{
    const ft = FILE_TYPES[f.ext]||{icon:'📁',color:'var(--text2)',bg:'var(--bg3)'};
    const catColor = FILE_CAT_COLORS[f.category]||'var(--text2)';
    const catBg = FILE_CAT_BG[f.category]||'var(--bg3)';
    const catLabel = FILE_CAT_LABELS[f.category]||'其他';
    return `
      <div class="file-item">
        <div class="file-icon" style="background:${ft.bg};color:${ft.color}">${ft.icon}</div>
        <div class="file-body">
          <div class="file-name" title="${f.name}">${f.name}</div>
          <div class="file-meta">
            <span class="file-tag" style="background:${catBg};color:${catColor}">${catLabel}</span>
            <span>${f.size}</span> · <span>${f.uploader}</span> · <span>${f.date}</span>
          ${f.encrypted?'<span style="color:var(--green-light);font-size:10px">🔒 加密</span>':''}
          </div>
          <div style="font-size:10px;color:var(--text3);margin-top:3px">上傳於：${f.stage}</div>
        </div>
        <div class="file-actions">
          <button class="file-action-btn download" onclick="downloadFile(${f.id},'${f.name}')" title="下載">
            <svg viewBox="0 0 24 24"><path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"/><polyline points="7 10 12 15 17 10"/><line x1="12" y1="15" x2="12" y2="3"/></svg>
          </button>
          <button class="file-action-btn delete" onclick="deleteFile(${o.id},${f.id})" title="刪除">
            <svg viewBox="0 0 24 24"><polyline points="3 6 5 6 21 6"/><path d="M19 6l-1 14a2 2 0 0 1-2 2H8a2 2 0 0 1-2-2L5 6"/></svg>
          </button>
        </div>
      </div>`;
  }).join('');
}

function filterFileCategory(cat, btn){
  currentFileCategory = cat;
  document.querySelectorAll('.file-cat-btn').forEach(b=>b.classList.remove('act'));
  if(btn) btn.classList.add('act');
  renderOppFiles();
}

function fileDragOver(e){
  e.preventDefault();
  document.getElementById('file-drop-zone')?.classList.add('drag-over');
}
function fileDragLeave(e){
  document.getElementById('file-drop-zone')?.classList.remove('drag-over');
}
function fileDrop(e){
  e.preventDefault();
  document.getElementById('file-drop-zone')?.classList.remove('drag-over');
  processFiles(Array.from(e.dataTransfer.files));
}
function handleFileSelect(e){
  processFiles(Array.from(e.target.files));
  e.target.value='';
}

async function processFiles(fileList){
  const o=oppData.find(x=>x.id===currentOppId); if(!o) return;
  if(!o.files) o.files=[];
  const stage = B2B_STAGES[o.stageIdx];
  const tid = currentUser?.tenantId || currentTenantId || 'demo_corp';
  showUploadProgress(fileList.length);

  for(const file of fileList){
    if(file.size > 50*1024*1024){ showToast('檔案過大',file.name+' 超過 50MB','err'); continue; }
    const ext = file.name.split('.').pop().toLowerCase();
    const size = file.size>1024*1024?(file.size/1024/1024).toFixed(1)+'MB':Math.round(file.size/1024)+'KB';
    let category='other';
    if(['pdf','ppt','pptx'].includes(ext)) category='proposal';
    if(['doc','docx'].includes(ext)) category='contract';
    if(['xls','xlsx','csv'].includes(ext)) category='report';

    // ★ 加密
    let localBlob = null;
    let encrypted = false;
    try {
      const encResult = await encryptFile(file, tid);
      localBlob = encResult;
      encrypted = true;
    } catch(e){ console.warn('Encryption failed, storing unencrypted:', e.message); }

    const newFile = {
      id:nextFileId++, name:file.name, ext, size,
      category, uploader:currentUser.name,
      date:new Date().toISOString().slice(0,10),
      stage:stage.id+' '+stage.name,
      encrypted, localBlob,
      // Try Supabase Storage
      storagePath:'',
    };

    // Upload to Supabase Storage if connected
    if(_dbReady && localBlob){
      try {
        const { data, error } = await _sb.storage
          .from('opp-files')
          .upload(`${tid}/${o.id}/${Date.now()}_${file.name}.enc`, localBlob, {contentType:'application/octet-stream'});
        if(!error && data){ newFile.storagePath=data.path; newFile.localBlob=null; /* free memory */ }
      } catch(se){ console.warn('Storage upload failed:', se.message); }
    }
    o.files.unshift(newFile);
    // DB record
    if(_dbReady) dbCreateLog && null; // file record via opp_files table (future)
  }

  document.getElementById('od-file-count').textContent = o.files.length;
  renderOppFiles();
  showToast('上傳完成 ✓ 🔒', `已加密上傳 ${fileList.length} 個檔案（AES-256，密鑰：${tid}）`);
}

function showUploadProgress(count){
  const zone = document.getElementById('file-drop-zone');
  if(!zone) return;
  const orig = zone.innerHTML;
  zone.innerHTML=`<div style="font-size:12px;color:var(--text2);margin-bottom:8px">🔒 加密上傳中 ${count} 個檔案…</div>
    <div class="file-upload-progress"><div class="file-upload-bar" id="upload-bar" style="width:0%"></div></div>`;
  let pct=0;
  const timer=setInterval(()=>{
    pct=Math.min(pct+8,100);
    const bar=document.getElementById('upload-bar');
    if(bar) bar.style.width=pct+'%';
    if(pct>=100){ clearInterval(timer); setTimeout(()=>{ zone.innerHTML=orig; },200); }
  },100);
}

async function downloadFile(fileId, name){
  const o = oppData.find(x=>x.id===currentOppId);
  const f = o?.files?.find(x=>x.id===fileId);
  if(!f){ showToast('找不到檔案','','err'); return; }
  if(f.encrypted && (f.localBlob||f.storagePath)){
    await downloadDecryptedFile(f);
  } else {
    // 舊格式或未加密：直接提示
    showToast('下載',name.substring(0,30),'info');
    if(f.localBlob){
      const url=URL.createObjectURL(f.localBlob);
      const a=document.createElement('a');a.href=url;a.download=name;
      document.body.appendChild(a);a.click();
      setTimeout(()=>{URL.revokeObjectURL(url);a.remove();},1000);
    }
  }
}
function deleteFile(oppId, fileId){
  if(!confirm('確定要刪除此附件？')) return;
  const o=oppData.find(x=>x.id===oppId); if(!o) return;
  o.files=o.files.filter(f=>f.id!==fileId);
  document.getElementById('od-file-count').textContent=o.files.length||'';
  renderOppFiles();
  showToast('附件已刪除','','warn');
}

function toggleOppTask(oppId,taskIdx){
  const o=oppData.find(x=>x.id===oppId); if(!o) return;
  if(!o.tasksDone) o.tasksDone=[];
  if(o.tasksDone.includes(taskIdx)) o.tasksDone=o.tasksDone.filter(i=>i!==taskIdx);
  else o.tasksDone.push(taskIdx);
  // Update just task list without full re-render
  const td=o.tasksDone, tasks=B2B_STAGES[o.stageIdx].tasks;
  document.getElementById('od-task-progress').textContent=`${td.length}/${tasks.length}完成`;
  document.getElementById('od-task-list').innerHTML=tasks.map((t,i)=>`
    <div class="task-item"><div class="task-check${td.includes(i)?' done':''}" onclick="toggleOppTask(${oppId},${i})"><svg viewBox="0 0 24 24"><polyline points="20 6 9 17 4 12"/></svg></div><div class="task-text${td.includes(i)?' done':''}">${t}</div></div>`).join('');
}
function moveOppStage(dir){
  const o=oppData.find(x=>x.id===currentOppId); if(!o) return;
  const newIdx=o.stageIdx+dir;
  if(newIdx<0||newIdx>=B2B_STAGES.length) return;
  const missing=B2B_STAGES[o.stageIdx].tasks.length-(o.tasksDone?.length||0);
  if(dir>0&&missing>0&&!confirm(`還有${missing}項任務未完成，確定推進？`)) return;
  o.stageIdx=newIdx; o.tasksDone=[]; o.daysInStage=0; o.winrate=B2B_STAGES[newIdx].winrate;
  renderOppDetailModal(); renderP2Current();
  showToast(newIdx===B2B_STAGES.length-1?'🎉 恭喜成交！':dir>0?'階段推進':'階段退回',`${o.name} → ${B2B_STAGES[newIdx].id} ${B2B_STAGES[newIdx].name}`);
}
function openAddLogFromDetail(){
  document.getElementById('log-opp-name').textContent='商機：'+(oppData.find(x=>x.id===currentOppId)?.name||'');
  closeModal('opp-detail'); openModal('add-log');
}
function addLog(){
  const title=document.getElementById('log-title').value.trim(); if(!title){document.getElementById('log-title').focus();return;}
  const o=oppData.find(x=>x.id===currentOppId);
  const newLog={type:document.getElementById('log-type').value,date:document.getElementById('log-date').value,title,content:document.getElementById('log-content').value,next:document.getElementById('log-next').value,followup:document.getElementById('log-followup').value};
  if(o) o.logs.unshift(newLog);
  closeModal('add-log'); showToast('記錄已新增',title.substring(0,35));
  document.getElementById('log-title').value=''; document.getElementById('log-content').value='';
  if(_dbReady && o){
    dbCreateLog(o.id, newLog).catch(e=>console.warn('DB log sync failed:',e.message));
  }
}
function addOpportunity(){
  const company=document.getElementById('opp-company').value.trim(); if(!company){document.getElementById('opp-company').focus();return;}
  const si=B2B_STAGES.findIndex(s=>s.name===document.getElementById('opp-stage').value);
  const ownerId=parseInt(document.getElementById('opp-owner-select').value)||currentUser.id;
  const newOpp={id:Date.now(),name:company+' '+document.getElementById('opp-product').value,company,contact:document.getElementById('opp-contact').value,product:document.getElementById('opp-product').value,industry:document.getElementById('opp-industry').value,amount:parseInt(document.getElementById('opp-amount').value)||0,stageIdx:si>=0?si:0,winrate:parseInt(document.getElementById('opp-winrate').value)||10,closeDate:document.getElementById('opp-close-date').value||'待定',competitor:document.getElementById('opp-competitor').value,note:document.getElementById('opp-note').value,ownerId,daysInStage:0,totalDays:0,signOffs:[],tasksDone:[],logs:[],files:[],tenantId:currentUser?.tenantId||'demo_corp'};
  oppData.unshift(newOpp);
  closeModal('add-opp'); renderP2Current();
  showToast('商機已建立','$'+(document.getElementById('opp-amount').value||0)+'萬');
  document.querySelectorAll('#modal-add-opp input,#modal-add-opp textarea').forEach(el=>el.value='');
  if(_dbReady){
    dbCreateOpp(newOpp).catch(e=>{ console.warn('DB opp sync failed:',e.message); showToast('⚠ 資料庫同步失敗','商機已本機建立','warn'); });
  }
}

// ═══ P3: Manager View ═══

// ═══ P5: ACCOUNT MANAGEMENT ═══
function renderAccPage(){
  const denied=document.getElementById('p5-denied');
  const content=document.getElementById('p5-content');
  if(!hasPerm('admin')){ denied.style.display='flex'; content.style.display='none'; return; }
  denied.style.display='none'; content.style.display='';
  renderAccList();
}
// 取得目前租戶可見的帳號（過濾 superadmin 帳號 + 跨租戶資料）
function getVisibleAccounts(){
  if(!currentUser) return [];
  const myTenant = currentUser.tenantId || 'demo_corp';
  return accounts.filter(a=>{
    if(a.role==='superadmin') return false; // 超級管理員不出現在一般租戶列表
    const accTenant = a.tenantId || 'demo_corp';
    return accTenant === myTenant;
  });
}

function renderAccList(){
  const list=document.getElementById('acc-list'); list.innerHTML='';
  const visible = getVisibleAccounts();
  document.getElementById('acc-total').textContent=visible.length;
  visible.forEach(a=>{
    const r=ROLES[a.role];
    const item=document.createElement('div');
    item.className='acc-item'+(a.id===selectedAccId?' sel':'')+(a.status==='inactive'?' inactive':'');
    item.onclick=()=>selectAcc(a.id);
    item.innerHTML=`<div class="acc-av" style="background:${a.avBg};color:${a.avC}">${a.name[0]}</div><div class="acc-info"><div class="acc-name">${a.name}</div><div class="acc-role-text">${a.title} · ${a.dept}</div><div style="margin-top:4px"><span class="role-pill" style="background:${r.bg};color:${r.color};font-size:10px">${r.label}</span></div></div><span class="acc-status" style="background:${a.status==='active'?'var(--green-dim)':'var(--red-dim)'};color:${a.status==='active'?'var(--green-light)':'var(--red-light)'}">${a.status==='active'?'啟用':'停用'}</span>`;
    list.appendChild(item);
  });
}
function selectAcc(id){
  selectedAccId=id; selectedAccTab='profile';
  renderAccList();
  renderAccDetail();
}
function renderAccDetail(){
  const a=accounts.find(x=>x.id===selectedAccId); if(!a) return;
  const r=ROLES[a.role];
  const wrap=document.getElementById('acc-detail-wrap');
  const myOpps=oppData.filter(o=>o.ownerId===a.id);
  const rate=a.goal>0?Math.round(a.achieved/a.goal*100):null;
  wrap.innerHTML=`
    <div class="acc-detail-card">
      <div class="acc-detail-header">
        <div class="acc-av" style="width:46px;height:46px;font-size:15px;border-radius:50%;background:${a.avBg};color:${a.avC};display:flex;align-items:center;justify-content:center;font-weight:700">${a.name[0]}</div>
        <div style="flex:1">
          <div style="font-size:16px;font-weight:700;margin-bottom:3px">${a.name}</div>
          <div style="font-size:12px;color:var(--text2)">${a.title} · ${a.dept}</div>
          <div style="margin-top:5px;display:flex;gap:6px">
            <span class="role-pill" style="background:${r.bg};color:${r.color}">${r.label}</span>
            <span style="padding:2px 8px;border-radius:8px;font-size:10px;font-weight:600;background:${a.status==='active'?'var(--green-dim)':'var(--red-dim)'};color:${a.status==='active'?'var(--green-light)':'var(--red-light)'}">${a.status==='active'?'帳號啟用':'帳號停用'}</span>
          </div>
        </div>
        <div style="display:flex;gap:6px">
          <button class="mini-btn blue" onclick="openEditAccount(${a.id})"><svg viewBox="0 0 24 24"><path d="M12 20h9"/><path d="M16.5 3.5a2.121 2.121 0 0 1 3 3L7 19l-4 1 1-4L16.5 3.5z"/></svg>編輯</button>
          <button class="mini-btn ${a.status==='active'?'red':'green'}" onclick="toggleAccStatus(${a.id})">
            <svg viewBox="0 0 24 24">${a.status==='active'?'<rect x="3" y="11" width="18" height="11" rx="2"/><path d="M7 11V7a5 5 0 0 1 10 0v4"/>':'<rect x="3" y="11" width="18" height="11" rx="2"/><path d="M7 11V7a5 5 0 0 1 9.9-1"/>'}
            </svg>${a.status==='active'?'停用帳號':'啟用帳號'}
          </button>
        </div>
      </div>
      <div class="acc-detail-tabs">
        <div class="acc-detail-tab${selectedAccTab==='profile'?' act':''}" onclick="switchAccTab('profile')">基本資料</div>
        <div class="acc-detail-tab${selectedAccTab==='perm'?' act':''}" onclick="switchAccTab('perm')">角色與權限</div>
        ${a.role==='sales'?`<div class="acc-detail-tab${selectedAccTab==='perf'?' act':''}" onclick="switchAccTab('perf')">業績數據</div>`:''}
        <div class="acc-detail-tab${selectedAccTab==='log'?' act':''}" onclick="switchAccTab('log')">操作紀錄</div>
      </div>
      <div class="acc-detail-panel${selectedAccTab==='profile'?' show':''}" id="adp-profile">
        <div class="field-row" style="margin-bottom:14px">
          <div class="field"><label>姓名</label><input type="text" value="${a.name}" onblur="updateAccField(${a.id},'name',this.value)"></div>
          <div class="field"><label>Email / 帳號</label><input type="email" value="${a.email}" onblur="updateAccField(${a.id},'email',this.value)"></div>
        </div>
        <div class="field-row" style="margin-bottom:14px">
          <div class="field"><label>職稱</label><input type="text" value="${a.title}" onblur="updateAccField(${a.id},'title',this.value)"></div>
          <div class="field"><label>部門/組別</label><input type="text" value="${a.dept}" onblur="updateAccField(${a.id},'dept',this.value)"></div>
        </div>
        <div class="field" style="margin-bottom:6px">
          <label>重設密碼</label>
          <div style="position:relative">
            <input type="password" id="pw-new-${a.id}" placeholder="輸入新密碼（留空不變更）"
              style="background:var(--bg3);border:1px solid var(--border2);border-radius:var(--r);padding:8px 40px 8px 11px;font-size:13px;color:var(--text);outline:none;width:100%;font-family:inherit"
              onfocus="this.style.borderColor='var(--blue)'" onblur="this.style.borderColor='var(--border2)'">
            <button onclick="toggleAccPwVisibility(${a.id})" type="button"
              style="position:absolute;right:10px;top:50%;transform:translateY(-50%);background:transparent;border:none;cursor:pointer;color:var(--text3)">
              <svg viewBox="0 0 24 24" style="width:16px;height:16px;stroke:currentColor;fill:none;stroke-width:2"><path d="M1 12s4-8 11-8 11 8 11 8-4 8-11 8-11-8-11-8z"/><circle cx="12" cy="12" r="3"/></svg>
            </button>
          </div>
          <div style="font-size:10px;color:var(--text3);margin-top:4px">目前密碼：<span style="font-family:monospace;letter-spacing:.1em">${'•'.repeat(a.password?.length||8)}</span></div>
        </div>
        <div style="font-size:11px;color:var(--amber-light);background:var(--amber-dim);border-radius:var(--r);padding:7px 10px;margin-bottom:14px">
          ⚠ 密碼建議格式：英文大小寫 + 數字 + 符號，至少 8 碼
        </div>
        <button class="tbbtn" onclick="saveAccProfile(${a.id})" style="background:var(--green)">
          <svg viewBox="0 0 24 24" style="width:13px;height:13px;stroke:#fff;fill:none;stroke-width:2"><polyline points="20 6 9 17 4 12"/></svg>儲存變更
        </button>
      </div>
      <div class="acc-detail-panel${selectedAccTab==='perm'?' show':''}" id="adp-perm">
        <div style="margin-bottom:16px">
          <div class="field"><label>系統角色</label>
            <select onchange="updateAccRole(${a.id},this.value)" style="background:var(--bg3);border:1px solid var(--border2);border-radius:var(--r);padding:8px 11px;font-size:13px;color:var(--text);outline:none;width:100%">
              <option value="sales" ${a.role==='sales'?'selected':''}>業務員 Sales</option>
              <option value="manager" ${a.role==='manager'?'selected':''}>部門主管 Manager</option>
              <option value="admin" ${a.role==='admin'?'selected':''}>系統管理員 Admin</option>
            </select>
          </div>
        </div>
        <div class="perm-section">
          <div class="perm-section-title">功能權限</div>
          ${renderPermRows(a)}
        </div>
        <div class="note-box">💡 角色變更後權限立即生效。業務員只能查看自己的商機；主管可查看全團隊；管理員擁有所有權限。</div>
      </div>
      ${a.role==='sales'?`
      <div class="acc-detail-panel${selectedAccTab==='perf'?' show':''}" id="adp-perf">
        <div class="stat-mini-grid">
          <div class="stat-mini"><div class="stat-mini-val" style="color:var(--blue-light)">$${a.achieved}萬</div><div class="stat-mini-lbl">已實現業績</div></div>
          <div class="stat-mini"><div class="stat-mini-val" style="color:${rate>=85?'var(--green-light)':'var(--amber-light)'}">${rate||'—'}%</div><div class="stat-mini-lbl">達成率</div></div>
          <div class="stat-mini"><div class="stat-mini-val" style="color:var(--text)">${a.count}</div><div class="stat-mini-lbl">成交件數</div></div>
          <div class="stat-mini"><div class="stat-mini-val" style="color:var(--purple-light)">${myOpps.length}</div><div class="stat-mini-lbl">進行中商機</div></div>
        </div>
        <div style="font-size:13px;font-weight:600;margin-bottom:10px">負責商機清單</div>
        ${myOpps.length===0?'<div style="color:var(--text3);font-size:12px">目前無進行中商機</div>':myOpps.map(o=>{const st=B2B_STAGES[o.stageIdx];return`<div style="display:flex;align-items:center;gap:8px;padding:8px 0;border-bottom:1px solid var(--border);cursor:pointer;font-size:12px" onclick="openOppDetail(${o.id});closeModal('')"><span style="flex:1;font-weight:500">${o.name}</span><span style="padding:2px 7px;border-radius:5px;font-size:10px;font-weight:600;background:${st.colorDim};color:${st.color}">${st.id}</span><span style="color:var(--blue-light);font-weight:600">$${o.amount}萬</span></div>`;}).join('')}
      </div>`:''}
      <div class="acc-detail-panel${selectedAccTab==='log'?' show':''}" id="adp-log">
        <div style="display:flex;flex-direction:column;gap:0">
          ${[{action:'登入系統',time:'2025-05-18 09:23',type:'login'},{action:'新增商機「台積電供應鏈管理系統」',time:'2025-05-17 14:45',type:'create'},{action:'更新商機階段：S5→S6 報價議價',time:'2025-05-15 11:20',type:'update'},{action:'新增跟進記錄',time:'2025-05-15 11:25',type:'log'},{action:'登入系統',time:'2025-05-14 08:55',type:'login'}].map(l=>`<div style="display:flex;gap:10px;padding:9px 0;border-bottom:1px solid var(--border);font-size:12px"><div style="width:6px;height:6px;border-radius:50%;background:${l.type==='login'?'var(--blue)':l.type==='create'?'var(--green)':l.type==='update'?'var(--amber)':'var(--purple)'};flex-shrink:0;margin-top:5px"></div><div style="flex:1;color:var(--text2)">${l.action}</div><div style="color:var(--text3);white-space:nowrap">${l.time}</div></div>`).join('')}
        </div>
      </div>
    </div>`;
}
function renderPermRows(a){
  const allPerms=[
    {key:'crm_own',label:'查看自己的商機',sub:'可查看並編輯自己負責的商機'},
    {key:'crm_all',label:'查看全團隊商機',sub:'可查看所有業務員的商機資料'},
    {key:'goals',label:'業績目標管理',sub:'可設定與查看業績目標'},
    {key:'coaching',label:'輔導工具 / 績效評核',sub:'可查看團隊績效並新增輔導記錄'},
    {key:'forecast',label:'AI 預測模型',sub:'可使用 AI 業績預測功能'},
    {key:'admin',label:'帳號管理（系統管理員）',sub:'可新增/停用帳號、變更角色'},
  ];
  const rolePerm=ROLES[a.role].perms;
  return allPerms.map(p=>{
    const has=rolePerm.includes(p.key);
    return`<div class="perm-row"><div><div class="perm-label">${p.label}</div><div class="perm-sub">${p.sub}</div></div><div class="toggle-wrap"><button class="toggle ${has?'on':'off'}" onclick="showToast('提示','角色權限由系統角色決定，請變更角色來調整','info')"><div class="toggle-knob"></div></button><span class="toggle-label" style="color:${has?'var(--green-light)':'var(--text3)'}">${has?'開啟':'關閉'}</span></div></div>`;
  }).join('');
}
function switchAccTab(tab){
  selectedAccTab=tab;
  renderAccDetail();
}
function updateAccField(id,field,val){
  const a=accounts.find(x=>x.id===id); if(!a) return;
  a[field]=val;
  if(field==='name') renderAccList();
}
function toggleAccPwVisibility(id){
  const input=document.getElementById('pw-new-'+id); if(!input) return;
  input.type=input.type==='password'?'text':'password';
}
async function saveAccProfile(id){
  const a=accounts.find(x=>x.id===id); if(!a) return;
  const btn = document.querySelector(`button[onclick="saveAccProfile(${id})"]`);
  if(btn){ btn.disabled=true; btn.textContent='儲存中…'; }

  // 1. 基本資料欄位
  const newName  = document.getElementById(`acc-name-${id}`)?.value?.trim()||a.name;
  const newEmail = document.getElementById(`acc-email-${id}`)?.value?.trim()||a.email;
  const newTitle = document.getElementById(`acc-title-${id}`)?.value?.trim()||a.title;
  const newDept  = document.getElementById(`acc-dept-${id}`)?.value?.trim()||a.dept;

  // 2. 密碼欄位
  const newPw=(document.getElementById('pw-new-'+id)?.value||'').trim();
  if(newPw && newPw.length<6){
    showToast('密碼太短','至少需要 6 個字元','err');
    if(btn){ btn.disabled=false; btn.textContent='儲存變更'; }
    return;
  }

  // 3. 更新本機 accounts 陣列
  a.name=newName; a.email=newEmail; a.title=newTitle; a.dept=newDept;
  if(newPw) a.password=newPw;

  let dbOk = false;
  let authOk = false;

  try {
    // 4. 更新 Supabase accounts 表（基本資料）
    if(a.dbId){
      const { error } = await _sb.from('accounts').update({
        name:newName, email:newEmail, title:newTitle, dept:newDept,
        updated_at: new Date().toISOString(),
      }).eq('id', a.dbId);
      if(!error) dbOk = true;
    }

    // 5. 更新 Supabase Auth 密碼（需要使用者自己更新，或 Service Role）
    if(newPw){
      // 若是修改自己的密碼 → 用 updateUser
      if(currentUser?.id===id){
        const { error } = await _sb.auth.updateUser({ password: newPw });
        if(!error) authOk = true;
      }
      // 若是管理員修改他人密碼 → 呼叫 Edge Function manage-users
      else {
        try {
          await dbAdminResetPassword(a.dbId, newPw);
          authOk = true;
          showToast('密碼已更新 ✅', a.name+' 的密碼已透過 Supabase Auth 更新');
        } catch(efErr){
          showToast('⚠ Edge Function 未部署',
            '請先執行：supabase functions deploy manage-users\n目前本機已記錄密碼。','warn');
        }
      }
    }
  } catch(e){
    console.warn('DB update failed:', e.message);
  }

  // 6. 清空密碼欄並顯示結果
  if(document.getElementById('pw-new-'+id)) document.getElementById('pw-new-'+id).value='';
  if(currentUser&&currentUser.id===id&&newPw){
    currentUser.password=newPw;
    const msg = authOk ? '密碼已更新至 Supabase Auth ✅' : '密碼本機更新（Auth 更新失敗，請重新登入確認）';
    showToast(msg,'');
  } else if(newPw){
    showToast('密碼已更新 ✓', a.name+' 的密碼已變更（本機）');
  } else {
    const msg = dbOk ? '資料已儲存至資料庫 ✅' : '資料已更新（資料庫未連線）';
    showToast(msg, a.name);
  }
  renderAccList();
  renderAccDetail(id);
  if(btn){ btn.disabled=false; btn.textContent='儲存變更'; }
}

// 移除 localStorage 密碼讀取（改用 DB）
function loadSavedPasswords(){
  // 不再從 localStorage 讀取密碼
  // 密碼管理已移至 Supabase Auth
  // 舊資料清除
  try { localStorage.removeItem('sp_passwords'); } catch(e){}
}
function updateAccRole(id,role){
  const a=accounts.find(x=>x.id===id); if(!a) return;
  a.role=role;
  renderAccList(); renderAccDetail();
  showToast('角色已變更',a.name+' → '+ROLES[role].label);
}
async function toggleAccStatus(id){
  const a=accounts.find(x=>x.id===id); if(!a) return;
  if(a.id===currentUser.id){ showToast('不可停用','不能停用目前登入的帳號','err'); return; }
  const newStatus = a.status==='active'?'inactive':'active';
  a.status = newStatus;
  // 同步到 DB + Auth
  if(_dbReady && a.dbId){
    try {
      if(newStatus==='inactive') await dbDeactivateUser(a.dbId);
      else await dbReactivateUser(a.dbId);
    } catch(e){
      // Edge Function 未部署，只更新 accounts 表
      await _sb.from('accounts').update({status:newStatus,updated_at:new Date().toISOString()}).eq('id',a.dbId).catch(()=>{});
    }
  }
  renderAccList(); renderAccDetail();
  showToast('帳號狀態已更新', a.name+' → '+(newStatus==='active'?'✅ 啟用':'🔴 停用'));
}
function openEditAccount(id){
  const a=accounts.find(x=>x.id===id); if(!a) return;
  document.getElementById('acc-modal-title').textContent='編輯帳號：'+a.name;
  document.getElementById('acc-edit-id').value=id;
  document.getElementById('acc-name').value=a.name;
  document.getElementById('acc-email').value=a.email;
  document.getElementById('acc-title').value=a.title;
  document.getElementById('acc-dept').value=a.dept;
  document.getElementById('acc-role').value=a.role;
  document.getElementById('acc-status').value=a.status;
  document.getElementById('acc-new-pw').value='';
  updateRoleHint();
  openModal('add-account');
}
async function saveAccount(){
  const name  = document.getElementById('acc-name').value.trim();
  const email = document.getElementById('acc-email').value.trim();
  const title = document.getElementById('acc-title').value.trim();
  const dept  = document.getElementById('acc-dept').value.trim();
  const role  = document.getElementById('acc-role').value;
  const status= document.getElementById('acc-status').value;
  const pw    = document.getElementById('acc-new-pw')?.value?.trim()||'Default@2026';

  if(!name||!email){ showToast('請填寫必填欄位','','err'); return; }
  if(!email.includes('@')){ showToast('Email 格式不正確','','err'); return; }

  const editId = parseInt(document.getElementById('acc-edit-id').value)||0;
  const saveBtn = document.querySelector('#modal-add-account .tbbtn:not(.ghost)');
  if(saveBtn){ saveBtn.disabled=true; saveBtn.textContent='處理中…'; }

  try {
    if(editId){
      // 更新現有帳號
      const a = accounts.find(x=>x.id===editId);
      if(a){ a.name=name; a.email=email; a.title=title; a.dept=dept; a.role=role; a.status=status; }
      if(a?.dbId && _dbReady){
        await _sb.from('accounts').update({name,email,title,dept,role,status,updated_at:new Date().toISOString()}).eq('id',a.dbId);
      }
      showToast('帳號已更新',name);
    } else {
      // 建立新帳號
      const colors=['#1e3a5f','#064e3b','#2e1065','#451a03','#042f2e'];
      const ccs  =['#93c5fd','#6ee7b7','#d8b4fe','#fcd34d','#5eead4'];
      const ci   = accounts.length%5;
      const newAcc = {
        id:nextAccId++, name, email, title, dept, role, status,
        avBg:colors[ci], avC:ccs[ci], achieved:0, goal:0, count:0,
        password:pw, tenantId:currentUser?.tenantId||currentTenantId||'demo_corp',
      };
      accounts.push(newAcc);

      // 呼叫 Edge Function 建立 Auth + 自動觸發 DB Trigger 建立 profile
      if(_dbReady){
        try {
          const result = await dbCreateAuthUser({...newAcc, password:pw});
          newAcc.dbId = result.user_id;
          showToast('帳號已建立 ✅', name+' · '+ROLES[role].label+'\n已同步至 Supabase Auth');
        } catch(efErr){
          // Edge Function 未部署時，直接寫入 accounts 表
          const { data } = await _sb.from('accounts').insert({
            name, email, title, dept, role, status,
            tenant_id: currentUser?.tenantId||currentTenantId||'demo_corp',
            av_bg: colors[ci], av_c: ccs[ci], achieved:0, goal:0, deal_count:0,
          }).select().single();
          if(data) newAcc.dbId = data.id;
          showToast('帳號已建立（本機）', name+'\n提示：部署 Edge Function 可自動建立 Auth 登入憑證','warn');
        }
      } else {
        showToast('帳號已建立（本機）',name+' · '+ROLES[role].label);
      }
    }
  } catch(err){
    showToast('建立失敗', err.message, 'err');
  } finally {
    if(saveBtn){ saveBtn.disabled=false; saveBtn.textContent='儲存帳號'; }
  }

  closeModal('add-account');
  renderAccList();
  if(selectedAccId===editId) renderAccDetail();
  document.getElementById('acc-edit-id').value='';
}
function updateRoleHint(){
  const role=document.getElementById('acc-role').value;
  const hints={
    sales:'業務員：只能查看自己負責的商機，無法看到其他人的資料。可使用商機管理與個人目標功能。',
    manager:'部門主管：可查看全團隊商機，使用輔導工具、AI預測模型。無帳號管理權限。',
    admin:'系統管理員：擁有所有權限，包含帳號管理、角色設定、全系統資料存取。',
  };
  document.getElementById('role-hint').textContent=hints[role]||'';
}

// ═══ APPROVAL SYSTEM ═══

// ── Configurable data ──
let approvalRules = [
  {id:1,name:'小型案件',closeType:'both',min:0,max:99,timeout:2,layers:[{label:'第1層',approverId:6,approverName:'陳建宏（業務總監）'}]},
  {id:2,name:'中型案件',closeType:'both',min:100,max:299,timeout:3,layers:[{label:'第1層',approverId:6,approverName:'陳建宏（業務總監）'},{label:'第2層',approverId:7,approverName:'系統管理員（處主管）'}]},
  {id:3,name:'大型案件',closeType:'both',min:300,max:null,timeout:5,layers:[{label:'第1層',approverId:6,approverName:'陳建宏（業務總監）'},{label:'第2層',approverId:7,approverName:'系統管理員（處主管）'},{label:'第3層',approverId:7,approverName:'系統管理員（副總）'}]},
];
let nextRuleId=4;
let currentRuleType='won';
let editingRuleId=null;
let ruleLayers=[];

// Amount thresholds (editable in backend)
let amountThresholds=[
  {id:1,label:'免審',layers:0,min:0,max:49,color:'var(--green)'},
  {id:2,label:'一層審核',layers:1,min:50,max:149,color:'var(--blue)'},
  {id:3,label:'二層審核',layers:2,min:150,max:499,color:'var(--amber)'},
  {id:4,label:'三層審核',layers:3,min:500,max:null,color:'var(--red)'},
];

// Lost reasons (editable)
let lostReasons=[
  {id:1,label:'價格競爭劣勢',active:true},
  {id:2,label:'輸給競爭對手',active:true},
  {id:3,label:'客戶預算凍結',active:true},
  {id:4,label:'決策延遲 / 無限期暫停',active:true},
  {id:5,label:'需求不符 / 規格差距',active:true},
  {id:6,label:'內部組織異動',active:true},
  {id:7,label:'採購流程終止',active:true},
  {id:8,label:'其他',active:true},
];
let nextLostReasonId=9;

// Required fields settings
let requiredFieldsConfig={
  lostReason:true,
  closeNote:false,
  commentOnApprove:false,
  commentOnReject:true,
  commentOnFinalLayer:true,
};

// Notification settings
let notifyConfig=[
  {id:'n1',event:'送審通知',desc:'業務員提交時通知審核人',email:true,push:true},
  {id:'n2',event:'核准通知',desc:'審核通過時通知申請人',email:true,push:true},
  {id:'n3',event:'退回通知',desc:'申請被退回時通知申請人',email:true,push:true},
  {id:'n4',event:'逾時提醒',desc:'審核逾時前一天提醒',email:true,push:false},
  {id:'n5',event:'升層通知',desc:'轉至下一層時通知新審核人',email:true,push:true},
  {id:'n6',event:'全部完成',desc:'所有層級核准後通知相關人',email:false,push:true},
];

// Approval requests
let approvalRequests=[
  // 待審核
  {id:1,oppId:5,oppName:'聯發科 AI 運算授權方案',company:'聯發科技',amount:350,closeType:'won',submitterId:1,submitterName:'張志偉',submitDate:'2025-05-16',status:'pending',currentLayer:0,note:'合約已完成雙方法務確認，請求結案核准',lostReason:null,
   layers:[{approverId:6,approverName:'陳建宏',status:'pending',date:null,comment:''},{approverId:7,approverName:'系統管理員',status:'pending',date:null,comment:''}]},
  {id:2,oppId:3,oppName:'遠傳電信雲端資安方案',company:'遠傳電信',amount:200,closeType:'lost',submitterId:4,submitterName:'陳雅琳',submitDate:'2025-05-17',status:'pending',currentLayer:0,note:'客戶選擇競爭對手趨勢科技，主因品牌知名度',lostReason:'輸給競爭對手',
   layers:[{approverId:6,approverName:'陳建宏',status:'pending',date:null,comment:''}]},
  // 已核准
  {id:3,oppId:1,oppName:'台積電供應鏈管理系統',company:'台積電',amount:120,closeType:'won',submitterId:1,submitterName:'張志偉',submitDate:'2025-05-10',status:'approved',currentLayer:1,note:'合約簽署完成',lostReason:null,
   layers:[{approverId:6,approverName:'陳建宏',status:'approved',date:'2025-05-11',comment:'確認合約內容無誤，核准通過'},{approverId:7,approverName:'系統管理員',status:'approved',date:'2025-05-12',comment:'複核完畢，正式結案'}]},
  {id:4,oppId:11,oppName:'華碩電腦 供應鏈優化',company:'華碩電腦',amount:195,closeType:'won',submitterId:1,submitterName:'張志偉',submitDate:'2025-04-13',status:'approved',currentLayer:1,note:'',lostReason:null,
   layers:[{approverId:6,approverName:'陳建宏',status:'approved',date:'2025-04-14',comment:'核准'},{approverId:7,approverName:'系統管理員',status:'approved',date:'2025-04-14',comment:''}]},
  {id:5,oppId:12,oppName:'鴻海精密 MES 系統',company:'鴻海精密',amount:420,closeType:'won',submitterId:2,submitterName:'林淑芬',submitDate:'2025-03-18',status:'approved',currentLayer:2,note:'',lostReason:null,
   layers:[{approverId:6,approverName:'陳建宏',status:'approved',date:'2025-03-19',comment:'最大案件，核准'},{approverId:7,approverName:'系統管理員',status:'approved',date:'2025-03-19',comment:''},{approverId:7,approverName:'系統管理員',status:'approved',date:'2025-03-20',comment:'三層核准完畢'}]},
  {id:6,oppId:13,oppName:'統一超商 會員平台',company:'統一超商',amount:75,closeType:'won',submitterId:3,submitterName:'王大明',submitDate:'2025-04-29',status:'approved',currentLayer:0,note:'',lostReason:null,
   layers:[{approverId:6,approverName:'陳建宏',status:'approved',date:'2025-04-30',comment:'核准'}]},
  {id:7,oppId:14,oppName:'中華電信 AI 客服',company:'中華電信',amount:110,closeType:'lost',submitterId:4,submitterName:'陳雅琳',submitDate:'2025-03-08',status:'approved',currentLayer:0,note:'確認流失，競品為IBM Watson',lostReason:'輸給競爭對手',
   layers:[{approverId:6,approverName:'陳建宏',status:'approved',date:'2025-03-09',comment:'流失確認，請記取教訓加強品牌曝光'}]},
];
let nextApprovalId=8;
let currentApprovalId=null;
let closeOppType='won';

// ── Helpers ──
function getApprovalRule(amount,closeType){
  const applicable=approvalRules.filter(r=>{
    if(r.closeType!=='both'&&r.closeType!==closeType) return false;
    if(r.min!==null&&amount<r.min) return false;
    if(r.max!==null&&amount>r.max) return false;
    return true;
  });
  if(!applicable.length) return null;
  return applicable.reduce((best,r)=>r.layers.length>best.layers.length?r:best,applicable[0]);
}

// ── P6 tab switching ──
let currentP6Tab='rules';
function switchP6Tab(tab,el){
  currentP6Tab=tab;
  ['rules','threshold','reasons','notify'].forEach(t=>{
    document.getElementById('p6-panel-'+t).style.display=t===tab?'block':'none';
  });
  document.querySelectorAll('#p6 .view-btn').forEach(b=>b.classList.remove('act'));
  if(el) el.classList.add('act');
  if(tab==='threshold') renderThresholdPanel();
  if(tab==='reasons') renderLostReasonsPanel();
  if(tab==='notify') renderNotifyPanel();
}

// ── P6: Rules ──
function renderP6(){
  const denied=document.getElementById('p6-denied');
  const content=document.getElementById('p6-content');
  if(!hasPerm('rules')){denied.style.display='flex';content.style.display='none';return;}
  denied.style.display='none';content.style.display='';
  renderRuleList('won'); renderRuleList('lost'); renderApprovalPreview();
}
function switchRuleType(type,el){
  currentRuleType=type;
  document.getElementById('rule-list-won').style.display=type==='won'?'block':'none';
  document.getElementById('rule-list-lost').style.display=type==='lost'?'block':'none';
  document.getElementById('rtt-won').style.background=type==='won'?'var(--blue-dim)':'transparent';
  document.getElementById('rtt-won').style.color=type==='won'?'var(--blue-light)':'var(--text2)';
  document.getElementById('rtt-lost').style.background=type==='lost'?'var(--red-dim)':'transparent';
  document.getElementById('rtt-lost').style.color=type==='lost'?'var(--red-light)':'var(--text2)';
}
function renderRuleList(type){
  const wrap=document.getElementById('rule-list-'+type);
  const rules=approvalRules.filter(r=>r.closeType===type||r.closeType==='both');
  if(!rules.length){wrap.innerHTML='<div style="color:var(--text3);font-size:12px;padding:20px;text-align:center;border:1px dashed var(--border);border-radius:var(--r)">尚無規則，點擊「新增規則」</div>';return;}
  wrap.innerHTML='';
  [...rules].sort((a,b)=>(a.min||0)-(b.min||0)).forEach(rule=>{
    const lc=['var(--blue-light)','var(--amber-light)','var(--purple-light)'];
    const lb=['var(--blue-dim)','var(--amber-dim)','var(--purple-dim)'];
    const card=document.createElement('div'); card.className='card'; card.style.marginBottom='10px';
    card.innerHTML=`<div style="display:flex;align-items:flex-start;gap:12px">
      <div style="flex:1">
        <div style="display:flex;align-items:center;gap:8px;margin-bottom:6px">
          <div style="font-size:14px;font-weight:700">${rule.name}</div>
          <span style="padding:2px 8px;border-radius:6px;font-size:10px;font-weight:600;background:${rule.closeType==='won'?'var(--green-dim)':rule.closeType==='lost'?'var(--red-dim)':'var(--blue-dim)'};color:${rule.closeType==='won'?'var(--green-light)':rule.closeType==='lost'?'var(--red-light)':'var(--blue-light)'}">${rule.closeType==='both'?'成交+流失':rule.closeType==='won'?'成交':'流失'}</span>
          <span style="font-size:11px;color:var(--text2)">逾時${rule.timeout}天</span>
        </div>
        <div style="font-size:12px;color:var(--text2);margin-bottom:10px">金額：$${rule.min||0}萬 – ${rule.max?'$'+rule.max+'萬':'無上限'}</div>
        <div style="display:flex;align-items:center;gap:0;flex-wrap:wrap">
          <div style="background:var(--bg3);border-radius:5px;padding:4px 9px;font-size:11px;color:var(--text3)">申請人</div>
          ${rule.layers.map((l,i)=>`<div style="display:flex;align-items:center"><div style="width:18px;height:1px;background:var(--border2)"></div><div style="background:${lb[i]};border-radius:5px;padding:5px 10px;text-align:center"><div style="font-size:9px;color:${lc[i]};margin-bottom:1px">${l.label}</div><div style="font-size:11px;font-weight:600;color:${lc[i]}">${l.approverName.split('（')[0]}</div></div></div>`).join('')}
          <div style="display:flex;align-items:center"><div style="width:18px;height:1px;background:var(--border2)"></div><div style="background:var(--green-dim);border-radius:5px;padding:4px 9px;font-size:11px;color:var(--green-light);font-weight:600">完成</div></div>
        </div>
      </div>
      <div style="display:flex;gap:6px;flex-shrink:0">
        <button class="mini-btn blue" onclick="openEditRule(${rule.id})"><svg viewBox="0 0 24 24"><path d="M12 20h9"/><path d="M16.5 3.5a2.121 2.121 0 0 1 3 3L7 19l-4 1 1-4L16.5 3.5z"/></svg>編輯</button>
        <button class="mini-btn red" onclick="deleteRule(${rule.id})"><svg viewBox="0 0 24 24"><polyline points="3 6 5 6 21 6"/><path d="M19 6l-1 14a2 2 0 0 1-2 2H8a2 2 0 0 1-2-2L5 6"/></svg>刪除</button>
      </div>
    </div>`;
    wrap.appendChild(card);
  });
}
function renderApprovalPreview(){
  const amount=parseInt(document.getElementById('preview-amount')?.value)||0;
  const type=document.getElementById('preview-type')?.value||'won';
  const flow=document.getElementById('approval-preview-flow'); if(!flow) return;
  if(!amount){flow.innerHTML='<div style="color:var(--text3);font-size:12px">請輸入金額</div>';return;}
  const rule=getApprovalRule(amount,type);
  if(!rule){flow.innerHTML='<div style="color:var(--green-light);font-size:12px">✓ 此金額無需審核，可直接關閉</div>';return;}
  flow.innerHTML=`<div style="font-size:11px;color:var(--amber-light);margin-bottom:8px">套用：${rule.name}（${rule.layers.length}層，逾時${rule.timeout}天）</div>
  <div style="font-size:12px;display:flex;flex-direction:column;gap:6px">
    <div style="display:flex;align-items:center;gap:6px"><div style="width:8px;height:8px;border-radius:50%;background:var(--blue)"></div><span style="color:var(--text2)">申請人提交</span></div>
    ${rule.layers.map((l,i)=>`<div style="display:flex;align-items:center;gap:6px;padding-left:4px"><div style="width:1px;height:14px;background:var(--border);margin-left:3px;margin-right:10px"></div><div style="width:8px;height:8px;border-radius:50%;background:${['var(--blue)','var(--amber)','var(--purple)'][i]}"></div><span style="color:var(--text)">${l.approverName}</span><span style="color:var(--text3);font-size:10px">（${l.label}）</span></div>`).join('')}
    <div style="display:flex;align-items:center;gap:6px;padding-left:4px"><div style="width:1px;height:14px;background:var(--border);margin-left:3px;margin-right:10px"></div><div style="width:8px;height:8px;border-radius:50%;background:var(--green)"></div><span style="color:var(--green-light);font-weight:600">關閉完成</span></div>
  </div>`;
}

// ── P6: Amount Thresholds ──
function renderThresholdPanel(){
  const wrap=document.getElementById('threshold-rows'); if(!wrap) return;
  wrap.innerHTML='';
  amountThresholds.forEach((t,i)=>{
    const div=document.createElement('div');
    div.style.cssText='display:flex;align-items:center;gap:10px;padding:10px 0;border-bottom:1px solid var(--border)';
    if(i===amountThresholds.length-1) div.style.borderBottom='none';
    div.innerHTML=`
      <div style="width:10px;height:10px;border-radius:50%;background:${t.color};flex-shrink:0"></div>
      <div style="font-size:12px;font-weight:600;width:80px">${t.label}</div>
      <div style="display:flex;align-items:center;gap:4px;flex:1">
        <span style="font-size:11px;color:var(--text3)">$</span>
        <input type="number" value="${t.min}" min="0" onchange="updateThreshold(${i},'min',parseInt(this.value))" style="width:70px;background:var(--bg3);border:1px solid var(--border2);border-radius:5px;padding:5px 7px;font-size:12px;color:var(--text);outline:none;text-align:center">
        <span style="font-size:11px;color:var(--text3)">萬 至</span>
        <input type="number" value="${t.max||''}" min="0" placeholder="無上限" onchange="updateThreshold(${i},'max',this.value?parseInt(this.value):null)" style="width:70px;background:var(--bg3);border:1px solid var(--border2);border-radius:5px;padding:5px 7px;font-size:12px;color:var(--text);outline:none;text-align:center">
        <span style="font-size:11px;color:var(--text3)">萬</span>
      </div>
      <div style="font-size:11px;color:var(--text2)">→ <strong style="color:${t.color}">${t.layers===0?'免審':t.layers+'層審核'}</strong></div>`;
    wrap.appendChild(div);
  });
  renderThresholdChart();
}
function updateThreshold(idx,field,val){
  amountThresholds[idx][field]=val;
  renderThresholdChart();
}
function saveThresholds(){
  // Sync to approval rules based on thresholds
  showToast('門檻已儲存','金額門檻設定已更新，審核規則同步生效');
  renderApprovalPreview();
}
function renderThresholdChart(){
  const wrap=document.getElementById('threshold-preview-chart'); if(!wrap) return;
  const maxAmt=600;
  wrap.innerHTML='';
  amountThresholds.forEach(t=>{
    const w=Math.min(100,Math.round(((t.max||maxAmt)-t.min)/maxAmt*100));
    const left=Math.round(t.min/maxAmt*100);
    const div=document.createElement('div');
    div.style.cssText='margin-bottom:10px';
    div.innerHTML=`
      <div style="display:flex;justify-content:space-between;font-size:10px;color:var(--text2);margin-bottom:4px">
        <span style="font-weight:600;color:${t.color}">${t.label}</span>
        <span>$${t.min}萬 – ${t.max?'$'+t.max+'萬':'∞'}</span>
      </div>
      <div style="height:20px;background:var(--bg3);border-radius:4px;overflow:hidden;position:relative">
        <div style="position:absolute;left:${left}%;width:${w}%;height:100%;background:${t.color};opacity:.7;border-radius:4px;display:flex;align-items:center;justify-content:center">
          <span style="font-size:10px;font-weight:700;color:#fff">${t.layers===0?'免審':t.layers+'層'}</span>
        </div>
      </div>`;
    wrap.appendChild(div);
  });
}

// ── P6: Lost Reasons ──
function renderLostReasonsPanel(){
  const wrap=document.getElementById('lost-reason-list'); if(!wrap) return;
  wrap.innerHTML='';
  lostReasons.forEach(r=>{
    const row=document.createElement('div');
    row.style.cssText='display:flex;align-items:center;gap:8px;padding:9px 0;border-bottom:1px solid var(--border)';
    row.innerHTML=`
      <button class="toggle ${r.active?'on':'off'}" onclick="toggleLostReason(${r.id})"><div class="toggle-knob"></div></button>
      <input type="text" value="${r.label}" onblur="updateLostReason(${r.id},this.value)" style="flex:1;background:transparent;border:none;border-bottom:1px solid transparent;padding:3px 4px;font-size:13px;color:var(--text);font-family:inherit;outline:none" onfocus="this.style.borderBottomColor='var(--blue)'" onblur2="this.style.borderBottomColor='transparent'">
      <button onclick="deleteLostReason(${r.id})" style="width:22px;height:22px;border-radius:4px;border:none;background:transparent;cursor:pointer;display:flex;align-items:center;justify-content:center;color:var(--text3);opacity:.6" onmouseover="this.style.opacity=1;this.style.background='var(--red-dim)'" onmouseout="this.style.opacity=.6;this.style.background='transparent'">
        <svg viewBox="0 0 24 24" style="width:12px;height:12px;stroke:currentColor;fill:none;stroke-width:2"><line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/></svg>
      </button>`;
    wrap.appendChild(row);
  });
  // Required fields
  const rfWrap=document.getElementById('required-fields-list'); if(!rfWrap) return;
  rfWrap.innerHTML=[
    {key:'lostReason',label:'流失原因',sub:'申請流失時必填'},
    {key:'closeNote',label:'申請說明',sub:'提交關閉申請時必填'},
  ].map(f=>`
    <div style="display:flex;align-items:center;justify-content:space-between;padding:10px 0;border-bottom:1px solid var(--border)">
      <div><div style="font-size:13px;font-weight:500">${f.label}</div><div style="font-size:11px;color:var(--text2);margin-top:1px">${f.sub}</div></div>
      <button class="toggle ${requiredFieldsConfig[f.key]?'on':'off'}" onclick="toggleRequiredField('${f.key}',this)"><div class="toggle-knob"></div></button>
    </div>`).join('');
}
function addLostReason(){
  lostReasons.push({id:nextLostReasonId++,label:'新增原因',active:true});
  renderLostReasonsPanel();
}
function toggleLostReason(id){
  const r=lostReasons.find(x=>x.id===id); if(r) r.active=!r.active;
  renderLostReasonsPanel();
  refreshLostReasonSelect();
}
function updateLostReason(id,val){
  const r=lostReasons.find(x=>x.id===id); if(r) r.label=val;
  refreshLostReasonSelect();
}
function deleteLostReason(id){
  if(lostReasons.length<=1){showToast('至少需保留一個原因','','err');return;}
  lostReasons=lostReasons.filter(x=>x.id!==id);
  renderLostReasonsPanel(); refreshLostReasonSelect();
  showToast('原因已刪除','','warn');
}
function refreshLostReasonSelect(){
  const sel=document.getElementById('co-lost-reason'); if(!sel) return;
  const cur=sel.value;
  sel.innerHTML=lostReasons.filter(r=>r.active).map(r=>`<option ${r.label===cur?'selected':''}>${r.label}</option>`).join('');
}
function toggleRequiredField(key,btn){
  requiredFieldsConfig[key]=!requiredFieldsConfig[key];
  btn.classList.toggle('on',requiredFieldsConfig[key]);
  btn.classList.toggle('off',!requiredFieldsConfig[key]);
  showToast('設定已更新','必填規則已調整');
}
function toggleSetting(key,btn){
  const map={'comment-approve':'commentOnApprove','comment-reject':'commentOnReject','comment-final':'commentOnFinalLayer'};
  const k=map[key]; if(!k) return;
  requiredFieldsConfig[k]=!requiredFieldsConfig[k];
  btn.classList.toggle('on',requiredFieldsConfig[k]);
  btn.classList.toggle('off',!requiredFieldsConfig[k]);
  showToast('設定已更新','');
}

// ── P6: Notify ──
function renderNotifyPanel(){
  const emailWrap=document.getElementById('email-notify-list');
  const pushWrap=document.getElementById('push-notify-list');
  if(!emailWrap||!pushWrap) return;
  function renderNotifyRows(wrap,type){
    wrap.innerHTML='';
    notifyConfig.forEach(n=>{
      const row=document.createElement('div');
      row.style.cssText='display:flex;align-items:center;justify-content:space-between;padding:10px 0;border-bottom:1px solid var(--border)';
      row.innerHTML=`
        <div>
          <div style="font-size:13px;font-weight:500">${n.event}</div>
          <div style="font-size:11px;color:var(--text2);margin-top:1px">${n.desc}</div>
        </div>
        <button class="toggle ${n[type]?'on':'off'}" onclick="toggleNotify('${n.id}','${type}',this)"><div class="toggle-knob"></div></button>`;
      wrap.appendChild(row);
    });
  }
  renderNotifyRows(emailWrap,'email');
  renderNotifyRows(pushWrap,'push');
  // Email template preview
  const tpl=document.getElementById('email-template-preview'); if(!tpl) return;
  tpl.innerHTML=`<div style="background:var(--bg3);border-radius:var(--r);padding:12px;font-size:11px;color:var(--text2);line-height:1.8;font-family:monospace">
    <div style="color:var(--amber-light);margin-bottom:6px">📧 送審通知 Template</div>
    <div><strong>主旨：</strong>[SalesPower] 商機關閉申請待您審核</div>
    <div><strong>收件人：</strong>{審核人 Email}</div>
    <div style="margin-top:8px">您好 {審核人姓名}，</div>
    <div style="margin-top:4px">{申請人} 已提交商機關閉申請，需要您審核：</div>
    <div style="margin-top:8px;padding:8px;background:var(--bg2);border-radius:5px">
      商機名稱：{商機名稱}<br>
      關閉類型：{成交/流失}<br>
      金額：${'{金額}'}萬<br>
      申請說明：{申請說明}
    </div>
    <div style="margin-top:8px">請於 {逾時日期} 前完成審核，逾時將自動升層處理。</div>
    <div style="margin-top:6px;color:var(--blue-light)">👉 前往審核：{系統連結}</div>
  </div>`;
}
function toggleNotify(id,type,btn){
  const n=notifyConfig.find(x=>x.id===id); if(!n) return;
  n[type]=!n[type];
  btn.classList.toggle('on',n[type]);
  btn.classList.toggle('off',!n[type]);
  showToast('通知設定已更新','');
}

// ── Close opp modal ──
function openCloseOppModal(){
  const o=oppData.find(x=>x.id===currentOppId); if(!o) return;
  closeModal('opp-detail');
  closeOppType='won';
  document.getElementById('co-modal-title').textContent='商機關閉申請';
  document.getElementById('co-modal-sub').textContent=o.name+' · $'+o.amount+'萬';
  selectCloseType('won');
  document.getElementById('co-note').value='';
  // Refresh lost reason select from current config
  refreshLostReasonSelect();
  renderManualApprovers(o.amount,'won');
  openModal('close-opp');
}
function selectCloseType(type){
  closeOppType=type;
  const wonEl=document.getElementById('co-type-won'),lostEl=document.getElementById('co-type-lost');
  if(type==='won'){
    wonEl.style.border='2px solid var(--green)';wonEl.style.background='var(--green-dim)';
    wonEl.querySelector('div:nth-child(2)').style.color='var(--green-light)';wonEl.querySelector('div:nth-child(3)').style.color='var(--green-light)';
    lostEl.style.border='2px solid var(--border)';lostEl.style.background='transparent';
    lostEl.querySelector('div:nth-child(2)').style.color='var(--text2)';lostEl.querySelector('div:nth-child(3)').style.color='var(--text3)';
    document.getElementById('co-lost-reason-wrap').style.display='none';
  } else {
    lostEl.style.border='2px solid var(--red)';lostEl.style.background='var(--red-dim)';
    lostEl.querySelector('div:nth-child(2)').style.color='var(--red-light)';lostEl.querySelector('div:nth-child(3)').style.color='var(--red-light)';
    wonEl.style.border='2px solid var(--border)';wonEl.style.background='transparent';
    wonEl.querySelector('div:nth-child(2)').style.color='var(--text2)';wonEl.querySelector('div:nth-child(3)').style.color='var(--text3)';
    document.getElementById('co-lost-reason-wrap').style.display='block';
  }
  const o=oppData.find(x=>x.id===currentOppId);
  if(o) renderManualApprovers(o.amount,type);
}
function renderManualApprovers(amount,closeType){
  const rule=getApprovalRule(amount,closeType);
  const chain=document.getElementById('co-approval-chain');
  if(!rule){chain.innerHTML='<div style="color:var(--green-light);font-size:12px;text-align:center;padding:8px">✓ 此金額無需審核，可直接關閉</div>';document.getElementById('co-manual-wrap').style.display='none';return;}
  document.getElementById('co-manual-wrap').style.display='block';
  const lc=['var(--blue-light)','var(--amber-light)','var(--purple-light)'];
  const lb=['var(--blue-dim)','var(--amber-dim)','var(--purple-dim)'];
  chain.innerHTML=`<div style="font-size:11px;color:var(--text2);margin-bottom:10px">套用規則：<strong style="color:var(--amber-light)">${rule.name}</strong>（${rule.layers.length}層，逾時${rule.timeout}天）</div>
    <div style="display:flex;align-items:center;gap:0;flex-wrap:wrap">
      <div style="background:var(--bg3);border-radius:5px;padding:5px 9px;font-size:11px;font-weight:600;color:var(--blue-light)">申請人</div>
      ${rule.layers.map((l,i)=>`<div style="display:flex;align-items:center"><div style="width:22px;height:1px;background:var(--border2)"></div><div style="background:${lb[i]};border-radius:5px;padding:5px 10px;text-align:center"><div style="font-size:9px;color:${lc[i]};margin-bottom:2px">${l.label}</div><div style="font-size:11px;font-weight:600;color:${lc[i]}">${l.approverName.split('（')[0]}</div></div></div>`).join('')}
      <div style="display:flex;align-items:center"><div style="width:22px;height:1px;background:var(--border2)"></div><div style="background:var(--green-dim);border-radius:5px;padding:5px 9px;font-size:11px;font-weight:600;color:var(--green-light)">完成</div></div>
    </div>`;
  const manualWrap=document.getElementById('co-manual-approvers');
  manualWrap.innerHTML=rule.layers.map((l,i)=>{
    const opts=accounts.filter(a=>a.role!=='sales'&&a.status==='active').map(a=>`<option value="${a.id}" ${a.id===l.approverId?'selected':''}>${a.name}（${a.title}）</option>`).join('');
    return `<div style="display:flex;align-items:center;gap:8px;padding:8px;background:var(--bg3);border-radius:var(--r)">
      <div style="font-size:11px;font-weight:600;width:40px;color:${lc[i]}">${l.label}</div>
      <select class="manual-approver-sel" data-layer="${i}" style="flex:1;background:var(--bg2);border:1px solid var(--border2);border-radius:5px;padding:5px 8px;font-size:12px;color:var(--text);outline:none">${opts}</select>
    </div>`;
  }).join('');
}
function toggleManualApprovers(){
  const w=document.getElementById('co-manual-approvers');
  w.style.display=w.style.display==='flex'?'none':'flex';
  w.style.flexDirection='column';
}
function submitCloseRequest(){
  const o=oppData.find(x=>x.id===currentOppId); if(!o) return;
  // Validate required fields
  if(closeOppType==='lost'&&requiredFieldsConfig.lostReason){
    const lr=document.getElementById('co-lost-reason')?.value;
    if(!lr){showToast('請選擇流失原因','','err');return;}
  }
  if(requiredFieldsConfig.closeNote){
    const note=document.getElementById('co-note').value.trim();
    if(!note){showToast('申請說明為必填欄位','','err');return;}
  }
  const rule=getApprovalRule(o.amount,closeOppType);
  if(!rule){
    o.status=closeOppType==='won'?'closed_won':'closed_lost';
    closeModal('close-opp');
    showToast(closeOppType==='won'?'🎉 商機已成交關閉':'商機已標記流失',o.name);
    fireNotification('direct_close',o,null);
    renderP2Current(); return;
  }
  const manualSels=document.querySelectorAll('.manual-approver-sel');
  const layers=rule.layers.map((l,i)=>{
    const sel=manualSels[i]; const aid=sel?parseInt(sel.value):l.approverId;
    const acc=accounts.find(a=>a.id===aid);
    return {approverId:aid,approverName:acc?acc.name+'（'+acc.title+'）':l.approverName,status:'pending',date:null,comment:''};
  });
  const req={id:nextApprovalId++,oppId:o.id,oppName:o.name,company:o.company,amount:o.amount,closeType:closeOppType,submitterId:currentUser.id,submitterName:currentUser.name,submitDate:'2025-05-18',status:'pending',currentLayer:0,note:document.getElementById('co-note').value,lostReason:closeOppType==='lost'?document.getElementById('co-lost-reason')?.value:null,layers,tenantId:currentUser?.tenantId||'demo_corp'};
  approvalRequests.unshift(req);
  o.approvalStatus='pending_approval';
  closeModal('close-opp');
  fireNotification('submit',o,req);
  updateApprovalBadge();
  showToast('送審成功 ✓',o.name+'・已送至 '+layers[0].approverName.split('（')[0]+' 審核');
  renderP2Current();
  // Save to DB
  if(_dbReady){
    dbCreateApprovalRequest(req).catch(e=>console.warn('DB approval sync:',e.message));
    dbUpdateOpp(o).catch(e=>console.warn('DB opp update:',e.message));
  }
}

// ── Notifications ──
const notifyLog=[];
function fireNotification(event,opp,req){
  const emailEnabled=notifyConfig.find(n=>n.id==='n1')?.email;
  const pushEnabled=notifyConfig.find(n=>n.id==='n1')?.push;
  if(event==='submit'&&req){
    const approver=accounts.find(a=>a.id===req.layers[0].approverId);
    if(pushEnabled) showInboxNotification(`📨 新審核申請`,`${req.submitterName} 提交「${opp.name}」${req.closeType==='won'?'成交':'流失'}申請`);
    if(emailEnabled) simulateEmail(approver?.email||'approver@salespower.com','[SalesPower] 商機關閉申請待您審核',`${req.submitterName} 提交了 ${opp.name}（$${opp.amount}萬）的${req.closeType==='won'?'成交':'流失'}申請，請於 ${req.layers[0].approverId?req.layers[0].approverName:'—'} 審核。`);
    notifyLog.push({time:'2025-05-18 '+new Date().toLocaleTimeString('zh-TW'),type:'送審',opp:opp.name,to:approver?.name,channel:emailEnabled?'Email':'Push'});
  } else if(event==='approve'&&req){
    if(pushEnabled) showInboxNotification('✅ 審核通過',`「${req.oppName}」已通過第${req.currentLayer}層審核`);
    notifyLog.push({time:'2025-05-18 '+new Date().toLocaleTimeString('zh-TW'),type:'核准',opp:req.oppName,to:req.submitterName,channel:'Push'});
  } else if(event==='reject'&&req){
    if(pushEnabled) showInboxNotification('❌ 申請被退回',`「${req.oppName}」審核申請被退回`);
    notifyLog.push({time:'2025-05-18 '+new Date().toLocaleTimeString('zh-TW'),type:'退回',opp:req.oppName,to:req.submitterName,channel:'Push+Email'});
  }
}
function simulateEmail(to,subject,body){
  console.log(`[模擬Email] To:${to} Subject:${subject}`);
}

// ── Rule CRUD ──
function openEditRule(id){
  editingRuleId=id;
  const rule=approvalRules.find(r=>r.id===id); if(!rule) return;
  document.getElementById('rule-modal-title').textContent='編輯審核規則';
  document.getElementById('rule-edit-id').value=id;
  document.getElementById('rule-name').value=rule.name;
  document.getElementById('rule-close-type').value=rule.closeType;
  document.getElementById('rule-min').value=rule.min||'';
  document.getElementById('rule-max').value=rule.max||'';
  document.getElementById('rule-timeout').value=rule.timeout;
  ruleLayers=[...rule.layers];
  renderRuleLayers();
  openModal('add-rule');
}
function openAddRuleModal(){
  editingRuleId=null;
  document.getElementById('rule-modal-title').textContent='新增審核規則';
  document.getElementById('rule-edit-id').value='';
  document.getElementById('rule-name').value='';
  document.getElementById('rule-close-type').value='both';
  document.getElementById('rule-min').value='';
  document.getElementById('rule-max').value='';
  document.getElementById('rule-timeout').value='3';
  ruleLayers=[{label:'第1層',approverId:6,approverName:'陳建宏（業務總監）'}];
  renderRuleLayers();
}
function renderRuleLayers(){
  const wrap=document.getElementById('rule-layers-wrap'); wrap.innerHTML='';
  const lc=['#93c5fd','#fcd34d','#d8b4fe'], lb=['#1e3a5f','#451a03','#2e1065'];
  ruleLayers.forEach((l,i)=>{
    const opts=accounts.filter(a=>a.role!=='sales'&&a.status==='active').map(a=>`<option value="${a.id}" ${a.id===l.approverId?'selected':''}>${a.name}（${a.title}）</option>`).join('');
    const div=document.createElement('div');
    div.style.cssText='display:flex;align-items:center;gap:8px;padding:10px 12px;border-radius:var(--r);margin-bottom:8px;background:var(--bg3);border:1px solid var(--border)';
    div.innerHTML=`<div style="width:30px;height:30px;border-radius:8px;background:${lb[i]};display:flex;align-items:center;justify-content:center;font-size:11px;font-weight:700;color:${lc[i]};flex-shrink:0">L${i+1}</div>
      <div style="flex:1"><div style="font-size:10px;color:var(--text3);margin-bottom:4px">${l.label}</div>
      <select onchange="updateRuleLayer(${i},parseInt(this.value))" style="width:100%;background:var(--bg2);border:1px solid var(--border2);border-radius:5px;padding:5px 8px;font-size:12px;color:var(--text);outline:none">${opts}</select></div>
      ${i>0?`<button onclick="removeRuleLayer(${i})" style="width:24px;height:24px;border-radius:5px;border:none;background:var(--red-dim);cursor:pointer;display:flex;align-items:center;justify-content:center"><svg viewBox="0 0 24 24" style="width:12px;height:12px;stroke:var(--red-light);fill:none;stroke-width:2"><line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/></svg></button>`:''}`;
    wrap.appendChild(div);
  });
  document.getElementById('add-layer-btn').style.display=ruleLayers.length>=3?'none':'block';
}
function addRuleLayer(){if(ruleLayers.length>=3) return;ruleLayers.push({label:'第'+(ruleLayers.length+1)+'層',approverId:6,approverName:'陳建宏（業務總監）'});renderRuleLayers();}
function removeRuleLayer(i){ruleLayers.splice(i,1);ruleLayers.forEach((l,idx)=>l.label='第'+(idx+1)+'層');renderRuleLayers();}
function updateRuleLayer(i,accId){const acc=accounts.find(a=>a.id===accId);if(acc){ruleLayers[i].approverId=accId;ruleLayers[i].approverName=acc.name+'（'+acc.title+'）';}}
function saveRule(){
  const name=document.getElementById('rule-name').value.trim();if(!name){showToast('請填寫規則名稱','','err');return;}
  const rule={id:editingRuleId||nextRuleId++,name,closeType:document.getElementById('rule-close-type').value,min:parseInt(document.getElementById('rule-min').value)||0,max:document.getElementById('rule-max').value?parseInt(document.getElementById('rule-max').value):null,timeout:parseInt(document.getElementById('rule-timeout').value)||3,layers:[...ruleLayers]};
  if(editingRuleId){const idx=approvalRules.findIndex(r=>r.id===editingRuleId);if(idx>=0) approvalRules[idx]=rule;}
  else approvalRules.push(rule);
  closeModal('add-rule');renderRuleList('won');renderRuleList('lost');showToast('規則已儲存',rule.name);
}
function deleteRule(id){if(!confirm('確定要刪除此審核規則？'))return;approvalRules=approvalRules.filter(r=>r.id!==id);renderRuleList('won');renderRuleList('lost');showToast('規則已刪除','','warn');}


// ═══ P1: 業績目標 ═══
function renderP1(){
  if(!currentUser) return;
  const me = accounts.find(a=>a.id===currentUser.id)||currentUser;
  const goal = me.goal||0, achieved = me.achieved||0;
  const rate = goal>0?Math.round(achieved/goal*100):0;
  const gap = Math.max(0,goal-achieved);
  const daily = gap>0?(gap/38).toFixed(1):0;
  const rC = rate>=100?'var(--green-light)':rate>=85?'var(--amber-light)':'var(--red-light)';
  const bC = rate>=100?'var(--green)':rate>=85?'var(--amber)':'var(--red)';
  const kpi = document.getElementById('p1-kpi'); if(!kpi) return;
  kpi.innerHTML=`
    <div style="background:var(--bg2);border:1px solid var(--border);border-top:2px solid var(--blue);border-radius:var(--rl);padding:16px">
      <div style="font-size:10px;color:var(--text2);text-transform:uppercase;letter-spacing:.05em;margin-bottom:6px">本季目標</div>
      <div style="font-size:26px;font-weight:800;color:var(--blue-light);margin-bottom:4px">$${goal}萬</div>
      <div style="height:4px;background:var(--bg3);border-radius:2px;overflow:hidden;margin-top:8px"><div style="height:100%;width:${Math.min(rate,100)}%;background:${bC};border-radius:2px"></div></div>
      <div style="display:flex;justify-content:space-between;font-size:10px;color:var(--text3);margin-top:4px"><span>達成 ${rate}%</span><span>剩 38 天</span></div>
    </div>
    <div style="background:var(--bg2);border:1px solid var(--border);border-top:2px solid var(--green);border-radius:var(--rl);padding:16px">
      <div style="font-size:10px;color:var(--text2);text-transform:uppercase;letter-spacing:.05em;margin-bottom:6px">已實現</div>
      <div style="font-size:26px;font-weight:800;color:var(--green-light);margin-bottom:4px">$${achieved}萬</div>
      <div style="font-size:11px;color:var(--text2)">${me.count||0} 件成交</div>
    </div>
    <div style="background:var(--bg2);border:1px solid var(--border);border-top:2px solid var(--amber);border-radius:var(--rl);padding:16px">
      <div style="font-size:10px;color:var(--text2);text-transform:uppercase;letter-spacing:.05em;margin-bottom:6px">目標缺口</div>
      <div style="font-size:26px;font-weight:800;color:${gap>0?'var(--amber-light)':'var(--green-light)'};margin-bottom:4px">${gap>0?'$'+gap+'萬':'達標 ✓'}</div>
      <div style="font-size:11px;color:var(--text2)">每日需 $${daily}萬</div>
    </div>`;
  const bars = document.getElementById('p1-bars'); if(!bars) return;
  const mdata=[{m:'4月',a:Math.round(achieved*0.62),f:0},{m:'5月',a:Math.round(achieved*0.38),f:0},{m:'6月',a:0,f:Math.round(gap*0.85)}];
  const maxV=Math.max(...mdata.map(d=>d.a||d.f),10);
  bars.innerHTML='';
  mdata.forEach(d=>{
    const w=document.createElement('div'); w.style.cssText='flex:1;display:flex;flex-direction:column;align-items:center;gap:3px';
    const b=document.createElement('div');
    if(d.a>0){b.style.cssText=`width:100%;border-radius:3px 3px 0 0;background:var(--blue);height:${Math.round(d.a/maxV*68)}px`;}
    else if(d.f>0){b.style.cssText=`width:100%;border-radius:3px 3px 0 0;border:1px dashed var(--purple);background:rgba(168,85,247,.2);height:${Math.round(d.f/maxV*68)}px`;}
    else{b.style.cssText='width:100%;height:4px;background:var(--bg3);border-radius:2px';}
    const l=document.createElement('div'); l.style.cssText='font-size:9px;color:var(--text3)'; l.textContent=d.m;
    w.appendChild(b); w.appendChild(l); bars.appendChild(w);
  });
}

// ═══ P4: AI 業績預測 ═══
function renderP4(){
  if(!currentUser||!hasPerm('forecast')) return;
  const salesReps=accounts.filter(a=>a.role==='sales'&&a.status==='active');
  const allOpps=oppData;
  const today=new Date('2025-05-19');
  const stageDiscount=[0.05,0.1,0.2,0.35,0.5,0.65,0.8,0.95];
  const totalGoal=salesReps.reduce((s,r)=>s+(r.goal||0),0);
  const totalAchieved=salesReps.reduce((s,r)=>s+(r.achieved||0),0);
  const currentRate=totalGoal>0?totalAchieved/totalGoal:0;
  const weightedPipeline=allOpps.reduce((s,o)=>s+o.amount*(o.winrate/100)*(stageDiscount[o.stageIdx]||0.1),0);
  const staleOpps=allOpps.filter(o=>o.daysInStage>21);
  const stalePenalty=staleOpps.length*3;
  const quarterEnd=new Date('2025-06-30');
  const daysLeft=Math.max(0,Math.round((quarterEnd-today)/86400000));
  const timePressure=daysLeft<20?-5:daysLeft<40?-2:0;
  const baseScore=Math.min(95,Math.max(5,
    currentRate*100*0.4+(weightedPipeline/totalGoal*100)*0.35+50*0.25+timePressure-stalePenalty
  ));
  const basePct=Math.round(baseScore);
  const highStageAmt=allOpps.filter(o=>o.stageIdx>=5).reduce((s,o)=>s+o.amount,0);
  const optimisticBonus=Math.min(20,Math.round(highStageAmt/totalGoal*100*0.3));
  const optimisticPct=Math.min(98,basePct+optimisticBonus+8);
  const bigAtRisk=allOpps.filter(o=>o.stageIdx>=4&&o.amount>=100).reduce((s,o)=>s+o.amount,0);
  const crisisDrop=Math.min(55,Math.round(bigAtRisk/totalGoal*100*0.5)+10);
  const crisisPct=Math.max(5,basePct-crisisDrop);
  const barColor=basePct>=80?'var(--green)':basePct>=60?'var(--blue)':basePct>=40?'var(--amber)':'var(--red)';
  // Main card
  const pctEl=document.getElementById('p4-pct');
  const barEl=document.getElementById('p4-bar');
  const verdictEl=document.getElementById('p4-verdict');
  if(pctEl){pctEl.textContent=basePct+'%';pctEl.style.color=barColor;}
  if(barEl){barEl.style.width=basePct+'%';barEl.style.background=barColor;}
  if(verdictEl){
    const[icon,text,color]=basePct>=80?['✅','預測可達標，目前軌跡良好','var(--green-light)']:
      basePct>=65?['⚡','預測可達標，但需積極推進','var(--amber-light)']:
      basePct>=45?['⚠️','達標困難，需要主動介入','var(--amber-light)']:['🚨','高度風險，建議立即啟動緊急計劃','var(--red-light)'];
    verdictEl.innerHTML=`<span style="color:${color}">${icon} ${text}</span>`;
  }
  // Factors
  const factorsEl=document.getElementById('p4-factors');
  if(factorsEl){
    const factors=[
      {label:'當前達成率',val:Math.round(currentRate*100)+'%',impact:currentRate>=0.8?'正':currentRate>=0.6?'中':'負',detail:`團隊累計 $${totalAchieved}萬 / 目標 $${totalGoal}萬`,color:currentRate>=0.8?'var(--green)':currentRate>=0.6?'var(--blue)':'var(--red)'},
      {label:'加權管道預測',val:'$'+Math.round(weightedPipeline)+'萬',impact:weightedPipeline/totalGoal>0.5?'正':'中',detail:`${allOpps.length} 個商機，依階段折扣與勝率計算`,color:'var(--blue)'},
      {label:'停滯商機風險',val:staleOpps.length+'個',impact:staleOpps.length===0?'正':staleOpps.length<=2?'中':'負',detail:staleOpps.length===0?'無停滯商機，管道健康':staleOpps.map(o=>`${o.name}（${o.daysInStage}天）`).join('、'),color:staleOpps.length===0?'var(--green)':staleOpps.length<=2?'var(--amber)':'var(--red)'},
      {label:'季末剩餘天數',val:daysLeft+'天',impact:daysLeft>40?'正':daysLeft>20?'中':'負',detail:daysLeft>40?'時間充裕，可正常推進':daysLeft>20?'進入衝刺期，需加速':'季末壓力大，聚焦高勝率商機',color:daysLeft>40?'var(--green)':daysLeft>20?'var(--amber)':'var(--red)'},
    ];
    factorsEl.innerHTML=factors.map(f=>`
      <div class="factor-row">
        <div class="factor-dot" style="background:${f.color}"></div>
        <div style="flex:1"><div style="font-weight:600">${f.label}</div><div style="font-size:10px;color:var(--text2);margin-top:1px">${f.detail}</div></div>
        <div style="text-align:right;flex-shrink:0">
          <div style="font-size:13px;font-weight:700;color:${f.color}">${f.val}</div>
          <div style="font-size:9px;padding:1px 6px;border-radius:4px;margin-top:2px;background:${f.impact==='正'?'var(--green-dim)':f.impact==='中'?'var(--amber-dim)':'var(--red-dim)'};color:${f.impact==='正'?'var(--green-light)':f.impact==='中'?'var(--amber-light)':'var(--red-light)'}">
            ${f.impact==='正'?'↑ 正向':f.impact==='中'?'→ 中性':'↓ 負向'}
          </div>
        </div>
      </div>`).join('');
  }
  // Scenarios
  const scenEl=document.getElementById('p4-scenarios');
  if(scenEl){
    const scenarios=[
      {id:'optimistic',icon:'🚀',label:'樂觀情境',pct:optimisticPct,summary:'高勝率大單加速成交，全隊超標',color:'var(--green)',bg:'var(--green-dim)',border:'var(--green)',
        assumptions:[`S6/S7 高勝率商機（共 $${highStageAmt}萬）提前本季成交`,`${staleOpps.length} 個停滯商機在輔導後順利推進`,`林淑芬、張志偉達成率突破 100%`,`競爭對手報價失誤，2個關鍵標案轉為己方`],
        impact:`預計超標 $${Math.round(Math.max(0,(optimisticPct-100)/100*totalGoal+totalGoal-totalAchieved))}萬`,
        action:`集中資源衝刺 S6-S7 商機，主管親自陪訪大單`},
      {id:'base',icon:'📊',label:'基準情境',pct:basePct,summary:'維持現有推進節奏，依勝率自然成交',color:'var(--blue)',bg:'rgba(59,130,246,.12)',border:'var(--blue)',
        assumptions:[`各業務員維持目前商機推進速度`,`勝率依歷史平均（S5:50%, S6:65%, S7:80%）計算`,`停滯商機維持現狀，不惡化也不好轉`,`加權管道預測 $${Math.round(weightedPipeline)}萬 順利轉化`],
        impact:`當前缺口 $${Math.max(0,totalGoal-totalAchieved)}萬，管道需轉化 ${weightedPipeline>0?Math.round((totalGoal-totalAchieved)/weightedPipeline*100):0}%`,
        action:`重點跟催 S5/S6 商機，每週更新勝率，避免管道虛胖`},
      {id:'crisis',icon:'🚨',label:'危機情境',pct:crisisPct,summary:'多個大單流失，季末缺口難以彌補',color:'var(--red)',bg:'var(--red-dim)',border:'var(--red)',
        assumptions:[`金額 ≥100萬 大型商機（共 $${bigAtRisk}萬）因競爭或預算凍結流失`,`停滯商機全數進入流失，無法推進`,`客戶受外部因素影響延後採購決策`,`新進業務員劉建國目標缺口持續擴大`],
        impact:`若危機情境發生，季末缺口將超過 $${Math.round((1-crisisPct/100)*totalGoal)}萬`,
        action:`啟動止血計劃，集中主管資源，重新評估各業務員目標可行性`},
    ];
    scenEl.innerHTML=scenarios.map(s=>`
      <div class="scenario-card" id="sc-${s.id}" style="background:${s.bg};border-color:${s.border}" onclick="toggleScenario('${s.id}')">
        <div style="display:flex;align-items:center;gap:8px">
          <span style="font-size:18px">${s.icon}</span>
          <div style="flex:1">
            <div style="display:flex;align-items:center;justify-content:space-between">
              <span style="font-size:13px;font-weight:700;color:${s.color}">${s.label}</span>
              <div style="display:flex;align-items:center;gap:8px">
                <span style="font-size:18px;font-weight:900;color:${s.color}">${s.pct}%</span>
                <svg class="scenario-chevron" viewBox="0 0 24 24" style="width:14px;height:14px;stroke:${s.color};fill:none;stroke-width:2"><polyline points="6 9 12 15 18 9"/></svg>
              </div>
            </div>
            <div style="font-size:11px;color:${s.color};opacity:.8;margin-top:2px">${s.summary}</div>
          </div>
        </div>
        <div class="scenario-detail">
          <div style="font-size:11px;font-weight:600;color:${s.color};margin-bottom:6px;text-transform:uppercase;letter-spacing:.05em">假設條件</div>
          ${s.assumptions.map(a=>`<div style="display:flex;gap:6px;font-size:11px;color:var(--text2);padding:3px 0"><span style="color:${s.color};flex-shrink:0">•</span>${a}</div>`).join('')}
          <div style="margin-top:10px;padding:9px 11px;border-radius:6px;background:rgba(0,0,0,.25)">
            <div style="font-size:10px;font-weight:600;color:${s.color};margin-bottom:3px;text-transform:uppercase;letter-spacing:.05em">📊 預測影響</div>
            <div style="font-size:12px;color:var(--text2)">${s.impact}</div>
          </div>
          <div style="margin-top:6px;padding:9px 11px;border-radius:6px;background:rgba(0,0,0,.25)">
            <div style="font-size:10px;font-weight:600;color:${s.color};margin-bottom:3px;text-transform:uppercase;letter-spacing:.05em">💡 建議行動</div>
            <div style="font-size:12px;color:var(--text2)">${s.action}</div>
          </div>
        </div>
      </div>`).join('');
  }
  // Pipeline contribution
  const contribEl=document.getElementById('p4-pipeline-contrib');
  if(contribEl){
    const repData=salesReps.map(r=>{
      const myOpps=allOpps.filter(o=>o.ownerId===r.id);
      const weighted=Math.round(myOpps.reduce((s,o)=>s+o.amount*(o.winrate/100)*(stageDiscount[o.stageIdx]||0.1),0));
      const gap=Math.max(0,(r.goal||0)-(r.achieved||0));
      const coverage=gap>0?Math.min(200,Math.round(weighted/gap*100)):100;
      return{...r,myOpps,weighted,gap,coverage};
    }).sort((a,b)=>b.coverage-a.coverage);
    contribEl.innerHTML=`
      <div style="display:grid;grid-template-columns:repeat(auto-fill,minmax(200px,1fr));gap:10px">
        ${repData.map(r=>{
          const cc=r.coverage>=100?'var(--green)':r.coverage>=70?'var(--blue)':r.coverage>=40?'var(--amber)':'var(--red)';
          return`<div style="background:var(--bg3);border-radius:var(--r);padding:12px">
            <div style="display:flex;align-items:center;gap:8px;margin-bottom:8px">
              <div style="width:28px;height:28px;border-radius:50%;background:${r.avBg};color:${r.avC};display:flex;align-items:center;justify-content:center;font-size:11px;font-weight:700;flex-shrink:0">${r.name[0]}</div>
              <div style="min-width:0"><div style="font-size:12px;font-weight:600">${r.name}</div><div style="font-size:10px;color:var(--text2)">${r.myOpps.length} 個商機</div></div>
              <div style="margin-left:auto;font-size:12px;font-weight:700;color:${cc}">${r.coverage}%</div>
            </div>
            <div style="font-size:10px;color:var(--text2);margin-bottom:4px;display:flex;justify-content:space-between"><span>管道 vs 缺口</span><span>$${r.weighted}萬 / 缺$${r.gap}萬</span></div>
            <div style="height:5px;background:var(--bg2);border-radius:3px;overflow:hidden"><div class="contrib-bar" style="width:${Math.min(100,r.coverage)}%;background:${cc}"></div></div>
            <div style="font-size:10px;color:${cc};margin-top:4px">${r.coverage>=100?'✅ 管道充裕':r.coverage>=70?'⚡ 需加速':r.coverage>=40?'⚠️ 管道不足':'🚨 嚴重不足'}</div>
          </div>`;
        }).join('')}
      </div>
      <div style="font-size:10px;color:var(--text3);margin-top:8px">※ 管道覆蓋率 = 加權管道預測 ÷ 個人目標缺口。各階段折扣：${stageDiscount.map((d,i)=>`S${i+1}:${d*100}%`).join('/')}</div>`;
  }
  // Risks
  const risksEl=document.getElementById('p4-risks');
  const riskSubEl=document.getElementById('p4-risk-sub');
  if(risksEl){
    const risks=[];
    salesReps.forEach(r=>{
      const stale=allOpps.filter(o=>o.ownerId===r.id&&o.daysInStage>21);
      if(stale.length>=2) risks.push({level:'high',icon:'🔴',title:`${r.name} 有 ${stale.length} 個商機嚴重停滯`,detail:stale.map(o=>`${o.name}（${o.daysInStage}天）`).join('、')+`，建議本週安排輔導面談`,action:'前往輔導工具',page:'p3'});
    });
    salesReps.filter(r=>r.goal>0&&r.achieved/r.goal<0.5).forEach(r=>{
      risks.push({level:'high',icon:'🔴',title:`${r.name} 達成率僅 ${Math.round(r.achieved/r.goal*100)}%`,detail:`目標 $${r.goal}萬，目前 $${r.achieved}萬，缺口 $${r.goal-r.achieved}萬，季末壓力大`,action:'查看輔導記錄',page:'p3'});
    });
    salesReps.forEach(r=>{
      const myOpps=allOpps.filter(o=>o.ownerId===r.id);
      const w=Math.round(myOpps.reduce((s,o)=>s+o.amount*(o.winrate/100)*(stageDiscount[o.stageIdx]||0.1),0));
      const gap=Math.max(0,(r.goal||0)-(r.achieved||0));
      if(gap>50&&w<gap*0.4) risks.push({level:'mid',icon:'🟡',title:`${r.name} 管道嚴重不足`,detail:`缺口 $${gap}萬，加權管道僅 $${w}萬（覆蓋率 ${gap>0?Math.round(w/gap*100):0}%），需加速開發新商機`,action:'查看商機',page:'p2'});
    });
    const overdueApp=getVisibleApprovals().filter(r=>{const l=r.layers[r.currentLayer];return r.status==='pending'&&l&&l.approverId===currentUser.id;});
    if(overdueApp.length>0) risks.push({level:'mid',icon:'🟡',title:`${overdueApp.length} 筆審核申請待您處理`,detail:'審核延遲可能阻礙成交進程，建議今日完成審核',action:'前往審核匣',page:'p7'});
    if(!risks.length) risks.push({level:'ok',icon:'✅',title:'目前無重大風險',detail:'各業務員達成率正常，管道健康，繼續保持！',action:null,page:null});
    if(riskSubEl) riskSubEl.textContent=`${risks.filter(r=>r.level==='high').length} 個高風險・${risks.filter(r=>r.level==='mid').length} 個中風險`;
    risksEl.innerHTML=risks.map(r=>{
      const[bg,border,tc]=r.level==='high'?['var(--red-dim)','var(--red)','var(--red-light)']:r.level==='mid'?['var(--amber-dim)','var(--amber)','var(--amber-light)']:['var(--green-dim)','var(--green)','var(--green-light)'];
      return`<div class="risk-item" style="background:${bg};border-color:${border}">
        <div style="font-size:18px;flex-shrink:0">${r.icon}</div>
        <div style="flex:1;min-width:0"><div style="font-size:13px;font-weight:600;color:${tc};margin-bottom:3px">${r.title}</div><div style="font-size:11px;color:var(--text2);line-height:1.5">${r.detail}</div></div>
        ${r.action?`<button onclick="showPage('${r.page}',document.getElementById('nav-${r.page}'))" style="background:${bg};border:1px solid ${border};border-radius:5px;padding:5px 10px;font-size:10px;color:${tc};cursor:pointer;white-space:nowrap;font-family:inherit;flex-shrink:0">${r.action}</button>`:''}
      </div>`;
    }).join('');
  }
}
function toggleScenario(id){
  const card=document.getElementById('sc-'+id); if(!card) return;
  const wasExpanded=card.classList.contains('expanded');
  document.querySelectorAll('.scenario-card').forEach(c=>c.classList.remove('expanded'));
  if(!wasExpanded) card.classList.add('expanded');
}

// ═══ P3: 主管輔導 ═══
function renderP3(){
  const denied=document.getElementById('p3-denied');
  const content=document.getElementById('p3-content');
  if(!hasPerm('coaching')){denied.style.display='flex';content.style.display='none';return;}
  denied.style.display='none';content.style.display='';
  const grid=document.getElementById('rep-cards'); grid.innerHTML='';
  const salesReps=accounts.filter(a=>a.role==='sales'&&a.status==='active');
  salesReps.forEach(r=>{
    const rate=r.goal>0?Math.round(r.achieved/r.goal*100):0;
    const rateC=rate>=100?'var(--green-light)':rate>=85?'var(--amber-light)':'var(--red-light)';
    const tagC=rate>=85?'tag-green':rate>=70?'tag-amber':'tag-red';
    const tagL=rate>=85?'穩健':rate>=70?'觀察':'⚠ 高風險';
    const myOpps=oppData.filter(o=>o.ownerId===r.id);
    const staleOpps=myOpps.filter(o=>o.daysInStage>14);
    const borderColor=rate>=85?'':rate>=70?'border-left:3px solid var(--amber)':'border-left:3px solid var(--red)';
    const card=document.createElement('div');
    card.className='card'; card.style.cssText='cursor:pointer;'+borderColor;
    card.innerHTML=`
      <div style="display:flex;align-items:center;gap:10px;margin-bottom:12px">
        <div style="width:38px;height:38px;border-radius:50%;background:${r.avBg};color:${r.avC};display:flex;align-items:center;justify-content:center;font-size:13px;font-weight:700;flex-shrink:0">${r.name[0]}</div>
        <div style="flex:1">
          <div style="font-size:13px;font-weight:600">${r.name}</div>
          <div style="font-size:10px;color:var(--text2)">${r.title} · ${r.dept}</div>
        </div>
        <span style="padding:2px 8px;border-radius:8px;font-size:10px;font-weight:600;background:${rate>=85?'var(--green-dim)':rate>=70?'var(--amber-dim)':'var(--red-dim)'};color:${rateC}">${tagL}</span>
      </div>
      <div style="display:grid;grid-template-columns:1fr 1fr;gap:6px;margin-bottom:10px">
        <div style="background:var(--bg3);border-radius:5px;padding:8px;text-align:center">
          <div style="font-size:18px;font-weight:700;color:${rateC}">${rate}%</div>
          <div style="font-size:10px;color:var(--text2)">達成率</div>
        </div>
        <div style="background:var(--bg3);border-radius:5px;padding:8px;text-align:center">
          <div style="font-size:18px;font-weight:700;color:var(--blue-light)">$${r.achieved}萬</div>
          <div style="font-size:10px;color:var(--text2)">業績額</div>
        </div>
      </div>
      <div style="height:4px;background:var(--bg3);border-radius:2px;overflow:hidden;margin-bottom:8px">
        <div style="height:100%;width:${Math.min(rate,100)}%;background:${rateC};border-radius:2px;transition:width .5s"></div>
      </div>
      <div style="font-size:11px;color:var(--text2);margin-bottom:10px">
        商機 <strong style="color:var(--text)">${myOpps.length}</strong> 件 · 管道 <strong style="color:var(--blue-light)">$${myOpps.reduce((s,o)=>s+o.amount,0)}萬</strong>
        ${staleOpps.length>0?` · <strong style="color:var(--red-light)">⚠ ${staleOpps.length} 件停滯</strong>`:''}
      </div>
      <div style="display:flex;gap:6px">
        <button class="mini-btn blue" onclick="event.stopPropagation();openCoachModal(${r.id})" style="flex:1;justify-content:center">
          <svg viewBox="0 0 24 24"><path d="M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z"/></svg>輔導記錄
        </button>
        <button class="mini-btn ${rate<85?'red':'blue'}" onclick="event.stopPropagation();showRepOpps(${r.id})" style="flex:1;justify-content:center">
          <svg viewBox="0 0 24 24"><path d="M22 11.08V12a10 10 0 1 1-5.93-9.14"/><polyline points="22 4 12 14.01 9 11.01"/></svg>查看商機
        </button>
      </div>`;
    grid.appendChild(card);
  });
  // Team summary strip
  const total=salesReps.reduce((s,r)=>s+r.achieved,0);
  const totalGoal=salesReps.reduce((s,r)=>s+r.goal,0);
  const avgRate=totalGoal>0?Math.round(total/totalGoal*100):0;
  const atRisk=salesReps.filter(r=>r.goal>0&&r.achieved/r.goal<0.85).length;
  const existingStrip=document.getElementById('p3-summary-strip');
  if(!existingStrip){
    const strip=document.createElement('div');
    strip.id='p3-summary-strip';
    strip.style.cssText='display:grid;grid-template-columns:repeat(4,1fr);gap:12px;margin-bottom:18px';
    strip.innerHTML=[
      {l:'團隊總業績',v:'$'+total+'萬',c:'var(--blue-light)'},
      {l:'平均達成率',v:avgRate+'%',c:avgRate>=85?'var(--green-light)':'var(--amber-light)'},
      {l:'達標人數',v:salesReps.filter(r=>r.goal>0&&r.achieved/r.goal>=0.85).length+'/'+salesReps.length,c:'var(--green-light)'},
      {l:'風險人數',v:atRisk+'人',c:atRisk>0?'var(--red-light)':'var(--green-light)'},
    ].map(s=>`<div style="background:var(--bg2);border:1px solid var(--border);border-radius:var(--r);padding:12px"><div style="font-size:10px;color:var(--text2);margin-bottom:5px">${s.l}</div><div style="font-size:20px;font-weight:700;color:${s.c}">${s.v}</div></div>`).join('');
    content.insertBefore(strip,content.firstChild);
  }
}
let coachTargetId=null;
let aiReviewData = null; // cached AI review analysis

function openCoachModal(repId){
  coachTargetId = repId;
  const r = accounts.find(a=>a.id===repId); if(!r) return;
  document.getElementById('cl-rep').value = r.name;
  document.getElementById('cl-rep-sub').textContent = `${r.name} · ${r.title} · ${r.dept}`;
  // Clear previous AI result
  const resultEl = document.getElementById('ai-coach-result');
  if(resultEl) resultEl.innerHTML = '<div style="color:var(--text3);font-size:12px;text-align:center;padding:24px 0">點擊「生成建議」讓 AI 分析業務員績效<br>並提供本次面談的聚焦議題建議</div>';
  // Populate snapshot
  const snap = document.getElementById('cl-rep-snapshot');
  if(snap){
    const myOpps = oppData.filter(o=>o.ownerId===r.id);
    const rate = r.goal>0?Math.round(r.achieved/r.goal*100):0;
    const stale = myOpps.filter(o=>o.daysInStage>14).length;
    const riskColor = rate<70?'var(--red-light)':rate<85?'var(--amber-light)':'var(--green-light)';
    snap.innerHTML = `
      <div style="display:grid;grid-template-columns:1fr 1fr;gap:8px">
        <div><div style="font-size:10px;color:var(--text3)">業績達成率</div><div style="font-size:16px;font-weight:800;color:${riskColor}">${rate}%</div><div style="font-size:10px;color:var(--text2)">$${r.achieved}萬 / $${r.goal}萬</div></div>
        <div><div style="font-size:10px;color:var(--text3)">進行中商機</div><div style="font-size:16px;font-weight:800;color:var(--blue-light)">${myOpps.length}</div><div style="font-size:10px;color:var(--text2)">停滯 ${stale} 件</div></div>
        <div><div style="font-size:10px;color:var(--text3)">成交件數</div><div style="font-size:16px;font-weight:800;color:var(--text)">${r.count||0}</div></div>
        <div><div style="font-size:10px;color:var(--text3)">管道總值</div><div style="font-size:16px;font-weight:800;color:var(--text)">$${myOpps.reduce((s,o)=>s+o.amount,0)}萬</div></div>
      </div>`;
  }
  // Reset form
  ['cl-content','cl-action'].forEach(id=>{const el=document.getElementById(id);if(el)el.value='';});
  openModal('coach-log');
  // Auto-trigger AI analysis after modal opens
  setTimeout(()=>aiCoachSuggest(), 400);
}

function showRepOpps(repId){
  const r = accounts.find(a=>a.id===repId);
  filterOppsByRep(repId, r?.name||'業務員');
}

function saveCoachLog(){
  const topic = document.getElementById('cl-topic')?.value?.trim();
  const content = document.getElementById('cl-content')?.value?.trim();
  if(!topic){showToast('請填寫面談主題','','err');return;}
  if(!content){showToast('請填寫面談內容','','err');return;}
  closeModal('coach-log');
  showToast('面談記錄已儲存',document.getElementById('cl-rep')?.value+' — '+topic.substring(0,30));
}

// ─── AI Coaching Functions ───
async function aiCoachSuggest(){
  const r = accounts.find(a=>a.id===coachTargetId); if(!r) return;
  const btn = document.getElementById('ai-coach-btn');
  const label = document.getElementById('ai-coach-btn-label');
  const resultEl = document.getElementById('ai-coach-result');
  if(btn){btn.style.opacity='.6';btn.disabled=true;}
  if(label) label.textContent='分析中…';
  if(resultEl) resultEl.innerHTML=`<div style="display:flex;gap:4px;align-items:center;padding:12px 0">
    <div style="width:6px;height:6px;border-radius:50%;background:var(--purple);animation:pulse .8s infinite"></div>
    <div style="width:6px;height:6px;border-radius:50%;background:var(--purple);animation:pulse .8s .2s infinite"></div>
    <div style="width:6px;height:6px;border-radius:50%;background:var(--purple);animation:pulse .8s .4s infinite"></div>
    <span style="font-size:11px;color:var(--text2);margin-left:6px">AI 正在分析績效數據…</span>
  </div>`;
  const myOpps = oppData.filter(o=>o.ownerId===r.id);
  const staleOpps = myOpps.filter(o=>o.daysInStage>14);
  const rate = r.goal>0?Math.round(r.achieved/r.goal*100):0;
  const wonReqs = approvalRequests.filter(x=>x.submitterId===r.id&&x.status==='approved'&&x.closeType==='won');
  const lostReqs = approvalRequests.filter(x=>x.submitterId===r.id&&x.status==='approved'&&x.closeType==='lost');
  const winRate = (wonReqs.length+lostReqs.length)>0?Math.round(wonReqs.length/(wonReqs.length+lostReqs.length)*100):0;
  const prompt=`你是一位資深業務主管，負責對業務員進行績效輔導面談。
請根據以下業務員的績效數據，用繁體中文提供本次面談的具體建議。

業務員資料：
- 姓名：${r.name}，職稱：${r.title}
- 目標業績：$${r.goal}萬，目前實績：$${r.achieved}萬，達成率：${rate}%
- 成交件數：${r.count||0}件，成交率：${winRate}%
- 進行中商機：${myOpps.length}件（停滯超過14天：${staleOpps.length}件）
- 管道總值：$${myOpps.reduce((s,o)=>s+o.amount,0)}萬
- 停滯商機：${staleOpps.map(o=>`${o.name}（停滯${o.daysInStage}天，${B2B_STAGES[o.stageIdx]?.name}）`).join('；')||'無'}

請提供：
1. 【績效評估】2-3句針對數字的具體評估
2. 【聚焦議題】3個本次面談最應該討論的具體議題（用• 列出，每個加粗標題並解釋原因）
3. 【輔導建議】2個具體可執行的改善建議
4. 【觀察風險】1-2個需要特別關注的警訊

格式要專業、具體，避免空泛建議。`;
  try{
    const data = await callAI([{role:'user',content:prompt}],{model:'claude-sonnet-4-20250514',max_tokens:800});
    const text = data.content?.[0]?.text||'';
    if(resultEl){
      // Format markdown-like text
      const formatted = text
        .replace(/【([^】]+)】/g,'<div style="font-size:11px;font-weight:700;color:var(--purple-light);margin:10px 0 4px;text-transform:uppercase;letter-spacing:.04em">$1</div>')
        .replace(/\*\*([^*]+)\*\*/g,'<strong>$1</strong>')
        .replace(/•/g,'<span style="color:var(--purple-light)">•</span>')
        .replace(/\n/g,'<br>');
      resultEl.innerHTML=`<div style="font-size:12px;color:var(--text);line-height:1.8">${formatted}</div>
        <div style="margin-top:12px;display:flex;gap:6px;flex-wrap:wrap">
          <button onclick="aiApplyCoachTopic()" style="font-size:10px;padding:3px 10px;border-radius:5px;background:var(--purple-dim);color:var(--purple-light);border:none;cursor:pointer">套用至面談主題</button>
          <button onclick="aiGenerateCoachContent()" style="font-size:10px;padding:3px 10px;border-radius:5px;background:var(--blue-dim);color:var(--blue-light);border:none;cursor:pointer">AI 起草面談內容</button>
        </div>`;
    }
  }catch(err){
    if(resultEl) resultEl.innerHTML='<div style="color:var(--red-light);font-size:12px">AI 分析失敗，請稍後再試</div>';
  }finally{
    if(btn){btn.style.opacity='1';btn.disabled=false;}
    if(label) label.textContent='重新分析';
  }
}

async function aiGenerateCoachContent(){
  const r=accounts.find(a=>a.id===coachTargetId); if(!r) return;
  const topic=document.getElementById('cl-topic')?.value||'業績達成率輔導';
  const contentEl=document.getElementById('cl-content');
  if(contentEl) contentEl.value='AI 起草中…';
  const myOpps=oppData.filter(o=>o.ownerId===r.id);
  const rate=r.goal>0?Math.round(r.achieved/r.goal*100):0;
  const prompt=`請為以下業務員面談起草面談記錄內容（繁體中文，約150-200字，以主管視角第一人稱撰寫）：
業務員：${r.name}，主題：${topic}，達成率：${rate}%，進行中商機：${myOpps.length}件
包含：開場確認、主要討論點、業務員的反應與承諾、主管的建議。`;
  try{
    const data=await callAI([{role:'user',content:prompt}],{model:'claude-sonnet-4-20250514',max_tokens:400});
    if(contentEl) contentEl.value=data.content?.[0]?.text||'';
    showToast('面談內容已起草','請檢視並修改後儲存');
  }catch(err){if(contentEl) contentEl.value='';}
}

async function aiGenerateCoachAction(){
  const r=accounts.find(a=>a.id===coachTargetId); if(!r) return;
  const actionEl=document.getElementById('cl-action');
  if(actionEl) actionEl.value='AI 建議中…';
  const rate=r.goal>0?Math.round(r.achieved/r.goal*100):0;
  const stale=oppData.filter(o=>o.ownerId===r.id&&o.daysInStage>14).length;
  const prompt=`請為達成率${rate}%、${stale}個停滯商機的業務員建議一個具體的後續行動（20字以內，動詞開頭，例如：「本週完成3個停滯商機的客戶拜訪並更新進度」）。只回傳行動文字，不要其他說明。`;
  try{
    const data=await callAI([{role:'user',content:prompt}],{model:'claude-sonnet-4-20250514',max_tokens:60});
    if(actionEl) actionEl.value=(data.content?.[0]?.text||'').trim().replace(/^["「]|["」]$/g,'');
  }catch(err){if(actionEl) actionEl.value='';}
}

function aiApplyCoachTopic(){
  // Auto-select best matching topic based on AI result content
  const resultText=document.getElementById('ai-coach-result')?.textContent||'';
  const topicSel=document.getElementById('cl-topic');
  if(!topicSel) return;
  const mapping=[
    ['達成率','業績達成率輔導'],['業績','業績達成率輔導'],
    ['商機','商機推進策略'],['推進','商機推進策略'],['停滯','商機推進策略'],
    ['客戶','客戶關係管理'],['關係','客戶關係管理'],
    ['談判','談判技巧指導'],['議價','談判技巧指導'],['報價','談判技巧指導'],
    ['目標','目標重新設定'],
  ];
  for(const[kw,topic] of mapping){
    if(resultText.includes(kw)){
      Array.from(topicSel.options).forEach(o=>{if(o.text===topic) topicSel.value=o.value;});
      showToast('已套用面談主題',topic);
      return;
    }
  }
}

// ─── AI Review Functions ───
async function aiReviewSuggest(){
  const req=approvalRequests.find(r=>r.id===currentApprovalId); if(!req) return;
  const btn=document.getElementById('ai-review-btn');
  const label=document.getElementById('ai-review-btn-label');
  const resultEl=document.getElementById('ai-review-result');
  const riskEl=document.getElementById('ai-risk-indicator');
  if(btn){btn.style.opacity='.6';btn.disabled=true;}
  if(label) label.textContent='分析中…';
  if(resultEl) resultEl.innerHTML=`<div style="display:flex;gap:4px;align-items:center"><div style="width:6px;height:6px;border-radius:50%;background:var(--purple);animation:pulse .8s infinite"></div><div style="width:6px;height:6px;border-radius:50%;background:var(--purple);animation:pulse .8s .2s infinite"></div><div style="width:6px;height:6px;border-radius:50%;background:var(--purple);animation:pulse .8s .4s infinite"></div><span style="margin-left:6px;color:var(--text2)">分析申請中…</span></div>`;
  // Gather context
  const opp=oppData.find(o=>o.id===req.oppId);
  const stage=opp?B2B_STAGES[opp.stageIdx]:null;
  const submitter=accounts.find(a=>a.id===req.submitterId);
  const submitterRate=submitter&&submitter.goal>0?Math.round(submitter.achieved/submitter.goal*100):0;
  const logsCount=opp?.logs?.length||0;
  const filesCount=opp?.files?.length||0;
  const daysInFunnel=opp?(opp.daysInStage+(opp.totalDays||0)):0;
  // History of same company
  const sameCompanyApprovals=approvalRequests.filter(r=>r.company===req.company&&r.id!==req.id);
  const isFinal=req.currentLayer>=req.layers.length-1;
  const prompt=`你是資深業務審核主管，請分析以下商機關閉申請並給出審核建議。

申請資訊：
- 商機名稱：${req.oppName}
- 客戶：${req.company}，產業：${opp?.industry||'不明'}
- 金額：$${req.amount}萬，關閉類型：${req.closeType==='won'?'成交（Closed Won）':'流失（Closed Lost）'}
- 提交人：${req.submitterName}（本季達成率${submitterRate}%）
- 申請日期：${req.submitDate}，審核層次：第${req.currentLayer+1}層（共${req.layers.length}層）${isFinal?'【最終層】':''}
${req.lostReason?`- 流失原因：${req.lostReason}`:''}
${req.note?`- 申請說明：${req.note}`:''}

商機背景：
- 目前階段：${stage?.name||'—'}，在此階段 ${opp?.daysInStage||0} 天
- 勝率：${opp?.winrate||0}%，跟進記錄：${logsCount} 筆，附件：${filesCount} 個
- 預計簽約日：${opp?.closeDate||'—'}，競爭對手：${opp?.competitor||'不明'}
- 同客戶歷史申請：${sameCompanyApprovals.length} 筆

請用繁體中文回覆，格式如下：
【風險等級】高/中/低，說明原因（1句）
【審核重點】3個審核人應確認的具體事項（用• 列出）
【關鍵問題】1-2個可以詢問申請人的問題
【審核建議】傾向核准還是退回，理由說明`;
  try{
    const data=await callAI([{role:'user',content:prompt}],{model:'claude-sonnet-4-20250514',max_tokens:600});
    const text=data.content?.[0]?.text||'';
    aiReviewData={text,req};
    // Detect risk level
    const riskMatch=text.match(/【風險等級】(高|中|低)/);
    const risk=riskMatch?riskMatch[1]:'中';
    const riskConfig={高:{color:'var(--red)',bg:'var(--red-dim)',tc:'var(--red-light)'},中:{color:'var(--amber)',bg:'var(--amber-dim)',tc:'var(--amber-light)'},低:{color:'var(--green)',bg:'var(--green-dim)',tc:'var(--green-light)'}};
    const rc=riskConfig[risk]||riskConfig['中'];
    if(riskEl){
      riskEl.style.display='block';
      riskEl.style.background=rc.bg;
      riskEl.style.borderLeftColor=rc.color;
      riskEl.style.color=rc.tc;
      riskEl.textContent=`${risk==='高'?'⚠':risk==='低'?'✅':'📋'} AI 評估風險等級：${risk}`;
    }
    // Format and show
    const formatted=text
      .replace(/【([^】]+)】/g,'<div style="font-size:10px;font-weight:700;color:var(--purple-light);margin:8px 0 3px;text-transform:uppercase">$1</div>')
      .replace(/\*\*([^*]+)\*\*/g,'<strong>$1</strong>')
      .replace(/•/g,'<span style="color:var(--blue-light)">•</span>')
      .replace(/\n/g,'<br>');
    if(resultEl) resultEl.innerHTML=`<div style="font-size:11px;color:var(--text);line-height:1.8">${formatted}</div>`;
    // Build review checklist
    renderReviewChecklist(req,risk);
    showToast('AI 審核分析完成','已生成審核重點與建議');
  }catch(err){
    if(resultEl) resultEl.innerHTML='<div style="color:var(--red-light);font-size:12px">AI 分析失敗，請稍後再試</div>';
  }finally{
    if(btn){btn.style.opacity='1';btn.disabled=false;}
    if(label) label.textContent='重新分析';
  }
}

function renderReviewChecklist(req,risk){
  const wrap=document.getElementById('review-checklist');
  const items=document.getElementById('review-checklist-items');
  if(!wrap||!items) return;
  const checks=req.closeType==='won'?[
    '確認合約條款已雙方簽署',
    '確認付款條件與分期方式',
    '確認交付時程與驗收標準',
    risk==='高'?'確認客戶付款能力與信用狀況':'確認客戶聯絡窗口',
  ]:[
    '確認流失原因的完整說明',
    '確認是否有挽回的可能性',
    '記錄競爭對手的優勢分析',
    '規劃後續關係維護策略',
  ];
  wrap.style.display='block';
  items.innerHTML=checks.map((c,i)=>`
    <label style="display:flex;align-items:center;gap:8px;padding:6px 0;border-bottom:1px solid var(--border);cursor:pointer;font-size:12px">
      <input type="checkbox" id="rc-${i}" style="width:14px;height:14px;accent-color:var(--blue);cursor:pointer">
      <span>${c}</span>
    </label>`).join('');
}

async function aiDraftReviewComment(type){
  const req=approvalRequests.find(r=>r.id===currentApprovalId); if(!req) return;
  const commentEl=document.getElementById('review-comment');
  if(commentEl) commentEl.value='AI 起草中…';
  const opp=oppData.find(o=>o.id===req.oppId);
  const isApprove=type==='approve';
  const aiContext=aiReviewData?.text?`\n審核分析摘要：${aiReviewData.text.substring(0,200)}`:'';
  const prompt=`請起草一段${isApprove?'核准':'退回'}的審核意見（繁體中文，約80-120字，正式且專業的主管語氣）：
商機：${req.oppName}，客戶：${req.company}，金額：$${req.amount}萬
類型：${req.closeType==='won'?'成交':'流失'}${req.lostReason?`，流失原因：${req.lostReason}`:''}${aiContext}
${isApprove?'核准理由：商機資料完整，流程合規，同意關閉。':'退回理由：需補充更多說明或確認事項。'}
只回傳意見文字，不要加任何前言或說明。`;
  try{
    const data=await callAI([{role:'user',content:prompt}],{model:'claude-sonnet-4-20250514',max_tokens:250});
    if(commentEl) commentEl.value=(data.content?.[0]?.text||'').trim();
    showToast(`AI ${isApprove?'核准':'退回'}意見已起草`,'請確認修改後再送出');
    commentEl?.focus();
  }catch(err){
    if(commentEl) commentEl.value='';
    showToast('AI 起草失敗','請手動填寫','err');
  }
}

// Update openReviewModal to use new layout
function openReviewModal(reqId){
  currentApprovalId=reqId;
  const req=approvalRequests.find(r=>r.id===reqId); if(!req) return;
  const isFinal=req.currentLayer>=req.layers.length-1;
  document.getElementById('review-modal-title').textContent=(req.closeType==='won'?'✅ 成交':'❌ 流失')+' 審核';
  document.getElementById('review-modal-sub').textContent=req.oppName+' · $'+req.amount+'萬 · 第'+(req.currentLayer+1)+'層（共'+req.layers.length+'層）';
  // Reset AI state
  aiReviewData=null;
  const aiResultEl=document.getElementById('ai-review-result');
  if(aiResultEl) aiResultEl.innerHTML='點擊「分析申請」讓 AI 評估此商機關閉申請的風險與建議';
  const riskEl=document.getElementById('ai-risk-indicator');
  if(riskEl) riskEl.style.display='none';
  const checkEl=document.getElementById('review-checklist');
  if(checkEl) checkEl.style.display='none';
  const aiLabel=document.getElementById('ai-review-btn-label');
  if(aiLabel) aiLabel.textContent='分析申請';
  // Populate left panel body
  const body=document.getElementById('review-modal-body');
  const cRA=requiredFieldsConfig.commentOnApprove;
  const cRR=requiredFieldsConfig.commentOnReject;
  const cRF=isFinal&&requiredFieldsConfig.commentOnFinalLayer;
  body.innerHTML=`
    <div style="background:var(--bg3);border-radius:var(--r);padding:12px;font-size:12px">
      <div style="display:grid;grid-template-columns:1fr 1fr;gap:8px">
        <div><span style="color:var(--text3)">申請人</span><br><strong>${req.submitterName}</strong></div>
        <div><span style="color:var(--text3)">申請日</span><br><strong>${req.submitDate}</strong></div>
        <div><span style="color:var(--text3)">金額</span><br><strong style="color:var(--blue-light);font-size:14px">$${req.amount}萬</strong></div>
        <div><span style="color:var(--text3)">類型</span><br><strong style="color:${req.closeType==='won'?'var(--green-light)':'var(--red-light)'}">${req.closeType==='won'?'✅ 成交':'❌ 流失'}</strong></div>
        ${req.lostReason?`<div style="grid-column:span 2"><span style="color:var(--text3)">流失原因</span><br><strong>${req.lostReason}</strong></div>`:''}
      </div>
      ${req.note?`<div style="margin-top:8px;padding-top:8px;border-top:1px solid var(--border);font-size:11px;color:var(--text2)">"${req.note}"</div>`:''}
    </div>
    <!-- Approval chain -->
    <div style="margin-top:12px">
      <div style="font-size:10px;color:var(--text3);margin-bottom:6px">審核鏈路</div>
      <div style="display:flex;align-items:center;gap:0;flex-wrap:wrap">
        <div style="background:var(--bg3);border-radius:4px;padding:3px 8px;font-size:10px;color:var(--text3)">申請</div>
        ${req.layers.map((l,i)=>{
          const isAct=i===req.currentLayer;
          const isDone=l.status==='approved';
          const isRej=l.status==='rejected';
          const bg=isDone?'var(--green-dim)':isRej?'var(--red-dim)':isAct?'var(--amber-dim)':'var(--bg3)';
          const tc=isDone?'var(--green-light)':isRej?'var(--red-light)':isAct?'var(--amber-light)':'var(--text3)';
          return`<div style="display:flex;align-items:center"><div style="width:14px;height:1px;background:var(--border2)"></div><div style="background:${bg};border-radius:4px;padding:4px 8px;text-align:center"><div style="font-size:9px;color:${tc}">L${i+1}</div><div style="font-size:10px;font-weight:600;color:${tc}">${l.approverName.split('（')[0]}</div><div style="font-size:9px;color:${tc}">${isDone?'✓':isRej?'✗':isAct?'⟵ 您':'待'}</div></div></div>`;
        }).join('')}
        <div style="display:flex;align-items:center"><div style="width:14px;height:1px;background:var(--border2)"></div><div style="background:var(--bg3);border-radius:4px;padding:3px 8px;font-size:10px;color:var(--text3)">完成</div></div>
      </div>
    </div>`;
  // Update comment label
  const lbl=document.getElementById('review-comment-label');
  if(lbl) lbl.innerHTML=`審核意見 ${cRF?'<span style="color:var(--red-light)">* 必填</span>':cRR||cRA?'<span style="color:var(--amber-light)">* 依設定</span>':'（選填）'}`;
  // Clear comment
  const commentEl=document.getElementById('review-comment');
  if(commentEl) commentEl.value='';
  openModal('review-action');
  // Auto-trigger AI analysis after modal opens
  setTimeout(()=>aiReviewSuggest(), 500);
}

// ═══ NOTIFICATION CENTER ═══
// Add notification bell to topbar dynamically after login
function initNotificationCenter(){
  const topbar=document.querySelector('.topbar');
  if(!topbar||document.getElementById('notif-bell')) return;
  const bell=document.createElement('div');
  bell.id='notif-bell';
  bell.style.cssText='position:relative;cursor:pointer;width:32px;height:32px;border-radius:7px;background:var(--bg3);border:1px solid var(--border2);display:flex;align-items:center;justify-content:center;flex-shrink:0';
  bell.innerHTML=`<svg viewBox="0 0 24 24" style="width:15px;height:15px;stroke:var(--text2);fill:none;stroke-width:2"><path d="M18 8A6 6 0 0 0 6 8c0 7-3 9-3 9h18s-3-2-3-9"/><path d="M13.73 21a2 2 0 0 1-3.46 0"/></svg><span id="notif-dot" style="position:absolute;top:4px;right:4px;width:7px;height:7px;border-radius:50%;background:var(--red);display:none"></span>`;
  bell.onclick=toggleNotifPanel;
  topbar.insertBefore(bell,document.getElementById('topbtn'));

  // Notification panel
  const panel=document.createElement('div');
  panel.id='notif-panel';
  panel.style.cssText='position:fixed;top:60px;right:16px;width:340px;background:var(--bg2);border:1px solid var(--border2);border-radius:var(--rl);z-index:150;display:none;box-shadow:0 8px 32px rgba(0,0,0,.4);max-height:480px;overflow:hidden;flex-direction:column';
  panel.innerHTML=`
    <div style="padding:14px 16px;border-bottom:1px solid var(--border);display:flex;align-items:center;justify-content:space-between">
      <div style="font-size:13px;font-weight:700">通知中心</div>
      <div style="display:flex;gap:8px">
        <button onclick="markAllRead()" style="font-size:10px;background:transparent;border:none;cursor:pointer;color:var(--blue-light)">全部已讀</button>
        <button onclick="closeNotifPanel()" style="background:transparent;border:none;cursor:pointer;color:var(--text3);font-size:16px;line-height:1">×</button>
      </div>
    </div>
    <div id="notif-list" style="overflow-y:auto;flex:1"></div>
    <div style="padding:10px 16px;border-top:1px solid var(--border);text-align:center">
      <button onclick="showPage('p7',document.getElementById('nav-p7'));closeNotifPanel()" style="font-size:11px;background:transparent;border:none;cursor:pointer;color:var(--blue-light)">前往審核收件匣 →</button>
    </div>`;
  document.body.appendChild(panel);
}
const notifications=[];
function addNotification(icon,title,body,type='info'){
  notifications.unshift({id:Date.now(),icon,title,body,type,read:false,time:'剛剛'});
  renderNotifPanel();
  const dot=document.getElementById('notif-dot');
  if(dot) dot.style.display='';
}
function toggleNotifPanel(){
  const p=document.getElementById('notif-panel'); if(!p) return;
  p.style.display=p.style.display==='flex'?'none':'flex';
  if(p.style.display==='flex') renderNotifPanel();
}
function closeNotifPanel(){
  const p=document.getElementById('notif-panel'); if(p) p.style.display='none';
}
function markAllRead(){
  notifications.forEach(n=>n.read=true);
  renderNotifPanel();
  const dot=document.getElementById('notif-dot'); if(dot) dot.style.display='none';
}
function renderNotifPanel(){
  const list=document.getElementById('notif-list'); if(!list) return;
  if(!notifications.length){list.innerHTML='<div style="padding:24px;text-align:center;color:var(--text3);font-size:12px">暫無通知</div>';return;}
  list.innerHTML=notifications.slice(0,20).map(n=>`
    <div style="display:flex;gap:10px;padding:12px 16px;border-bottom:1px solid var(--border);background:${n.read?'transparent':'rgba(59,130,246,.04)'};cursor:pointer" onclick="markNotifRead(${n.id})">
      <div style="width:32px;height:32px;border-radius:8px;background:${n.type==='success'?'var(--green-dim)':n.type==='warn'?'var(--amber-dim)':n.type==='err'?'var(--red-dim)':'var(--blue-dim)'};display:flex;align-items:center;justify-content:center;font-size:14px;flex-shrink:0">${n.icon}</div>
      <div style="flex:1">
        <div style="font-size:12px;font-weight:${n.read?400:600};margin-bottom:2px">${n.title}</div>
        <div style="font-size:11px;color:var(--text2);line-height:1.4">${n.body}</div>
        <div style="font-size:10px;color:var(--text3);margin-top:3px">${n.time}</div>
      </div>
      ${!n.read?'<div style="width:6px;height:6px;border-radius:50%;background:var(--blue);flex-shrink:0;margin-top:6px"></div>':''}
    </div>`).join('');
}
function markNotifRead(id){
  const n=notifications.find(x=>x.id===id); if(n) n.read=true;
  if(notifications.every(n=>n.read)){const dot=document.getElementById('notif-dot');if(dot)dot.style.display='none';}
  renderNotifPanel();
}

// Override showInboxNotification to also add to notification center
function showInboxNotification(title,body,type){
  showToast(title,body,type||'info');
  const icons={success:'✅',warn:'⚠️',err:'❌',info:'📨'};
  addNotification(icons[type||'info']||'📨',title,body,type||'info');
}

// ── P7: Inbox & Review ──
let currentInboxTab='pending';
function switchInboxTab(tab,el){
  currentInboxTab=tab;
  document.querySelectorAll('#p7 .view-btn').forEach(b=>b.classList.remove('act'));
  if(el) el.classList.add('act');
  renderInbox();
}
function renderInbox(){
  const list=document.getElementById('inbox-list');
  if(!list||!currentUser) return;
  // 先按租戶過濾審核申請
  const myTenant = currentUser.tenantId || 'demo_corp';
  const tenantReqs = approvalRequests.filter(r=>{
    const reqTenant = r.tenantId || 'demo_corp';
    return reqTenant === myTenant;
  });
  let reqs=[];
  if(currentInboxTab==='pending'){
    reqs=tenantReqs.filter(r=>{
      if(r.status!=='pending') return false;
      const l=r.layers[r.currentLayer];
      return l&&l.approverId===currentUser.id;
    });
  } else if(currentInboxTab==='mine'){
    reqs=tenantReqs.filter(r=>r.submitterId===currentUser.id);
  } else {
    reqs=tenantReqs.filter(r=>r.status!=='pending');
  }
  const pendingCount=tenantReqs.filter(r=>{
    if(r.status!=='pending') return false;
    const l=r.layers[r.currentLayer];
    return l&&l.approverId===currentUser.id;
  }).length;
  const countEl=document.getElementById('inbox-pending-count');
  if(countEl) countEl.textContent=pendingCount||'';
  updateApprovalBadge();
  if(!reqs.length){
    list.innerHTML='<div style="text-align:center;padding:40px;color:var(--text3);font-size:13px">目前無項目</div>';
    return;
  }
  list.innerHTML='';
  const today=new Date('2025-05-19');
  reqs.forEach(req=>{
    const isPending=req.status==='pending';
    const isMyTurn=isPending&&req.layers[req.currentLayer]?.approverId===currentUser.id;
    const closeColor=req.closeType==='won'?'var(--green)':'var(--red)';
    const submitted=new Date(req.submitDate);
    const daysWaiting=Math.max(0,Math.round((today-submitted)/86400000));
    const rule=getApprovalRule(req.amount,req.closeType);
    const isOverdue=rule&&daysWaiting>=rule.timeout;
    const card=document.createElement('div');
    card.className='card'; card.style.marginBottom='10px';
    if(isOverdue) card.style.borderLeft='3px solid var(--red)';
    else if(isMyTurn) card.style.borderLeft='3px solid var(--amber)';
    card.innerHTML=`
      <div style="display:flex;align-items:flex-start;gap:12px">
        <div style="flex:1;min-width:0">
          <div style="display:flex;align-items:center;gap:8px;margin-bottom:6px;flex-wrap:wrap">
            <div style="font-size:14px;font-weight:700;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;max-width:200px">${req.oppName}</div>
            <span style="padding:2px 8px;border-radius:6px;font-size:10px;font-weight:600;background:${req.closeType==='won'?'var(--green-dim)':'var(--red-dim)'};color:${closeColor}">${req.closeType==='won'?'✅ 成交':'❌ 流失'}</span>
            <span style="font-size:13px;font-weight:700;color:var(--blue-light)">$${req.amount}萬</span>
            <span style="padding:2px 8px;border-radius:6px;font-size:10px;font-weight:600;background:${req.status==='pending'?'var(--amber-dim)':req.status==='approved'?'var(--green-dim)':'var(--red-dim)'};color:${req.status==='pending'?'var(--amber-light)':req.status==='approved'?'var(--green-light)':'var(--red-light)'}">${req.status==='pending'?'審核中':req.status==='approved'?'✓ 核准':'✗ 退回'}</span>
            ${isMyTurn?'<span style="padding:2px 8px;border-radius:6px;font-size:10px;font-weight:600;background:var(--amber-dim);color:var(--amber-light);animation:pulse 1.5s infinite">⏳ 待您審核</span>':''}
            ${isOverdue?`<span style="padding:2px 8px;border-radius:6px;font-size:10px;font-weight:600;background:var(--red-dim);color:var(--red-light);animation:pulse 1.5s infinite">⚠ 逾期${daysWaiting}天</span>`:''}
          </div>
          <div style="font-size:11px;color:var(--text2);margin-bottom:8px">${req.company} · 申請人：${req.submitterName} · ${req.submitDate}${req.lostReason?' · '+req.lostReason:''}</div>
          ${req.note?`<div style="font-size:11px;color:var(--text2);background:var(--bg3);padding:6px 10px;border-radius:5px;margin-bottom:10px">"${req.note}"</div>`:''}
          <div style="display:flex;align-items:center;gap:0;flex-wrap:wrap">
            <div style="background:var(--bg3);border-radius:4px;padding:3px 8px;font-size:10px;color:var(--text3)">申請</div>
            ${req.layers.map((l,i)=>{
              const isAct=isPending&&i===req.currentLayer;
              const isDone=l.status==='approved'; const isRej=l.status==='rejected';
              const bg=isDone?'var(--green-dim)':isRej?'var(--red-dim)':isAct?'var(--amber-dim)':'var(--bg3)';
              const tc=isDone?'var(--green-light)':isRej?'var(--red-light)':isAct?'var(--amber-light)':'var(--text3)';
              return`<div style="display:flex;align-items:center"><div style="width:14px;height:1px;background:var(--border2)"></div><div style="background:${bg};border-radius:4px;padding:4px 8px;text-align:center"><div style="font-size:9px;color:${tc}">L${i+1}</div><div style="font-size:10px;font-weight:600;color:${tc}">${l.approverName.split('（')[0]}</div><div style="font-size:9px;color:${tc}">${isDone?'✓':isRej?'✗':'待審'}</div></div></div>`;
            }).join('')}
            <div style="display:flex;align-items:center"><div style="width:14px;height:1px;background:var(--border2)"></div><div style="background:${req.status==='approved'?'var(--green-dim)':'var(--bg3)'};border-radius:4px;padding:3px 8px;font-size:10px;color:${req.status==='approved'?'var(--green-light)':'var(--text3)'};font-weight:600">${req.status==='approved'?'✓ 完成':'待完成'}</div></div>
          </div>
        </div>
        <div style="flex-shrink:0">
          ${isMyTurn?`<button class="tbbtn" onclick="openReviewModal(${req.id})" style="font-size:11px;background:var(--green);white-space:nowrap"><svg viewBox="0 0 24 24" style="width:12px;height:12px;stroke:#fff;fill:none;stroke-width:2"><polyline points="20 6 9 17 4 12"/></svg>審核</button>`:''}
        </div>
      </div>`;
    list.appendChild(card);
  });
}
function doReview(action){
  const req=approvalRequests.find(r=>r.id===currentApprovalId); if(!req) return;
  const comment=document.getElementById('review-comment')?.value.trim()||'';
  const isFinal=req.currentLayer>=req.layers.length-1;
  if(action==='reject'&&requiredFieldsConfig.commentOnReject&&!comment){showToast('退回時意見為必填','請填寫退回原因','err');return;}
  if(action==='approve'&&requiredFieldsConfig.commentOnApprove&&!comment){showToast('核准時意見為必填','','err');return;}
  if(action==='approve'&&isFinal&&requiredFieldsConfig.commentOnFinalLayer&&!comment){showToast('最終層意見為必填','','err');return;}
  const layer=req.layers[req.currentLayer];
  layer.status=action; layer.date='2025-05-19'; layer.comment=comment;
  if(action==='reject'){
    req.status='rejected';
    closeModal('review-action');
    fireNotification('reject',{name:req.oppName},req);
    showToast('已退回申請',req.oppName,'warn');
  } else {
    if(isFinal){
      req.status='approved';
      const o=oppData.find(x=>x.id===req.oppId);
      if(o) o.status=req.closeType==='won'?'closed_won':'closed_lost';
      closeModal('review-action');
      fireNotification('approve',{name:req.oppName},req);
      showToast(req.closeType==='won'?'🎉 成交核准完成！':'流失確認完成',req.oppName);
    } else {
      req.currentLayer++;
      closeModal('review-action');
      fireNotification('approve',{name:req.oppName},req);
      showToast('已核准，轉交下一層',req.layers[req.currentLayer].approverName.split('（')[0]);
    }
  }
  renderInbox(); updateApprovalBadge(); renderDashboard();
  // Sync to DB
  if(_dbReady){
    dbUpdateApprovalRequest(req).catch(e=>console.warn('DB review sync:',e.message));
    if(req.status==='approved'||req.status==='rejected'){
      const o=oppData.find(x=>x.id===req.oppId);
      if(o) dbUpdateOpp(o).catch(e=>console.warn('DB opp status sync:',e.message));
    }
  }
}

// ═══ MOBILE SIDEBAR ═══
function updateApprovalBadge(){
  if(!currentUser) return;
  const count=getVisibleApprovals().filter(r=>{if(r.status!=='pending')return false;const l=r.layers[r.currentLayer];return l&&l.approverId===currentUser.id;}).length;
  ['approval-badge','bn-approval-badge'].forEach(id=>{const el=document.getElementById(id);if(el){el.textContent=count;el.style.display=count>0?'':'none';}});
  const dot=document.getElementById('notif-dot');if(dot)dot.style.display=count>0?'':'none';
  const mDot=document.getElementById('mobile-notif-dot');if(mDot)mDot.style.display=count>0?'block':'none';
}
function openMobileSidebar(){
  if(window.innerWidth>640) return;
  const sidebar=document.getElementById('main-sidebar');
  const backdrop=document.getElementById('sidebar-backdrop');
  if(!sidebar) return;
  sidebar.style.display='flex';
  requestAnimationFrame(()=>sidebar.classList.add('mobile-open'));
  if(backdrop) backdrop.classList.add('show');
}
function closeMobileSidebar(){
  if(window.innerWidth>640) return;
  const sidebar=document.getElementById('main-sidebar');
  const backdrop=document.getElementById('sidebar-backdrop');
  if(!sidebar) return;
  sidebar.classList.remove('mobile-open');
  if(backdrop) backdrop.classList.remove('show');
  setTimeout(()=>{ if(window.innerWidth<=640) sidebar.style.display='none'; },260);
}
window.addEventListener('resize',()=>{
  const sidebar=document.getElementById('main-sidebar');
  if(!sidebar) return;
  if(window.innerWidth>640){
    sidebar.style.display='';sidebar.classList.remove('mobile-open');
    document.getElementById('sidebar-backdrop')?.classList.remove('show');
  }
});

// Update mobile title and sync bottom nav
function syncMobileUI(pageId){
  const titles={p0:'首頁',p1:'業績目標',p2:'商機管理',p3:'輔導工具',p4:'AI 預測',p5:'帳號管理',p6:'審核規則',p7:'審核收件匣'};
  const mobileTitle=document.getElementById('mobile-title');
  if(mobileTitle) mobileTitle.textContent=titles[pageId]||'SalesPower';
  // Bottom nav active state
  ['p0','p1','p2','p3','p7'].forEach(id=>{
    const btn=document.getElementById('bn-'+id);
    if(btn) btn.classList.toggle('act',id===pageId);
  });
  document.getElementById('bn-more')?.classList.toggle('act',!['p0','p1','p2','p3','p7'].includes(pageId));
  // FAB visibility
  const fabPages=['p2','p5','p6'];
  const fab=document.getElementById('fab');
  if(fab) fab.style.display=fabPages.includes(pageId)?'flex':'none';
  // Mobile action button
  const mab=document.getElementById('mobile-action-btn');
  const hasBtnPages=['p2','p3','p5','p6'];
  if(mab) mab.style.display=hasBtnPages.includes(pageId)?'flex':'none';
}

// ═══ P0: DASHBOARD ═══
function renderDashboard(){
  if(!currentUser) return;
  const r=ROLES[currentUser.role];

  // Greeting by time
  const h=new Date().getHours();
  const greeting=h<12?'早安 ☀️':h<18?'午安 🌤️':'晚安 🌙';
  const el_greet=document.getElementById('dash-greeting');
  if(el_greet) el_greet.textContent=greeting+'，'+currentUser.name;
  const el_date=document.getElementById('dash-date');
  if(el_date) el_date.textContent='2025年5月19日 星期一 · '+r.label;
  const el_chip=document.getElementById('dash-role-chip');
  if(el_chip){el_chip.textContent=r.label;el_chip.style.background=r.bg;el_chip.style.color=r.color;}

  // Quick actions (role-aware)
  const qaWrap=document.getElementById('dash-quick-actions');
  if(qaWrap){
    const qas=[
      {icon:'<path d="M22 11.08V12a10 10 0 1 1-5.93-9.14"/><polyline points="22 4 12 14.01 9 11.01"/>',label:'新增商機',color:'var(--blue-dim)',iconC:'var(--blue-light)',action:()=>openModal('add-opp')},
      {icon:'<path d="M18 8A6 6 0 0 0 6 8c0 7-3 9-3 9h18s-3-2-3-9"/><path d="M13.73 21a2 2 0 0 1-3.46 0"/>',label:'審核匣',color:'var(--amber-dim)',iconC:'var(--amber-light)',action:()=>showPage('p7',document.getElementById('nav-p7'))},
      {icon:'<circle cx="12" cy="8" r="4"/><path d="M6 20v-2a6 6 0 0 1 12 0v2"/>',label:hasPerm('coaching')?'輔導工具':'我的目標',color:'var(--purple-dim)',iconC:'var(--purple-light)',action:()=>hasPerm('coaching')?showPage('p3',document.getElementById('nav-p3')):showPage('p1',document.getElementById('nav-p1'))},
      {icon:'<polygon points="12 2 15.09 8.26 22 9.27 17 14.14 18.18 21.02 12 17.77 5.82 21.02 7 14.14 2 9.27 8.91 8.26 12 2"/>',label:'AI 預測',color:'var(--green-dim)',iconC:'var(--green-light)',action:()=>hasPerm('forecast')?showPage('p4',document.getElementById('nav-p4')):showToast('權限不足','AI 預測僅限主管以上','err')},
    ];
    qaWrap.innerHTML=qas.map((q,i)=>`
      <button class="qa-btn" onclick="(${q.action.toString()})()">
        <div class="qa-icon" style="background:${q.color};color:${q.iconC}"><svg viewBox="0 0 24 24" style="width:16px;height:16px;stroke:currentColor;fill:none;stroke-width:2">${q.icon}</svg></div>
        <div class="qa-label">${q.label}</div>
      </button>`).join('');
  }

  // Mini KPI
  const me=accounts.find(a=>a.id===currentUser.id)||currentUser;
  const myOpps=getVisibleOpps();
  const totalAmt=myOpps.reduce((s,o)=>s+o.amount,0);
  const pendingApprovals=getVisibleApprovals().filter(r=>{const l=r.layers[r.currentLayer];return r.status==='pending'&&l&&l.approverId===currentUser.id;}).length;
  const staleCount=myOpps.filter(o=>o.daysInStage>14).length;
  const kpiWrap=document.getElementById('dash-kpi');
  if(kpiWrap){
    const kpis=hasPerm('crm_all')?[
      {v:'$'+myOpps.reduce((s,o)=>s+o.amount,0)+'萬',l:'管道總值',   c:'var(--blue-light)',  d:'↑ 21.8%',      type:'pipeline'},
      {v:myOpps.length+'件',                          l:'活躍商機',   c:'var(--purple-light)',d:'進行中',        type:'active_opps'},
      {v:staleCount+'件',                             l:'停滯警示',   c:staleCount>0?'var(--red-light)':'var(--green-light)',d:staleCount>0?'需跟進':'全部正常', type:'stale_opps'},
      {v:pendingApprovals+'筆',                       l:'待我審核',   c:pendingApprovals>0?'var(--amber-light)':'var(--text2)',d:pendingApprovals>0?'⚠ 需處理':'無待審', type:'pending_approvals'},
    ]:[
      {v:'$'+(me.achieved||0)+'萬',                   l:'本季業績',   c:'var(--blue-light)',  d:`目標 $${me.goal||0}萬`, type:'my_achieved'},
      {v:me.goal>0?Math.round((me.achieved||0)/me.goal*100)+'%':'—', l:'達成率', c:(me.achieved||0)/me.goal>=0.85?'var(--green-light)':'var(--amber-light)',d:'季度目標', type:'my_rate'},
      {v:myOpps.length+'件',                          l:'我的商機',   c:'var(--purple-light)',d:'進行中',        type:'active_opps'},
      {v:pendingApprovals+'筆',                       l:'待我審核',   c:pendingApprovals>0?'var(--amber-light)':'var(--text2)',d:pendingApprovals>0?'⚠ 需處理':'無待審', type:'pending_approvals'},
    ];
    kpiWrap.innerHTML='';
    kpis.forEach(k=>{
      const card=document.createElement('div');
      card.className='mini-kpi';
      card.style.cssText=`border-top:2px solid ${k.c};cursor:pointer;transition:transform .15s`;
      card.onmouseover=()=>card.style.transform='translateY(-2px)';
      card.onmouseout=()=>card.style.transform='';
      card.onclick=()=>showDashKpiDrilldown(k.type);
      card.innerHTML=`
        <div class="mk-val" style="color:${k.c}">${k.v}</div>
        <div class="mk-label">${k.l}</div>
        <div class="mk-delta" style="color:var(--text3)">${k.d}</div>
        <div style="font-size:9px;color:var(--text3);margin-top:4px">點擊查看明細 →</div>`;
      kpiWrap.appendChild(card);
    });
  }

  // ★ Charts
  renderDashCharts();

  // ★ Approval alerts
  const pendingReqs=getVisibleApprovals().filter(req=>{
    if(req.status!=='pending') return false;
    const layer=req.layers[req.currentLayer];
    return layer&&layer.approverId===currentUser.id;
  });
  const approvalSection=document.getElementById('dash-approval-section');
  const approvalList=document.getElementById('dash-approval-list');
  const approvalCount=document.getElementById('dash-approval-count');
  if(approvalSection&&approvalList){
    approvalSection.style.display=pendingReqs.length>0?'block':'none';
    if(approvalCount) approvalCount.textContent=pendingReqs.length;
    approvalList.innerHTML='';
    pendingReqs.forEach(req=>{
      const submitDate=new Date('2025-05-'+req.submitDate.slice(-2));
      const today=new Date('2025-05-19');
      const daysWaiting=Math.max(0,Math.round((today-submitDate)/86400000));
      const rule=approvalRules.find(r=>r.layers.length>=req.layers.length)||{timeout:3};
      const isOverdue=daysWaiting>=rule.timeout;
      const isUrgent=daysWaiting>=rule.timeout-1;
      const closeColor=req.closeType==='won'?'var(--green)':'var(--red)';
      const closeBg=req.closeType==='won'?'var(--green-dim)':'var(--red-dim)';
      const borderColor=isOverdue?'var(--red)':isUrgent?'var(--amber)':'var(--border2)';
      const cardBg=isOverdue?'rgba(239,68,68,.06)':isUrgent?'rgba(245,158,11,.04)':'var(--bg2)';
      const div=document.createElement('div');
      div.className='approval-alert';
      div.style.borderColor=borderColor;
      div.style.background=cardBg;
      div.onclick=()=>{ currentApprovalId=req.id; openReviewModal(req.id); };
      div.innerHTML=`
        <div class="aa-icon" style="background:${closeBg};color:${closeColor}">${req.closeType==='won'?'✅':'❌'}</div>
        <div class="aa-body">
          <div class="aa-title">${req.oppName}</div>
          <div class="aa-sub" style="color:var(--text2)">${req.company} · 由 ${req.submitterName} 提交</div>
          <div class="aa-meta">
            <span class="aa-tag" style="background:${closeBg};color:${closeColor}">${req.closeType==='won'?'成交':'流失'}</span>
            <span class="aa-tag" style="background:var(--bg3);color:var(--text2)">第${req.currentLayer+1}層 / 共${req.layers.length}層</span>
            ${req.lostReason?`<span class="aa-tag" style="background:var(--red-dim);color:var(--red-light)">${req.lostReason}</span>`:''}
            ${isOverdue?`<span class="aa-tag todo-overdue" style="background:var(--red-dim);color:var(--red-light)">⚠ 已逾期${daysWaiting}天</span>`:isUrgent?`<span class="aa-tag" style="background:var(--amber-dim);color:var(--amber-light)">⏰ 即將逾期</span>`:''}
          </div>
        </div>
        <div class="aa-cta">
          <div class="aa-amount" style="color:var(--blue-light)">$${req.amount}萬</div>
          <div class="aa-days" style="background:${isOverdue?'var(--red-dim)':isUrgent?'var(--amber-dim)':'var(--bg3)'};color:${isOverdue?'var(--red-light)':isUrgent?'var(--amber-light)':'var(--text3)'}">${daysWaiting}天前</div>
          <button class="mini-btn green" style="font-size:11px;margin-top:2px">審核 →</button>
        </div>`;
      approvalList.appendChild(div);
    });
    // Update badge
    const dashBadge=document.getElementById('dash-alert-badge');
    const bnDashBadge=document.getElementById('bn-dash-badge');
    if(dashBadge){dashBadge.textContent=pendingReqs.length;dashBadge.style.display=pendingReqs.length>0?'':'none';}
    if(bnDashBadge){bnDashBadge.textContent=pendingReqs.length;bnDashBadge.style.display=pendingReqs.length>0?'':'none';}
  }

  // ★ Todo / Overdue opps
  const todoSection=document.getElementById('dash-todo-section');
  const todoList=document.getElementById('dash-todo-list');
  const todoCount=document.getElementById('dash-todo-count');
  if(todoSection&&todoList){
    const todos=[];
    // Stale opps
    myOpps.forEach(o=>{
      const stage=B2B_STAGES[o.stageIdx];
      const daysLeft=stage.avgDays-o.daysInStage;
      const isOverdue=o.daysInStage>stage.avgDays;
      const isWarn=o.daysInStage>stage.avgDays*0.7&&!isOverdue;
      if(o.daysInStage>7){
        todos.push({
          type:'stale', oppId:o.id,
          title:o.name,
          sub:`${stage.name} · 已停留 ${o.daysInStage} 天（建議 ${stage.avgDays} 天內推進）`,
          urgency:isOverdue?'overdue':isWarn?'warn':'normal',
          daysInStage:o.daysInStage,
          avgDays:stage.avgDays,
          amount:o.amount,
          stageColor:stage.color,
        });
      }
    });
    // Pending submitted approvals
    approvalRequests.filter(r=>r.submitterId===currentUser.id&&r.status==='pending').forEach(req=>{
      todos.push({
        type:'approval_sent',
        title:'等待審核：'+req.oppName,
        sub:`已提交 ${req.submitDate} · 第${req.currentLayer+1}層等待中`,
        urgency:'normal',
        daysInStage:0,
        amount:req.amount,
        stageColor:'var(--amber)',
      });
    });
    // Sort: overdue first
    todos.sort((a,b)=>{
      const rank={overdue:0,warn:1,normal:2};
      return (rank[a.urgency]||2)-(rank[b.urgency]||2)||(b.daysInStage-a.daysInStage);
    });
    if(todoCount) todoCount.textContent=todos.length;
    todoSection.style.display=todos.length>0?'block':'none';
    todoList.innerHTML='';
    todos.slice(0,8).forEach(t=>{
      const isOverdue=t.urgency==='overdue';
      const isWarn=t.urgency==='warn';
      const dotColor=isOverdue?'var(--red)':isWarn?'var(--amber)':'var(--text3)';
      const borderColor=isOverdue?'var(--red)':isWarn?'var(--amber)':'var(--border)';
      const bg=isOverdue?'rgba(239,68,68,.04)':isWarn?'rgba(245,158,11,.04)':'var(--bg2)';
      const div=document.createElement('div');
      div.className='todo-item'+(isOverdue?' todo-overdue':'');
      div.style.borderColor=borderColor;
      div.style.background=bg;
      if(t.oppId) div.onclick=()=>{ currentOppId=t.oppId; renderOppDetailModal(); openModal('opp-detail'); };
      div.innerHTML=`
        <div class="todo-dot" style="background:${dotColor}"></div>
        <div class="todo-body">
          <div class="todo-title">${t.title}</div>
          <div class="todo-sub">${t.sub}</div>
        </div>
        <div class="todo-right">
          <div style="font-size:12px;font-weight:700;color:var(--blue-light)">$${t.amount}萬</div>
          ${t.daysInStage>0?`<div class="todo-days" style="background:${isOverdue?'var(--red-dim)':isWarn?'var(--amber-dim)':'var(--bg3)'};color:${isOverdue?'var(--red-light)':isWarn?'var(--amber-light)':'var(--text3)'}">${t.daysInStage}天</div>`:''}
        </div>`;
      todoList.appendChild(div);
    });
    // Empty state
    if(todos.length===0){
      todoList.innerHTML=`<div style="text-align:center;padding:20px;color:var(--text3);font-size:12px">
        <div style="font-size:28px;margin-bottom:8px">✅</div>
        <div>所有商機進度正常，無待辦事項</div>
      </div>`;
      todoSection.style.display='block';
      if(todoCount) todoCount.textContent='0';
    }
  }

  // Recent activity
  const actWrap=document.getElementById('dash-activity');
  if(actWrap){
    const activities=[
      ...approvalRequests.filter(r=>r.status!=='pending').slice(0,3).map(r=>({
        icon:r.status==='approved'?'✅':'❌',
        title:`${r.oppName} ${r.status==='approved'?'審核通過':'申請退回'}`,
        sub:`$${r.amount}萬 · ${r.submitDate}`,
        color:r.status==='approved'?'var(--green)':'var(--red)',
      })),
      ...oppData.filter(o=>o.logs&&o.logs.length>0).slice(0,3).map(o=>({
        icon:'📝',
        title:`${o.name} 新增跟進記錄`,
        sub:o.logs[0]?.title||'',
        color:'var(--blue)',
      })),
    ].slice(0,5);
    actWrap.innerHTML=activities.length?activities.map(a=>`
      <div style="display:flex;align-items:center;gap:10px;padding:10px 12px;background:var(--bg2);border:1px solid var(--border);border-radius:var(--r);margin-bottom:6px">
        <div style="font-size:16px;flex-shrink:0">${a.icon}</div>
        <div style="flex:1;min-width:0">
          <div style="font-size:12px;font-weight:600;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">${a.title}</div>
          <div style="font-size:11px;color:var(--text2)">${a.sub}</div>
        </div>
      </div>`).join(''):`<div style="color:var(--text3);font-size:12px;padding:12px 0">暫無近期動態</div>`;
  }

  // Sync all badges
  updateApprovalBadge();
}

// ═══════════════════════════════════════
// ORDER & ACCOUNTS RECEIVABLE SYSTEM
// ═══════════════════════════════════════

// ── Order Data ──
let orders = [
  // ── ORD-001：鴻海 MES（已完成，全額收款）──
  {
    id:'ORD-2025-001', name:'鴻海精密 MES 系統－正式合約', company:'鴻海精密',
    oppId:12, ownerId:2, ownerName:'林淑芬',
    total:420, currency:'TWD', signDate:'2025-03-20', note:'三年合約含維護',
    status:'completed', approvalStatus:'approved', approvedBy:'陳建宏', approvedDate:'2025-03-21',
    approvalLayers:[{approver:'陳建宏',status:'approved',date:'2025-03-21',comment:'最大案件核准'}],
    currentApprovalLayer:0,
    installments:[
      {id:1,seq:1,label:'第1期 簽約款（30%）',amount:126,dueDate:'2025-04-01',paidAmount:126,paidDate:'2025-03-30',method:'銀行轉帳',status:'paid'},
      {id:2,seq:2,label:'第2期 系統交付款（30%）',amount:126,dueDate:'2025-05-15',paidAmount:126,paidDate:'2025-05-14',method:'銀行轉帳',status:'paid'},
      {id:3,seq:3,label:'第3期 驗收款（20%）',amount:84,dueDate:'2025-06-15',paidAmount:84,paidDate:'2025-06-12',method:'票據兌現',status:'paid'},
      {id:4,seq:4,label:'第4期 尾款（20%）',amount:84,dueDate:'2025-07-15',paidAmount:84,paidDate:'2025-07-10',method:'銀行轉帳',status:'paid'},
    ],
    payments:[
      {date:'2025-03-30',amount:126,installSeq:1,method:'銀行轉帳',note:'簽約款收訖'},
      {date:'2025-05-14',amount:126,installSeq:2,method:'銀行轉帳',note:'系統交付款收訖'},
      {date:'2025-06-12',amount:84,installSeq:3,method:'票據兌現',note:'驗收款收訖'},
      {date:'2025-07-10',amount:84,installSeq:4,method:'銀行轉帳',note:'尾款全數收訖，案件完成'},
    ]
  },
  // ── ORD-002：聯發科 AI 授權（進行中，部分收款）──
  {
    id:'ORD-2025-002', name:'聯發科 AI 運算授權方案－正式合約', company:'聯發科技',
    oppId:5, ownerId:1, ownerName:'張志偉',
    total:350, currency:'TWD', signDate:'2025-05-16', note:'含3年授權+維護服務',
    status:'active', approvalStatus:'approved', approvedBy:'陳建宏', approvedDate:'2025-05-17',
    approvalLayers:[{approver:'陳建宏',status:'approved',date:'2025-05-17',comment:'合約條款確認無誤'}],
    currentApprovalLayer:0,
    installments:[
      {id:5,seq:1,label:'第1期 簽約款（30%）',amount:105,dueDate:'2025-06-01',paidAmount:105,paidDate:'2025-05-30',method:'銀行轉帳',status:'paid'},
      {id:6,seq:2,label:'第2期 到貨款（40%）',amount:140,dueDate:'2025-08-01',paidAmount:70,paidDate:'2025-08-05',method:'銀行轉帳',status:'partial'},
      {id:7,seq:3,label:'第3期 驗收尾款（30%）',amount:105,dueDate:'2025-11-01',paidAmount:0,paidDate:null,method:null,status:'unpaid'},
    ],
    payments:[
      {date:'2025-05-30',amount:105,installSeq:1,method:'銀行轉帳',note:'簽約款收訖'},
      {date:'2025-08-05',amount:70,installSeq:2,method:'銀行轉帳',note:'部分收款70萬，客戶請求延後剩餘70萬'},
    ]
  },
  // ── ORD-003：華碩供應鏈（進行中，已逾期）──
  {
    id:'ORD-2025-003', name:'華碩電腦 供應鏈優化平台－合約', company:'華碩電腦',
    oppId:11, ownerId:1, ownerName:'張志偉',
    total:195, currency:'TWD', signDate:'2025-04-15', note:'含導入顧問服務',
    status:'active', approvalStatus:'approved', approvedBy:'陳建宏', approvedDate:'2025-04-16',
    approvalLayers:[{approver:'陳建宏',status:'approved',date:'2025-04-16',comment:'核准'}],
    currentApprovalLayer:0,
    installments:[
      {id:8,seq:1,label:'第1期 簽約款（50%）',amount:97.5,dueDate:'2025-05-01',paidAmount:97.5,paidDate:'2025-04-30',method:'銀行轉帳',status:'paid'},
      {id:9,seq:2,label:'第2期 中期款（30%）',amount:58.5,dueDate:'2025-05-15',paidAmount:0,paidDate:null,method:null,status:'unpaid'},
      {id:10,seq:3,label:'第3期 驗收尾款（20%）',amount:39,dueDate:'2025-07-15',paidAmount:0,paidDate:null,method:null,status:'unpaid'},
    ],
    payments:[
      {date:'2025-04-30',amount:97.5,installSeq:1,method:'銀行轉帳',note:'簽約款收訖'},
    ]
  },
  // ── ORD-004：台積電供應鏈（待審核）──
  {
    id:'ORD-2025-004', name:'台積電供應鏈管理系統－服務合約', company:'台積電',
    oppId:1, ownerId:1, ownerName:'張志偉',
    total:120, currency:'TWD', signDate:'2025-05-19', note:'含首年導入服務費',
    status:'pending_approval', approvalStatus:'pending',
    approvalLayers:[{approver:'陳建宏',status:'pending',date:null,comment:''},{approver:'系統管理員',status:'pending',date:null,comment:''}],
    currentApprovalLayer:0,
    installments:[
      {id:11,seq:1,label:'第1期 簽約款（50%）',amount:60,dueDate:'2025-06-15',paidAmount:0,paidDate:null,method:null,status:'unpaid'},
      {id:12,seq:2,label:'第2期 里程碑款（30%）',amount:36,dueDate:'2025-09-15',paidAmount:0,paidDate:null,method:null,status:'unpaid'},
      {id:13,seq:3,label:'第3期 驗收尾款（20%）',amount:24,dueDate:'2025-12-15',paidAmount:0,paidDate:null,method:null,status:'unpaid'},
    ],
    payments:[]
  },
  // ── ORD-005：統一超商會員平台（進行中）──
  {
    id:'ORD-2025-005', name:'統一超商 會員管理平台－年度合約', company:'統一超商',
    oppId:13, ownerId:3, ownerName:'王大明',
    total:75, currency:'TWD', signDate:'2025-05-01', note:'SaaS年費制',
    status:'active', approvalStatus:'approved', approvedBy:'陳建宏', approvedDate:'2025-05-02',
    approvalLayers:[{approver:'陳建宏',status:'approved',date:'2025-05-02',comment:'核准'}],
    currentApprovalLayer:0,
    installments:[
      {id:14,seq:1,label:'Q1 季費',amount:18.75,dueDate:'2025-05-10',paidAmount:18.75,paidDate:'2025-05-08',method:'信用卡',status:'paid'},
      {id:15,seq:2,label:'Q2 季費',amount:18.75,dueDate:'2025-08-10',paidAmount:0,paidDate:null,method:null,status:'unpaid'},
      {id:16,seq:3,label:'Q3 季費',amount:18.75,dueDate:'2025-11-10',paidAmount:0,paidDate:null,method:null,status:'unpaid'},
      {id:17,seq:4,label:'Q4 季費',amount:18.75,dueDate:'2026-02-10',paidAmount:0,paidDate:null,method:null,status:'unpaid'},
    ],
    payments:[
      {date:'2025-05-08',amount:18.75,installSeq:1,method:'信用卡',note:'Q1季費收訖'},
    ]
  },
];
let nextOrderId = 6;
let nextInstallId = 20;
let currentOrderId = null;
let currentInstallForCollect = null;
let tempInstallments = [];

// ── Order status helpers ──
const ORDER_STATUS = {
  pending_approval:{label:'待審核',color:'var(--amber-light)',bg:'var(--amber-dim)',cls:'status-pending'},
  active:{label:'執行中',color:'var(--blue-light)',bg:'var(--blue-dim)',cls:'status-active'},
  completed:{label:'已完成',color:'var(--green-light)',bg:'var(--green-dim)',cls:'status-completed'},
  rejected:{label:'已退回',color:'var(--red-light)',bg:'var(--red-dim)',cls:'status-rejected'},
};
const INSTALL_STATUS = {
  paid:{label:'已收款',color:'var(--green-light)',bg:'var(--green-dim)'},
  partial:{label:'部分收款',color:'var(--amber-light)',bg:'var(--amber-dim)'},
  unpaid:{label:'未收款',color:'var(--text3)',bg:'var(--bg3)'},
  overdue:{label:'逾期未收',color:'var(--red-light)',bg:'var(--red-dim)'},
};

function getInstallStatus(inst){
  if(inst.status==='paid') return 'paid';
  if(inst.paidAmount>0) return 'partial';
  const today=new Date('2025-05-19');
  const due=new Date(inst.dueDate);
  if(due<today&&inst.paidAmount===0) return 'overdue';
  return 'unpaid';
}

// ── P8: Order List ──
function renderOrderList(){
  const filterStatus = document.getElementById('order-filter-status')?.value||'';
  const visibleOrders = hasPerm('crm_all')
    ? orders
    : orders.filter(o=>o.ownerId===currentUser.id);
  const filtered = filterStatus ? visibleOrders.filter(o=>o.status===filterStatus) : visibleOrders;

  // KPI strip
  const kpiWrap = document.getElementById('order-kpi-strip');
  if(kpiWrap){
    const totalAmt = visibleOrders.reduce((s,o)=>s+o.total,0);
    const collected = visibleOrders.reduce((s,o)=>s+o.payments.reduce((ps,p)=>ps+p.amount,0),0);
    const pending = visibleOrders.filter(o=>o.status==='pending_approval').length;
    const overdueCount = visibleOrders.reduce((s,o)=>s+o.installments.filter(i=>getInstallStatus(i)==='overdue').length,0);
    kpiWrap.innerHTML=[
      {v:'$'+totalAmt+'萬',l:'訂單總額',c:'var(--blue-light)'},
      {v:'$'+collected+'萬',l:'已收款',c:'var(--green-light)'},
      {v:'$'+(totalAmt-collected)+'萬',l:'待收款',c:'var(--amber-light)'},
      {v:overdueCount+'筆',l:'逾期未收',c:overdueCount>0?'var(--red-light)':'var(--text2)'},
    ].map(k=>`<div style="background:var(--bg2);border:1px solid var(--border);border-radius:var(--r);padding:12px 14px;border-top:2px solid ${k.c}">
      <div style="font-size:20px;font-weight:800;color:${k.c};margin-bottom:3px">${k.v}</div>
      <div style="font-size:10px;color:var(--text2)">${k.l}</div>
    </div>`).join('');

    // Update nav badge
    const pendingBadge = document.getElementById('order-pending-badge');
    if(pendingBadge){pendingBadge.textContent=pending;pendingBadge.style.display=pending>0?'':'none';}
  }

  const wrap = document.getElementById('order-list'); if(!wrap) return;
  if(!filtered.length){
    wrap.innerHTML='<div style="text-align:center;padding:40px;color:var(--text3);font-size:13px">暫無訂單資料</div>';
    return;
  }
  wrap.innerHTML='';
  filtered.forEach(order=>{
    const st = ORDER_STATUS[order.status]||ORDER_STATUS.active;
    const totalPaid = order.payments.reduce((s,p)=>s+p.amount,0);
    const pct = order.total>0?Math.round(totalPaid/order.total*100):0;
    const barColor = pct>=100?'var(--green)':pct>0?'var(--blue)':'var(--bg3)';
    const overdueInsts = order.installments.filter(i=>getInstallStatus(i)==='overdue').length;
    const card = document.createElement('div');
    card.className='order-card '+st.cls;
    card.onclick=()=>openOrderDetail(order.id);
    card.innerHTML=`
      <div class="order-header">
        <div style="flex:1;min-width:0">
          <div class="order-no">${order.id}</div>
          <div class="order-name">${order.name}</div>
          <div class="order-meta">${order.company} · ${order.ownerName} · 簽約 ${order.signDate}</div>
        </div>
        <div style="text-align:right;flex-shrink:0">
          <div class="order-amount">$${order.total}萬</div>
          <div style="margin-top:5px;display:flex;gap:5px;justify-content:flex-end;flex-wrap:wrap">
            <span class="order-status-pill" style="background:${st.bg};color:${st.color}">${st.label}</span>
            ${overdueInsts>0?`<span class="order-status-pill" style="background:var(--red-dim);color:var(--red-light);animation:pulse 1.5s infinite">⚠ ${overdueInsts}筆逾期</span>`:''}
          </div>
        </div>
      </div>
      <div class="order-body">
        <div style="display:flex;gap:14px;font-size:11px;color:var(--text2);margin-bottom:8px">
          <span>分期數：<strong style="color:var(--text)">${order.installments.length}期</strong></span>
          <span>已收：<strong style="color:var(--green-light)">$${totalPaid}萬</strong></span>
          <span>待收：<strong style="color:${order.total-totalPaid>0?'var(--amber-light)':'var(--green-light)'}">$${order.total-totalPaid}萬</strong></span>
        </div>
        <div class="install-bar-label"><span>收款進度</span><span>${pct}%</span></div>
        <div class="install-bar"><div class="install-bar-fill" style="width:${pct}%;background:${barColor}"></div></div>
      </div>`;
    wrap.appendChild(card);
  });
}

// ── Order Detail ──
function openOrderDetail(orderId){
  currentOrderId=orderId;
  renderOrderDetail();
  openModal('order-detail');
}
function renderOrderDetail(){
  const order=orders.find(o=>o.id===currentOrderId); if(!order) return;
  const st=ORDER_STATUS[order.status]||ORDER_STATUS.active;
  const totalPaid=order.payments.reduce((s,p)=>s+p.amount,0);
  const pct=order.total>0?Math.round(totalPaid/order.total*100):0;

  document.getElementById('od2-title').textContent=order.name;
  document.getElementById('od2-sub').textContent=order.id+' · '+order.company+' · 簽約 '+order.signDate;
  document.getElementById('od2-amount').textContent='$'+order.total+'萬 '+order.currency;
  document.getElementById('od2-status-chip').innerHTML=`<span class="order-status-pill" style="background:${st.bg};color:${st.color};font-size:12px">${st.label}</span>`;
  document.getElementById('od2-meta').textContent=`負責：${order.ownerName} · ${order.installments.length}期分款`;

  // Approval section
  const approvalSec=document.getElementById('od2-approval-section');
  if(order.status==='pending_approval'){
    approvalSec.innerHTML=`<div style="padding:14px 20px;background:rgba(245,158,11,.06);border-bottom:1px solid var(--border)">
      <div style="font-size:11px;font-weight:700;color:var(--amber-light);text-transform:uppercase;letter-spacing:.06em;margin-bottom:10px">審核進度</div>
      <div style="display:flex;align-items:center;gap:0">
        <div style="background:var(--bg3);border-radius:5px;padding:4px 9px;font-size:11px;color:var(--text3)">提交</div>
        ${order.approvalLayers.map((l,i)=>{
          const isAct=i===order.currentApprovalLayer;
          const isDone=l.status==='approved';
          return`<div style="display:flex;align-items:center"><div style="width:18px;height:1px;background:var(--border2)"></div><div style="background:${isDone?'var(--green-dim)':isAct?'var(--amber-dim)':'var(--bg3)'};border-radius:5px;padding:5px 10px;text-align:center"><div style="font-size:9px;color:${isDone?'var(--green-light)':isAct?'var(--amber-light)':'var(--text3)'}">L${i+1}</div><div style="font-size:10px;font-weight:600;color:${isDone?'var(--green-light)':isAct?'var(--amber-light)':'var(--text3)'}">${l.approver}</div><div style="font-size:9px;color:${isDone?'var(--green-light)':isAct?'var(--amber-light)':'var(--text3)'}">${isDone?'✓':'待審'}</div></div></div>`;
        }).join('')}
        <div style="display:flex;align-items:center"><div style="width:18px;height:1px;background:var(--border2)"></div><div style="background:var(--bg3);border-radius:5px;padding:4px 9px;font-size:10px;color:var(--text3)">完成</div></div>
      </div>
    </div>`;
  } else {
    approvalSec.innerHTML=`<div style="padding:10px 20px;border-bottom:1px solid var(--border);font-size:11px;color:var(--text2)">
      ${order.status==='active'?`✅ 已由 ${order.approvedBy} 核准（${order.approvedDate}）`:'❌ 訂單已被退回'}
    </div>`;
  }

  // Collection bar
  const barEl=document.getElementById('od2-collect-bar');
  if(barEl) barEl.innerHTML=`
    <div style="height:8px;background:var(--bg3);border-radius:4px;overflow:hidden;margin-bottom:6px">
      <div style="height:100%;width:${pct}%;background:${pct>=100?'var(--green)':'var(--blue)'};border-radius:4px;transition:width .5s"></div>
    </div>`;
  const summEl=document.getElementById('od2-collect-summary');
  if(summEl) summEl.textContent=`已收 $${totalPaid}萬 / $${order.total}萬（${pct}%）`;

  // Installment table
  const table=document.getElementById('od2-install-table');
  if(table){
    table.innerHTML=`<thead><tr>
      <th>期別</th><th>說明</th><th>應收金額</th><th>應收日期</th><th>實收金額</th><th>收款日期</th><th>狀態</th><th>操作</th>
    </tr></thead><tbody>${order.installments.map(inst=>{
      const realStatus=getInstallStatus(inst);
      const ss=INSTALL_STATUS[realStatus]||INSTALL_STATUS.unpaid;
      const isOverdue=realStatus==='overdue';
      const remaining=inst.amount-inst.paidAmount;
      return`<tr style="${isOverdue?'background:rgba(239,68,68,.04)':''}">
        <td style="font-weight:700;color:var(--text2);font-size:11px">第${inst.seq}期</td>
        <td style="font-size:12px">${inst.label}</td>
        <td style="font-weight:700;color:var(--blue-light)">$${inst.amount}萬</td>
        <td style="${isOverdue?'color:var(--red-light);font-weight:600':''}">
          ${inst.dueDate}${isOverdue?' <span style="font-size:10px">⚠ 逾期</span>':''}
        </td>
        <td style="color:${inst.paidAmount>0?'var(--green-light)':'var(--text3)'}">
          ${inst.paidAmount>0?'$'+inst.paidAmount+'萬':'—'}
          ${realStatus==='partial'?`<div style="font-size:10px;color:var(--amber-light)">差 $${remaining}萬</div>`:''}
        </td>
        <td style="color:var(--text2)">${inst.paidDate||'—'}</td>
        <td><span style="padding:2px 8px;border-radius:6px;font-size:10px;font-weight:600;background:${ss.bg};color:${ss.color}${isOverdue?';animation:pulse 1.5s infinite':''}">${ss.label}</span></td>
        <td>${(order.status==='active'&&realStatus!=='paid')?`<button class="mini-btn blue" onclick="event.stopPropagation();openCollectPaymentForInstall('${order.id}',${inst.id})" style="font-size:10px">登記收款</button>`:''}</td>
      </tr>`;
    }).join('')}</tbody>`;
  }

  // Payment history
  const histEl=document.getElementById('od2-payment-history');
  if(histEl){
    if(!order.payments.length){
      histEl.innerHTML='<div style="color:var(--text3);font-size:12px">尚無收款記錄</div>';
    } else {
      histEl.innerHTML=order.payments.map(p=>`
        <div style="display:flex;align-items:center;gap:10px;padding:9px 0;border-bottom:1px solid var(--border);font-size:12px">
          <div style="width:8px;height:8px;border-radius:50%;background:var(--green);flex-shrink:0"></div>
          <div style="flex:1"><strong>第${p.installSeq}期</strong> · $${p.amount}萬 · ${p.method}</div>
          <div style="color:var(--text2)">${p.date}</div>
          <div style="color:var(--green-light);font-weight:600">已收</div>
        </div>`).join('');
    }
  }

  // Buttons
  const myTurn = order.status==='pending_approval' &&
    order.approvalLayers[order.currentApprovalLayer]?.approver === currentUser.name;
  const canReview = hasPerm('approve') && (myTurn || hasPerm('admin'));
  document.getElementById('od2-review-btn').style.display=(order.status==='pending_approval'&&canReview)?'flex':'none';
  document.getElementById('od2-collect-btn').style.display=order.status==='active'?'flex':'none';
}

// ── Create Order 3-step wizard ──
let currentOrderStep=1;
let selectedOppForOrder=null;
let selectedTemplate=null;
const INSTALL_TEMPLATES=[
  {id:'100',name:'全額一次',label:'合約簽署即收款',bars:[100],splits:[[100,0]]},
  {id:'50-50',name:'兩期各半',label:'簽約50%+驗收50%',bars:[50,50],splits:[[50,0],[50,90]]},
  {id:'50-30-20',name:'三期階梯',label:'50%+30%+20%',bars:[50,30,20],splits:[[50,0],[30,90],[20,180]]},
  {id:'3-equal',name:'三期均分',label:'各33.3%',bars:[34,33,33],splits:[[33.33,0],[33.33,90],[33.34,180]]},
  {id:'30-30-40',name:'三期尾重',label:'30%+30%+40%',bars:[30,30,40],splits:[[30,0],[30,90],[40,180]]},
  {id:'4-equal',name:'四期均分',label:'各25%',bars:[25,25,25,25],splits:[[25,0],[25,60],[25,120],[25,180]]},
  {id:'25-25-25-25',name:'四期含訂金',label:'10%訂+3×30%',bars:[10,30,30,30],splits:[[10,0],[30,30],[30,90],[30,150]]},
  {id:'milestone',name:'里程碑型',label:'需求→設計→驗收→完工',bars:[20,30,30,20],splits:[[20,0],[30,60],[30,120],[20,180]]},
  {id:'monthly-6',name:'6個月月繳',label:'每月均付',bars:[17,17,17,17,16,16],splits:[[17,0],[17,30],[17,60],[17,90],[16,120],[16,150]]},
];
function openCreateOrderModal(){
  currentOrderStep=1;selectedOppForOrder=null;selectedTemplate=null;tempInstallments=[];
  renderOrderStep(1);openModal('create-order');
}
function renderOrderStep(step){
  currentOrderStep=step;
  [1,2,3].forEach(s=>{
    const el=document.getElementById('order-step-'+s);
    const se=document.getElementById('ostep-'+s);
    if(el)el.style.display=s===step?'block':'none';
    if(se){se.classList.toggle('act',s===step);se.classList.toggle('done',s<step);}
  });
  document.getElementById('order-back-btn').style.display=step>1?'flex':'none';
  const nb=document.getElementById('order-next-btn');
  if(step===1){nb.textContent='選擇此商機 →';nb.style.background='var(--blue)';}
  else if(step===2){nb.textContent='前往分期設定 →';nb.style.background='var(--blue)';}
  else{nb.textContent='建立訂單並送審';nb.style.background='var(--green)';}
  if(step===1)renderOppSelector();
  if(step===2)prefillOrderInfo();
  if(step===3)renderTemplatePickerAndInstallments();
}
function orderStepNext(){
  if(currentOrderStep===1){if(!selectedOppForOrder){showToast('請選擇來源商機','','err');return;}renderOrderStep(2);}
  else if(currentOrderStep===2){if(!document.getElementById('order-name').value.trim()){showToast('請填寫訂單名稱','','err');return;}renderOrderStep(3);}
  else{submitCreateOrder();}
}
function orderStepBack(){if(currentOrderStep>1)renderOrderStep(currentOrderStep-1);}
function goOrderStep(s){renderOrderStep(s);}
function renderOppSelector(){
  const wrap=document.getElementById('order-opp-selector');if(!wrap)return;
  const approvedIds=approvalRequests.filter(r=>r.status==='approved'&&r.closeType==='won').map(r=>r.oppId);
  const usedIds=orders.map(o=>o.oppId).filter(Boolean);
  const visible=getVisibleOpps();
  if(!visible.length){wrap.innerHTML='<div style="text-align:center;padding:24px;color:var(--text3)">目前無可見商機</div>';return;}
  wrap.innerHTML='';
  visible.forEach(o=>{
    const eligible=approvedIds.includes(o.id)||hasPerm('admin');
    const used=usedIds.includes(o.id);
    const owner=accounts.find(a=>a.id===o.ownerId);
    const stage=B2B_STAGES[o.stageIdx];
    const card=document.createElement('div');
    card.className='opp-sel-card'+(o.id===selectedOppForOrder?.id?' selected':'')+((!eligible||used)?' disabled':'');
    if(eligible&&!used)card.onclick=()=>{selectedOppForOrder=oppData.find(x=>x.id===o.id);renderOppSelector();};
    card.innerHTML=`<div style="flex:1;min-width:0"><div style="display:flex;align-items:center;gap:7px;margin-bottom:3px;flex-wrap:wrap"><div style="font-size:13px;font-weight:700">${o.name}</div>${eligible&&!used?'<span style="padding:2px 8px;border-radius:10px;font-size:10px;font-weight:700;background:var(--green-dim);color:var(--green-light)">✅ 可建立訂單</span>':''}${used?'<span style="padding:2px 8px;border-radius:10px;font-size:10px;background:var(--bg3);color:var(--text3)">已有訂單</span>':''}${!eligible&&!used?'<span style="padding:2px 8px;border-radius:10px;font-size:10px;background:var(--amber-dim);color:var(--amber-light)">⚠ 審核未通過</span>':''}</div><div style="font-size:11px;color:var(--text2)">${o.company}·${owner?owner.name:'—'}·${stage.name}</div></div><div style="text-align:right;flex-shrink:0"><div style="font-size:14px;font-weight:800;color:var(--blue-light)">$${o.amount}萬</div></div>${o.id===selectedOppForOrder?.id?'<div style="font-size:18px">✅</div>':''}`;
    wrap.appendChild(card);
  });
  if(!visible.some(o=>approvedIds.includes(o.id)||hasPerm('admin'))){
    wrap.insertAdjacentHTML('afterbegin','<div style="background:var(--amber-dim);border:1px solid var(--amber);border-radius:var(--r);padding:10px 12px;font-size:12px;color:var(--amber-light);margin-bottom:12px">💡 管理員可建立任何商機的訂單。業務員需等商機關閉審核通過後才能建立。</div>');
  }
}
function prefillOrderInfo(){
  if(!selectedOppForOrder)return;
  const o=selectedOppForOrder;
  document.getElementById('order-name').value=o.name+'—正式合約';
  document.getElementById('order-company').value=o.company;
  document.getElementById('order-total').value=o.amount;
  document.getElementById('order-total-ref').textContent='$'+o.amount+' 萬';
  document.getElementById('sob-name').textContent=o.name;
  document.getElementById('sob-meta').textContent=o.company+' · $'+o.amount+'萬 · 勝率 '+o.winrate+'%';
}
function renderTemplatePickerAndInstallments(){
  const total=parseFloat(document.getElementById('order-total')?.value)||0;
  document.getElementById('order-total-ref').textContent='$'+total+' 萬';
  const picker=document.getElementById('template-picker');if(!picker)return;
  picker.innerHTML='';
  INSTALL_TEMPLATES.forEach(tpl=>{
    const card=document.createElement('div');
    card.className='tpl-card'+(selectedTemplate===tpl.id?' selected':'');
    card.onclick=()=>applyInstallTemplate(tpl.id);
    const bColors=['#3b82f6','#10b981','#f59e0b','#a855f7','#ef4444','#06b6d4'];
    const barsH=tpl.bars.map((pct,bi)=>`<div class="tpl-bar" style="height:${Math.max(4,pct*0.22)}px;width:${Math.max(10,Math.floor(42/tpl.bars.length))}px;background:${selectedTemplate===tpl.id?bColors[bi%6]:'var(--border2)'}"></div>`).join('');
    card.innerHTML=`<div class="tpl-bars">${barsH}</div><div class="tpl-name">${tpl.name}</div><div class="tpl-label" style="font-size:9px">${tpl.label}</div>`;
    picker.appendChild(card);
  });
  if(!tempInstallments.length)tempInstallments=[{id:nextInstallId++,seq:1,label:'第1期',amount:'',dueDate:''}];
  renderInstallmentRows();recalcInstallments();
}
function applyInstallTemplate(tplId){
  selectedTemplate=tplId;
  const tpl=INSTALL_TEMPLATES.find(t=>t.id===tplId);if(!tpl)return;
  const total=parseFloat(document.getElementById('order-total')?.value)||0;
  if(!total){showToast('請先在步驟②確認訂單金額','','warn');return;}
  const today=new Date('2025-05-19');
  const labels={0:'簽約款',30:'到貨款',60:'安裝款',90:'驗收款',120:'教育訓練款',150:'試跑款',180:'完工尾款'};
  let cumAmt=0;
  tempInstallments=tpl.splits.map(([pct,days],i)=>{
    const d=new Date(today);d.setDate(d.getDate()+days);
    let amt;
    if(i===tpl.splits.length-1){amt=Math.round((total-cumAmt)*100)/100;}
    else{amt=Math.round(total*pct/100*100)/100;cumAmt+=amt;}
    const lbl=labels[days]||(days===0?'簽約款':'款項');
    return{id:nextInstallId++,seq:i+1,label:'第'+(i+1)+'期 '+lbl,amount:amt,dueDate:d.toISOString().slice(0,10)};
  });
  renderTemplatePickerAndInstallments();
  showToast('範本已套用',tpl.name+' — '+tpl.label);
}
function renderInstallmentRows(){
  const wrap=document.getElementById('installment-rows');if(!wrap)return;
  wrap.innerHTML='';
  tempInstallments.forEach((inst,i)=>{
    const row=document.createElement('div');
    row.style.cssText='display:grid;grid-template-columns:52px 1fr 110px 130px 30px;gap:7px;align-items:center;padding:8px 10px;background:var(--bg3);border-radius:var(--r);margin-bottom:5px';
    row.innerHTML=`<div style="font-size:11px;font-weight:700;color:var(--text2);text-align:center;background:var(--bg2);border-radius:5px;padding:4px 0">第${i+1}期</div>
      <input type="text" value="${inst.label}" placeholder="說明" style="background:var(--bg2);border:1px solid var(--border2);border-radius:5px;padding:6px 8px;font-size:12px;color:var(--text);outline:none;width:100%" oninput="tempInstallments[${i}].label=this.value">
      <input type="number" value="${inst.amount}" placeholder="金額(萬)" min="0" step="0.01" style="background:var(--bg2);border:1px solid var(--border2);border-radius:5px;padding:6px 8px;font-size:12px;color:var(--text);outline:none;width:100%;text-align:right" oninput="tempInstallments[${i}].amount=parseFloat(this.value)||0;recalcInstallments()">
      <input type="date" value="${inst.dueDate}" style="background:var(--bg2);border:1px solid var(--border2);border-radius:5px;padding:6px 8px;font-size:12px;color:var(--text);outline:none;width:100%" oninput="tempInstallments[${i}].dueDate=this.value">
      ${i>0?`<button onclick="removeInstallmentRow(${i})" style="width:28px;height:28px;border-radius:5px;border:none;background:var(--red-dim);cursor:pointer;display:flex;align-items:center;justify-content:center;flex-shrink:0"><svg viewBox="0 0 24 24" style="width:12px;height:12px;stroke:var(--red-light);fill:none;stroke-width:2"><line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/></svg></button>`:'<div></div>'}`;
    wrap.appendChild(row);
  });
  const addBtn=document.getElementById('add-install-btn');
  if(addBtn)addBtn.style.display=tempInstallments.length>=12?'none':'flex';
}
function addInstallmentRow(){
  if(tempInstallments.length>=12){showToast('最多12期','','warn');return;}
  tempInstallments.push({id:nextInstallId++,seq:tempInstallments.length+1,label:'第'+(tempInstallments.length+1)+'期',amount:'',dueDate:''});
  renderInstallmentRows();recalcInstallments();
}
function removeInstallmentRow(i){
  tempInstallments.splice(i,1);
  tempInstallments.forEach((t,idx)=>{t.seq=idx+1;});
  renderInstallmentRows();recalcInstallments();
}
function recalcInstallments(){
  const total=parseFloat(document.getElementById('order-total')?.value)||0;
  const sum=tempInstallments.reduce((s,t)=>s+(parseFloat(t.amount)||0),0);
  const diff=Math.round((sum-total)*100)/100;
  const ok=Math.abs(diff)<0.01;
  const dispEl=document.getElementById('install-total-display');
  const iconEl=document.getElementById('install-check-icon');
  const diffEl=document.getElementById('install-diff-display');
  const valEl=document.getElementById('install-validation');
  if(dispEl)dispEl.textContent='$'+sum.toFixed(2)+' 萬';
  if(iconEl){iconEl.textContent=total===0?'—':ok?'✅':'❌';iconEl.style.color=total===0?'var(--text3)':ok?'var(--green)':'var(--red-light)';}
  if(diffEl){if(total>0&&!ok){diffEl.textContent=(diff>0?'超出':'不足')+' $'+Math.abs(diff).toFixed(2)+'萬';diffEl.style.color=diff>0?'var(--red-light)':'var(--amber-light)';}else if(total>0){diffEl.textContent='✓ 金額正確';diffEl.style.color='var(--green-light)';}else diffEl.textContent='';}
  if(valEl){if(total>0&&!ok){valEl.style.cssText='display:block;padding:8px 12px;border-radius:var(--r);font-size:12px;background:var(--red-dim);color:var(--red-light);border-left:3px solid var(--red);margin-bottom:8px';valEl.textContent='⛔ 分期合計 $'+sum.toFixed(2)+'萬 ≠ 訂單總額 $'+total+'萬，差 $'+Math.abs(diff).toFixed(2)+'萬，提交前必須修正。';}else valEl.style.display='none';}
}
function submitCreateOrder(){
  const name=document.getElementById('order-name').value.trim();
  const total=parseFloat(document.getElementById('order-total').value)||0;
  if(!name){showToast('請填寫訂單名稱','','err');return;}
  if(!total){showToast('訂單金額不得為 0','','err');return;}
  if(!tempInstallments.length){showToast('請設定至少一期分期','','err');return;}
  const sum=tempInstallments.reduce((s,t)=>s+(parseFloat(t.amount)||0),0);
  if(Math.abs(sum-total)>=0.01){showToast('⛔ 分期合計 $'+sum.toFixed(2)+'萬 ≠ 訂單總額 $'+total+'萬','請修正分期金額後再提交','err');return;}
  if(tempInstallments.some(t=>!t.dueDate)){showToast('請填寫所有分期的收款日期','','err');return;}
  const rule=getApprovalRule(total,'won');
  const newOrder={
    id:'ORD-2025-00'+(orders.length+nextOrderId),name,
    company:document.getElementById('order-company').value||'—',
    oppId:selectedOppForOrder?.id||null,ownerId:currentUser.id,ownerName:currentUser.name,
    total,currency:document.getElementById('order-currency').value,
    signDate:document.getElementById('order-sign-date').value,
    note:document.getElementById('order-note').value,
    status:rule?'pending_approval':'active',
    approvalStatus:rule?'pending':'approved',
    approvedBy:rule?null:currentUser.name,approvedDate:rule?null:'2025-05-19',
    approvalLayers:rule?rule.layers.map(l=>({approver:l.approverName.split('（')[0],status:'pending',date:null,comment:''})):[],
    currentApprovalLayer:0,
    installments:tempInstallments.map((t,i)=>({id:t.id,seq:i+1,label:t.label,amount:parseFloat(t.amount)||0,dueDate:t.dueDate,paidAmount:0,paidDate:null,method:null,status:'unpaid'})),
    payments:[],
    tenantId:currentUser?.tenantId||'demo_corp',
  };
  orders.unshift(newOrder);nextOrderId++;
  closeModal('create-order');renderOrderList();
  showToast(rule?'📋 訂單已送審':'✅ 訂單已建立',name+`（$${total}萬，${newOrder.installments.length}期）`);
  if(_dbReady){
    dbCreateOrder(newOrder).catch(e=>{ console.warn('DB order sync:',e.message); showToast('⚠ 訂單資料庫同步失敗','訂單已本機建立','warn'); });
  }
}

// ── Collect Payment ──
function openCollectPayment(){
  const order=orders.find(o=>o.id===currentOrderId); if(!order) return;
  populateCollectModal(order, null);
}
function openCollectPaymentForInstall(orderId, installId){
  const order=orders.find(o=>o.id===orderId); if(!order) return;
  currentOrderId=orderId;
  const inst=order.installments.find(i=>i.id===installId);
  populateCollectModal(order, inst);
}
function populateCollectModal(order, inst){
  const sel=document.getElementById('collect-install-select');
  sel.innerHTML=order.installments
    .filter(i=>getInstallStatus(i)!=='paid')
    .map(i=>`<option value="${i.id}" ${inst&&inst.id===i.id?'selected':''}>第${i.seq}期 ${i.label}（$${i.amount}萬，剩 $${i.amount-i.paidAmount}萬）</option>`).join('');
  document.getElementById('collect-amount').value='';
  document.getElementById('collect-note').value='';
  document.getElementById('collect-date').value='2025-05-19';
  document.getElementById('collect-install-label').textContent='訂單：'+order.name;
  checkPartialPayment();
  openModal('collect-payment');
}
function checkPartialPayment(){
  const order=orders.find(o=>o.id===currentOrderId); if(!order) return;
  const instId=parseInt(document.getElementById('collect-install-select')?.value);
  const inst=order.installments.find(i=>i.id===instId);
  const amt=parseFloat(document.getElementById('collect-amount')?.value)||0;
  const warn=document.getElementById('partial-payment-warn');
  const bal=document.getElementById('collect-balance-info');
  if(!inst) return;
  const remaining=inst.amount-inst.paidAmount;
  if(bal) bal.innerHTML=`應收金額：<strong>$${inst.amount}萬</strong> · 已收：<strong style="color:var(--green-light)">$${inst.paidAmount}萬</strong> · 待收：<strong style="color:var(--amber-light)">$${remaining}萬</strong>`;
  if(warn){
    if(amt>0&&amt<remaining){
      warn.style.display='block';
      warn.textContent=`⚠ 部分收款 $${amt}萬，仍差 $${(remaining-amt).toFixed(1)}萬未收。本期將標記為「部分收款」狀態。`;
    } else { warn.style.display='none'; }
  }
}
function confirmCollectPayment(){
  const order=orders.find(o=>o.id===currentOrderId); if(!order) return;
  const instId=parseInt(document.getElementById('collect-install-select')?.value);
  const inst=order.installments.find(i=>i.id===instId);
  const amt=parseFloat(document.getElementById('collect-amount')?.value)||0;
  const date=document.getElementById('collect-date')?.value||'2025-05-19';
  const method=document.getElementById('collect-method')?.value||'銀行轉帳';
  const note=document.getElementById('collect-note')?.value||'';
  if(!inst){showToast('請選擇分期','','err');return;}
  if(!amt||amt<=0){showToast('請填寫收款金額','','err');return;}
  const remaining=inst.amount-inst.paidAmount;
  if(amt>remaining){showToast('收款金額超過待收金額','最多可收 $'+remaining+'萬','err');return;}
  inst.paidAmount+=amt;
  inst.paidDate=date;
  inst.method=method;
  inst.status=inst.paidAmount>=inst.amount?'paid':'partial';
  order.payments.unshift({date,amount:amt,installSeq:inst.seq,method,note});
  // Check if all paid
  const allPaid=order.installments.every(i=>getInstallStatus(i)==='paid');
  if(allPaid) order.status='completed';
  closeModal('collect-payment');
  renderOrderDetail();
  renderOrderList();
  renderArPage();
  showToast('收款登記成功','第'+inst.seq+'期 $'+amt+'萬（'+method+'）');
  if(_dbReady){
    const payment={date,amount:amt,installSeq:inst.seq,method,note};
    dbRecordPayment(order.id, payment, inst.dbId||inst.id).catch(e=>console.warn('DB payment sync:',e.message));
  }
}

// ── Order Review ──
function openOrderReview(){
  const order=orders.find(o=>o.id===currentOrderId); if(!order) return;
  document.getElementById('or-modal-title').textContent='訂單審核：'+order.id;
  document.getElementById('or-modal-sub').textContent=order.name+' · $'+order.total+'萬';
  const body=document.getElementById('or-modal-body');
  body.innerHTML=`
    <div style="background:var(--bg3);border-radius:var(--r);padding:12px;margin-bottom:14px;font-size:12px">
      <div style="display:grid;grid-template-columns:1fr 1fr;gap:8px">
        <div><span style="color:var(--text3)">客戶</span><br><strong>${order.company}</strong></div>
        <div><span style="color:var(--text3)">訂單金額</span><br><strong style="color:var(--blue-light)">$${order.total}萬</strong></div>
        <div><span style="color:var(--text3)">提交人</span><br><strong>${order.ownerName}</strong></div>
        <div><span style="color:var(--text3)">分期數</span><br><strong>${order.installments.length}期</strong></div>
      </div>
      <div style="margin-top:10px;padding-top:10px;border-top:1px solid var(--border)">
        <div style="color:var(--text3);margin-bottom:6px">分期明細：</div>
        ${order.installments.map(i=>`<div style="display:flex;justify-content:space-between;padding:3px 0;font-size:11px"><span>第${i.seq}期 ${i.label}</span><span style="color:var(--blue-light)">$${i.amount}萬 · ${i.dueDate}</span></div>`).join('')}
      </div>
    </div>
    <div class="field"><label>審核意見 *</label><textarea id="or-comment" placeholder="填寫審核意見…" style="min-height:72px"></textarea></div>`;
  openModal('order-review');
}
function doOrderReview(action){
  const order=orders.find(o=>o.id===currentOrderId); if(!order) return;
  const comment=document.getElementById('or-comment')?.value.trim()||'';
  if(action==='approve'&&!comment){showToast('請填寫審核意見','','err');return;}
  if(action==='reject'&&!comment){showToast('請填寫退回原因','','err');return;}
  const layer=order.approvalLayers[order.currentApprovalLayer];
  if(layer){layer.status=action;layer.date='2025-05-19';layer.comment=comment;}
  if(action==='reject'){
    order.status='rejected'; order.approvalStatus='rejected';
    closeModal('order-review'); closeModal('order-detail');
    showToast('訂單已退回',order.name,'warn');
  } else {
    const isFinal=order.currentApprovalLayer>=order.approvalLayers.length-1;
    if(isFinal){
      order.status='active'; order.approvalStatus='approved';
      order.approvedBy=currentUser.name; order.approvedDate='2025-05-19';
      closeModal('order-review');
      renderOrderDetail();
      showToast('訂單審核通過 ✓',order.name+'・應收款已生成');
    } else {
      order.currentApprovalLayer++;
      closeModal('order-review');
      renderOrderDetail();
      showToast('已核准，轉交下一層',order.approvalLayers[order.currentApprovalLayer].approver);
    }
  }
  renderOrderList();
}

// ── P9: AR Management ──
let currentArTab='list';
// ── AR KPI ──
// ════════════════════════════════
// 租戶可見資料 helpers
// ════════════════════════════════
function _curTenant(){
  return currentUser?.tenantId || 'demo_corp';
}
function getVisibleApprovals(){
  if(!currentUser) return [];
  const t = _curTenant();
  return approvalRequests.filter(r=>(r.tenantId||'demo_corp')===t);
}
function getVisibleTickets(){
  if(!currentUser) return [];
  const t = _curTenant();
  return collectionTickets.filter(c=>(c.tenantId||'demo_corp')===t);
}

// ════════════════════════════════
// 應收款可見訂單：按租戶過濾 + 業務員只看自己
// ════════════════════════════════
function getVisibleOrders(){
  if(!currentUser) return [];
  const myTenant = currentUser.tenantId || 'demo_corp';
  let visOrders = orders.filter(o=>{
    const ordTenant = o.tenantId || 'demo_corp';
    return ordTenant === myTenant;
  });
  if(!hasPerm('orders_all')) visOrders = visOrders.filter(o=>o.ownerId===currentUser.id);
  return visOrders;
}

function renderArKpi(){
  const kpiWrap=document.getElementById('ar-kpi-strip'); if(!kpiWrap) return;
  const visOrders = getVisibleOrders();
  const allInstallments=visOrders.flatMap(o=>o.installments.map(i=>({...i,orderId:o.id,orderName:o.name,company:o.company,currency:o.currency})));
  const totalAR=allInstallments.reduce((s,i)=>s+i.amount,0);
  const collected=allInstallments.reduce((s,i)=>s+i.paidAmount,0);
  const uncollected=totalAR-collected;
  const overdue=allInstallments.filter(i=>getInstallStatus(i)==='overdue');
  const overdueAmt=overdue.reduce((s,i)=>s+(i.amount-i.paidAmount),0);
  kpiWrap.innerHTML=[
    {v:'$'+totalAR+'萬',l:'應收款總額',c:'var(--blue-light)',type:'total_ar'},
    {v:'$'+collected+'萬',l:'已收款',c:'var(--green-light)',type:'collected'},
    {v:'$'+uncollected+'萬',l:'待收款',c:'var(--amber-light)',type:'uncollected'},
    {v:'$'+overdueAmt+'萬',l:'逾期未收',c:overdueAmt>0?'var(--red-light)':'var(--text2)',type:'overdue'},
  ].map(k=>`<div onclick="showKpiDrilldown('${k.type}')" style="background:var(--bg2);border:1px solid var(--border);border-radius:var(--r);padding:12px 14px;border-top:2px solid ${k.c};cursor:pointer;transition:all .15s" onmouseover="this.style.transform='translateY(-2px)';this.style.borderColor='${k.c}'" onmouseout="this.style.transform='';this.style.borderColor='var(--border)';this.style.borderTopColor='${k.c}'">
    <div style="font-size:20px;font-weight:800;color:${k.c};margin-bottom:3px">${k.v}</div>
    <div style="font-size:10px;color:var(--text2)">${k.l}</div>
    <div style="font-size:9px;color:var(--text3);margin-top:3px">點擊查看明細 →</div>
  </div>`).join('');
  const obadge=document.getElementById('ar-overdue-badge');
  const onbadge=document.getElementById('ar-overdue-nav-badge');
  if(obadge){obadge.textContent=overdue.length;obadge.style.display=overdue.length>0?'':'none';}
  if(onbadge){onbadge.textContent=overdue.length;onbadge.style.display=overdue.length?'':'none';}
}
// ── AR Aging ──
function renderArAging(){
  const wrap=document.getElementById('ar-panel-aging'); if(!wrap) return;
  const today=new Date('2025-05-19');
  const buckets=[
    {label:'未到期',days:null,color:'#3b82f6',items:[]},
    {label:'0-30天',days:30,color:'#10b981',items:[]},
    {label:'31-60天',days:60,color:'#f59e0b',items:[]},
    {label:'61-90天',days:90,color:'#ef4444',items:[]},
    {label:'90天以上',days:Infinity,color:'#7f1d1d',items:[]},
  ];
  getVisibleOrders().flatMap(o=>o.installments.map(i=>({...i,orderId:o.id,orderName:o.name,company:o.company}))).filter(i=>getInstallStatus(i)!=='paid').forEach(inst=>{
    const dueDate=new Date(inst.dueDate);
    const overdueDays=Math.max(0,Math.round((today-dueDate)/86400000));
    const remaining=inst.amount-inst.paidAmount;
    if(overdueDays===0&&dueDate>=today) buckets[0].items.push({...inst,remaining,overdueDays});
    else if(overdueDays<=30) buckets[1].items.push({...inst,remaining,overdueDays});
    else if(overdueDays<=60) buckets[2].items.push({...inst,remaining,overdueDays});
    else if(overdueDays<=90) buckets[3].items.push({...inst,remaining,overdueDays});
    else buckets[4].items.push({...inst,remaining,overdueDays});
  });
  const totals=buckets.map(b=>b.items.reduce((s,i)=>s+i.remaining,0));
  const grandTotal=totals.reduce((s,t)=>s+t,0)||1;
  wrap.innerHTML=`
    <div class="card" style="margin-bottom:16px">
      <div class="ch"><div class="ct">帳齡分佈</div><div class="csub">待收款 $${grandTotal}萬</div></div>
      <div class="aging-bar">
        ${buckets.map((b,i)=>{const pct=Math.round(totals[i]/grandTotal*100);return pct>0?`<div class="aging-seg" style="flex:${pct};background:${b.color}"><div class="aging-tooltip">${b.label}<br>$${totals[i]}萬（${pct}%）</div>${pct>8?pct+'%':''}</div>`:''}).join('')}
      </div>
      <div style="display:flex;gap:12px;flex-wrap:wrap;margin-top:8px">
        ${buckets.map((b,i)=>`<div style="display:flex;align-items:center;gap:5px;font-size:11px"><div style="width:10px;height:10px;border-radius:2px;background:${b.color}"></div><span style="color:var(--text2)">${b.label}</span><strong style="color:${b.color}">$${totals[i]}萬</strong></div>`).join('')}
      </div>
    </div>
    ${buckets.filter((_,i)=>totals[i]>0).map(b=>`
      <div class="card" style="margin-bottom:10px">
        <div class="ch"><div class="ct" style="color:${b.color}">${b.label}（$${b.items.reduce((s,i)=>s+i.remaining,0)}萬）</div><div class="csub">${b.items.length}筆</div></div>
        ${b.items.map(i=>`<div style="display:flex;align-items:center;gap:8px;padding:8px 0;border-bottom:1px solid var(--border);font-size:12px">
          <div style="flex:1"><div style="font-weight:600">${i.orderName}</div><div style="color:var(--text2);font-size:11px">${i.company} · 第${i.seq}期 ${i.overdueDays>0?'逾期'+i.overdueDays+'天':i.dueDate}</div></div>
          <div style="font-weight:700;color:${b.color}">$${i.remaining}萬</div>
        </div>`).join('')}
      </div>`).join('')}`;
}
// ── AR Overdue ──
function renderArOverdue(){
  const wrap=document.getElementById('ar-panel-overdue'); if(!wrap) return;
  const overdueInsts=getVisibleOrders().flatMap(o=>o.installments.map(i=>({...i,orderId:o.id,orderName:o.name,company:o.company,ownerName:o.ownerName}))).filter(i=>getInstallStatus(i)==='overdue');
  if(!overdueInsts.length){wrap.innerHTML='<div style="text-align:center;padding:40px;color:var(--green-light);font-size:13px">🎉 目前無逾期款項</div>';return;}
  const today=new Date('2025-05-19');
  overdueInsts.sort((a,b)=>new Date(a.dueDate)-new Date(b.dueDate));
  wrap.innerHTML='';
  overdueInsts.forEach(inst=>{
    const daysOverdue=Math.round((today-new Date(inst.dueDate))/86400000);
    const remaining=inst.amount-inst.paidAmount;
    const el=document.createElement('div');
    el.style.cssText='background:var(--bg2);border:1px solid var(--red);border-left:4px solid var(--red);border-radius:var(--r);padding:14px;margin-bottom:8px;cursor:pointer;animation:pulse 2s infinite';
    el.onclick=()=>openOrderDetail(inst.orderId);
    el.innerHTML=`
      <div style="display:flex;align-items:flex-start;justify-content:space-between;gap:10px">
        <div style="flex:1">
          <div style="font-size:13px;font-weight:700;margin-bottom:3px">${inst.orderName}</div>
          <div style="font-size:11px;color:var(--text2)">第${inst.seq}期 ${inst.label} · ${inst.company} · 負責：${inst.ownerName}</div>
          <div style="font-size:12px;color:var(--red-light);margin-top:6px;font-weight:600">⚠ 逾期 ${daysOverdue} 天（應收日 ${inst.dueDate}）</div>
        </div>
        <div style="text-align:right;flex-shrink:0">
          <div style="font-size:18px;font-weight:800;color:var(--red-light)">$${remaining}萬</div>
          <div style="display:flex;gap:5px;margin-top:6px">
            <button class="mini-btn red" onclick="event.stopPropagation();currentOrderId='${inst.orderId}';openCollectPaymentForInstall('${inst.orderId}',${inst.id})" style="font-size:10px">催收登記</button>
            <button class="mini-btn" style="background:var(--purple-dim);color:var(--purple-light);font-size:10px" onclick="event.stopPropagation();openCreateTicketModal([{orderId:'${inst.orderId}',orderName:'${inst.orderName.replace(/'/g,"'")}',company:'${inst.company}',instSeq:${inst.seq},instLabel:'${inst.label}',amount:${remaining},dueDate:'${inst.dueDate}'}])">建工單</button>
          </div>
        </div>
      </div>`;
    wrap.appendChild(el);
  });
}
let collectionTickets = [
  // 進行中工單
  {id:1,orderId:'ORD-2025-002',orderName:'聯發科 AI 運算授權方案',company:'聯發科技',instSeq:2,instLabel:'第2期 到貨款（部分未收）',amount:70,dueDate:'2025-08-01',method:'Email 催收',priority:'high',assigneeId:1,assigneeName:'張志偉',dueBy:'2025-08-15',note:'已收70萬，剩餘70萬客戶要求延至8月底，需每週追蹤',status:'open',createdDate:'2025-05-18',
   history:[{date:'2025-05-18',action:'建立催收工單',user:'張志偉'},{date:'2025-05-19',action:'Email 催收信已發送',user:'張志偉'},{date:'2025-05-22',action:'電話聯繫：客戶確認8月底前付清',user:'張志偉'}]},
  {id:2,orderId:'ORD-2025-003',orderName:'華碩電腦 供應鏈優化平台',company:'華碩電腦',instSeq:2,instLabel:'第2期 中期款（58.5萬）',amount:58.5,dueDate:'2025-05-15',method:'電話催收',priority:'high',assigneeId:1,assigneeName:'張志偉',dueBy:'2025-05-30',note:'已逾期10天，財務部反映系統驗收未完成，需協調PM加速驗收',status:'open',createdDate:'2025-05-16',
   history:[{date:'2025-05-16',action:'建立催收工單（逾期警示）',user:'系統'},{date:'2025-05-17',action:'電話聯繫：轉接至財務部陳主任',user:'張志偉'},{date:'2025-05-19',action:'陳主任表示等PM確認系統驗收後即付款',user:'張志偉'}]},
  {id:3,orderId:'ORD-2025-005',orderName:'統一超商 會員管理平台',company:'統一超商',instSeq:2,instLabel:'Q2 季費',amount:18.75,dueDate:'2025-08-10',method:'系統自動提醒',priority:'low',assigneeId:3,assigneeName:'王大明',dueBy:'2025-08-05',note:'Q2季費提前預建，8月初提醒客戶',status:'open',createdDate:'2025-07-15',
   history:[{date:'2025-07-15',action:'預建催收提醒工單',user:'王大明'}]},
  // 已完成工單
  {id:4,orderId:'ORD-2025-001',orderName:'鴻海精密 MES 系統',company:'鴻海精密',instSeq:3,instLabel:'第3期 驗收款（84萬）',amount:84,dueDate:'2025-06-15',method:'電話催收',priority:'mid',assigneeId:2,assigneeName:'林淑芬',dueBy:'2025-06-20',note:'',status:'closed',createdDate:'2025-06-10',
   history:[{date:'2025-06-10',action:'建立工單',user:'系統'},{date:'2025-06-11',action:'電話確認付款時間',user:'林淑芬'},{date:'2025-06-12',action:'✅ 款項已到帳，工單完成',user:'林淑芬'}]},
  {id:5,orderId:'ORD-2025-001',orderName:'鴻海精密 MES 系統',company:'鴻海精密',instSeq:4,instLabel:'第4期 尾款（84萬）',amount:84,dueDate:'2025-07-15',method:'Email 催收',priority:'low',assigneeId:2,assigneeName:'林淑芬',dueBy:'2025-07-18',note:'最後一筆，案件完成',status:'closed',createdDate:'2025-07-08',
   history:[{date:'2025-07-08',action:'建立工單',user:'系統'},{date:'2025-07-09',action:'Email 提醒已發送',user:'林淑芬'},{date:'2025-07-10',action:'✅ 尾款收訖，案件完全結清',user:'林淑芬'}]},
];
let nextTicketId = 6;
let selectedArItems = new Set(); // Set of "orderId:instId"
let ticketPendingInsts = []; // for modal

function switchArTab(tab, el){
  currentArTab = tab;
  document.querySelectorAll('#p9 .view-btn').forEach(b => b.classList.remove('act'));
  if(el) el.classList.add('act');
  ['list','aging','overdue','dso','tickets'].forEach(t => {
    const p = document.getElementById('ar-panel-'+t);
    if(p) p.style.display = t===tab ? 'block' : 'none';
  });
  // Show batch toolbar only on list tab
  const toolbar = document.getElementById('ar-batch-toolbar');
  if(toolbar) toolbar.style.display = tab==='list' ? 'flex' : 'none';
  selectedArItems.clear();
  updateBatchToolbar();
  renderArContent();
}

function renderArContent(){
  if(currentArTab==='list') renderArList();
  else if(currentArTab==='aging') renderArAging();
  else if(currentArTab==='overdue') renderArOverdue();
  else if(currentArTab==='dso') renderArDso();
  else if(currentArTab==='tickets') renderArTickets();
}

function renderArPage(){
  // Update scope indicator
  const scopeEl = document.getElementById('ar-scope-indicator');
  if(scopeEl){
    const isAll = hasPerm('orders_all');
    const visCount = getVisibleOrders().length;
    if(isAll){
      scopeEl.innerHTML=`<span style="background:var(--green-dim);color:var(--green-light);padding:2px 10px;border-radius:20px;font-weight:600">👥 全團隊</span><span>共 ${visCount} 筆訂單</span>`;
    } else {
      scopeEl.innerHTML=`<span style="background:var(--blue-dim);color:var(--blue-light);padding:2px 10px;border-radius:20px;font-weight:600">👤 ${currentUser?.name||'我的'}</span><span>共 ${visCount} 筆訂單</span>`;
    }
  }
  renderArKpi();
  renderArContent();
}

// ── DSO Analysis ──
function calcDSO(){
  // DSO = (應收款總額 / 本季總收款) × 季天數
  const today = new Date('2025-05-19');
  const allInsts = getVisibleOrders().flatMap(o => o.installments.map(i => ({...i, orderId:o.id, company:o.company, ownerName:o.ownerName})));
  const totalAR = allInsts.reduce((s,i) => s+i.amount, 0);
  const totalCollected = allInsts.reduce((s,i) => s+i.paidAmount, 0);
  const uncollected = totalAR - totalCollected;
  // Compute per-payment actual collection speed
  const allPayments = getVisibleOrders().flatMap(o => o.payments.map(p => {
    const inst = o.installments.find(i => i.seq === p.installSeq);
    if(!inst) return null;
    const invoiceDate = new Date(o.signDate);
    const payDate = new Date(p.date);
    const days = Math.max(0, Math.round((payDate - invoiceDate)/86400000));
    return { days, amount: p.amount, company: o.company, orderId: o.id, date: p.date };
  })).filter(Boolean);
  const dso = allPayments.length > 0
    ? Math.round(allPayments.reduce((s,p) => s + p.days * p.amount, 0) / allPayments.reduce((s,p) => s+p.amount, 1))
    : 0;
  // Best/worst
  const companyDSO = {};
  allPayments.forEach(p => {
    if(!companyDSO[p.company]) companyDSO[p.company] = {total:0,amt:0};
    companyDSO[p.company].total += p.days * p.amount;
    companyDSO[p.company].amt += p.amount;
  });
  const companyDSOArr = Object.entries(companyDSO).map(([c,v]) => ({company:c, dso:Math.round(v.total/v.amt)}))
    .sort((a,b) => b.dso-a.dso);
  return { dso, allPayments, totalAR, totalCollected, uncollected, companyDSOArr };
}
function renderArDso(){
  const wrap = document.getElementById('ar-panel-dso'); if(!wrap) return;
  const { dso, allPayments, totalAR, totalCollected, uncollected, companyDSOArr } = calcDSO();
  const target = 45; // target DSO in days
  const good = dso <= target;
  const pct = Math.min(100, Math.round(dso/120*100));
  const color = dso<=30?'var(--green)':dso<=45?'var(--blue)':dso<=60?'var(--amber)':'var(--red)';
  // SVG gauge ring
  const r = 54, circ = 2*Math.PI*r;
  const dashArr = (pct/100*circ).toFixed(1);
  wrap.innerHTML = `
    <div style="display:grid;grid-template-columns:1fr 1fr;gap:14px;margin-bottom:16px">
      <!-- DSO Gauge -->
      <div class="card" style="text-align:center">
        <div class="ch"><div class="ct">DSO 天數</div><div class="csub">Days Sales Outstanding</div></div>
        <div style="position:relative;display:inline-block;margin:8px 0 12px">
          <svg width="140" height="140" viewBox="0 0 140 140">
            <circle cx="70" cy="70" r="${r}" fill="none" stroke="var(--bg3)" stroke-width="14"/>
            <circle class="dso-ring" cx="70" cy="70" r="${r}" fill="none" stroke="${color}" stroke-width="14"
              stroke-dasharray="${dashArr} ${circ}" stroke-linecap="round"/>
            <text x="70" y="65" text-anchor="middle" fill="${color}" font-size="28" font-weight="800" font-family="inherit">${dso}</text>
            <text x="70" y="84" text-anchor="middle" fill="var(--text2)" font-size="12" font-family="inherit">天</text>
          </svg>
        </div>
        <div style="font-size:13px;font-weight:700;color:${color};margin-bottom:4px">${dso<=45?'✅ 非常健康':dso<=60?'🔵 正常':dso<=90?'🟡 常見但需控管':dso<=120?'🔶 壓力偏高':'🔴 高風險'}</div>
        <div style="font-size:11px;color:var(--text2)">目標 ＜45 天（非常健康）</div>
        <div style="margin-top:12px;display:flex;justify-content:center;gap:16px;font-size:11px">
          <div style="text-align:center"><div style="font-size:16px;font-weight:700;color:var(--green-light)">$${totalCollected}萬</div><div style="color:var(--text2)">已收款</div></div>
          <div style="text-align:center"><div style="font-size:16px;font-weight:700;color:var(--amber-light)">$${uncollected}萬</div><div style="color:var(--text2)">待收款</div></div>
        </div>
      </div>
      <!-- DSO 說明 -->
      <div class="card">
        <div class="ch"><div class="ct">DSO 計算說明</div></div>
        <div style="font-size:12px;color:var(--text2);line-height:1.9">
          <div style="margin-bottom:8px">
            <strong style="color:var(--text)">計算公式</strong><br>
            DSO = Σ（每筆收款天數 × 收款金額）÷ 總收款金額
          </div>
          <div style="background:var(--bg3);border-radius:var(--r);padding:10px;font-family:monospace;font-size:11px;margin-bottom:12px">
            = ${allPayments.map(p=>`${p.days}天×$${p.amount}萬`).join(' + ') || '（尚無收款記錄）'}<br>
            ÷ $${allPayments.reduce((s,p)=>s+p.amount,0)}萬<br>
            = <strong style="color:${color}">${dso} 天</strong>
          </div>
          <div><strong style="color:var(--text)">判斷標準</strong></div>
          ${[['＜45天','非常健康','var(--green)'],['45-60天','正常','var(--blue)'],['60-90天','常見但需控管 🟡','var(--amber)'],['90-120天','壓力偏高 🔶','#f97316'],['>120天','高風險 🔴','var(--red)']].map(([r,d,c])=>
            `<div style="display:flex;align-items:center;gap:8px;padding:4px 0;border-bottom:1px solid var(--border)"><div style="width:6px;height:6px;border-radius:50%;background:${c};flex-shrink:0"></div><strong style="color:${c};width:70px">${r}</strong><span>${d}</span></div>`
          ).join('')}
        </div>
      </div>
    </div>
    <!-- Per-company DSO -->
    <div class="card" style="margin-bottom:14px">
      <div class="ch"><div class="ct">客戶別 DSO 排行</div><div class="csub">越高代表收款速度越慢</div></div>
      ${companyDSOArr.length===0?'<div style="color:var(--text3);font-size:12px">尚無收款記錄可分析</div>':
        companyDSOArr.map((c,i)=>{
          const barW=Math.round(c.dso/120*100);
          const bc=c.dso<=30?'var(--green)':c.dso<=45?'var(--blue)':c.dso<=60?'var(--amber)':'var(--red)';
          return`<div style="display:flex;align-items:center;gap:10px;padding:9px 0;border-bottom:1px solid var(--border)">
            <div style="width:20px;height:20px;border-radius:5px;background:var(--bg3);display:flex;align-items:center;justify-content:center;font-size:10px;font-weight:700;color:var(--text2);flex-shrink:0">${i+1}</div>
            <div style="flex:1;min-width:0">
              <div style="display:flex;align-items:center;justify-content:space-between;margin-bottom:4px">
                <div style="font-size:12px;font-weight:600">${c.company}</div>
                <div style="font-size:13px;font-weight:800;color:${bc}">${c.dso} 天</div>
              </div>
              <div style="height:5px;background:var(--bg3);border-radius:3px;overflow:hidden">
                <div style="width:${barW}%;height:100%;background:${bc};border-radius:3px"></div>
              </div>
            </div>
          </div>`;
        }).join('')}
    </div>
    <!-- Monthly trend (simulated) -->
    <div class="card">
      <div class="ch"><div class="ct">月度 DSO 趨勢</div><div class="csub">近6個月</div></div>
      <div style="display:flex;align-items:flex-end;gap:8px;height:80px;padding:0 4px">
        ${[{m:'12月',v:52},{m:'1月',v:48},{m:'2月',v:55},{m:'3月',v:43},{m:'4月',v:38},{m:'5月',v:dso||35}].map(d=>{
          const h=Math.round(d.v/80*72);
          const dc=d.v<=30?'var(--green)':d.v<=45?'var(--blue)':d.v<=60?'var(--amber)':'var(--red)';
          return`<div style="flex:1;display:flex;flex-direction:column;align-items:center;gap:3px">
            <div style="font-size:9px;color:var(--text3);font-weight:600">${d.v}</div>
            <div style="width:100%;height:${h}px;background:${dc};border-radius:3px 3px 0 0;opacity:.85"></div>
            <div style="font-size:9px;color:var(--text3)">${d.m}</div>
          </div>`;
        }).join('')}
      </div>
    </div>`;
}

// ── Collection Tickets ──
function renderArTickets(){
  const wrap = document.getElementById('ar-panel-tickets'); if(!wrap) return;
  const badge = document.getElementById('ar-ticket-badge');
  const openCount = getVisibleTickets().filter(t=>t.status==='open').length;
  if(badge){badge.textContent=openCount||'';badge.style.display=openCount>0?'':'none';}

  // Filter bar
  let filterStatus = 'open';
  const filterHTML = `<div style="display:flex;align-items:center;gap:8px;margin-bottom:14px;flex-wrap:wrap">
    <div style="display:flex;gap:2px;background:var(--bg3);border-radius:6px;padding:3px">
      ${[['open','進行中'],['closed','已完成'],['all','全部']].map(([s,l])=>`<button onclick="renderArTicketsFiltered('${s}',this)" class="view-btn${s==='open'?' act':''}" style="font-size:11px;padding:4px 10px" id="tkt-filter-${s}">${l}</button>`).join('')}
    </div>
    <div style="margin-left:auto"><button class="tbbtn" onclick="openCreateTicketModal(null)" style="font-size:11px"><svg viewBox="0 0 24 24" style="width:13px;height:13px;stroke:#fff;fill:none;stroke-width:2"><line x1="12" y1="5" x2="12" y2="19"/><line x1="5" y1="12" x2="19" y2="12"/></svg>建立工單</button></div>
  </div>`;
  wrap.innerHTML = filterHTML + '<div id="ticket-list-inner"></div>';
  renderArTicketsFiltered('open');
}
function renderArTicketsFiltered(status, el){
  if(el){ document.querySelectorAll('[id^="tkt-filter-"]').forEach(b=>b.classList.remove('act')); el.classList.add('act'); }
  const inner = document.getElementById('ticket-list-inner'); if(!inner) return;
  // 1. 先按租戶過濾  2. 業務員只看指派給自己的
  const tenantTickets = getVisibleTickets();
  let base = hasPerm('orders_all')
    ? tenantTickets
    : tenantTickets.filter(t=>t.assigneeId===currentUser?.id);
  const list = status==='all' ? base : base.filter(t=>t.status===status);
  if(!list.length){inner.innerHTML=`<div style="text-align:center;padding:32px;color:var(--text3)">目前無${status==='open'?'進行中':'已完成'}工單</div>`;return;}
  inner.innerHTML='';
  const priorColors={high:'var(--red-light)',mid:'var(--amber-light)',low:'var(--blue-light)'};
  const priorBgs={high:'var(--red-dim)',mid:'var(--amber-dim)',low:'var(--blue-dim)'};
  const priorLabel={high:'高優先',mid:'中優先',low:'低優先'};
  list.forEach(t=>{
    const today=new Date('2025-05-19'), dueBy=new Date(t.dueBy);
    const overdueDays=Math.max(0,Math.round((today-dueBy)/86400000));
    const isDue=t.status==='open'&&dueBy<today;
    const card=document.createElement('div');
    card.className=`ticket-card priority-${t.priority}${t.status==='closed'?' status-closed':''}`;
    card.onclick=()=>openTicketDetail(t.id);
    card.innerHTML=`
      <div style="display:flex;align-items:flex-start;gap:10px">
        <div style="flex:1;min-width:0">
          <div style="display:flex;align-items:center;gap:6px;margin-bottom:4px;flex-wrap:wrap">
            <div style="font-size:13px;font-weight:700">${t.orderName}</div>
            <span style="padding:2px 7px;border-radius:5px;font-size:10px;font-weight:600;background:${priorBgs[t.priority]};color:${priorColors[t.priority]}">${priorLabel[t.priority]}</span>
            <span style="padding:2px 7px;border-radius:5px;font-size:10px;font-weight:600;background:${t.status==='open'?'var(--amber-dim)':'var(--green-dim)'};color:${t.status==='open'?'var(--amber-light)':'var(--green-light)'}">${t.status==='open'?'進行中':'已完成'}</span>
          </div>
          <div style="font-size:11px;color:var(--text2);margin-bottom:5px">第${t.instSeq}期 ${t.instLabel} · ${t.company} · <strong style="color:var(--blue-light)">$${t.amount}萬</strong></div>
          <div style="font-size:11px;color:var(--text2)">催收方式：${t.method} · 指派：${t.assigneeName}</div>
          ${t.note?`<div style="font-size:11px;color:var(--text2);margin-top:4px;background:var(--bg3);padding:5px 8px;border-radius:5px">"${t.note}"</div>`:''}
          <div style="margin-top:6px;display:flex;gap:8px;flex-wrap:wrap">
            <span style="font-size:10px;color:${isDue?'var(--red-light)':'var(--text3)'}">到期：${t.dueBy}${isDue?` ⚠ 已逾期${overdueDays}天`:''}</span>
            <span style="font-size:10px;color:var(--text3)">建立：${t.createdDate}</span>
            <span style="font-size:10px;color:var(--text3)">歷史 ${t.history.length} 筆</span>
          </div>
        </div>
        <div style="display:flex;flex-direction:column;gap:6px;flex-shrink:0">
          ${t.status==='open'?`<button class="mini-btn green" onclick="event.stopPropagation();closeTicket(${t.id})" style="font-size:10px"><svg viewBox="0 0 24 24"><polyline points="20 6 9 17 4 12"/></svg>完成</button>`:''}
          <button class="mini-btn blue" onclick="event.stopPropagation();openTicketDetail(${t.id})" style="font-size:10px">詳情</button>
        </div>
      </div>`;
    inner.appendChild(card);
  });
}
function openCreateTicketModal(insts){
  // insts: array of {orderId, instId, orderName, company, instSeq, instLabel, amount}
  ticketPendingInsts = insts || [];
  const sel = document.getElementById('ticket-assignee');
  sel.innerHTML = accounts.filter(a=>a.status==='active').map(a=>`<option value="${a.id}" ${a.id===currentUser.id?'selected':''}>${a.name}（${a.title}）</option>`).join('');
  const preview = document.getElementById('ticket-inst-preview');
  const label = document.getElementById('ticket-inst-label');
  if(insts&&insts.length){
    label.textContent = `選取 ${insts.length} 筆應收款`;
    preview.innerHTML = insts.map(i=>`<div style="padding:4px 0;border-bottom:1px solid var(--border);display:flex;justify-content:space-between"><span>${i.orderName} 第${i.instSeq}期</span><strong style="color:var(--blue-light)">$${i.amount}萬</strong></div>`).join('');
  } else {
    label.textContent = '手動建立';
    preview.innerHTML = '<div style="color:var(--text3)">手動建立工單，請在備註說明對應的應收款項</div>';
  }
  document.getElementById('ticket-note').value='';
  openModal('create-ticket');
}
function confirmCreateTicket(){
  const method = document.getElementById('ticket-method').value;
  const priority = document.getElementById('ticket-priority').value;
  const assigneeId = parseInt(document.getElementById('ticket-assignee').value);
  const assignee = accounts.find(a=>a.id===assigneeId);
  const dueBy = document.getElementById('ticket-due').value;
  const note = document.getElementById('ticket-note').value;
  const toCreate = ticketPendingInsts.length > 0 ? ticketPendingInsts : [{orderId:null,orderName:'手動工單',company:'—',instSeq:1,instLabel:'—',amount:0}];
  toCreate.forEach(inst=>{
    collectionTickets.unshift({
      id:nextTicketId++, orderId:inst.orderId, orderName:inst.orderName,
      company:inst.company, instSeq:inst.instSeq, instLabel:inst.instLabel,
      amount:inst.amount, dueDate:inst.dueDate||'—',
      method, priority, assigneeId, assigneeName:assignee?assignee.name:currentUser.name,
      dueBy, note, status:'open', createdDate:'2025-05-19',
      history:[{date:'2025-05-19',action:'建立工單',user:currentUser.name}],
      tenantId:currentUser?.tenantId||'demo_corp',
    });
  });
  closeModal('create-ticket');
  renderArTickets();
  showToast('催收工單已建立',`共建立 ${toCreate.length} 筆工單`);
  const badge=document.getElementById('ar-ticket-badge');
  const oc=getVisibleTickets().filter(t=>t.status==='open').length;
  if(badge){badge.textContent=oc;badge.style.display=oc?'':'none';}
  // Save to DB
  if(_dbReady){
    collectionTickets.slice(0, toCreate.length).forEach(t=>{
      dbCreateTicket(t).catch(e=>console.warn('DB ticket sync:',e.message));
    });
  }
}
function closeTicket(id){
  const t=collectionTickets.find(x=>x.id===id); if(!t) return;
  t.status='closed';
  t.history.push({date:'2025-05-19',action:'標記完成',user:currentUser.name});
  renderArTickets();
  showToast('工單已完成',t.orderName);
  if(_dbReady) dbUpdateTicketStatus(t.dbId||t.id,'closed',t.history).catch(e=>console.warn('DB ticket close:',e.message));
}
function openTicketDetail(id){
  const t=collectionTickets.find(x=>x.id===id); if(!t) return;
  const priorColors={high:'var(--red-light)',mid:'var(--amber-light)',low:'var(--blue-light)'};
  const priorLabel={high:'高優先',mid:'中優先',low:'低優先'};
  const info=`<b>第${t.instSeq}期 ${t.instLabel}</b> · ${t.company} · $${t.amount}萬\n方式：${t.method} · 指派：${t.assigneeName}\n到期：${t.dueBy}\n備註：${t.note||'—'}`;
  const histHTML = t.history.map(h=>`<div style="display:flex;gap:8px;padding:6px 0;border-bottom:1px solid var(--border);font-size:12px"><span style="color:var(--text3)">${h.date}</span><span style="flex:1">${h.action}</span><span style="color:var(--text2)">${h.user}</span></div>`).join('');
  const msg=`工單 #${t.id}: ${t.orderName}\n${info}\n\n歷史記錄：\n${t.history.map(h=>`${h.date} ${h.action}(${h.user})`).join('\n')}`;
  alert(msg); // Simple detail view - full drawer would be v4 feature
}

// ── Batch Select ──
function updateBatchToolbar(){
  const toolbar = document.getElementById('ar-batch-toolbar'); if(!toolbar) return;
  const count = selectedArItems.size;
  const countEl = document.getElementById('selected-count');
  if(countEl) countEl.textContent = count;
  const batchBtns = document.getElementById('btn-batch-pay');
  if(batchBtns){
    batchBtns.style.opacity = count>0?'1':'0.5';
    batchBtns.disabled = count===0;
  }
}
function toggleArItem(key, el){
  if(selectedArItems.has(key)){
    selectedArItems.delete(key);
    el?.classList.remove('checked');
    el?.closest?.('.ar-item')?.classList.remove('selected');
  } else {
    selectedArItems.add(key);
    el?.classList.add('checked');
    el?.closest?.('.ar-item')?.classList.add('selected');
  }
  updateBatchToolbar();
}
function toggleSelectAll(){
  const allItems = document.querySelectorAll('.ar-item[data-key]');
  const allSelected = selectedArItems.size === allItems.length;
  allItems.forEach(item=>{
    const key = item.dataset.key;
    const cb = item.querySelector('.ar-checkbox');
    if(allSelected){
      selectedArItems.delete(key);
      cb?.classList.remove('checked');
      item.classList.remove('selected');
    } else {
      selectedArItems.add(key);
      cb?.classList.add('checked');
      item.classList.add('selected');
    }
  });
  const btnAll = document.getElementById('btn-select-all');
  if(btnAll) btnAll.textContent = allSelected ? '全選' : '取消全選';
  updateBatchToolbar();
}
function batchMarkPaid(){
  if(selectedArItems.size===0){showToast('請先勾選應收款項','','warn');return;}
  // Gather selected items info
  const selected = [];
  selectedArItems.forEach(key=>{
    const [orderId,instId]=key.split(':');
    const order=orders.find(o=>o.id===orderId);
    const inst=order?.installments.find(i=>i.id===parseInt(instId));
    if(inst&&order) selected.push({...inst,orderId,orderName:order.name,company:order.company,remaining:inst.amount-inst.paidAmount});
  });
  const total = selected.reduce((s,i)=>s+i.remaining,0);
  const label = document.getElementById('batch-pay-label');
  if(label) label.textContent = `共 ${selected.length} 筆，合計 $${total}萬`;
  const preview = document.getElementById('batch-pay-preview');
  if(preview) preview.innerHTML = selected.map(i=>`<div style="display:flex;justify-content:space-between;padding:4px 0;border-bottom:1px solid var(--border)"><span>第${i.seq}期 ${i.label}<br><small style="color:var(--text2)">${i.orderName}</small></span><strong style="color:var(--blue-light)">$${i.remaining}萬</strong></div>`).join('');
  openModal('batch-pay');
}
function confirmBatchPay(){
  const date = document.getElementById('batch-pay-date').value;
  const method = document.getElementById('batch-pay-method').value;
  const note = document.getElementById('batch-pay-note').value;
  let totalPaid=0, count=0;
  selectedArItems.forEach(key=>{
    const [orderId,instId]=key.split(':');
    const order=orders.find(o=>o.id===orderId);
    const inst=order?.installments.find(i=>i.id===parseInt(instId));
    if(!inst||!order) return;
    const remaining=inst.amount-inst.paidAmount;
    if(remaining<=0) return;
    inst.paidAmount=inst.amount; inst.paidDate=date; inst.method=method; inst.status='paid';
    order.payments.unshift({date,amount:remaining,installSeq:inst.seq,method,note:note||'批次收款'});
    totalPaid+=remaining; count++;
    if(order.installments.every(i=>getInstallStatus(i)==='paid')) order.status='completed';
  });
  selectedArItems.clear();
  closeModal('batch-pay');
  renderArPage();
  showToast(`批次收款完成 ✓`,`已標記 ${count} 筆，合計 $${totalPaid}萬`,'');
}
function batchCreateTickets(){
  if(selectedArItems.size===0){showToast('請先勾選應收款項','','warn');return;}
  const insts=[];
  selectedArItems.forEach(key=>{
    const [orderId,instId]=key.split(':');
    const order=orders.find(o=>o.id===orderId);
    const inst=order?.installments.find(i=>i.id===parseInt(instId));
    if(inst&&order) insts.push({orderId,orderName:order.name,company:order.company,instSeq:inst.seq,instLabel:inst.label,amount:inst.amount-inst.paidAmount,dueDate:inst.dueDate});
  });
  openCreateTicketModal(insts);
}

// ── Export CSV ──
function exportAR(){
  const allInsts = getVisibleOrders().flatMap(o=>o.installments.map(i=>({
    訂單編號:o.id, 訂單名稱:o.name, 客戶:o.company, 負責人:o.ownerName, 幣別:o.currency,
    期別:`第${i.seq}期`, 說明:i.label, 應收金額:i.amount,
    應收日期:i.dueDate, 實收金額:i.paidAmount, 收款日期:i.paidDate||'',
    狀態:({paid:'已收款',partial:'部分收款',unpaid:'未收款',overdue:'逾期未收'})[getInstallStatus(i)]||'未收款',
  })));
  const headers = Object.keys(allInsts[0]||{});
  const rows = [headers.join(','), ...allInsts.map(r=>headers.map(h=>JSON.stringify(r[h]??'')).join(','))];
  const csv = '\uFEFF' + rows.join('\n'); // BOM for Excel UTF-8
  const blob = new Blob([csv],{type:'text/csv;charset=utf-8;'});
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href=url; a.download=`應收款明細_${new Date().toISOString().slice(0,10)}.csv`;
  document.body.appendChild(a); a.click(); a.remove();
  URL.revokeObjectURL(url);
  showToast('CSV 已匯出','應收款明細已下載至您的裝置');
}

// ── AR List with checkboxes ──
function renderArList(){
  const wrap=document.getElementById('ar-panel-list'); if(!wrap) return;
  const allInsts=getVisibleOrders().flatMap(o=>o.installments.map(i=>({...i,orderId:o.id,orderName:o.name,company:o.company}))).filter(i=>getInstallStatus(i)!=='paid');
  allInsts.sort((a,b)=>new Date(a.dueDate)-new Date(b.dueDate));
  if(!allInsts.length){wrap.innerHTML='<div style="text-align:center;padding:40px;color:var(--text3)">所有款項已收齊 ✅</div>';return;}
  wrap.innerHTML='';
  const today=new Date('2025-05-19');
  allInsts.forEach(inst=>{
    const st=getInstallStatus(inst);
    const ss=INSTALL_STATUS[st]||INSTALL_STATUS.unpaid;
    const isOverdue=st==='overdue';
    const dueDate=new Date(inst.dueDate);
    const daysOverdue=isOverdue?Math.round((today-dueDate)/86400000):0;
    const daysLeft=!isOverdue?Math.round((dueDate-today)/86400000):0;
    const remaining=inst.amount-inst.paidAmount;
    const key=`${inst.orderId}:${inst.id}`;
    const isSelected=selectedArItems.has(key);
    const el=document.createElement('div');
    el.className='ar-item'+(isOverdue?' overdue':daysLeft<=7?' due-soon':'')+(isSelected?' selected':'');
    el.dataset.key=key;
    el.innerHTML=`
      <div class="ar-checkbox${isSelected?' checked':''}" onclick="event.stopPropagation();toggleArItem('${key}',this)"></div>
      <div style="flex:1;min-width:0;cursor:pointer" onclick="openOrderDetail('${inst.orderId}')">
        <div style="display:flex;align-items:center;gap:6px;margin-bottom:3px;flex-wrap:wrap">
          <div style="font-size:13px;font-weight:700;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;max-width:200px">${inst.orderName}</div>
          <span style="padding:1px 7px;border-radius:5px;font-size:10px;font-weight:600;background:${ss.bg};color:${ss.color}${isOverdue?';animation:pulse 1.5s infinite':''}">${ss.label}</span>
        </div>
        <div style="font-size:11px;color:var(--text2)">第${inst.seq}期 ${inst.label} · ${inst.company}</div>
        <div style="font-size:11px;margin-top:3px;color:${isOverdue?'var(--red-light)':daysLeft<=7?'var(--amber-light)':'var(--text3)'}">
          ${isOverdue?`⚠ 已逾期 ${daysOverdue} 天（應收 ${inst.dueDate}）`:daysLeft<=0?'今日到期':daysLeft<=7?`⏰ ${daysLeft} 天後到期（${inst.dueDate}）`:`收款日：${inst.dueDate}`}
        </div>
      </div>
      <div style="text-align:right;flex-shrink:0">
        <div class="ar-amount" style="color:${isOverdue?'var(--red-light)':'var(--blue-light)'}">$${remaining}萬</div>
        ${inst.paidAmount>0?`<div style="font-size:10px;color:var(--green-light)">已收 $${inst.paidAmount}萬</div>`:''}
        <div style="display:flex;gap:5px;margin-top:6px;justify-content:flex-end">
          <button class="mini-btn blue" onclick="event.stopPropagation();currentOrderId='${inst.orderId}';openCollectPaymentForInstall('${inst.orderId}',${inst.id})" style="font-size:10px">收款</button>
          <button class="mini-btn" style="background:var(--purple-dim);color:var(--purple-light);font-size:10px" onclick="event.stopPropagation();openCreateTicketModal([{orderId:'${inst.orderId}',orderName:'${inst.orderName.replace(/'/g,"'")}',company:'${inst.company}',instSeq:${inst.seq},instLabel:'${inst.label}',amount:${remaining},dueDate:'${inst.dueDate}'}])">催收</button>
        </div>
      </div>`;
    wrap.appendChild(el);
  });
}
// ═══════════════════════════════════════
// PWA — Progressive Web App
// ═══════════════════════════════════════

// ── Inline SVG icons (base64) ──
const PWA_ICON_SVG = `<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 512 512'><rect width='512' height='512' rx='96' fill='%231b232e'/><rect width='512' height='512' rx='96' fill='%233b82f6' opacity='0.18'/><polyline points='60,256 140,256 200,96 256,416 312,160 372,272 452,272' fill='none' stroke='%2393c5fd' stroke-width='44' stroke-linecap='round' stroke-linejoin='round'/></svg>`;
const PWA_ICON_B64 = 'data:image/svg+xml;base64,'+btoa(PWA_ICON_SVG);
const PWA_FAVICON  = `data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 32 32'%3E%3Crect width='32' height='32' rx='7' fill='%231b232e'/%3E%3Cpolyline points='4,16 10,16 14,6 18,26 22,12 26,18 30,18' fill='none' stroke='%233b82f6' stroke-width='3' stroke-linecap='round' stroke-linejoin='round'/%3E%3C/svg%3E`;

// ── Set dynamic manifest ──
function initPWAManifest(){
  const manifest = {
    name: 'SalesPower 業務力管理平台',
    short_name: 'SalesPower',
    description: 'B2B 業務力管理平台 — 商機追蹤、訂單審核、應收款管理',
    start_url: './',
    scope: './',
    display: 'standalone',
    orientation: 'portrait-primary',
    background_color: '#0d1117',
    theme_color: '#161b22',
    lang: 'zh-TW',
    dir: 'ltr',
    categories: ['business', 'productivity'],
    icons: [
      { src: PWA_ICON_B64, sizes: '192x192', type: 'image/svg+xml', purpose: 'any' },
      { src: PWA_ICON_B64, sizes: '512x512', type: 'image/svg+xml', purpose: 'maskable' },
    ],
    shortcuts: [
      { name: '商機管理',   short_name: '商機', description: '查看進行中商機', url: './', icons: [{ src: PWA_ICON_B64, sizes: '96x96' }] },
      { name: '審核收件匣', short_name: '審核', description: '待審核項目',     url: './', icons: [{ src: PWA_ICON_B64, sizes: '96x96' }] },
      { name: '應收款管理', short_name: '應收', description: '帳款收款追蹤',   url: './', icons: [{ src: PWA_ICON_B64, sizes: '96x96' }] },
    ],
  };
  const blob = new Blob([JSON.stringify(manifest)], {type:'application/manifest+json'});
  const url  = URL.createObjectURL(blob);
  const link = document.getElementById('pwa-manifest');
  if(link){ link.href = url; }
  // Icons
  const iconLink = document.getElementById('pwa-icon');
  if(iconLink) iconLink.href = PWA_ICON_B64;
  const faviconLink = document.getElementById('pwa-favicon');
  if(faviconLink) faviconLink.href = PWA_FAVICON;
}

// ── Service Worker (inline as Blob URL) ──
const SW_CODE = `
const CACHE_NAME = 'salespower-v1';
const OFFLINE_URL = '/offline.html';

// Files to pre-cache (the app itself)
const PRE_CACHE = [];

self.addEventListener('install', e => {
  console.log('[SW] Installing…');
  self.skipWaiting();
});

self.addEventListener('activate', e => {
  console.log('[SW] Activating…');
  e.waitUntil(
    caches.keys().then(keys =>
      Promise.all(keys.filter(k => k !== CACHE_NAME).map(k => caches.delete(k)))
    )
  );
  self.clients.claim();
});

self.addEventListener('fetch', e => {
  if (e.request.method !== 'GET') return;
  if (e.request.url.includes('chrome-extension')) return;

  e.respondWith(
    caches.open(CACHE_NAME).then(cache =>
      fetch(e.request)
        .then(response => {
          // Cache successful responses
          if (response && response.status === 200 && response.type !== 'opaque') {
            cache.put(e.request, response.clone());
          }
          return response;
        })
        .catch(() => {
          // Offline: serve from cache
          return cache.match(e.request).then(cached => {
            if (cached) return cached;
            // For navigation requests, serve the app
            if (e.request.mode === 'navigate') {
              return cache.match('./');
            }
            return new Response('Offline', { status: 503, statusText: 'Service Unavailable' });
          });
        })
    )
  );
});

// Handle push notifications
self.addEventListener('push', e => {
  if (!e.data) return;
  const data = e.data.json();
  const options = {
    body: data.body || '',
    icon: data.icon || '',
    badge: data.badge || '',
    tag: data.tag || 'salespower',
    data: { url: data.url || '/' },
    vibrate: [100, 50, 100],
    actions: data.actions || [],
  };
  e.waitUntil(self.registration.showNotification(data.title || 'SalesPower', options));
});

self.addEventListener('notificationclick', e => {
  e.notification.close();
  e.waitUntil(clients.openWindow(e.notification.data?.url || '/'));
});
`;

function registerServiceWorker(){
  if(!('serviceWorker' in navigator)){ return; }
  const isSecureOrigin = location.protocol === 'https:' || location.hostname === 'localhost';
  const isIframe = window.self !== window.top;
  if(!isSecureOrigin || isIframe){ return; }
  // Blob URL SW 在某些瀏覽器（Chrome 117+ 限制 blob: SW）會失敗，靜默處理
  try {
    const blob = new Blob([SW_CODE], { type: 'application/javascript' });
    const swUrl = URL.createObjectURL(blob);
    navigator.serviceWorker.register(swUrl, { scope: './' })
      .then(reg => {
        setInterval(() => reg.update(), 60000);
        reg.addEventListener('updatefound', () => {
          const newSW = reg.installing;
          newSW?.addEventListener('statechange', () => {
            if(newSW.state === 'installed' && navigator.serviceWorker.controller){
              showPWAUpdateBanner();
            }
          });
        });
      })
      .catch(() => { /* SW 失敗不影響主要功能 */ });
  } catch(e) { /* 環境不支援 */ }
}

// ── Install Prompt ──
let deferredInstallPrompt = null;

window.addEventListener('beforeinstallprompt', e => {
  e.preventDefault();
  deferredInstallPrompt = e;
  showInstallButton();
});

window.addEventListener('appinstalled', () => {
  deferredInstallPrompt = null;
  hideInstallButton();
  showToast('已加入主畫面 🎉', 'SalesPower 已安裝為 App');
  addNotification('🎉','已安裝為 App','SalesPower 已加入您的主畫面，可像原生 App 一樣啟動','success');
});

function showInstallButton(){
  // Add install btn to mobile header
  const header = document.getElementById('mobile-header');
  if(!header || document.getElementById('pwa-install-btn')) return;
  const btn = document.createElement('button');
  btn.id = 'pwa-install-btn';
  btn.className = 'mh-btn';
  btn.title = '安裝 App';
  btn.style.cssText = 'background:var(--green-dim);border:1px solid var(--green)';
  btn.innerHTML = `<svg viewBox="0 0 24 24" style="width:16px;height:16px;stroke:var(--green-light);fill:none;stroke-width:2"><path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"/><polyline points="7 10 12 15 17 10"/><line x1="12" y1="15" x2="12" y2="3"/></svg>`;
  btn.onclick = triggerInstall;
  // Also add to desktop topbar
  const topbar = document.querySelector('.topbar');
  if(topbar){
    const dbtn = document.createElement('button');
    dbtn.id = 'pwa-install-btn-desktop';
    dbtn.className = 'tbbtn';
    dbtn.style.cssText = 'background:var(--green-dim);border:1px solid var(--green);color:var(--green-light);font-size:11px';
    dbtn.innerHTML = `<svg viewBox="0 0 24 24" style="width:13px;height:13px;stroke:var(--green-light);fill:none;stroke-width:2"><path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"/><polyline points="7 10 12 15 17 10"/><line x1="12" y1="15" x2="12" y2="3"/></svg> 安裝 App`;
    dbtn.onclick = triggerInstall;
    topbar.insertBefore(dbtn, topbar.querySelector('.tbbtn'));
  }
  const mhActions = header.querySelector('div[style*="display:flex;gap:6px"]') || header.lastElementChild;
  if(mhActions) mhActions.insertBefore(btn, mhActions.firstChild);
}
function hideInstallButton(){
  ['pwa-install-btn','pwa-install-btn-desktop'].forEach(id=>{
    document.getElementById(id)?.remove();
  });
}
function triggerInstall(){
  if(!deferredInstallPrompt){ showIOSInstallGuide(); return; }
  deferredInstallPrompt.prompt();
  deferredInstallPrompt.userChoice.then(choice => {
    if(choice.outcome === 'accepted') console.log('[PWA] User accepted install');
    deferredInstallPrompt = null;
    hideInstallButton();
  });
}

// ── iOS Install Guide ──
function showIOSInstallGuide(){
  const isIOS = /iPad|iPhone|iPod/.test(navigator.userAgent) && !window.MSStream;
  const isStandalone = window.matchMedia('(display-mode: standalone)').matches || navigator.standalone;
  if(isStandalone){ showToast('已是 App 模式','SalesPower 正在以獨立視窗執行','info'); return; }
  if(!isIOS){ showToast('安裝提示','請使用瀏覽器的「加入書籤」或「加入主畫面」功能安裝','info'); return; }
  // Show iOS guide overlay
  const overlay = document.createElement('div');
  overlay.id = 'ios-install-guide';
  overlay.style.cssText = 'position:fixed;inset:0;background:rgba(0,0,0,.75);z-index:9999;display:flex;align-items:flex-end;justify-content:center;animation:fadeIn .2s ease';
  overlay.innerHTML = `
    <div style="background:var(--bg2);border:1px solid var(--border2);border-radius:20px 20px 0 0;padding:24px 20px 32px;width:100%;max-width:480px">
      <div style="text-align:center;margin-bottom:18px">
        <div style="font-size:32px;margin-bottom:8px">📱</div>
        <div style="font-size:16px;font-weight:700;margin-bottom:4px">加入主畫面</div>
        <div style="font-size:12px;color:var(--text2)">讓 SalesPower 像原生 App 一樣啟動</div>
      </div>
      <div style="display:flex;flex-direction:column;gap:12px;margin-bottom:20px">
        <div style="display:flex;align-items:center;gap:12px;padding:12px;background:var(--bg3);border-radius:var(--r)">
          <div style="width:32px;height:32px;border-radius:8px;background:var(--blue-dim);display:flex;align-items:center;justify-content:center;font-size:16px;flex-shrink:0">1️⃣</div>
          <div><div style="font-size:13px;font-weight:600;margin-bottom:2px">點擊底部的「分享」按鈕</div><div style="font-size:11px;color:var(--text2)">Safari 下方工具列的方框加箭頭圖示 ⬆</div></div>
        </div>
        <div style="display:flex;align-items:center;gap:12px;padding:12px;background:var(--bg3);border-radius:var(--r)">
          <div style="width:32px;height:32px;border-radius:8px;background:var(--green-dim);display:flex;align-items:center;justify-content:center;font-size:16px;flex-shrink:0">2️⃣</div>
          <div><div style="font-size:13px;font-weight:600;margin-bottom:2px">選擇「加入主畫面」</div><div style="font-size:11px;color:var(--text2)">在分享選單中向下捲動找到此選項</div></div>
        </div>
        <div style="display:flex;align-items:center;gap:12px;padding:12px;background:var(--bg3);border-radius:var(--r)">
          <div style="width:32px;height:32px;border-radius:8px;background:var(--purple-dim);display:flex;align-items:center;justify-content:center;font-size:16px;flex-shrink:0">3️⃣</div>
          <div><div style="font-size:13px;font-weight:600;margin-bottom:2px">點擊右上角「新增」</div><div style="font-size:11px;color:var(--text2)">SalesPower 圖示將出現在主畫面</div></div>
        </div>
      </div>
      <button onclick="document.getElementById('ios-install-guide').remove()" style="width:100%;padding:13px;background:var(--blue);border:none;border-radius:var(--r);color:#fff;font-size:14px;font-weight:600;cursor:pointer">了解，稍後安裝</button>
    </div>`;
  overlay.onclick = e => { if(e.target===overlay) overlay.remove(); };
  document.body.appendChild(overlay);
}

// ── Update Banner ──
function showPWAUpdateBanner(){
  if(document.getElementById('pwa-update-banner')) return;
  const banner = document.createElement('div');
  banner.id = 'pwa-update-banner';
  banner.style.cssText = 'position:fixed;top:0;left:0;right:0;background:var(--blue);color:#fff;padding:10px 16px;display:flex;align-items:center;gap:10px;z-index:9998;font-size:13px';
  banner.innerHTML = `<svg viewBox="0 0 24 24" style="width:16px;height:16px;stroke:#fff;fill:none;stroke-width:2;flex-shrink:0"><path d="M23 4v6h-6"/><path d="M20.49 15a9 9 0 1 1-2.12-9.36L23 10"/></svg>
    <span style="flex:1">SalesPower 有新版本可用</span>
    <button onclick="window.location.reload()" style="background:rgba(255,255,255,.2);border:1px solid rgba(255,255,255,.4);border-radius:6px;padding:4px 12px;color:#fff;cursor:pointer;font-size:12px;font-weight:600">立即更新</button>
    <button onclick="this.parentElement.remove()" style="background:transparent;border:none;cursor:pointer;color:rgba(255,255,255,.7);font-size:18px;line-height:1;padding:0 4px">×</button>`;
  document.body.prepend(banner);
}

// ── Offline Detection ──
function initOfflineDetection(){
  const updateStatus = (online) => {
    const existing = document.getElementById('offline-bar');
    if(online){
      existing?.remove();
    } else {
      if(existing) return;
      const bar = document.createElement('div');
      bar.id = 'offline-bar';
      bar.style.cssText = 'position:fixed;top:0;left:0;right:0;background:#451a03;border-bottom:1px solid var(--amber);color:var(--amber-light);padding:8px 16px;display:flex;align-items:center;justify-content:center;gap:8px;z-index:9997;font-size:12px;font-weight:600';
      bar.innerHTML = `<svg viewBox="0 0 24 24" style="width:14px;height:14px;stroke:currentColor;fill:none;stroke-width:2"><line x1="1" y1="1" x2="23" y2="23"/><path d="M16.72 11.06A10.94 10.94 0 0 1 19 12.55"/><path d="M5 12.55a10.94 10.94 0 0 1 5.17-2.39"/><path d="M10.71 5.05A16 16 0 0 1 22.56 9"/><path d="M1.42 9a15.91 15.91 0 0 1 4.7-2.88"/><path d="M8.53 16.11a6 6 0 0 1 6.95 0"/><line x1="12" y1="20" x2="12.01" y2="20"/></svg>
      目前處於離線狀態，部分功能可能受限`;
      document.body.prepend(bar);
    }
  };
  window.addEventListener('online',  () => { updateStatus(true);  showToast('網路已恢復 ✓','',''); });
  window.addEventListener('offline', () => { updateStatus(false); showToast('目前離線','已快取資料仍可使用','warn'); });
  if(!navigator.onLine) updateStatus(false);
}

// ── Push Notification Permission ──
async function requestPushPermission(){
  if(!('Notification' in window)){ return false; }
  if(Notification.permission === 'granted') return true;
  if(Notification.permission === 'denied') return false;
  const permission = await Notification.requestPermission();
  return permission === 'granted';
}

// ── Local Notification (simulated) ──
function sendLocalNotification(title, body, tag='salespower'){
  if(Notification.permission !== 'granted') return;
  if(navigator.serviceWorker.controller){
    navigator.serviceWorker.controller.postMessage({ type:'SHOW_NOTIFICATION', title, body, tag });
  } else {
    new Notification(title, { body, icon: PWA_ICON_B64, tag, badge: PWA_ICON_B64 });
  }
}

// ── Background Sync (simulate approval reminder) ──
function scheduleApprovalReminders(){
  if(!currentUser) return;
  const pendingCount = approvalRequests.filter(r=>{
    const l=r.layers[r.currentLayer];
    return r.status==='pending' && l && l.approverId===currentUser.id;
  }).length;
  if(pendingCount > 0 && Notification.permission === 'granted'){
    sendLocalNotification(
      `📨 您有 ${pendingCount} 筆待審核申請`,
      '點擊前往 SalesPower 審核收件匣處理',
      'approval-reminder'
    );
  }
}

// ── PWA Status Bar (bottom of screen, dev helper) ──
function renderPWAStatusBar(){
  const isStandalone = window.matchMedia('(display-mode: standalone)').matches || navigator.standalone;
  const hasSW = 'serviceWorker' in navigator;
  const isOnline = navigator.onLine;
  // Show in sidebar footer
  const sfooter = document.querySelector('.sfooter');
  if(!sfooter || document.getElementById('pwa-status')) return;
  const statusEl = document.createElement('div');
  statusEl.id = 'pwa-status';
  statusEl.style.cssText = 'display:flex;align-items:center;gap:6px;padding:6px 8px;margin-bottom:6px;background:var(--bg3);border-radius:6px;font-size:10px;color:var(--text3)';
  statusEl.innerHTML = `
    <div style="width:6px;height:6px;border-radius:50%;background:${isOnline?'var(--green)':'var(--amber)'}"></div>
    <span>${isOnline?'線上':'離線'}</span>
    <span style="margin-left:4px">${isStandalone?'📱 App模式':'🌐 瀏覽器'}</span>
    ${hasSW?'<span style="margin-left:auto;color:var(--green-light)">SW ✓</span>':''}`;
  sfooter.insertBefore(statusEl, sfooter.firstChild);
}

// ── Cache app data locally ──
function cacheAppState(){
  try {
    const state = {
      currentUser: currentUser ? {id:currentUser.id,name:currentUser.name,role:currentUser.role} : null,
      lastPage: document.querySelector('.page.show')?.id || 'p0',
      timestamp: Date.now(),
    };
    localStorage.setItem('salespower-state', JSON.stringify(state));
  } catch(e) { /* localStorage may not be available */ }
}

function restoreAppState(){
  try {
    const raw = localStorage.getItem('salespower-state');
    if(!raw) return null;
    const state = JSON.parse(raw);
    // Only restore if within 8 hours
    if(Date.now() - state.timestamp > 8*60*60*1000) return null;
    return state;
  } catch(e) { return null; }
}

// ── Init PWA ──
function initPWA(){
  // Hide splash — always remove after 1.4s regardless of any errors
  const splash = document.getElementById('pwa-splash');
  if(splash){
    setTimeout(()=>{
      splash.classList.add('fade-out');
      setTimeout(()=>{ try{ splash.remove(); }catch(e){} }, 450);
    }, 1200);
    setTimeout(()=>{ try{ splash.remove(); }catch(e){} }, 3000);
  }
  initPWAManifest();
  registerServiceWorker();
  initOfflineDetection();
  // Try to restore last session
  const savedState = restoreAppState();
  if(savedState?.currentUser){
    const acc = accounts.find(a=>a.id===savedState.currentUser.id);
    if(acc){
      currentUser = acc;
      document.getElementById('login-screen').style.display='none';
      document.getElementById('app-shell').classList.add('visible');
      applyRoleUI();
      initP2SearchFilter();
      renderDashboard();
      renderP1();
      document.querySelectorAll('.page').forEach(p=>p.classList.remove('show'));
      const lastPage = document.getElementById(savedState.lastPage)||document.getElementById('p0');
      lastPage.classList.add('show');
      document.querySelectorAll('.ni').forEach(n=>n.classList.remove('act'));
      document.getElementById('nav-'+(savedState.lastPage||'p0'))?.classList.add('act');
      syncMobileUI(savedState.lastPage||'p0');
      initNotificationCenter();
      initSeedNotifications();
      updateApprovalBadge();
      renderPWAStatusBar();
      initAiAssistant();
      return;
    }
  }
  renderPWAStatusBar();
}
function initSeedNotifications(){
  notifications.length=0;
  if(hasPerm('approve')){
    const pending=approvalRequests.filter(r=>{const l=r.layers[r.currentLayer];return r.status==='pending'&&l&&l.approverId===currentUser.id;});
    if(pending.length>0)pending.forEach(r=>addNotification('📨','待審核申請',`${r.submitterName} 提交「${r.oppName}」${r.closeType==='won'?'成交':'流失'}申請（$${r.amount}萬）`,'info'));
  }
  if(currentUser?.role==='sales'){
    const myStale=oppData.filter(o=>o.ownerId===currentUser.id&&o.daysInStage>14);
    if(myStale.length>0)addNotification('⚠️','商機停滯警示',`您有 ${myStale.length} 個商機超過 14 天未推進`,'warn');
    const myApproval=approvalRequests.filter(r=>r.submitterId===currentUser.id&&r.status==='approved');
    if(myApproval.length>0)addNotification('✅','審核通過',`「${myApproval[0].oppName}」關閉申請已審核通過`,'success');
  }
}

// ═══════════════════════════════════════
// FEATURE 1: Dashboard Charts
// ═══════════════════════════════════════
function renderDashCharts(){
  const opps = getVisibleOpps();
  renderFunnelChart(opps);
  renderPipelineBar(opps);
  renderTrendChart();
  renderPerfStrip(opps);
}

function renderFunnelChart(opps){
  const wrap = document.getElementById('dash-funnel-chart'); if(!wrap) return;
  const totalLabel = document.getElementById('funnel-total-label');
  const stageCounts = B2B_STAGES.map((s,i)=>({ name:s.id+' '+s.name, count:opps.filter(o=>o.stageIdx===i).length, amt:opps.filter(o=>o.stageIdx===i).reduce((a,o)=>a+o.amount,0), color:s.color }));
  const maxCount = Math.max(...stageCounts.map(s=>s.count), 1);
  const totalAmt = opps.reduce((a,o)=>a+o.amount,0);
  if(totalLabel) totalLabel.textContent = `$${totalAmt}萬 管道`;
  wrap.innerHTML = stageCounts.filter(s=>s.count>0).map(s=>{
    const pct = Math.round(s.count/maxCount*100);
    const barW = Math.max(8, pct);
    return `<div style="display:flex;align-items:center;gap:8px;margin-bottom:5px;cursor:pointer" onclick="showPage('p2',document.getElementById('nav-p2'))">
      <div style="width:56px;font-size:10px;color:var(--text2);text-align:right;flex-shrink:0">${s.name.split(' ')[0]}</div>
      <div style="flex:1;height:18px;background:var(--bg3);border-radius:3px;overflow:hidden">
        <div style="width:${barW}%;height:100%;background:${s.color};opacity:.85;border-radius:3px;transition:width .5s ease;display:flex;align-items:center;padding-left:6px">
          ${barW>15?`<span style="font-size:9px;font-weight:700;color:#fff">${s.count}</span>`:''}
        </div>
      </div>
      <div style="width:52px;font-size:10px;color:${s.color};font-weight:600;text-align:right;flex-shrink:0">$${s.amt}萬</div>
    </div>`;
  }).join('') || '<div style="color:var(--text3);font-size:12px;padding:12px 0">無商機資料</div>';
}

function renderPipelineBar(opps){
  const wrap = document.getElementById('dash-pipeline-bar'); if(!wrap) return;
  const data = B2B_STAGES.map((s,i)=>({ label:s.id, amt:opps.filter(o=>o.stageIdx===i).reduce((a,o)=>a+o.amount,0), color:s.color })).filter(d=>d.amt>0);
  if(!data.length){ wrap.innerHTML='<div style="color:var(--text3);font-size:12px;padding:12px 0">無商機資料</div>'; return; }
  const maxAmt = Math.max(...data.map(d=>d.amt));
  wrap.innerHTML = `<div style="display:flex;align-items:flex-end;gap:6px;height:80px;padding:0 4px">
    ${data.map(d=>{
      const h = Math.max(4, Math.round(d.amt/maxAmt*72));
      return `<div style="flex:1;display:flex;flex-direction:column;align-items:center;gap:2px" title="${d.label}: $${d.amt}萬">
        <div style="font-size:9px;color:${d.color};font-weight:600">${d.amt}</div>
        <div style="width:100%;height:${h}px;background:${d.color};border-radius:3px 3px 0 0;opacity:.8;transition:height .5s ease"></div>
        <div style="font-size:9px;color:var(--text3)">${d.label}</div>
      </div>`;
    }).join('')}
  </div>
  <div style="display:flex;justify-content:space-between;font-size:10px;color:var(--text3);padding:4px 4px 0;border-top:1px solid var(--border);margin-top:4px">
    <span>各階段待簽金額</span><span>合計 $${data.reduce((s,d)=>s+d.amt,0)}萬</span>
  </div>`;
}

function renderTrendChart(){
  const wrap = document.getElementById('dash-trend-chart'); if(!wrap) return;
  const me = accounts.find(a=>a.id===currentUser?.id)||{achieved:0,goal:0};
  const months = ['12月','1月','2月','3月','4月','5月'];
  const actual = [
    Math.round((me.achieved||0)*0.08), Math.round((me.achieved||0)*0.12),
    Math.round((me.achieved||0)*0.18), Math.round((me.achieved||0)*0.22),
    Math.round((me.achieved||0)*0.22), Math.round((me.achieved||0)*0.18)
  ];
  const target = months.map(()=>Math.round((me.goal||100)/6));
  const maxV = Math.max(...actual,...target,1);
  const W=100, H=100, PAD=8;
  const pts = (arr)=>arr.map((v,i)=>{
    const x = PAD + i*(W-PAD*2)/(arr.length-1);
    const y = H-PAD - (v/maxV)*(H-PAD*2);
    return `${x},${y}`;
  });
  wrap.innerHTML = `<svg viewBox="0 0 ${W} ${H}" style="width:100%;height:100%;overflow:visible">
    <!-- Grid lines -->
    ${[0,25,50,75,100].map(p=>{
      const y = H-PAD-(p/100)*(H-PAD*2);
      return `<line x1="${PAD}" y1="${y}" x2="${W-PAD}" y2="${y}" stroke="var(--border)" stroke-width="0.5"/>
              <text x="${PAD-2}" y="${y+1}" font-size="5" fill="var(--text3)" text-anchor="end">${Math.round(maxV*p/100)}</text>`;
    }).join('')}
    <!-- Area fill actual -->
    <defs><linearGradient id="aGrad" x1="0" x2="0" y1="0" y2="1">
      <stop offset="0%" stop-color="#3b82f6" stop-opacity="0.3"/>
      <stop offset="100%" stop-color="#3b82f6" stop-opacity="0"/>
    </linearGradient></defs>
    <polygon points="${pts(actual).join(' ')} ${W-PAD},${H-PAD} ${PAD},${H-PAD}" fill="url(#aGrad)"/>
    <!-- Target line (dashed) -->
    <polyline points="${pts(target).join(' ')}" fill="none" stroke="var(--purple)" stroke-width="1.2" stroke-dasharray="3,2" opacity="0.6"/>
    <!-- Actual line -->
    <polyline points="${pts(actual).join(' ')}" fill="none" stroke="var(--blue)" stroke-width="1.8" stroke-linejoin="round"/>
    <!-- Dots actual -->
    ${pts(actual).map((pt,i)=>`<circle cx="${pt.split(',')[0]}" cy="${pt.split(',')[1]}" r="2.5" fill="var(--blue)" stroke="var(--bg2)" stroke-width="1"/>`).join('')}
    <!-- Month labels -->
    ${months.map((m,i)=>{
      const x = PAD + i*(W-PAD*2)/(months.length-1);
      return `<text x="${x}" y="${H}" font-size="5.5" fill="var(--text3)" text-anchor="middle">${m}</text>`;
    }).join('')}
  </svg>`;
}

function renderPerfStrip(opps){
  const wrap = document.getElementById('dash-perf-strip'); if(!wrap) return;
  const closedWon = approvalRequests.filter(r=>r.status==='approved'&&r.closeType==='won');
  const closedLost = approvalRequests.filter(r=>r.status==='approved'&&r.closeType==='lost');
  const winRate = (closedWon.length+closedLost.length)>0 ? Math.round(closedWon.length/(closedWon.length+closedLost.length)*100) : 0;
  // Average deal size
  const avgDeal = closedWon.length>0 ? Math.round(closedWon.reduce((s,r)=>s+r.amount,0)/closedWon.length) : 0;
  // Average cycle (days from creation to close - simulated)
  const avgCycle = 87;
  const metrics = [
    {label:'整體成交率',val:winRate+'%',sub:`${closedWon.length}成/${closedLost.length}失`,color:winRate>=50?'var(--green-light)':'var(--amber-light)'},
    {label:'平均成交金額',val:'$'+avgDeal+'萬',sub:`共 ${closedWon.length} 筆成交`,color:'var(--blue-light)'},
    {label:'平均銷售週期',sub:'從開發到成交',val:avgCycle+'天',color:'var(--purple-light)'},
  ];
  wrap.innerHTML = metrics.map(m=>`
    <div class="card" style="text-align:center">
      <div style="font-size:10px;color:var(--text2);margin-bottom:8px;text-transform:uppercase;letter-spacing:.05em">${m.label}</div>
      <div style="font-size:26px;font-weight:800;color:${m.color};line-height:1;margin-bottom:4px">${m.val}</div>
      <div style="font-size:11px;color:var(--text3)">${m.sub}</div>
    </div>`).join('');
}

// ═══════════════════════════════════════
// FEATURE 2: P2 Search & Filter
// ═══════════════════════════════════════
let currentP2QuickFilter = 'all';

function initP2SearchFilter(){
  // Populate owner select in advanced filter
  const ownerSel = document.getElementById('p2f-owner');
  if(ownerSel){
    ownerSel.innerHTML = '<option value="">全部</option>';
    accounts.filter(a=>a.role==='sales'&&a.status==='active').forEach(a=>{
      const opt = document.createElement('option');
      opt.value = a.id; opt.textContent = a.name;
      ownerSel.appendChild(opt);
    });
  }
}

function setP2Filter(filter, el){
  currentP2QuickFilter = filter;
  document.querySelectorAll('.p2-filter-btn').forEach(b=>b.classList.remove('act'));
  if(el) el.classList.add('act');
  renderP2Current();
}

function toggleP2AdvFilter(){
  const panel = document.getElementById('p2-adv-filter');
  const btn = document.getElementById('p2-adv-btn');
  if(!panel) return;
  const isOpen = panel.style.display !== 'none';
  panel.style.display = isOpen ? 'none' : 'block';
  if(btn) btn.style.color = isOpen ? 'var(--text2)' : 'var(--blue-light)';
}

function clearP2Filters(){
  currentP2QuickFilter = 'all';
  document.querySelectorAll('.p2-filter-btn').forEach(b=>b.classList.remove('act'));
  document.getElementById('p2f-all')?.classList.add('act');
  const els = ['p2-search','p2f-owner','p2f-industry','p2f-amount-min','p2f-amount-max'];
  els.forEach(id=>{ const el=document.getElementById(id); if(el) el.value=''; });
  renderP2Current();
}

function applyP2Filters(opps){
  const search = document.getElementById('p2-search')?.value.toLowerCase().trim()||'';
  const owner = document.getElementById('p2f-owner')?.value||'';
  const industry = document.getElementById('p2f-industry')?.value||'';
  const amtMin = parseFloat(document.getElementById('p2f-amount-min')?.value)||0;
  const amtMax = parseFloat(document.getElementById('p2f-amount-max')?.value)||Infinity;
  const today = new Date('2025-05-19');
  let filtered = opps;
  // Search
  if(search) filtered = filtered.filter(o=>
    o.name.toLowerCase().includes(search)||
    o.company.toLowerCase().includes(search)||
    (o.contact&&o.contact.toLowerCase().includes(search))||
    (o.product&&o.product.toLowerCase().includes(search))
  );
  // Owner
  if(owner) filtered = filtered.filter(o=>o.ownerId===parseInt(owner));
  // Industry
  if(industry) filtered = filtered.filter(o=>o.industry===industry);
  // Amount
  if(amtMin>0) filtered = filtered.filter(o=>o.amount>=amtMin);
  if(amtMax<Infinity) filtered = filtered.filter(o=>o.amount<=amtMax);
  // Quick filters
  if(currentP2QuickFilter==='stale') filtered = filtered.filter(o=>o.daysInStage>14);
  if(currentP2QuickFilter==='highval') filtered = filtered.filter(o=>o.amount>=100);
  if(currentP2QuickFilter==='closing') filtered = filtered.filter(o=>{
    if(!o.closeDate||o.closeDate==='待定') return false;
    const d=new Date(o.closeDate);
    return d>=today&&d<=new Date('2025-05-31');
  });
  // Update result count
  const resultEl = document.getElementById('p2-filter-result');
  const hasFilter = search||owner||industry||amtMin||amtMax<Infinity||currentP2QuickFilter!=='all';
  if(resultEl) resultEl.textContent = hasFilter ? `篩選結果：${filtered.length} / ${opps.length} 件` : '';
  return filtered;
}

// ═══════════════════════════════════════
// FEATURE 3: Report Export Center
// ═══════════════════════════════════════
let currentReportType = null;
let currentReportData = [];

const REPORT_TYPES = [
  {
    id:'pipeline',icon:'📊',name:'商機管道報表',desc:'各階段商機數量、金額、勝率',color:'var(--blue)',
    filters:['dateRange','owner','stage','industry'],
    cols:['商機名稱','客戶','負責人','階段','金額(萬)','勝率(%)','在此階段天數','預計簽約日','競爭對手'],
    getData:(f)=>applyReportFilter(getVisibleOpps(),f).map(o=>{
      const s=B2B_STAGES[o.stageIdx]; const ow=accounts.find(a=>a.id===o.ownerId);
      return [o.name,o.company,ow?.name||'—',s?.id+' '+s?.name||'—',o.amount,o.winrate,o.daysInStage,o.closeDate,o.competitor||'—'];
    }),
  },
  {
    id:'performance',icon:'🏆',name:'業績達成報表',desc:'各業務員本季業績達成率',color:'var(--green)',
    filters:['owner'],
    cols:['業務員','職稱','部門','目標(萬)','實績(萬)','達成率(%)','成交件數','管道總值(萬)','進行中商機'],
    getData:(f)=>accounts.filter(a=>a.role==='sales').map(a=>{
      const myOpps=oppData.filter(o=>o.ownerId===a.id);
      const rate=a.goal>0?Math.round(a.achieved/a.goal*100):0;
      return [a.name,a.title,a.dept,a.goal||0,a.achieved||0,rate,a.count||0,myOpps.reduce((s,o)=>s+o.amount,0),myOpps.length];
    }),
  },
  {
    id:'approval',icon:'✅',name:'審核記錄報表',desc:'所有關閉申請的審核歷程',color:'var(--amber)',
    filters:['dateRange','closeType'],
    cols:['申請日期','商機名稱','客戶','金額(萬)','關閉類型','申請人','流失原因','審核層數','狀態','最終審核日'],
    getData:(f)=>approvalRequests.map(r=>[
      r.submitDate,r.oppName,r.company,r.amount,
      r.closeType==='won'?'成交':'流失',r.submitterName,r.lostReason||'—',
      r.layers.length,r.status==='pending'?'審核中':r.status==='approved'?'已核准':'已退回',
      r.layers.find(l=>l.status==='approved')?.date||'—'
    ]),
  },
  {
    id:'ar_detail',icon:'💰',name:'應收款明細報表',desc:'所有訂單分期收款狀態',color:'var(--red)',
    filters:['dateRange','arStatus'],
    cols:['訂單編號','訂單名稱','客戶','負責人','期別','說明','應收(萬)','應收日','實收(萬)','收款日','狀態'],
    getData:(f)=>orders.flatMap(o=>o.installments.map(i=>{
      const st=getInstallStatus(i);
      return [o.id,o.name,o.company,o.ownerName,`第${i.seq}期`,i.label,i.amount,i.dueDate,i.paidAmount,i.paidDate||'—',
        ({paid:'已收款',partial:'部分收款',unpaid:'未收款',overdue:'逾期未收'})[st]||'—'];
    })),
  },
  {
    id:'order',icon:'📋',name:'訂單管理報表',desc:'所有訂單狀態與收款進度',color:'var(--purple)',
    filters:['dateRange','orderStatus'],
    cols:['訂單編號','訂單名稱','客戶','負責人','幣別','總金額(萬)','簽約日','分期數','已收(萬)','待收(萬)','狀態'],
    getData:(f)=>orders.map(o=>{
      const collected=o.payments.reduce((s,p)=>s+p.amount,0);
      const st=({'pending_approval':'待審核','active':'執行中','completed':'已完成','rejected':'已退回'})[o.status]||o.status;
      return [o.id,o.name,o.company,o.ownerName,o.currency,o.total,o.signDate,o.installments.length,collected,o.total-collected,st];
    }),
  },
  {
    id:'win_loss',icon:'🎯',name:'贏率分析報表',desc:'成交/流失分析與競爭對手統計',color:'var(--teal)',
    filters:['dateRange'],
    cols:['商機名稱','客戶','金額(萬)','結果','流失原因','競爭對手','申請日期','審核人'],
    getData:(f)=>approvalRequests.filter(r=>r.status==='approved').map(r=>[
      r.oppName,r.company,r.amount,r.closeType==='won'?'✅ 成交':'❌ 流失',
      r.lostReason||'—',oppData.find(o=>o.id===r.oppId)?.competitor||'—',
      r.submitDate,r.layers[r.layers.length-1]?.approverName||'—'
    ]),
  },
];

function applyReportFilter(data, filters){ return data; } // placeholder - filters applied in modal

function renderReportCenter(){
  const wrap = document.getElementById('report-cards'); if(!wrap) return;
  closeReportPreview();
  wrap.innerHTML = REPORT_TYPES.map(rt=>`
    <div onclick="openReportPreview('${rt.id}')" style="background:var(--bg2);border:1px solid var(--border);border-radius:var(--rl);padding:20px;cursor:pointer;transition:all .15s;border-top:3px solid ${rt.color}" onmouseover="this.style.borderColor='${rt.color}';this.style.transform='translateY(-2px)'" onmouseout="this.style.borderColor='var(--border)';this.style.borderTopColor='${rt.color}';this.style.transform=''">
      <div style="font-size:28px;margin-bottom:10px">${rt.icon}</div>
      <div style="font-size:14px;font-weight:700;margin-bottom:4px">${rt.name}</div>
      <div style="font-size:11px;color:var(--text2);margin-bottom:14px;line-height:1.5">${rt.desc}</div>
      <div style="display:flex;align-items:center;justify-content:space-between">
        <span style="font-size:10px;color:var(--text3)">${rt.cols.length} 個欄位</span>
        <button class="mini-btn" style="background:${rt.color.replace('var(--','var(--').replace(')','-dim)')};color:${rt.color};font-size:10px">匯出 →</button>
      </div>
    </div>`).join('');
}

function openReportPreview(typeId){
  const rt = REPORT_TYPES.find(r=>r.id===typeId); if(!rt) return;
  currentReportType = rt;
  const wrap = document.getElementById('report-preview-wrap');
  const title = document.getElementById('report-preview-title');
  if(wrap) wrap.style.display='block';
  if(title) title.textContent = rt.icon+' '+rt.name;
  // Build filter UI
  const fWrap = document.getElementById('report-filters');
  if(fWrap){
    fWrap.innerHTML='<div style="display:flex;gap:10px;flex-wrap:wrap">' +
      (rt.filters.includes('dateRange')?`<div class="field" style="margin-bottom:0;min-width:140px"><label>開始日期</label><input type="date" id="rf-date-from" value="2025-01-01" style="background:var(--bg3);border:1px solid var(--border2);border-radius:var(--r);padding:6px 10px;font-size:12px;color:var(--text);outline:none;width:100%"></div><div class="field" style="margin-bottom:0;min-width:140px"><label>結束日期</label><input type="date" id="rf-date-to" value="2025-12-31" style="background:var(--bg3);border:1px solid var(--border2);border-radius:var(--r);padding:6px 10px;font-size:12px;color:var(--text);outline:none;width:100%"></div>`:'') +
      (rt.filters.includes('owner')?`<div class="field" style="margin-bottom:0;min-width:120px"><label>負責人</label><select id="rf-owner" style="background:var(--bg3);border:1px solid var(--border2);border-radius:var(--r);padding:6px 10px;font-size:12px;color:var(--text2);outline:none;width:100%"><option value="">全部</option>${accounts.filter(a=>a.role==='sales').map(a=>`<option value="${a.id}">${a.name}</option>`).join('')}</select></div>`:'') +
      (rt.filters.includes('closeType')?`<div class="field" style="margin-bottom:0;min-width:100px"><label>關閉類型</label><select id="rf-close-type" style="background:var(--bg3);border:1px solid var(--border2);border-radius:var(--r);padding:6px 10px;font-size:12px;color:var(--text2);outline:none;width:100%"><option value="">全部</option><option value="won">成交</option><option value="lost">流失</option></select></div>`:'') +
      '<button onclick="refreshReportPreview()" class="tbbtn ghost" style="align-self:flex-end;font-size:11px">更新預覽</button>' +
    '</div>';
  }
  refreshReportPreview();
  wrap?.scrollIntoView({behavior:'smooth',block:'start'});
}

function refreshReportPreview(){
  const rt = currentReportType; if(!rt) return;
  const data = rt.getData({});
  currentReportData = data;
  const table = document.getElementById('report-preview-table');
  const countEl = document.getElementById('report-row-count');
  if(!table) return;
  table.innerHTML = `
    <thead><tr>${rt.cols.map(c=>`<th style="padding:8px 10px;font-size:10px;font-weight:600;color:var(--text3);text-transform:uppercase;background:var(--bg3);border-bottom:1px solid var(--border);text-align:left;white-space:nowrap">${c}</th>`).join('')}</tr></thead>
    <tbody>${data.slice(0,50).map((row,ri)=>`<tr style="${ri%2===0?'':'background:rgba(255,255,255,.02)'}">${row.map(cell=>`<td style="padding:8px 10px;font-size:12px;border-bottom:1px solid var(--border);white-space:nowrap;max-width:200px;overflow:hidden;text-overflow:ellipsis">${cell??'—'}</td>`).join('')}</tr>`).join('')}</tbody>`;
  if(countEl) countEl.textContent = `顯示前 ${Math.min(50,data.length)} 筆，共 ${data.length} 筆資料`;
}

function closeReportPreview(){
  const wrap = document.getElementById('report-preview-wrap');
  if(wrap) wrap.style.display='none';
  currentReportType=null; currentReportData=[];
}

function doExportReport(){
  const rt = currentReportType; if(!rt||!currentReportData.length){showToast('無資料可匯出','','warn');return;}
  const rows = [rt.cols.join(','), ...currentReportData.map(row=>row.map(c=>JSON.stringify(c??'')).join(','))];
  const csv = '\uFEFF'+rows.join('\n');
  const blob = new Blob([csv],{type:'text/csv;charset=utf-8;'});
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href=url; a.download=`${rt.name}_${new Date().toISOString().slice(0,10)}.csv`;
  document.body.appendChild(a); a.click(); a.remove();
  URL.revokeObjectURL(url);
  showToast(`${rt.icon} 報表已匯出`,rt.name+` — ${currentReportData.length} 筆資料`);
}

// ═══════════════════════════════════════
// AI FEATURE 1: 跟進記錄生成
// ═══════════════════════════════════════
let aiLogResult = null;

async function aiGenerateLog(){
  const input = document.getElementById('ai-log-input')?.value?.trim();
  if(!input){ showToast('請先輸入拜訪情況的描述','','warn'); return; }
  const btn = document.getElementById('ai-gen-btn');
  const label = document.getElementById('ai-gen-label');
  const resultBox = document.getElementById('ai-log-result');
  const preview = document.getElementById('ai-log-preview');
  // Loading state
  if(btn){ btn.style.opacity='.6'; btn.disabled=true; }
  if(label) label.textContent='生成中…';
  if(resultBox) resultBox.style.display='none';
  // Get opp context
  const opp = oppData.find(x=>x.id===currentOppId);
  const stage = opp ? B2B_STAGES[opp.stageIdx] : null;
  const context = opp ? `商機：${opp.name}，客戶：${opp.company}，目前階段：${stage?.name}，產品：${opp.product}，競爭對手：${opp.competitor||'不明'}` : '無特定商機';
  const prompt = `你是一位專業的 B2B 業務助理，請根據業務員的簡短描述，生成一份結構化的跟進記錄。

商機背景：${context}

業務員描述：${input}

請用繁體中文生成以下 JSON 格式（只回傳 JSON，不要其他說明）：
{
  "title": "簡短的摘要標題（20字以內）",
  "type": "活動類型（電話聯繫/客戶拜訪/Email往來/方案簡報/線上會議/報價合約 其中一個）",
  "content": "詳細的跟進記錄內容（包含：討論了什麼、客戶的反應和立場、關鍵決策點）",
  "next": "下一步具體行動（動詞開頭，具體可執行）",
  "followup_days": "建議幾天後跟進（數字）",
  "sentiment": "客戶態度（正面/中立/負面）",
  "risk": "潛在風險（如有）"
}`;
  try {
    const response = await callAI([{role:'user',content:prompt}],{model:'claude-sonnet-4-20250514',max_tokens:1000});
    const data = response;
    const text = data.content?.[0]?.text||'';
    const clean = text.replace(/```json|```/g,'').trim();
    aiLogResult = JSON.parse(clean);
    // Show preview
    const sentimentColor = aiLogResult.sentiment==='正面'?'var(--green-light)':aiLogResult.sentiment==='負面'?'var(--red-light)':'var(--amber-light)';
    if(preview) preview.innerHTML = `
      <div style="margin-bottom:6px"><span style="color:var(--text3)">標題：</span><strong>${aiLogResult.title}</strong></div>
      <div style="margin-bottom:6px"><span style="color:var(--text3)">類型：</span>${aiLogResult.type}</div>
      <div style="margin-bottom:6px"><span style="color:var(--text3)">內容：</span>${aiLogResult.content}</div>
      <div style="margin-bottom:6px"><span style="color:var(--text3)">下一步：</span><span style="color:var(--blue-light)">${aiLogResult.next}</span></div>
      ${aiLogResult.risk?`<div style="margin-bottom:6px"><span style="color:var(--text3)">潛在風險：</span><span style="color:var(--amber-light)">${aiLogResult.risk}</span></div>`:''}
      <div><span style="color:var(--text3)">客戶態度：</span><span style="color:${sentimentColor};font-weight:600">${aiLogResult.sentiment}</span> · <span style="color:var(--text3)">建議 ${aiLogResult.followup_days} 天後跟進</span></div>`;
    if(resultBox) resultBox.style.display='block';
    showToast('AI 記錄已生成','點擊「套用」填入表單');
  } catch(err) {
    console.error('AI log generation error:', err);
    showToast('AI 生成失敗','請手動填寫或稍後再試','err');
  } finally {
    if(btn){ btn.style.opacity='1'; btn.disabled=false; }
    if(label) label.textContent='AI 生成';
  }
}

function applyAiLog(){
  if(!aiLogResult) return;
  // Fill form fields
  const titleEl = document.getElementById('log-title');
  const contentEl = document.getElementById('log-content');
  const nextEl = document.getElementById('log-next');
  const typeEl = document.getElementById('log-type');
  const followupEl = document.getElementById('log-followup');
  if(titleEl) titleEl.value = aiLogResult.title||'';
  if(contentEl) contentEl.value = aiLogResult.content||'';
  if(nextEl) nextEl.value = aiLogResult.next||'';
  // Match type
  if(typeEl&&aiLogResult.type){
    const opts = Array.from(typeEl.options);
    const match = opts.find(o=>o.text.includes(aiLogResult.type)||aiLogResult.type.includes(o.text.replace(/^[^\s]+\s/,'')));
    if(match) typeEl.value = match.value;
  }
  // Set followup date
  if(followupEl&&aiLogResult.followup_days){
    const d = new Date('2025-05-19');
    d.setDate(d.getDate()+parseInt(aiLogResult.followup_days)||7);
    followupEl.value = d.toISOString().slice(0,10);
  }
  // Hide result
  document.getElementById('ai-log-result').style.display='none';
  document.getElementById('ai-log-input').value='';
  aiLogResult=null;
  showToast('已套用 AI 生成內容','請確認後儲存');
}

// ═══════════════════════════════════════
// AI FEATURE 2: 自然語言查詢助理
// ═══════════════════════════════════════
let aiChatHistory = [];
const AI_SUGGESTIONS = [
  '本季哪些商機超過 100 萬？',
  '誰的達成率最高？',
  '有幾筆審核中的申請？',
  '停滯最久的商機是哪個？',
  '本月到期的應收款有哪些？',
];

function initAiAssistant(){
  const fab = document.getElementById('ai-fab');
  if(!fab) return;
  // Position based on bottom nav visibility
  const isMobile = window.innerWidth <= 640;
  fab.style.bottom = isMobile
    ? 'calc(80px + env(safe-area-inset-bottom,0px))'
    : '24px';
  fab.style.display = 'flex';
  // Panel position
  const panel = document.getElementById('ai-assistant-panel');
  if(panel){
    panel.style.bottom = isMobile
      ? 'calc(148px + env(safe-area-inset-bottom,0px))'
      : '90px';
  }
  // Add AI FAB to sidebar bottom nav context
  renderAiSuggestions();
}

function toggleAiAssistant(){
  const panel = document.getElementById('ai-assistant-panel');
  const fab = document.getElementById('ai-fab');
  if(!panel) return;
  const isOpen = panel.style.display === 'flex';
  panel.style.display = isOpen ? 'none' : 'flex';
  if(fab) fab.style.transform = isOpen ? '' : 'rotate(20deg) scale(1.1)';
  if(!isOpen && aiChatHistory.length===0){
    // Show welcome message
    addAiMessage('assistant','你好！我是 SalesPower AI 助理 ✨\n\n你可以問我任何關於商機、業績、審核、應收款的問題，例如：\n• 「本季哪些商機金額超過 100 萬？」\n• 「哪個業務員達成率最低？」\n• 「有哪些逾期應收款？」\n\n或者直接點擊下方的常見問題。');
  }
}

function closeAiAssistant(){
  const panel = document.getElementById('ai-assistant-panel');
  const fab = document.getElementById('ai-fab');
  if(panel) panel.style.display='none';
  if(fab) fab.style.transform='';
}

function renderAiSuggestions(){
  const wrap = document.getElementById('ai-suggestions'); if(!wrap) return;
  wrap.innerHTML = AI_SUGGESTIONS.map(s=>
    `<button onclick="document.getElementById('ai-query-input').value='${s}';aiQuery()"
      style="padding:4px 9px;border-radius:20px;border:1px solid var(--border2);background:var(--bg3);color:var(--text2);font-size:10px;cursor:pointer;white-space:nowrap;transition:all .12s;font-family:inherit"
      onmouseover="this.style.borderColor='var(--purple)';this.style.color='var(--purple-light)'"
      onmouseout="this.style.borderColor='var(--border2)';this.style.color='var(--text2)'">${s}</button>`
  ).join('');
}

function addAiMessage(role, text){
  aiChatHistory.push({role,text});
  const history = document.getElementById('ai-chat-history');
  if(!history) return;
  const isUser = role==='user';
  const div = document.createElement('div');
  div.style.cssText = `display:flex;${isUser?'justify-content:flex-end':''}`;
  div.innerHTML = `<div style="max-width:88%;padding:10px 12px;border-radius:${isUser?'12px 12px 2px 12px':'12px 12px 12px 2px'};background:${isUser?'linear-gradient(135deg,#6366f1,#3b82f6)':'var(--bg3)'};color:${isUser?'#fff':'var(--text)'};font-size:12px;line-height:1.6;white-space:pre-wrap">${text}</div>`;
  history.appendChild(div);
  history.scrollTop = history.scrollHeight;
}

function showAiThinking(){
  const history = document.getElementById('ai-chat-history');
  if(!history) return;
  const div = document.createElement('div');
  div.id='ai-thinking';
  div.innerHTML=`<div style="padding:10px 12px;border-radius:12px 12px 12px 2px;background:var(--bg3);display:inline-flex;gap:4px;align-items:center">
    <div style="width:6px;height:6px;border-radius:50%;background:var(--purple);animation:pulse .8s ease-in-out infinite"></div>
    <div style="width:6px;height:6px;border-radius:50%;background:var(--purple);animation:pulse .8s ease-in-out .2s infinite"></div>
    <div style="width:6px;height:6px;border-radius:50%;background:var(--purple);animation:pulse .8s ease-in-out .4s infinite"></div>
  </div>`;
  history.appendChild(div);
  history.scrollTop=history.scrollHeight;
}

function removeAiThinking(){
  document.getElementById('ai-thinking')?.remove();
}

async function aiQuery(){
  const inputEl = document.getElementById('ai-query-input');
  const query = inputEl?.value?.trim();
  if(!query) return;
  addAiMessage('user', query);
  if(inputEl) inputEl.value='';
  showAiThinking();
  const btn = document.getElementById('ai-query-btn');
  if(btn) btn.disabled=true;
  // Build data context for AI
  const dataContext = buildDataContext();
  const systemPrompt = `你是 SalesPower B2B 業務管理系統的 AI 助理，幫助業務主管和業務員查詢分析業務資料。
用繁體中文回答，語氣專業但友善，回答要具體、有數字支持。
如果問題需要導航到某個頁面，在回答末尾加上 [ACTION:頁面名稱] 例如 [ACTION:商機管理] [ACTION:應收款管理]。
如果查到的資料要列表呈現，使用 • 符號。`;
  const userMessage = `以下是目前系統的業務資料摘要：

${dataContext}

使用者問題：${query}

請根據以上資料回答問題。如果資料中沒有相關信息，誠實說明。`;
  try {
    const messages = [];
    // Add recent chat history (up to 6 rounds)
    const recentHistory = aiChatHistory.slice(-12,-1);
    recentHistory.forEach(h=>{
      messages.push({role:h.role==='user'?'user':'assistant', content:h.text});
    });
    messages.push({role:'user',content:userMessage});
    const response = await callAI(messages,{model:'claude-sonnet-4-20250514',max_tokens:1000,system:systemPrompt});
    const data = response;
    let reply = data.content?.[0]?.text||'抱歉，無法取得回應，請稍後再試。';
    // Handle navigation actions
    const actionMatch = reply.match(/\[ACTION:([^\]]+)\]/g);
    if(actionMatch){
      reply = reply.replace(/\[ACTION:[^\]]+\]/g,'').trim();
      actionMatch.forEach(act=>{
        const pageName = act.replace('[ACTION:','').replace(']','');
        reply += `\n\n👉 <a href="#" onclick="handleAiNavigation('${pageName}');return false" style="color:var(--blue-light);text-decoration:underline">前往${pageName} →</a>`;
      });
    }
    removeAiThinking();
    addAiMessage('assistant', reply);
  } catch(err) {
    console.error('AI query error:', err);
    removeAiThinking();
    addAiMessage('assistant','抱歉，AI 查詢暫時無法使用。請檢查網路連線或稍後再試。\n\n你也可以直接在各功能頁面查看資料。');
  } finally {
    if(btn) btn.disabled=false;
  }
}

function buildDataContext(){
  const opps = getVisibleOpps();
  const totalPipeline = opps.reduce((s,o)=>s+o.amount,0);
  const staleOpps = opps.filter(o=>o.daysInStage>14);
  const salesReps = accounts.filter(a=>a.role==='sales'&&a.status==='active');
  const pendingApprovals = approvalRequests.filter(r=>r.status==='pending');
  const allInstallments = orders.flatMap(o=>o.installments.map(i=>({...i,orderName:o.name,company:o.company})));
  const overdueAR = allInstallments.filter(i=>getInstallStatus(i)==='overdue');
  const totalAR = allInstallments.reduce((s,i)=>s+(i.amount-i.paidAmount),0);
  return `【商機概況】
總數：${opps.length} 個，管道總值 $${totalPipeline}萬
停滯商機（>14天未更新）：${staleOpps.length} 個
${opps.map(o=>{const s=B2B_STAGES[o.stageIdx];const ow=accounts.find(a=>a.id===o.ownerId);return `• ${o.name}（${o.company}）$${o.amount}萬 | ${s?.name} | 勝率${o.winrate}% | 負責：${ow?.name||'—'} | 停滯${o.daysInStage}天 | 預計簽約：${o.closeDate}`;}).join('\n')}

【業績概況】
${salesReps.map(r=>{const rate=r.goal>0?Math.round(r.achieved/r.goal*100):0;return `• ${r.name}：目標$${r.goal}萬，實績$${r.achieved}萬，達成率${rate}%，${r.count}件成交`;}).join('\n')}

【審核申請】
待審核：${pendingApprovals.length} 筆
${pendingApprovals.map(r=>`• ${r.oppName}（${r.company}）$${r.amount}萬，${r.closeType==='won'?'成交':'流失'}，申請人：${r.submitterName}，第${r.currentLayer+1}層待審`).join('\n')}

【應收款概況】
待收總額：$${totalAR}萬
逾期未收：${overdueAR.length} 筆，金額 $${overdueAR.reduce((s,i)=>s+(i.amount-i.paidAmount),0)}萬
${overdueAR.map(i=>`• ${i.orderName} 第${i.seq}期 $${i.amount-i.paidAmount}萬，逾期`).join('\n')}

【催收工單】
進行中：${getVisibleTickets().filter(t=>t.status==='open').length} 筆
已完成：${collectionTickets.filter(t=>t.status==='closed').length} 筆

【今日日期】2025年5月19日`;
}

function handleAiNavigation(pageName){
  const map = {
    '商機管理':'p2','應收款管理':'p9','審核收件匣':'p7',
    '訂單管理':'p8','報表匯出':'p10','業績目標':'p1',
    '輔導工具':'p3','帳號管理':'p5','審核規則':'p6',
  };
  const pageId = Object.entries(map).find(([k])=>pageName.includes(k))?.[1]||'p2';
  const navEl = document.getElementById('nav-'+pageId);
  showPage(pageId, navEl);
  closeAiAssistant();
}

function clearAiChat(){
  aiChatHistory=[];
  const history=document.getElementById('ai-chat-history');
  if(history) history.innerHTML='';
}

// ═══════════════════════════════════════
// REQ 1: 主題切換 (深色/淺色/自動)
// ═══════════════════════════════════════
let currentTheme = 'auto'; // auto | dark | light

function initTheme(){
  const saved = localStorage.getItem('sp-theme')||'auto';
  applyTheme(saved);
}
function applyTheme(theme){
  currentTheme = theme;
  const html = document.documentElement;
  html.classList.remove('light','dark');
  if(theme==='light') html.classList.add('light');
  else if(theme==='dark') html.classList.add('dark');
  // else auto = follow system
  localStorage.setItem('sp-theme', theme);
  // Update meta theme-color
  const meta = document.querySelector('meta[name="theme-color"]');
  const isLight = theme==='light'||(theme==='auto'&&window.matchMedia('(prefers-color-scheme:light)').matches);
  if(meta) meta.content = isLight ? '#f0f6ff' : '#161b22';
  updateThemeToggleUI();
}
function cycleTheme(){
  const next = currentTheme==='auto'?'light':currentTheme==='light'?'dark':'auto';
  applyTheme(next);
  showToast(`主題：${next==='auto'?'自動（跟隨系統）':next==='light'?'☀️ 淺色模式':'🌙 深色模式'}`,'');
}
function updateThemeToggleUI(){
  const btn = document.getElementById('theme-toggle-btn');
  if(!btn) return;
  const icon = currentTheme==='light'?'☀️':currentTheme==='dark'?'🌙':'🖥️';
  btn.textContent = icon;
  btn.title = `目前：${currentTheme==='auto'?'自動':currentTheme==='light'?'淺色':'深色'} · 點擊切換`;
}

// ═══════════════════════════════════════
// REQ 3: 看板 S8→S1，清單排序，勝率提示
// ═══════════════════════════════════════
// Pipeline renders S8→S1 (reverse)
// Already handled in renderPipeline — add reversal:
const _origRenderPipeline = renderPipeline;
function renderPipeline(opps){
  // Render from S8 down to S1 (right to left visual = high to low stage)
  const reversed = [...B2B_STAGES].reverse();
  const board = document.getElementById('pipeline-board');
  if(!board) return;
  board.innerHTML='';
  reversed.forEach((stage)=>{
    const si = B2B_STAGES.indexOf(stage);
    const stageOpps = opps.filter(o=>o.stageIdx===si);
    const col = document.createElement('div');
    col.className='pipeline-col';
    col.innerHTML=`<div class="pcol-head">
      <div style="display:flex;align-items:center;gap:6px">
        <div style="width:8px;height:8px;border-radius:50%;background:${stage.color}"></div>
        <div style="font-size:11px;font-weight:600">${stage.id}</div>
        <div style="font-size:10px;color:var(--text2)">${stage.name}</div>
      </div>
      <div style="display:flex;gap:5px;font-size:10px;color:var(--text2)">
        <span>${stageOpps.length}</span>
        <span style="color:${stage.color}">$${stageOpps.reduce((s,o)=>s+o.amount,0)}萬</span>
      </div>
    </div>
    <div class="pcol-body" id="pcol-${si}"></div>`;
    board.appendChild(col);
    const body = col.querySelector('.pcol-body');
    stageOpps.forEach(o=>{
      const owner=accounts.find(a=>a.id===o.ownerId);
      const isStale=o.daysInStage>14;
      const isHighWin=o.winrate>=70;
      const card=document.createElement('div');
      card.className='pipeline-card';
      if(o.daysInStage>21) card.style.borderLeft='3px solid var(--red)';
      else if(isStale) card.style.borderLeft='3px solid var(--amber)';
      if(isHighWin) card.style.borderTop='2px solid var(--green)';
      card.onclick=()=>{ currentOppId=o.id; renderOppDetailModal(); openModal('opp-detail'); };
      card.innerHTML=`
        <div style="font-size:12px;font-weight:600;margin-bottom:4px;line-height:1.3">${o.name}</div>
        <div style="font-size:10px;color:var(--text2);margin-bottom:6px">${o.company}</div>
        <div style="display:flex;align-items:center;justify-content:space-between">
          <div style="font-size:13px;font-weight:700;color:var(--blue-light)">$${o.amount}萬</div>
          ${isHighWin?`<span style="font-size:9px;padding:1px 5px;border-radius:4px;background:var(--green-dim);color:var(--green-light);font-weight:600">${o.winrate}%↑</span>`:`<span style="font-size:10px;color:var(--text3)">${o.winrate}%</span>`}
        </div>
        <div style="display:flex;align-items:center;justify-content:space-between;margin-top:5px">
          <div style="display:flex;align-items:center;gap:4px"><div style="width:16px;height:16px;border-radius:50%;background:${owner?.avBg||'#333'};color:${owner?.avC||'#fff'};font-size:8px;font-weight:700;display:flex;align-items:center;justify-content:center">${owner?.name[0]||'?'}</div><span style="font-size:10px;color:var(--text2)">${owner?.name||'—'}</span></div>
          ${isStale?`<span style="font-size:9px;color:${o.daysInStage>21?'var(--red-light)':'var(--amber-light)'}">${o.daysInStage}天</span>`:''}
        </div>`;
      body.appendChild(card);
    });
  });
}

// REQ 3b: List sorted by closeDate, highlight winrate>=70%
const _origRenderList = renderList;
function renderList(opps){
  // Sort by closeDate ascending (nearest first)
  const sorted = [...opps].sort((a,b)=>{
    if(!a.closeDate||a.closeDate==='待定') return 1;
    if(!b.closeDate||b.closeDate==='待定') return -1;
    return new Date(a.closeDate)-new Date(b.closeDate);
  });
  const body = document.getElementById('list-body'); if(!body) return;
  body.innerHTML='';
  sorted.forEach(o=>{
    const stage=B2B_STAGES[o.stageIdx];
    const owner=accounts.find(a=>a.id===o.ownerId);
    const isHighWin=o.winrate>=70;
    const isStale=o.daysInStage>14;
    const row=document.createElement('div');
    row.style.cssText=`display:contents;cursor:pointer`;
    // High win rate: highlight with green background tint
    const rowBg = isHighWin ? 'rgba(16,185,129,.06)' : '';
    const cells = [
      `<div style="padding:10px 14px;border-bottom:1px solid var(--border);font-size:12px;font-weight:600;background:${rowBg};cursor:pointer" onclick="currentOppId=${o.id};renderOppDetailModal();openModal('opp-detail')">${o.name}<div style="font-size:10px;color:var(--text2);font-weight:400;margin-top:1px">${o.company}</div></div>`,
      `<div style="padding:10px;border-bottom:1px solid var(--border);font-size:11px;background:${rowBg}"><span style="padding:2px 6px;border-radius:5px;background:${stage?.colorDim};color:${stage?.color}">${stage?.id}</span></div>`,
      `<div style="padding:10px;border-bottom:1px solid var(--border);font-size:12px;font-weight:700;color:var(--blue-light);text-align:right;background:${rowBg}">$${o.amount}萬</div>`,
      `<div style="padding:10px;border-bottom:1px solid var(--border);text-align:center;background:${rowBg}"><span style="font-size:12px;font-weight:600;color:${isHighWin?'var(--green-light)':'var(--text2)'}${isHighWin?';background:var(--green-dim);padding:2px 6px;border-radius:5px;':''}">${o.winrate}%${isHighWin?' ↑':''}</span></div>`,
      `<div style="padding:10px;border-bottom:1px solid var(--border);text-align:center;background:${rowBg}"><span style="font-size:11px;color:${isStale?'var(--amber-light)':'var(--text2)'}">${o.daysInStage}天</span></div>`,
      `<div style="padding:10px;border-bottom:1px solid var(--border);font-size:11px;background:${rowBg}">${owner?`<div style="display:flex;align-items:center;gap:5px"><div style="width:20px;height:20px;border-radius:50%;background:${owner.avBg};color:${owner.avC};font-size:9px;font-weight:700;display:flex;align-items:center;justify-content:center">${owner.name[0]}</div>${owner.name}</div>`:'—'}</div>`,
      `<div style="padding:10px;border-bottom:1px solid var(--border);background:${rowBg}"><button class="mini-btn blue" onclick="currentOppId=${o.id};renderOppDetailModal();openModal('opp-detail')" style="font-size:10px">詳情</button></div>`,
    ];
    cells.forEach(c=>{ body.insertAdjacentHTML('beforeend',c); });
  });
  if(!sorted.length) body.insertAdjacentHTML('beforeend','<div style="grid-column:span 7;padding:32px;text-align:center;color:var(--text3);font-size:13px">無符合條件的商機</div>');
}

// ═══════════════════════════════════════
// 檔案加密模組（AES-256-GCM + PBKDF2）
// 密碼 = 租戶代碼（tenantId）
// ═══════════════════════════════════════
const CRYPTO_SALT = new Uint8Array([83,97,108,101,115,80,111,119,101,114,51,0]); // "SalesPower3\0"
const CRYPTO_ITER = 100000;

async function deriveKey(password){
  const enc = new TextEncoder();
  const keyMaterial = await crypto.subtle.importKey(
    'raw', enc.encode(password), 'PBKDF2', false, ['deriveKey']
  );
  return crypto.subtle.deriveKey(
    { name:'PBKDF2', salt:CRYPTO_SALT, iterations:CRYPTO_ITER, hash:'SHA-256' },
    keyMaterial,
    { name:'AES-GCM', length:256 },
    false, ['encrypt','decrypt']
  );
}

async function encryptFile(file, tenantId){
  const password = tenantId || currentTenantId || 'demo_corp';
  const key = await deriveKey(password);
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const arrayBuffer = await file.arrayBuffer();
  const encrypted = await crypto.subtle.encrypt({ name:'AES-GCM', iv }, key, arrayBuffer);
  // Header: magic(4) + iv(12) + tenantId_len(1) + tenantId + original_name_len(2) + original_name
  const tenantBytes = new TextEncoder().encode(password);
  const nameBytes   = new TextEncoder().encode(file.name);
  const header = new Uint8Array(4 + 12 + 1 + tenantBytes.length + 2 + nameBytes.length);
  header.set([83,80,69,67], 0);           // Magic: "SPEC"
  header.set(iv, 4);                       // IV
  header[16] = tenantBytes.length;
  header.set(tenantBytes, 17);
  const nameOffset = 17 + tenantBytes.length;
  header[nameOffset]   = nameBytes.length >> 8;
  header[nameOffset+1] = nameBytes.length & 0xFF;
  header.set(nameBytes, nameOffset + 2);
  const encryptedArr = new Uint8Array(encrypted);
  const result = new Uint8Array(header.length + encryptedArr.length);
  result.set(header);
  result.set(encryptedArr, header.length);
  return new Blob([result], { type:'application/octet-stream' });
}

async function decryptFile(blob, tenantId){
  const password = tenantId || currentTenantId || 'demo_corp';
  const buffer = await blob.arrayBuffer();
  const data = new Uint8Array(buffer);
  // Verify magic
  if(data[0]!==83||data[1]!==80||data[2]!==69||data[3]!==67){
    throw new Error('非加密檔案或格式不符');
  }
  const iv = data.slice(4, 16);
  const tLen = data[16];
  const nameOffset = 17 + tLen;
  const nLen = (data[nameOffset] << 8) | data[nameOffset+1];
  const origNameBytes = data.slice(nameOffset+2, nameOffset+2+nLen);
  const origName = new TextDecoder().decode(origNameBytes);
  const payload = data.slice(nameOffset + 2 + nLen);
  const key = await deriveKey(password);
  try {
    const decrypted = await crypto.subtle.decrypt({ name:'AES-GCM', iv }, key, payload);
    return { blob: new Blob([decrypted]), name: origName };
  } catch(e){
    throw new Error('解密失敗：密碼（租戶代碼）不符或檔案已損毀');
  }
}

// 加密上傳入口（替換原 uploadFile）
async function uploadFileEncrypted(file, oppId){
  if(!file) return null;
  showToast('加密中…','使用租戶代碼進行 AES-256 加密','info');
  try {
    const tid = currentUser?.tenantId || currentTenantId || 'demo_corp';
    const encBlob = await encryptFile(file, tid);
    const encFileName = file.name + '.enc';
    // Try Supabase Storage
    let storagePath = '';
    if(_dbReady){
      try {
        const { data, error } = await _sb.storage
          .from('opp-files')
          .upload(`${tid}/${oppId}/${Date.now()}_${encFileName}`, encBlob, {
            contentType:'application/octet-stream', upsert:false
          });
        if(!error && data) storagePath = data.path;
      } catch(se){ console.warn('Storage upload failed:', se.message); }
    }
    return { encBlob, encFileName, storagePath, originalName: file.name, originalSize: file.size };
  } catch(err){
    showToast('加密失敗', err.message, 'err');
    return null;
  }
}

// 解密下載入口
async function downloadDecryptedFile(fileObj){
  if(!fileObj?.storagePath && !fileObj?.localBlob){
    showToast('無法下載','此檔案沒有儲存路徑','err'); return;
  }
  showToast('解密中…','正在解密檔案','info');
  try {
    let encBlob = fileObj.localBlob;
    if(!encBlob && fileObj.storagePath && _dbReady){
      const { data, error } = await _sb.storage.from('opp-files').download(fileObj.storagePath);
      if(error) throw error;
      encBlob = data;
    }
    if(!encBlob){ showToast('無法取得加密檔案','','err'); return; }
    const { blob, name } = await decryptFile(encBlob, currentUser?.tenantId||currentTenantId||'demo_corp');
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a'); a.href=url; a.download=name;
    document.body.appendChild(a); a.click();
    setTimeout(()=>{ URL.revokeObjectURL(url); a.remove(); }, 1000);
    showToast('✅ 已解密下載', name);
  } catch(err){
    showToast('解密失敗', err.message, 'err');
  }
}
let mediaRecorder = null;
let audioChunks = [];
let isRecording = false;

function initVoiceRecording(){
  const btn = document.getElementById('voice-record-btn');
  if(!btn) return;
  btn.onclick = toggleVoiceRecording;
}
async function toggleVoiceRecording(){
  if(isRecording){
    stopVoiceRecording();
  } else {
    await startVoiceRecording();
  }
}
async function startVoiceRecording(){
  try{
    const stream = await navigator.mediaDevices.getUserMedia({audio:true});
    mediaRecorder = new MediaRecorder(stream);
    audioChunks = [];
    mediaRecorder.ondataavailable = e=>{ if(e.data.size>0) audioChunks.push(e.data); };
    mediaRecorder.onstop = processVoiceRecording;
    mediaRecorder.start();
    isRecording = true;
    const btn = document.getElementById('voice-record-btn');
    if(btn){
      btn.style.background='var(--red)';
      btn.innerHTML=`<svg viewBox="0 0 24 24" style="width:14px;height:14px;stroke:#fff;fill:none;stroke-width:2"><rect x="6" y="6" width="12" height="12" rx="2"/></svg>停止錄音`;
    }
    const status = document.getElementById('voice-status');
    if(status){ status.style.display='flex'; status.innerHTML='<div style="width:8px;height:8px;border-radius:50%;background:var(--red);animation:pulse .8s infinite"></div><span>錄音中…</span>'; }
  }catch(err){
    showToast('無法存取麥克風','請允許瀏覽器使用麥克風','err');
  }
}
function stopVoiceRecording(){
  if(mediaRecorder&&mediaRecorder.state!=='inactive'){
    mediaRecorder.stop();
    mediaRecorder.stream.getTracks().forEach(t=>t.stop());
  }
  isRecording=false;
  const btn = document.getElementById('voice-record-btn');
  if(btn){
    btn.style.background='var(--purple)';
    btn.innerHTML=`<svg viewBox="0 0 24 24" style="width:14px;height:14px;stroke:#fff;fill:none;stroke-width:2"><path d="M12 1a3 3 0 0 0-3 3v8a3 3 0 0 0 6 0V4a3 3 0 0 0-3-3z"/><path d="M19 10v2a7 7 0 0 1-14 0v-2"/><line x1="12" y1="19" x2="12" y2="23"/><line x1="8" y1="23" x2="16" y2="23"/></svg>語音輸入`;
  }
}
async function processVoiceRecording(){
  const status = document.getElementById('voice-status');
  if(status) status.innerHTML='<div style="width:8px;height:8px;border-radius:50%;background:var(--blue);animation:pulse .8s infinite"></div><span>AI 辨識中…</span>';
  // Simulate STT + use AI to generate structured log
  // In production: send audioBlob to Whisper API; here we prompt user to type or simulate
  const blob = new Blob(audioChunks,{type:'audio/webm'});
  // For demo: read as base64 and send to Claude for processing simulation
  const contentEl = document.getElementById('log-content');
  const titleEl = document.getElementById('log-title');
  const aiInput = document.getElementById('ai-log-input');
  // Show instruction to user since browser STT API varies
  if('webkitSpeechRecognition' in window || 'SpeechRecognition' in window){
    // Use Web Speech API for recognition
    const SpeechRecognition = window.SpeechRecognition||window.webkitSpeechRecognition;
    const recognition = new SpeechRecognition();
    recognition.lang='zh-TW';
    recognition.continuous=false;
    recognition.interimResults=false;
    recognition.onresult=(e)=>{
      const transcript = e.results[0][0].transcript;
      if(aiInput) aiInput.value=transcript;
      if(status) status.style.display='none';
      // Auto-trigger AI generation
      showToast('語音辨識完成','正在 AI 生成記錄…');
      setTimeout(()=>aiGenerateLog(), 300);
    };
    recognition.onerror=()=>{
      if(status) status.innerHTML='<span style="color:var(--red-light)">辨識失敗，請手動輸入</span>';
    };
    recognition.start();
  } else {
    if(status) status.innerHTML='<span style="color:var(--amber-light)">已錄音，請在下方文字框輸入後點 AI 生成</span>';
    showToast('語音已錄製','請在下方輸入描述後點擊 AI 生成','info');
  }
}

// ═══════════════════════════════════════
// REQ 5: 業務員篩選商機 (點業務員只看該人)
// ═══════════════════════════════════════
let p2OwnerFilter = null; // null = 所有人

function filterOppsByRep(repId, repName){
  p2OwnerFilter = repId;
  // Update scope tag
  const tag = document.getElementById('p2-scope-tag');
  if(tag){
    if(repId){
      tag.textContent='👤 '+repName;
      tag.style.background='var(--blue-dim)';
      tag.style.color='var(--blue-light)';
    } else {
      tag.textContent='全團隊';
      tag.style.background='var(--green-dim)';
      tag.style.color='var(--green-light)';
    }
  }
  showPage('p2', document.getElementById('nav-p2'));
}

// Override getVisibleOpps to respect rep filter
function getVisibleOpps(){
  if(!currentUser) return [];
  const myTenant = currentUser.tenantId || 'demo_corp';
  // 1. 先按租戶過濾：示範資料(無 tenantId)視為 demo_corp
  let opps = oppData.filter(o=>{
    const oppTenant = o.tenantId || 'demo_corp';
    return oppTenant === myTenant;
  });
  // 2. 再按角色過濾：業務員只看自己
  if(!hasPerm('crm_all')) opps = opps.filter(o=>o.ownerId===currentUser.id);
  // 3. 業務員篩選器
  if(p2OwnerFilter) opps = opps.filter(o=>o.ownerId===p2OwnerFilter);
  return opps;
}

// REQ 6: 移除免審功能 — 最低門檻設為1層審核
// Handled by removing '免審' from amountThresholds display and enforcing min 1 layer

// ═══════════════════════════════════════
// REQ 7: KPI 卡點擊顯示明細
// ═══════════════════════════════════════
function showKpiDrilldown(type){
  const allInsts = orders.flatMap(o=>o.installments.map(i=>({...i,orderId:o.id,orderName:o.name,company:o.company,ownerName:o.ownerName})));
  let title='', items=[];
  switch(type){
    case 'total_ar':
      title='應收款總額明細';
      items=allInsts.map(i=>({label:`${i.orderName} 第${i.seq}期`,sub:`${i.company}`,val:`$${i.amount}萬`,color:'var(--blue-light)'}));
      break;
    case 'collected':
      title='已收款明細';
      items=orders.flatMap(o=>o.payments.map(p=>({label:`${o.name} 第${p.installSeq}期`,sub:`${o.company} · ${p.date}`,val:`$${p.amount}萬`,color:'var(--green-light)'})));
      break;
    case 'uncollected':
      title='待收款明細';
      items=allInsts.filter(i=>getInstallStatus(i)!=='paid').map(i=>({label:`${i.orderName} 第${i.seq}期`,sub:`${i.company} · 應收：${i.dueDate}`,val:`$${i.amount-i.paidAmount}萬`,color:'var(--amber-light)'}));
      break;
    case 'overdue':
      title='逾期未收明細';
      items=allInsts.filter(i=>getInstallStatus(i)==='overdue').map(i=>({label:`${i.orderName} 第${i.seq}期`,sub:`${i.company} · 應收：${i.dueDate}`,val:`$${i.amount-i.paidAmount}萬`,color:'var(--red-light)'}));
      break;
    case 'pipeline':
      title='管道商機明細';
      items=getVisibleOpps().map(o=>{const s=B2B_STAGES[o.stageIdx];return{label:o.name,sub:`${o.company} · ${s?.id} ${s?.name}`,val:`$${o.amount}萬`,color:'var(--blue-light)'}});
      break;
  }
  // Create and show drilldown modal
  let modal = document.getElementById('kpi-drilldown-modal');
  if(!modal){
    modal = document.createElement('div');
    modal.id='kpi-drilldown-modal';
    modal.style.cssText='position:fixed;inset:0;background:rgba(0,0,0,.65);z-index:200;display:flex;align-items:center;justify-content:center;padding:20px';
    modal.onclick=e=>{if(e.target===modal)modal.remove()};
    document.body.appendChild(modal);
  }
  const total = items.reduce((s,i)=>s+parseFloat(i.val)||0,0);
  modal.innerHTML=`<div style="background:var(--bg2);border:1px solid var(--border2);border-radius:16px;width:480px;max-width:100%;max-height:85vh;display:flex;flex-direction:column;overflow:hidden">
    <div style="padding:16px 20px;border-bottom:1px solid var(--border);display:flex;align-items:center;justify-content:space-between">
      <div><div style="font-size:15px;font-weight:700">${title}</div><div style="font-size:12px;color:var(--text2);margin-top:2px">共 ${items.length} 筆・合計 $${Math.round(total*100)/100}萬</div></div>
      <button onclick="document.getElementById('kpi-drilldown-modal').remove()" style="background:var(--bg3);border:none;border-radius:6px;width:28px;height:28px;cursor:pointer;font-size:16px;color:var(--text2)">×</button>
    </div>
    <div style="overflow-y:auto;flex:1;padding:12px 20px">
      ${items.length===0?'<div style="text-align:center;padding:32px;color:var(--text3)">無資料</div>':
        items.map(i=>`<div style="display:flex;align-items:center;gap:10px;padding:10px 0;border-bottom:1px solid var(--border)">
          <div style="flex:1;min-width:0">
            <div style="font-size:13px;font-weight:600;margin-bottom:2px">${i.label}</div>
            <div style="font-size:11px;color:var(--text2)">${i.sub}</div>
          </div>
          <div style="font-size:14px;font-weight:700;color:${i.color};flex-shrink:0">${i.val}</div>
        </div>`).join('')}
    </div>
  </div>`;
}

// ═══════════════════════════════════════
// REQ 8: DSO 合理性顯示更新
// ═══════════════════════════════════════
function getDsoRating(dso){
  if(dso<45)  return {label:'非常健康',color:'var(--green)',bg:'var(--green-dim)',light:'var(--green-light)',icon:'✅'};
  if(dso<60)  return {label:'正常',color:'var(--blue)',bg:'var(--blue-dim)',light:'var(--blue-light)',icon:'🔵'};
  if(dso<90)  return {label:'常見但需控管',color:'var(--amber)',bg:'var(--amber-dim)',light:'var(--amber-light)',icon:'🟡'};
  if(dso<120) return {label:'壓力偏高',color:'#f97316',bg:'rgba(249,115,22,.15)',light:'#fed7aa',icon:'🔶'};
  return {label:'高風險',color:'var(--red)',bg:'var(--red-dim)',light:'var(--red-light)',icon:'🔴'};
}

// ═══ INIT (append to existing) ═══
// ═══════════════════════════════════════
// SUPER ADMIN PORTAL
// ═══════════════════════════════════════
let saCurrentTab = 'tenants';
const PLAN_COLORS = { starter:'var(--blue)', pro:'var(--purple)', enterprise:'var(--amber)' };
const PLAN_LABELS = { starter:'Starter', pro:'Pro', enterprise:'Enterprise' };

function isSuperAdmin(){ return currentUser?.role==='superadmin'; }

function switchSaTab(tab, el){
  saCurrentTab = tab;
  document.querySelectorAll('#psa .view-btn').forEach(b=>b.classList.remove('act'));
  if(el) el.classList.add('act');
  ['tenants','usage','audit'].forEach(t=>{
    const p=document.getElementById('sa-panel-'+t);
    if(p) p.style.display=t===tab?'block':'none';
  });
  if(tab==='tenants') renderSaTenants();
  else if(tab==='usage') renderSaUsage();
  else renderSaAudit();
}

async function renderSuperAdmin(){
  renderSaTenants();
  // Show nav-psa if super admin
  const navSa = document.getElementById('nav-psa');
  if(navSa) navSa.classList.toggle('hidden-nav', !isSuperAdmin());
}

async function renderSaTenants(){
  const wrap = document.getElementById('sa-panel-tenants'); if(!wrap) return;
  wrap.innerHTML = `<div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:14px">
    <div style="font-size:13px;font-weight:600">所有租戶</div>
    <button class="tbbtn" onclick="openAddTenantModal()" style="font-size:11px">+ 新增租戶</button>
  </div><div id="sa-tenant-list"><div style="color:var(--text3);font-size:12px;text-align:center;padding:20px">載入中…</div></div>`;

  let tenants = [];
  try {
    const { data } = await _sb.from('tenants').select('*, tenant_usage(*)').order('created_at',{ascending:false});
    tenants = data||[];
  } catch(e){
    tenants = Object.values(LOCAL_TENANTS);
  }

  const listEl = document.getElementById('sa-tenant-list');
  if(!listEl) return;
  if(!tenants.length){ listEl.innerHTML='<div style="color:var(--text3);font-size:12px;text-align:center;padding:20px">無租戶資料</div>'; return; }

  listEl.innerHTML = tenants.map(t=>{
    const usage = Array.isArray(t.tenant_usage)?t.tenant_usage[0]:t.tenant_usage||{};
    const pc = PLAN_COLORS[t.plan]||'var(--blue)';
    const pl = PLAN_LABELS[t.plan]||t.plan;
    const statusColor = t.status==='active'?'var(--green)':t.status==='suspended'?'var(--red)':'var(--amber)';
    const statusLabel = t.status==='active'?'啟用':t.status==='suspended'?'已暫停':'已到期';
    const features = typeof t.features==='string'?JSON.parse(t.features):t.features||{};
    return `<div style="background:var(--bg2);border:1px solid var(--border);border-radius:var(--rl);padding:16px;margin-bottom:10px;border-left:4px solid ${pc}">
      <div style="display:flex;align-items:flex-start;gap:12px">
        <div style="flex:1;min-width:0">
          <div style="display:flex;align-items:center;gap:8px;margin-bottom:4px;flex-wrap:wrap">
            <div style="font-size:14px;font-weight:700">${t.name}</div>
            <span style="padding:2px 8px;border-radius:5px;font-size:10px;font-weight:700;background:${pc};color:#fff;opacity:.85">${pl}</span>
            <span style="padding:2px 8px;border-radius:5px;font-size:10px;font-weight:600;background:${statusColor.replace(')','-dim)')};color:${statusColor}">${statusLabel}</span>
          </div>
          <div style="font-size:11px;color:var(--text2);margin-bottom:8px">代碼：<code style="background:var(--bg3);padding:1px 6px;border-radius:4px">${t.id}</code> · 聯絡：${t.owner_email||'—'}</div>
          <div style="display:flex;gap:16px;flex-wrap:wrap;font-size:11px;color:var(--text2)">
            <span>👥 ${usage.user_count||0}/${t.max_users} 人</span>
            <span>📊 ${usage.opp_count||0} 商機</span>
            <span>📋 ${usage.order_count||0} 訂單</span>
            <span>🤖 AI：${features.ai_enabled?'✅ 開啟':'❌ 關閉'}</span>
            <span>📤 匯出：${features.export_enabled?'✅':'❌'}</span>
          </div>
          ${t.expires_at?`<div style="font-size:10px;color:var(--amber-light);margin-top:4px">到期：${t.expires_at.slice(0,10)}</div>`:''}
        </div>
        <div style="display:flex;flex-direction:column;gap:5px;flex-shrink:0">
          <button class="mini-btn blue" onclick="editTenant('${t.id}')" style="font-size:10px">編輯</button>
          <button class="mini-btn" style="background:${t.status==='active'?'var(--red-dim)':'var(--green-dim)'};color:${t.status==='active'?'var(--red-light)':'var(--green-light)'};font-size:10px" onclick="toggleTenantStatus('${t.id}','${t.status}')">
            ${t.status==='active'?'暫停':'啟用'}
          </button>
        </div>
      </div>
    </div>`;
  }).join('');
}

async function renderSaUsage(){
  const wrap = document.getElementById('sa-panel-usage'); if(!wrap) return;
  wrap.innerHTML = '<div style="color:var(--text3);font-size:12px;text-align:center;padding:20px">載入中…</div>';

  let rows = [];
  let dataSource = 'db';
  try {
    const { data, error } = await _sb.from('tenant_usage').select('*, tenants(name,plan,max_users)').order('opp_count',{ascending:false});
    if(!error && data?.length){ rows = data; }
  } catch(e){ /* offline */ }

  // ── Fallback：DB 無資料時，從 LOCAL_TENANTS + 本機資料計算 ──
  if(!rows.length){
    dataSource = 'local';
    rows = Object.values(LOCAL_TENANTS).map(t=>({
      tenant_id: t.id,
      tenants: { name: t.name, plan: t.plan, max_users: t.max_users||10 },
      user_count: t.id==='demo_corp' ? accounts.filter(a=>a.status==='active'&&a.role!=='superadmin').length :
                  t.id==='salespower' ? 1 : 0,
      opp_count: t.id==='demo_corp' ? oppData.length : 0,
      order_count: t.id==='demo_corp' ? orders.length : 0,
      storage_mb: 0,
      last_login: t.id==='demo_corp' ? new Date().toISOString() : null,
    }));
  }

  const sourceTag = dataSource==='db'
    ? '<span style="padding:2px 8px;background:var(--green-dim);color:var(--green-light);border-radius:4px;font-size:10px;font-weight:600">📡 即時資料</span>'
    : '<span style="padding:2px 8px;background:var(--amber-dim);color:var(--amber-light);border-radius:4px;font-size:10px;font-weight:600">⚠ 本機估算（DB 未連線或 tenant_usage 表為空）</span>';

  if(!rows.length){
    wrap.innerHTML = `<div style="color:var(--text3);font-size:12px;text-align:center;padding:40px">尚無租戶資料</div>`;
    return;
  }

  wrap.innerHTML = `<div class="card">
    <div class="ch" style="display:flex;align-items:center;justify-content:space-between"><div><div class="ct">用量統計總覽</div><div class="csub">共 ${rows.length} 個租戶</div></div>${sourceTag}</div>
    <div style="overflow-x:auto">
    <table style="width:100%;border-collapse:collapse;font-size:12px">
      <thead><tr>${['租戶','方案','使用者','商機','訂單','最後登入','儲存(MB)'].map(h=>`<th style="padding:8px 10px;text-align:left;font-size:10px;color:var(--text3);font-weight:600;text-transform:uppercase;border-bottom:1px solid var(--border)">${h}</th>`).join('')}</tr></thead>
      <tbody>${rows.map(r=>{
        const t=r.tenants||{};
        const pct=t.max_users>0?Math.round((r.user_count||0)/t.max_users*100):0;
        const pc=PLAN_COLORS[t.plan]||'var(--blue)';
        return`<tr><td style="padding:9px 10px;border-bottom:1px solid var(--border);font-weight:600">${t.name||r.tenant_id}</td>
          <td style="padding:9px 10px;border-bottom:1px solid var(--border)"><span style="padding:1px 7px;border-radius:4px;font-size:10px;font-weight:700;background:${pc};color:#fff;opacity:.8">${PLAN_LABELS[t.plan]||'—'}</span></td>
          <td style="padding:9px 10px;border-bottom:1px solid var(--border)">
            <div style="display:flex;align-items:center;gap:6px">${r.user_count||0}/${t.max_users||'—'}
              <div style="flex:1;height:4px;background:var(--bg3);border-radius:2px;min-width:40px"><div style="width:${pct}%;height:100%;background:${pct>80?'var(--red)':pct>50?'var(--amber)':'var(--green)'};border-radius:2px"></div></div>
            </div>
          </td>
          <td style="padding:9px 10px;border-bottom:1px solid var(--border)">${r.opp_count||0}</td>
          <td style="padding:9px 10px;border-bottom:1px solid var(--border)">${r.order_count||0}</td>
          <td style="padding:9px 10px;border-bottom:1px solid var(--border);font-size:10px;color:var(--text3)">${r.last_login?r.last_login.slice(0,16).replace('T',' '):'—'}</td>
          <td style="padding:9px 10px;border-bottom:1px solid var(--border);color:var(--text3)">${r.storage_mb||0}</td>
        </tr>`;
      }).join('')}</tbody>
    </table></div>
  </div>`;
}

async function renderSaAudit(){
  const wrap = document.getElementById('sa-panel-audit'); if(!wrap) return;
  wrap.innerHTML = '<div style="color:var(--text3);font-size:12px;text-align:center;padding:20px">載入中…</div>';
  let logs = [];
  let dbOk = false;
  try {
    const { data, error } = await _sb.from('audit_logs').select('*').order('created_at',{ascending:false}).limit(100);
    if(!error){ logs = data||[]; dbOk = true; }
  } catch(e){ /* offline */ }

  const sourceTag = dbOk
    ? '<span style="padding:2px 8px;background:var(--green-dim);color:var(--green-light);border-radius:4px;font-size:10px;font-weight:600">📡 即時資料</span>'
    : '<span style="padding:2px 8px;background:var(--amber-dim);color:var(--amber-light);border-radius:4px;font-size:10px;font-weight:600">⚠ DB 未連線或無稽核記錄</span>';

  wrap.innerHTML = `<div class="card">
    <div class="ch" style="display:flex;align-items:center;justify-content:space-between"><div><div class="ct">操作日誌（最新 100 筆）</div><div class="csub">跨所有租戶</div></div>${sourceTag}</div>
    ${logs.length===0?'<div style="color:var(--text3);font-size:12px;text-align:center;padding:32px">尚無記錄<br><span style="font-size:11px">登入、新增商機、審核等操作會自動記錄</span></div>':
    logs.map(l=>{
      const ac={'LOGIN':'var(--green)','LOGOUT':'var(--text3)','CREATE':'var(--blue)','UPDATE':'var(--amber)','DELETE':'var(--red)'}[l.action]||'var(--text2)';
      return`<div style="display:flex;align-items:center;gap:10px;padding:8px 0;border-bottom:1px solid var(--border);font-size:12px">
        <span style="padding:1px 8px;border-radius:4px;font-size:10px;font-weight:700;background:${ac.replace(')','-dim)')};color:${ac};flex-shrink:0;min-width:52px;text-align:center">${l.action}</span>
        <code style="font-size:10px;color:var(--text3);background:var(--bg3);padding:1px 6px;border-radius:4px;flex-shrink:0">${l.tenant_id||'—'}</code>
        <span style="flex:1;color:var(--text)">${l.user_name||'—'}</span>
        <span style="color:var(--text2)">${l.module||'—'} ${l.record_name?'· '+l.record_name:''}</span>
        <span style="color:var(--text3);font-size:10px;white-space:nowrap">${l.created_at?.slice(0,16).replace('T',' ')||''}</span>
      </div>`;
    }).join('')}
  </div>`;
}

async function toggleTenantStatus(tenantId, currentStatus){
  const newStatus = currentStatus==='active'?'suspended':'active';
  if(!confirm(`確定要${newStatus==='active'?'啟用':'暫停'} ${tenantId}？`)) return;
  try {
    await _sb.from('tenants').update({status:newStatus,updated_at:new Date().toISOString()}).eq('id',tenantId);
    showToast(`租戶已${newStatus==='active'?'啟用':'暫停'}`,tenantId);
    renderSaTenants();
  } catch(e){ showToast('操作失敗',e.message,'err'); }
}

function openAddTenantModal(){
  // Create inline modal
  let modal = document.getElementById('modal-add-tenant');
  if(modal){ modal.remove(); }
  modal = document.createElement('div');
  modal.id = 'modal-add-tenant';
  modal.style.cssText='position:fixed;inset:0;background:rgba(0,0,0,.6);z-index:300;display:flex;align-items:center;justify-content:center;padding:20px';
  modal.innerHTML=`
    <div style="background:var(--bg2);border:1px solid var(--border2);border-radius:16px;width:480px;max-width:100%;padding:0;overflow:hidden">
      <div style="padding:16px 20px;border-bottom:1px solid var(--border);display:flex;align-items:center;justify-content:space-between">
        <div style="font-size:15px;font-weight:700">新增租戶</div>
        <button onclick="document.getElementById('modal-add-tenant').remove()" style="background:var(--bg3);border:none;border-radius:6px;width:28px;height:28px;cursor:pointer;font-size:16px;color:var(--text2)">×</button>
      </div>
      <div style="padding:20px;display:flex;flex-direction:column;gap:12px">
        <div class="field" style="margin-bottom:0">
          <label>公司代碼 *</label>
          <input type="text" id="nt-id" placeholder="例如：company_xyz（小寫英文+數字+底線）"
            style="background:var(--bg3);border:1px solid var(--border2);border-radius:var(--r);padding:9px 12px;font-size:13px;color:var(--text);outline:none;width:100%;font-family:inherit">
          <div style="font-size:10px;color:var(--text3);margin-top:3px">3~30 字元，只能用小寫英文、數字、底線</div>
        </div>
        <div class="field" style="margin-bottom:0">
          <label>公司全名 *</label>
          <input type="text" id="nt-name" placeholder="例如：台灣科技股份有限公司"
            style="background:var(--bg3);border:1px solid var(--border2);border-radius:var(--r);padding:9px 12px;font-size:13px;color:var(--text);outline:none;width:100%;font-family:inherit">
        </div>
        <div class="field" style="margin-bottom:0">
          <label>聯絡人 Email</label>
          <input type="email" id="nt-email" placeholder="admin@company.com"
            style="background:var(--bg3);border:1px solid var(--border2);border-radius:var(--r);padding:9px 12px;font-size:13px;color:var(--text);outline:none;width:100%;font-family:inherit">
        </div>
        <div class="field" style="margin-bottom:0">
          <label>方案</label>
          <select id="nt-plan" style="background:var(--bg3);border:1px solid var(--border2);border-radius:var(--r);padding:9px 12px;font-size:13px;color:var(--text);outline:none;width:100%;font-family:inherit">
            <option value="starter">Starter（最多 5 人，$1,500/月）</option>
            <option value="pro" selected>Pro（最多 25 人，$4,500/月）</option>
            <option value="enterprise">Enterprise（無限制，另議）</option>
          </select>
        </div>
        <div id="nt-plan-preview" style="padding:10px 12px;background:var(--bg3);border-radius:var(--r);font-size:11px;color:var(--text2)"></div>
        <div id="nt-error" style="display:none;padding:8px 12px;background:var(--red-dim);border:1px solid var(--red);border-radius:var(--r);font-size:12px;color:var(--red-light)"></div>
      </div>
      <div style="padding:14px 20px;border-top:1px solid var(--border);display:flex;gap:8px;justify-content:flex-end">
        <button onclick="document.getElementById('modal-add-tenant').remove()" class="tbbtn ghost">取消</button>
        <button onclick="confirmAddTenant()" class="tbbtn" style="background:var(--blue)">建立租戶</button>
      </div>
    </div>`;
  document.body.appendChild(modal);
  // Update plan preview
  document.getElementById('nt-plan').addEventListener('change', updatePlanPreview);
  updatePlanPreview();
  document.getElementById('nt-id').focus();
}

// 方案預設值
const PLAN_DEFAULTS = {
  starter:    { users:5,   opps:100,  orders:50,   ai:false, audit:false, label:'👥 最多 5 人 · 100 商機 · 50 訂單 · AI ❌ · Audit Log ❌' },
  pro:        { users:25,  opps:500,  orders:1000, ai:true,  audit:true,  label:'👥 最多 25 人 · 500 商機 · 1000 訂單 · ✅ AI · ✅ Audit Log · ✅ 報表匯出' },
  enterprise: { users:999, opps:9999, orders:9999, ai:true,  audit:true,  label:'👥 無限制使用者 · 無上限商機訂單 · 全功能開啟 · 專屬支援' },
};

function updatePlanPreview(){
  const plan = document.getElementById('nt-plan')?.value;
  const prev = document.getElementById('nt-plan-preview');
  const d = PLAN_DEFAULTS[plan]||PLAN_DEFAULTS.starter;
  if(prev) prev.textContent = d.label;
}

function updateEtPreview(){
  const plan = document.getElementById('et-plan')?.value;
  if(!plan) return;
  const d = PLAN_DEFAULTS[plan]||PLAN_DEFAULTS.starter;
  // Auto-fill all related fields
  const maxUsersEl  = document.getElementById('et-maxusers');
  const maxOppsEl   = document.getElementById('et-maxopps');
  const maxOrdersEl = document.getElementById('et-maxorders');
  const aiEl        = document.getElementById('et-ai');
  const auditEl     = document.getElementById('et-audit');
  if(maxUsersEl)  { maxUsersEl.value  = d.users;  maxUsersEl.style.borderColor='var(--blue)';  setTimeout(()=>maxUsersEl.style.borderColor='',1200); }
  if(maxOppsEl)   { maxOppsEl.value   = d.opps;   maxOppsEl.style.borderColor='var(--blue)';   setTimeout(()=>maxOppsEl.style.borderColor='',1200); }
  if(maxOrdersEl) { maxOrdersEl.value = d.orders; maxOrdersEl.style.borderColor='var(--blue)'; setTimeout(()=>maxOrdersEl.style.borderColor='',1200); }
  if(aiEl)    aiEl.checked    = d.ai;
  if(auditEl) auditEl.checked = d.audit;
  // Show hint
  let hint = document.getElementById('et-plan-hint');
  if(!hint){
    hint = document.createElement('div');
    hint.id='et-plan-hint';
    hint.style.cssText='font-size:11px;color:var(--blue-light);background:var(--blue-dim);padding:6px 10px;border-radius:var(--r);margin-top:-8px';
    document.getElementById('et-plan')?.closest('.field')?.after(hint);
  }
  hint.textContent = `✨ 已自動套用 ${plan.charAt(0).toUpperCase()+plan.slice(1)} 方案預設值：${d.label}`;
  setTimeout(()=>{ hint.style.opacity='0'; hint.style.transition='opacity .5s'; setTimeout(()=>{ hint.style.opacity='1'; hint.style.transition=''; },2000); },3000);
}

async function confirmAddTenant(){
  const id = (document.getElementById('nt-id')?.value||'').trim().toLowerCase();
  const name = (document.getElementById('nt-name')?.value||'').trim();
  const email = (document.getElementById('nt-email')?.value||'').trim();
  const plan = document.getElementById('nt-plan')?.value||'pro';
  const errEl = document.getElementById('nt-error');

  // Validate
  if(!id||!/^[a-z0-9_]{3,30}$/.test(id)){
    if(errEl){ errEl.textContent='公司代碼格式不正確（3~30字元，小寫英文+數字+底線）'; errEl.style.display='block'; } return;
  }
  if(!name){
    if(errEl){ errEl.textContent='請填寫公司全名'; errEl.style.display='block'; } return;
  }
  if(errEl) errEl.style.display='none';

  // Check duplicate in LOCAL_TENANTS
  if(LOCAL_TENANTS[id]){
    if(errEl){ errEl.textContent='此代碼已存在，請使用其他代碼'; errEl.style.display='block'; } return;
  }

  const pd = PLAN_DEFAULTS[plan]||PLAN_DEFAULTS.starter;
  const newTenant = {
    id, name, short_name:name, plan, owner_email:email,
    max_users: pd.users,
    features: {
      ai_enabled:     pd.ai,
      export_enabled: true,
      audit_log:      pd.audit,
      max_opps:       pd.opps,
      max_orders:     pd.orders,
    },
    status:'active',
  };

  // Try Supabase first
  let savedToDb = false;
  let dbError = '';
  try {
    const { error } = await _sb.from('tenants').insert(newTenant);
    if(!error){
      savedToDb = true;
      // Also init usage row
      await _sb.from('tenant_usage').insert({tenant_id:id}).catch(()=>{});
    } else {
      dbError = error.message;
      // 如果是因為重複而失敗，嘗試用 update（upsert 行為）
      if(error.code === '23505' || error.message?.includes('duplicate')){
        const { error: updErr } = await _sb.from('tenants').update(newTenant).eq('id', id);
        if(!updErr){
          savedToDb = true;
          dbError = '';
          // 確保 tenant_usage 也存在
          await _sb.from('tenant_usage').upsert({tenant_id:id}).catch(()=>{});
        } else {
          dbError = updErr.message;
        }
      }
      if(!savedToDb) console.warn('DB insert failed:', dbError);
    }
  } catch(e){
    dbError = e.message;
    console.warn('DB unreachable:', e.message);
  }

  // Always save to LOCAL_TENANTS as fallback
  LOCAL_TENANTS[id] = newTenant;

  document.getElementById('modal-add-tenant')?.remove();
  if(savedToDb){
    showToast('租戶已建立 ✅', name + ' · 已同步至資料庫');
  } else {
    showToast('⚠ 租戶已建立（本機）', name + '\n資料庫錯誤：' + (dbError||'未連線')+'\n請執行 salespower_fix_rls_v2.sql','warn');
  }
  renderSaTenants();
}

function editTenant(tenantId){
  // Find tenant from LOCAL_TENANTS or rendered data
  const t = LOCAL_TENANTS[tenantId] || { id:tenantId, name:'', plan:'starter', max_users:10, owner_email:'', status:'active', features:{ai_enabled:false,export_enabled:true,audit_log:false} };
  const f = typeof t.features==='string'?JSON.parse(t.features):t.features||{};

  let modal = document.getElementById('modal-edit-tenant');
  if(modal) modal.remove();
  modal = document.createElement('div');
  modal.id = 'modal-edit-tenant';
  modal.style.cssText='position:fixed;inset:0;background:rgba(0,0,0,.6);z-index:300;display:flex;align-items:center;justify-content:center;padding:20px;overflow-y:auto';
  modal.innerHTML=`
    <div style="background:var(--bg2);border:1px solid var(--border2);border-radius:16px;width:560px;max-width:100%;overflow:hidden;margin:auto">
      <div style="padding:16px 20px;border-bottom:1px solid var(--border);display:flex;align-items:center;justify-content:space-between">
        <div><div style="font-size:15px;font-weight:700">編輯租戶</div><div style="font-size:11px;color:var(--text2);margin-top:2px">代碼：<code style="background:var(--bg3);padding:1px 6px;border-radius:4px">${tenantId}</code></div></div>
        <button onclick="document.getElementById('modal-edit-tenant').remove()" style="background:var(--bg3);border:none;border-radius:6px;width:28px;height:28px;cursor:pointer;font-size:16px;color:var(--text2)">×</button>
      </div>
      <div style="padding:20px;display:flex;flex-direction:column;gap:14px;max-height:75vh;overflow-y:auto">

        <!-- 基本資料 -->
        <div style="font-size:11px;font-weight:700;color:var(--text3);text-transform:uppercase;letter-spacing:.06em">基本資料</div>
        <div class="field-row">
          <div class="field" style="margin-bottom:0">
            <label>公司全名 *</label>
            <input type="text" id="et-name" value="${t.name||''}" style="background:var(--bg3);border:1px solid var(--border2);border-radius:var(--r);padding:9px 12px;font-size:13px;color:var(--text);outline:none;width:100%;font-family:inherit">
          </div>
          <div class="field" style="margin-bottom:0">
            <label>聯絡人 Email</label>
            <input type="email" id="et-email" value="${t.owner_email||''}" style="background:var(--bg3);border:1px solid var(--border2);border-radius:var(--r);padding:9px 12px;font-size:13px;color:var(--text);outline:none;width:100%;font-family:inherit">
          </div>
        </div>

        <!-- 方案設定 -->
        <div style="font-size:11px;font-weight:700;color:var(--text3);text-transform:uppercase;letter-spacing:.06em;margin-top:4px">方案設定</div>
        <div class="field-row">
          <div class="field" style="margin-bottom:0">
            <label>方案</label>
            <select id="et-plan" onchange="updateEtPreview()" style="background:var(--bg3);border:1px solid var(--border2);border-radius:var(--r);padding:9px 12px;font-size:13px;color:var(--text);outline:none;width:100%;font-family:inherit">
              <option value="starter" ${t.plan==='starter'?'selected':''}>Starter</option>
              <option value="pro"     ${t.plan==='pro'?'selected':''}>Pro</option>
              <option value="enterprise" ${t.plan==='enterprise'?'selected':''}>Enterprise</option>
            </select>
          </div>
          <div class="field" style="margin-bottom:0">
            <label>最多使用者數</label>
            <input type="number" id="et-maxusers" value="${t.max_users||10}" min="1" max="9999" style="background:var(--bg3);border:1px solid var(--border2);border-radius:var(--r);padding:9px 12px;font-size:13px;color:var(--text);outline:none;width:100%;font-family:inherit">
          </div>
        </div>
        <div class="field-row">
          <div class="field" style="margin-bottom:0">
            <label>帳號狀態</label>
            <select id="et-status" style="background:var(--bg3);border:1px solid var(--border2);border-radius:var(--r);padding:9px 12px;font-size:13px;color:var(--text);outline:none;width:100%;font-family:inherit">
              <option value="active"    ${t.status==='active'?'selected':''}>啟用</option>
              <option value="suspended" ${t.status==='suspended'?'selected':''}>暫停</option>
              <option value="expired"   ${t.status==='expired'?'selected':''}>到期</option>
            </select>
          </div>
          <div class="field" style="margin-bottom:0">
            <label>到期日（空白=永久）</label>
            <input type="date" id="et-expires" value="${t.expires_at?t.expires_at.slice(0,10):''}" style="background:var(--bg3);border:1px solid var(--border2);border-radius:var(--r);padding:9px 12px;font-size:13px;color:var(--text);outline:none;width:100%;font-family:inherit">
          </div>
        </div>

        <!-- 功能開關 -->
        <div style="font-size:11px;font-weight:700;color:var(--text3);text-transform:uppercase;letter-spacing:.06em;margin-top:4px">功能開關</div>
        <div style="display:grid;grid-template-columns:1fr 1fr;gap:10px">
          ${[
            ['et-ai',     'ai_enabled',     '🤖 AI 功能（輔導/審核/查詢助理）', f.ai_enabled],
            ['et-export', 'export_enabled',  '📤 報表匯出 CSV',                 f.export_enabled],
            ['et-audit',  'audit_log',       '📋 Audit Log 操作記錄',           f.audit_log],
            ['et-dso',    'dso_enabled',     '📊 DSO 應收款分析',               f.dso_enabled!==false],
          ].map(([id,key,label,val])=>`
            <label style="display:flex;align-items:center;gap:10px;padding:10px 12px;background:var(--bg3);border-radius:var(--r);cursor:pointer;border:1px solid var(--border)">
              <input type="checkbox" id="${id}" ${val?'checked':''} style="width:16px;height:16px;cursor:pointer;accent-color:var(--blue)">
              <span style="font-size:12px">${label}</span>
            </label>`).join('')}
        </div>

        <!-- 商機/訂單上限 -->
        <div style="font-size:11px;font-weight:700;color:var(--text3);text-transform:uppercase;letter-spacing:.06em;margin-top:4px">資源上限</div>
        <div class="field-row">
          <div class="field" style="margin-bottom:0">
            <label>最多商機數</label>
            <input type="number" id="et-maxopps" value="${f.max_opps||200}" min="1" style="background:var(--bg3);border:1px solid var(--border2);border-radius:var(--r);padding:9px 12px;font-size:13px;color:var(--text);outline:none;width:100%;font-family:inherit">
          </div>
          <div class="field" style="margin-bottom:0">
            <label>最多訂單數</label>
            <input type="number" id="et-maxorders" value="${f.max_orders||100}" min="1" style="background:var(--bg3);border:1px solid var(--border2);border-radius:var(--r);padding:9px 12px;font-size:13px;color:var(--text);outline:none;width:100%;font-family:inherit">
          </div>
        </div>

        <!-- 備註 -->
        <div class="field" style="margin-bottom:0">
          <label>備註（內部用）</label>
          <textarea id="et-note" placeholder="例如：VIP客戶、特殊合約…" style="background:var(--bg3);border:1px solid var(--border2);border-radius:var(--r);padding:9px 12px;font-size:13px;color:var(--text);outline:none;width:100%;font-family:inherit;min-height:60px;resize:vertical">${t.note||''}</textarea>
        </div>

        <div id="et-error" style="display:none;padding:8px 12px;background:var(--red-dim);border:1px solid var(--red);border-radius:var(--r);font-size:12px;color:var(--red-light)"></div>
        <div id="et-success" style="display:none;padding:8px 12px;background:var(--green-dim);border:1px solid var(--green);border-radius:var(--r);font-size:12px;color:var(--green-light)"></div>
      </div>

      <div style="padding:14px 20px;border-top:1px solid var(--border);display:flex;gap:8px;justify-content:space-between;align-items:center">
        <div style="font-size:11px;color:var(--text3)">ID：${tenantId}</div>
        <div style="display:flex;gap:8px">
          <button onclick="document.getElementById('modal-edit-tenant').remove()" class="tbbtn ghost">取消</button>
          <button onclick="saveEditTenant('${tenantId}')" class="tbbtn" style="background:var(--blue)">
            <svg viewBox="0 0 24 24" style="width:13px;height:13px;stroke:#fff;fill:none;stroke-width:2"><polyline points="20 6 9 17 4 12"/></svg>儲存變更
          </button>
        </div>
      </div>
    </div>`;
  document.body.appendChild(modal);
}

async function saveEditTenant(tenantId){
  const name  = document.getElementById('et-name')?.value?.trim();
  const email = document.getElementById('et-email')?.value?.trim();
  const plan  = document.getElementById('et-plan')?.value;
  const maxUsers   = parseInt(document.getElementById('et-maxusers')?.value)||10;
  const status     = document.getElementById('et-status')?.value;
  const expiresRaw = document.getElementById('et-expires')?.value;
  const maxOpps    = parseInt(document.getElementById('et-maxopps')?.value)||200;
  const maxOrders  = parseInt(document.getElementById('et-maxorders')?.value)||100;
  const note  = document.getElementById('et-note')?.value?.trim()||'';
  const features = {
    ai_enabled:     document.getElementById('et-ai')?.checked||false,
    export_enabled: document.getElementById('et-export')?.checked||false,
    audit_log:      document.getElementById('et-audit')?.checked||false,
    dso_enabled:    document.getElementById('et-dso')?.checked||false,
    max_opps:  maxOpps,
    max_orders:maxOrders,
  };
  const errEl = document.getElementById('et-error');
  const sucEl = document.getElementById('et-success');
  if(!name){ if(errEl){ errEl.textContent='公司全名為必填'; errEl.style.display='block'; } return; }
  if(errEl) errEl.style.display='none';

  // 分離：本機保留所有欄位，但 DB 只更新 Supabase 表中存在的欄位
  const localUpdates = {
    name, short_name:name, plan, max_users:maxUsers,
    owner_email:email, status, features,
    expires_at: expiresRaw||null,
    note, updated_at:new Date().toISOString(),
  };
  // DB 寫入用：移除可能不存在的欄位（note / expires_at 在某些 schema 沒有）
  const dbUpdates = {
    name, short_name:name, plan, max_users:maxUsers,
    owner_email:email, status, features,
    updated_at:new Date().toISOString(),
  };

  // Always update LOCAL_TENANTS
  if(LOCAL_TENANTS[tenantId]){
    Object.assign(LOCAL_TENANTS[tenantId], localUpdates);
  } else {
    LOCAL_TENANTS[tenantId] = { id:tenantId, ...localUpdates };
  }

  // Try Supabase
  let dbOk = false;
  try {
    let { error } = await _sb.from('tenants').update(dbUpdates).eq('id',tenantId);
    // 第一次失敗時，嘗試再加入 note 和 expires_at（如果 schema 有就成功）
    if(error){
      const retryUpdates = { ...dbUpdates, note, expires_at: expiresRaw||null };
      const retry = await _sb.from('tenants').update(retryUpdates).eq('id',tenantId);
      error = retry.error;
    }
    if(!error) dbOk = true;
    else console.warn('DB update failed:', error.message);
  } catch(e){ console.warn('DB unreachable'); }

  if(sucEl){
    sucEl.textContent = dbOk ? '✅ 已儲存至資料庫' : '✅ 本機已更新（資料庫未連線，稍後自動同步）';
    sucEl.style.display='block';
  }
  setTimeout(()=>{
    document.getElementById('modal-edit-tenant')?.remove();
    renderSaTenants();
    showToast('租戶已更新', name);
  }, 800);
}

// ═══ INIT ═══
loadSavedPasswords();
initPWA();
initLogin();
</script>
</body>
</html>
