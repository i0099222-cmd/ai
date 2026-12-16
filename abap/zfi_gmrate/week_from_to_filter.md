# GM rate 관리 · 주차 From / To 필터

리스트 리포트 필터바의 **주차** 칸을 **From 입력 칸 + To 입력 칸**으로 만든다.
Fiori Elements 커스텀 필터(화면 확장)로 하고, 백엔드(CDS·BO·BDEF·클래스)는 바꾸지 않는다.

```
주차 [ 202620 ] ~ [ 202650 ]    메모리여부 [ 전체 ▾ ]    [실행]
```

## 원리

- 필터바에 커스텀 필터 **주차**를 하나 두고, 그 안에 입력 칸 두 개(From, To)를 둔다.
- 칸 값이 바뀌면 작은 모듈(`WeekRangeFilter.ts`)이 실제 `Week` 필드 조건 **하나**를 만들어 넣는다.

| From | To | 넣는 조건 | 백엔드로 가는 조건 |
|---|---|---|---|
| 202620 | 202650 | `BT` 202620 ~ 202650 | `Week ge '202620' and Week le '202650'` |
| 202620 | (비움) | `GE` 202620 | `Week ge '202620'` |
| (비움) | 202650 | `LE` 202650 | `Week le '202650'` |
| (비움) | (비움) | 없음 | 주차 조건 없음 |

- 조건은 FE 표준 조건이라 **실행·지우기·변형(Variant) 저장·드래프트 목록**이 평소와 같이 동작한다. 변형을 바꾸거나 지우기를 누르면 두 칸도 조건에 맞춰 다시 채워진다.
- 주차는 `YYYYWW` 6자리(char6, 1~9주는 `202605`처럼 0 채움)라서 문자 비교가 곧 시간 순서다.
- 프리스타일 앱이 아니다. 지금 `MainListExt` 같은 FE 확장이다.

## 바꿀 것

| 순서 | 파일 | 작업 |
|---|---|---|
| 1 | 메타데이터 익스텐션 (`ZC_FI_GmRate`) | `Week`의 `@UI.selectionField` 제거 (표 컬럼은 그대로) |
| 2 | `webapp/manifest.json` | 커스텀 필터 등록 |
| 3 | `webapp/ext/fragment/WeekRangeFilter.fragment.xml` | 새로 만들기 |
| 4 | `webapp/ext/fragment/WeekRangeFilter.ts` | 새로 만들기 |

`<앱 ID>`는 앱 ID(예: `zfi.gmrate`), `<앱 ID 경로>`는 그 앱 ID의 `.`을 `/`로 바꾼 것(예: `zfi/gmrate`)이다.

---

## 1. 메타데이터 익스텐션

`Week`에 붙어 있던 `@UI.selectionField`를 뺀다. 그대로 두면 같은 `Week` 필드로 필터 칸이 두 개 생긴다.

```
  // 표 컬럼만 남긴다
  @UI.lineItem: [{ position: 10 }]
  Week;
```

`@Consumption.filter: { selectionType: #INTERVAL ... }`를 붙여 두었다면 그대로 둬도 되고 빼도 된다.

---

## 2. manifest.json

리스트 리포트 target(`sap.fe.templates.ListReport`)의 `options.settings.controlConfiguration`에 추가한다.

```json
"controlConfiguration": {
  "@com.sap.vocabularies.UI.v1.SelectionFields": {
    "filterFields": {
      "WeekRange": {
        "label": "주차",
        "property": "Week",
        "template": "<앱 ID>.ext.fragment.WeekRangeFilter",
        "availability": "Default",
        "position": { "placement": "Before", "anchor": "MemoryFlag" }
      }
    }
  }
}
```

- `property`: 조건이 걸릴 실제 필드 (`Week`)
- `anchor`: 이 칸을 어느 필터 칸 앞에 둘지. 필터바에 있는 다른 필드 이름(예: `MemoryFlag`)으로 맞춘다.
- 이미 `controlConfiguration`이 있으면 그 안에 `"@com.sap.vocabularies.UI.v1.SelectionFields"` 블록만 추가한다.

