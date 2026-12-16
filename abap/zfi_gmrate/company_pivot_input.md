# GM rate 관리 · 회사별 입력 화면 (가로, 드래프트 없음)

버전 하나를 고르면 **메모리여부 2줄 × 회사 열** 표가 나오고, GM rate 칸을 고쳐 **저장 한 번**으로 반영하는 화면이다.
회사 열은 코드마스터에서 읽어서 만들기 때문에 회사가 늘면 열도 늘어난다.

```
[GM rate 관리 · 목록]  [회사별 입력] 버튼 ─▶  GM rate 회사별 입력
                                              버전 [202650_01] [조회]                    [저장] [취소]
                                              메모리여부   3000 본사  4300 미국법인  4500 중국법인 …
                                              memory       [-3.00]    [ 0.90]        [ 1.25]
                                              non-memory   [-3.00]    [ 0.90]        [     ]  ← 없던 칸: 넣으면 새 줄
```

## 결정

| 항목 | 결정 |
|---|---|
| BO 구조 | 지금처럼 **한 줄 = 한 건** (버전 · 메모리여부 · 회사코드 · GM rate). 헤더-아이템으로 바꾸지 않는다 |
| 드래프트 | **쓰지 않는다.** 세로 목록·상세도 드래프트 없이 편집 → 저장 |
| 사용자가 고치는 필드 | `GmRate` 하나 |
| 가로 화면 | 같은 Fiori Elements 앱 안의 **FPM 커스텀 페이지** (목록 화면 버튼으로 이동). 프리스타일 앱이 아니다 |
| 저장 | 바뀐 칸만 모아 **$batch 한 번**. 같은 묶음은 change set 하나라서 **하나라도 실패하면 전부 반영 안 됨** |
| 액션 | 필요 없다. 있던 칸은 수정(PATCH), 없던 칸은 생성(POST)을 OData 표준으로 보낸다 |

커스텀 페이지로 한 이유: 화면 전체(버전 입력, 표, 저장·취소 버튼)를 직접 그리는데, 커스텀 페이지는 내 컨트롤러가 붙은 보통 UI5 뷰라서 버튼 이벤트·모델을 그대로 쓸 수 있다. 리스트 리포트 커스텀 뷰는 필터바가 같이 떠 있고 이벤트 연결이 FE 방식이라 이 화면엔 맞지 않는다.

## 이름 (예시 → 실제 이름으로 바꿀 곳)

| 예시 | 뜻 | 바꿀 곳 |
|---|---|---|
| `ZR_FI_GmRate` / `ZC_FI_GmRate` | GM rate BO 루트 / 프로젝션 | BDEF |
| `/GmRate` | 서비스의 GM rate 엔터티 셋 | 컨트롤러 `GM_RATE_SET`, manifest `contextPath` |
| `Version`, `MemoryFlag`, `CompanyCode`, `GmRate` | 필드 이름 | 컨트롤러 `F` |
| `M` / `N` | 메모리여부 값 (memory / non-memory) | 컨트롤러 `MEMORY_ROWS` |
| `/Company`, `CompanyName` | 코드마스터 회사 엔터티 셋·법인명 필드 | 서비스 정의, 컨트롤러 `COMPANY_SET`·`F.companyName` |
| `<앱 ID>` | 앱 ID (예: `zfi.gmrate`) | manifest, 뷰, 컨트롤러 |

테이블에 버전·메모리여부·회사·GM rate 말고 **필수 칸이 더 있으면**(예: 주차 `Week`) 새 줄을 만들 때 채워야 한다. 컨트롤러 `onSave`의 `create` 값에 넣거나, BO에 determination을 둔다(예: `Week = Version` 앞 6자리).

## 바꿀 것

| 순서 | 대상 | 작업 |
|---|---|---|
| 1 | BDEF (R, C) | 드래프트 제거, 키 필드 수정 잠금 |
| 2 | 드래프트 테이블 | 1번 활성화 후 삭제 |
| 3 | 서비스 정의 / 바인딩 | 코드마스터 회사 엔터티 노출, 다시 게시 |
| 4 | `manifest.json` | 커스텀 페이지 route·target, `sap.ui.table` 라이브러리, 목록 버튼 |
| 5 | `webapp/ext/view/GmRatePivot.view.xml` | 새로 |
| 6 | `webapp/ext/view/GmRatePivot.controller.ts` | 새로 |
| 7 | 리스트 리포트 컨트롤러 확장 | '회사별 입력' 버튼 → 커스텀 페이지로 이동 |

---

## 1. BDEF: 드래프트 제거

