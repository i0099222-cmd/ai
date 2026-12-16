# GM rate 백엔드 · 테이블 · CDS · BDEF · 서비스 (드래프트 없음, ABAP Cloud)

회사별 가로 화면 앱([`gmrate_app_typescript.md`](gmrate_app_typescript.md))이 쓰는 백엔드 전부.
설계 개요는 [`company_pivot_input.md`](company_pivot_input.md), 주차 From~To 필터는 [`week_from_to_filter.md`](week_from_to_filter.md).

> 이름은 예시다. 이미 있는 객체는 **이름을 그대로 두고 내용만 맞춘다.** 바꿀 이름은 [9. 이름](#9-이름-예시--실제-이름) 표에 모았다.

## 한눈에 보기

```
[테이블]        [CDS · BDEF]                      [서비스 ZUI_FI_GMRATE]
ztfi_gmrate     ZR_FI_GmRate ──▶ ZC_FI_GmRate ──▶ GmRate          ▶ GM rate 탭, 생성·수정 창
                BDEF R           BDEF C
                zbp_r_fi_gmrate
                 └─ save_modified ─┐
ztfi_gmrate_h   ◀──────────────────┘
ztfi_gmrate_h   ZR_FI_GmRateHist ───────────────▶ GmRateHistory   ▶ History 탭
코드마스터      ZI_FI_GmRateCompany ────────────▶ Company         ▶ 회사 열 (열 개수)
```

| 객체 | 종류 | 할 일 | 하는 일 |
|---|---|---|---|
| `ztfi_gmrate` | 테이블 | 있으면 그대로 | 한 건 = 버전 · 메모리여부 · 회사코드 · GM rate |
| `ztfi_gmrate_h` | 테이블 | 새로 | 변경 이력 (History 탭) |
| `ZI_FI_GmRateCompany` | CDS | 새로 | 열이 될 회사 = 코드마스터에서 회사만 |
| `ZR_FI_GmRate` | CDS (BO 루트) | 수정 | 회사 연결(`_Company`), 관리 칸 |
| `ZC_FI_GmRate` | CDS (프로젝션) + MDE | 수정 | 앱에 보이는 칸 + 법인명, 필터바 칸 |
| `ZR_FI_GmRateHist` | CDS | 새로 | 이력 조회, `Week` 칸 |
| `ZR_FI_GmRate` | BDEF (R) | 수정 | 드래프트 제거, 키 잠금, 주차 채우기, 검증, 이력 저장 |
| `ZC_FI_GmRate` | BDEF (C) | 수정 | 드래프트 제거 |
| `zbp_r_fi_gmrate` | 행동 구현 클래스 | 수정 | 권한, `setWeek`, `checkValues`, `save_modified` |
| `ZUI_FI_GMRATE` | 서비스 정의 | 수정 | `GmRate`, `GmRateHistory`, `Company` 노출 |
| `ZUI_FI_GMRATE_O4` | 서비스 바인딩 (OData V4 - UI) | 다시 게시 | |
| `zcl_fi_gmrate_check` | 클래스 (선택) | 새로 | 화면 없이 생성·수정·이력·검증 확인 |

## 0. 지금 드래프트 BO에서 바꿀 것

BO가 드래프트로 이미 있으면 아래만 지우고 1~5번 코드와 맞춘다. **BDEF R · BDEF C · 클래스는 한꺼번에 활성화한다** (`Ctrl+Shift+F3`). 하나씩 하면 C의 `use draft`가 R과 안 맞아 오류가 난다.

| 어디 | 지울 것 |
|---|---|
| BDEF R | `with draft;`, `draft table …`, `total etag …`, `draft action Edit / Activate / Discard / Resume;`, `draft determine action Prepare …;` |
| BDEF C | `use draft;`, `use action Edit / Activate / Discard / Resume / Prepare;` |
| 행동 구현 클래스 | `%is_draft`를 쓰는 줄 (`%tky`는 그대로 써도 된다) |
| 드래프트 테이블 `zd_…` | 활성화가 끝나고 쓰는 곳이 없으면 삭제 |
| 서비스 바인딩 | 다시 게시 (메타데이터에서 드래프트가 빠진다) |

---

## 1. 테이블

### 1-1. `ztfi_gmrate` (참고용 · 있으면 그대로)

이미 있으면 만들지 않는다. **`local_last_changed_at`만 없으면 추가한다** (BDEF `etag master`가 쓴다. 다른 사람이 먼저 고친 줄을 덮어쓰지 않게 막는다).

```
@EndUserText.label : 'GM rate'
@AbapCatalog.enhancement.category : #NOT_EXTENSIBLE
@AbapCatalog.tableCategory : #TRANSPARENT
@AbapCatalog.deliveryClass : #A
@AbapCatalog.dataMaintenance : #RESTRICTED
define table ztfi_gmrate {
  key client            : abap.clnt not null;
  key version           : abap.char(9) not null;     // 202650_01
  key memory_flag       : abap.char(1) not null;     // M = memory, N = non_memory
  key company_code      : abap.char(4) not null;     // 코드마스터 회사코드
  week                  : abap.char(6);              // 202650 (버전 앞 6자리, determination 이 채움)
  gm_rate               : abap.dec(5,2);             // -999.99 ~ 999.99
  created_by            : abp_creation_user;
  created_at            : abp_creation_tstmpl;
  local_last_changed_by : abp_locinst_lastchange_user;
  local_last_changed_at : abp_locinst_lastchange_tstmpl;
  last_changed_at       : abp_lastchange_tstmpl;
}
```

### 1-2. `ztfi_gmrate_h` (이력 · 새로)

as-is에 이력 테이블이 있으면 그걸 쓰고 2-5 CDS만 그 테이블에 맞춘다.
키에 `changed_at`이 들어 있어서 한 칸을 여러 번 고치면 이력이 여러 줄 쌓인다. 한 번 저장에서 바뀐 칸은 모두 **같은 `changed_at`**이라 History 탭에서 한 줄로 묶인다.

```
@EndUserText.label : 'GM rate 변경 이력'
@AbapCatalog.enhancement.category : #NOT_EXTENSIBLE
@AbapCatalog.tableCategory : #TRANSPARENT
@AbapCatalog.deliveryClass : #A
@AbapCatalog.dataMaintenance : #RESTRICTED
define table ztfi_gmrate_h {
  key client       : abap.clnt not null;
  key version      : abap.char(9) not null;          // ztfi_gmrate 와 같은 타입
  key memory_flag  : abap.char(1) not null;
  key company_code : abap.char(4) not null;
  key changed_at   : abp_lastchange_tstmpl not null; // 한 번 저장 = 같은 값
  changed_by       : abp_lastchange_user;
  gm_rate          : abap.dec(5,2);                  // 바뀐 뒤 값
}
```

---

## 2. CDS

### 2-1. `ZI_FI_GmRateCompany` (열이 될 회사)

**이 CDS가 돌려주는 회사 = 화면의 회사 열.** 코드마스터에 회사를 넣으면 앱 [이동] 때 열이 생긴다. `←` 표시 줄을 코드마스터에 맞춘다.

```
@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'GM rate 회사 (화면 열)'
@ObjectModel.resultSet.sizeCategory: #XS
define view entity ZI_FI_GmRateCompany
  as select from zcmt_code_master            // ← 코드마스터 테이블 또는 CDS
{
  key company_code as CompanyCode,           // ← 회사코드 칸
      company_name as CompanyName,           // ← 법인명 칸
      sort_order   as SortOrder              // ← 표시 순서 칸 (없으면 이 줄을 지운다)
}
where code_group = 'COMPANY'                 // ← 코드 그룹이 섞여 있을 때만
  and use_flag   = 'X'                       // ← 사용 여부 칸이 있을 때만
```

- 코드마스터가 여러 코드 그룹을 한 테이블에 담고 있지 않으면 `code_group` 줄을, 사용 여부 칸이 없으면 `use_flag` 줄을 지운다 (둘 다 없으면 `where` 통째로).
- 열 순서: `SortOrder`가 있으면 앱 `gmRateConfig.ts`의 `COMPANY_ORDER = "SortOrder"`. 없으면 이 줄을 지우고 `COMPANY_ORDER = ""` (회사코드 순).
- `@ObjectModel.resultSet.sizeCategory: #XS`: 회사코드 값 도움말이 드롭다운으로 나온다.

### 2-2. `ZR_FI_GmRate` (BO 루트)

```
@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'GM rate'
define root view entity ZR_FI_GmRate
  as select from ztfi_gmrate
  association [0..1] to ZI_FI_GmRateCompany as _Company on $projection.CompanyCode = _Company.CompanyCode
{
      @EndUserText.label: '버전'
  key version               as Version,
      @EndUserText.label: '메모리여부'
  key memory_flag           as MemoryFlag,
      @EndUserText.label: '회사코드'
  key company_code          as CompanyCode,
      @EndUserText.label: '주차'
      week                  as Week,
      @EndUserText.label: 'GM rate (%)'
      gm_rate               as GmRate,
      @Semantics.user.createdBy: true
      created_by            as CreatedBy,
      @Semantics.systemDateTime.createdAt: true
      created_at            as CreatedAt,
      @Semantics.user.localInstanceLastChangedBy: true
      local_last_changed_by as LocalLastChangedBy,
      @Semantics.systemDateTime.localInstanceLastChangedAt: true
      local_last_changed_at as LocalLastChangedAt,
      @Semantics.systemDateTime.lastChangedAt: true
      last_changed_at       as LastChangedAt,

      _Company
}
```

- 관리 칸 5개의 `@Semantics`가 있어야 managed가 생성자·변경일시를 알아서 채운다. 그중 `LocalLastChangedAt`이 ETag다.
- `_Company`는 법인명을 가져오려고 붙였다.

### 2-3. `ZC_FI_GmRate` (프로젝션)

```
@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'GM rate'
@Metadata.allowExtensions: true
define root view entity ZC_FI_GmRate
  provider contract transactional_query
  as projection on ZR_FI_GmRate
{
  key Version,
  key MemoryFlag,
      @Consumption.valueHelpDefinition: [{ entity: { name: 'ZI_FI_GmRateCompany', element: 'CompanyCode' } }]
      @ObjectModel.text.element: [ 'CompanyName' ]
  key CompanyCode,
      @EndUserText.label: '법인명'
      _Company.CompanyName as CompanyName,
      Week,
      GmRate,
      LocalLastChangedAt,

      _Company
}
```

- `CompanyName`은 연결(`_Company`)에서 온 칸이라 읽기 전용이다. 앱은 생성할 때 보내지 않는다.
- `LocalLastChangedAt`은 BDEF C의 `use etag` 때문에 빼면 안 된다.

### 2-4. 메타데이터 확장 `ZC_FI_GmRate`

```
@Metadata.layer: #CUSTOMER
@UI.headerInfo: { typeName: 'GM rate', typeNamePlural: 'GM rate' }
annotate entity ZC_FI_GmRate with
{
  @UI.selectionField: [{ position: 10 }]
  @UI.lineItem:       [{ position: 10 }]
  Version;

  @UI.selectionField: [{ position: 20 }]
  @UI.lineItem:       [{ position: 20 }]
  MemoryFlag;

  @UI.lineItem: [{ position: 30 }]
  CompanyCode;

  @UI.lineItem: [{ position: 40 }]
  CompanyName;

  @UI.lineItem: [{ position: 50 }]
  GmRate;

  // 주차 From~To 는 manifest 사용자 정의 필터 (week_from_to_filter.md). selectionField 를 달지 않는다
  @UI.lineItem: [{ position: 60 }]
  Week;
}
```

- 필터바: `Version`, `MemoryFlag` + manifest의 주차 From~To. 탭 안 표는 앱이 그리므로 `@UI.lineItem`은 표준 표용(지금은 안 보임)이라 그대로 둬도 된다.

### 2-5. `ZR_FI_GmRateHist` (이력)

```
@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'GM rate 변경 이력'
define view entity ZR_FI_GmRateHist
  as select from ztfi_gmrate_h
{
      @EndUserText.label: '버전'
  key version                    as Version,
      @EndUserText.label: '메모리여부'
  key memory_flag                as MemoryFlag,
      @EndUserText.label: '회사코드'
  key company_code               as CompanyCode,
      @EndUserText.label: '변경일시'
  key changed_at                 as ChangedAt,
      @EndUserText.label: '변경자'
      changed_by                 as ChangedBy,
      @EndUserText.label: 'GM rate (%)'
      gm_rate                    as GmRate,
      @EndUserText.label: '주차'
      substring( version, 1, 6 ) as Week          // 필터바 주차 조건이 History 탭에도 걸리게
}
```

**필터바에 있는 칸은 이 CDS에도 같은 이름으로 있어야 한다.** History 탭도 필터바 조건(`Version`, `MemoryFlag`, `Week`)으로 읽는다. 없는 칸으로 조건이 걸리면 History 탭에 '읽지 못했습니다'가 뜬다. 필터바 칸을 늘리면 여기도 늘린다.

---

## 3. BDEF

### 3-1. R `ZR_FI_GmRate`

```
managed with additional save implementation in class zbp_r_fi_gmrate unique;
strict ( 2 );

define behavior for ZR_FI_GmRate alias GmRate
persistent table ztfi_gmrate
lock master
authorization master ( global )
etag master LocalLastChangedAt
{
  create;
  update;
  delete;

  // 키는 만들 때 넣고, 그 뒤엔 GM rate 만 고친다
  field ( mandatory : create, readonly : update ) Version, MemoryFlag, CompanyCode;
  field ( readonly ) Week, CreatedBy, CreatedAt, LocalLastChangedBy, LocalLastChangedAt, LastChangedAt;

  determination setWeek on modify { create; }
  validation checkValues on save { create; }

  mapping for ztfi_gmrate
  {
    Version            = version;
    MemoryFlag         = memory_flag;
    CompanyCode        = company_code;
    Week               = week;
    GmRate             = gm_rate;
    CreatedBy          = created_by;
    CreatedAt          = created_at;
    LocalLastChangedBy = local_last_changed_by;
    LocalLastChangedAt = local_last_changed_at;
    LastChangedAt      = last_changed_at;
  }
}
```

| 칸 | 생성 | 수정 | 누가 채우나 |
|---|---|---|---|
| `Version`, `MemoryFlag`, `CompanyCode` | 필수 | 잠김 | 앱 |
| `GmRate` | 입력 | 입력 | 앱 (빈 칸은 앱이 0으로 보낸다) |
| `Week` | 잠김 | 잠김 | `setWeek` (버전 앞 6자리) |
| `CreatedBy` … `LastChangedAt` | 잠김 | 잠김 | managed 런타임 (`@Semantics`) |

- `with additional save`: managed가 `ztfi_gmrate`를 저장하고, 같은 저장 안에서 `save_modified`가 이력을 더 쓴다.
- `authorization master ( global )`: 사용자 단위 권한. 지금 BO가 `( instance )`이고 그 구현이 있으면 그대로 둔다.
- `mapping for`: CDS 별칭(`MemoryFlag`)과 테이블 칸(`memory_flag`)의 이름이 달라서 하나씩 적는다. 지금 매핑이 있으면 그대로.
- 테이블에 버전 · 메모리여부 · 회사 · GM rate · 주차 말고 **필수 칸이 더 있으면** `setWeek`처럼 determination으로 채운다. 그러면 앱은 손대지 않아도 된다.

### 3-2. C `ZC_FI_GmRate`

```
projection;
strict ( 2 );

define behavior for ZC_FI_GmRate alias GmRate
use etag
{
  use create;
  use update;
  use delete;
}
```

삭제는 앱에 버튼이 없다. `use delete`는 확인 클래스의 정리 단계와 나중의 [삭제] 버튼을 위해 둔다.

---

## 4. 행동 구현 클래스 `zbp_r_fi_gmrate`

BDEF R을 활성화한 뒤 첫 줄의 클래스 이름에서 `Ctrl+1` → 클래스 만들기. 전역 클래스는 비워 두고, **Local Types** 탭에 4-2 코드를 넣는다.

| 메서드 | 언제 | 하는 일 |
|---|---|---|
| `get_global_authorizations` | 생성·수정·삭제 요청마다 | 지금은 모두 허용. 권한 객체가 정해지면 `AUTHORITY-CHECK` 결과로 바꾼다 |
| `setWeek` | 생성할 때 | `Week` = `Version` 앞 6자리 (`202650_01` → `202650`) |
| `checkValues` | 저장 직전 (생성 건) | 버전 형식 · `M`/`N` · 코드마스터 회사. **하나라도 틀리면 그 저장 전체가 거절된다** (앱의 '전부 아니면 전부'와 같다) |
| `save_modified` | DB 저장할 때 | 생성 건과 GM rate를 고친 건을 이력 테이블에 같은 변경일시로 |

### 4-1. 전역 클래스

```abap
CLASS zbp_r_fi_gmrate DEFINITION PUBLIC ABSTRACT FINAL FOR BEHAVIOR OF zr_fi_gmrate.
ENDCLASS.

CLASS zbp_r_fi_gmrate IMPLEMENTATION.
ENDCLASS.
```

### 4-2. Local Types

```abap
CLASS lhc_gmrate DEFINITION INHERITING FROM cl_abap_behavior_handler.
  PRIVATE SECTION.
    METHODS get_global_authorizations FOR GLOBAL AUTHORIZATION
      IMPORTING REQUEST requested_authorizations FOR GmRate RESULT result.

    METHODS setWeek FOR DETERMINE ON MODIFY
      IMPORTING keys FOR GmRate~setWeek.

    METHODS checkValues FOR VALIDATE ON SAVE
      IMPORTING keys FOR GmRate~checkValues.
ENDCLASS.

CLASS lhc_gmrate IMPLEMENTATION.

  METHOD get_global_authorizations.
    " 권한 객체가 정해지면 AUTHORITY-CHECK 결과로 바꾼다
    IF requested_authorizations-%create = if_abap_behv=>mk-on.
      result-%create = if_abap_behv=>auth-allowed.
    ENDIF.
    IF requested_authorizations-%update = if_abap_behv=>mk-on.
      result-%update = if_abap_behv=>auth-allowed.
    ENDIF.
    IF requested_authorizations-%delete = if_abap_behv=>mk-on.
      result-%delete = if_abap_behv=>auth-allowed.
    ENDIF.
  ENDMETHOD.

  METHOD setWeek.
    " 주차 = 버전 앞 6자리 (202650_01 → 202650)
    READ ENTITIES OF zr_fi_gmrate IN LOCAL MODE
      ENTITY GmRate
        FIELDS ( Version Week ) WITH CORRESPONDING #( keys )
      RESULT DATA(rates).

    DELETE rates WHERE Week IS NOT INITIAL.
    IF rates IS INITIAL.
      RETURN.
    ENDIF.

    MODIFY ENTITIES OF zr_fi_gmrate IN LOCAL MODE
      ENTITY GmRate
        UPDATE FIELDS ( Week )
        WITH VALUE #( FOR rate IN rates
                      ( %tky = rate-%tky
                        Week = rate-Version(6) ) ).
  ENDMETHOD.

  METHOD checkValues.
    READ ENTITIES OF zr_fi_gmrate IN LOCAL MODE
      ENTITY GmRate
        FIELDS ( Version MemoryFlag CompanyCode ) WITH CORRESPONDING #( keys )
      RESULT DATA(rates).

    IF rates IS INITIAL.
      RETURN.
    ENDIF.

    " 열이 되는 회사 = 코드마스터 회사 (몇 건 안 되므로 전부 읽는다)
    SELECT FROM zi_fi_gmratecompany
      FIELDS CompanyCode
      INTO TABLE @DATA(companies).

    LOOP AT rates INTO DATA(rate).
      IF NOT matches( val = rate-Version pcre = `^\d{6}_\d{2}$` ).
        APPEND VALUE #( %tky = rate-%tky ) TO failed-gmrate.
        APPEND VALUE #( %tky             = rate-%tky
                        %msg             = new_message_with_text(
                                             severity = if_abap_behv_message=>severity-error
                                             text     = |버전 { rate-Version } 형식이 틀렸습니다 (예: 202650_01)| )
                        %element-Version = if_abap_behv=>mk-on ) TO reported-gmrate.
      ENDIF.

      IF rate-MemoryFlag <> 'M' AND rate-MemoryFlag <> 'N'.
        APPEND VALUE #( %tky = rate-%tky ) TO failed-gmrate.
        APPEND VALUE #( %tky                = rate-%tky
                        %msg                = new_message_with_text(
                                                severity = if_abap_behv_message=>severity-error
                                                text     = |메모리여부 { rate-MemoryFlag } 는 M 또는 N 이어야 합니다| )
                        %element-MemoryFlag = if_abap_behv=>mk-on ) TO reported-gmrate.
      ENDIF.

      IF NOT line_exists( companies[ CompanyCode = rate-CompanyCode ] ).
        APPEND VALUE #( %tky = rate-%tky ) TO failed-gmrate.
        APPEND VALUE #( %tky                 = rate-%tky
                        %msg                 = new_message_with_text(
                                                 severity = if_abap_behv_message=>severity-error
                                                 text     = |회사코드 { rate-CompanyCode } 는 코드마스터에 없습니다| )
                        %element-CompanyCode = if_abap_behv=>mk-on ) TO reported-gmrate.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

ENDCLASS.

CLASS lsc_zr_fi_gmrate DEFINITION INHERITING FROM cl_abap_behavior_saver.
  PROTECTED SECTION.
    METHODS save_modified REDEFINITION.
ENDCLASS.

CLASS lsc_zr_fi_gmrate IMPLEMENTATION.

  METHOD save_modified.
    " 한 번 저장에서 바뀐 칸은 같은 변경일시로 남긴다 → History 탭에서 한 줄로 묶인다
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

- 오류 메시지는 `new_message_with_text`라 메시지 클래스가 없어도 된다. 다국어가 필요하면 메시지 클래스 + `new_message( id = … number = … )`로 바꾼다.
- `%element-…`를 켜 둔 칸 이름이 OData 오류에 같이 실려 앱 메시지에 나온다.
- 같은 키(버전 · 메모리여부 · 회사)를 또 만들면 managed 런타임이 거절한다. 앱은 저장 전에 '이미 있습니다'로 먼저 막는다.
- 삭제도 이력에 남기려면 `delete-gmrate`를 같은 방식으로 돌고, 이력 테이블에 구분 칸(예: `change_type = 'D'`)을 추가한다.

---

## 5. 서비스

### 5-1. 서비스 정의 `ZUI_FI_GMRATE`

```
@EndUserText.label: 'GM rate 관리'
define service ZUI_FI_GMRATE {
  expose ZC_FI_GmRate        as GmRate;
  expose ZR_FI_GmRateHist    as GmRateHistory;
  expose ZI_FI_GmRateCompany as Company;
}
```

노출 이름이 앱의 엔터티 셋 이름이다 (`/GmRate`, `/GmRateHistory`, `/Company`). 바꾸면 `gmRateConfig.ts`도 바꾼다.

### 5-2. 서비스 바인딩 `ZUI_FI_GMRATE_O4`

- 바인딩 유형 **OData V4 - UI**, 서비스 정의 `ZUI_FI_GMRATE`.
- 활성화 → **Publish**. 이미 게시돼 있었으면 Unpublish → Publish 해야 바뀐 메타데이터가 확실히 나간다.
- 바인딩 화면에서 `GmRate`를 골라 **Preview** → 필터바 · 표가 나오면 백엔드는 끝.

---

## 6. 활성화 순서

| 순서 | 객체 | 확인 |
|---|---|---|
| 1 | 테이블 `ztfi_gmrate_h` (+ `ztfi_gmrate`에 `local_last_changed_at`) | |
| 2 | CDS `ZI_FI_GmRateCompany` | Data Preview(`F8`)에 회사만 나온다 |
| 3 | CDS `ZR_FI_GmRate`, `ZR_FI_GmRateHist` | |
| 4 | CDS `ZC_FI_GmRate`, 메타데이터 확장 | |
| 5 | BDEF R · BDEF C · `zbp_r_fi_gmrate` 한꺼번에 | 드래프트 BO였으면 0번 먼저 |
| 6 | 서비스 정의 → 서비스 바인딩 Publish | Preview |
| 7 | `zcl_fi_gmrate_check` 실행 (7번) | 출력이 기대대로 |
| 8 | 드래프트 테이블 `zd_…` 삭제 | 쓰는 곳 없을 때 |

---

## 7. 화면 없이 확인 `zcl_fi_gmrate_check`

ADT에서 클래스를 열고 `F9`. 버전 `209901_99`로 코드마스터 회사 두 곳 × memory/non_memory를 만들고 고친 뒤 이력을 보고, **끝나면 지운다** (이력 포함). 개발 시스템에서만 돌린다.

```abap
"! GM rate BO 를 화면 없이 확인한다 (ADT 에서 F9)
CLASS zcl_fi_gmrate_check DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES if_oo_adt_classrun.
  PRIVATE SECTION.
    CONSTANTS test_version TYPE c LENGTH 9 VALUE '209901_99'.
    METHODS cleanup.
ENDCLASS.

CLASS zcl_fi_gmrate_check IMPLEMENTATION.

  METHOD if_oo_adt_classrun~main.
    cleanup( ).

    SELECT FROM zi_fi_gmratecompany
      FIELDS CompanyCode
      ORDER BY CompanyCode
      INTO TABLE @DATA(companies)
      UP TO 2 ROWS.
    IF companies IS INITIAL.
      out->write( `코드마스터(ZI_FI_GmRateCompany)에 회사가 없습니다` ).
      RETURN.
    ENDIF.

    " 1. 생성: 회사마다 memory / non_memory (앱 [생성] 과 같다)
    MODIFY ENTITIES OF zr_fi_gmrate
      ENTITY GmRate
        CREATE FIELDS ( Version MemoryFlag CompanyCode GmRate )
        WITH VALUE #( FOR company IN companies
                      FOR flag IN VALUE string_table( ( `M` ) ( `N` ) )
                      ( %cid        = |{ company-CompanyCode }{ flag }|
                        Version     = test_version
                        MemoryFlag  = flag
                        CompanyCode = company-CompanyCode
                        GmRate      = '1.00' ) )
      FAILED DATA(failed)
      REPORTED DATA(reported).
    COMMIT ENTITIES RESPONSE OF zr_fi_gmrate
      FAILED DATA(commit_failed)
      REPORTED DATA(commit_reported).
    out->write( |1. 생성 { lines( companies ) * 2 }건: { COND string( WHEN failed IS INITIAL AND commit_failed IS INITIAL THEN `OK` ELSE `실패` ) }| ).

    " 2. 수정: 첫 회사 memory 칸만 (앱 줄 클릭 → 저장과 같다)
    MODIFY ENTITIES OF zr_fi_gmrate
      ENTITY GmRate
        UPDATE FIELDS ( GmRate )
        WITH VALUE #( ( Version     = test_version
                        MemoryFlag  = 'M'
                        CompanyCode = companies[ 1 ]-CompanyCode
                        GmRate      = '-3.00' ) )
      FAILED failed
      REPORTED reported.
    COMMIT ENTITIES RESPONSE OF zr_fi_gmrate
      FAILED commit_failed
      REPORTED commit_reported.
    out->write( |2. 수정 1건: { COND string( WHEN failed IS INITIAL AND commit_failed IS INITIAL THEN `OK` ELSE `실패` ) }| ).

    " 3. 저장된 값과 주차 (setWeek)
    SELECT FROM zr_fi_gmrate
      FIELDS Version, MemoryFlag, CompanyCode, Week, GmRate
      WHERE Version = @test_version
      ORDER BY MemoryFlag, CompanyCode
      INTO TABLE @DATA(rates).
    out->write( `3. GM rate (Week = 209901 이어야 한다)` ).
    out->write( rates ).

    " 4. 이력: 생성 건수 + 수정 1건, 수정 건만 변경일시가 다르다
    SELECT FROM zr_fi_gmratehist
      FIELDS Version, MemoryFlag, CompanyCode, ChangedAt, ChangedBy, GmRate
      WHERE Version = @test_version
      ORDER BY ChangedAt, MemoryFlag, CompanyCode
      INTO TABLE @DATA(history).
    out->write( |4. 이력 { lines( history ) }건 (기대 { lines( companies ) * 2 + 1 }건)| ).
    out->write( history ).

    " 5. 검증: 없는 회사코드는 저장되지 않아야 한다
    MODIFY ENTITIES OF zr_fi_gmrate
      ENTITY GmRate
        CREATE FIELDS ( Version MemoryFlag CompanyCode GmRate )
        WITH VALUE #( ( %cid        = 'BAD'
                        Version     = test_version
                        MemoryFlag  = 'M'
                        CompanyCode = 'ZZZZ'
                        GmRate      = '1.00' ) )
      FAILED failed
      REPORTED reported.
    COMMIT ENTITIES RESPONSE OF zr_fi_gmrate
      FAILED commit_failed
      REPORTED commit_reported.
    IF commit_failed-gmrate IS NOT INITIAL.
      out->write( `5. 없는 회사코드: 저장 거절 OK` ).
      LOOP AT commit_reported-gmrate INTO DATA(message) WHERE %msg IS BOUND.
        out->write( |   { message-%msg->if_message~get_text( ) }| ).
      ENDLOOP.
    ELSE.
      out->write( `5. 없는 회사코드: 저장됨 (checkValues 를 확인)` ).
    ENDIF.
    ROLLBACK ENTITIES.

    cleanup( ).
    out->write( `테스트 데이터 정리 끝` ).
  ENDMETHOD.

  METHOD cleanup.
    SELECT FROM zr_fi_gmrate
      FIELDS Version, MemoryFlag, CompanyCode
      WHERE Version = @test_version
      INTO TABLE @DATA(keys).
    IF keys IS NOT INITIAL.
      MODIFY ENTITIES OF zr_fi_gmrate
        ENTITY GmRate
          DELETE FROM CORRESPONDING #( keys ).
      COMMIT ENTITIES.
    ENDIF.
    DELETE FROM ztfi_gmrate_h WHERE version = @test_version.
  ENDMETHOD.

