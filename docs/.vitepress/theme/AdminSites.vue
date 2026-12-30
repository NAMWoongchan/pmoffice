<script setup>
import { computed, nextTick, onMounted, onUnmounted, ref } from 'vue'
import { call, client, labels } from './pms-client.js'
import { watchAdminChanges } from './change-events.js'
import { projectManageUrl, projectStatusLabel } from './project-admin.js'
import { projectPublicPath } from './project-address.js'
import { compareValues } from './table-sort.js'
import ProjectDescription from './ProjectDescription.vue'

const rows = ref([])
const error = ref('')
const loading = ref(true)
const loaded = ref(false)
const search = ref('')
const status = ref('')
const selectedCustomer = ref('')
const dialog = ref(null)
const sorting = ref(null)
let stopChanges, epoch = 0, disposed = false

// External projects are linked here only. Access stays with the hosting service.
const adex = {
  slug: 'apsi-adex-2027', title: 'AP위성 ADEX 2027', customer: 'AP위성',
  type: '해외 영업', status: 'published', displayStatus: 'published', action: '사이트', order: 4,
  accessLabel: 'ChatGPT 사이트 · 소유자 전용',
  destination: 'https://apsi-2027-evm.nam-woongchan.chatgpt.site/',
  manage: 'https://chatgpt.com/sites/appgprj_6b20d765a2748191bae458efea78a8ef/edit',
  description: 'ADEX 2027을 위한 해외 파트너 발굴부터 전시 상담과 후속 영업까지 관리합니다. 간트 차트에서 작업별 계획과 실적을 비교하고, 계획 기성(PV)과 실적 기성(EV), 일정 성과지수(SPI)로 진척을 확인합니다.'
}

// Presentation only. Keep the catalog status, permissions and original routes intact.
function dashboardProject(p) {
  const workspaceProject = /^nexpharm-[0-9a-f]{12}$/.test(p.slug)
  const production = workspaceProject && /^2026년\s*11월\s*생산\s*계획$/.test(p.title.trim())
  const nexpharmPoc = p.slug === 'nexpharm-583d09bdd195'
  const development = nexpharmPoc || (workspaceProject && p.title.includes('제품개발그룹'))
  const rail = p.slug === 'korail'
  const ulsan = p.slug === 'sk-ulsan-ai-datacenter-epc'
  const temporary = ulsan && p.status === 'draft'
  const customer = production ? '에이스웨이브텍 (Ace Wave Tech Corp.)'
    : development ? '넥스팜코리아' : p.customer?.trim() || '기업·기관 미입력'
  const title = production ? '에이스웨이브텍(Ace Wave Tech Corp.) 생산 관리 시스템'
    : nexpharmPoc ? '넥스팜코리아  PoC' : p.title
  const type = production ? '생산 관리' : development ? '제품개발'
    : rail ? '국가 R&D' : ulsan ? 'EPC' : '일반'
  const summary = production
    ? '작업별 생산량과 투입 공수(M/H), 담당 자원, 선행 작업을 일별·주별 간트 차트와 함께 확인합니다.'
    : development ? '사업 일정표에서 개발 과제별 일정을 확인하고 마일스톤 대시보드에서 주요 산출물의 예정일과 완료 여부를 검토합니다.' : ''
  const manage = projectManageUrl(p.slug)
  const published = p.status === 'published'
  const site = nexpharmPoc ? '/pms/nexpharm/' : projectPublicPath(p.slug)
  return {
    ...p, title, customer, type, temporary, manage,
    description: p.description || summary,
    displayStatus: temporary ? 'published' : p.status,
    destination: published ? site : manage,
    action: published ? '사이트' : '관리',
    order: production ? 0 : development ? 1 : rail ? 2 : ulsan ? 3 : 4,
    keywords: [title, customer, type, p.title, p.customer, p.slug, p.description, summary].join(' ').replace(/\s+/g, ' ').toLowerCase()
  }
}

const projects = computed(() => {
  const items = rows.value.map(dashboardProject)
  if (loaded.value && !items.some(p => p.slug === adex.slug)) {
    const keywords = [adex.title, adex.customer, adex.type, adex.slug, adex.description, 'APSI EVM'].join(' ').toLowerCase()
    items.push({ ...adex, keywords })
  }
  return items.sort((a, b) => a.order - b.order)
})
const states = ['published', 'draft', 'archived']
function stateSummary(items, includeZero = false) {
  return states.map(key => {
    const count = items.filter(p => p.displayStatus === key).length
    if (!count && !(includeZero && key !== 'archived')) return ''
    return projectStatusLabel(key) + (includeZero || items.length > 1 ? ' ' + count : '')
  }).filter(Boolean).join(' · ')
}

