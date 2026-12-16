# GM rate 관리 · 주차 From / To 필터

리스트 리포트 필터바에 **주차 From**, **주차 To** 입력 칸을 따로 만든다.
드래프트 BO(관리 앱) 그대로, UI 코드 없이 백엔드만으로 한다.

```
주차 From [ 202620 ]   주차 To [ 202650 ]   메모리여부 [ 전체 ▾ ]   [실행]
```

## 원리

- 프로젝션(ZC)에 **필터 전용 가상 필드** `WeekFrom`, `WeekTo`를 추가한다. 테이블에는 없는 필드다.
- 사용자가 From에 `202620`을 넣으면 FE는 `WeekFrom eq '202620'`을 보낸다.
- **필터 변환 클래스**가 이 조건을 실제 주차 조건 `Week >= '202620'`으로 바꿔 DB에 건다. To도 같은 방식으로 `Week <= '202650'`이 된다.
- From만, To만 넣어도 된다. 둘 다 비우면 주차 조건이 없다.
- 주차는 `YYYYWW` 6자리(char6, 1~9주는 `202605`처럼 0 채움)라서 문자 비교가 곧 시간 순서다.

## 이름 (예시 → 실제 이름으로 바꿀 곳)

| 예시 이름 | 뜻 |
|---|---|
| `ZR_FI_GmRate` / `ZC_FI_GmRate` | GM rate BO 루트 뷰 / 프로젝션 뷰 |
| `Week` | 프로젝션의 주차 필드 (char6, YYYYWW) |
| `ZCL_FI_GMRATE_WEEK_FILTER` | 필터 변환 클래스 (새로 만든다) |
| `ZI_FI_WeekVH` | 주차 value help (선택) |

## 만드는 순서

| 순서 | 오브젝트 | 작업 |
|---|---|---|
| 1 | `ZCL_FI_GMRATE_WEEK_FILTER` | 클래스 새로 만들기 |
| 2 | `ZC_FI_GmRate` (프로젝션) | 가상 필드 2개 추가 |
| 3 | `ZC_FI_GmRate` (메타데이터 익스텐션) | 필터바 배치, `Week`의 `selectionField` 제거 |
| 4 | `ZI_FI_WeekVH` (선택) | 주차 목록이 필요할 때만 |

BDEF와 서비스 정의는 고치지 않는다. 가상 필드는 읽기 전용이라 BO 동작(생성·수정·드래프트)과 무관하다.

---

## 1. 필터 변환 클래스 `ZCL_FI_GMRATE_WEEK_FILTER`

```abap
CLASS zcl_fi_gmrate_week_filter DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES if_sadl_exit.
    INTERFACES if_sadl_exit_calc_element_read.
    INTERFACES if_sadl_exit_filter_transform.
ENDCLASS.

CLASS zcl_fi_gmrate_week_filter IMPLEMENTATION.

  " 필터 전용 칸이라 값은 채우지 않는다 (표에 컬럼으로 넣지 않음)
  METHOD if_sadl_exit_calc_element_read~get_calculation_info.
  ENDMETHOD.

  METHOD if_sadl_exit_calc_element_read~calculate.
  ENDMETHOD.

  " 주차 From = x  →  Week > x-1  (= Week >= x)
  " 주차 To   = y  →  Week < y+1  (= Week <= y)
  " YYYYWW 6자리라 문자 비교 = 시간 순서. 조건 팩토리에 >= / <= 가 없어 ±1 로 건다
  METHOD if_sadl_exit_filter_transform~map_atom.
    IF iv_operator <> if_sadl_exit_filter_transform~co_operator-equals
       OR strlen( iv_value ) <> 6
       OR iv_value CN '0123456789'.
      RAISE EXCEPTION TYPE cx_sadl_exit_filter_not_supported.
    ENDIF.

    " 'WEEK' = 프로젝션의 주차 필드 이름 (대문자)
    DATA(lo_week) = cl_sadl_cond_prov_factory_pub=>create_simple_cond_factory( )->element( 'WEEK' ).
    DATA(lv_week) = CONV i( iv_value ).

    CASE iv_element.
      WHEN 'WEEKFROM'.
        ro_condition = lo_week->greater_than( |{ lv_week - 1 }| ).
      WHEN 'WEEKTO'.
        ro_condition = lo_week->less_than( |{ lv_week + 1 }| ).
      WHEN OTHERS.
        RAISE EXCEPTION TYPE cx_sadl_exit_filter_not_supported.
    ENDCASE.
  ENDMETHOD.

ENDCLASS.
```

