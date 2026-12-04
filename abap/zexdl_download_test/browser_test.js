// 엑셀 다운로드 방식 테스트 (2번·3번) — 브라우저 콘솔용
//
// 쓰는 법
//   1) Fiori 런치패드에 로그인된 탭에서 F12 → Console
//   2) 이 파일 내용 전체를 붙여넣고 Enter (함수만 정의됨)
//   3) await test2(1000)   → 2번 (POST 로 저장 → GET 스트림)
//      await test3(1000)   → 3번 (POST 응답 JSON 의 base64url → 디코딩)
//      await runAll([100, 1000, 10000, 100000])   → 행 수별로 2·3번 번갈아 돌리고 표로 정리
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

async function callAction(name, rows) {
  const r = await fetch(`${BASE}ExcelFile/${NS}.${name}`, {
    method: 'POST',
    credentials: 'include',
    headers: {
      'X-CSRF-Token': await getCsrf(),
      'Content-Type': 'application/json',
      'Accept': 'application/json'
    },
    body: JSON.stringify({ RowCount: rows })
  });
  if (!r.ok) throw new Error(`${name} 실패 ${r.status}: ${await r.text()}`);
  return r.json();
}

function saveFile(blob, fileName) {
  const a = document.createElement('a');
  a.href = URL.createObjectURL(blob);
  a.download = fileName;
  a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 10000);
}

// 2번: prepareExcel(POST) → 키 → …/Content(GET) 바이너리
async function test2(rows = 1000, download = true) {
  await getCsrf();
  const t0  = performance.now();
  const key = await callAction('prepareExcel', rows);
  const t1  = performance.now();

  const url = `${BASE}ExcelFile(FileUuid=${key.FileUuid})/Content`;
  const r   = await fetch(url, { credentials: 'include' });
  if (!r.ok) throw new Error(`GET 실패 ${r.status}: ${await r.text()}`);
  const blob = await r.blob();
  const t2   = performance.now();

  const res = {
    방식: '2번 GET 스트림',
    행수: rows,
    '서버 생성(ms)': key.BuildMs,
    'POST(ms)': Math.round(t1 - t0),
    'GET(ms)': Math.round(t2 - t1),
    '합계(ms)': Math.round(t2 - t0),
    '파일(byte)': blob.size,
    '응답(byte)': blob.size,
    'Content-Type': r.headers.get('Content-Type'),
    'Content-Disposition': r.headers.get('Content-Disposition'),
    'GET URL': location.origin + url
  };
  if (download) saveFile(blob, key.FileName);
  return res;
}

// 3번: exportExcel(POST) 응답 JSON 의 FileContent(base64url) → 디코딩
async function test3(rows = 1000, download = true) {
  await getCsrf();
  const t0 = performance.now();
  const f  = await callAction('exportExcel', rows);
  const t1 = performance.now();

  // OData V4 의 Edm.Binary 는 base64url ('-', '_') → atob 가 읽는 base64 로 바꾼다
  const b64   = f.FileContent.replace(/-/g, '+').replace(/_/g, '/');
  const bin   = atob(b64);
  const bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
  const t2 = performance.now();

  const res = {
    방식: '3번 POST 바이너리',
    행수: rows,
    '서버 생성(ms)': f.BuildMs,
    'POST(ms)': Math.round(t1 - t0),
    '디코딩(ms)': Math.round(t2 - t1),
    '합계(ms)': Math.round(t2 - t0),
    '파일(byte)': bytes.length,
    '응답(byte)': f.FileContent.length,          // base64 라 파일보다 약 33% 큼
    '앞 5글자(UEsDB 정상)': f.FileContent.slice(0, 5)
  };
  if (download) saveFile(new Blob([bytes], { type: f.MimeType }), f.FileName);
  return res;
}

// 행 수별로 2·3번을 번갈아 돌려 표로. 다운로드는 첫 번째 크기만 (파일이 너무 많이 쌓이지 않게)
async function runAll(rowList = [100, 1000, 10000, 100000]) {
  const out = [];
  for (const [i, rows] of rowList.entries()) {
    for (const fn of [test2, test3]) {
      try {
        out.push(await fn(rows, i === 0));
      } catch (e) {
        out.push({ 방식: fn.name, 행수: rows, 오류: e.message.slice(0, 200) });
      }
    }
  }
  console.table(out.map(({ 'GET URL': _, 'Content-Disposition': __, ...rest }) => rest));
  return out;
}
