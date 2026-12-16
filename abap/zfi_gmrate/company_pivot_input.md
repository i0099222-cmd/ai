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
| `ZR_FI_GmRate` / `ZC_FI_GmRate` / `ztfi_gmrate` | GM rate BO 루트 / 프로젝션 / 테이블 | BDEF |
| `/GmRate` | GM rate 엔터티 셋 (리스트 리포트 `contextPath`) | 컨트롤러 `GM_RATE_SET` |
| `/GmRateHistory`, `ztfi_gmrate_h` | history 엔터티 셋 / 테이블 | 컨트롤러 `HISTORY_SET`, 2번 |
| `/Company`, `CompanyName` | 코드마스터 회사 엔터티 셋 / 법인명 | 서비스 정의, 컨트롤러 `COMPANY_SET`·`F.companyName` |
| `Version`, `MemoryFlag`, `CompanyCode`, `GmRate`, `ChangedAt`, `ChangedBy` | 필드 이름 | 컨트롤러 `F` |
| `M` / `N` | 메모리여부 값 (memory / non_memory) | 컨트롤러 `MEMORY_ROWS` |
| `<앱 ID>` | 앱 ID (예: `zfi.gmrate`) | manifest, 컨트롤러 |
| `GmRateList` | 리스트 리포트 target id | manifest |

테이블에 버전·메모리여부·회사·GM rate 말고 **필수 칸이 더 있으면**(예: 주차 `Week`) 컨트롤러의 `extraCreateFields`에 넣는다 (예: `Week: version.slice(0, 6)`). 아니면 BO에 determination을 둔다.

## 바꿀 것

| 순서 | 대상 | 작업 |
|---|---|---|
| 1 | BDEF (R, C), 행동 구현 클래스 | 드래프트 제거, 키 필드 수정 잠금, history 쓰기(additional save) |
| 2 | history 테이블·CDS | 새로 (as-is에 history 테이블이 있으면 그걸 쓴다) |
| 3 | 서비스 정의 / 바인딩 | 회사·history 엔터티 노출, 다시 게시 |
| 4 | `manifest.json` | `views`(custom view 2개), `sap.ui.table` 라이브러리, 컨트롤러 확장 등록 |
| 5 | `webapp/ext/fragment/GmRateMain.fragment.xml`, `GmRateHistory.fragment.xml` | 새로 (빈 자리만) |
| 6 | `webapp/ext/controller/ListExt.controller.ts` | 새로 (표·생성·수정·저장 전부) |

---

## 1. BDEF

### 1-1. R (`ZR_FI_GmRate`)

지울 것: `with draft;`, `draft table …`, `total etag …`, `draft action Edit / Activate / Discard / Resume`, `draft determine action Prepare`.
바꿀 것: 맨 윗줄에 `with additional save` (history를 이 앱이 쓰지 않으면 빼도 된다), 필드 잠금 두 줄.

```
managed with additional save implementation in class zbp_r_fi_gmrate unique;
strict ( 2 );

define behavior for ZR_FI_GmRate alias GmRate
persistent table ztfi_gmrate
lock master
authorization master ( instance )     // 지금 설정 그대로
etag master LocalLastChangedAt        // 변경 시각 칸이 있을 때만. 없으면 이 줄을 뺀다
{
  create;
  update;
  delete;

  field ( mandatory : create ) Version, MemoryFlag, CompanyCode;
  field ( readonly : update )  Version, MemoryFlag, CompanyCode;   // 만든 뒤엔 GM rate 만 고친다

  mapping for ztfi_gmrate corresponding
  {
    // 지금 매핑 그대로
  }
}
```

### 1-2. C (`ZC_FI_GmRate`)

지울 것: `use draft;`, `use action Edit / Activate / Discard / Resume / Prepare;`. `use create; use update; use delete;`는 남긴다.

### 1-3. history 쓰기 (`zbp_r_fi_gmrate` 로컬 타입)

한 번 저장에서 바뀐 칸은 **같은 변경일시**로 남긴다. 그래야 History 탭에서 한 줄로 묶인다.

