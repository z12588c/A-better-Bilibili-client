const PROTO = 'https' + '://';
const OWNER = 'z12588c';
const REPO = 'A-better-Bilibili-client';
const REPO_BASE = PROTO + 'github.com/' + OWNER + '/' + REPO;
const RAW_PROBE_TARGET = PROTO + 'raw.githubusercontent.com/' + OWNER + '/' + REPO + '/main/LICENSE';

document.querySelectorAll('[data-repo-path]').forEach(a => {
  a.href = REPO_BASE + a.dataset.repoPath;
});
document.getElementById('jgyUrl').textContent = PROTO + 'dav.jianguoyun.com/dav/';
document.getElementById('koofrUrl').textContent = PROTO + 'app.koofr.net/dav/Koofr';

let toastTimer = null;
function showToast(msg) {
  const el = document.getElementById('toast');
  if (!el) return;
  el.textContent = msg;
  el.classList.add('show');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => el.classList.remove('show'), 2600);
}

function escapeHtml(str) {
  return String(str || '').replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
}

/* 1. Hero 标语轮播 */
const taglines = Array.from(document.querySelectorAll('.kinetic-tagline'));
let taglineIdx = 0;
if (taglines.length > 1) {
  setInterval(() => {
    taglines[taglineIdx].classList.remove('active');
    taglineIdx = (taglineIdx + 1) % taglines.length;
    taglines[taglineIdx].classList.add('active');
  }, 3600);
}