±1로 바꾸는 이유: 조건 팩토리에서 확실히 쓸 수 있는 건 같음·보다 큼·보다 작음이라서, 이상·이하를 한 칸 옆 값으로 바꿔 건다.

| 입력 | DB에 걸리는 조건 | 뜻 |
|---|---|---|
| From `202620` | `Week > '202619'` | 202620 이상 |
| From `202601` | `Week > '202600'` | 202601 이상 (00주는 없다) |
| To `202650` | `Week < '202651'` | 202650 이하 |
| To `202653` | `Week < '202654'` | 202653 이하 (53주 있는 해) |
| From + To | 두 조건 AND | 범위 |
| `20265`, `2026AB` | 예외 | 조회 오류 |

---

## 2. 프로젝션 `ZC_FI_GmRate`: 가상 필드 추가

기존 필드는 그대로 두고 아래 두 개를 추가한다.

```
define root view entity ZC_FI_GmRate
  provider contract transactional_query
  as projection on ZR_FI_GmRate
{
  key Week,
  ...                                   // 기존 필드 그대로

  // 필터 전용 (테이블에 없음) ─────────────────────────
  @EndUserText.label: '주차 From'
  @ObjectModel.virtualElementCalculatedBy: 'ABAP:ZCL_FI_GMRATE_WEEK_FILTER'
  @ObjectModel.filter.transformedBy: 'ABAP:ZCL_FI_GMRATE_WEEK_FILTER'
  @Consumption.filter: { selectionType: #SINGLE, multipleSelections: false }
  virtual WeekFrom : abap.char( 6 ),

  @EndUserText.label: '주차 To'
  @ObjectModel.virtualElementCalculatedBy: 'ABAP:ZCL_FI_GMRATE_WEEK_FILTER'
  @ObjectModel.filter.transformedBy: 'ABAP:ZCL_FI_GMRATE_WEEK_FILTER'
  @Consumption.filter: { selectionType: #SINGLE, multipleSelections: false }
  virtual WeekTo   : abap.char( 6 )
}
```

- `#SINGLE` + `multipleSelections: false`는 칸에 값 하나만 넣게 하는 설정이다. 사용자는 숫자 6자리만 치면 된다.
- 주차 데이터 요소가 있으면 `abap.char( 6 )` 대신 그걸 쓴다.
- From·To를 필수로 하려면 `@Consumption.filter`에 `mandatory: true`를 추가한다.

---

## 3. 메타데이터 익스텐션 `ZC_FI_GmRate`

```
@Metadata.layer: #CUSTOMER
annotate entity ZC_FI_GmRate with
{
  @UI.selectionField: [{ position: 10 }]
  WeekFrom;

  @UI.selectionField: [{ position: 20 }]
  WeekTo;

  // 표 컬럼은 그대로. 원래 있던 @UI.selectionField 는 뺀다 (필터바에 주차 칸이 세 개로 안 보이게)
  @UI.lineItem: [{ position: 10 }]
  Week;
}
```

메모리여부 같은 다른 필터 칸은 `position` 30부터 이어서 둔다.

---

## 4. (선택) 주차 value help `ZI_FI_WeekVH`

From·To 칸 옆에서 주차 목록(시작일·종료일 포함)을 고르게 하고 싶을 때만 만든다. 직접 입력이 기본이면 건너뛴다.

```
@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: '주차 VH'
@Metadata.ignorePropagatedAnnotations: true
// GM rate 주차(YYYYWW) 필터용. 표준 달력 I_CalendarDate 에서 주차별 시작일·종료일을 뽑는다
define view entity ZI_FI_WeekVH
  as select from I_CalendarDate
{
      @EndUserText.label: '주차'
  key cast( YearWeek as abap.char( 6 ) ) as Week,
      @EndUserText.label: '시작일'
      min( CalendarDate )                 as WeekStartDate,
      @EndUserText.label: '종료일'
      max( CalendarDate )                 as WeekEndDate
}
where YearWeek between '202401' and '203053'   // 목록에 보여 줄 주차 범위
group by YearWeek
```

