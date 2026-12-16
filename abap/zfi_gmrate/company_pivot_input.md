# GM rate 관리 · 회사별 가로 화면 (GM rate 탭 + History 탭, 드래프트 없음)

지금 쓰는 **리스트 리포트 앱 그대로** 필터바 아래를 탭 2개로 바꾸고, 탭 안에 회사가 열로 나오는 표를 그린다.
회사 열은 코드마스터에서 읽어 만들기 때문에 회사가 늘면 열도 늘어난다. 프리스타일 앱이 아니다 (필터바·변형 저장·런치패드 타일 그대로).

```
[필터바]  버전 [        ]  주차 [202620] ~ [202650]                                [이동]
[ GM rate | History ]
 GM rate   줄을 누르면 수정                                                         [생성]
 버전        메모리여부    3000     5100    5000
 202650_01   memory        123.00   12.00   1.00      ← 줄 클릭 → 그 줄 수정 창
 202650_01   non_memory    123.00   12.00   1.00

[생성] 창                                    줄 클릭 → 수정 창
 버전 [202651_01]                             버전  202650_01 · memory
 메모리여부   3000  5100  5000                메모리여부  3000     5100    5000
 memory       [   ] [   ] [   ]               memory      [123.00] [12.00] [1.00]
 non_memory   [   ] [   ] [   ]                                          [저장] [취소]
                              [저장] [취소]
```

> 이 문서의 이전 판(버전 하나씩 여는 커스텀 페이지)은 이 판으로 바뀌었다. 커스텀 페이지 route·target·뷰를 이미 만들었으면 지운다.

## 회사코드가 추가되면

**코드마스터(회사 CDS)에 데이터만 넣으면 열이 생긴다. 코드·CDS·BDEF·manifest·어노테이션은 건드리지 않는다.**

```
코드마스터 CDS (서비스에 Company 로 노출)          GM rate 탭 / History 탭 / 생성·수정 창
 3000  ─┐                                          버전 | 메모리여부 | 3000 | 5100 | 5000 | 6000
 5100   ├─ [이동] 때마다 읽음 → 회사 수만큼 열 ──▶                                        ▲ 새 열
 5000   │
 6000  ─┘  ← 새로 추가
```

- 회사코드는 어디에도 고정으로 적혀 있지 않다. 컨트롤러가 [이동]을 누를 때마다 `/Company`를 읽어 열을 다시 맞춘다 (`loadCompanies` → `syncCompanyColumns`). 앱을 다시 열 필요도 없다.
- 생성·수정 창의 입력 칸도 같은 목록으로 만든다. 새 회사는 바로 입력할 수 있다.
- 기존 버전 줄의 새 회사 칸은 빈 칸으로 보인다. 그 줄을 수정·저장하면 그 칸이 만들어진다 (입력 안 하면 0).
- 회사를 코드마스터에서 빼면 열도 빠진다. 데이터는 지워지지 않는다.

## 결정

| 항목 | 결정 |
|---|---|
| BO 구조 | 지금처럼 **한 줄 = 한 건** (버전 · 메모리여부 · 회사코드 · GM rate). 헤더-아이템으로 바꾸지 않는다 |
| 드래프트 | 쓰지 않는다 |
| 화면 | 리스트 리포트의 **custom view 2개** (GM rate / History 탭). 탭 안의 가로 표는 컨트롤러 확장이 만든다 |
| 조회 | 필터바 [이동] → 두 탭 모두 같은 조건으로 다시 읽음. 한 건씩 온 데이터를 (버전, 메모리여부)별 한 줄로 모으고 회사는 열로 |
| 생성 | [생성] → 버전 + memory/non_memory **2줄** × 회사 → 저장하면 2줄(= 2 × 회사 수 건)이 한 번에 생성 |
| 수정 | **줄 클릭** → 그 줄만 수정 창 → 바뀐 칸만 저장 |
| 빈 칸 | **0으로 저장**. 그래서 모든 줄이 모든 회사를 가진다 (나중에 추가된 회사도 그 줄을 한 번 저장하면 0으로 생김) |
| 저장 | 바뀐 칸만 **$batch 한 번**. 같은 change set이라 하나라도 실패하면 전부 반영 안 됨 |
| History | 같은 필터로 history 엔터티를 읽어 같은 모양(버전 · 메모리여부 · 변경일시 · 변경자 × 회사)으로. 읽기만 |
| 열 순서 | 코드마스터 순서. 예시처럼 3000, 5100, 5000 순이면 코드마스터의 표시 순서 칸을 `COMPANY_ORDER`에 넣는다 |