/* 2. 宣传片同款：5 场景动态交互舞台 + 3D 视差 */
const SCENES = [
  {
    kicker: '全端自适应首页',
    title: '一套设计\n横竖皆从容',
    color: '#fb7299',
    auras: ['rgba(251, 114, 153, 0.24)', 'rgba(56, 189, 248, 0.15)', 'rgba(182, 134, 245, 0.12)'],
    points: [
      ['平板 5 列 / 手机双列', '根据屏幕尺寸智能切换最佳信息密度'],
      ['零信息流广告', '告别推广卡片与冗余弹窗干扰'],
      ['按观看偏好推送直播', '可调密度自动穿插相关开播直播间']
    ],
    tablet: () => `
      <div class="mock-topbar"><div class="mock-tabs"><span>直播</span><span class="on">推荐</span><span>热门</span><span>番剧</span><span>影视</span></div><span>A-better-Bilibili</span></div>
      <div class="mock-grid">
        ${Array.from({ length: 8 }, (_, i) => `<div class="mock-card${i === 2 ? ' live-card' : ''}"><div class="mock-line"></div><div class="mock-line short"></div></div>`).join('')}
      </div>`,
    phone: () => `
      <div class="mock-topbar"><div class="mock-tabs"><span class="on">推荐</span><span>热门</span></div></div>
      <div class="mock-grid">
        ${Array.from({ length: 6 }, (_, i) => `<div class="mock-card${i === 1 ? ' live-card' : ''}"><div class="mock-line"></div><div class="mock-line short"></div></div>`).join('')}
      </div>`
  },
  {
    kicker: '沉浸播放引擎',
    title: '高能波形\n弹幕如丝顺滑',
    color: '#38bdf8',
    auras: ['rgba(56, 189, 248, 0.24)', 'rgba(251, 114, 153, 0.14)', 'rgba(99, 102, 241, 0.16)'],
    points: [
      ['实时高能进度条', '精彩高潮曲线一目了然，精准空降名场面'],
      ['单视频失败直切基础 URL', '播放出错自动无缝回退，不影响其他视频 CDN'],
      ['双语字幕实时翻译', '自带双语轨本地合并，单语支持 AI 实时翻译']
    ],
    tablet: () => `
      <div class="mock-topbar"><span>沉浸播放 · 1080P 60帧</span><span style="color:#38bdf8">高能曲线已开启</span></div>
      <div class="mock-player">
        <div class="danmaku-lane">
          <span class="dm-pill">前方高能！！这波操作太丝滑了</span>
          <span class="dm-pill">原生高能波形进度条好评</span>
          <span class="dm-pill">双语字幕太实用了</span>
        </div>
        <svg class="wave-svg" viewBox="0 0 320 50" preserveAspectRatio="none">
          <defs><linearGradient id="wg" x1="0" y1="0" x2="1" y2="0"><stop offset="0%" stop-color="#38bdf8"/><stop offset="55%" stop-color="#b686f5"/><stop offset="100%" stop-color="#fb7299"/></linearGradient></defs>
          <path class="wave-path" d="M0,42 C35,40 55,20 85,26 C115,32 135,8 168,14 C200,20 220,38 250,18 C275,4 295,28 320,36" fill="none" stroke="url(#wg)" stroke-width="2.6"/>
          <path d="M0,42 C35,40 55,20 85,26 C115,32 135,8 168,14 C200,20 220,38 250,18 C275,4 295,28 320,36 L320,50 L0,50 Z" fill="url(#wg)" opacity="0.16"/>
        </svg>
      </div>`,
    phone: () => `
      <div class="mock-topbar"><span style="color:#38bdf8">播放中</span></div>
      <div class="mock-player" style="padding:6px">
        <div style="font-size:8px;color:#7dd3fc">高能波形</div>
        <svg class="wave-svg" style="height:28px" viewBox="0 0 120 40" preserveAspectRatio="none">
          <path d="M0,32 Q30,6 60,22 T120,14" fill="none" stroke="#38bdf8" stroke-width="2.2"/>
        </svg>
      </div>
      <div class="mock-list"><div class="mock-row"><span>一键三连</span><span class="mock-chip">已开启</span></div></div>`
  },
  {
    kicker: '全屏刷视频模式',
    title: '指尖轻触\n丝滑沉浸到底',
    color: '#b686f5',
    auras: ['rgba(182, 134, 245, 0.25)', 'rgba(251, 114, 153, 0.16)', 'rgba(56, 189, 248, 0.12)'],
    points: [
      ['长按画面 2× 倍速', '松手即恢复，观看节奏随心掌控'],
      ['长按点赞一键三连', '极简手势完成高频互动与屏蔽 UP'],
      ['单集循环 & 省流模式', '外出流量封顶 720P，仅预解析不偷跑流量']
    ],
    tablet: () => `
      <div class="mock-topbar"><span>Story Feed · 刷视频</span><span style="color:#b686f5">自动连播</span></div>
      <div class="mock-story">
        <div class="speed-badge">2.0× 倍速播放中</div>
        <div><div style="font-size:11px;font-weight:700;color:#fff">@精选UP主</div><div style="font-size:8.5px;color:#cbd5e1;margin-top:2px">上下滑动切换下一个推荐视频 · 原生弹幕</div></div>
        <div class="story-rail"><div class="story-dot hot"></div><div class="story-dot"></div><div class="story-dot"></div><div class="story-dot"></div></div>
      </div>`,
    phone: () => `
      <div class="mock-story" style="padding:7px">
        <div class="speed-badge" style="font-size:7.5px;padding:2px 6px">2×</div>
        <div class="mock-line" style="width:65%"></div>
        <div class="story-rail"><div class="story-dot hot" style="width:12px;height:12px"></div><div class="story-dot" style="width:12px;height:12px"></div></div>
      </div>`
  },
  {
    kicker: '离线缓存管理',
    title: '无网环境\n依然高清畅看',
    color: '#34d399',
    auras: ['rgba(52, 211, 153, 0.22)', 'rgba(56, 189, 248, 0.16)', 'rgba(182, 134, 245, 0.10)'],
    points: [
      ['合集与番剧自动归类', '本地片库井然有序，支持一键缓存全部分 P'],
      ['纯音频离线缓存', '听歌与播客场景更省空间，后台流畅播放'],
      ['内置本地搜索与排序', '海量已缓存视频秒速定位，通勤旅途零缓冲']
    ],
    tablet: () => `
      <div class="mock-topbar"><span>离线缓存 · 本地片库</span><span style="color:#34d399">零流量播放</span></div>
      <div class="mock-list">
        <div class="mock-row"><span>合集 · Flutter 深度实战（全 12 P）</span><span class="mock-chip">已缓存 100%</span></div>
        <div class="mock-row"><span>番剧 · 精选高分动画 1080P</span><span class="mock-chip">离线可用</span></div>
        <div class="mock-row"><span>纯音频 · 专注白噪音与歌单</span><span class="mock-chip">纯音频</span></div>
      </div>`,
    phone: () => `
      <div class="mock-topbar"><span style="color:#34d399">离线缓存</span></div>
      <div class="mock-list">
        <div class="mock-row" style="padding:5px"><span>全部分P</span><span class="mock-chip">完成</span></div>
        <div class="mock-row" style="padding:5px"><span>纯音频</span><span class="mock-chip">完成</span></div>
        <div class="mock-row" style="padding:5px"><span>番剧</span><span class="mock-chip">1080P</span></div>
      </div>`
  },
  {
    kicker: 'Material You 深色空间',
    title: '关注开播置顶\n一切井井有条',
    color: '#f472b6',
    auras: ['rgba(244, 114, 182, 0.24)', 'rgba(182, 134, 245, 0.18)', 'rgba(56, 189, 248, 0.12)'],
    points: [
      ['正在直播 UP 自动置顶', '「我的关注」实时同步开播状态，头像旁一键看直播'],
      ['6 种关注列表排序', '支持最近关注、最常访问、最早关注、名称与互关优先'],
      ['WebDAV 一键云备份', '手机平板设置与偏好跨设备轻松同步']
    ],
    tablet: () => `
      <div class="mock-topbar"><span>我的关注 · 直播置顶已开启</span><span style="color:#f472b6">6 种排序</span></div>
      <div class="mock-list">
        <div class="mock-row pinned"><span>● 正在直播的常看 UP</span><span class="mock-chip live">看直播</span></div>
        <div class="mock-row pinned"><span>● 正在直播的关注 UP</span><span class="mock-chip live">看直播</span></div>
        <div class="mock-row"><span>互相关注 · 按设定顺序排列</span><span class="mock-chip" style="background:rgba(255,255,255,0.08);color:#a1a8bc">已关注</span></div>
      </div>`,
    phone: () => `
      <div class="mock-topbar"><span style="color:#f472b6">我的关注</span></div>
      <div class="mock-list">
        <div class="mock-row pinned" style="padding:5px"><span>直播中</span><span class="mock-chip live">置顶</span></div>
        <div class="mock-row" style="padding:5px"><span>最常访问</span></div>
        <div class="mock-row" style="padding:5px"><span>互关优先</span></div>
      </div>`
  }
];