```abap
CLASS lsc_zr_fi_gmrate DEFINITION INHERITING FROM cl_abap_behavior_saver.
  PROTECTED SECTION.
    METHODS save_modified REDEFINITION.
ENDCLASS.

CLASS lsc_zr_fi_gmrate IMPLEMENTATION.
  METHOD save_modified.
    DATA history TYPE STANDARD TABLE OF ztfi_gmrate_h WITH EMPTY KEY.
    DATA now     TYPE abp_lastchange_tstmpl.

    GET TIME STAMP FIELD now.
    DATA(user) = cl_abap_context_info=>get_user_technical_name( ).

    " 새로 만든 칸
    LOOP AT create-gmrate INTO DATA(created).
      APPEND VALUE #( version      = created-Version
                      memory_flag  = created-MemoryFlag
                      company_code = created-CompanyCode
                      changed_at   = now
                      changed_by   = user
                      gm_rate      = created-GmRate ) TO history.
    ENDLOOP.

    " GM rate 를 고친 칸
    LOOP AT update-gmrate INTO DATA(updated) WHERE %control-GmRate = if_abap_behv=>mk-on.
      APPEND VALUE #( version      = updated-Version
                      memory_flag  = updated-MemoryFlag
                      company_code = updated-CompanyCode
                      changed_at   = now
                      changed_by   = user
                      gm_rate      = updated-GmRate ) TO history.
    ENDLOOP.

    IF history IS NOT INITIAL.
      INSERT ztfi_gmrate_h FROM TABLE @history.
    ENDIF.
  ENDMETHOD.
ENDCLASS.
```

- 삭제도 남기려면 `delete-gmrate`를 같은 방식으로 돌고, 구분 칸(예: `change_type = 'D'`)을 테이블에 추가한다.
- 1번을 활성화한 뒤 드래프트 테이블은 쓰는 곳이 없으면 삭제한다.

## 2. history 테이블 · CDS

as-is에 history 테이블이 있으면 테이블은 건너뛰고 그 테이블로 CDS만 만든다. 컨트롤러는 `HISTORY_LINE` 필드 값이 같은 칸끼리 한 줄로 묶는다.

```
@EndUserText.label : 'GM rate 변경 이력'
@AbapCatalog.enhancement.category : #NOT_EXTENSIBLE
@AbapCatalog.tableCategory : #TRANSPARENT
@AbapCatalog.deliveryClass : #A
@AbapCatalog.dataMaintenance : #RESTRICTED
define table ztfi_gmrate_h {
  key client       : abap.clnt not null;
  key version      : <ztfi_gmrate 의 version 과 같은 타입> not null;
  key memory_flag  : <ztfi_gmrate 의 memory_flag 와 같은 타입> not null;
  key company_code : <ztfi_gmrate 의 company_code 와 같은 타입> not null;
  key changed_at   : abp_lastchange_tstmpl not null;
  changed_by       : abp_lastchange_user;
  gm_rate          : <ztfi_gmrate 의 gm_rate 와 같은 타입>;
}
```

```
@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'GM rate 변경 이력'
define view entity ZR_FI_GmRateHist
  as select from ztfi_gmrate_h
{
  key version                    as Version,
  key memory_flag                as MemoryFlag,
  key company_code               as CompanyCode,
  key changed_at                 as ChangedAt,
      changed_by                 as ChangedBy,
      gm_rate                    as GmRate,
      substring( version, 1, 6 ) as Week      // 필터바 주차 조건이 History 탭에도 걸리게
}
```

**필터바에 있는 필드는 history 엔터티에도 같은 이름으로 있어야 한다.** History 탭도 필터바 조건으로 읽기 때문이다. 없는 필드로 조건을 걸면 History 탭에 '읽지 못했습니다'가 뜬다.

## 3. 서비스 정의

```
  expose ZI_FI_GmRateCompany as Company;         // 열이 될 회사 (아래 CDS, 회사코드·법인명)
  expose ZR_FI_GmRateHist    as GmRateHistory;
```

서비스 바인딩을 다시 게시한다.