const customers = computed(() => {
  const groups = new Map()
  for (const p of projects.value) {
    if (!groups.has(p.customer)) groups.set(p.customer, [])
    groups.get(p.customer).push(p)
  }
  return Array.from(groups, ([name, items], i) => ({
    name, items, number: String(i + 1).padStart(2, '0'), summary: stateSummary(items)
  }))
})
const metrics = computed(() => [
  ['고객사', customers.value.length + '곳', '고객별 등록 현황'],
  ['등록 프로젝트', projects.value.length + '건', stateSummary(projects.value, true)],
  ['생산 관리', projects.value.filter(p => p.type === '생산 관리').length + '건', '생산 작업·간트'],
  ['제품개발', projects.value.filter(p => p.type === '제품개발').length + '건', '일정·마일스톤']
])
const shown = computed(() => {
  const query = search.value.trim().replace(/\s+/g, ' ').toLowerCase()
  const results = projects.value.filter(p =>
    (!status.value || p.displayStatus === status.value) && p.keywords.includes(query))
  if (sorting.value) {
    const { key, direction } = sorting.value
    results.sort((a, b) => compareValues(a[key], b[key], direction))
  }
  return results
})
const visibleCustomers = computed(() => {
  const names = new Set(shown.value.map(p => p.customer))
  return customers.value.filter(c => names.has(c.name))
})
const active = computed(() => customers.value.find(c => c.name === selectedCustomer.value))
async function showCustomer(name) {
  selectedCustomer.value = name
  await nextTick()
  dialog.value?.showModal()
}
function clearFilters() {
  status.value = ''
  search.value = ''
}
async function load() {
  const id = ++epoch
  loading.value = true
  try {
    const data = await call('pms_catalog')
    if (disposed || id !== epoch) return
    rows.value = data
    loaded.value = true
    error.value = ''
  } catch {
    if (id === epoch && !disposed) error.value = '사이트 목록 확인에 실패했습니다.'
  } finally {
    if (id === epoch && !disposed) loading.value = false
  }
}
onMounted(() => {
  load()
  stopChanges = watchAdminChanges(client(), ['projects'], load)
})
onUnmounted(() => {
  disposed = true
  ++epoch
  stopChanges?.()
})
</script>