let activeScene = 0;
let sceneTimer = null;
function applyAura(auras) {
  const root = document.documentElement.style;
  root.setProperty('--aura-1', auras[0]);
  root.setProperty('--aura-2', auras[1]);
  root.setProperty('--aura-3', auras[2]);
}
function renderScene(index, resetTimer = true) {
  activeScene = ((index % SCENES.length) + SCENES.length) % SCENES.length;
  const s = SCENES[activeScene];
  const shell = document.getElementById('showcaseShell');
  if (shell) shell.style.setProperty('--scene-color', s.color);
  applyAura(s.auras);

  document.querySelectorAll('#sceneTabs .scene-pill').forEach((btn, i) => {
    btn.classList.remove('active');
    if (i === activeScene) {
      void btn.offsetWidth;
      btn.classList.add('active');
    }
  });

  const copy = document.getElementById('sceneCopy');
  if (copy) {
    copy.innerHTML =
      '<div class="scene-kicker">' + s.kicker + '</div>' +
      '<h2 class="scene-title">' + s.title.replace('\n', '<br/>') + '</h2>' +
      '<div class="scene-points">' +
      s.points.map(([t, d]) => '<div class="scene-point"><strong>' + t + '</strong><span>' + d + '</span></div>').join('') +
      '</div>';
  }
  const tabScreen = document.getElementById('tabletScreen');
  const phScreen = document.getElementById('phoneScreen');
  if (tabScreen) tabScreen.innerHTML = s.tablet();
  if (phScreen) phScreen.innerHTML = s.phone();

  if (resetTimer) {
    clearInterval(sceneTimer);
    sceneTimer = setInterval(() => {
      if (document.getElementById('home')?.classList.contains('active')) {
        renderScene(activeScene + 1, false);
      }
    }, 5500);
  }
}
document.getElementById('sceneTabs').addEventListener('click', (e) => {
  const btn = e.target.closest('.scene-pill');
  if (!btn) return;
  renderScene(Number(btn.dataset.scene), true);
});
renderScene(0, true);

