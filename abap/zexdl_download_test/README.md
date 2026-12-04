# 엑셀 다운로드 방식 테스트 (2번·3번)

웹에서 ABAP 엑셀을 받는 방식 비교용. **테이블 1개 + BO 1개 + static action 2개**로 2·3번을 한 서비스에서 같이 테스트한다.

| 방식 | 흐름 | 액션 |
| --- | --- | --- |
| 2번 임시테이블 → OData GET | POST `prepareExcel` → 엑셀 생성·테이블 저장 → `FileUuid` 반환 → GET `…/ExcelFile(FileUuid=…)/Content` 로 바이너리 | `prepareExcel` |
| 3번 POST Action 바이너리 | POST `exportExcel` → 응답 JSON 의 `FileContent`(base64url) → 웹에서 디코딩 | `exportExcel` |

두 액션은 같은 엑셀(1행 헤더 + N행, 한글 포함)을 만든다. 행 수는 입력 `RowCount` (0 이하 = 1,000 / 최대 200,000).
응답의 `BuildMs`(서버 엑셀 생성 시간)를 웹에서 잰 전체 시간에서 빼면 **순수 전송 시간**이 나온다.

- 환경: S/4HANA Cloud Private Edition, ABAP for Cloud Development
- 엑셀 생성: `XCO_CP_XLSX` (`zcl_cm_excel_drm=>convert_itab_to_excel` 과 같은 방식)

## 파일 = 활성화 순서

| 순서 | 파일 | 오브젝트 |
| --- | --- | --- |
| 1 | `ztexdl_file.tabl.asddls` | 테이블 `ZTEXDL_FILE` (2번 임시 파일) |
| 2 | `za_exdl_param.ddls.asddls` | 추상 엔티티 `ZA_EXDL_Param` — 입력 (행 수) |
| 2 | `za_exdl_filekey.ddls.asddls` | 추상 엔티티 `ZA_EXDL_FileKey` — 2번 결과 (키) |
| 2 | `za_exdl_filebin.ddls.asddls` | 추상 엔티티 `ZA_EXDL_FileBin` — 3번 결과 (바이너리) |
| 3 | `zr_exdl_file.ddls.asddls` | 루트 뷰 `ZR_EXDL_File` (`Content` = LOB 스트림) |
| 4 | `zr_exdl_file.bdef.asbdef` | BDEF (managed, strict 2, draft 없음) |
| 4 | `zbp_r_exdl_file.clas.abap` + `.clas.locals_imp.abap` | 행위 풀 + 로컬 핸들러 |
| 5 | `zui_exdl_test.srvd.srvdsrv` | 서비스 정의 `ZUI_EXDL_TEST` |
| 6 | (ADT에서 생성) | 서비스 바인딩 `ZUI_EXDL_TEST_O4` (OData V4 - UI) |
| — | `browser_test.js` | 브라우저 콘솔 테스트 스크립트 |

## 만드는 순서 (ADT)

1. 테이블 → 추상 엔티티 3개 → 루트 뷰 순서로 만들고 활성화
2. `ZR_EXDL_File` 우클릭 → New Behavior Definition → 소스 붙여넣고 **저장만**
3. `implementation in class zbp_r_exdl_file` 줄에서 Ctrl+1 → 클래스 생성 → Local Types 를 `zbp_r_exdl_file.clas.locals_imp.abap` 내용으로 교체
4. BDEF + 클래스 같이 활성화
5. 서비스 정의 `ZUI_EXDL_TEST` → 우클릭 New Service Binding → 이름 `ZUI_EXDL_TEST_O4`, **OData V4 - UI** → 활성화 → **Publish**
6. 바인딩 화면의 Service URL 확인. 기본은 아래와 같다 (다르면 `browser_test.js` 의 `BASE`·`NS` 고침)
   ```
   BASE = /sap/opu/odata4/sap/zui_exdl_test_o4/srvd/sap/zui_exdl_test/0001/
   NS   = com.sap.gateway.srvd.zui_exdl_test.v0001     ($metadata 의 Schema Namespace)
   ```

