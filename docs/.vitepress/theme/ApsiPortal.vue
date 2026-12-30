<script setup>
import { onMounted, onUnmounted, ref } from 'vue'
import { client, call, login } from './pms-client.js'

const state = ref('checking')
const doc = ref('')
const frame = ref(null)
const warning = ref('')
let current = '', generation = 0, watcher, timer, deferred, stopped = false
const storageKey = id => 'pmo:apsi:evm:v4:' + id
function clear(next) {
  current = ''
  doc.value = ''
  warning.value = ''
  state.value = next
}
function receive(event) {
  if (!current || !frame.value || event.source !== frame.value.contentWindow || event.origin !== 'null') return
  if (event.data?.type !== 'apsi:save' || !event.data.state?.progress || !event.data.state?.actual) return
  try {
    const value = JSON.stringify(event.data.state)
    if (value.length > 65536) throw new Error()
    localStorage.setItem(storageKey(current), value)
    warning.value = ''
  } catch { warning.value = '입력값을 저장하지 못했습니다. 브라우저의 저장 공간을 확인해 주세요.' }
}
async function verify() {
  if (stopped) return
  const run = ++generation
  if (!doc.value) state.value = 'checking'
  try {
    const db = client()
    const { data: auth, error } = await db.auth.getSession()
    if (run !== generation) return
    if (error) throw error
    const uid = auth.session?.user?.id
    if (!uid) return clear('guest')
    if (current && uid !== current) clear('checking')
    const allowed = await call('is_admin')
    if (run !== generation) return
    if (allowed !== true) return clear('denied')
    if (current === uid && doc.value) return
    // The database checks is_admin() again under row-level security.
    const response = await db.from('apsi_adex_pages').select('payload').eq('id','apsi').single()
    if (run !== generation) return
    if (response.error || !response.data?.payload) throw new Error()
    const bytes = Uint8Array.from(atob(response.data.payload), ch => ch.charCodeAt(0))
    let saved = '{}'
    try { saved = localStorage.getItem(storageKey(uid)) || '{}' } catch {}
    const initial = encodeURIComponent(saved).replaceAll("'", '%27')
    current = uid
    doc.value = new TextDecoder().decode(bytes).replace('__APSI_STATE__', initial)
    state.value = 'ready'
  } catch {
    if (run === generation) clear('error')
  }
}
function schedule() {
  clearTimeout(deferred)
  deferred = setTimeout(verify, 0)
}
function hidePage() {
  ++generation
  clearTimeout(deferred)
  clear('checking')
}
onMounted(() => {
  window.addEventListener('message', receive)
  window.addEventListener('pagehide', hidePage)
  window.addEventListener('pageshow', schedule)
  window.addEventListener('focus', schedule)
  watcher = client().auth.onAuthStateChange((event, session) => {
    if (stopped) return
    if (event === 'SIGNED_OUT' || !session || (current && current !== session.user.id)) hidePage()
    schedule()
  }).data.subscription
  timer = setInterval(verify, 30000)
  schedule()
})
onUnmounted(() => {
  stopped = true
  hidePage()
  clearInterval(timer)
  watcher?.unsubscribe()
  window.removeEventListener('message', receive)
  window.removeEventListener('pagehide', hidePage)
  window.removeEventListener('pageshow', schedule)
  window.removeEventListener('focus', schedule)
})
</script>

<template>
  <main class="apsi">
    <template v-if="doc">
      <nav aria-label="AP위성 프로젝트">
        <a href="/admin/#pms">고객 지원 PMS</a>
        <span>AP위성 ADEX 2027</span>
        <strong>관리자 전용</strong>
      </nav>
      <p v-if="warning" role="alert">{{ warning }}</p>
      <iframe ref="frame" title="AP위성 ADEX 2027" :srcdoc="doc"
        sandbox="allow-scripts allow-downloads" referrerpolicy="no-referrer"></iframe>
    </template>
    <section v-else aria-live="polite">
      <h1>AP위성 ADEX 2027</h1>
      <p v-if="state === 'checking'">관리자 권한을 확인하고 있습니다.</p>
      <template v-else-if="state === 'guest'">
        <p>피엠오피스 관리자 계정으로 로그인해 주세요.</p>
        <button @click="login('/pms/apsi/')">관리자 로그인</button>
      </template>
      <template v-else>
        <p v-if="state === 'denied'">이 프로젝트는 피엠오피스 관리자만 열람할 수 있습니다.</p>
        <p v-else>프로젝트를 불러오지 못했습니다. 잠시 후 다시 확인해 주세요.</p>
        <button @click="verify">권한 다시 확인</button>
        <a href="/account.html">내 계정</a>
      </template>
    </section>
  </main>
</template>

<style scoped>
.apsi { color: #173552; background: #f0f4f8; }
nav { display: flex; align-items: center; gap: 14px; min-height: 46px; padding: 8px clamp(12px, 2.5vw, 40px); font-size: 14px; background: white; border-top: 1px solid #dbe3ed; }
nav a, section a { color: #1559a2; font-weight: 650; }
nav a:hover, section a:hover { text-decoration: underline; }
nav span { padding-left: 14px; border-left: 1px solid #cedbe5; }
nav strong { margin-left: auto; color: #415b72; font-weight: 600; }
iframe { display: block; width: 100%; height: calc(100dvh - var(--vp-nav-height,64px) - 46px); min-height: 490px; border: 0; }
section { margin: auto; padding: clamp(48px, 10vw, 110px) 24px; max-width: 840px; min-height: 54vh; }
h1 { margin-bottom: 18px; font-size: 28px; line-height: 1.35; font-weight: 750; }
button { margin: 24px 18px 0 0; padding: 10px 18px; background: #144a84; color: white; border-radius: 7px; font-weight: 600; }
[role=alert] { color: #993c13; background: #fff5e6; padding: 10px 24px; }
@media (max-width: 550px) { nav span { display: none; } }
</style>