<template>
  <main class="sites-dashboard" :aria-busy="loading">
    <header class="site-header">
      <div>
        <h1>피엠오피스 고객 지원 PMS</h1>
        <p>클래식 운영 대시보드 <span>/</span> 고객·프로젝트 통합 현황</p>
      </div>
      <div class="site-actions">
        <label class="search">
          <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" aria-hidden="true"><circle cx="10" cy="10" r="7"/><path d="M15 15l6 6"/></svg>
          <input v-model="search" type="search" placeholder="고객 / 프로젝트 검색" aria-label="프로젝트 검색">
        </label>
        <a class="inquiry" href="/contact.html" target="_blank" rel="noopener">상담 문의 <span aria-hidden="true">↗</span></a>
      </div>
    </header>
    <div class="dashboard-body">
      <p v-if="loading" role="status">사이트 목록을 불러오고 있습니다.</p>
      <p v-if="error" role="alert">{{ error }} <button @click="load">다시 확인</button></p>
      <template v-if="projects.length || (!loading && !error)">
        <section class="panel registry" aria-labelledby="registry-heading">
          <div class="registry-top">
            <h2 id="registry-heading">등록 프로젝트</h2>
            <div class="tools">
              <select v-model="status" aria-label="운영 상태">
                <option value="">전체 상태</option>
                <option v-for="key in states" :key="key" :value="key">{{ projectStatusLabel(key) }}</option>
              </select>
              <button type="button" :disabled="loading" aria-label="목록 새로고침" title="목록 새로고침" @click="load">
                <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M20 10a8.5 8.5 0 1 0 .1 4M20 4v6h-6"/></svg>
              </button>
              <a href="/admin/#projects?new=1" title="새 프로젝트 등록" aria-label="새 프로젝트 등록">＋</a>
              <a class="total" href="/admin/#projects" title="전체 프로젝트 설정 관리">전체 {{ projects.length }}건 <span aria-hidden="true">↗</span></a>
            </div>
          </div>
          <div v-if="search.trim() || status" class="filter-info" role="status">
            검색 결과 {{ shown.length }}건 <button @click="clearFilters">필터 초기화</button>
          </div>
          <table v-if="shown.length" aria-label="등록 프로젝트" data-sort-managed @table-sort="sorting = $event.detail">
            <thead>
              <tr>
                <th scope="col" data-sort-key="title">프로젝트명</th>
                <th scope="col" data-sort-key="customer">고객</th>
                <th scope="col" data-sort-key="type">유형</th>
                <th scope="col" data-sort-key="displayStatus">상태</th>
                <th scope="col" data-sort-key="action">바로가기</th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="p in shown" :key="p.slug" :data-project="p.slug">
                <td><a class="project-name" :href="p.destination" target="_blank" rel="noopener">{{ p.title }}</a></td>
                <td data-label="고객">{{ p.customer }}</td>
                <td data-label="유형">{{ p.type }}</td>
                <td data-label="상태">
                  <span class="badge" :data-state="p.displayStatus" :title="p.temporary ? '임시로 프로젝트 관리 화면에 연결됩니다.' : undefined">{{ projectStatusLabel(p.displayStatus) }}</span>
                </td>
                <td><a :href="p.destination" target="_blank" rel="noopener" :aria-label="p.title + ' ' + p.action + ' 열기'">{{ p.action }} <span aria-hidden="true">↗</span></a></td>
              </tr>
            </tbody>
          </table>
          <p v-else class="empty">{{ projects.length ? '조건에 맞는 프로젝트가 없습니다.' : '등록된 프로젝트가 없습니다.' }}</p>
        </section>

        <section class="site-grid" aria-label="전체 등록 현황">
          <article v-for="[label, value, hint] in metrics" :key="label" class="panel metric">
            <h2>{{ label }}</h2>
            <strong>{{ value }}</strong>
            <p>{{ hint }}</p>
          </article>
        </section>

        <section aria-labelledby="customer-heading">
          <h2 id="customer-heading">고객별 프로젝트 요약</h2>
          <div v-if="visibleCustomers.length" class="site-grid">
            <article v-for="c in visibleCustomers" :key="c.name" class="panel customer">
              <span class="number" aria-hidden="true">{{ c.number }}</span>
              <h3 :title="c.name">{{ c.name }}</h3>
              <p>등록 프로젝트&nbsp; {{ c.items.length }}건</p>
              <div class="card-bottom">
                <span class="badge" :data-state="c.items.length === 1 ? c.items[0].displayStatus : ''">{{ c.summary }}</span>
                <button type="button" :aria-label="c.name + ' 상세 보기'" aria-haspopup="dialog" @click="showCustomer(c.name)">상세 보기 <span aria-hidden="true">↗</span></button>
              </div>
            </article>
          </div>
          <p v-else class="empty">{{ projects.length ? '조건에 맞는 고객이 없습니다.' : '등록된 고객이 없습니다.' }}</p>
        </section>
      </template>
    </div>

    <dialog ref="dialog" aria-labelledby="customer-detail" @close="selectedCustomer = ''">
      <header>
        <h2 id="customer-detail">{{ selectedCustomer }}</h2>
        <button type="button" autofocus @click="dialog.close()">닫기</button>
      </header>
      <article v-for="p in active?.items" :key="p.slug">
        <h3><a :href="p.destination" target="_blank" rel="noopener">{{ p.title }} ↗</a></h3>
        <p>{{ p.type }} · {{ projectStatusLabel(p.displayStatus) }} · {{ p.accessLabel || labels[p.access_mode] }}</p>
        <ProjectDescription :text="p.description"/>
        <p v-if="p.temporary">임시 연결 중입니다. 프로젝트 관리에서 원본 상태와 배포 설정을 확인하세요.</p>
        <p v-else-if="p.status === 'draft'">관리에서 원본·그룹 접근 권한과 배포 주소를 준비한 뒤 게시할 수 있습니다.</p>
        <p v-else-if="p.status === 'archived'">보관 중입니다. 관리에서 운영 상태를 변경할 수 있습니다.</p>
        <p>{{ p.destination }}</p>
        <div class="detail-links">
          <a :href="p.manage">프로젝트 관리</a>
          <a v-if="p.status === 'published'" :href="p.destination" target="_blank" rel="noopener">사이트 열기 ↗</a>
        </div>
      </article>
      <p v-if="!active">등록된 프로젝트가 없습니다.</p>
    </dialog>
  </main>
</template>

