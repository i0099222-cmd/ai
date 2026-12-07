# COL 조사 (`ZCM_COL_SURVEY`)

SAP에 있는 테이블/필드 정의(딕셔너리)를 읽어서 화면(ALV)에 보여 주거나 엑셀(xlsx)로 바로 저장하는 **SAP GUI 리포트**입니다.

- 읽기만 합니다. 등록·업로드·저장 테이블 없음
- 1회성 조회용 — 운영 반입 없이 **개발(DEV) 시스템에서 실행해도** 표준 테이블 결과는 같습니다
  (DEV에는 아직 이관 안 된 Z 테이블이 섞여 나올 수 있음)

## 만드는 방법

1. SE38(또는 ADT)에서 실행 프로그램 `ZCM_COL_SURVEY` 생성
2. `zcm_col_survey.prog.abap` 내용을 붙여 넣고 활성화
3. 선택 텍스트·블록 제목은 코드(`INITIALIZATION`)에서 넣으므로 텍스트 요소는 따로 안 만들어도 됩니다

## 선택화면

| 항목 | 설명 |
|---|---|
| 테이블 | 테이블 이름 (범위·패턴 가능, 예: `MARA`, `Z*`) |
| 모듈 | `FI`, `MM` 처럼 입력 → 컴포넌트 `MM`, `MM-*` 인 테이블. 패턴(`M*`)은 컴포넌트에 그대로 적용 |
| 테이블 유형 | 기본 `TRANSP`(투명 테이블). 구조까지 보려면 `INTTAB` 추가 |
| 설명 언어 | 기본 로그온 언어. 번역이 없으면 영어 설명 |
| CDS 이름 | (선택) DDL 소스 이름, 예: `I_PRODUCT`. 패턴 가능 |
| CDS 에 매핑된 필드만 | CDS를 넣었을 때, CDS에 쓰인 필드만 출력 |
| 화면(ALV) 표시 / 바로 엑셀 저장 | ALV는 툴바에서 엑셀 내보내기 가능. 바로 저장은 화면 없이 xlsx 파일로 |

테이블·모듈·CDS 중 하나는 꼭 넣어야 합니다 (조건 없이 전체 시스템을 읽지 않게).
**CDS만 넣으면** 그 CDS가 읽는 원천 테이블의 필드만 나옵니다.

## 출력 칸과 출처

| 칸 | 출처 |
|---|---|
| 모듈 | 애플리케이션 컴포넌트의 첫 마디 (`FI-GL-GL` → `FI`) |
| 애플리케이션 컴포넌트 | TADIR(테이블 → 패키지) → TDEVC-COMPONENT → DF14L-PS_POSID |
| 패키지 | TADIR-DEVCLASS |
| 테이블 / 테이블 설명 | DD03L-TABNAME / DD02T-DDTEXT |
| 순번 / 키 / 필드 | DD03L-POSITION / KEYFLAG / FIELDNAME |
| 데이터 엘리먼트 / 도메인 | DD03L-ROLLNAME / DOMNAME |
| 데이터 타입 / 길이 / 소수점 | DD03L-DATATYPE / LENG / DECIMALS |
| 체크 테이블 | DD03L-CHECKTABLE |
| 필드 설명 | DD04T-DDTEXT (데이터 엘리먼트 없이 만든 필드는 DD03T) |
| CDS / CDS 필드 | DDLDEPENDENCY(CDS → SQL 뷰) → DD27S(뷰 필드 → 원천 테이블 필드) |

- `.INCLUDE` / `.APPEND` 줄 자체는 빼고, 펼쳐진 필드는 나옵니다 (Z append 필드 포함)
- 한 필드가 CDS 여러 개(또는 같은 CDS의 여러 필드)에 쓰이면 **줄이 그만큼 나뉩니다**

## CDS 매핑 — 되는 것 / 안 되는 것

| 구분 | 결과 |
|---|---|
| DDIC 기반 CDS (`define view` + `@AbapCatalog.sqlViewName`) | 원천 테이블 필드까지 추적. CDS 위에 CDS가 있어도 최대 10단계 |
| CDS 뷰 엔티티 (`define view entity`) | SQL 뷰가 없어서 **추적 불가** → 실행 후 팝업으로 이름을 알려 줌 |
| 계산 필드 (case, cast, 연산 등) | 원천 필드가 없어서 빠짐 |
| CDS 필드명 | SQL 뷰 필드명이라 **대문자** (`Product` → `PRODUCT`) |

뷰 엔티티까지 필요하면 다음 단계로 둘 중 하나를 붙입니다.
- `CL_DD_DDL_FIELD_TRACKER` (SAP 표준 클래스, `get_base_field_information`) — 시스템 SE24에서 반환 구조 확인 후 적용
- CDS 소스 원문(DDDDLSRC) 파싱 — `zcl_cmsm_ddl_where_used=>source_chain` 방식을 필드 단위로 확장

## 건수·성능

- 10만 건 수준은 문제없습니다. 엑셀 한 시트 한도(1,048,575행)를 넘으면 실행 전에 막고 조건을 나누라고 안내합니다
- 포그라운드(F8)로 실행하세요. 백그라운드에서는 PC로 파일을 저장할 수 없습니다 (ALV 표시는 가능)
- Z 테이블은 패키지에 애플리케이션 컴포넌트가 없으면 모듈이 비어 나옵니다. 이 경우 **모듈 조건으로는 안 걸리니** 테이블 이름(`Z*`)으로 조회하고 패키지 칸을 보세요