`Company`로 노출하는 CDS가 **열이 될 회사만** 돌려줘야 한다. 코드마스터가 여러 코드 그룹을 한 테이블에 담고 있거나 사용 여부 칸이 있으면, 회사 그룹·사용 중인 것만 고르는 CDS를 하나 만들어 그걸 노출한다.

```
define view entity ZI_FI_GmRateCompany
  as select from <코드마스터 테이블 또는 CDS>
{
  key <회사코드 칸> as CompanyCode,
      <법인명 칸>   as CompanyName,
      <표시 순서 칸> as SortOrder        // 있으면. 컨트롤러 COMPANY_ORDER = "SortOrder"
}
where <코드그룹 칸> = '<회사 그룹>'      // 코드 그룹이 섞여 있을 때
  and <사용여부 칸> = 'X'                // 사용 여부 칸이 있을 때
```

---

## 4. manifest.json

### 4-1. 라이브러리

```json
"sap.ui5": {
  "dependencies": {
    "libs": {
      "sap.ui.table": {}
    }
  }
}
```

### 4-2. 리스트 리포트 target: 탭 2개

지금 target의 `options.settings`에 `views`를 넣는다 (다른 설정은 그대로).

```json
"GmRateList": {
  "type": "Component",
  "id": "GmRateList",
  "name": "sap.fe.templates.ListReport",
  "options": {
    "settings": {
      "contextPath": "/GmRate",
      "variantManagement": "Page",
      "initialLoad": "Enabled",
      "views": {
        "paths": [
          { "key": "main",    "label": "GM rate", "template": "<앱 ID>.ext.fragment.GmRateMain" },
          { "key": "history", "label": "History", "template": "<앱 ID>.ext.fragment.GmRateHistory" }
        ],
        "showCounts": false
      }
    }
  }
}
```

- 세로 목록(지금 표)도 남기려면 `SelectionPresentationVariant` 어노테이션을 하나 만들고 `{ "key": "flat", "annotationPath": "com.sap.vocabularies.UI.v1.SelectionPresentationVariant#Flat" }`를 세 번째 탭으로 넣는다.
- 주차 From~To 필터(`week_from_to_filter.md`)의 `controlConfiguration`은 그대로 둔다. 두 탭 모두에 걸린다.

### 4-3. 컨트롤러 확장 등록

`sap.ui5.extends.extensions`:

```json
"sap.ui.controllerExtensions": {
  "sap.fe.templates.ListReport.ListReportController#<앱 ID>::GmRateList": {
    "controllerName": "<앱 ID>.ext.controller.ListExt"
  }
}
```

---

## 5. 탭 자리 (fragment 2개)

내용은 컨트롤러가 채운다. 컨트롤러는 `app:gmRateView` 값으로 자리를 찾는다.

`webapp/ext/fragment/GmRateMain.fragment.xml`

```xml
<!-- GM rate 탭 자리. 툴바·표는 ListExt 가 채운다 / manifest template: "<앱 ID>.ext.fragment.GmRateMain" -->
<core:FragmentDefinition xmlns:core="sap.ui.core" xmlns="sap.m"
    xmlns:app="http://schemas.sap.com/sapui5/extension/sap.ui.core.CustomData/1">
  <VBox app:gmRateView="main" width="100%" />
</core:FragmentDefinition>
```

`webapp/ext/fragment/GmRateHistory.fragment.xml`

```xml
<!-- History 탭 자리. 툴바·표는 ListExt 가 채운다 / manifest template: "<앱 ID>.ext.fragment.GmRateHistory" -->
<core:FragmentDefinition xmlns:core="sap.ui.core" xmlns="sap.m"
    xmlns:app="http://schemas.sap.com/sapui5/extension/sap.ui.core.CustomData/1">
  <VBox app:gmRateView="history" width="100%" />
</core:FragmentDefinition>
```

---

## 6. 컨트롤러 확장 `webapp/ext/controller/ListExt.controller.ts`

