begin;
create table public.pm_github (
 id uuid primary key default gen_random_uuid(),
 slug text unique not null check(slug ~ '^[a-z0-9][a-z0-9-]{1,79}$'),
 state text not null default 'draft' check(state in ('draft','live','private','archive')),
 content jsonb not null, live jsonb, rev integer not null default 1,
 creator uuid default auth.uid(), editor uuid default auth.uid(), changed timestamptz default now(),
 history jsonb not null default '[]'
);
alter table public.pm_github enable row level security;
revoke all on public.pm_github from public,anon,authenticated;
create function public.pm_github_catalog(op text default 'list', item jsonb default '{}')
returns jsonb language plpgsql security definer set search_path='' as $$
declare r public.pm_github; c jsonb; s text;
begin
 if op='list' then
  return coalesce((select jsonb_agg(live) from public.pm_github where state='live' and live is not null),'[]');
 end if;
 if auth.uid() is null or public.is_admin() is not true then raise insufficient_privilege; end if;
 if op='admin' then return coalesce((select jsonb_agg(to_jsonb(g) order by changed desc) from public.pm_github g),'[]'); end if;
 if op<>'save' or op is null then raise invalid_parameter_value; end if;
 c=item->'content'; s=item->>'state';
 if jsonb_typeof(c) is distinct from 'object' or length(c::text)>80000 or coalesce(trim(c->>'name'),'')='' or coalesce(c->>'repo','') !~ '^https://github[.]com/[a-zA-Z0-9-]+/[a-zA-Z0-9._-]+$' then raise invalid_parameter_value; end if;
 if exists(select 1 from jsonb_each_text(c) x where x.key in ('image','video','download','sample','origin','guide') and x.value<>'' and x.value !~ '^https://[A-Za-z0-9.-]+(/|$)') then raise invalid_parameter_value; end if;
 if item->>'id' is null then
  insert into public.pm_github(slug,content) values(c->>'slug',c) returning * into r;
 else
  select * into r from public.pm_github where id=(item->>'id')::uuid for update;
  if not found or r.rev is distinct from (item->>'rev')::integer then raise serialization_failure; end if;
  if r.slug<>c->>'slug' then raise invalid_parameter_value; end if;
  update public.pm_github set content=c,
   state=case when s='draft' and r.state='live' then 'live' else s end,
   live=case when s='live' then c when s='draft' then r.live else null end,
   rev=r.rev+1,changed=clock_timestamp(),editor=auth.uid(),
   history=jsonb_build_array(to_jsonb(r)-'history')||r.history
   where id=r.id returning * into r;
 end if;
 return to_jsonb(r);
end;
$$;
revoke all on function public.pm_github_catalog(text,jsonb) from public;
grant execute on function public.pm_github_catalog(text,jsonb) to anon,authenticated;
insert into public.pm_github(slug,content) values('srt-whiteboard-animation-ko',$seed${"slug":"srt-whiteboard-animation-ko","name":"손그림 화이트보드 애니메이션","category":"영상 제작","tags":"강의, 일정 관리, SRT","summary":"한국어 자막과 선화 한 장으로 30초 설명 영상을 만듭니다.","body":"일정 검토를 요청하고 지연 작업을 찾은 뒤 근거를 대조하고 보완을 요청하는 과정을 그립니다. 브라우저에서는 예제 영상을 볼 수 있습니다. 영상 저장은 Windows PC에서 진행하세요.","platform":"Windows 10·11 / Python 3.11~3.13","image":"https://raw.githubusercontent.com/NAMWoongchan/srt-whiteboard-animation-ko/v1.0.0/demo/scene-01.png","video":"https://raw.githubusercontent.com/NAMWoongchan/srt-whiteboard-animation-ko/v1.0.0/demo/example.mp4","origin":"https://github.com/geeklee/srt-whiteboard-animation","repo":"https://github.com/NAMWoongchan/srt-whiteboard-animation-ko","base":"696a7243c0e6ffb6827676e539c2ca5ebae2bf6b","license":"MIT","version":"v1.0.0","download":"https://github.com/NAMWoongchan/srt-whiteboard-animation-ko/archive/refs/tags/v1.0.0.zip","sample":"https://raw.githubusercontent.com/NAMWoongchan/srt-whiteboard-animation-ko/v1.0.0/demo/demo.srt","size":"소스 ZIP · 실습 자료 포함","media":"MP4 4.01 MB · SRT 479 B","requirements":"Python 64비트와 Tk, Windows 미디어 기능, 맑은 고딕, Chrome 또는 Edge. 첫 설치 시 인터넷이 필요합니다. 이미지 생성 서비스는 선택 사항으로 요금이 발생할 수 있습니다.","steps":"ZIP을 전부 풀고 시작.cmd를 실행하세요.\n환경 확인 후 처음이면 기본 도구 설치를 누르세요. NumPy와 Pillow가 .venv에 설치됩니다.\n30초 예제 열기와 번호 확인도로 그림 순서를 봅니다.\n미리보기에서 폴더 열기…로 demo를 선택하고 현재 장면 저장을 누릅니다.\n예제 음성을 선택하고 가벼운 영상 960으로 확인한 뒤 영상 저장 1920을 누릅니다.","prompt":"미색 종이에 검은 펜으로 그린 가로 16:9 선화를 만들어 줘. 왼쪽에 일정 검토를 요청하는 관리자, 중앙에 일정표와 돋보기, 오른쪽에 근거를 대조하는 보고서, 아래에 보완 요청을 나타내는 빨간 화살표를 넣어 줘. 글자는 빼고 하단 15%는 비워 줘.","faq":"소리가 없으면 예제 음성 또는 16비트 PCM WAV를 선택하세요. 자동 더빙은 제공하지 않습니다. 그림이 잘리면 미리보기에서 상자를 넓히세요. 한글이 깨지면 SRT를 UTF-8로 저장하세요.","changes":"v1.0.0 · 한국어 편집 화면, Windows 영상 저장, 자막과 녹음 선택 추가","checked":"2027-01-01","rank":10}$seed$);
commit;
