// 엑셀 다운로드 방식 테스트 (2번·3번) — 브라우저 콘솔용
//
// 쓰는 법
//   1) Fiori 런치패드에 로그인된 탭에서 F12 → Console
//   2) 이 파일 내용 전체를 붙여넣고 Enter (함수만 정의됨)
//   3) await listFiles()     → DB 에 있는 파일 목록 (FileUuid·이름·크기) + 2번 GET URL
//      await test2(f)        → 2번 (GET …/Content 바이너리)        f = listFiles() 결과 중 하나
//      await test3(f)        → 3번 (POST 액션 응답의 base64url → 디코딩)
//      await runAll()        → 모든 파일에 2·3번을 번갈아 돌리고 표로 정리
//
// 같은 호스트(런치패드와 같은 도메인)에서 돌려야 로그인 쿠키가 그대로 쓰인다.
// 서비스 바인딩 이름을 다르게 만들었으면 BASE·NS 두 줄만 고친다.

const BASE = '/sap/opu/odata4/sap/zui_exdl_test_o4/srvd/sap/zui_exdl_test/0001/';
const NS   = 'com.sap.gateway.srvd.zui_exdl_test.v0001';

let csrfToken;
async function getCsrf() {
  if (!csrfToken) {
    const r = await fetch(BASE, { headers: { 'X-CSRF-Token': 'Fetch' }, credentials: 'include' });
    csrfToken = r.headers.get('X-CSRF-Token');
  }
  return csrfToken;
}

function saveFile(blob, fileName) {
  const a = document.createElement('a');
  a.href = URL.createObjectURL(blob);
  a.download = fileName;
  a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 10000);
}

const contentUrl = f => `${BASE}ExcelFile(FileUuid=${f.FileUuid})/Content`;

// DB 에 있는 파일 목록 (Content 는 빼고)
async function listFiles() {
  const r = await fetch(`${BASE}ExcelFile?$select=FileUuid,FileName,FileSize&$orderby=FileSize`,
                        { credentials: 'include', headers: { Accept: 'application/json' } });
  if (!r.ok) throw new Error(`목록 실패 ${r.status}: ${await r.text()}`);
  const files = (await r.json()).value;
  console.table(files.map(f => ({ ...f, '2번 GET URL': location.origin + contentUrl(f) })));
  return files;
}

// 2번: GET …/ExcelFile(FileUuid=…)/Content — 바이너리 그대로. CSRF 필요 없음
async function test2(f, download = true) {
  const t0 = performance.now();
  const r  = await fetch(contentUrl(f), { credentials: 'include' });
  if (!r.ok) throw new Error(`GET 실패 ${r.status}: ${await r.text()}`);
  const blob = await r.blob();
  const t1   = performance.now();

  if (download) saveFile(blob, f.FileName);
  return {
    방식: '2번 GET 스트림',
    파일: f.FileName,
    '파일(byte)': f.FileSize,
    '응답(byte)': blob.size,
    '요청(ms)': Math.round(t1 - t0),
    '디코딩(ms)': 0,
    '합계(ms)': Math.round(t1 - t0),
    'Content-Type': r.headers.get('Content-Type'),
    'Content-Disposition': r.headers.get('Content-Disposition')
  };
}

// 3번: POST …/ExcelFile(FileUuid=…)/<NS>.downloadFile — 응답 JSON 의 FileContent(base64url) → 디코딩
async function test3(f, download = true) {
  const token = await getCsrf();
  const t0 = performance.now();
  const r  = await fetch(`${BASE}ExcelFile(FileUuid=${f.FileUuid})/${NS}.downloadFile`, {
    method: 'POST',
    credentials: 'include',
    headers: { 'X-CSRF-Token': token, 'Content-Type': 'application/json', 'Accept': 'application/json' },
    body: '{}'
  });
  if (!r.ok) throw new Error(`POST 실패 ${r.status}: ${await r.text()}`);
  const res = await r.json();
  const t1  = performance.now();

  // OData V4 의 Edm.Binary 는 base64url ('-', '_') → atob 가 읽는 base64 로 바꾼다
  const bin   = atob(res.FileContent.replace(/-/g, '+').replace(/_/g, '/'));
  const bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
  const t2 = performance.now();

  if (download) saveFile(new Blob([bytes], { type: res.MimeType }), res.FileName);
  return {
    방식: '3번 POST 액션',
    파일: f.FileName,
    '파일(byte)': bytes.length,
    '응답(byte)': res.FileContent.length,      // base64 라 파일보다 약 33% 큼
    '요청(ms)': Math.round(t1 - t0),
    '디코딩(ms)': Math.round(t2 - t1),
    '합계(ms)': Math.round(t2 - t0),
    '앞 5글자(UEsDB 정상)': res.FileContent.slice(0, 5)
  };
}

// 모든 파일에 2·3번을 번갈아. 다운로드는 가장 작은 파일만 (파일이 너무 많이 쌓이지 않게)
async function runAll() {
  const files = await listFiles();
  const out = [];
  for (const [i, f] of files.entries()) {
    for (const fn of [test2, test3]) {
      try {
        out.push(await fn(f, i === 0));
      } catch (e) {
        out.push({ 방식: fn.name, 파일: f.FileName, 오류: e.message.slice(0, 200) });
      }
    }
  }
  console.table(out.map(({ 'Content-Disposition': _, ...rest }) => rest));
  return out;
}