/* 3D 视差倾斜 */
const deviceStage = document.getElementById('deviceStage');
const deviceRig = document.getElementById('deviceRig');
if (deviceStage && deviceRig) {
  deviceStage.addEventListener('pointermove', (e) => {
    const rect = deviceStage.getBoundingClientRect();
    const x = (e.clientX - rect.left) / rect.width - 0.5;
    const y = (e.clientY - rect.top) / rect.height - 0.5;
    deviceRig.style.transform = 'rotateY(' + (x * 11).toFixed(2) + 'deg) rotateX(' + (-y * 8).toFixed(2) + 'deg)';
  });
  deviceStage.addEventListener('pointerleave', () => {
    deviceRig.style.transform = 'rotateY(0deg) rotateX(0deg)';
  });
}

/* Bento 卡片鼠标追踪光斑 */
document.querySelectorAll('.bento-card').forEach(card => {
  card.addEventListener('pointermove', (e) => {
    const r = card.getBoundingClientRect();
    card.style.setProperty('--mx', (e.clientX - r.left) + 'px');
    card.style.setProperty('--my', (e.clientY - r.top) + 'px');
  });
});

/* 3. 下载镜像与版本同步 */
let currentPrefix = PROTO + 'gh-proxy.org/';
let allReleases = [];
let latestRelease = null;
let currentFilter = 'all';

function detectUserOS() {
  const ua = navigator.userAgent.toLowerCase();
  if (ua.includes('android')) return 'android';
  if (/iphone|ipad|ipod/.test(ua)) return 'ios';
  if (ua.includes('windows')) return 'windows';
  if (ua.includes('mac os') || ua.includes('macintosh') || ua.includes('linux')) return 'desktop';
  return 'android';
}
const userOS = detectUserOS();

const fbPlatformEl = document.getElementById('fbPlatform');
if (fbPlatformEl) {
  if (userOS === 'windows') fbPlatformEl.value = 'Windows x64';
  else if (userOS === 'ios') fbPlatformEl.value = 'iOS 侧载';
  else if (userOS === 'desktop') fbPlatformEl.value = 'Linux / macOS';
  else if (Math.min(window.screen.width, window.screen.height) >= 600) fbPlatformEl.value = 'Android 平板';
}

function fmtSize(bytes) {
  if (!bytes) return '';
  const mb = bytes / (1024 * 1024);
  return mb >= 1 ? mb.toFixed(1) + ' MB' : (bytes / 1024).toFixed(0) + ' KB';
}
function classifyAsset(name) {
  const lower = name.toLowerCase();
  if (lower.endsWith('.apk') || lower.includes('android')) return 'android';
  if (lower.endsWith('.ipa') || lower.includes('ios')) return 'ios';
  if (lower.endsWith('.exe') || lower.includes('win')) return 'windows';
  return 'desktop';
}
function detectBadge(name) {
  const lower = name.toLowerCase();
  if (lower.includes('arm64-v8a')) return { text: '推荐 · 手机/平板', recommended: userOS === 'android', alt: false };
  if (lower.endsWith('.ipa')) return { text: 'iOS 侧载包', recommended: userOS === 'ios', alt: true };
  if (lower.includes('setup.exe')) return { text: 'Windows 安装版', recommended: userOS === 'windows', alt: false };
  if (lower.includes('portable') && lower.includes('win')) return { text: 'Windows 便携版', recommended: false, alt: true };
  if (lower.endsWith('.dmg')) return { text: 'macOS', recommended: false, alt: true };
  if (lower.endsWith('.appimage') || lower.endsWith('.deb') || lower.endsWith('.rpm')) return { text: 'Linux', recommended: false, alt: true };
  if (lower.includes('armeabi-v7a')) return { text: '32 位老设备', recommended: false, alt: true };
  if (lower.includes('x86_64')) return { text: '模拟器 / x64', recommended: false, alt: true };
  return { text: '', recommended: false, alt: false };
}
function getPrefixFromBtn(btn) {
  return btn.dataset.host ? (PROTO + btn.dataset.host + '/') : '';
}
function selectMirrorButton(btn) {
  document.querySelectorAll('.mirror-btn').forEach(b => b.classList.remove('active'));
  btn.classList.add('active');
  currentPrefix = getPrefixFromBtn(btn);
  renderRelease();
}
async function probeMirror(btn, timeoutMs = 4500) {
  const id = btn.dataset.id;
  const prefix = getPrefixFromBtn(btn);
  const badge = btn.querySelector('[data-ping="' + id + '"]');
  badge.className = 'ping';
  badge.textContent = '测速中';
  const targetUrl = (prefix ? (prefix + RAW_PROBE_TARGET) : RAW_PROBE_TARGET) + '?t=' + Date.now();
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  const start = performance.now();
  try {
    const res = await fetch(targetUrl, { cache: 'no-store', signal: controller.signal });
    clearTimeout(timer);
    if (!res.ok) throw new Error('HTTP ' + res.status);
    const ms = Math.max(1, Math.round(performance.now() - start));
    badge.textContent = ms + 'ms';
    badge.className = 'ping ' + (ms < 800 ? 'fast' : 'mid');
    return { btn, ms, ok: true };
  } catch (_) {
    clearTimeout(timer);
    badge.textContent = '不可用';
    badge.className = 'ping fail';
    return { btn, ms: Infinity, ok: false };
  }
}
async function autoSelectBestMirror() {
  const autoBtn = document.getElementById('autoSelectBtn');
  const tip = document.getElementById('probeTip');
  autoBtn.disabled = true;
  tip.textContent = '正在并行测速 4 条线路，自动挑选最快可用节点...';
  const buttons = Array.from(document.querySelectorAll('.mirror-btn'));
  const results = await Promise.all(buttons.map(btn => probeMirror(btn)));
  const available = results.filter(r => r.ok).sort((a, b) => a.ms - b.ms);
  if (available.length > 0) {
    const best = available[0];
    selectMirrorButton(best.btn);
    tip.textContent = '已自动选中当前最快线路：' + best.btn.dataset.name + '（约 ' + best.ms + 'ms），也可随时手动切换。';
  } else {
    tip.textContent = '自动测速未获取到有效响应，已保留当前默认线路，可手动切换线路尝试下载。';
  }
  autoBtn.disabled = false;
}