**R (`ZR_FI_GmRate`)** 에서 지울 것: `with draft;`, `draft table …`, `total etag …`, `draft action Edit / Activate / Discard / Resume`, `draft determine action Prepare`, 연관의 `with draft`.
남기는 모양:

```
managed implementation in class zbp_r_fi_gmrate unique;
strict ( 2 );

define behavior for ZR_FI_GmRate alias GmRate
persistent table ztfi_gmrate
lock master
authorization master ( instance )
etag master LocalLastChangedAt        // 테이블에 변경 시각 칸이 있을 때만. 없으면 이 줄을 뺀다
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

**C (`ZC_FI_GmRate`)** 에서 지울 것: `use draft;`, `use action Edit / Activate / Discard / Resume / Prepare;`. `use create; use update; use delete;`는 남긴다.

- `etag master`가 있으면 다른 사람이 먼저 바꾼 줄을 덮어쓰지 않는다(저장 실패로 알려 줌). 변경 시각 칸이 없으면 마지막에 저장한 값이 남는다.
- 드래프트를 빼면 세로 목록·상세는 FE 기본대로 **편집 → 저장** (임시 저장 없음)으로 바뀐다.

## 2. 드래프트 테이블

1번을 활성화한 뒤 쓰는 곳이 없으면 삭제한다.

## 3. 서비스 정의

코드마스터 회사 뷰를 노출한다. 이미 있는 회사 VH·차원 뷰를 쓰면 된다 (회사코드·법인명 두 칸이면 충분).

```
  expose ZI_FI_CompanyCodeVH as Company;
```

서비스 바인딩을 다시 게시한다.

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

### 4-2. route · target (커스텀 페이지)

`sap.ui5.routing`의 `routes`와 `targets`에 추가한다.

```json
"routes": [
  { "pattern": "GmRatePivot:?query:", "name": "GmRatePivot", "target": "GmRatePivot" }
],
"targets": {
  "GmRatePivot": {
    "type": "Component",
    "id": "GmRatePivot",
    "name": "sap.fe.core.fpm",
    "options": {
      "settings": {
        "viewName": "<앱 ID>.ext.view.GmRatePivot",
        "contextPath": "/GmRate"
      }
    }
  }
}
```

### 4-3. 목록 화면 버튼

리스트 리포트 target의 `options.settings.controlConfiguration`:

```json
"@com.sap.vocabularies.UI.v1.LineItem": {
  "actions": {
    "OpenPivot": {
      "press": ".extension.<앱 ID>.ext.controller.ListExt.openPivot",
      "text": "회사별 입력",
      "requiresSelection": false
    }
  }
}
```

컨트롤러 확장 등록(이미 있으면 생략), `sap.ui5.extends.extensions`:

```json
"sap.ui.controllerExtensions": {
  "sap.fe.templates.ListReport.ListReportController#<앱 ID>::<리스트 리포트 target id>": {
    "controllerName": "<앱 ID>.ext.controller.ListExt"
  }
}
```

---

## 5. 뷰 `webapp/ext/view/GmRatePivot.view.xml`

```xml
<!--
  GM rate 회사별 입력 (FPM 커스텀 페이지, 드래프트 없음)
  - 버전을 넣고 조회 → 메모리여부 2줄 × 회사 열 (열은 컨트롤러가 코드마스터 회사로 만든다)
  - 저장: 바뀐 칸만 $batch 한 번 / 취소: 서버 값으로 다시 읽기
  - manifest target: name "sap.fe.core.fpm", viewName "<앱 ID>.ext.view.GmRatePivot"
-->
<mvc:View xmlns:mvc="sap.ui.core.mvc" xmlns="sap.m" xmlns:table="sap.ui.table"
          controllerName="<앱 ID>.ext.view.GmRatePivot">
  <Page id="pivotPage" title="GM rate 회사별 입력">
    <content>
      <Toolbar id="pivotToolbar">
        <Label id="versionLabel" text="버전" labelFor="versionInput" />
        <Input id="versionInput" width="12rem" value="{pivot>/version}"
               placeholder="예: 202650_01" submit=".onLoad" />
        <Button id="loadButton" text="조회" press=".onLoad" />
        <ToolbarSpacer />
        <Button id="saveButton" text="저장" type="Emphasized" press=".onSave"
                enabled="{pivot>/loaded}" />
        <Button id="cancelButton" text="취소" press=".onCancel"
                enabled="{pivot>/loaded}" />
      </Toolbar>
      <table:Table id="pivotTable" rows="{pivot>/rows}" selectionMode="None"
                   visibleRowCount="2" fixedColumnCount="1" />
    </content>
  </Page>