왜 custom view인가: FE 표준 표는 열이 어노테이션으로 고정이라 데이터(코드마스터)에 따라 열을 늘릴 수 없다. custom view는 탭 자리에 내 화면 조각을 넣는 FE 확장점이라 필터바·탭은 FE가 그리고, 표만 코드로 그린다.

## 이름 (예시 → 실제 이름으로 바꿀 곳)

| 예시 | 뜻 | 바꿀 곳 |
|---|---|---|
| `ZR_FI_GmRate` / `ZC_FI_GmRate` / `ztfi_gmrate` | GM rate BO 루트 / 프로젝션 / 테이블 | [`gmrate_backend.md`](gmrate_backend.md) 9번 |
| `/GmRate` | GM rate 엔터티 셋 (리스트 리포트 `contextPath`) | `gmRateConfig.ts` `GM_RATE_SET` |
| `/GmRateHistory`, `ztfi_gmrate_h` | history 엔터티 셋 / 테이블 | `gmRateConfig.ts` `HISTORY_SET`, 백엔드 서비스 정의 |
| `/Company`, `CompanyName` | 코드마스터 회사 엔터티 셋 / 법인명 | 서비스 정의, `gmRateConfig.ts` `COMPANY_SET`·`F.companyName` |
| `Version`, `MemoryFlag`, `CompanyCode`, `GmRate`, `ChangedAt`, `ChangedBy` | 필드 이름 | `gmRateConfig.ts` `F` |
| `M` / `N` | 메모리여부 값 (memory / non_memory) | `gmRateConfig.ts` `MEMORY_ROWS` |
| `<앱 ID>` | 앱 ID (예: `zfi.gmrate`) | manifest, 컨트롤러 `@namespace` |
| `GmRateList` | 리스트 리포트 target id | manifest |

주차 `Week`는 백엔드 determination `setWeek`가 버전 앞 6자리로 채운다. 그래서 앱의 `EXTRA_CREATE_FIELDS`는 비워 둔다. 테이블에 필수 칸이 더 있으면 같은 방식(determination)으로 채운다.

## 바꿀 것

| 순서 | 대상 | 작업 |
|---|---|---|
| 1~3 | 백엔드 (테이블, CDS, BDEF, 행동 구현 클래스, 서비스) | [`gmrate_backend.md`](gmrate_backend.md) |
| 4~6 | 앱 (manifest, fragment, TypeScript) | [`gmrate_app_typescript.md`](gmrate_app_typescript.md) |

---

## 1~3. 백엔드 (테이블 · CDS · BDEF · 서비스)

**[`gmrate_backend.md`](gmrate_backend.md)로 옮겼다.** 드래프트 빼는 법, 소스 전부, 활성화 순서, 화면 없이 확인하는 클래스, 문제 해결까지 거기 있다.

| 객체 | 내용 |
|---|---|
| `ztfi_gmrate_h`, `ZR_FI_GmRateHist` | 변경 이력 테이블 · CDS (History 탭) |
| `ZI_FI_GmRateCompany` | 열이 될 회사 (코드마스터에서 회사만) |
| `ZR_FI_GmRate`, `ZC_FI_GmRate` + MDE | BO 루트 · 프로젝션 (법인명, 필터바) |
| BDEF R · C | 드래프트 없음, 키 잠금, `setWeek`, `checkValues`, `with additional save` |
| `zbp_r_fi_gmrate` | 권한, 주차 채우기, 검증, 이력 쓰기 (`save_modified`) |
| `ZUI_FI_GMRATE` / `_O4` | `GmRate`, `GmRateHistory`, `Company` 노출, OData V4 UI |
| `zcl_fi_gmrate_check` | 화면 없이 생성 · 수정 · 이력 · 검증 확인 |

---

## 4~6. 앱 (manifest · fragment · TypeScript 컨트롤러)

**[`gmrate_app_typescript.md`](gmrate_app_typescript.md)로 옮겼다.** Fiori generator(List Report Page, TypeScript) 설정부터 파일 구성, manifest, 코드 전부, 실행·배포, 문제 해결까지 거기 있다.