function renderRelease() {
  const box = document.getElementById('releaseBox');
  if (!latestRelease) return;
  const allAssets = latestRelease.assets || [];
  const filteredAssets = currentFilter === 'all' ? allAssets : allAssets.filter(a => classifyAsset(a.name) === currentFilter);
  const sortedAssets = [...filteredAssets].sort((a, b) => (detectBadge(b.name).recommended ? 1 : 0) - (detectBadge(a.name).recommended ? 1 : 0));
  const pub = (latestRelease.published_at || latestRelease.created_at || '').slice(0, 16).replace('T', ' ');
  const tagName = escapeHtml(latestRelease.tag_name || latestRelease.name);

  let selectHtml = '';
  if (allReleases.length > 1) {
    selectHtml = '<select class="ver-select" id="verSelect">' + allReleases.map((r, idx) => {
      const label = escapeHtml(r.tag_name || r.name) + (idx === 0 ? '（最新）' : '');
      return '<option value="' + idx + '"' + (r.id === latestRelease.id ? ' selected' : '') + '>' + label + '</option>';
    }).join('') + '</select>';
  }
  const filters = [['all', '全部'], ['android', 'Android'], ['ios', 'iOS'], ['windows', 'Windows'], ['desktop', 'Linux/Mac']];
  const tabsHtml = '<div class="filter-tabs">' + filters.map(([k, label]) =>
    '<button type="button" class="filter-tab' + (currentFilter === k ? ' active' : '') + '" data-filter="' + k + '">' + label + '</button>'
  ).join('') + '</div>';

  let html = '<div class="release-toolbar"><div class="release-meta">当前版本：<strong>' + tagName + '</strong>' + (pub ? ' · 发布于 ' + pub + ' UTC' : '') + '</div><div class="toolbar-right">' + tabsHtml + selectHtml + '</div></div>';
  if (!sortedAssets.length) {
    html += '<div class="status-box">当前筛选条件下暂无安装包，请切换「全部」或其他历史版本。</div>';
  } else {
    html += '<div class="asset-list">';
    for (const a of sortedAssets) {
      const b = detectBadge(a.name);
      const url = currentPrefix ? (currentPrefix + a.browser_download_url) : a.browser_download_url;
      html += '<div class="asset-item' + (b.recommended ? ' recommended' : '') + '"><div class="asset-info"><div class="asset-name"><span>' + escapeHtml(a.name) + '</span>' + (b.text ? '<span class="tag' + (b.alt ? ' alt' : '') + '">' + b.text + '</span>' : '') + '</div><div class="asset-sub">' + fmtSize(a.size) + '</div></div><a class="dl-btn" href="' + url + '" target="_blank" rel="noopener">加速下载</a></div>';
    }
    html += '</div>';
  }
  if (latestRelease.body && latestRelease.body.trim()) {
    html += '<details class="release-notes-details"><summary>查看 ' + tagName + ' 更新日志</summary><div class="release-notes-body">' + escapeHtml(latestRelease.body.trim()) + '</div></details>';
  }
  box.innerHTML = html;
  const sel = document.getElementById('verSelect');
  if (sel) sel.addEventListener('change', (e) => { latestRelease = allReleases[Number(e.target.value)] || allReleases[0]; currentFilter = 'all'; renderRelease(); });
  box.querySelectorAll('.filter-tab').forEach(tab => tab.addEventListener('click', () => { currentFilter = tab.dataset.filter; renderRelease(); }));
}

