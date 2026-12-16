# GM rate 관리 앱 · TypeScript 구현 가이드

> Fiori generator **List Report Page(OData V4, TypeScript)** 로 만든 앱에 회사별 가로 화면을 붙이는 프런트엔드 코드 전부.
> 프리스타일이 아니다: 필터바·변형·탭·타일은 FE가 그리고, 탭 안의 가로 표와 생성·수정 창만 TypeScript로 그린다.
> 백엔드(테이블, CDS, BDEF, 행동 구현 클래스, 서비스)는 [`gmrate_backend.md`](gmrate_backend.md). 설계 개요는 [`company_pivot_input.md`](company_pivot_input.md).

**목차** · [한눈에 보기](#한눈에-보기) · [1. 프로젝트 만들기](#1-프로젝트-만들기) · [2. 파일 구성](#2-파일-구성) · [3. manifest.json](#3-manifestjson) · [4. 코드](#4-코드) · [5. 코드 흐름](#5-코드-흐름) · [6. 실행·배포](#6-실행배포) · [7. 확인·테스트](#7-확인테스트) · [8. 문제 해결](#8-문제-해결)

---

## 한눈에 보기

```
 GM rate 관리
 ────────────────────────────────────────────────────────────────────────
 주차 From [202620]   주차 To [202652]                          [이동]   ← FE 필터바
 ────────────────────────────────────────────────────────────────────────
 [GM rate]   History                                                     ← FE 탭 (custom view 2개)
 ────────────────────────────────────────────────────────────────────────
 GM rate   줄을 누르면 수정                                     [생성]   ┐
 버전        메모리여부    3000      5100     5000     …                 │ TypeScript (ListExt)
 202650_01   memory        123.00    12.00    1.00                       │ 회사 열 = 코드마스터 회사 수만큼
 202650_01   non_memory    123.00    12.00    1.00                       ┘
```

| 동작 | 화면에서 | 서버로 |
|---|---|---|
| 조회 | [이동] → 두 탭 모두 같은 조건으로 다시 읽음 | `GET Company`, `GET GmRate`, `GET GmRateHistory` |
| 회사 추가 | 코드마스터에 회사만 넣고 [이동] → 열이 생김 (코드 수정 없음) | `GET Company` |
| 생성 | [생성] → 버전 + memory/non_memory **2줄** × 회사 입력 → 저장 | `$batch` 한 번: POST 2 × 회사 수 |
| 수정 | 줄 클릭 → 그 줄만 창으로 → 바뀐 칸만 저장 | `$batch` 한 번: 바뀐 칸 PATCH, 없던 칸 POST |
| 실패 | 한 칸이라도 실패하면 아무것도 반영 안 됨, 창과 입력값 그대로 | change set 하나 |
| History | 한 번 저장 = 한 줄 (변경일시·변경자), 바뀐 칸만 값 | 서버 additional save가 기록 |

---

## 1. 프로젝트 만들기

Fiori generator (VS Code / BAS: *Fiori: Open Application Generator*)

| 단계 | 선택 |
|---|---|
| Template | **List Report Page** (OData V4) |
| Data source | ABAP 시스템 → GM rate **OData V4** 서비스 바인딩 (드래프트를 뺀 뒤 다시 게시한 것) |
| Main entity | `GmRate` |
| Navigation entity | None |
| Module name / namespace | 예: `gmrate` / `zfi` → 앱 ID `zfi.gmrate` (아래 `<앱 ID>`) |
| **Enable TypeScript** | **Yes** |
| Deployment / FLP config | 평소대로 (ABAP 저장소, 런치패드 타일) |

- generator가 Object Page도 같이 만들 수 있다. 수정은 창에서 하므로 쓰지 않는다. 그대로 둬도 되고 manifest의 그 route·target을 지워도 된다.
- 만든 뒤 `manifest.json`의 `sap.ui5.routing.targets`에서 **리스트 리포트 target id**를 확인한다 (보통 `GmRateList`). 3-3에서 쓴다.

---

## 2. 파일 구성

```
webapp/
├─ manifest.json                          ✎ 3번 (라이브러리 · 탭 2개 · 주차 필터 · 컨트롤러 확장 등록)
└─ ext/
   ├─ controller/
   │  ├─ ControllerExtension.d.ts         ✎ getView 한 줄 추가 (없으면 새로)
   │  └─ ListExt.controller.ts            ★ 표 · 생성/수정 창 · 저장
   ├─ lib/
   │  ├─ gmRateConfig.ts                  ★ 시스템 이름 · 설정  ← 바꿀 곳은 여기만
   │  └─ gmRatePivot.ts                   ★ 줄 모으기 · 정렬 · 입력 검사 (순수 함수)
   └─ fragment/
      ├─ GmRateMain.fragment.xml          ★ GM rate 탭 자리
      ├─ GmRateHistory.fragment.xml       ★ History 탭 자리
      ├─ WeekRangeFilter.fragment.xml     ★ 주차 From ~ To 칸  (week_from_to_filter.md)
      └─ WeekRangeFilter.ts               ★ 주차 칸 ↔ Week 조건 (week_from_to_filter.md)
```

★ 새로 만드는 파일 · ✎ 고치는 파일. `<앱 ID>`는 전부 실제 앱 ID로 바꾼다 (JSDoc `@namespace`, manifest).

---

## 3. manifest.json

### 3-1. 라이브러리 (`sap.ui5.dependencies.libs`)

```json
"libs": {
  "sap.m": {},
  "sap.ui.core": {},
  "sap.fe.templates": {},
  "sap.ui.table": {}
}
```

`sap.ui.table` 한 줄을 더한다.

### 3-2. 탭 2개 (`sap.ui5.routing.targets.<리스트 리포트 target>.options.settings`)

generator가 만든 설정은 그대로 두고 `views`와 `initialLoad`를 넣는다.

```json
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
  },
  "controlConfiguration": {
    "@com.sap.vocabularies.UI.v1.SelectionFields": {
      "filterFields": {
        "Week": {
          "label": "주차",
          "property": "Week",
          "template": "<앱 ID>.ext.fragment.WeekRangeFilter",
          "availability": "Default",
          "position": { "placement": "Before", "anchor": "MemoryFlag" }
        }
      }
    }
  }
}
```

- `views`를 넣으면 generator가 만든 기본 표 자리가 탭으로 바뀐다.
- 세로 목록도 남기려면 `SelectionPresentationVariant` 어노테이션을 만들고 `{ "key": "flat", "annotationPath": "com.sap.vocabularies.UI.v1.SelectionPresentationVariant#Flat" }`를 세 번째로 넣는다.
- `controlConfiguration`은 주차 From~To 커스텀 필터다. 프래그먼트·모듈과 설명은 [`week_from_to_filter.md`](week_from_to_filter.md). **키는 `Week`** (다른 이름이면 조건이 안 걸린다). 두 탭에 모두 걸린다.

### 3-3. 컨트롤러 확장 등록 (`sap.ui5.extends.extensions`)

```json
"extends": {
  "extensions": {
    "sap.ui.controllerExtensions": {
      "sap.fe.templates.ListReport.ListReportController#<앱 ID>::GmRateList": {
        "controllerName": "<앱 ID>.ext.controller.ListExt"
      }
    }
  }
}
```

`GmRateList`는 1번에서 확인한 리스트 리포트 target id로 바꾼다. 틀리면 에러 없이 확장이 안 붙는다.

---

## 4. 코드

### 4-1. `ext/lib/gmRateConfig.ts` · 시스템에 맞출 곳

| 값 | 뜻 | 기본 |
|---|---|---|
| `GM_RATE_SET` · `HISTORY_SET` · `COMPANY_SET` | 서비스 정의의 expose 이름 | `/GmRate` · `/GmRateHistory` · `/Company` |
| `F` | CDS 필드 별칭 | `Version`, `MemoryFlag`, `CompanyCode`, `GmRate` … |
| `COMPANY_ORDER` | 코드마스터의 표시 순서 칸. 3000, 5100, 5000처럼 코드 순이 아니면 넣는다 | `""` (회사코드 순) |
| `MEMORY_ROWS` | 메모리여부 값과 화면 글자. 이 줄들이 [생성] 때 같이 생긴다 | `M` memory / `N` non_memory |
| `VERSION_FORMAT` | [생성] 버전 형식 검사 | `202650_01` 형식 |
| `RATE_FORMAT` | GM rate 입력 형식 | -999.99 ~ 999.99 |
| `EXTRA_CREATE_FIELDS` | 새 건에 같이 넣을 필수 칸. 주차는 백엔드 `setWeek`가 채우므로 넣지 않는다 | 없음 |

```ts
/*
  GM rate 앱 설정. 시스템 이름에 맞출 곳은 이 파일 하나다.
*/

// ── OData 엔터티 셋 (서비스 정의의 expose 이름) ──
export const GM_RATE_SET = "/GmRate";          // GM rate (리스트 리포트 contextPath)
export const HISTORY_SET = "/GmRateHistory";   // 변경 이력
export const COMPANY_SET = "/Company";         // 열이 될 회사 (코드마스터 CDS)

// ── 필드 이름 (CDS 별칭) ──
export const F = {
	version: "Version",
	memory: "MemoryFlag",
	company: "CompanyCode",
	rate: "GmRate",
	companyName: "CompanyName",
	changedAt: "ChangedAt",
	changedBy: "ChangedBy"
};

// 코드마스터의 표시 순서 칸 이름 (예: "SortOrder"). 비우면 회사코드 순
export const COMPANY_ORDER = "";

// 메모리여부 값 · 화면 글자. 이 순서대로 줄이 나오고, [생성]하면 이 줄들이 같이 생긴다
export const MEMORY_ROWS = [
	{ key: "M", text: "memory" },
	{ key: "N", text: "non_memory" }
];

// ── 입력 검사 ──
export const VERSION_FORMAT: RegExp | undefined = /^\d{6}_\d{2}$/;   // 예: 202650_01. 검사하지 않으려면 undefined
export const RATE_FORMAT = /^-?\d{1,3}(\.\d{1,2})?$/;               // GM rate (-999.99 ~ 999.99). 테이블 타입에 맞춘다

// 새 건을 만들 때 같이 넣어야 하는 필수 칸. 없으면 undefined
//   예: (version) => ({ Week: version.slice(0, 6) })
export const EXTRA_CREATE_FIELDS: ((version: string) => Record<string, string>) | undefined = undefined;

// ── 화면 ──
export const GRID_ROW_COUNT = 15;              // 목록 표에 한 번에 보이는 줄 수
export const UPDATE_GROUP = "gmRateSave";      // 저장 버튼까지 변경을 모아 두는 묶음 이름
```

### 4-2. `ext/lib/gmRatePivot.ts` · 줄 모으기 · 정렬 · 입력 검사

UI5 컨트롤을 쓰지 않는 순수 함수라 단위 테스트하기 쉽다.

```ts
import { F, MEMORY_ROWS, RATE_FORMAT, VERSION_FORMAT } from "./gmRateConfig";

/*
  한 건씩 온 GM rate 를 가로 표 한 줄로 모으는 순수 함수들 (UI5 컨트롤을 쓰지 않는다)
  - 데이터: 버전 · 메모리여부 · 회사코드 · GM rate 한 건 = 한 줄
  - 화면:   (버전, 메모리여부) 한 줄, 회사는 열(c<회사코드>)
*/

export type Kind = "main" | "history";
export type Mode = "create" | "edit";
export type Company = { code: string; name: string };
export type Line = Record<string, string>;     // Version, MemoryFlag, memoryText, (ChangedAt, ChangedBy, changedAtText), c3000, c5100 …

// 이 필드 값이 같은 건들이 한 줄이 된다. History 는 한 번 저장 = 같은 변경일시 → 한 줄
export const LINE_FIELDS: Record<Kind, string[]> = {
	main: [F.version, F.memory],
	history: [F.version, F.memory, F.changedAt, F.changedBy]
};

// 회사 열 앞의 고정 열 수 (버전, 메모리여부 [, 변경일시, 변경자])
export const FIXED_COLUMNS: Record<Kind, number> = { main: 2, history: 4 };

export const cellProp = (company: string): string => `c${company}`;

export const memoryText = (key: string): string => MEMORY_ROWS.find((m) => m.key === key)?.text ?? key;

const memoryOrder = (key: string): number => {
	const index = MEMORY_ROWS.findIndex((m) => m.key === key);
	return index < 0 ? MEMORY_ROWS.length : index;
};

// 한 건씩 온 데이터 → 줄
export function toLines(records: Record<string, unknown>[], lineFields: string[]): Line[] {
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

// 변경일시 최근 → 버전 최근 → 메모리여부 순서(MEMORY_ROWS)
export function sortLines(lines: Line[]): Line[] {
	return lines.sort((a, b) =>
		(b[F.changedAt] ?? "").localeCompare(a[F.changedAt] ?? "") ||
		(b[F.version] ?? "").localeCompare(a[F.version] ?? "") ||
		memoryOrder(a[F.memory]) - memoryOrder(b[F.memory]));
}

// History 변경일시 → 화면 글자. 서버 값 예: 2026-12-16T03:21:05.1234567Z
export function withTimeText(lines: Line[], format: (time: Date) => string): Line[] {
	for (const line of lines) {
		const raw = line[F.changedAt];
		if (raw) {
			const time = new Date(raw.replace(/(\.\d{3})\d+/, "$1"));
			line.changedAtText = isNaN(time.getTime()) ? raw : format(time);
		}
	}
	return lines;
}

// [생성] 창의 빈 줄: 메모리여부마다 한 줄
export function blankLines(): Line[] {
	return MEMORY_ROWS.map((m) => ({ [F.memory]: m.key, memoryText: m.text }));
}

// 저장 전 입력 검사. 빈 배열이면 통과
export function validate(mode: Mode, version: string, lines: Line[], companies: Company[]): string[] {
	const errors: string[] = [];
	if (!version) {
		errors.push("버전을 넣으세요.");
	} else if (mode === "create" && VERSION_FORMAT && !VERSION_FORMAT.test(version)) {
		errors.push(`버전 형식이 맞지 않습니다: ${version} (예: 202650_01)`);
	}
	for (const line of lines) {
		for (const company of companies) {
			const value = (line[cellProp(company.code)] ?? "").trim();
			if (value && !RATE_FORMAT.test(value)) {
				errors.push(`${line.memoryText} / ${company.code}: 숫자로 넣으세요 (예: -3.00)`);
			}
		}
	}
	return errors;
}

// 칸 값 → 저장 값. 빈 칸은 0
export const toRate = (value: string | undefined): string => (value ?? "").trim() || "0";

// 서버 값과 같은지 (123 과 123.00 은 같다)
export const sameRate = (server: unknown, value: string): boolean => Number(server) === Number(value);
```

### 4-3. `ext/controller/ListExt.controller.ts` · 표 · 창 · 저장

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
import Control from "sap/ui/core/Control";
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
import {
	COMPANY_ORDER, COMPANY_SET, EXTRA_CREATE_FIELDS, F, GM_RATE_SET, GRID_ROW_COUNT, HISTORY_SET, UPDATE_GROUP
} from "../lib/gmRateConfig";
import {
	FIXED_COLUMNS, LINE_FIELDS, blankLines, cellProp, sameRate, sortLines, toLines, toRate, validate, withTimeText
} from "../lib/gmRatePivot";
import type { Company, Kind, Line, Mode } from "../lib/gmRatePivot";

/*
  GM rate 리스트 리포트 컨트롤러 확장 (드래프트 없음)
  - 탭 2개(custom view): GM rate / History. 탭 자리(VBox app:gmRateView)에 툴바·표를 만든다
  - [이동] → onViewNeedsRefresh → 코드마스터 다시 읽어 회사 열 맞춤 → 두 탭을 같은 필터로 다시 읽기
  - [생성] → 버전 + 메모리여부 줄 전부 입력 창 / 줄 클릭 → 그 줄 수정 창
  - 저장: 바뀐 칸만 묶음(UPDATE_GROUP)에 쌓고 submitBatch 한 번 → change set 하나라 하나라도 실패하면 전부 반영 안 됨
      있던 칸 = setProperty(PATCH) / 없던 칸 = create(POST) / 빈 칸 = 0
*/

type ViewRefresh = { filterConditions: Record<string, unknown[]> };

const timeFormat = DateFormat.getDateTimeInstance({ pattern: "yyyy-MM-dd HH:mm:ss" });
const ignore = (): void => undefined;

function textColumn(label: string, property: string, width: string): Column {
	return new Column({
		width,
		label: new Label({ text: label }),
		template: new Text({ text: `{pivot>${property}}`, wrapping: false })
	});
}

function companyColumn(company: Company, template: Control): Column {
	return new Column({
		width: "7rem",
		hAlign: HorizontalAlign.End,
		label: new Label({ text: company.code, tooltip: company.name }),
		template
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
	private companies!: Company[];                 // 마지막으로 읽은 코드마스터 회사 = 지금 열
	private grids!: Partial<Record<Kind, Table>>;  // 만든 표 (탭별 한 번)
	private pivot!: JSONModel;                     // 표에 보이는 줄: /main, /history
	private filters?: Filter[];                    // 마지막 [이동] 의 필터바 조건

	static overrides = {
		onInit(this: ListExt) {
			this.companies = [];
			this.grids = {};
			this.pivot = new JSONModel({ main: [], history: [] });
		},

		// custom view 를 다시 그려야 할 때 FE 가 부른다 ([이동], 탭 바꿈)
		onViewNeedsRefresh(this: ListExt, parameters: ViewRefresh) {
			const info = this.base.getExtensionAPI()
				.createFiltersFromFilterConditions(parameters.filterConditions) as { filters?: Filter[] };
			this.filters = info.filters ?? [];
			void this.reload();
		}
	};

	// ── 읽기 ─────────────────────────────────────────────

	private odata(): ODataModel {
		return this.base.getExtensionAPI().getModel() as ODataModel;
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

	// 코드마스터 회사 → this.companies. [이동]마다 다시 읽는다 (회사가 늘면 열도 바로 늘어남)
	private async loadCompanies(): Promise<void> {
		const select = [F.company, F.companyName, ...(COMPANY_ORDER ? [COMPANY_ORDER] : [])];
		const records = await this.readAll(COMPANY_SET, [], select, [new Sorter(COMPANY_ORDER || F.company)]);
		this.companies = records.map((r) => ({ code: String(r[F.company]), name: String(r[F.companyName] ?? "") }));
	}

	// 코드마스터 → 두 탭 다시 읽기 (마지막 필터바 조건)
	private async reload(): Promise<void> {
		try {
			await this.loadCompanies();
		} catch (error) {
			MessageBox.error(`코드마스터 회사를 읽지 못했습니다.\n${(error as Error).message}`);
			return;
		}
		await Promise.all([this.loadGrid("main"), this.loadGrid("history")]);
	}

	private async loadGrid(kind: Kind): Promise<void> {
		const table = this.grid(kind);
		if (!table) {
			return; // 그 탭이 manifest 에 없음
		}
		this.syncCompanyColumns(table, kind);
		table.setBusy(true);
		try {
			const path = kind === "main" ? GM_RATE_SET : HISTORY_SET;
			const records = await this.readAll(path, this.filters ?? [], [...LINE_FIELDS[kind], F.company, F.rate]);
			const lines = withTimeText(sortLines(toLines(records, LINE_FIELDS[kind])), (time) => timeFormat.format(time));
			table.setNoData("데이터가 없습니다.");
			this.pivot.setProperty(`/${kind}`, lines);
		} catch (error) {
			this.pivot.setProperty(`/${kind}`, []);
			table.setNoData(`읽지 못했습니다: ${(error as Error).message}`);
		} finally {
			table.setBusy(false);
		}
	}

	// ── 표 ───────────────────────────────────────────────

	// 탭 자리(VBox app:gmRateView="main|history")를 찾아 툴바·표를 한 번만 만든다
	private grid(kind: Kind): Table | undefined {
		if (this.grids[kind]) {
			return this.grids[kind];
		}
		const host = this.base.getView().findAggregatedObjects(
			true,
			(o: ManagedObject) => o.isA("sap.m.VBox") && (o as VBox).data("gmRateView") === kind
		)[0] as VBox | undefined;
		if (!host) {
			return undefined;
		}

		const table = new Table({
			rows: `{pivot>/${kind}}`,
			selectionMode: SelectionMode.None,
			visibleRowCount: GRID_ROW_COUNT,
			fixedColumnCount: FIXED_COLUMNS[kind],
			noData: "[이동]을 누르면 조회합니다."
		});
		table.setModel(this.pivot, "pivot");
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
			toolbar.addContent(new Button({ text: "생성", press: () => this.openDialog("create", "", blankLines()) }));
			table.attachCellClick((event) => {
				const line = event.getParameter("rowBindingContext")?.getObject() as Line | undefined;
				if (line) {
					this.openDialog("edit", line[F.version], [{ ...line }]);
				}
			});
		} else {
			toolbar.addContent(new Text({ text: "한 번 저장 = 한 줄, 바뀐 칸만 값" }));
		}

		host.addItem(toolbar);
		host.addItem(table);
		this.grids[kind] = table;
		return table;
	}

	// 표의 회사 열을 지금 회사 목록에 맞춘다. 목록이 그대로면 아무것도 안 함
	private syncCompanyColumns(table: Table, kind: Kind): void {
		const key = this.companies.map((c) => c.code).join(",");
		if (table.data("companies") === key) {
			return;
		}
		table.getColumns().slice(FIXED_COLUMNS[kind]).forEach((column) => column.destroy());
		for (const company of this.companies) {
			table.addColumn(companyColumn(company, new Text({ text: `{pivot>${cellProp(company.code)}}`, wrapping: false })));
		}
		table.data("companies", key);
	}

	// ── 생성·수정 창 ─────────────────────────────────────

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
			grid.addColumn(companyColumn(company, new Input({
				value: `{dlg>${cellProp(company.code)}}`,
				textAlign: TextAlign.End,
				placeholder: "0"
			})));
		}

		const versionField = mode === "create"
			? new Input({ value: "{dlg>/version}", width: "12rem", placeholder: "예: 202650_01" })
			: new Text({ text: `${version} · ${lines[0].memoryText}` });

		const dialog: Dialog = new Dialog({
			title: mode === "create" ? "GM rate 생성" : "GM rate 수정",
			contentWidth: "90%",
			resizable: true,
			draggable: true,
			content: [
				new HBox({
					alignItems: FlexAlignItems.Center,
					items: [new Label({ text: "버전", required: mode === "create", width: "4rem" }), versionField]
				}).addStyleClass("sapUiSmallMargin"),
				grid,
				new Text({ text: "빈 칸은 0으로 저장합니다. 한 칸이라도 저장에 실패하면 아무것도 반영되지 않습니다." })
					.addStyleClass("sapUiSmallMargin")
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
		this.base.getExtensionAPI().addDependent(dialog);
		dialog.open();
	}

	// ── 저장 ─────────────────────────────────────────────

	// 바뀐 칸만 $batch 한 번. 있던 칸 = 수정(PATCH), 없던 칸 = 생성(POST), 빈 칸 = 0
	private async save(mode: Mode, version: string, lines: Line[]): Promise<boolean> {
		const errors = validate(mode, version, lines, this.companies);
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
			$$updateGroupId: UPDATE_GROUP,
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
					const value = toRate(line[cellProp(company.code)]);
					const context = byCell.get(`${line[F.memory]}|${company.code}`);
					if (context) {
						if (sameRate(context.getProperty(F.rate), value)) {
							continue; // 그대로
						}
						context.setProperty(F.rate, value).catch(ignore);
					} else {
						binding.create({
							...(EXTRA_CREATE_FIELDS?.(version) ?? {}),
							[F.version]: version,
							[F.memory]: line[F.memory],
							[F.company]: company.code,
							[F.rate]: value
						}, true).created()?.catch(ignore);
					}
					count++;
				}
			}
			if (!count) {
				MessageToast.show("바뀐 값이 없습니다.");
				return true;
			}

			Messaging.removeAllMessages();
			await this.odata().submitBatch(UPDATE_GROUP);

			if (this.odata().hasPendingChanges(UPDATE_GROUP)) {
				// change set 하나라 아무것도 반영되지 않았다 → 쌓은 것 되돌리고 창은 그대로 둔다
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

### 4-4. `ext/controller/ControllerExtension.d.ts` · getView 한 줄

Fiori tools가 컨트롤러 확장을 만들 때 같이 넣는 타입 파일이다. 원본에는 `this.base`에 `getExtensionAPI()`만 있어서 `this.base.getView()`가 타입 오류(`Property 'getView' does not exist`)가 난다. `import`와 `getView(): View;` 두 줄을 더한다. 파일이 없으면 아래 그대로 새로 만든다.

```ts
/**
 * Helper to be able to define how to get the page specific extension API when writing a controller extension.
 * GM rate: getView 추가 (탭 자리를 찾을 때 쓴다)
 */
declare module 'sap/ui/core/mvc/ControllerExtension' {
    import View from 'sap/ui/core/mvc/View';

    export default class ControllerExtension<API> {
        static overrides: unknown;
        base: {
            getExtensionAPI(): API;
            getView(): View;
        }
    }
}
```

실행 때 `this.base`는 리스트 리포트 컨트롤러라서 `getView()`가 원래 있다. 이 파일은 타입만 알려 준다.

### 4-5. `ext/fragment/` · 탭 자리 2개

내용은 컨트롤러가 채운다. 컨트롤러는 `app:gmRateView` 값으로 자리를 찾는다.

`GmRateMain.fragment.xml`

```xml
<!-- GM rate 탭 자리. 툴바·표는 ListExt 가 채운다 / manifest template: "<앱 ID>.ext.fragment.GmRateMain" -->
<core:FragmentDefinition xmlns:core="sap.ui.core" xmlns="sap.m"
    xmlns:app="http://schemas.sap.com/sapui5/extension/sap.ui.core.CustomData/1">
  <VBox app:gmRateView="main" width="100%" />
</core:FragmentDefinition>
```

`GmRateHistory.fragment.xml`

```xml
<!-- History 탭 자리. 툴바·표는 ListExt 가 채운다 / manifest template: "<앱 ID>.ext.fragment.GmRateHistory" -->
<core:FragmentDefinition xmlns:core="sap.ui.core" xmlns="sap.m"
    xmlns:app="http://schemas.sap.com/sapui5/extension/sap.ui.core.CustomData/1">
  <VBox app:gmRateView="history" width="100%" />
</core:FragmentDefinition>
```

---

## 5. 코드 흐름

```
[이동] / 탭 바꿈
  └─ onViewNeedsRefresh(filterConditions)
       ├─ createFiltersFromFilterConditions → this.filters
       └─ reload()
            ├─ loadCompanies()                           GET Company → this.companies (= 열)
            ├─ loadGrid("main")
            │    ├─ grid()                               탭 자리 찾기 → 툴바 · 표 (처음 한 번)
            │    ├─ syncCompanyColumns()                 회사 목록이 바뀌었으면 열 다시
            │    └─ readAll(GmRate) → toLines → sortLines → pivot>/main
            └─ loadGrid("history")                       같은 방식, + 변경일시 · 변경자

[생성]   → openDialog("create", "", blankLines())        버전 입력 + 메모리여부 줄 전부
줄 클릭  → openDialog("edit", 버전, [그 줄])             그 줄 하나
[저장]   → save()
            ├─ validate()                                화면 검사 (버전 형식 · 숫자)
            ├─ bindList(GmRate, 필터, $$updateGroupId)   서버의 지금 값
            ├─ 있던 칸 setProperty (PATCH) / 없던 칸 create (POST) / 빈 칸 = 0
            ├─ submitBatch(UPDATE_GROUP)                 $batch 한 번
            └─ hasPendingChanges? → 실패: resetChanges + 오류 창 / 성공: 닫고 reload()
```

---

## 6. 실행·배포

generator가 만든 `package.json` 스크립트 그대로 쓴다. TypeScript는 빌드 때 자동으로 JavaScript로 바뀐다 (`ui5-tooling-transpile`).

| 할 일 | 명령 |
|---|---|
| 타입 검사 | `npx tsc --noEmit` |
| 로컬 실행 (백엔드 프록시) | `npm start` |
| 빌드 | `npm run build` |
| ABAP 저장소 배포 | `npm run deploy` |

---

## 7. 확인·테스트

목 서버에서는 아래가 모두 됐다 ([검증한 것](#검증한-것--안-한-것)). 시스템에서도 같은지 본다.

- [ ] `npx tsc --noEmit` 오류 없음
- [ ] 앱을 열면 / [이동] / 탭을 바꾸면 두 탭이 다시 읽힌다 (`onViewNeedsRefresh`). 안 되면 그 안에 `console.log(parameters)`를 넣어 `filterConditions`가 들어오는지 본다
- [ ] 두 탭에 툴바와 표가 나온다
- [ ] 저장할 때 Network 탭에 `$batch` 요청이 **한 번** 나가고, 그 안에 PATCH/POST가 들어 있다

| # | 할 일 | 기대 결과 |
|---|---|---|
| 1 | 앱 열기 | 바로 조회 (`initialLoad`). (버전, 메모리여부) 줄 × 코드마스터 회사 열 |
| 2 | 주차 From 202649 / To 202650 → [이동] | 두 탭 모두 그 범위만 |
| 3 | History 탭 | 변경일시 최근 순, 한 번 저장 = 한 줄, 바뀐 칸만 값 |
| 4 | [생성] → 새 버전, 몇 칸만 입력 → 저장 | memory·non_memory 2줄 생성, 빈 칸 0 |
| 5 | [생성] → 이미 있는 버전 / `2026` | "이미 있습니다" / 형식 오류, 저장 안 됨 |
| 6 | 줄 클릭 → 2칸 수정 → 저장 | PATCH 2건, "2칸 저장했습니다", History에 한 줄 |
| 7 | 수정 창에 `abc`, `1.234` | 칸 위치와 함께 오류 |
| 8 | 한 칸만 서버 오류가 나게 하고 저장 | 전부 반영 안 됨, 창과 입력값 그대로 |
| 9 | 앱을 연 채로 코드마스터에 회사 추가 → [이동] | 두 탭과 생성·수정 창에 새 열 |
| 10 | 코드마스터에서 회사 빼기 → [이동] | 그 열이 빠짐, 데이터는 그대로 |

---

## 8. 문제 해결

| 증상 | 볼 곳 |
|---|---|
| `Property 'getView' does not exist` (타입 오류) | 4-4 `ControllerExtension.d.ts`에 `getView(): View;` |
| `Cannot find module '../lib/gmRatePivot'` | 파일 위치가 `webapp/ext/lib/`인지, 파일 이름 대소문자 |
| 탭은 있는데 안이 비어 있음 | 3-3 등록 키의 target id, fragment의 `app:gmRateView` 값과 `xmlns:app` 줄 |
| [이동]을 눌러도 표가 안 바뀜 | `onViewNeedsRefresh` 호출 여부 (`console.log`). 안 불리면 알려 준다: 필터바 `search` 이벤트에 직접 거는 방식으로 바꾼다 |
| History 탭에 '읽지 못했습니다' | history 엔터티에 필터바 필드(예: `Week`)가 같은 이름으로 있는지 |
| 회사 열이 하나도 없음 | `Company` 엔터티 셋 이름, 회사 CDS 결과 (코드 그룹·사용 여부 조건) |
| 생성할 때 "필수 입력" 서버 오류 | 테이블의 다른 필수 칸 → 백엔드 determination (`gmrate_backend.md` 3-1), 급하면 `EXTRA_CREATE_FIELDS` |
| 저장 실패 창에 서버 문구가 없음 | UI5 1.118 미만이면 `Messaging` 대신 `sap.ui.getCore().getMessageManager()` |
| 저장 일부만 반영됨 | change set이 나뉜 것. Network 탭 `$batch` 내용을 알려 준다 |

---

### 검증한 것 / 안 한 것

- **했음** · Fiori tools TypeScript 템플릿의 `tsconfig.json`과 `ControllerExtension.d.ts`로 `tsc` 타입 검사 (UI5 1.120, 1.136 타입): 오류 없음. `getView` 줄을 빼면 위 타입 오류가 나는 것도 확인. `gmRatePivot.ts`의 줄 모으기·정렬·입력 검사를 예시 데이터로 한 번 실행.
- **했음 (목 서버)** · UI5 tooling(SAPUI5 1.120.53) + FE 목 서버에 백엔드 md와 같은 엔터티(`GmRate`, `GmRateHistory`, `Company`)를 두고 이 문서의 manifest · 컨트롤러 · 프래그먼트를 그대로 띄웠다.
  - 앱 열기: `onViewNeedsRefresh`가 불려 회사 3곳 열(회사코드 순) × 8줄, History 탭도 같은 모양
  - 주차 From `202620` / To `202640` → [이동]: `GmRate`·`GmRateHistory` 요청 둘 다 `$filter=Week ge '202620' and Week le '202640'`, 두 탭 4줄. 탭을 바꿔도 같은 조건으로 다시 읽음
  - 줄 클릭 → 2칸 수정 → 저장: `$batch` 한 번에 PATCH 2건(바꾼 칸만), 표에 반영
  - [생성] → 새 버전, 한 칸만 입력 → 저장: `$batch` 한 번에 POST 6건(2줄 × 회사 3곳), 빈 칸 0
  - 같은 버전 다시 생성: "이미 있습니다", 요청 안 나감
- **안 했음** · 실제 S/4HANA 시스템에서 실행, 서버 오류 때 전부 반영 안 되는지(8번), ETag 충돌. 7번 확인 항목부터 본다.
- `visibleRowCount`는 UI5 1.119부터 deprecated지만 동작한다.