ENDCLASS.
```

기대 출력 (회사 두 곳일 때):

```
1. 생성 4건: OK
2. 수정 1건: OK
3. GM rate (Week = 209901 이어야 한다)   → 4줄, Week 209901, M·첫 회사만 -3.00
4. 이력 5건 (기대 5건)                   → 생성 4줄은 같은 ChangedAt, 수정 1줄은 다른 ChangedAt
5. 없는 회사코드: 저장 거절 OK
   회사코드 ZZZZ 는 코드마스터에 없습니다
테스트 데이터 정리 끝
```

| 출력 | 보면 되는 곳 |
|---|---|
| 1·2번 `실패` | `failed` / `commit_failed`를 디버거로. 권한(`get_global_authorizations`) 또는 `checkValues` |
| 3번 `Week` 비어 있음 | BDEF `determination setWeek`, 메서드 이름 |
| 4번 이력 0건 | BDEF 첫 줄 `with additional save`, `lsc_zr_fi_gmrate`가 Local Types에 있는지 |
| 4번 생성 4줄의 `ChangedAt`이 제각각 | `save_modified`에서 `now`를 루프 밖에서 한 번만 읽는지 |
| 5번 `저장됨` | `validation checkValues on save { create; }`, 코드마스터에 `ZZZZ`가 정말 없는지 |

---

## 8. 앱과 맞물리는 곳

| 백엔드 | 앱 (`gmRateConfig.ts` 등) |
|---|---|
| `expose ZC_FI_GmRate as GmRate` | `GM_RATE_SET = "/GmRate"`, manifest `contextPath` |
| `expose ZR_FI_GmRateHist as GmRateHistory` | `HISTORY_SET = "/GmRateHistory"` |
| `expose ZI_FI_GmRateCompany as Company` | `COMPANY_SET = "/Company"` |
| CDS 별칭 `Version` `MemoryFlag` `CompanyCode` `GmRate` `CompanyName` `ChangedAt` `ChangedBy` | `F` |
| `ZI_FI_GmRateCompany.SortOrder` | `COMPANY_ORDER = "SortOrder"` (없으면 `""`) |
| `checkValues`의 `M` / `N` | `MEMORY_ROWS`의 `key` |
| `checkValues`의 `^\d{6}_\d{2}$` | `VERSION_FORMAT` |
| `gm_rate abap.dec(5,2)` | `RATE_FORMAT` (-999.99 ~ 999.99) |
| `setWeek` determination | `EXTRA_CREATE_FIELDS = undefined` (앱이 주차를 안 보낸다) |
| `etag master LocalLastChangedAt` + `use etag` | 다른 사람이 먼저 고친 줄은 저장 실패 (앱 테스트 9번) |
| `Week` (`ZR_FI_GmRate`, `ZR_FI_GmRateHist`) | 주차 From~To 필터 `property: "Week"` |

## 9. 이름 (예시 → 실제 이름)

| 예시 | 뜻 | 같이 바꿀 곳 |
|---|---|---|
| `ztfi_gmrate`, `ZR_FI_GmRate`, `ZC_FI_GmRate` | 지금 테이블 · BO | BDEF, 클래스, 확인 클래스 |
| `ztfi_gmrate_h`, `ZR_FI_GmRateHist` | 이력 | `save_modified`, 서비스 정의 |
| `zcmt_code_master`, `code_group`, `use_flag`, `sort_order` | 코드마스터 테이블과 칸 | 2-1만 |
| `GmRate`, `GmRateHistory`, `Company` | 서비스 노출 이름 | 앱 `gmRateConfig.ts` |
| `zbp_r_fi_gmrate`, `lhc_gmrate`, `lsc_zr_fi_gmrate` | 행동 구현 클래스 · 로컬 클래스 | BDEF 첫 줄 |
| `ZUI_FI_GMRATE`, `ZUI_FI_GMRATE_O4` | 서비스 정의 · 바인딩 | 앱 manifest `dataSources` |

## 10. 문제 해결

| 증상 | 원인 · 할 일 |
|---|---|
| BDEF 활성화: C에서 `draft` 관련 오류 | 0번: C의 `use draft` · `use action`을 지우고 R · C · 클래스를 한꺼번에 활성화 |
| 클래스 활성화: `setWeek` / `checkValues` 없음 | BDEF의 이름과 `FOR GmRate~setWeek`의 이름이 같아야 한다 (대소문자 무관) |
| 앱 생성: '필수 입력' 오류 | 앱이 키 칸을 안 보냄 → `F` 이름이 CDS 별칭과 같은지. 테이블의 다른 필수 칸 → determination |
| 앱 저장: '읽기 전용' 오류 | 앱이 `Week`나 관리 칸을 보냄 → 보내지 않는다 (`EXTRA_CREATE_FIELDS`를 비운다) |
| 앱 저장: 412 / '다른 사용자가 변경' | ETag 불일치 = 그 사이 다른 사람이 저장. [이동]으로 다시 읽고 고친다 |
| 회사 열이 안 나온다 | `ZI_FI_GmRateCompany` Data Preview가 비었는지. `where` 조건 확인 |
| History 탭 '읽지 못했습니다' | 필터바 칸이 `ZR_FI_GmRateHist`에 없음 (2-5) |
| History에 아무것도 없다 | 이력은 이 BDEF가 활성화된 **뒤** 저장분부터 쌓인다. 7번 확인 클래스 4번 줄 |
| 메타데이터가 예전 그대로 (드래프트 칸 · 엔터티 누락) | 바인딩 Unpublish → Publish, 브라우저 캐시 비우고 앱 다시 열기 |

## 검증한 것

| 대상 | 방법 | 결과 |
|---|---|---|
| `zbp_r_fi_gmrate` (전역 + Local Types), `zcl_fi_gmrate_check` | abaplint 2.120.146, ABAP Cloud 문법, SAP 표준 객체 스텁 포함 | 파서 · 문법 0건. 일부러 틀린 변수를 넣은 사본은 잡힌다 |
| CDS 5개 (R, C, MDE, 회사, 이력) | abaplint CDS 파서 | 통과. 일부러 깨뜨린 사본은 실패한다 |
| BDEF, 서비스 정의, 테이블 | 도구 검사 없음 | 눈으로만 봤다 |

- abaplint는 RAP 파생 타입(`%tky`, `%control`, `failed-gmrate`, `create-gmrate` 등)과 BDEF ↔ 클래스 연결을 모른다. 이 부분은 **ADT 활성화가 첫 검사**다.
- 시스템에서 활성화 · 실행은 하지 않았다. 활성화 오류가 나면 메시지를 그대로 보내 주면 된다.
