# SalesPower v3 — 業務力管理平台

> 從商機到收款，全程數位化掌控的 B2B SaaS 平台

[![Deploy to GitHub Pages](https://img.shields.io/badge/Deploy-GitHub%20Pages-blue)](https://pages.github.com/)
[![Powered by Supabase](https://img.shields.io/badge/Powered%20by-Supabase-green)](https://supabase.com/)

---

## 🚀 線上展示

**主站：** https://你的帳號.github.io/salespower/

---

## 📋 示範帳號

| 公司代碼 | 角色 | Email | 密碼 |
|---------|------|-------|------|
| `demo_corp` | 業務員 | chang@salespower.com | Chang@2025 |
| `demo_corp` | 部門主管 | mgr@salespower.com | Mgr@2025 |
| `demo_corp` | 系統管理員 | admin@salespower.com | Admin@2025 |
| `salespower` | 超級管理員 | superadmin@salespower.com | Super@2025 |

---

## ✨ 核心功能

| 模組 | 角色 | 功能重點 |
|------|------|---------|
| 🏠 首頁儀表板 | 全角色 | 即時 KPI、漏斗圖、柱狀圖、待辦警示 |
| 📊 商機管理 | 業務員 | 八階段商機追蹤、AES-256 附件加密 |
| 🎯 業績目標 | 業務員 | 個人 KPI、達成率、月度走勢 |
| 👨‍💼 輔導工具 | 主管 | AI 業績分析、起草面談內容 |
| 🤖 AI 業績預測 | 主管 | 四因素達標機率、三情境模擬 |
| 👥 帳號管理 | 管理員 | 角色 / 權限 / 密碼管理 |
| ⚙️ 審核規則 | 管理員 | 多層審核、金額門檻 |
| 📥 審核收件匣 | 全角色 | AI 自動分析、起草意見 |
| 📋 訂單管理 | 業務員 | 3 步驟精靈、9 套分期範本 |
| 💰 應收款管理 | 全角色 | DSO 5 等級、催收工單 |
| 📊 報表匯出 | 管理員 | 6 種報表、CSV 含 BOM |
| 🛡️ 超級管理員 | 平台 | 多租戶管理、用量統計 |

---

## 🏗️ 技術架構

```
┌─────────────────────────────────┐
│  前端 (GitHub Pages)             │
│  index.html — 單一 HTML 檔案     │
└──────────┬──────────────────────┘
           │ HTTPS
┌──────────▼──────────────────────┐
│  Supabase                        │
│  ├─ PostgreSQL + RLS             │
│  ├─ Auth (Email + Password)      │
│  ├─ Storage (AES-256 加密附件)  │
│  └─ Edge Function (manage-users) │
└──────────┬──────────────────────┘
           │
┌──────────▼──────────────────────┐
│  Anthropic API (Claude Sonnet)   │
│  AI 跟進記錄 / 輔導 / 審核分析  │
└─────────────────────────────────┘
```

**技術選型**
- 前端：原生 HTML/CSS/JS + Supabase JS SDK（無框架，零建置）
- 資料庫：Supabase PostgreSQL + Row Level Security
- 認證：Supabase Auth + JWT
- AI：Claude Sonnet API（直接從瀏覽器呼叫，需 CORS 設定）
- 部署：GitHub Pages（靜態託管）+ Supabase Edge Functions

---

## 🔧 部署指南

### 前置需求
- GitHub 帳號
- Supabase 帳號（免費方案足夠）
- （選用）Anthropic API Key（啟用 AI 功能）

### 步驟一：Fork / Clone 此 Repo
```bash
git clone https://github.com/你的帳號/salespower.git
cd salespower
```

### 步驟二：建立 Supabase 專案
1. 至 [supabase.com](https://supabase.com) 建立新專案
2. 取得 Project URL 和 anon key
3. 修改 `index.html` 中：
   ```javascript
   const SUPABASE_URL = 'https://你的專案.supabase.co';
   const SUPABASE_ANON_KEY = '你的-anon-key';
   ```

### 步驟三：執行資料庫 SQL（順序很重要）
進入 Supabase Dashboard → SQL Editor，依序執行：

```
docs/01-schema-init.sql   ← 建立資料表
docs/02-fix-rls.sql       ← 設定 RLS 政策
docs/03-auth-sync.sql     ← Auth ↔ Accounts 自動同步
```

### 步驟四：部署 Edge Function（選用）
帳號管理功能需要 Edge Function 才能讓管理員建立 Auth 使用者：

```bash
# 安裝 Supabase CLI
npm install -g supabase

# 登入並連結專案
supabase login
supabase link --project-ref 你的專案ID

# 部署 Function（會自動讀取 SUPABASE_SERVICE_ROLE_KEY）
supabase functions deploy manage-users
```

### 步驟五：啟用 GitHub Pages
1. Repo → Settings → Pages
2. Source: `Deploy from a branch`
3. Branch: `main` → `/(root)`
4. Save，等 1-2 分鐘部署完成

部署 URL：`https://你的帳號.github.io/salespower/`

### 步驟六：Supabase Auth 設定
1. Supabase Dashboard → Authentication → URL Configuration
2. Site URL 加入：`https://你的帳號.github.io/salespower/`
3. Redirect URLs 也加入相同 URL

### 步驟七：（選用）Anthropic API CORS
若使用 AI 功能：
1. 至 [console.anthropic.com](https://console.anthropic.com)
2. Settings → Allowed Origins
3. 加入：`https://你的帳號.github.io`

---

## 📁 專案結構

```
salespower/
├── index.html                          # 主程式（單一檔案 SPA）
├── README.md                           # 本檔案
├── LICENSE
├── .gitignore
│
├── docs/                               # 文件與部署資源
│   ├── 01-schema-init.sql              # 資料表建立
│   ├── 02-fix-rls.sql                  # RLS 政策設定
│   ├── 03-auth-sync.sql                # Auth 觸發器
│   ├── DEPLOYMENT.md                   # 詳細部署指南
│   ├── ARCHITECTURE.md                 # 架構說明
│   ├── SalesPower_v3_測試報告.docx     # 功能驗證報告
│   └── SalesPower_v3_簡報.pptx         # 產品簡報
│
├── supabase/
│   └── functions/
│       └── manage-users/
│           └── index.ts                # Edge Function（管理員帳號操作）
│
├── scripts/
│   └── deploy.sh                       # 一鍵部署腳本
│
└── .github/
    └── workflows/
        └── pages.yml                   # GitHub Actions 自動部署
```

---

## 🔐 安全性

- ✅ AES-256-GCM 附件加密（密鑰 = 租戶代碼）
- ✅ Supabase Row Level Security（資料完全隔離）
- ✅ JWT 認證（無 session cookie 風險）
- ✅ 完整 Audit Log（所有操作留痕）
- ✅ HTTPS（GitHub Pages + Supabase 自動）

---

## 📊 方案規格

| 方案 | 人數 | 商機上限 | 訂單上限 | AI | Audit Log |
|------|------|---------|---------|----|-----------|
| Starter | 5 | 100 | 50 | ❌ | ❌ |
| Pro | 25 | 500 | 1000 | ✅ | ✅ |
| Enterprise | 999 | 9999 | 9999 | ✅ | ✅ |

---

## 🤝 開發

```bash
# 本機預覽（任何 HTTP server 都可）
npx serve .
# 開啟 http://localhost:3000

# 或使用 Python
python3 -m http.server 8000
# 開啟 http://localhost:8000
```

不需要任何建置工具，編輯 `index.html` 後 push 即自動部署。

---

## 📝 授權

私有專案，內部使用。

---

## 📮 聯絡

如有問題，請建立 [Issue](https://github.com/你的帳號/salespower/issues) 或聯繫開發者。