| 파일 | 내용 |
|---|---|
| `manifest.json` | `sap.ui.table` 라이브러리, 탭 2개(`views`), 컨트롤러 확장 등록 |
| `ext/lib/gmRateConfig.ts` | 엔터티 셋·필드 이름 등 시스템에 맞출 곳 |
| `ext/lib/gmRatePivot.ts` | 한 건씩 온 데이터를 줄로 모으기, 정렬, 입력 검사 |
| `ext/controller/ListExt.controller.ts` | 표, 생성·수정 창, 저장 |
| `ext/controller/ControllerExtension.d.ts` | `getView()` 타입 한 줄 |
| `ext/fragment/GmRateMain.fragment.xml`, `GmRateHistory.fragment.xml` | 탭 자리 |

---

## 적용 후 확인

**FE 목 서버(SAPUI5 1.120.53)에서는** 앱 열기 · 주차 필터 · 탭 전환 · 수정(PATCH) · 생성(POST) · 중복 생성 막기까지 됐다 (자세한 건 [`gmrate_app_typescript.md`](gmrate_app_typescript.md) '검증한 것'). **실제 시스템에서는 아직 안 돌려 봤다.** 아래가 되는지 본다.

- [ ] [이동]을 누르면 `onViewNeedsRefresh`가 불린다 (목 서버에서는 됨). 안 되면 그 안에 `console.log(parameters)`를 넣어 `filterConditions`가 들어오는지 본다.
- [ ] 두 탭에 툴바·표가 나온다. 안 나오면 fragment의 `app:gmRateView` 값과 `xmlns:app` 줄을 본다.
- [ ] 주차 From~To 조건이 두 탭에 같이 걸린다 (Network 탭 요청의 `$filter`).
- [ ] 저장할 때 `$batch` 요청이 **한 번** 나가고 그 안에 PATCH/POST가 들어 있다.
- [ ] 한 칸을 서버에서 막히게 해서(예: 검증 실패) 저장 → 다른 칸도 반영되지 않는다. 반영된다면 change set이 나뉜 것이니 알려 준다.

## 테스트

| # | 할 일 | 기대 결과 |
|---|---|---|
| 1 | 앱 열기 / [이동] | GM rate 탭: (버전, 메모리여부) 줄 × 코드마스터 회사 열. 열 순서 = 코드마스터 순서 |
| 2 | History 탭 | 같은 조건, 줄마다 변경일시·변경자, 바뀐 칸만 값 |
| 3 | [생성] → 새 버전, 몇 칸만 입력 → 저장 | memory·non_memory 2줄 생성, 빈 칸 0. `$batch` 한 번에 POST 2 × 회사 수 |
| 4 | [생성] → 이미 있는 버전 | "이미 있습니다", 저장 안 됨 |
| 5 | [생성] → 버전 `2026` | 형식 오류 |
| 6 | 줄 클릭 → 2칸 수정 → 저장 | PATCH 2건, 목록 반영, History에 변경일시가 같은 줄 하나 (그 2칸만 값) |
| 7 | 수정 창에 `abc`, `1.234` | 칸 위치와 함께 오류, 저장 안 됨 |
| 8 | 한 칸만 서버 오류가 나게 하고 저장 | 전부 반영 안 됨, 창과 입력값 그대로 |
| 9 | 다른 사람이 같은 줄을 먼저 고친 뒤 저장 | `etag master`가 있으면 저장 실패, 없으면 덮어씀 |
| 10 | 앱을 연 채로 코드마스터에 회사 추가 → [이동] | 두 탭에 새 열 (값은 빈 칸). [생성]·수정 창에도 새 회사 칸. 그 줄을 수정·저장하면 새 회사 칸이 생김 |
| 11 | 코드마스터에서 회사 하나 빼기 → [이동] | 그 열이 빠짐. GM rate 데이터는 그대로 |

## 참고

- **삭제**는 넣지 않았다. 필요하면 수정 창에 [삭제]를 두고 그 줄(버전·메모리여부)의 건을 모두 `context.delete(GROUP)`로 쌓아 같은 방식으로 보낸다.
- **엑셀 내려받기**는 가로 표 툴바에 버튼을 두고 `pivot>/main` 데이터를 `sap/ui/export/Spreadsheet`로 내보내면 된다 (CMSM 앱 `MainListExt`와 같은 방식).
- 주차 From~To 필터는 [`week_from_to_filter.md`](week_from_to_filter.md) (FE 커스텀 필터, manifest 키 `Week`).
