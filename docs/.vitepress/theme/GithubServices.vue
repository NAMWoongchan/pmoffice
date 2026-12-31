<script setup>
import {ref,computed,onMounted,onUnmounted} from 'vue'
import {client} from './pms-client.js'
const props=defineProps({admin:Boolean})
const rows=ref([]), current=ref(null), draft=ref(null), preview=ref(false), busy=ref(false), msg=ref(''), query=ref(''), category=ref(''), order=ref('rank'), incoming=ref(null), slug=ref('')
const states={draft:'초안',live:'공개',private:'비공개',archive:'보관'}
const fields={repo:'한국어판 또는 운영 저장소',name:'서비스명',slug:'고유 주소명 · 영문 소문자, 숫자, 하이픈',category:'분류',tags:'태그',summary:'한 줄 소개',body:'결과 소개',image:'대표 이미지 URL',platform:'지원 환경',origin:'원본 저장소 URL',base:'기준 커밋',version:'공개 버전',license:'라이선스',checked:'최종 확인일',download:'다운로드 URL',size:'파일 형식과 용량',video:'예제 영상 URL',sample:'실습 자료 URL',media:'영상과 실습 자료 용량',requirements:'준비물과 비용',steps:'설치 및 실습 순서 · 줄마다 한 단계',guide:'가이드 URL',prompt:'복사용 프롬프트',faq:'오류 해결',changes:'버전 이력',rank:'노출 순서'}
const multi=['body','steps','requirements','faq','prompt','changes']
const repoRE=/^https:\/\/github\.com\/([a-zA-Z0-9-]+\/[a-zA-Z0-9._-]+)$/
const safe=v=>/^https:\/\/[a-z0-9.-]+(\/|$)/i.test(v||'')?v:null
const base='/support/github/'
function route(){slug.value=new URLSearchParams(location.search).get('service')||''}
function navigate(e,s=''){if(e.ctrlKey||e.metaKey||e.shiftKey||e.altKey)return;e.preventDefault();e.stopPropagation();history.pushState({},'',base+(s?'?service='+encodeURIComponent(s):''));route();window.scrollTo(0,0)}
const items=computed(()=>rows.value.map(r=>props.admin?{...r.content,row:r}:r))
const categories=computed(()=>[...new Set(items.value.map(r=>r.category).filter(Boolean))])
const list=computed(()=>items.value.filter(r=>(!category.value||r.category===category.value)&&[r.name,r.summary,r.tags,r.category,r.repo].join(' ').toLowerCase().includes(query.value.trim().toLowerCase())).sort((a,b)=>order.value==='name'?a.name.localeCompare(b.name,'ko'):order.value==='checked'?String(b.checked||'').localeCompare(a.checked||''):Number(a.rank||0)-Number(b.rank||0)))
const detail=computed(()=>props.admin?(preview.value?draft.value:null):items.value.find(i=>i.slug===slug.value))
async function rpc(op,item={}){
 const {data,error}=await client().rpc('pm_github_catalog',{op,item})
 if(error)throw Error(({23505:'이미 사용 중인 주소입니다. 고유 주소명을 변경하세요.',40001:'다른 관리자가 수정했습니다. 새로고침 후 비교하세요.',42501:'관리자 로그인이 필요합니다.'})[error.code]||'연결 상태, 주소 형식과 접근 권한을 확인하세요.')
 return data
}
async function work(fn){if(busy.value)return;busy.value=true;msg.value='';try{await fn()}catch(e){msg.value=e.message}finally{busy.value=false}}
async function reload(){rows.value=await rpc(props.admin?'admin':'list')}
onMounted(()=>{route();window.addEventListener('popstate',route);work(reload)})
onUnmounted(()=>window.removeEventListener('popstate',route))
function edit(r,copy=false){
 current.value=copy?null:r
 draft.value=r?{...r.content}:{rank:10,repo:''}
 if(copy){draft.value.slug+='-copy';draft.value.name+=' 복사본'}
 incoming.value=null;preview.value=false;msg.value=''
}
function close(){draft.value=null;preview.value=false;current.value=null}
function repoKey(){const match=String(draft.value.repo||'').trim().replace(/\/$/,'').replace(/\.git$/,'').match(repoRE);if(!match||match[1].split('/').some(p=>/^\.+$/.test(p)))throw Error('https://github.com/소유자/저장소 형식으로 입력하세요.');return match[1]}
function fetchInfo(){work(async()=>{
 incoming.value=null
 const key=repoKey()
 const get=async(path,optional=false)=>{
 let r;try{r=await fetch('https://api.github.com/repos/'+key+path,{credentials:'omit',signal:AbortSignal.timeout(12000)})}catch{throw Error('GitHub에 연결할 수 없습니다. 입력값을 유지했습니다. 다시 시도하세요.')}
 if(optional&&r.status===404)return null
 if(!r.ok)throw Error([403,429].includes(r.status)?'조회 한도에 도달했습니다. 잠시 후 다시 시도하세요.':'공개 저장소 주소와 접근 가능 여부를 확인하세요.')
 return r.json()
 }
 const m=await get(''),release=await get('/releases/latest',true)
 incoming.value={key,title:m.name,description:m.description||'미확인',license:m.license?.spdx_id||'미확인',changed:m.pushed_at,version:release?.tag_name||'',synced:new Date().toISOString()}
})}
function applyInfo(){
 const m=incoming.value,d=draft.value
 if(!m||!d||'https://github.com/'+m.key!==d.repo){msg.value='주소를 다시 확인하고 정보를 불러오세요.';return}
 d.name ||= m.title;d.slug ||= m.title.toLowerCase().replace(/[^a-z0-9-]/g,'-')
 d.license ||= m.license;d.source=m
 if(m.version){d.version=m.version;d.download=d.repo+'/archive/refs/tags/'+encodeURIComponent(m.version)+'.zip'}
 incoming.value=null
}
function save(state){work(async()=>{
 const c={...draft.value,repo:'https://github.com/'+repoKey()}
 if(!c.name?.trim()||!/^[a-z0-9][a-z0-9-]{1,79}$/.test(c.slug||''))throw Error('서비스명과 2~80자의 고유 주소명을 입력하세요.')
 for(const k of ['image','origin','sample','video','guide','download'])if(c[k]&&!safe(c[k]))throw Error(fields[k]+'에 올바른 HTTPS 주소를 입력하세요.')
 if(state==='live'&&(!c.summary||!c.version||!c.category||!c.platform))throw Error('분류, 소개, 버전, 지원 환경을 입력하세요.')
 if(state==='live'&&!window.confirm('이 내용을 고객에게 공개하시겠습니까?'))return
 const r=await rpc('save',{id:current.value?.id,rev:current.value?.rev,state,content:c})
 rows.value=[r,...rows.value.filter(x=>x.id!==r.id)]
 edit(r);msg.value=state==='draft'?'초안을 저장했습니다. 기존 공개본은 유지됩니다.':states[r.state]+' 처리했습니다.'
})}
async function copyPrompt(){try{await navigator.clipboard.writeText(detail.value.prompt);msg.value='프롬프트를 복사했습니다.'}catch{msg.value='아래 문구를 직접 선택해 복사하세요.'}}
</script>
<template>
<main class="ghs" :class="{manage:admin}">
<header><small>피엠오피스 고객 지원</small>
<h1>{{admin?'GitHub 서비스 관리':detail?.name||'GitHub 서비스 목록'}}</h1>
<p v-if="!detail">{{admin?'공개된 설명과 작업 중인 초안을 구분해 관리합니다.':'실습 결과를 살펴보고 내 PC에서 직접 만들어 보세요.'}}</p></header>
<div role="status" aria-live="polite">{{busy?'처리 중입니다…':msg}}</div>
<template v-if="admin&&draft&&!preview">
<div class="tools"><button @click="close">목록</button><button @click="preview=true">고객 화면 미리보기</button><button :disabled="busy" @click="save('draft')">임시 저장</button>
<template v-if="current"><button class="primary" :disabled="busy" @click="save('live')">공개</button><button :disabled="busy" @click="save('private')">비공개</button><button :disabled="busy" @click="save('archive')">보관</button><button v-if="current.state==='archive'" @click="save('draft')">초안으로 복구</button></template></div>
<p>주소를 붙여 넣고 정보를 확인하세요. 최초 저장 시 초안으로 등록됩니다.</p>
<fieldset :disabled="busy"><div v-for="(label,k) in fields" :key="k" :class="{wide:k==='repo'||multi.includes(k)}">
<label>{{label}}<textarea v-if="multi.includes(k)" rows="4" v-model="draft[k]"></textarea><input v-else v-model.trim="draft[k]" :readonly="k==='slug'&&!!current" :type="k==='rank'?'number':k==='checked'?'date':'text'"></label>
<template v-if="k==='repo'"><button @click="fetchInfo">정보 불러오기</button>
<p v-if="draft.source">최근 동기화 {{draft.source.synced}} · {{draft.source.description}}</p>
<section v-if="incoming">{{incoming.title}} · {{incoming.license}} · {{incoming.changed}}<p>{{incoming.description}}</p>
기존 {{draft.version||'미확인'}} → {{incoming.version||'릴리스 없음'}} <button @click="applyInfo">검토한 정보 적용</button></section></template>
</div></fieldset>
<details v-if="current"><summary>변경 이력 · {{current.rev}}차</summary><p>작성 {{current.creator||'초기 등록'}} · 수정 {{current.editor||'초기 등록'}} · {{current.changed}}</p>
<p v-for="h in current.history" :key="h.rev">{{h.rev}}차 · {{h.changed}} · {{states[h.state]}} <button @click="draft={...h.content};msg='이전 내용을 불러왔습니다. 확인 후 저장하세요.'">이 버전 불러오기</button></p></details>
</template>
<article v-else-if="detail">
<button v-if="admin" @click="preview=false">편집으로 돌아가기</button><a v-else :href="base" target="_self" @click="navigate($event)">← 서비스 목록</a>
<h2 v-if="admin">{{detail.name}}</h2>
<p>{{detail.summary}}</p>
<div class="service-feature"><video v-if="safe(detail.video)" :src="detail.video" :poster="safe(detail.image)" controls playsinline preload="metadata" aria-label="예제 영상"></video><img v-else-if="safe(detail.image)" :src="detail.image" :alt="detail.name">
<div><small>{{detail.category}} · {{detail.version}}</small><p>{{detail.body}}</p><p>{{detail.platform}}</p><p>{{detail.size}} {{detail.media}}</p>
<a href="#github-start" target="_self" @click.prevent="$refs.start.scrollIntoView()">처음 시작하기</a> <a class="primary" v-if="safe(detail.download)" :href="detail.download">한국어판 다운로드</a></div></div>
<h2 ref="start" id="github-start">무엇이 필요한가요?</h2><p>{{detail.requirements||detail.platform}}</p>
<h2 v-if="detail.steps">따라 해 보세요</h2><ol><li v-for="(step,i) in (detail.steps||'').split('\n').filter(Boolean)" :key="i">{{step}}</li></ol>
<div class="tools"><a v-if="safe(detail.sample)" :href="detail.sample">실습 자료</a><a v-if="safe(detail.guide)" :href="detail.guide">실습 가이드</a></div>
<section v-if="detail.prompt"><button @click="copyPrompt">프롬프트 복사</button><p>{{detail.prompt}}</p></section>
<h2>도움과 업데이트</h2><p v-if="detail.faq">{{detail.faq}}</p><p v-if="detail.changes">{{detail.changes}}</p>
<p>{{detail.license}} · {{detail.checked}}</p><div class="tools"><a v-if="safe(detail.origin)" :href="detail.origin">원본 저장소</a><a v-if="safe(detail.repo)" :href="detail.repo">한국어판 저장소</a><a href="/contact.html">피엠오피스 문의</a></div>
</article>
<section v-else-if="!admin&&slug&&!busy">현재 공개된 서비스가 없습니다. <a :href="base" target="_self" @click="navigate($event)">목록으로 돌아가기</a></section>
<template v-else>
<div class="tools"><input v-model="query" placeholder="서비스명 또는 키워드" aria-label="서비스 검색"><select aria-label="분류" v-model="category"><option value="">전체 분류</option><option v-for="c in categories" :key="c">{{c}}</option></select><select aria-label="정렬" v-model="order"><option value="rank">추천순</option><option value="name">이름순</option><option value="checked">최근 확인순</option></select>
<button @click="query='';category='';order='rank'">초기화</button><button v-if="admin" class="primary" :disabled="busy" @click="edit(null)">새 서비스 등록</button></div>
<p v-if="!busy&&!list.length">표시할 항목이 없습니다. 초기화를 누르거나 <button @click="work(reload)">다시 불러오기</button></p>
<section v-for="r in list" :key="r.slug">
<div v-if="admin"><small>{{states[r.row.state]}} · {{r.category}} · 순서 {{r.rank}}</small><h2>{{r.name}}</h2><p>{{r.repo}} · {{r.version}} · {{new Date(r.row.changed).toLocaleDateString('sv-SE',{timeZone:'Asia/Seoul'})}}</p>
<div class="tools"><button @click="edit(r.row)">편집</button><button @click="edit(r.row);preview=true">미리보기</button><button @click="edit(r.row,true)">복제</button></div></div>
<a class="service-feature" v-else :href="base+'?service='+r.slug" target="_self" @click="navigate($event,r.slug)"><img v-if="safe(r.image)" :src="r.image" alt=""><div><small>{{r.category}} · {{r.version}}</small><h2>{{r.name}}</h2><p>{{r.summary}}</p><p>{{r.platform}} · 확인일 {{r.checked}}</p><strong>실습 살펴보기 →</strong></div></a>
</section>
</template>
</main>
</template>
<style scoped>
.ghs{max-width:1100px;margin:0 auto;padding:54px 26px 100px;color:var(--vp-c-text-1,#152e42);line-height:1.7;overflow-wrap:anywhere;min-width:0;width:100%;box-sizing:border-box}
.ghs.manage{padding:26px 20px}.ghs header{border-bottom:2px solid #167e83;padding-bottom:20px;margin-bottom:20px}
.ghs small,.ghs strong,.ghs a:not(.service-feature,.primary){color:#117477;font-weight:700}.ghs h1,.ghs h2{font-weight:750;line-height:1.35;letter-spacing:-.035em;margin:12px 0}.ghs h1{font-size:clamp(26px,4vw,40px)}.ghs h2{font-size:23px;scroll-margin:100px}.ghs p{margin:10px 0;white-space:pre-line}.ghs article>h2{margin-top:36px}
.ghs .tools{display:flex;flex-wrap:wrap;gap:10px;margin:16px 0;align-items:center}.ghs section{border:1px solid #bacdd3;border-radius:16px;padding:22px;margin:22px 0}.ghs .service-feature{display:grid;grid-template-columns:1.1fr 1fr;gap:28px;align-items:center;margin:18px 0;color:inherit;text-decoration:none}
.ghs img,.ghs video{width:100%;aspect-ratio:16/9;object-fit:contain;border-radius:12px;background:#f6f7f9}
.ghs button,.ghs input,.ghs select,.ghs textarea,.ghs .primary{display:inline-block;border:1px solid #9bb3c0;border-radius:8px;padding:9px 14px;background:white;color:#15354b;max-width:100%;box-sizing:border-box;font:inherit}
.ghs button,.ghs .primary,.ghs summary{cursor:pointer;font-weight:650}.ghs .primary,.ghs button:hover{background:#115b69;color:white}.ghs button:disabled{opacity:.6}.ghs fieldset{display:grid;grid-template-columns:1fr 1fr;gap:12px;min-width:0}.ghs .wide{grid-column:1/-1}.ghs label input,.ghs textarea{display:block;width:100%}.ghs ol{list-style:decimal;padding-left:24px}.ghs li{margin:10px 0}.ghs [role=status]:not(:empty){background:#e5f5f1;color:#113c42;padding:12px;position:sticky;top:70px;z-index:2}
@media(max-width:760px){.ghs .service-feature,.ghs fieldset{grid-template-columns:1fr}.ghs{padding:82px 16px 36px}.ghs.manage{padding:18px 12px}.ghs section{padding:14px}}
</style>