</mvc:View>
```

---

## 6. 컨트롤러 `webapp/ext/view/GmRatePivot.controller.ts`

```ts
import PageController from "sap/fe/core/PageController";
import Input from "sap/m/Input";
import Label from "sap/m/Label";
import MessageBox from "sap/m/MessageBox";
import MessageToast from "sap/m/MessageToast";
import Text from "sap/m/Text";
import { HorizontalAlign, TextAlign } from "sap/ui/core/library";
import Messaging from "sap/ui/core/Messaging";
import Filter from "sap/ui/model/Filter";
import FilterOperator from "sap/ui/model/FilterOperator";
import Sorter from "sap/ui/model/Sorter";
import JSONModel from "sap/ui/model/json/JSONModel";
import Context from "sap/ui/model/odata/v4/Context";
import ODataListBinding from "sap/ui/model/odata/v4/ODataListBinding";
import ODataModel from "sap/ui/model/odata/v4/ODataModel";
import Column from "sap/ui/table/Column";
import Table from "sap/ui/table/Table";

/*
  GM rate 회사별 입력 (FPM 커스텀 페이지, 드래프트 없음)
  - 열: 코드마스터 회사 (회사가 늘면 열도 늘어남) / 줄: 메모리여부 2줄
  - 칸 = (버전, 메모리여부, 회사) 한 건의 GM rate. 화면 값은 JSON 모델(pivot>)에 두고, 저장 때 OData 로 보낸다
  - 저장: 바뀐 칸만 묶음(GROUP)에 쌓고 submitBatch 한 번 → 같은 change set 이라 하나라도 실패하면 전부 반영 안 됨
      있던 칸 = setProperty(PATCH) / 없던 칸 = create(POST) / 있던 값 지우기 = 막음(0 을 넣거나 목록에서 삭제)
*/

// ── 시스템 이름에 맞출 곳 ──────────────────────────────
const GM_RATE_SET = "/GmRate";          // GM rate 엔터티 셋
const COMPANY_SET = "/Company";         // 코드마스터 회사 엔터티 셋
const F = {
	version: "Version",
	memory: "MemoryFlag",
	company: "CompanyCode",
	rate: "GmRate",
	companyName: "CompanyName"
};
const MEMORY_ROWS = [
	{ key: "M", text: "memory" },
	{ key: "N", text: "non-memory" }
];
// ───────────────────────────────────────────────────────

const GROUP = "gmRatePivot";                 // 저장 버튼까지 변경을 모아 두는 묶음
const RATE = /^-?\d{1,3}(\.\d{1,2})?$/;      // GM rate 입력 형식 (-999.99 ~ 999.99)

type Company = { code: string; name: string };
type Row = Record<string, string>;          // memory, memoryText, c3000, c4300 …
type Change = { row: Row; company: Company; value: string; context?: Context };

const cellKey = (memory: string, company: string): string => `${memory}|${company}`;
const cellProp = (company: string): string => `c${company}`;

function confirmDiscard(): Promise<boolean> {
	return new Promise((resolve) => {
		MessageBox.confirm("저장하지 않은 값이 있습니다. 버리고 계속할까요?", {
			onClose: (action: unknown) => resolve(action === MessageBox.Action.OK)
		});
	});
}

/**
 * @namespace <앱 ID>.ext.view
 */
export default class GmRatePivot extends PageController {
	private companies!: Company[];
	private companiesLoaded!: Promise<void>;
	private contexts!: Map<string, Context>;
	private listBinding?: ODataListBinding;

	onInit(): void {
		super.onInit();
		this.companies = [];
		this.contexts = new Map();
		this.getView()!.setModel(
			new JSONModel({ version: "", loadedVersion: "", rows: [], loaded: false, dirty: false }),
			"pivot"
		);
		this.companiesLoaded = this.loadCompanies();
	}

	private odata(): ODataModel {
		return this.getView()!.getModel() as ODataModel;
	}

	private pivot(): JSONModel {
		return this.getView()!.getModel("pivot") as JSONModel;
	}

	// 코드마스터 회사 → 표 열
	private async loadCompanies(): Promise<void> {
		const contexts = await this.odata()
			.bindList(COMPANY_SET, undefined, [new Sorter(F.company)], undefined, {
				$select: `${F.company},${F.companyName}`
			})
			.requestContexts(0, Infinity);
		this.companies = contexts.map((c) => ({
			code: String(c.getProperty(F.company)),
			name: String(c.getProperty(F.companyName) ?? "")
		}));

		const table = this.byId("pivotTable") as Table;
		table.destroyColumns();
		table.addColumn(new Column({
			width: "10rem",
			label: new Label({ text: "메모리여부" }),
			template: new Text({ text: "{pivot>memoryText}" })
		}));
		for (const company of this.companies) {
			table.addColumn(new Column({
				width: "8rem",
				hAlign: HorizontalAlign.End,
				label: new Label({ text: `${company.code} ${company.name}`, wrapping: true }),
				template: new Input({
					value: `{pivot>${cellProp(company.code)}}`,
					textAlign: TextAlign.End,
					editable: "{pivot>/loaded}",
					change: () => this.pivot().setProperty("/dirty", true)
				})
			}));
		}
	}