<style scoped>
.sites-dashboard {
  --ink: #14264b;
  --muted: #5c6f91;
  --blue: #205ada;
  --line: #d5e2fc;
  --soft: #dde8ff;
  --pad: clamp(16px, 1.8vw, 32px);
  color: var(--ink);
  background: #f4f7fc;
  border-radius: 14px;
  container-type: inline-size;
  font-size: 15px;
  line-height: 1.5;
  overflow-wrap: anywhere;
  word-break: keep-all;
}
.sites-dashboard :is(h1,h2,h3,p) { margin: 0; }
.sites-dashboard :is(h1,h2,h3) { font-weight: 750; line-height: 1.4; letter-spacing: -.025em; }
.sites-dashboard h1 { font-size: clamp(23px, 2.1cqw, 31px); }
.sites-dashboard h2 { font-size: clamp(19px, 1.65cqw, 24px); }
.sites-dashboard h3 { font-size: clamp(16px, 1.36cqw, 20px); }
.sites-dashboard :is(button,a) { color: var(--blue); font-weight: 650; cursor: pointer; }
.sites-dashboard :is(button,a):hover { text-decoration: underline; text-underline-offset: 3px; }
.sites-dashboard :is(button,input,select):focus-visible { outline: 3px solid var(--blue); outline-offset: 2px; }
.sites-dashboard button:disabled { opacity: .5; cursor: wait; }
.site-header, .registry-top, .card-bottom, dialog header {
  display: flex; align-items: center; justify-content: space-between; gap: 12px; flex-wrap: wrap;
}
.site-header { padding: 19px var(--pad) 16px; border-bottom: 1px solid var(--line); }
.site-header p { margin-top: 4px; font-size: clamp(14px, 1.18cqw, 17px); color: var(--muted); }
.site-header p span { margin: 0 .35em; }
.site-actions, .tools, .detail-links { display: flex; align-items: center; gap: 12px; }
.search, .site-actions .inquiry {
  display: inline-flex; align-items: center; gap: 8px; border-radius: 10px; padding: 0 15px;
  height: 42px; white-space: nowrap;
}
.search { min-width: 0; border: 1px solid var(--line); background: white; color: var(--muted); }
.search svg { flex: none; }
.search input { width: 165px; min-width: 0; color: var(--ink); font-size: 15px; }
.search input::placeholder { color: var(--muted); }
.site-actions .inquiry { color: white; background: #2364ea; font-size: 16px; }
.site-actions .inquiry:hover { background: #1c51c3; text-decoration: none; }
.dashboard-body { padding: 22px var(--pad) var(--pad); display: grid; gap: clamp(18px, 1.65cqw, 28px); grid-template-columns: minmax(0,1fr); }
.site-grid { display: grid; grid-template-columns: repeat(4,minmax(0,1fr)); gap: clamp(10px, 1.1cqw, 18px); }
.panel { background: white; border: 1px solid var(--line); border-radius: 15px; padding: clamp(15px, 1.35cqw, 22px); }
@container (min-width: 1100px) {
  .site-grid:has(> .customer:nth-child(5):last-child) { grid-template-columns: repeat(5,minmax(0,1fr)); }
}
.metric h2, .customer p { font-size: clamp(15px,1.2cqw,18px); font-weight: 400; color: var(--muted); }
.metric strong { display: block; font-size: clamp(28px, 2.55cqw, 37px); line-height: 1.35; margin: 3px 0 6px; letter-spacing: -.035em; }
.metric p { color: var(--blue); font-size: clamp(13px, 1.05cqw, 15px); }
#customer-heading { margin-bottom: 12px; }
.customer { display: flex; flex-direction: column; align-items: start; }
.number, .badge {
  display: inline-flex; align-items: center; justify-content: center; background: var(--soft);
  color: var(--blue); font-size: 14px; font-weight: 650;
}
.number { width: 39px; height: 39px; border-radius: 11px; font-size: 15px; }
.customer h3 { width: 100%; margin: 13px 0 5px; white-space: nowrap; text-overflow: ellipsis; overflow: hidden; }
.card-bottom { width: 100%; margin-top: auto; padding-top: 17px; gap: 6px; font-size: 14px; }
.card-bottom button { padding: 4px 0; white-space: nowrap; }
.badge { min-width: 56px; padding: 3px 13px; border-radius: 16px; }
.badge[data-state=draft] { color: #945411; background: #fff2dd; }
.badge[data-state=archived] { color: #525f73; background: #eef1f6; }
.registry { padding: clamp(12px, 1.25cqw, 20px); }
.registry-top { margin: 0 5px 12px; }
.tools { gap: 8px; flex-wrap: wrap; font-size: 14px; }
.tools :is(select,button,a:not(.total)) {
  display: inline-flex; align-items: center; justify-content: center; background: white;
  border: 1px solid var(--line); border-radius: 8px; height: 33px; min-width: 33px;
  cursor: pointer; color: var(--muted);
}
.tools select { padding: 0 8px; appearance: auto; }
.tools a:not(.total) { font-size: 19px; font-weight: 500; }
.tools :is(select,button,a:not(.total)):hover { background: #f4f7fc; text-decoration: none; }
.tools .total { padding-left: 6px; font-size: 15px; }
.filter-info, .empty { padding: 10px 5px; color: var(--muted); }
.filter-info button { margin-left: 10px; }
.registry table { width: 100%; table-layout: fixed; border-collapse: separate; border-spacing: 0; font-size: clamp(14px, 1.12cqw, 16px); text-align: left; }
.registry th, .registry td { padding: 12px 10px; color: var(--muted); vertical-align: middle; text-align: left; }
.registry th { padding-block: 9px; background: var(--soft); font-weight: 650; color: #506484; }
.registry th:first-child { width: 44%; border-radius: 8px 0 0 8px; }
.registry th:nth-child(2) { width: 22%; }
.registry th:nth-child(3) { width: 12%; }
.registry th:nth-child(4) { width: 10%; }
.registry th:last-child { border-radius: 0 8px 8px 0; }
.registry :is(td,th):last-child { text-align: center; white-space: nowrap; }
.registry tr + tr td { border-top: 1px solid var(--line); }
.registry tbody tr:hover { background: #f7faff; }
.registry .project-name { color: var(--ink); font-size: clamp(15px, 1.2cqw, 18px); font-weight: 700; }
.registry .project-name, dialog h3 a { white-space: pre-wrap; }
.registry .project-name:hover { color: var(--blue); }
dialog {
  margin: auto; padding: 0 24px 20px; width: min(660px,93vw); max-height: 82dvh;
  border: 1px solid var(--line); border-radius: 16px; color: var(--ink); background: white;
  box-shadow: 0 18px 65px #0b2a5740; overflow-y: auto; overscroll-behavior: contain;
}
dialog::backdrop { background: #10203e60; }
dialog header { position: sticky; top: 0; padding: 18px 0; background: white; border-bottom: 1px solid var(--line); }
dialog header h2 { flex: 1; }
dialog article { padding: 20px 0 4px; }
dialog article + article { margin-top: 16px; border-top: 1px solid var(--line); }
dialog article p { color: var(--muted); margin: 9px 0; font-size: 14px; }
.detail-links { margin-top: 14px; flex-wrap: wrap; }
@container (max-width: 850px) {
  .site-grid { grid-template-columns: repeat(2,minmax(0,1fr)); }
  .site-actions { width: 100%; }
  .search, .search input { flex: 1; }
  .registry th, .registry td { padding-inline: 6px; }
  .registry th:first-child { width: 36%; }
  .registry th:nth-child(2) { width: 23%; }
  .registry th:nth-child(3) { width: 14%; }
  .registry th:nth-child(4) { width: 13%; }
}
@container (max-width: 660px) {
  .registry table, .registry tbody { display: block; }
  .registry thead { display: none; }
  .registry tbody tr { display: grid; grid-template-columns: 1fr auto; gap: 7px 10px; padding: 14px 4px; border-top: 1px solid var(--line); }
  .registry tbody tr td { border: none; padding: 0; }
  .registry td:nth-child(-n+3) { grid-column: 1/-1; }
  .registry td[data-label]::before { content: attr(data-label); display: inline-block; width: 45px; color: var(--muted); }
  .registry :is(td,th):last-child { align-self: center; }
  .site-actions { gap: 7px; }
  .search, .site-actions .inquiry { padding: 0 10px; font-size: 14px; }
  .search input { font-size: 14px; }
  .panel { padding: 13px; }
  .card-bottom { font-size: 13px; }
  .card-bottom .badge { min-width: 42px; padding-inline: 8px; }
}
@container (max-width: 430px) {
  .site-grid:not([aria-label]) { grid-template-columns: 1fr; }
  .site-header p { font-size: 13px; }
  .tools { gap: 6px; }
  .tools .total { padding: 0; font-size: 14px; }
}
</style>