```ts
import ControllerExtension from "sap/ui/core/mvc/ControllerExtension";
import ExtensionAPI from "sap/fe/templates/ListReport/ExtensionAPI";
import Button from "sap/m/Button";
import Dialog from "sap/m/Dialog";
import HBox from "sap/m/HBox";
import Input from "sap/m/Input";
import Label from "sap/m/Label";
import { ButtonType, FlexAlignItems } from "sap/m/library";
import MessageBox from "sap/m/MessageBox";
import MessageToast from "sap/m/MessageToast";
import Text from "sap/m/Text";
import Title from "sap/m/Title";
import Toolbar from "sap/m/Toolbar";
import ToolbarSpacer from "sap/m/ToolbarSpacer";
import VBox from "sap/m/VBox";
import ManagedObject from "sap/ui/base/ManagedObject";
import { HorizontalAlign, TextAlign } from "sap/ui/core/library";
import Messaging from "sap/ui/core/Messaging";
import DateFormat from "sap/ui/core/format/DateFormat";
import Filter from "sap/ui/model/Filter";
import FilterOperator from "sap/ui/model/FilterOperator";
import Sorter from "sap/ui/model/Sorter";
import JSONModel from "sap/ui/model/json/JSONModel";
import ODataListBinding from "sap/ui/model/odata/v4/ODataListBinding";
import ODataModel from "sap/ui/model/odata/v4/ODataModel";
import Column from "sap/ui/table/Column";
import Table from "sap/ui/table/Table";
import { SelectionMode } from "sap/ui/table/library";

/*
  GM rate 리스트 리포트 컨트롤러 확장 (드래프트 없음)
  - 탭 2개(custom view): GM rate / History. 탭 자리(VBox app:gmRateView)에 툴바·표를 만든다
  - 표: 한 건씩 온 데이터를 한 줄로 모은다. 줄 = (버전, 메모리여부) [History 는 + 변경일시, 변경자], 열 = 코드마스터 회사
  - 필터바 [이동] → onViewNeedsRefresh → 코드마스터 다시 읽어 회사 열 맞춤 → 두 탭 모두 같은 조건으로 다시 읽기
  - [생성] → 버전 + 메모리여부 2줄 창 / 줄 클릭 → 그 줄 수정 창
  - 저장: 바뀐 칸만 묶음(GROUP)에 쌓고 submitBatch 한 번 → 같은 change set 이라 하나라도 실패하면 전부 반영 안 됨
      있던 칸 = setProperty(PATCH) / 없던 칸 = create(POST) / 빈 칸 = 0
*/

// ── 시스템 이름에 맞출 곳 ──────────────────────────────
const GM_RATE_SET = "/GmRate";               // GM rate 엔터티 셋 (리스트 리포트 contextPath)
const HISTORY_SET = "/GmRateHistory";        // history 엔터티 셋
const COMPANY_SET = "/Company";              // 코드마스터 회사 엔터티 셋
const F = {
	version: "Version",
	memory: "MemoryFlag",
	company: "CompanyCode",
	rate: "GmRate",
	companyName: "CompanyName",
	changedAt: "ChangedAt",
	changedBy: "ChangedBy"
};
const COMPANY_ORDER = "";                    // 코드마스터의 표시 순서 칸 이름 (예: "SortOrder"). 비우면 회사코드 순
const MEMORY_ROWS = [                        // 메모리여부 값 · 화면 글자 · 줄 순서
	{ key: "M", text: "memory" },
	{ key: "N", text: "non_memory" }
];
const VERSION_FORMAT: RegExp | undefined = /^\d{6}_\d{2}$/;   // 예: 202650_01. 검사하지 않으려면 undefined
const RATE = /^-?\d{1,3}(\.\d{1,2})?$/;      // GM rate 형식 (-999.99 ~ 999.99). 테이블 타입에 맞춘다
const extraCreateFields = (version: string): Record<string, string> => ({
	// 생성할 때 같이 넣어야 하는 필수 칸. 예: Week: version.slice(0, 6)
});
// ───────────────────────────────────────────────────────

type Kind = "main" | "history";
type Mode = "create" | "edit";
type Company = { code: string; name: string };
type Line = Record<string, string>;          // 화면 한 줄: Version, MemoryFlag, memoryText, (ChangedAt …), c3000, c5100 …

const GROUP = "gmRateSave";                  // 저장 버튼까지 변경을 모아 두는 묶음
const FIXED_COLUMNS: Record<Kind, number> = { main: 2, history: 4 };   // 회사 열 앞의 고정 열 수 (버전, 메모리여부 [, 변경일시, 변경자])
const MAIN_LINE = [F.version, F.memory];                              // GM rate 탭: 이 값이 같으면 한 줄
const HISTORY_LINE = [F.version, F.memory, F.changedAt, F.changedBy]; // History 탭: 같은 저장 = 같은 변경일시 → 한 줄

const cellProp = (company: string): string => `c${company}`;
const memoryText = (key: string): string => MEMORY_ROWS.find((m) => m.key === key)?.text ?? key;
const memoryOrder = (key: string): number => {
	const index = MEMORY_ROWS.findIndex((m) => m.key === key);
	return index < 0 ? MEMORY_ROWS.length : index;
};
const timeFormat = DateFormat.getDateTimeInstance({ pattern: "yyyy-MM-dd HH:mm:ss" });
const noop = (): void => undefined;

// 한 건씩 온 데이터 → lineFields 값이 같은 것끼리 한 줄, 회사는 열(c<회사코드>)
function toLines(records: Record<string, unknown>[], lineFields: string[]): Line[] {
	const lines = new Map<string, Line>();
	for (const record of records) {
		const values = lineFields.map((f) => String(record[f] ?? ""));
		const key = values.join("|");
		let line = lines.get(key);
		if (!line) {
			const created: Line = { memoryText: memoryText(String(record[F.memory] ?? "")) };
			lineFields.forEach((f, i) => {
				created[f] = values[i];
			});
			lines.set(key, created);
			line = created;
		}
		line[cellProp(String(record[F.company]))] = String(record[F.rate] ?? "");
	}
	return [...lines.values()];
}

function textColumn(label: string, property: string, width: string): Column {
	return new Column({
		width,
		label: new Label({ text: label }),
		template: new Text({ text: `{pivot>${property}}`, wrapping: false })
	});
}

function serverErrors(): string[] {
	return (Messaging.getMessageModel().getData() as { type: string; message: string }[])
		.filter((m) => m.type === "Error")
		.map((m) => m.message);
}

/**
 * @namespace <앱 ID>.ext.controller
 * @controller
 */
export default class ListExt extends ControllerExtension<ExtensionAPI> {
	private companies!: Company[];              // 마지막으로 읽은 코드마스터 회사 = 지금 열
	private grids!: Partial<Record<Kind, Table>>;
	private filters?: Filter[];                // 마지막 [이동] 의 필터바 조건

	static overrides = {
		onInit(this: ListExt) {
			this.companies = [];
			this.grids = {};
			this.base.getView()!.setModel(new JSONModel({ main: [], history: [] }), "pivot");
		},

		// custom view 를 다시 그려야 할 때 FE 가 부른다 ([이동], 탭 바꿈)
		onViewNeedsRefresh(this: ListExt, parameters: { filterConditions: Record<string, unknown[]> }) {
			const info = this.base.getExtensionAPI()
				.createFiltersFromFilterConditions(parameters.filterConditions) as { filters?: Filter[] };
			this.filters = info.filters ?? [];
			void this.reload();
		}
	};

	private odata(): ODataModel {
		return this.base.getView()!.getModel() as ODataModel;
	}

	private pivotModel(): JSONModel {
		return this.base.getView()!.getModel("pivot") as JSONModel;
	}

	// 엔터티 셋을 끝까지 읽어 일반 객체로 (바인딩은 읽고 바로 버린다)
	private async readAll(path: string, filters: Filter[], select: string[], sorters: Sorter[] = []): Promise<Record<string, unknown>[]> {
		const binding = this.odata().bindList(path, undefined, sorters, filters, { $select: select.join(",") }) as ODataListBinding;
		try {
			const contexts = await binding.requestContexts(0, Infinity);
			return contexts.map((c) => c.getObject() as Record<string, unknown>);
		} finally {
			binding.destroy();
		}
	}

	// 코드마스터 회사 → 열. [이동]마다 다시 읽는다 (회사가 늘면 앱을 다시 열지 않아도 열이 늘어남)
	private async loadCompanies(): Promise<void> {
		const select = [F.company, F.companyName, ...(COMPANY_ORDER ? [COMPANY_ORDER] : [])];
		const records = await this.readAll(COMPANY_SET, [], select, [new Sorter(COMPANY_ORDER || F.company)]);
		this.companies = records.map((r) => ({ code: String(r[F.company]), name: String(r[F.companyName] ?? "") }));
	}

	// 표의 회사 열을 지금 회사 목록에 맞춘다. 목록이 그대로면 아무것도 안 함
	private syncCompanyColumns(table: Table, kind: Kind): void {
		const key = this.companies.map((c) => c.code).join(",");
		if (table.data("companies") === key) {
			return;
		}
		table.getColumns().slice(FIXED_COLUMNS[kind]).forEach((column) => column.destroy());
		for (const company of this.companies) {
			table.addColumn(new Column({
				width: "7rem",
				hAlign: HorizontalAlign.End,
				label: new Label({ text: company.code, tooltip: company.name }),
				template: new Text({ text: `{pivot>${cellProp(company.code)}}`, wrapping: false })
			}));
		}
		table.data("companies", key);
	}

	// 두 탭 다시 읽기 (마지막 필터바 조건). 코드마스터부터 읽어 열을 맞춘다
	private async reload(): Promise<void> {
		try {
			await this.loadCompanies();
		} catch (error) {
			MessageBox.error(`코드마스터 회사를 읽지 못했습니다.\n${(error as Error).message}`);
			return;
		}
		const filters = this.filters ?? [];
		await Promise.all([
			this.loadGrid("main", GM_RATE_SET, MAIN_LINE, filters),
			this.loadGrid("history", HISTORY_SET, HISTORY_LINE, filters)
		]);
	}

	private async loadGrid(kind: Kind, path: string, lineFields: string[], filters: Filter[]): Promise<void> {
		const table = this.grid(kind);
		if (!table) {
			return; // 그 탭이 manifest 에 없음
		}
		this.syncCompanyColumns(table, kind);
		table.setBusy(true);
		try {
			const records = await this.readAll(path, filters, [...lineFields, F.company, F.rate]);
			const lines = toLines(records, lineFields).sort((a, b) =>
				(b[F.changedAt] ?? "").localeCompare(a[F.changedAt] ?? "") ||
				b[F.version].localeCompare(a[F.version]) ||
				memoryOrder(a[F.memory]) - memoryOrder(b[F.memory]));
			for (const line of lines) {
				const raw = line[F.changedAt];
				if (raw) {
					const time = new Date(raw.replace(/(\.\d{3})\d+/, "$1"));
					line.changedAtText = isNaN(time.getTime()) ? raw : timeFormat.format(time);
				}
			}
			table.setNoData("데이터가 없습니다.");
			this.pivotModel().setProperty(`/${kind}`, lines);
		} catch (error) {
			this.pivotModel().setProperty(`/${kind}`, []);
			table.setNoData(`읽지 못했습니다: ${(error as Error).message}`);
		} finally {
			table.setBusy(false);
		}
	}

	// 탭 자리(VBox app:gmRateView="main|history")를 찾아 툴바·표를 한 번만 만든다
	private grid(kind: Kind): Table | undefined {
		if (this.grids[kind]) {
			return this.grids[kind];
		}
		const host = this.base.getView()!.findAggregatedObjects(
			true,
			(o: ManagedObject) => o.isA("sap.m.VBox") && (o as VBox).data("gmRateView") === kind
		)[0] as VBox | undefined;
		if (!host) {
			return undefined;
		}

		const table = new Table({
			rows: `{pivot>/${kind}}`,
			selectionMode: SelectionMode.None,
			visibleRowCount: 15,
			fixedColumnCount: FIXED_COLUMNS[kind],
			noData: "[이동]을 누르면 조회합니다."
		});
		table.addColumn(textColumn("버전", F.version, "9rem"));
		table.addColumn(textColumn("메모리여부", "memoryText", "8rem"));
		if (kind === "history") {
			table.addColumn(textColumn("변경일시", "changedAtText", "11rem"));
			table.addColumn(textColumn("변경자", F.changedBy, "8rem"));
		}
		// 회사 열은 syncCompanyColumns 가 붙인다

		const toolbar = new Toolbar({ content: [new Title({ text: kind === "main" ? "GM rate" : "History" })] });
		if (kind === "main") {
			toolbar.addContent(new Text({ text: "줄을 누르면 수정" }));
			toolbar.addContent(new ToolbarSpacer());
			toolbar.addContent(new Button({
				text: "생성",
				press: () => this.openDialog("create", "", MEMORY_ROWS.map((m) => ({ [F.memory]: m.key, memoryText: m.text })))
			}));
			table.attachCellClick((event) => {
				const line = event.getParameter("rowBindingContext")?.getObject() as Line | undefined;
				if (line) {
					this.openDialog("edit", line[F.version], [{ ...line }]);
				}
			});
		}

		host.addItem(toolbar);
		host.addItem(table);
		this.grids[kind] = table;
		return table;
	}

	// 생성: 빈 버전 + 메모리여부 줄 전부 / 수정: 누른 줄 하나
	private openDialog(mode: Mode, version: string, lines: Line[]): void {
		const model = new JSONModel({ version, lines });

		const grid = new Table({
			rows: "{dlg>/lines}",
			selectionMode: SelectionMode.None,
			visibleRowCount: lines.length,
			fixedColumnCount: 1
		});
		grid.addColumn(new Column({
			width: "8rem",
			label: new Label({ text: "메모리여부" }),
			template: new Text({ text: "{dlg>memoryText}" })
		}));
		for (const company of this.companies) {
			grid.addColumn(new Column({
				width: "7rem",
				hAlign: HorizontalAlign.End,
				label: new Label({ text: company.code, tooltip: company.name }),
				template: new Input({ value: `{dlg>${cellProp(company.code)}}`, textAlign: TextAlign.End, placeholder: "0" })
			}));
		}

		const dialog: Dialog = new Dialog({
			title: mode === "create" ? "GM rate 생성" : "GM rate 수정",
			contentWidth: "90%",
			resizable: true,
			draggable: true,
			content: [
				new HBox({
					alignItems: FlexAlignItems.Center,
					items: [
						new Label({ text: "버전", required: mode === "create", width: "4rem" }),
						mode === "create"
							? new Input({ value: "{dlg>/version}", width: "12rem", placeholder: "예: 202650_01" })
							: new Text({ text: `${version} · ${lines[0].memoryText}` })
					]
				}).addStyleClass("sapUiSmallMargin"),
				grid
			],
			beginButton: new Button({
				text: "저장",
				type: ButtonType.Emphasized,
				press: async () => {
					dialog.setBusy(true);
					const saved = await this.save(
						mode,
						String(model.getProperty("/version") ?? "").trim(),
						model.getProperty("/lines") as Line[]
					).catch((error: Error) => {
						MessageBox.error(error.message);
						return false;
					});
					dialog.setBusy(false);
					if (saved) {
						dialog.close();
						if (this.filters) {
							void this.reload();
						}
					}
				}
			}),
			endButton: new Button({ text: "취소", press: () => dialog.close() }),
			afterClose: () => dialog.destroy()
		});
		dialog.setModel(model, "dlg");
		this.base.getView()!.addDependent(dialog);
		dialog.open();
	}

	// 바뀐 칸만 $batch 한 번. 있던 칸 = 수정(PATCH), 없던 칸 = 생성(POST), 빈 칸 = 0
	private async save(mode: Mode, version: string, lines: Line[]): Promise<boolean> {
		const errors: string[] = [];
		if (!version) {
			errors.push("버전을 넣으세요.");
		} else if (mode === "create" && VERSION_FORMAT && !VERSION_FORMAT.test(version)) {
			errors.push(`버전 형식이 맞지 않습니다: ${version} (예: 202650_01)`);
		}
		for (const line of lines) {
			for (const company of this.companies) {
				const value = (line[cellProp(company.code)] ?? "").trim();
				if (value && !RATE.test(value)) {
					errors.push(`${line.memoryText} / ${company.code}: 숫자로 넣으세요 (예: -3.00)`);
				}
			}
		}
		if (errors.length) {
			MessageBox.error(errors.join("\n"));
			return false;
		}

		// 서버의 지금 값: 생성이면 그 버전 전체(이미 있는지 확인), 수정이면 그 줄
		const filters = [new Filter(F.version, FilterOperator.EQ, version)];
		if (mode === "edit") {
			filters.push(new Filter(F.memory, FilterOperator.EQ, lines[0][F.memory]));
		}
		const binding = this.odata().bindList(GM_RATE_SET, undefined, undefined, filters, {
			$$updateGroupId: GROUP,
			$select: [F.version, F.memory, F.company, F.rate].join(",")
		}) as ODataListBinding;

		try {
			const existing = await binding.requestContexts(0, Infinity);
			if (mode === "create" && existing.length) {
				MessageBox.error(`${version} 버전은 이미 있습니다. 목록에서 줄을 눌러 수정하세요.`);
				return false;
			}
			const byCell = new Map(existing.map((c) => [`${c.getProperty(F.memory)}|${c.getProperty(F.company)}`, c]));

			// 묶음에 쌓기. 실패 여부는 아래 hasPendingChanges 로 본다
			let count = 0;
			for (const line of lines) {
				for (const company of this.companies) {
					const value = (line[cellProp(company.code)] ?? "").trim() || "0";
					const context = byCell.get(`${line[F.memory]}|${company.code}`);
					if (context) {
						if (Number(context.getProperty(F.rate)) === Number(value)) {
							continue; // 그대로
						}
						context.setProperty(F.rate, value).catch(noop);
					} else {
						binding.create({
							...extraCreateFields(version),
							[F.version]: version,
							[F.memory]: line[F.memory],
							[F.company]: company.code,
							[F.rate]: value
						}, true).created()?.catch(noop);
					}
					count++;
				}
			}
			if (!count) {
				MessageToast.show("바뀐 값이 없습니다.");
				return true;
			}

			Messaging.removeAllMessages();
			await this.odata().submitBatch(GROUP);

			if (this.odata().hasPendingChanges(GROUP)) {
				// 같은 change set 이라 아무것도 반영되지 않았다 → 쌓은 것 되돌리고 창은 그대로 둔다
				const fromServer = serverErrors();
				await binding.resetChanges();
				MessageBox.error(["저장하지 못했습니다. 아무 칸도 반영되지 않았습니다.", ...fromServer].join("\n"));
				return false;
			}

			MessageToast.show(mode === "create" ? `${version} 생성했습니다.` : `${count}칸 저장했습니다.`);
			return true;
		} finally {
			binding.destroy();
		}
	}
}
```

- `sap/ui/core/Messaging`은 UI5 1.118부터 있다. 그보다 낮으면 `sap.ui.getCore().getMessageManager()`로 바꾼다.
- `visibleRowCount`는 1.119부터 deprecated지만 그대로 동작한다.
- 앱이 JavaScript면 같은 내용을 `ControllerExtension.extend("<앱 ID>.ext.controller.ListExt", { override: { onInit, onViewNeedsRefresh }, … })`로 옮긴다.

---

## 적용 후 확인

FE custom view와 OData V4 표준 API로 짰지만 **시스템에서 돌려 보지 않았다.** 아래가 되는지 본다.

- [ ] [이동]을 누르면 `onViewNeedsRefresh`가 불린다. 처음엔 그 안에 `console.log(parameters)`를 넣어 `filterConditions`가 들어오는지 본다. 안 불리면 알려 준다 (필터바 `search` 이벤트에 직접 거는 방법으로 바꾼다).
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
- 드래프트를 뺐으므로 `week_from_to_filter.md` 테스트의 '드래프트 줄' 항목(8, 9)은 해당 없다.
