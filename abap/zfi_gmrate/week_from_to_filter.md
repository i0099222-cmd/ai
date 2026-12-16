# GM rate 관리 · 주차 From / To 필터 (FE 커스텀 필터)

리스트 리포트 필터바의 **주차**를 **From 칸 + To 칸**으로 만든다.
Fiori Elements **커스텀 필터**(manifest 등록 + 프래그먼트 + 작은 TypeScript 모듈)다. SADL 필터 변환(`transformedBy`)이 아니고, 백엔드는 `Week` 칸만 있으면 된다.

```
버전 [          ]   주차 [202620] ~ [202640]   메모리여부 [          ]   [Go]
[ GM rate | History ]
  → 두 탭 모두 Week ge '202620' and Week le '202640' 으로 읽는다
```

> **이전 판은 동작하지 않았다.** manifest 키 `WeekRange`, 모델에 조건 배열을 직접 쓰는 방식 둘 다 FE 1.120에서 조건이 걸리지 않는 것을 확인하고 고쳤다. 이미 넣었으면 [이전 판에서 바뀐 것](#이전-판에서-바뀐-것)대로 바꾼다.

같이 보는 문서: 앱 [`gmrate_app_typescript.md`](gmrate_app_typescript.md) · 백엔드 [`gmrate_backend.md`](gmrate_backend.md)

## 원리

FE는 커스텀 필터 값을 `filterValues` 모델에 **문자열 하나**로 둔다. 이 문자열이 그대로 `Week` 조건이 된다.

| From | To | `filterValues` 문자열 | Week 조건 | 백엔드 `$filter` |
|---|---|---|---|---|
| 202620 | 202640 | `202620...202640` | BT | `Week ge '202620' and Week le '202640'` |
| 202620 | (비움) | `>=202620` | GE | `Week ge '202620'` |
| (비움) | 202640 | `<=202640` | LE | `Week le '202640'` |
| (비움) | (비움) | 빈 문자열 | 없음 | 주차 조건 없음 |

```
From / To 칸 ── 바뀌면 onChange ──▶ CustomData  (filterValues 에 두 방향 바인딩)
                                      │  "202620...202640"
                                      ▼
                    FE: 문자열 → 필터바 조건  Week BT 202620 ~ 202640
                                      │  [Go] · 탭 전환
                                      ▼
                    ListExt.onViewNeedsRefresh(filterConditions)
                                      │
                                      ▼
        GmRate · GmRateHistory 읽기   $filter=Week ge '202620' and Week le '202640'
```

- **칸 → 조건**: 칸이 바뀌면 `onChange`가 문자열을 만들어 `CustomData`에 넣는다. `CustomData`는 `filterValues`에 두 방향으로 묶여 있어서 FE가 바뀐 걸 알고 조건으로 바꾼다. 모델에 직접 `setProperty`하면 FE가 모른다 (이전 판의 문제).
- **조건 → 칸**: 두 칸은 같은 문자열을 formatter로 읽어 보여 준다. 변형 불러오기 · 지우기 · 코드(`setFilterValues`)로 조건이 바뀌어도 두 칸이 다시 채워진다.
- 주차는 `YYYYWW` 6자리 문자(1~9주는 `202605`처럼 0 채움)라 문자 비교가 곧 시간 순이다.
- 두 탭은 우리 컨트롤러가 읽으므로 이 조건이 GM rate 탭과 History 탭에 똑같이 걸린다.

## 바꿀 것

| 순서 | 대상 | 작업 |
|---|---|---|
| 1 | 백엔드 | 확인만: `Week`가 `ZC_FI_GmRate`·`ZR_FI_GmRateHist`에 있고, 메타데이터 확장에서 `Week`에 `@UI.selectionField`가 없다 |
| 2 | `webapp/manifest.json` | 커스텀 필터 등록. **키 `Week`** |
| 3 | `webapp/ext/fragment/WeekRangeFilter.fragment.xml` | 새로 |
| 4 | `webapp/ext/fragment/WeekRangeFilter.ts` | 새로 |

`<앱 ID>`는 앱 ID(예: `zfi.gmrate`), `<앱 ID 경로>`는 그 `.`을 `/`로 바꾼 것(예: `zfi/gmrate`)이다.

---

## 1. 백엔드 (확인만)

[`gmrate_backend.md`](gmrate_backend.md) 그대로면 바꿀 것이 없다.

| 어디 | 있어야 하는 것 | 없으면 |
|---|---|---|
| `ZR_FI_GmRate` → `ZC_FI_GmRate` | `Week` 칸 (2-2, 2-3) | 필터 칸이 생기지 않는다 |
| `ZR_FI_GmRateHist` | `substring( version, 1, 6 ) as Week` (2-5) | History 탭에 '읽지 못했습니다' |
| 메타데이터 확장 | `Week`에 `@UI.selectionField` **없음** (2-4) | 주차 칸이 두 개 생긴다 |

```
  // 메타데이터 확장: 표 컬럼만 남긴다
  @UI.lineItem: [{ position: 60 }]
  Week;
```

`@Consumption.filter: { selectionType: #INTERVAL … }`가 붙어 있었다면 그대로 둬도 되고 빼도 된다.

---

## 2. manifest.json

리스트 리포트 target(`GmRateList`)의 `options.settings`에 `controlConfiguration`을 더한다. `views`(탭 2개)는 [`gmrate_app_typescript.md`](gmrate_app_typescript.md) 3-2 그대로다.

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

- **키는 `Week` (= `property`).** 키가 다르면(예: `WeekRange`) FE가 조건을 그 키 이름으로 둔다. 그러면 `Week` 조건이 아니라서 요청이 나가지 않고 두 탭이 0건이 된다 (확인함).
- `anchor`: 이 칸을 어느 필터 칸 앞에 둘지. `"Before"` + `MemoryFlag` → `버전 | 주차 | 메모리여부`.
- `availability: "Default"`: 처음부터 필터바에 보인다.
- 이미 `controlConfiguration`이 있으면 그 안에 `"@com.sap.vocabularies.UI.v1.SelectionFields"` 블록만 더한다.

---

## 3. 프래그먼트 `webapp/ext/fragment/WeekRangeFilter.fragment.xml`

```xml
<!--
  GM rate 리스트 · 커스텀 필터 '주차' (From ~ To 두 칸)
  - filterValues> = FE 가 둔 이 필터의 값 (문자열 하나: 202620...202650 / >=202620 / <=202650 / 비움)
  - From / To 칸은 그 값을 읽어 보여 주기만 한다 (formatter)
  - 칸이 바뀌면 week.onChange 가 값을 새로 만들어 CustomData 에 넣는다 (두 방향) → FE 가 Week 조건으로 바꾼다
  - manifest template: "<앱 ID>.ext.fragment.WeekRangeFilter"
-->
<core:FragmentDefinition xmlns:core="sap.ui.core" xmlns="sap.m">
	<HBox alignItems="Center" core:require="{ week: '<앱 ID 경로>/ext/fragment/WeekRangeFilter' }">
		<customData>
			<core:CustomData key="weekRange" value="{filterValues>}" />
		</customData>
		<Input width="8rem" maxLength="6" placeholder="From"
			value="{ path: 'filterValues>', formatter: 'week.fromValue' }"
			valueState="{ path: 'filterValues>', formatter: 'week.noError' }"
			change="week.onChange" />
		<Text text="~" class="sapUiTinyMarginBeginEnd" />
		<Input width="8rem" maxLength="6" placeholder="To"
			value="{ path: 'filterValues>', formatter: 'week.toValue' }"
			valueState="{ path: 'filterValues>', formatter: 'week.noError' }"
			change="week.onChange" />
	</HBox>
</core:FragmentDefinition>
```

- **`CustomData` 줄이 핵심이다.** 이 줄이 `filterValues`에 두 방향으로 묶인 유일한 자리다. `key="weekRange"`는 모듈의 `HOLDER_KEY`와 같아야 한다.
- `valueState` 바인딩: 조건이 새로 들어오면(정상 입력 · 변형 · 지우기) 빨간 표시를 지운다.
- 입력 칸에 id를 주지 않았다. FE가 필터 칸 내용을 복제할 때가 있어 고정 id가 겹치지 않게 한다.

---

## 4. 모듈 `webapp/ext/fragment/WeekRangeFilter.ts`

```ts
import Event from "sap/ui/base/Event";
import HBox from "sap/m/HBox";
import Input from "sap/m/Input";
import { ValueState } from "sap/ui/core/library";

/*
  커스텀 필터 '주차' (WeekRangeFilter.fragment.xml) 의 formatter · 이벤트

  FE 는 커스텀 필터 값을 filterValues 모델에 문자열 하나로 둔다. 그 문자열이 곧 Week 조건이다
      202620...202650   Week BT 202620 ~ 202650   (From, To 둘 다)
      >=202620          Week GE 202620            (From 만)
      <=202650          Week LE 202650            (To 만)
      (빈 문자열)        조건 없음
  - 문자열 → 칸: fromValue / toValue (formatter). 변형 불러오기 · 지우기 때도 이걸로 다시 채워진다
  - 칸 → 문자열: onChange 가 만들어 CustomData(두 방향 바인딩)에 넣는다
    model.setProperty 로 직접 쓰면 FE 가 바뀐 걸 모른다. 바인딩을 거쳐야 FE 가 조건으로 바꾼다
*/

type WeekRange = { from: string; to: string };

const WEEK = /^\d{6}$/;
const HOLDER_KEY = "weekRange";   // 프래그먼트 CustomData key

// filterValues 문자열 → From / To
function parse(text: unknown): WeekRange {
	const value = typeof text === "string" ? text.split(",")[0].trim() : "";
	let match: RegExpExecArray | null;
	if ((match = /^(.*)\.\.\.(.*)$/.exec(value))) return { from: match[1], to: match[2] };
	if ((match = /^>=(.*)$/.exec(value))) return { from: match[1], to: "" };
	if ((match = /^<=(.*)$/.exec(value))) return { from: "", to: match[1] };
	if ((match = /^=?(\d{6})$/.exec(value))) return { from: match[1], to: match[1] };   // 한 주 (EQ)
	return { from: "", to: "" };
}

// From / To → filterValues 문자열
function format(range: WeekRange): string {
	if (range.from && range.to) return `${range.from}...${range.to}`;
	if (range.from) return `>=${range.from}`;
	if (range.to) return `<=${range.to}`;
	return "";
}

function mark(input: Input, message: string): void {
	input.setValueState(message ? ValueState.Error : ValueState.None);
	input.setValueStateText(message);
}

export default {
	fromValue(text: unknown): string {
		return parse(text).from;
	},

	toValue(text: unknown): string {
		return parse(text).to;
	},

	// 조건이 새로 들어오면(정상 입력 · 변형 · 지우기) 빨간 표시를 없앤다
	noError(): ValueState {
		return ValueState.None;
	},

	onChange(event: Event): void {
		const box = (event.getSource() as Input).getParent() as HBox;
		const [fromInput, , toInput] = box.getItems() as Input[];
		const range = { from: fromInput.getValue().trim(), to: toInput.getValue().trim() };

		const badFrom = range.from !== "" && !WEEK.test(range.from);
		const badTo = range.to !== "" && !WEEK.test(range.to);
		const reversed = !badFrom && !badTo && range.from !== "" && range.to !== "" && range.from > range.to;
		mark(fromInput, badFrom ? "주차는 6자리 숫자(YYYYWW)로 넣으세요. 예: 202620" : "");
		mark(toInput, badTo ? "주차는 6자리 숫자(YYYYWW)로 넣으세요. 예: 202650" : reversed ? "To 가 From 보다 앞입니다" : "");
		if (badFrom || badTo || reversed) {
			return;   // 조건은 그대로 둔다
		}

		const holder = box.getCustomData().find((data) => data.getKey() === HOLDER_KEY);
		holder?.setValue(format(range));
	}
};
```

- 형식이 틀리거나 To가 From보다 앞이면 그 칸만 빨갛게 하고 **조건은 바꾸지 않는다**.
- 앱이 JavaScript면 같은 내용을 `sap.ui.define(["sap/ui/core/library"], function (library) { … return { fromValue, toValue, noError, onChange }; })`로 옮긴다.

---

## 확인 · 테스트

| # | 할 일 | 기대 결과 |
|---|---|---|
| 1 | From `202620` → [Go] | 두 탭 모두 202620 이후. Network 요청 `$filter=Week ge '202620'` |
| 2 | To `202650` (From 비움) → [Go] | 202650까지. `Week le '202650'` |
| 3 | From `202620`, To `202640` → [Go] | 그 범위 (양 끝 포함). `Week ge '202620' and Week le '202640'` |
| 4 | From `20265` | From 칸 빨간색 "6자리 숫자", 조건 그대로 |
| 5 | From `202650`, To `202620` | To 칸 빨간색 "To 가 From 보다 앞입니다", 조건 그대로 |
| 6 | 3번 뒤 History 탭 | 같은 범위 (탭을 바꿀 때도 같은 조건으로 다시 읽는다) |
| 7 | From·To 넣고 변형 저장 → 다른 변형 → 다시 그 변형 | 두 칸이 저장한 값으로 다시 채워짐 |
| 8 | 두 칸 비우고 [Go] | 주차 조건 없음 |

## 문제 해결

| 증상 | 볼 곳 |
|---|---|
| 필터바에 주차가 없다 | manifest `template` 이름, 파일 위치 `webapp/ext/fragment/`, `anchor` 이름 |
| 콘솔 `failed to load '…/WeekRangeFilter.js'` | `core:require` 경로 `<앱 ID 경로>` (점이 아니라 `/`) |
| 값을 넣고 [Go]를 눌러도 `$filter`에 주차가 없다 / 두 탭 0건 | manifest 키가 `Week`인지, 프래그먼트에 `CustomData` 줄이 있는지, `key="weekRange"`와 `HOLDER_KEY`가 같은지 |
| 주차 칸이 두 개 | 메타데이터 확장의 `Week`에 `@UI.selectionField`가 남아 있다 |
| History 탭만 '읽지 못했습니다' | `ZR_FI_GmRateHist`에 `Week`가 없다 |
| 변형을 바꿔도 두 칸이 그대로 | 입력 칸 `value` 바인딩 `{ path: 'filterValues>', formatter: 'week.fromValue' }` |

## 참고

- **현재 주차 기본값**: 코드에서 `this.base.getExtensionAPI().setFilterValues("Week", "GE", "202651")`(또는 `"BT", [from, to]`)로 넣으면 조건과 두 칸이 같이 채워진다 (확인함). 앱을 열자마자 하는 첫 조회(`initialLoad`)에 걸리게 할 호출 위치는 아직 맞춰 보지 않았다. 필요하면 말해 준다.
- **주차 값 도움말**: 커스텀 칸이라 표준 값 도움말이 자동으로 붙지 않는다. 직접 입력이 기본이라 넣지 않았다.

## 이전 판에서 바뀐 것

| 무엇 | 이전 | 지금 | 이유 |
|---|---|---|---|
| manifest 키 | `WeekRange` | **`Week`** (`property`와 같게) | 키 이름으로 조건이 생겨 `$filter`에 안 들어갔다 |
| 칸 → 조건 | `binding.getModel().setProperty(path, [조건 배열])` | 문자열을 `CustomData`에 (두 방향 바인딩) | FE는 문자열을 기대하고, 바인딩을 거친 변경만 조건으로 바꾼다. 이전 방식은 조건이 그대로였다 |
| formatter | 조건 배열을 읽음 | 문자열을 읽음 | 같은 이유. 이전 방식은 변형을 불러와도 칸이 비어 있었다 |
| 입력 검사 | 6자리 형식만 | 형식 + To가 From보다 앞인지 | |
| 칸 id | `weekFrom`, `weekTo` | 없음 | 복제 때 id 충돌 방지 |
| 테스트 | 드래프트 줄 항목 | 없음 | 드래프트를 뺐다 |

## 해 봤는데 안 된 방법 · 다른 방법

| 방법 | 결과 |
|---|---|
| 가상 칸 `WeekFrom`·`WeekTo` + `@ObjectModel.filter.transformedBy` + `IF_SADL_EXIT_FILTER_TRANSFORM` (SADL 필터 변환) | ABAP Cloud에서는 인터페이스를 쓸 수 없고, 어노테이션도 not permitted |
| 주차 칸 하나에 범위 (`#INTERVAL`, `202620...202650` 입력) | 동작하지만 칸이 하나라 헷갈린다 |
| CDS 파라미터 | RAP BO 엔터티(R/C)에는 파라미터를 붙일 수 없다 (드래프트와 무관) |
| 키 `WeekRange` / 모델에 조건 배열 직접 쓰기 | 조건이 걸리지 않는다 (이전 판, 확인함) |
| CDS 별칭 `week as WeekFrom` · `week as WeekTo` + 표준 필터 칸 2개 + 컨트롤러에서 `Week` 조건으로 변환 | 가능하다. 백엔드에 칸 2개를 더해야 해서 이번엔 커스텀 필터로 갔다 |

## 검증한 것

| 대상 | 방법 | 결과 |
|---|---|---|
| FE 동작 근거 | SAPUI5 1.120 소스: `sap.fe.macros` `CustomFilterFieldContentWrapper` · `filter/type/Value`, `sap.fe.core` 필터바 변환기, `sap.fe.templates` `MultipleModeControl` | `filterValues` = 문자열, 바인딩 변경(`propertyChange`)만 조건에 반영, 커스텀 필터 조건 이름 = manifest 키, `onViewNeedsRefresh`는 [Go]·탭 전환 때 |
| 프래그먼트 + 모듈 | SAPUI5 1.120.53을 브라우저(Chromium)에 띄워 FE `CustomFilterFieldContentWrapper`에 넣고 실제로 입력 | 아래 표대로 |
| 앱 전체 | UI5 tooling + FE 목 서버로 GM rate 앱(manifest · 컨트롤러 · 프래그먼트 그대로)을 띄워 From `202620` / To `202640` → [Go] | `GmRate`·`GmRateHistory` 요청 둘 다 `$filter=Week ge '202620' and Week le '202640'`, 두 탭 4줄. 탭 전환 때도 같은 조건으로 다시 읽음. 키를 `WeekRange`로 바꾸면 요청이 안 나가고 0줄 |
| 타입 | Fiori tools `tsconfig`, UI5 1.120.53 타입으로 `tsc` | 오류 없음 |

```
입력                               FE 조건 (filterValues)    칸 표시
From 202620                        GE 202620  (">=202620")   202620 ~ (빈칸)
To 202650                          BT 202620~202650          202620 ~ 202650
From 지움                          LE 202650                 (빈칸) ~ 202650
To 지움                            없음 ("")                 (빈칸) ~ (빈칸)
From 20265                         없음 (그대로)             From 빨간색
From 202650, To 202620             GE 202650 (그대로)        To 빨간색 "To 가 From 보다 앞입니다"
변형 = BT 202601~202610            BT 202601~202610          202601 ~ 202610, 빨간색 지워짐
변형 = GE 202640                   GE 202640                 202640 ~ (빈칸)
지우기                             없음                      (빈칸) ~ (빈칸)
setFilterValues BT 202610~202620   BT 202610~202620          202610 ~ 202620
이전 판 방식 (배열 setProperty)    없음 (안 바뀜)            (빈칸) ~ (빈칸)
```

- **안 한 것**: 실제 S/4HANA 시스템, 변형 저장 자체(목 환경에 변형 저장소가 없다. 변형을 불러올 때와 같은 경로인 조건 설정으로 대신 확인).