	// 버전 하나 → 메모리여부 2줄 × 회사 열
	async onLoad(): Promise<void> {
		const version = String(this.pivot().getProperty("/version") ?? "").trim();
		if (!version) {
			MessageToast.show("버전을 넣으세요. 예: 202650_01");
			return;
		}
		if (this.pivot().getProperty("/dirty") && !(await confirmDiscard())) {
			return;
		}
		await this.companiesLoaded;

		if (this.listBinding) {
			await this.listBinding.resetChanges();
			this.listBinding.destroy();
		}
		this.listBinding = this.odata().bindList(
			GM_RATE_SET,
			undefined,
			undefined,
			[new Filter(F.version, FilterOperator.EQ, version)],
			{ $$updateGroupId: GROUP, $select: [F.version, F.memory, F.company, F.rate].join(",") }
		) as ODataListBinding;

		const contexts = await this.listBinding.requestContexts(0, Infinity);
		this.contexts = new Map(
			contexts.map((c) => [cellKey(String(c.getProperty(F.memory)), String(c.getProperty(F.company))), c])
		);

		const rows = MEMORY_ROWS.map((m) => {
			const row: Row = { memory: m.key, memoryText: m.text };
			for (const company of this.companies) {
				const context = this.contexts.get(cellKey(m.key, company.code));
				row[cellProp(company.code)] = context ? String(context.getProperty(F.rate) ?? "") : "";
			}
			return row;
		});
		this.pivot().setData({ version, loadedVersion: version, rows, loaded: true, dirty: false });
	}

	// 바뀐 칸만 $batch 한 번
	async onSave(): Promise<void> {
		const version = String(this.pivot().getProperty("/loadedVersion")); // 입력 칸을 고쳐도 조회한 버전으로 저장
		const rows = this.pivot().getProperty("/rows") as Row[];
		const changes: Change[] = [];
		const errors: string[] = [];

		for (const row of rows) {
			for (const company of this.companies) {
				const value = String(row[cellProp(company.code)] ?? "").trim();
				const context = this.contexts.get(cellKey(row.memory, company.code));
				const where = `${row.memoryText} / ${company.code}`;
				if (!value) {
					if (context) {
						errors.push(`${where}: 값을 지울 수 없습니다 (0 을 넣거나 목록 화면에서 삭제)`);
					}
					continue;
				}
				if (!RATE.test(value)) {
					errors.push(`${where}: 숫자로 넣으세요 (예: -3.00)`);
					continue;
				}
				if (context && Number(context.getProperty(F.rate)) === Number(value)) {
					continue; // 그대로
				}
				changes.push({ row, company, value, context });
			}
		}
		if (errors.length) {
			MessageBox.error(errors.join("\n"));
			return;
		}
		if (!changes.length) {
			MessageToast.show("바뀐 값이 없습니다.");
			return;
		}

		// 묶음에 쌓기: 있던 칸 = 수정(PATCH), 없던 칸 = 생성(POST). 실패 여부는 아래 hasPendingChanges 로 본다
		Messaging.removeAllMessages();
		for (const change of changes) {
			if (change.context) {
				change.context.setProperty(F.rate, change.value).catch(() => undefined);
			} else {
				this.listBinding!.create({
					[F.version]: version,
					[F.memory]: change.row.memory,
					[F.company]: change.company.code,
					[F.rate]: change.value
				}).created()?.catch(() => undefined);
			}
		}

		await this.odata().submitBatch(GROUP);

		if (this.odata().hasPendingChanges(GROUP)) {
			// 같은 change set 이라 하나라도 실패하면 아무것도 반영되지 않는다 → 쌓은 것 되돌리고 화면 값은 그대로 둔다
			const errorsFromServer = (Messaging.getMessageModel().getData() as { type: string; message: string }[])
				.filter((m) => m.type === "Error")
				.map((m) => m.message);
			await this.listBinding!.resetChanges();
			MessageBox.error(["저장하지 못했습니다. 바꾼 값은 하나도 반영되지 않았습니다.", ...errorsFromServer].join("\n"));
			return;
		}

		MessageToast.show(`${changes.length}칸 저장했습니다.`);
		this.pivot().setProperty("/dirty", false);
		await this.onLoad();
	}