---

## 3. 프래그먼트 `webapp/ext/fragment/WeekRangeFilter.fragment.xml`

```xml
<!--
  GM rate 리스트 · 커스텀 필터 '주차' (From ~ To 두 칸)
  - 두 칸은 이 필터의 조건(filterValues>)을 읽어서 보여 주기만 한다 (formatter, 한 방향)
  - 칸이 바뀌면 week.onChange 가 실제 Week 조건 하나(BT / GE / LE)를 만들어 넣는다
  - manifest template: "<앱 ID>.ext.fragment.WeekRangeFilter"
-->
<core:FragmentDefinition xmlns:core="sap.ui.core" xmlns="sap.m">
  <HBox id="weekRangeBox" alignItems="Center"
        core:require="{ week: '<앱 ID 경로>/ext/fragment/WeekRangeFilter' }">
    <Input id="weekFrom" width="8rem" maxLength="6" placeholder="From"
           value="{ path: 'filterValues>', formatter: 'week.fromValue' }"
           change="week.onChange" />
    <Text text="~" class="sapUiTinyMarginBeginEnd" />
    <Input id="weekTo" width="8rem" maxLength="6" placeholder="To"
           value="{ path: 'filterValues>', formatter: 'week.toValue' }"
           change="week.onChange" />
  </HBox>
</core:FragmentDefinition>
```

---

## 4. 모듈 `webapp/ext/fragment/WeekRangeFilter.ts`

```ts
import Event from "sap/ui/base/Event";
import HBox from "sap/m/HBox";
import Input from "sap/m/Input";
import { ValueState } from "sap/ui/core/library";

/*
  커스텀 필터 '주차' (WeekRangeFilter.fragment.xml) 의 formatter·이벤트
  - 조건 목록(filterValues>) → From / To 칸 표시
  - From / To 칸 → Week 조건 하나: 둘 다 BT, From 만 GE, To 만 LE, 둘 다 비면 조건 없음
*/

type WeekCondition = { operator: string; values: string[]; validated?: string };

const WEEK = /^\d{6}$/;

function condition(operator: string, values: string[]): WeekCondition {
	return { operator, values, validated: "NotValidated" };
}

export default {
	// 조건 → From 칸
	fromValue(conditions?: WeekCondition[]): string {
		const c = conditions?.[0];
		return c && (c.operator === "BT" || c.operator === "GE") ? c.values[0] ?? "" : "";
	},

	// 조건 → To 칸
	toValue(conditions?: WeekCondition[]): string {
		const c = conditions?.[0];
		if (c?.operator === "BT") return c.values[1] ?? "";
		if (c?.operator === "LE") return c.values[0] ?? "";
		return "";
	},

	// From / To 칸 → Week 조건
	onChange(event: Event): void {
		const box = (event.getSource() as Input).getParent() as HBox;
		const [fromInput, , toInput] = box.getItems() as Input[];

		let valid = true;
		for (const input of [fromInput, toInput]) {
			const value = input.getValue().trim();
			const bad = value !== "" && !WEEK.test(value);
			input.setValueState(bad ? ValueState.Error : ValueState.None);
			input.setValueStateText(bad ? "주차는 6자리 숫자(YYYYWW)로 넣으세요. 예: 202620" : "");
			if (bad) valid = false;
		}
		if (!valid) return;

		const from = fromInput.getValue().trim();
		const to = toInput.getValue().trim();
		const conditions: WeekCondition[] =
			from && to ? [condition("BT", [from, to])] :
			from ? [condition("GE", [from])] :
			to ? [condition("LE", [to])] : [];

		// 칸 값에 묶인 filterValues 바인딩 = 이 필터(Week)의 조건 목록. 거기에 그대로 쓴다
		// (FE 예제의 sap.fe.macros.filter.type.Value 타입이 두 방향 바인딩으로 하는 일과 같다)
		const binding = fromInput.getBinding("value");
		const path = binding?.getResolvedPath();
		if (binding && path) {
			binding.getModel().setProperty(path, conditions);
		}
	}
};
```