async function fetchGitHubJson(path) {
  const apiUrl = PROTO + 'api.github.com/repos/' + OWNER + '/' + REPO + path;
  const endpoints = [apiUrl, PROTO + 'gh-proxy.org/' + apiUrl, PROTO + 'gh-proxy.com/' + apiUrl];
  for (const ep of endpoints) {
    try {
      const res = await fetch(ep, { cache: 'no-store' });
      if (!res.ok) continue;
      return await res.json();
    } catch (_) {}
  }
  return null;
}

async function loadLatest() {
  const box = document.getElementById('releaseBox');
  const list = await fetchGitHubJson('/releases?per_page=20');
  if (Array.isArray(list) && list.length > 0) {
    allReleases = list.filter(r => !r.draft).sort((a, b) => new Date(b.published_at || b.created_at || 0) - new Date(a.published_at || a.created_at || 0));
    if (allReleases.length > 0) {
      latestRelease = allReleases[0];
      const latestTag = latestRelease.tag_name || latestRelease.name || '';
      const badge = document.getElementById('heroBadge');
      if (badge) badge.innerHTML = '<span class="dot"></span><span>最新版本 ' + escapeHtml(latestTag) + ' · 开源免费 · GPL-3.0</span>';
      const fbVer = document.getElementById('fbVersion');
      if (fbVer && !fbVer.value) fbVer.value = latestTag;
      renderRelease();
      return;
    }
  }
  box.innerHTML = '<div class="status-box">当前网络暂时无法拉取版本列表，请点击右上角 <strong>GitHub</strong> 查看 Releases。</div>';
}

/* 4. 反馈通道逻辑 + 最近公开 Issue */
let selectedFbType = 'Bug 反馈';
let selectedFbLabel = 'bug';
document.getElementById('fbTypeChips').addEventListener('click', (e) => {
  const chip = e.target.closest('.fb-chip');
  if (!chip) return;
  document.querySelectorAll('#fbTypeChips .fb-chip').forEach(c => c.classList.remove('active'));
  chip.classList.add('active');
  selectedFbType = chip.dataset.type;
  selectedFbLabel = chip.dataset.label;
});

function buildFeedbackPayload() {
  const platform = document.getElementById('fbPlatform').value.trim();
  const version = document.getElementById('fbVersion').value.trim() || '未填写';
  const title = document.getElementById('fbTitle').value.trim();
  const detail = document.getElementById('fbDetail').value.trim();
  const fullTitle = '[' + selectedFbType + '] ' + title;
  const body = [
    '### 反馈信息',
    '- **类型**：' + selectedFbType,
    '- **平台**：' + platform,
    '- **版本**：' + version,
    '',
    '### 详细描述 / 复现步骤',
    detail
  ].join('\n');
  return { fullTitle, body, title, detail };
}

document.getElementById('feedbackForm').addEventListener('submit', (e) => {
  e.preventDefault();
  const { fullTitle, body, title, detail } = buildFeedbackPayload();
  if (!title || !detail) {
    showToast('请先填写简要标题和详细描述');
    return;
  }
  const url = REPO_BASE + '/issues/new?title=' + encodeURIComponent(fullTitle) +
              '&body=' + encodeURIComponent(body) +
              '&labels=' + encodeURIComponent(selectedFbLabel);
  window.open(url, '_blank', 'noopener');
  showToast('已生成结构化反馈，正在打开 GitHub Issue...');
});