	// 서버 값으로 다시 읽기
	async onCancel(): Promise<void> {
		this.pivot().setProperty("/dirty", false);
		await this.onLoad();
	}
}
```

- `sap/ui/core/Messaging`은 UI5 1.118부터 있다. 그보다 낮으면 `sap.ui.getCore().getMessageManager()`로 바꾼다.
- 앱이 JavaScript면 같은 내용을 `PageController.extend("<앱 ID>.ext.view.GmRatePivot", { … })`로 옮긴다.

---

## 7. 리스트 리포트 컨트롤러 확장: '회사별 입력' 버튼

`webapp/ext/controller/ListExt.controller.ts` (GM rate 앱에 리스트 리포트 확장이 이미 있으면 거기에 넣는다)

```ts
import ControllerExtension from "sap/ui/core/mvc/ControllerExtension";
import ExtensionAPI from "sap/fe/templates/ListReport/ExtensionAPI";

// 버튼 처리 함수는 FE 가 부르는 방식에 따라 this 가 다를 수 있어서, 처음 뜰 때 API 를 잡아 둔다
let listApi: ExtensionAPI | undefined;

/**
 * @namespace <앱 ID>.ext.controller
 * @controller
 */
export default class ListExt extends ControllerExtension<ExtensionAPI> {
	static overrides = {
		onInit(this: ListExt) {
			listApi = this.base.getExtensionAPI();
		}
	};

	// manifest '회사별 입력' 버튼 → 커스텀 페이지
	openPivot(): void {
		void listApi?.getRouting().navigateToRoute("GmRatePivot");
	}
}
```

---

## 적용 후 확인

커스텀 페이지·OData V4 표준 API로 짰지만 **시스템에서 돌려 보지 않았다.** 아래가 되는지 본다.

- [ ] 목록의 '회사별 입력' 버튼 → 커스텀 페이지가 뜨고 회사 열이 코드마스터 회사만큼 나온다. 안 뜨면 manifest `viewName`·route 이름, 콘솔 오류를 본다.
- [ ] `super.onInit()`에서 오류가 나면 그 줄을 빼고 다시 본다 (UI5 버전에 따라 `PageController.onInit` 유무가 다를 수 있다).
- [ ] 저장할 때 개발자 도구 Network 탭에 `$batch` 요청이 **한 번** 나가고, 그 안에 PATCH/POST가 들어 있는지 본다.
- [ ] 일부러 한 칸을 서버에서 막히게 해서(예: 검증 실패) 저장 → 다른 칸도 반영되지 않는지 본다. 반영된다면 change set이 나뉜 것이니 알려 준다.

## 테스트

| # | 할 일 | 기대 결과 |
|---|---|---|
| 1 | 있는 버전 조회 | 메모리여부 2줄 × 회사 열, 저장된 값 표시 |
| 2 | 값 몇 칸 수정 → 저장 → 다시 조회 | 바꾼 값 반영, 세로 목록에서도 같음 |
| 3 | 빈 칸(없던 줄)에 입력 → 저장 | 새 줄 생성, 세로 목록에 보임 |
| 4 | 데이터 없는 새 버전 조회 → 입력 → 저장 | 입력한 칸만 새 줄로 생성 |
| 5 | `abc`, `1.234` 입력 → 저장 | 저장 안 됨, 칸 위치와 함께 오류 |
| 6 | 있던 값을 지움 → 저장 | 저장 안 됨, "지울 수 없습니다" |
| 7 | 한 칸만 서버 오류가 나게 하고 저장 | 전부 반영 안 됨, 화면 값은 남아 있음 |
| 8 | 다른 사람이 세로 화면에서 같은 줄을 먼저 고친 뒤 저장 | `etag master`가 있으면 저장 실패, 없으면 덮어씀 |
| 9 | 코드마스터에 회사 추가 → 화면 다시 열기 | 새 회사 열이 생김 (값은 빈 칸) |
| 10 | 고치고 저장 안 한 채 다른 버전 조회 | 버릴지 묻는 창 |

## 참고

- 같은 화면을 **드래프트를 유지한 채** 만들려면 BO를 헤더(버전)-아이템(메모리여부 × 회사)으로 바꾸고 Object Page 커스텀 섹션으로 간다. 지금 구조와 드래프트를 둘 다 유지하려면 일괄 저장 static action(deep table parameter)으로 간다.
- 드래프트를 빼면 `week_from_to_filter.md` 테스트의 '드래프트 줄' 항목(8, 9)은 해당 없다.