앱이 JavaScript면 같은 내용을 `sap.ui.define([...], function (...) { return { fromValue, toValue, onChange }; })` 형태로 옮긴다.

---

## 적용 후 확인

이 방식은 FE 문서의 커스텀 필터 구조를 따르지만, **두 칸을 조건 하나로 묶는 부분은 시스템에서 돌려 보지 않았다.** 아래 순서로 확인한다.

- [ ] 앱을 열면 필터바에 `주차 [From] ~ [To]`가 보인다. 안 보이면 manifest의 `template` 이름과 프래그먼트 경로, `anchor` 이름을 본다.
- [ ] From·To에 값을 넣고 실행 → 브라우저 개발자 도구 Network 탭에서 요청의 `$filter`에 `Week ge '…' and Week le '…'`가 들어 있는지 본다.
- [ ] `$filter`에 주차 조건이 없으면 `onChange`의 마지막 부분(바인딩에 조건 쓰기)이 안 먹는 것이다. 콘솔에서 `binding.getModel()`, `path` 값을 찍어 보고 알려 주면 그 시스템 UI5 버전에 맞게 고친다.
- [ ] `core:require` 경로(`<앱 ID 경로>/ext/fragment/WeekRangeFilter`)가 틀리면 콘솔에 모듈 로드 오류가 난다.

## 테스트

| # | 입력 | 기대 결과 |
|---|---|---|
| 1 | From `202620` | 202620 이후 주차만 |
| 2 | To `202650` | 202650까지 |
| 3 | From `202620`, To `202650` | 202620 ~ 202650 (양 끝 포함) |
| 4 | From `202650`, To `202620` | 0건 |
| 5 | From `20265` | 칸이 빨갛게 표시되고 조건은 그대로 |
| 6 | 값 넣고 지우기(Clear) | 두 칸이 비고 주차 조건 없음 |
| 7 | From·To 넣고 변형(Variant) 저장 → 다른 변형 → 다시 그 변형 | 두 칸이 저장한 값으로 다시 채워짐 |
| 8 | 편집 중(드래프트)인 줄이 있을 때 조회 | 드래프트 줄도 같은 조건으로 걸러짐 |
| 9 | 조회 후 행 클릭 → 편집 → 저장 | 상세 이동·드래프트 저장이 평소와 같음 |

## 참고

- **주차 value help**: 커스텀 칸이라 표준 value help가 자동으로 붙지 않는다. 직접 입력이 기본이라 이번엔 넣지 않았다. 필요하면 `ZI_FI_WeekVH`(`I_CalendarDate` 기반)를 칸에 따로 연결한다.
- **현재 주차 기본값**이 필요하면 같은 YYYYWW 계산(`I_CalendarDate`의 `YearWeek` 또는 ISO 계산식)으로 앱을 열 때 From·To를 채운다.

### 해 봤는데 안 된 방법

| 방법 | 결과 |
|---|---|
| 가상 필드 `WeekFrom`·`WeekTo` + `@ObjectModel.filter.transformedBy` + `IF_SADL_EXIT_FILTER_TRANSFORM` | ABAP Cloud 앱에서는 `IF_SADL_EXIT_FILTER_TRANSFORM`을 쓸 수 없고, 프로젝션에서도 `@ObjectModel.filter.transformedBy`가 not permitted다 |
| 주차 칸 하나에 범위 (`@Consumption.filter: { selectionType: #INTERVAL }`, `202620...202650` 입력) | 동작하지만 From·To 칸이 따로 없어 사용자가 헷갈린다 |
| CDS 파라미터 (`with parameters p_week_from, p_week_to`) | 드래프트 BO 엔터티(ZR/ZC)에는 붙지 않는 것으로 안다. 조회 전용 뷰라면 이게 더 간단하다 |