document.getElementById('copyFeedbackBtn').addEventListener('click', async () => {
  const { fullTitle, body, title, detail } = buildFeedbackPayload();
  if (!title && !detail) {
    showToast('请先填写反馈内容再复制');
    return;
  }
  const text = fullTitle + '\n\n' + body;
  try {
    await navigator.clipboard.writeText(text);
    showToast('已复制结构化反馈文本到剪贴板');
  } catch (_) {
    showToast('复制失败，请手动选中复制');
  }
});

let issuesLoaded = false;
async function loadRecentIssues() {
  if (issuesLoaded) return;
  issuesLoaded = true;
  const box = document.getElementById('recentIssuesBox');
  const countTag = document.getElementById('issueCountTag');
  const list = await fetchGitHubJson('/issues?state=all&per_page=8');
  if (Array.isArray(list)) {
    const issues = list.filter(i => !i.pull_request).slice(0, 6);
    countTag.textContent = issues.length ? ('最近 ' + issues.length + ' 条') : '暂无记录';
    if (!issues.length) {
      box.innerHTML = '<div class="status-box" style="padding:18px 8px;">目前还没有公开反馈，欢迎提交第一条建议！</div>';
      return;
    }
    box.innerHTML = issues.map(it => {
      const isOpen = it.state === 'open';
      const date = (it.updated_at || it.created_at || '').slice(0, 10);
      return '<a class="issue-item" href="' + escapeHtml(it.html_url) + '" target="_blank" rel="noopener">' +
        '<div class="issue-title">#' + it.number + ' ' + escapeHtml(it.title) + '</div>' +
        '<div class="issue-meta"><span class="issue-state ' + (isOpen ? 'open' : 'closed') + '">' + (isOpen ? '处理中' : '已关闭') + '</span><span>更新于 ' + date + '</span></div>' +
      '</a>';
    }).join('');
    return;
  }
  countTag.textContent = '离线';
  box.innerHTML = '<div class="status-box" style="padding:18px 8px;">暂未连接到 GitHub，可直接填写左侧表单并复制反馈文本。</div>';
}

document.getElementById('mirrorBar').addEventListener('click', (e) => {
  const btn = e.target.closest('.mirror-btn');
  if (!btn) return;
  selectMirrorButton(btn);
  document.getElementById('probeTip').textContent = '已手动切换为：' + btn.dataset.name;
});
document.getElementById('autoSelectBtn').addEventListener('click', autoSelectBestMirror);
document.getElementById('faqSearch').addEventListener('input', (e) => {
  const q = e.target.value.trim().toLowerCase();
  document.querySelectorAll('#faqContainer details').forEach(det => {
    let any = false;
    det.querySelectorAll('li').forEach(li => {
      const ok = !q || li.textContent.toLowerCase().includes(q);
      li.style.display = ok ? '' : 'none';
      if (ok) any = true;
    });
    det.style.display = any ? '' : 'none';
    if (q && any) det.open = true;
  });
});

/* 5. 多 Page Hash 路由 */
const VALID_PAGES = new Set(['home', 'download', 'features', 'guide', 'faq', 'feedback']);
function switchPage(pageId, updateHash = true) {
  const target = VALID_PAGES.has(pageId) ? pageId : 'home';
  document.querySelectorAll('.page[data-page]').forEach(sec => {
    sec.classList.toggle('active', sec.dataset.page === target);
  });
  document.querySelectorAll('[data-page-link]').forEach(a => {
    a.classList.toggle('active', a.dataset.pageLink === target);
  });
  if (target === 'feedback') loadRecentIssues();
  if (target === 'home') applyAura(SCENES[activeScene].auras);
  if (updateHash && location.hash !== '#' + target) {
    history.pushState(null, '', '#' + target);
  }
  window.scrollTo({ top: 0, behavior: 'instant' });
}
document.addEventListener('click', (e) => {
  const link = e.target.closest('[data-page-link]');
  if (!link) return;
  e.preventDefault();
  switchPage(link.dataset.pageLink, true);
});
window.addEventListener('hashchange', () => {
  switchPage((location.hash || '#home').slice(1), false);
});
switchPage((location.hash || '#home').slice(1), false);

autoSelectBestMirror();
loadLatest();