프로젝션의 `WeekFrom`, `WeekTo` 두 필드에 각각 붙인다.

```
@Consumption.valueHelpDefinition: [{ entity: { name: 'ZI_FI_WeekVH', element: 'Week' } }]
```

- `@ObjectModel.resultSet.sizeCategory: #XS`는 붙이지 않는다. 붙이면 드롭다운이 되는데, 주차는 수백 개라 팝업 목록이 맞다.
- `I_CalendarDate`의 주차 기준이 회사 주차와 같은지 Data Preview로 확인한다.
  - ISO 주차(월요일 시작)라면 `202601` → 2025-12-29 ~ 2026-01-04, `202650` → 2026-12-07 ~ 2026-12-13
  - 다르게 나오면 회사 주차 기준(일요일 시작, 회계 주차 등)이 표준 달력과 다른 것이다. 회사 주차 마스터나 `select distinct from <GM rate 테이블>`로 VH를 만든다.

---

## 적용 전 확인

- [ ] **표준 인터페이스·클래스 이름은 기억으로 쓴 것이다.** ADT에서 정의를 열어 메서드 이름·파라미터를 맞춘다.
  - `IF_SADL_EXIT_FILTER_TRANSFORM` (`map_atom`, `co_operator`)
  - `IF_SADL_EXIT_CALC_ELEMENT_READ` (`get_calculation_info`, `calculate`)
  - `CL_SADL_COND_PROV_FACTORY_PUB` (`create_simple_cond_factory`, `element`, `greater_than`, `less_than`)
  - `CX_SADL_EXIT_FILTER_NOT_SUPPORTED`
- [ ] 조건 팩토리에 이상·이하나 OR 조합 메서드가 있으면 ±1 대신 그걸 쓴다.
- [ ] `element( 'WEEK' )`의 이름이 프로젝션 주차 필드 이름(대문자)과 같은지 본다.
- [ ] `iv_element`에 `'WEEKFROM'` / `'WEEKTO'`가 대문자로 들어오는지 디버깅으로 한 번 본다.
- [ ] `Week`에 붙어 있던 `@UI.selectionField`를 뺐는지 본다.
- [ ] 표 설정(개인화)의 컬럼 목록에 From·To가 보일 수 있다. 사용자가 컬럼으로 추가하면 빈 칸으로 나온다. 거슬리면 `calculate`에서 `Week` 값을 채운다.
- [ ] 6자리 숫자가 아닌 값을 넣으면 예외가 나서 조회 오류가 난다. 오류 문구는 표준 메시지라 친절하지 않을 수 있다.

## 테스트

| # | 입력 | 기대 결과 |
|---|---|---|
| 1 | From `202620` | 202620 이후 주차만 |
| 2 | To `202650` | 202650까지 |
| 3 | From `202620`, To `202650` | 202620 ~ 202650 (양 끝 포함) |
| 4 | From `202650`, To `202620` | 0건 |
| 5 | From `202601` / To `202652` | 연초·연말 경계 주차 포함 |
| 6 | From `20265` | 조회 오류 |
| 7 | 편집 중(드래프트)인 줄이 있을 때 From·To 조회 | 드래프트 줄도 같은 조건으로 걸러진다 |
| 8 | From·To 넣고 행 클릭 → 편집 → 저장 | 상세 이동·드래프트 저장이 평소와 같다 |

## 참고: 고르지 않은 방법

| 방법 | 안 고른 이유 |
|---|---|
| 주차 칸 하나에 범위 (`@Consumption.filter: { selectionType: #INTERVAL }`, `202620...202650` 입력) | 코드는 없지만 From·To 칸이 따로 없어 사용자가 헷갈린다 |
| CDS 파라미터 (`with parameters p_week_from, p_week_to`) | 드래프트 BO 엔터티(ZR/ZC)에는 붙지 않는 것으로 안다. 조회 전용 뷰라면 이게 더 간단하다. 두 칸 모두 필수 입력이 된다 |