## 테스트 1 — 브라우저 콘솔 (실제 웹 동작과 가장 가까움)

Fiori 런치패드에 로그인된 탭 → F12 → Console → `browser_test.js` 전체 붙여넣기 → Enter.

```js
await test2(1000)        // 2번 한 번 (파일 다운로드됨 + 결과 객체)
await test3(1000)        // 3번 한 번
await runAll([100, 1000, 10000, 100000])   // 행 수별 2·3번 비교표
```

2번은 실제 웹에선 GET URL 을 `<a href>` / 새 창으로 열기만 하면 브라우저가 받는다.
결과의 `GET URL` 을 브라우저 주소창에 직접 넣어서도 다운로드되는지 확인한다.

## 테스트 2 — Postman (원시 요청·응답 확인용)

Basic 인증, 쿠키 자동 저장 켠 상태.

| # | 요청 | 헤더 / 바디 | 기대 결과 |
| --- | --- | --- | --- |
| 0 | `GET {BASE}` | `X-CSRF-Token: Fetch` | 응답 헤더 `x-csrf-token` 값 복사 |
| 1 | `POST {BASE}ExcelFile/{NS}.prepareExcel` | `X-CSRF-Token: <토큰>`, `Content-Type: application/json` / `{"RowCount": 1000}` | `{"FileUuid": "…", "FileName": "…", "FileSize": …, "BuildMs": …}` |
| 2 | `GET {BASE}ExcelFile(FileUuid=<위 FileUuid>)/Content` | — | **Send and Download** → xlsx 열림. `Content-Type`·`Content-Disposition` 헤더 확인 |
| 3 | `POST {BASE}ExcelFile/{NS}.exportExcel` | 1번과 같음 | `{"FileName": …, "FileContent": "UEsDB…"}` — xlsx(zip)라 **`UEsDB` 로 시작하면 정상** |

3번 응답을 파일로 저장해 보는 건 Postman 으로는 번거로우니 콘솔의 `test3()` 로.

## 확인할 것

| 항목 | 2번 | 3번 |
| --- | --- | --- |
| 파일이 엑셀에서 정상으로 열림 (한글 데이터 포함) | ☐ | ☐ |
| 파일명 `엑셀다운로드_테스트_N행.xlsx` 한글 안 깨짐 | ☐ (`Content-Disposition` 헤더 — 깨지면 기록) | ☐ (JS 에서 이름 지정이라 보통 문제 없음) |
| `Content-Type` = xlsx MIME | ☐ | — |
| 응답 크기 (3번은 파일 × 약 1.33) | ☐ | ☐ |
| 어느 행 수부터 타임아웃 / 메모리 덤프 (ST22) | ☐ | ☐ |
| 2번: GET URL 을 주소창에 직접 넣어도 다운로드 | ☐ | — |

### 결과 기록

| 행 수 | 파일 크기 | 서버 생성(ms) | 2번 합계(ms) | 3번 합계(ms) | 3번 응답 크기 | 비고 |
| --- | --- | --- | --- | --- | --- | --- |
| 100 | | | | | | |
| 1,000 | | | | | | |
| 10,000 | | | | | | |
| 100,000 | | | | | | |

## 테스트용이라 일부러 뺀 것 (2번을 실제로 쓸 때 필요)

- **권한**: 지금은 `#NOT_REQUIRED` — UUID 만 알면 누구나 GET 가능. 실제로는 DCL 로 `CreatedBy = aspect user`
- **정리**: 임시 테이블에 계속 쌓인다. 다운로드 후 삭제하거나 Application Job 으로 N시간 지난 행 삭제
- **프로젝션(C) 레이어**: 테스트라 R 을 서비스에 바로 노출

테스트가 끝나면 서비스 바인딩 → 서비스 정의 → BDEF·클래스 → 뷰·추상 엔티티 → 테이블 순으로 지우면 된다.
