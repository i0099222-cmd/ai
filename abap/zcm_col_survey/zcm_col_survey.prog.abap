*&---------------------------------------------------------------------*
*& Report ZCM_COL_SURVEY
*&---------------------------------------------------------------------*
*& COL 조사 — SAP 테이블/필드 정의(DDIC) 전체 다운로드 (SAP GUI, 1회성)
*&
*&  · 조건을 비우면 시스템 전체 필드. 수백만 건일 수 있어서 파일을 나눠 저장한다
*&    (기본 10만 건씩: SAP_TABLE_FIELDS_<날짜>_<시간>_001.xlsx, _002.xlsx …, 한 테이블은 두 파일로 안 나뉨)
*&    파일 이름에 실행 날짜·시간이 붙어서 다시 받아도 앞 파일과 안 부딪힌다. 파일이 하나뿐이면 번호 없음
*&  · 저장 위치: PC (SAP GUI 에서 F8). 화면(ALV) 표시·건수만 확인도 가능
*&  · 테이블을 500개씩 끊어서 읽는다 → 메모리에는 파일 한 개 분량만 올라간다
*&
*&  · SAP 기준 : DD03L(필드) + DD02T(테이블 설명) + DD04T/DD03T(필드 설명)
*&  · 패키지   : TADIR. $ 패키지(로컬 오브젝트) 테이블은 뺀다
*&  · 애플리케이션 컴포넌트: 패키지 → TDEVC-COMPONENT → DF14L-PS_POSID (예: CSKS → CO-OM, T001W → LO-MD-PL)
*&  · 업무 영역: 애플리케이션 컴포넌트 첫 마디로 FCM / SCM 을 정한다 (constructor 의 mt_area 표)
*&              기본은 FCM + SCM 만 조회. 컴포넌트가 없거나 다른 모듈(BC, CA 등) 테이블은 빠짐
*&              '전체'를 고르면 업무 영역 상관없이 시스템 전체
*&    애플리케이션 컴포넌트 조건에 FI 처럼 넣으면 FI 와 FI-* 까지 (더 좁힐 때)
*&  · CDS 기준 : 사용처 — 테이블을 직접 읽는 CDS 를 CDS 사용처 인덱스(DDLS_RIS_INDEX)로 찾고
*&              CDS 소스(DDDDLSRC)의 요소 목록에서 '[별칭.]필드 [as 이름]' 을 읽어 필드 짝을 만든다
*&              (뷰 엔티티·DDIC 기반 둘 다. 기본 범위 Z*, Y*. 식(cast·case 등)으로 만든 요소는 빠짐)
*&              기본은 테이블당 대표 CDS 1개 (테이블 : CDS = 1 : 1, 필드 한 줄). '전부'를 고르면 CDS 수만큼 줄이 나뉨
*&  · 읽기만 한다. 저장·등록 없음.
*&---------------------------------------------------------------------*
REPORT zcm_col_survey LINE-SIZE 255.

TABLES sscrfields.

TYPES:
  " 출력 한 줄 (= 엑셀 한 행). 칸 순서 = 엑셀 칸 순서
  BEGIN OF ty_out,
    area       TYPE c LENGTH 3,             " 업무 영역 (FCM / SCM)
    appl_comp  TYPE df14l-ps_posid,         " 애플리케이션 컴포넌트
    devclass   TYPE tadir-devclass,         " 패키지
    tabname    TYPE dd03l-tabname,          " 테이블
    tabtext    TYPE dd02t-ddtext,           " 테이블 설명
    fieldname  TYPE dd03l-fieldname,        " 필드
    rollname   TYPE dd03l-rollname,         " 데이터 엘리먼트
    domname    TYPE dd03l-domname,          " 도메인
    datatype   TYPE dd03l-datatype,         " 데이터 타입
    leng       TYPE i,                      " 길이
    decimals   TYPE i,                      " 소수점
    checktable TYPE dd03l-checktable,       " 체크 테이블
    fieldtext  TYPE dd04t-ddtext,           " 필드 설명
    cds_name   TYPE c LENGTH 40,            " CDS 이름 (소스에 쓴 그대로)
    cds_field  TYPE c LENGTH 30,            " CDS 필드 (소스에 쓴 그대로)
  END OF ty_out,
  tt_out TYPE STANDARD TABLE OF ty_out WITH EMPTY KEY,

  " DD03L 에서 읽은 필드 한 줄
  BEGIN OF ty_raw,
    tabname    TYPE dd03l-tabname,
    position   TYPE dd03l-position,         " 정렬용 (출력 안 함)
    fieldname  TYPE dd03l-fieldname,
    rollname   TYPE dd03l-rollname,
    domname    TYPE dd03l-domname,
    datatype   TYPE dd03l-datatype,
    leng       TYPE dd03l-leng,
    decimals   TYPE dd03l-decimals,
    checktable TYPE dd03l-checktable,
    fieldtext  TYPE dd04t-ddtext,
  END OF ty_raw,
  tt_raw TYPE STANDARD TABLE OF ty_raw WITH EMPTY KEY,

  " 테이블 필드 → CDS 필드 (같은 테이블 필드가 CDS 여러 개·필드 여러 개에 걸릴 수 있음)
  BEGIN OF ty_map,
    base_tab   TYPE dd02l-tabname,
    base_field TYPE dd03l-fieldname,
    cds_name   TYPE c LENGTH 40,
    cds_field  TYPE c LENGTH 30,
  END OF ty_map,
  tt_map TYPE SORTED TABLE OF ty_map WITH UNIQUE KEY base_tab base_field cds_name cds_field.

" 선택화면용
DATA: gv_tabname  TYPE dd02l-tabname,
      gv_tabclass TYPE dd02l-tabclass,
      gv_posid    TYPE df14l-ps_posid,
      gv_ddlname  TYPE ddlname.

" 파일 저장 대화상자용
DATA: gv_f4_name TYPE string,
      gv_f4_path TYPE string,
      gv_f4_full TYPE string.

*----------------------------------------------------------------------*
* 선택화면 (선택 텍스트는 INITIALIZATION 에서 코드로 넣는다 → 텍스트 요소 따로 안 만들어도 됨)
*----------------------------------------------------------------------*
SELECTION-SCREEN BEGIN OF BLOCK b1 WITH FRAME TITLE t_b1.
  PARAMETERS: r_both RADIOBUTTON GROUP area DEFAULT 'X',    " 업무 영역 FCM + SCM
              r_fcm  RADIOBUTTON GROUP area,                " FCM 만
              r_scm  RADIOBUTTON GROUP area,                " SCM 만
              r_any  RADIOBUTTON GROUP area.                " 전체 (업무 영역 상관없이)
  SELECT-OPTIONS: s_tab  FOR gv_tabname,
                  s_comp FOR gv_posid NO INTERVALS,                  " 애플리케이션 컴포넌트로 더 좁힐 때 (예: FI, CO-OM)
                  s_tcls FOR gv_tabclass NO INTERVALS DEFAULT 'TRANSP'.
  PARAMETERS      p_langu TYPE sy-langu DEFAULT sy-langu.
SELECTION-SCREEN END OF BLOCK b1.

SELECTION-SCREEN BEGIN OF BLOCK b2 WITH FRAME TITLE t_b2.
  SELECT-OPTIONS s_cds FOR gv_ddlname NO INTERVALS.
  PARAMETERS: r_one  RADIOBUTTON GROUP cds DEFAULT 'X',     " 테이블당 대표 CDS 1개
              r_all  RADIOBUTTON GROUP cds,                 " CDS 전부
              p_only AS CHECKBOX.
SELECTION-SCREEN END OF BLOCK b2.

SELECTION-SCREEN BEGIN OF BLOCK b3 WITH FRAME TITLE t_b3.
  PARAMETERS: r_pc    RADIOBUTTON GROUP out DEFAULT 'X' USER-COMMAND out,  " PC 파일
              r_alv   RADIOBUTTON GROUP out,                               " 화면
              r_cnt   RADIOBUTTON GROUP out.                               " 건수만
  PARAMETERS: p_file  TYPE localfile MODIF ID fil,
              p_chunk TYPE i DEFAULT 100000 MODIF ID fil.
  PARAMETERS: p_xlsx  RADIOBUTTON GROUP fmt DEFAULT 'X' MODIF ID fil,
              p_csv   RADIOBUTTON GROUP fmt MODIF ID fil.
SELECTION-SCREEN END OF BLOCK b3.


*----------------------------------------------------------------------*
CLASS lcl_col_survey DEFINITION FINAL.
*----------------------------------------------------------------------*
  PUBLIC SECTION.
    METHODS: constructor,
             run.

  PRIVATE SECTION.
    CONSTANTS: c_batch     TYPE i VALUE 500,       " 필드 조회 한 번에 넣는 테이블 수
               c_cds_batch TYPE i VALUE 200,       " CDS 소스 한 번에 읽는 수
               c_alv_max   TYPE i VALUE 300000.    " 화면(ALV)에 띄울 최대 건수

    TYPES:
      tr_tab   TYPE RANGE OF dd02l-tabname,

      " 테이블 한 개 정보 (테이블 목록)
      BEGIN OF ty_tab,
        tabname   TYPE dd02l-tabname,
        tabtext   TYPE dd02t-ddtext,
        devclass  TYPE tadir-devclass,
        appl_comp TYPE df14l-ps_posid,
        area      TYPE c LENGTH 3,
      END OF ty_tab,

      " 업무 영역 ← 최상위 모듈 (애플리케이션 컴포넌트 첫 마디)
      BEGIN OF ty_area,
        top  TYPE c LENGTH 10,
        area TYPE c LENGTH 3,
      END OF ty_area,

      " 테이블 ↔ CDS 한 쌍 (대표 CDS 고르기용)
      BEGIN OF ty_tabcds,
        base_tab TYPE dd02l-tabname,
        cds_name TYPE c LENGTH 40,
        is_main  TYPE abap_bool,          " 이 테이블을 'select from' 으로 읽음 (join 으로만 붙인 게 아님)
        fields   TYPE i,                  " 이 테이블 필드를 쓴 수
      END OF ty_tabcds,

      " 출력 칸 (ALV 제목·엑셀/CSV 헤더 공용)
      BEGIN OF ty_col,
        name TYPE lvc_fname,
        text TYPE string,
      END OF ty_col.

    DATA: mt_cols     TYPE STANDARD TABLE OF ty_col WITH EMPTY KEY,
          " 조회 조건
          mr_tab      TYPE tr_tab,
          mr_tcls     TYPE RANGE OF dd02l-tabclass,
          mr_comp     TYPE RANGE OF df14l-ps_posid,
          mr_area     TYPE RANGE OF df14l-ps_posid,     " 업무 영역 → 컴포넌트 범위
          mt_area     TYPE HASHED TABLE OF ty_area WITH UNIQUE KEY top,
          mv_only     TYPE abap_bool,
          " 테이블 목록
          mt_tab      TYPE STANDARD TABLE OF ty_tab WITH EMPTY KEY,
          mt_tabinfo  TYPE HASHED TABLE OF ty_tab WITH UNIQUE KEY tabname,
          ms_tab      TYPE ty_tab,
          mv_prev_tab TYPE dd03l-tabname,
          " 출력 버퍼 (파일 한 개 분량, ALV 면 전체)
          mt_buf      TYPE tt_out,
          " 파일 저장
          mv_base     TYPE string,
          mv_ext      TYPE string,
          mv_part     TYPE i,
          mv_total    TYPE i,
          mt_files    TYPE string_table,
          " CDS 매핑
          mt_map      TYPE tt_map,
          mv_cds_cnt  TYPE i,
          mv_one      TYPE abap_bool,                                      " 테이블당 대표 CDS 1개
          mt_main     TYPE SORTED TABLE OF ty_tabcds WITH UNIQUE KEY base_tab cds_name,
          mt_pick     TYPE HASHED TABLE OF ty_tabcds WITH UNIQUE KEY base_tab,
          mv_tab_cds  TYPE c LENGTH 40.                                    " 지금 테이블의 대표 CDS

    METHODS:
      confirm_all
        RETURNING VALUE(rv_ok) TYPE abap_bool,
      build_cds_map,
      pick_cds,
      area_of
        IMPORTING iv_comp        TYPE df14l-ps_posid
        RETURNING VALUE(rv_area) TYPE ty_area-area,
      parse_cds
        IMPORTING iv_ddlname TYPE ddlname
                  iv_source  TYPE string,
      split_elements
        IMPORTING iv_text        TYPE string
                  iv_start       TYPE i
        RETURNING VALUE(rt_elem) TYPE string_table,
      strip_annotations
        IMPORTING iv_text        TYPE string
        RETURNING VALUE(rv_text) TYPE string,
      balanced_end
        IMPORTING iv_text       TYPE string
        RETURNING VALUE(rv_pos) TYPE i,
      build_ranges,
      count_only,
      set_file_base,
      select_tables,
      process_tables
        RETURNING VALUE(rv_ok) TYPE abap_bool,
      select_fields
        IMPORTING ir_tab        TYPE tr_tab
        RETURNING VALUE(rt_raw) TYPE tt_raw,
      add_rows
        IMPORTING it_raw TYPE tt_raw,
      flush
        IMPORTING iv_last TYPE abap_bool DEFAULT abap_false,
      to_csv
        RETURNING VALUE(rt_csv) TYPE string_table,
      csv_value
        IMPORTING iv_value        TYPE string
        RETURNING VALUE(rv_value) TYPE string,
      save_file
        IMPORTING iv_file TYPE string
                  iv_xlsx TYPE xstring OPTIONAL
                  it_csv  TYPE string_table OPTIONAL,
      create_salv
        RETURNING VALUE(ro_salv) TYPE REF TO cl_salv_table,
      progress
        IMPORTING iv_text TYPE csequence.

ENDCLASS.


*----------------------------------------------------------------------*
CLASS lcl_col_survey IMPLEMENTATION.
*----------------------------------------------------------------------*

  METHOD constructor.

    " 업무 영역 표: 애플리케이션 컴포넌트 첫 마디 → FCM / SCM (회사 기준이 다르면 여기만 고치면 됨)
    "   예: CO-OM(CSKS) → CO → FCM,  LO-MD-PL(T001W) → LO → SCM
    mt_area = VALUE #( ( top = 'FI'  area = 'FCM' )      " 재무회계 (FI-GL, FI-AR, FI-AP, FI-AA …)
                       ( top = 'CO'  area = 'FCM' )      " 관리회계 (CO-OM, CO-PC, CO-PA …)
                       ( top = 'FIN' area = 'FCM' )      " S/4 재무 (FIN-…)
                       ( top = 'TR'  area = 'FCM' )      " 자금 (TR-CM …)
                       ( top = 'MM'  area = 'SCM' )      " 구매·재고
                       ( top = 'LO'  area = 'SCM' )      " 물류 공통 (LO-MD 마스터 등)
                       ( top = 'LE'  area = 'SCM' )      " 물류 실행 (출하·운송)
                       ( top = 'WM'  area = 'SCM' )      " 창고
                       ( top = 'SCM' area = 'SCM' )      " S/4 EWM 등 (SCM-EWM …)
                       ( top = 'PP'  area = 'SCM' )      " 생산
                       ( top = 'QM'  area = 'SCM' )      " 품질
                       ( top = 'PM'  area = 'SCM' )      " 설비
                       ( top = 'SD'  area = 'SCM' ) ).   " 영업·판매

    " 칸 제목 (ALV 제목, 엑셀·CSV 헤더). 순서 = 파일 칸 순서
    mt_cols = VALUE #( ( name = 'AREA'       text = `업무 영역` )
                       ( name = 'APPL_COMP'  text = `애플리케이션 컴포넌트` )
                       ( name = 'DEVCLASS'   text = `패키지` )
                       ( name = 'TABNAME'    text = `테이블` )
                       ( name = 'TABTEXT'    text = `테이블 설명` )
                       ( name = 'FIELDNAME'  text = `필드` )
                       ( name = 'ROLLNAME'   text = `데이터 엘리먼트` )
                       ( name = 'DOMNAME'    text = `도메인` )
                       ( name = 'DATATYPE'   text = `데이터 타입` )
                       ( name = 'LENG'       text = `길이` )
                       ( name = 'DECIMALS'   text = `소수점` )
                       ( name = 'CHECKTABLE' text = `체크 테이블` )
                       ( name = 'FIELDTEXT'  text = `필드 설명` )
                       ( name = 'CDS_NAME'   text = `CDS` )
                       ( name = 'CDS_FIELD'  text = `CDS 필드` ) ).

  ENDMETHOD.


  METHOD run.

    IF sy-batch = abap_true AND r_pc = abap_true.
      MESSAGE '백그라운드에서는 PC로 저장할 수 없습니다. F8로 실행하세요.' TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
    ENDIF.

    mv_only = xsdbool( p_only = abap_true AND s_cds[] IS NOT INITIAL ).   " CDS 범위를 넣었을 때만 의미 있음
    mv_one  = xsdbool( r_one  = abap_true AND s_cds[] IS NOT INITIAL ).

    " 테이블 조건 없이 전체 → 한 번 확인 (건수만 확인·백그라운드는 묻지 않음)
    IF s_tab[] IS INITIAL AND s_comp[] IS INITIAL AND r_any = abap_true
       AND r_cnt = abap_false AND sy-batch = abap_false.
      IF confirm_all( ) = abap_false.
        MESSAGE '취소했습니다.' TYPE 'S'.
        RETURN.
      ENDIF.
    ENDIF.

    build_ranges( ).

    " 1) 건수만 확인
    IF r_cnt = abap_true.
      count_only( ).
      RETURN.
    ENDIF.

    IF r_pc = abap_true.
      set_file_base( ).
    ENDIF.

    " 2) 테이블 목록
    select_tables( ).
    IF mt_tab IS INITIAL.
      MESSAGE '조회된 테이블이 없습니다.' TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
    ENDIF.

    " 3) CDS 매핑: 이 테이블들을 직접 읽는 CDS(사용처)를 찾아 소스에서 필드 짝을 읽는다
    build_cds_map( ).
    IF mv_one = abap_true.
      pick_cds( ).                                      " 테이블당 대표 CDS 하나만 남김
    ENDIF.

    " 4) 테이블 500개씩 필드 조회 → 파일 한 개 분량마다 저장
    IF process_tables( ) = abap_false.
      RETURN.
    ENDIF.

    " 5) 출력
    IF r_alv = abap_true.
      IF mt_buf IS INITIAL.
        MESSAGE '조회된 데이터가 없습니다.' TYPE 'S' DISPLAY LIKE 'E'.
        RETURN.
      ENDIF.
      create_salv( )->display( ).
    ELSE.
      flush( iv_last = abap_true ).                     " 남은 것 마지막 파일로
      IF mv_part = 0.
        MESSAGE '조회된 데이터가 없습니다.' TYPE 'S' DISPLAY LIKE 'E'.
        RETURN.
      ENDIF.
      MESSAGE |파일 { mv_part }개, 총 { mv_total NUMBER = USER }건 저장 완료| TYPE 'S'.
      " 만든 파일 목록
      DATA(lv_head) = |파일 { mv_part }개, 총 { mv_total NUMBER = USER }건|.
      DATA(lv_cds)  = COND string(
        WHEN mv_one = abap_true
        THEN |CDS 매핑: 테이블 { lines( mt_pick ) NUMBER = USER }개에 대표 CDS 1개씩 (찾은 CDS { mv_cds_cnt NUMBER = USER }개)|
        ELSE |CDS 매핑: CDS { mv_cds_cnt NUMBER = USER }개, 필드 짝 { lines( mt_map ) NUMBER = USER }건| ).
      WRITE: / lv_head,
             / lv_cds.
      ULINE.
      LOOP AT mt_files INTO DATA(lv_file).
        WRITE: / lv_file.
      ENDLOOP.
    ENDIF.

  ENDMETHOD.


  METHOD confirm_all.

    DATA lv_answer TYPE c LENGTH 1.

    CALL FUNCTION 'POPUP_TO_CONFIRM'
      EXPORTING
        titlebar              = '전체 다운로드'
        text_question         = '조건 없이 시스템 전체 필드를 내려받습니다. 수백만 건일 수 있습니다. 계속할까요? (먼저 "건수만 확인"으로 규모를 보는 것을 권장)'
        text_button_1         = '계속'
        text_button_2         = '취소'
        display_cancel_button = abap_false
      IMPORTING
        answer                = lv_answer
      EXCEPTIONS
        OTHERS                = 1.

    rv_ok = xsdbool( sy-subrc = 0 AND lv_answer = '1' ).

  ENDMETHOD.


  METHOD build_cds_map.

    DATA lr_cds   TYPE RANGE OF ddlname.
    DATA lr_batch TYPE RANGE OF ddlname.
    DATA lt_ddl   TYPE SORTED TABLE OF ddlname WITH UNIQUE KEY table_line.

    CHECK s_cds[] IS NOT INITIAL.
    lr_cds = s_cds[].

    progress( 'CDS 사용처 조회 중…' ).

    " 1) CDS 사용처 인덱스 (ADT·SE11 사용처 목록이 읽는 표준 테이블): CDS → 그 CDS 가 쓰는 오브젝트 '\TY:이름'
    "    CDS 를 활성화할 때 SAP 가 채운다. $ 패키지(로컬) CDS 는 뺀다
    SELECT i~ddlsrc_name, i~used_artifact_fullname
      FROM ddls_ris_index AS i
        LEFT OUTER JOIN tadir AS o
          ON  o~pgmid    = 'R3TR'
          AND o~object   = 'DDLS'
          AND o~obj_name = i~ddlsrc_name
      WHERE i~ddlsrc_name            IN @lr_cds
        AND i~used_artifact_fullname LIKE '\TY:%'
        AND ( o~devclass NOT LIKE '$%' OR o~devclass IS NULL )
      INTO TABLE @DATA(lt_use).

    " 2) 이번에 내려받는 테이블을 쓰는 CDS 만 남긴다
    LOOP AT lt_use INTO DATA(ls_use).
      DATA(lv_used) = substring_after( val = ls_use-used_artifact_fullname sub = `\TY:` ).
      IF lv_used IS INITIAL OR lv_used CA `\` OR strlen( lv_used ) > 30.
        CONTINUE.                                          " 하위 요소 등
      ENDIF.
      IF line_exists( mt_tabinfo[ tabname = lv_used ] ).
        INSERT ls_use-ddlsrc_name INTO TABLE lt_ddl.       " 같은 CDS 는 한 번만
      ENDIF.
    ENDLOOP.
    mv_cds_cnt = lines( lt_ddl ).

    " 3) CDS 소스를 200개씩 읽어서 필드 짝 (테이블 필드 → CDS 요소)
    LOOP AT lt_ddl INTO DATA(lv_ddl).
      DATA(lv_idx) = sy-tabix.
      APPEND VALUE #( sign = 'I' option = 'EQ' low = lv_ddl ) TO lr_batch.
      IF lines( lr_batch ) < c_cds_batch AND lv_idx < mv_cds_cnt.
        CONTINUE.
      ENDIF.

      DATA(lv_text) = |CDS 소스 분석 중… { lv_idx NUMBER = USER } / { mv_cds_cnt NUMBER = USER }|.
      progress( lv_text ).

      SELECT ddlname, source
        FROM ddddlsrc
        WHERE ddlname  IN @lr_batch
          AND as4local = 'A'
        INTO TABLE @DATA(lt_src).
      LOOP AT lt_src INTO DATA(ls_src).
        parse_cds( iv_ddlname = ls_src-ddlname
                   iv_source  = ls_src-source ).
      ENDLOOP.
      CLEAR lr_batch.
    ENDLOOP.

  ENDMETHOD.


  METHOD pick_cds.

    " 테이블당 대표 CDS 하나만 남긴다 (테이블 : CDS = 1 : 1)
    "   ① 이 테이블을 'select from' 으로 읽는 CDS (join 으로만 붙인 CDS 보다 먼저)
    "   ② 이 테이블 필드를 많이 쓰는 CDS
    "   ③ CDS 이름 순
    DATA lt_cand TYPE SORTED TABLE OF ty_tabcds WITH UNIQUE KEY base_tab cds_name.
    DATA lt_keep TYPE tt_map.

    " 후보: 테이블 + CDS 별 쓴 필드 수
    LOOP AT mt_map INTO DATA(ls_map).
      READ TABLE lt_cand ASSIGNING FIELD-SYMBOL(<ls_cand>)
           WITH TABLE KEY base_tab = ls_map-base_tab
                          cds_name = ls_map-cds_name.
      IF sy-subrc <> 0.
        INSERT VALUE #( base_tab = ls_map-base_tab
                        cds_name = ls_map-cds_name
                        is_main  = xsdbool( line_exists( mt_main[ base_tab = ls_map-base_tab
                                                                   cds_name = ls_map-cds_name ] ) ) )
               INTO TABLE lt_cand ASSIGNING <ls_cand>.
      ENDIF.
      <ls_cand>-fields = <ls_cand>-fields + 1.
    ENDLOOP.

    " 테이블마다 제일 나은 것 (이름 순으로 돌고, 더 나을 때만 바꿈 → 같으면 이름이 앞선 것)
    CLEAR mt_pick.
    LOOP AT lt_cand INTO DATA(ls_cand).
      READ TABLE mt_pick INTO DATA(ls_best) WITH TABLE KEY base_tab = ls_cand-base_tab.
      IF sy-subrc <> 0.
        INSERT ls_cand INTO TABLE mt_pick.
      ELSEIF ( ls_cand-is_main = abap_true AND ls_best-is_main = abap_false )
          OR ( ls_cand-is_main = ls_best-is_main AND ls_cand-fields > ls_best-fields ).
        MODIFY TABLE mt_pick FROM ls_cand.
      ENDIF.
    ENDLOOP.

    " 대표 CDS 의 짝만 남김. 한 필드가 그 CDS 요소 여러 개에 쓰였으면 첫 번째 하나만 (필드 한 줄)
    LOOP AT mt_map INTO ls_map.
      IF line_exists( mt_pick[ base_tab = ls_map-base_tab cds_name = ls_map-cds_name ] )
         AND NOT line_exists( lt_keep[ base_tab = ls_map-base_tab base_field = ls_map-base_field ] ).
        INSERT ls_map INTO TABLE lt_keep.
      ENDIF.
    ENDLOOP.
    mt_map = lt_keep.

  ENDMETHOD.


  METHOD parse_cds.

    " 주석 (// …, /* … */) — 지우고 읽는다 (주석 처리한 옛 코드를 잡지 않게)
    CONSTANTS lc_comment TYPE string VALUE `//[^\n]*|/\*[\s\S]*?\*/`.
    " CDS 이름 (소스에 쓴 대소문자 그대로)
    CONSTANTS lc_entity  TYPE string VALUE `\bdefine\s+(?:root\s+)?view\s+(?:entity\s+)?([\w/]+)`.
    " 메인 데이터 소스 'as select [distinct] from X [as A]' (union 이면 첫 번째 select 만)
    CONSTANTS lc_main    TYPE string VALUE `\bas\s+select\s+(?:distinct\s+)?from\s+([\w/]+)(?:\s+as\s+([\w/]+))?`.
    " join 대상 'join X [as A]'
    CONSTANTS lc_join    TYPE string VALUE `\bjoin\s+([\w/]+)(?:\s+as\s+([\w/]+))?`.
    " 요소 '[별칭.]필드 [as 이름]' — 이 모양이 아니면 식(cast·case·함수·연산)이라 건너뜀
    CONSTANTS lc_elem    TYPE string VALUE `^(?:([\w/]+)\.)?([\w/]+)(?:\s+as\s+([\w/]+))?$`.

    TYPES: BEGIN OF ty_alias,
             alias  TYPE string,
             source TYPE string,
           END OF ty_alias.
    DATA lt_alias TYPE HASHED TABLE OF ty_alias WITH UNIQUE KEY alias.
    DATA: lv_entity TYPE string,
          lv_main   TYPE string,
          lv_mainas TYPE string,
          lv_off    TYPE i,
          lv_len    TYPE i,
          lv_qual   TYPE string,
          lv_field  TYPE string,
          lv_as     TYPE string,
          lv_source TYPE string.

    DATA(lv_text) = iv_source.
    REPLACE ALL OCCURRENCES OF PCRE lc_comment IN lv_text WITH ``.

    FIND FIRST OCCURRENCE OF PCRE lc_entity IN lv_text IGNORING CASE SUBMATCHES lv_entity.
    IF sy-subrc <> 0.
      lv_entity = iv_ddlname.
    ENDIF.

    FIND FIRST OCCURRENCE OF PCRE lc_main IN lv_text IGNORING CASE
         MATCH OFFSET lv_off MATCH LENGTH lv_len
         SUBMATCHES lv_main lv_mainas.
    IF sy-subrc <> 0.
      RETURN.                    " projection·table function·custom entity·extend 등 → 테이블을 직접 select 하지 않음
    ENDIF.

    " 별칭 → 데이터 소스 (별칭 없이 소스 이름으로 쓰는 경우도 넣어 둔다)
    lv_main = to_upper( lv_main ).
    INSERT VALUE #( alias = lv_main source = lv_main ) INTO TABLE lt_alias.
    IF strlen( lv_main ) <= 30 AND line_exists( mt_tabinfo[ tabname = lv_main ] ).
      INSERT VALUE #( base_tab = lv_main cds_name = lv_entity ) INTO TABLE mt_main.   " 대표 CDS 고를 때 먼저
    ENDIF.
    IF lv_mainas IS NOT INITIAL.
      INSERT VALUE #( alias = to_upper( lv_mainas ) source = lv_main ) INTO TABLE lt_alias.
    ENDIF.

    FIND ALL OCCURRENCES OF PCRE lc_join IN lv_text IGNORING CASE RESULTS DATA(lt_join).
    LOOP AT lt_join INTO DATA(ls_join).
      READ TABLE ls_join-submatches INTO DATA(ls_sub) INDEX 1.
      IF sy-subrc <> 0 OR ls_sub-offset < 0.
        CONTINUE.
      ENDIF.
      DATA(lv_jsrc) = to_upper( substring( val = lv_text off = ls_sub-offset len = ls_sub-length ) ).
      INSERT VALUE #( alias = lv_jsrc source = lv_jsrc ) INTO TABLE lt_alias.
      READ TABLE ls_join-submatches INTO ls_sub INDEX 2.
      IF sy-subrc = 0 AND ls_sub-offset >= 0 AND ls_sub-length > 0.
        INSERT VALUE #( alias  = to_upper( substring( val = lv_text off = ls_sub-offset len = ls_sub-length ) )
                        source = lv_jsrc ) INTO TABLE lt_alias.
      ENDIF.
    ENDLOOP.

    " 요소 목록 { … } — 메인 소스 다음 첫 '{' 부터
    DATA(lv_start) = find( val = lv_text sub = `{` off = lv_off + lv_len ).
    IF lv_start < 0.
      RETURN.
    ENDIF.
    DATA(lt_elem) = split_elements( iv_text  = lv_text
                                    iv_start = lv_start ).

    LOOP AT lt_elem INTO DATA(lv_elem).

      " 공백 정리 → 앞의 @어노테이션 떼기 → key / virtual 떼기
      REPLACE ALL OCCURRENCES OF PCRE `\s+` IN lv_elem WITH ` `.
      lv_elem = strip_annotations( lv_elem ).
      REPLACE FIRST OCCURRENCE OF PCRE `^(?:key|virtual)\s+` IN lv_elem WITH `` IGNORING CASE.

      CLEAR: lv_qual, lv_field, lv_as.
      FIND FIRST OCCURRENCE OF PCRE lc_elem IN lv_elem IGNORING CASE SUBMATCHES lv_qual lv_field lv_as.
      IF sy-subrc <> 0.
        CONTINUE.                " 식(cast·case·함수·연산) → 원천 필드 하나로 안 정해짐
      ENDIF.

      " 원천: 별칭으로 정한다 (별칭이 없으면 메인 소스). 연관 노출(_Text)·연관 경로(_Text.Name)는 건너뜀
      CLEAR lv_source.
      IF lv_qual IS INITIAL.
        IF lv_field CP '_*'.
          CONTINUE.
        ENDIF.
        lv_source = lv_main.
      ELSE.
        lv_qual = to_upper( lv_qual ).
        READ TABLE lt_alias INTO DATA(ls_alias) WITH TABLE KEY alias = lv_qual.
        IF sy-subrc <> 0.
          CONTINUE.
        ENDIF.
        lv_source = ls_alias-source.
      ENDIF.

      " 이번에 내려받는 테이블이어야 함 (다른 CDS·뷰를 읽는 요소는 건너뜀)
      IF strlen( lv_source ) > 30 OR NOT line_exists( mt_tabinfo[ tabname = lv_source ] ).
        CONTINUE.
      ENDIF.

      INSERT VALUE #( base_tab   = lv_source
                      base_field = to_upper( lv_field )
                      cds_name   = lv_entity
                      cds_field  = COND #( WHEN lv_as IS NOT INITIAL THEN lv_as ELSE lv_field ) )
             INTO TABLE mt_map.                             " 같은 줄은 무시됨

    ENDLOOP.

  ENDMETHOD.


  METHOD split_elements.

    " iv_start = 요소 목록을 여는 '{' 위치. 깊이 0 의 ',' 로 나누고 짝이 맞는 '}' 에서 끝
    " 괄호 ( [ { 안과 '문자열' 안의 쉼표는 요소 구분이 아님 (어노테이션 값, cast(…), case … 등)
    DATA: lv_depth TYPE i,
          lv_hit   TYPE i.

    DATA(lv_from) = iv_start + 1.
    DATA(lv_pos)  = iv_start + 1.
    DATA(lv_len)  = strlen( iv_text ).

    WHILE lv_pos < lv_len.
      FIND PCRE `[(){}\[\],']` IN SECTION OFFSET lv_pos OF iv_text MATCH OFFSET lv_hit.
      IF sy-subrc <> 0.
        RETURN.
      ENDIF.
      DATA(lv_c) = substring( val = iv_text off = lv_hit len = 1 ).
      CASE lv_c.
        WHEN `'`.
          lv_hit = find( val = iv_text sub = `'` off = lv_hit + 1 ).   " 닫는 따옴표로
          IF lv_hit < 0.
            RETURN.
          ENDIF.
        WHEN `(` OR `[` OR `{`.
          lv_depth = lv_depth + 1.
        WHEN `)` OR `]`.
          lv_depth = lv_depth - 1.
        WHEN `}`.
          IF lv_depth = 0.
            APPEND substring( val = iv_text off = lv_from len = lv_hit - lv_from ) TO rt_elem.
            RETURN.
          ENDIF.
          lv_depth = lv_depth - 1.
        WHEN `,`.
          IF lv_depth = 0.
            APPEND substring( val = iv_text off = lv_from len = lv_hit - lv_from ) TO rt_elem.
            lv_from = lv_hit + 1.
          ENDIF.
      ENDCASE.
      lv_pos = lv_hit + 1.
    ENDWHILE.

  ENDMETHOD.


  METHOD strip_annotations.

    " 요소 앞의 @어노테이션을 뗀다. 값: [..] / {..} / '..' / 단어(#ENUM, true, 숫자) / 없음
    DATA lv_len TYPE i.

    rv_text = condense( iv_text ).
    WHILE strlen( rv_text ) > 0 AND rv_text(1) = '@'.

      FIND FIRST OCCURRENCE OF PCRE `^@<?[\w.]+\s*` IN rv_text MATCH LENGTH lv_len.
      IF sy-subrc <> 0.
        RETURN.
      ENDIF.
      rv_text = substring( val = rv_text off = lv_len ).
      IF strlen( rv_text ) = 0 OR rv_text(1) <> ':'.
        CONTINUE.                                          " 값 없는 어노테이션
      ENDIF.

      rv_text = condense( substring( val = rv_text off = 1 ) ).
      IF strlen( rv_text ) = 0.
        RETURN.
      ENDIF.
      CASE rv_text(1).
        WHEN '[' OR '{'.
          lv_len = balanced_end( rv_text ).
        WHEN ''''.
          lv_len = find( val = rv_text sub = `'` off = 1 ) + 1.
        WHEN OTHERS.
          lv_len = find( val = rv_text sub = ` ` ).
      ENDCASE.
      IF lv_len <= 0.
        CLEAR rv_text.
        RETURN.
      ENDIF.
      rv_text = condense( substring( val = rv_text off = lv_len ) ).

    ENDWHILE.

  ENDMETHOD.


  METHOD balanced_end.

    " iv_text 가 [ 또는 { 로 시작할 때 짝이 맞는 닫는 괄호 다음 위치 (못 찾으면 -1)
    DATA: lv_depth TYPE i,
          lv_pos   TYPE i,
          lv_hit   TYPE i.

    rv_pos = -1.
    DATA(lv_len) = strlen( iv_text ).

    WHILE lv_pos < lv_len.
      FIND PCRE `[(){}\[\]']` IN SECTION OFFSET lv_pos OF iv_text MATCH OFFSET lv_hit.
      IF sy-subrc <> 0.
        RETURN.
      ENDIF.
      DATA(lv_c) = substring( val = iv_text off = lv_hit len = 1 ).
      CASE lv_c.
        WHEN `'`.
          lv_hit = find( val = iv_text sub = `'` off = lv_hit + 1 ).
          IF lv_hit < 0.
            RETURN.
          ENDIF.
        WHEN `(` OR `[` OR `{`.
          lv_depth = lv_depth + 1.
        WHEN OTHERS.
          lv_depth = lv_depth - 1.
          IF lv_depth = 0.
            rv_pos = lv_hit + 1.
            RETURN.
          ENDIF.
      ENDCASE.
      lv_pos = lv_hit + 1.
    ENDWHILE.

  ENDMETHOD.


  METHOD build_ranges.

    mr_tcls = s_tcls[].

    " 테이블: 입력한 테이블. 비우면 전체
    mr_tab = s_tab[].

    " 업무 영역: 표의 최상위 모듈과 그 아래 (FI → FI, FI-*). '전체'면 조건 없음
    CLEAR mr_area.
    IF r_any = abap_false.
      LOOP AT mt_area INTO DATA(ls_area).
        IF ( r_fcm = abap_true AND ls_area-area <> 'FCM' )
        OR ( r_scm = abap_true AND ls_area-area <> 'SCM' ).
          CONTINUE.
        ENDIF.
        APPEND VALUE #( sign = 'I' option = 'EQ' low = ls_area-top ) TO mr_area.
        APPEND VALUE #( sign = 'I' option = 'CP' low = |{ ls_area-top }-*| ) TO mr_area.
      ENDLOOP.
    ENDIF.

    " 애플리케이션 컴포넌트 (더 좁힐 때): FI 를 넣으면 FI 와 그 아래(FI-*)까지
    CLEAR mr_comp.
    LOOP AT s_comp INTO DATA(ls_comp).
      APPEND ls_comp TO mr_comp.
      IF ls_comp-option = 'EQ'.
        APPEND VALUE #( sign = ls_comp-sign option = 'CP' low = |{ ls_comp-low }-*| ) TO mr_comp.
      ENDIF.
    ENDLOOP.

  ENDMETHOD.


  METHOD count_only.

    progress( '건수 확인 중…' ).

    SELECT FROM dd03l AS f
             INNER JOIN dd02l AS h
               ON  h~tabname  = f~tabname
               AND h~as4local = 'A'
               AND h~as4vers  = '0000'
             LEFT OUTER JOIN tadir AS o
               ON  o~pgmid    = 'R3TR'
               AND o~object   = 'TABL'
               AND o~obj_name = f~tabname
             LEFT OUTER JOIN tdevc AS p                 " 패키지 → 애플리케이션 컴포넌트
               ON  p~devclass = o~devclass
             LEFT OUTER JOIN df14l AS c
               ON  c~fctr_id  = p~component
               AND c~as4local = 'A'
      FIELDS COUNT( DISTINCT f~tabname ) AS cnt_tab,
             COUNT( * )                  AS cnt_fld
      WHERE f~tabname   IN @mr_tab
        AND f~as4local  =  'A'
        AND f~as4vers   =  '0000'
        AND f~fieldname NOT LIKE '.%'
        AND h~tabclass  IN @mr_tcls
        AND c~ps_posid  IN @mr_area                              " 업무 영역 ('전체'면 조건 없음)
        AND c~ps_posid  IN @mr_comp                              " 비우면 조건 없음
        AND ( o~devclass NOT LIKE '$%' OR o~devclass IS NULL )   " $ 패키지(로컬 오브젝트) 제외
      INTO @DATA(ls_cnt).

    DATA(lv_chunk) = COND i( WHEN p_chunk > 0 THEN p_chunk ELSE 100000 ).
    DATA(lv_files) = ( ls_cnt-cnt_fld + lv_chunk - 1 ) DIV lv_chunk.

    DATA(lv_msg) = |테이블 { ls_cnt-cnt_tab NUMBER = USER }개, 필드 { ls_cnt-cnt_fld NUMBER = USER }건 | &&
                   |→ { lv_chunk NUMBER = USER }건씩 나누면 파일 약 { lv_files }개|.
    MESSAGE lv_msg TYPE 'I'.

  ENDMETHOD.


  METHOD set_file_base.

    " 입력한 경로에서 확장자를 떼고 실행 날짜·시간을 붙인다 (실행할 때마다 새 이름 → 같은 이름 파일과 안 부딪힘)
    "   예: C:\temp\SAP_TABLE_FIELDS → C:\temp\SAP_TABLE_FIELDS_20261207_143015.xlsx
    "   파일이 여러 개면 _001, _002 … 를 더 붙인다 (flush)
    DATA(lv_file) = CONV string( p_file ).
    FIND PCRE `\.[^.\\/]*$` IN lv_file MATCH OFFSET DATA(lv_off).
    IF sy-subrc = 0.
      lv_file = substring( val = lv_file len = lv_off ).
    ENDIF.

    mv_base = |{ lv_file }_{ sy-datlo }_{ sy-timlo }|.
    mv_ext  = COND #( WHEN p_csv = abap_true THEN `csv` ELSE `xlsx` ).

  ENDMETHOD.


  METHOD area_of.

    " 애플리케이션 컴포넌트 첫 마디로 업무 영역 (CO-OM → CO → FCM). 표에 없으면 빈칸
    SPLIT iv_comp AT '-' INTO DATA(lv_top) DATA(lv_rest) ##NEEDED.
    rv_area = VALUE #( mt_area[ top = lv_top ]-area OPTIONAL ).

  ENDMETHOD.


  METHOD select_tables.

    progress( '테이블 목록 조회 중…' ).

    SELECT FROM dd02l AS h
             LEFT OUTER JOIN dd02t AS ht
               ON  ht~tabname    = h~tabname
               AND ht~ddlanguage = @p_langu
               AND ht~as4local   = 'A'
               AND ht~as4vers    = '0000'
             LEFT OUTER JOIN dd02t AS hte
               ON  hte~tabname    = h~tabname
               AND hte~ddlanguage = 'E'
               AND hte~as4local   = 'A'
               AND hte~as4vers    = '0000'
             LEFT OUTER JOIN tadir AS o
               ON  o~pgmid    = 'R3TR'
               AND o~object   = 'TABL'
               AND o~obj_name = h~tabname
             LEFT OUTER JOIN tdevc AS p                 " 패키지 → 애플리케이션 컴포넌트
               ON  p~devclass = o~devclass
             LEFT OUTER JOIN df14l AS c
               ON  c~fctr_id  = p~component
               AND c~as4local = 'A'
      FIELDS h~tabname,
             coalesce( ht~ddtext, hte~ddtext ) AS tabtext,
             o~devclass,
             c~ps_posid AS appl_comp
      WHERE h~tabname  IN @mr_tab
        AND h~as4local =  'A'
        AND h~as4vers  =  '0000'
        AND h~tabclass IN @mr_tcls
        AND c~ps_posid IN @mr_area                                " 업무 영역 ('전체'면 조건 없음)
        AND c~ps_posid IN @mr_comp                                " 비우면 조건 없음
        AND ( o~devclass NOT LIKE '$%' OR o~devclass IS NULL )    " $ 패키지(로컬 오브젝트) 제외
      ORDER BY h~tabname
      INTO CORRESPONDING FIELDS OF TABLE @mt_tab.

    DELETE ADJACENT DUPLICATES FROM mt_tab COMPARING tabname.

    LOOP AT mt_tab ASSIGNING FIELD-SYMBOL(<ls_tab>).
      <ls_tab>-area = area_of( <ls_tab>-appl_comp ).
    ENDLOOP.
    mt_tabinfo = mt_tab.

  ENDMETHOD.


  METHOD process_tables.

    DATA lr_batch TYPE tr_tab.

    rv_ok = abap_true.
    DATA(lv_tabs) = lines( mt_tab ).

    " 테이블 500개씩 필드 조회 (한 번에 전체를 읽으면 메모리가 모자랄 수 있음)
    LOOP AT mt_tab INTO DATA(ls_tab).
      DATA(lv_idx) = sy-tabix.
      APPEND VALUE #( sign = 'I' option = 'EQ' low = ls_tab-tabname ) TO lr_batch.
      IF lines( lr_batch ) < c_batch AND lv_idx < lv_tabs.
        CONTINUE.
      ENDIF.

      DATA(lv_done) = mv_total + lines( mt_buf ).
      DATA(lv_text) = |필드 조회 중… 테이블 { lv_idx NUMBER = USER } / { lv_tabs NUMBER = USER } | &&
                      |(누적 { lv_done NUMBER = USER }건)|.
      progress( lv_text ).
      add_rows( select_fields( lr_batch ) ).
      CLEAR lr_batch.

      IF r_alv = abap_true AND lines( mt_buf ) > c_alv_max.
        MESSAGE |{ c_alv_max NUMBER = USER }건이 넘어 화면에 다 띄울 수 없습니다. 파일로 저장하세요.|
                TYPE 'S' DISPLAY LIKE 'E'.
        rv_ok = abap_false.
        RETURN.
      ENDIF.
    ENDLOOP.

  ENDMETHOD.


  METHOD select_fields.

    " 설명은 선택한 언어 → 없으면 영어. 데이터 엘리먼트 없이 만든 필드는 DD03T 설명
    SELECT FROM dd03l AS f
             LEFT OUTER JOIN dd04t AS dt
               ON  dt~rollname   = f~rollname
               AND dt~ddlanguage = @p_langu
               AND dt~as4local   = 'A'
               AND dt~as4vers    = '0000'
             LEFT OUTER JOIN dd04t AS dte
               ON  dte~rollname   = f~rollname
               AND dte~ddlanguage = 'E'
               AND dte~as4local   = 'A'
               AND dte~as4vers    = '0000'
             LEFT OUTER JOIN dd03t AS ft
               ON  ft~tabname    = f~tabname
               AND ft~ddlanguage = @p_langu
               AND ft~as4local   = 'A'
               AND ft~fieldname  = f~fieldname
      FIELDS f~tabname,
             f~position,
             f~fieldname,
             f~rollname,
             f~domname,
             f~datatype,
             f~leng,
             f~decimals,
             f~checktable,
             coalesce( dt~ddtext, coalesce( ft~ddtext, dte~ddtext ) ) AS fieldtext
      WHERE f~tabname   IN @ir_tab
        AND f~as4local  =  'A'
        AND f~as4vers   =  '0000'
        AND f~fieldname NOT LIKE '.%'          " .INCLUDE / .APPEND 줄은 빼고 펼쳐진 필드만
      ORDER BY f~tabname, f~position
      INTO CORRESPONDING FIELDS OF TABLE @rt_raw.

  ENDMETHOD.


  METHOD add_rows.

    LOOP AT it_raw INTO DATA(ls_raw).

      IF ls_raw-tabname <> mv_prev_tab.
        " 새 테이블 시작 — 파일 한 개 분량이 찼으면 여기서 끊는다 (한 테이블이 두 파일로 나뉘지 않게)
        IF r_alv = abap_false AND lines( mt_buf ) >= p_chunk.
          flush( ).
        ENDIF.
        mv_prev_tab = ls_raw-tabname.
        CLEAR ms_tab.
        READ TABLE mt_tabinfo INTO ms_tab WITH TABLE KEY tabname = ls_raw-tabname.
        mv_tab_cds = VALUE #( mt_pick[ base_tab = ls_raw-tabname ]-cds_name OPTIONAL ).
      ENDIF.

      DATA(ls_out) = VALUE ty_out( area       = ms_tab-area
                                   appl_comp  = ms_tab-appl_comp
                                   devclass   = ms_tab-devclass
                                   tabname    = ls_raw-tabname
                                   tabtext    = ms_tab-tabtext
                                   fieldname  = ls_raw-fieldname
                                   rollname   = ls_raw-rollname
                                   domname    = ls_raw-domname
                                   datatype   = ls_raw-datatype
                                   leng       = ls_raw-leng
                                   decimals   = ls_raw-decimals
                                   checktable = ls_raw-checktable
                                   fieldtext  = ls_raw-fieldtext ).

      " 대표 CDS 1개: 필드 한 줄. CDS 이름은 그 테이블의 모든 줄에, CDS 필드는 그 CDS 에 쓰인 필드만
      IF mv_one = abap_true.
        ls_out-cds_name = mv_tab_cds.
        READ TABLE mt_map INTO DATA(ls_one) WITH KEY base_tab   = ls_raw-tabname
                                                     base_field = ls_raw-fieldname.
        IF sy-subrc = 0.
          ls_out-cds_field = ls_one-cds_field.
        ENDIF.
        IF ls_out-cds_field IS NOT INITIAL OR mv_only = abap_false.
          APPEND ls_out TO mt_buf.
        ENDIF.
        CONTINUE.
      ENDIF.

      " CDS 전부: 매핑 수만큼 줄을 나눠서
      DATA(lv_found) = abap_false.
      LOOP AT mt_map INTO DATA(ls_map) WHERE base_tab   = ls_raw-tabname
                                         AND base_field = ls_raw-fieldname.
        ls_out-cds_name  = ls_map-cds_name.
        ls_out-cds_field = ls_map-cds_field.
        APPEND ls_out TO mt_buf.
        lv_found = abap_true.
      ENDLOOP.

      IF lv_found = abap_false AND mv_only = abap_false.
        APPEND ls_out TO mt_buf.
      ENDIF.

    ENDLOOP.

  ENDMETHOD.


  METHOD flush.

    CHECK mt_buf IS NOT INITIAL.

    " 파일이 하나뿐이면(처음이자 마지막) 번호 없이, 여러 개면 _001, _002 …
    mv_part = mv_part + 1.
    DATA(lv_file) = COND string(
      WHEN iv_last = abap_true AND mv_part = 1
      THEN |{ mv_base }.{ mv_ext }|
      ELSE |{ mv_base }_{ mv_part WIDTH = 3 ALIGN = RIGHT PAD = '0' }.{ mv_ext }| ).

    progress( |파일 { mv_part } 만드는 중… ({ lines( mt_buf ) NUMBER = USER }건)| ).

    IF p_csv = abap_true.
      save_file( iv_file = lv_file
                 it_csv  = to_csv( ) ).
    ELSE.
      save_file( iv_file = lv_file
                 iv_xlsx = create_salv( )->to_xml( xml_type = if_salv_bs_xml=>c_type_xlsx ) ).
    ENDIF.

    mv_total = mv_total + lines( mt_buf ).
    APPEND |{ lv_file }  ({ lines( mt_buf ) NUMBER = USER }건)| TO mt_files.
    CLEAR mt_buf.

  ENDMETHOD.


  METHOD to_csv.

    DATA lt_cell TYPE string_table.
    FIELD-SYMBOLS <lv_value> TYPE any.

    " 헤더
    lt_cell = VALUE #( FOR ls_c IN mt_cols ( csv_value( ls_c-text ) ) ).
    APPEND concat_lines_of( table = lt_cell sep = `,` ) TO rt_csv.

    " 데이터
    LOOP AT mt_buf ASSIGNING FIELD-SYMBOL(<ls_out>).
      CLEAR lt_cell.
      LOOP AT mt_cols INTO DATA(ls_col).
        ASSIGN COMPONENT ls_col-name OF STRUCTURE <ls_out> TO <lv_value>.
        APPEND csv_value( |{ <lv_value> }| ) TO lt_cell.
      ENDLOOP.
      APPEND concat_lines_of( table = lt_cell sep = `,` ) TO rt_csv.
    ENDLOOP.

  ENDMETHOD.


  METHOD csv_value.

    " 쉼표·따옴표·줄바꿈이 있으면 "…" 로 감싸고 안의 " 는 "" 로
    rv_value = iv_value.
    IF rv_value CA |",\r\n|.
      rv_value = `"` && replace( val = rv_value sub = `"` with = `""` occ = 0 ) && `"`.
    ENDIF.

  ENDMETHOD.


  METHOD save_file.

    " PC 로 저장 (SAP GUI). xlsx 는 바이너리, CSV 는 UTF-8 + BOM
    IF p_csv = abap_true.
      DATA(lt_csv) = it_csv.
      cl_gui_frontend_services=>gui_download(
        EXPORTING
          filename  = iv_file
          filetype  = 'ASC'
          codepage  = '4110'                 " UTF-8
          write_bom = abap_true              " 엑셀에서 한글 안 깨지게
        CHANGING
          data_tab  = lt_csv
        EXCEPTIONS
          OTHERS    = 1 ).
    ELSE.
      DATA(lt_bin) = cl_bcs_convert=>xstring_to_solix( iv_xlsx ).
      cl_gui_frontend_services=>gui_download(
        EXPORTING
          bin_filesize = xstrlen( iv_xlsx )
          filename     = iv_file
          filetype     = 'BIN'
        CHANGING
          data_tab     = lt_bin
        EXCEPTIONS
          OTHERS       = 1 ).
    ENDIF.
    IF sy-subrc <> 0.
      MESSAGE |PC 파일 저장 실패: { iv_file } (폴더가 있는지, 같은 파일이 엑셀에 열려 있지 않은지 확인)| TYPE 'E'.
    ENDIF.

  ENDMETHOD.


  METHOD create_salv.

    TRY.
        cl_salv_table=>factory( IMPORTING r_salv_table = ro_salv
                                CHANGING  t_table      = mt_buf ).
      CATCH cx_salv_msg INTO DATA(lx_salv).
        MESSAGE lx_salv TYPE 'E'.
    ENDTRY.

    DATA(lo_cols) = ro_salv->get_columns( ).
    lo_cols->set_optimize( abap_true ).

    " 칸 제목 (엑셀 헤더도 이 제목으로 나간다)
    LOOP AT mt_cols INTO DATA(ls_col).
      TRY.
          DATA(lo_col) = lo_cols->get_column( ls_col-name ).
          lo_col->set_short_text( CONV #( ls_col-text ) ).
          lo_col->set_medium_text( CONV #( ls_col-text ) ).
          lo_col->set_long_text( CONV #( ls_col-text ) ).
        CATCH cx_salv_not_found.
      ENDTRY.
    ENDLOOP.

    ro_salv->get_functions( )->set_all( ).                       " 툴바 전부 (엑셀 내보내기 포함)
    ro_salv->get_display_settings( )->set_striped_pattern( abap_true ).
    ro_salv->get_display_settings( )->set_list_header( CONV #( |COL 조사 — { lines( mt_buf ) }건| ) ).

    " 레이아웃 저장 허용 (칸 숨김·순서 바꾼 걸 저장해 두고 쓰기)
    DATA(lo_layout) = ro_salv->get_layout( ).
    lo_layout->set_key( VALUE #( report = sy-repid ) ).
    lo_layout->set_save_restriction( if_salv_c_layout=>restrict_none ).
    lo_layout->set_default( abap_true ).

  ENDMETHOD.


  METHOD progress.

    DATA lv_text TYPE c LENGTH 100.
    lv_text = iv_text.
    CALL FUNCTION 'SAPGUI_PROGRESS_INDICATOR'
      EXPORTING
        text = lv_text.

  ENDMETHOD.

ENDCLASS.


*----------------------------------------------------------------------*
INITIALIZATION.
*----------------------------------------------------------------------*
  t_b1 = '조회 조건 (기본: 업무 영역 FCM + SCM)'.
  t_b2 = 'CDS 매핑 (사용처 — 비우면 안 함)'.

  " CDS 사용처 범위 기본값: 고객 CDS
  s_cds-sign   = 'I'.
  s_cds-option = 'CP'.
  s_cds-low    = 'Y*'.
  APPEND s_cds.
  s_cds-low    = 'Z*'.
  APPEND s_cds.
  t_b3 = '출력'.

  " 선택 텍스트 (텍스트 요소를 안 만들어도 보이게)
  %_r_both_%_app_%-text  = 'FCM + SCM'.
  %_r_fcm_%_app_%-text   = 'FCM 만 (FI, CO, FIN, TR)'.
  %_r_scm_%_app_%-text   = 'SCM 만 (MM, LO, SD, PP …)'.
  %_r_any_%_app_%-text   = '전체 (업무 영역 상관없이)'.
  %_s_tab_%_app_%-text   = '테이블'.
  %_s_comp_%_app_%-text  = '애플리케이션 컴포넌트'.
  %_s_tcls_%_app_%-text  = '테이블 유형'.
  %_p_langu_%_app_%-text = '설명 언어'.
  %_s_cds_%_app_%-text   = 'CDS 이름 범위'.
  %_r_one_%_app_%-text   = '테이블당 대표 CDS 1개'.
  %_r_all_%_app_%-text   = 'CDS 전부 (CDS 수만큼 줄 나눔)'.
  %_p_only_%_app_%-text  = 'CDS 에 매핑된 필드만'.
  %_r_pc_%_app_%-text    = 'PC 파일로 저장'.
  %_r_alv_%_app_%-text   = '화면(ALV) 표시'.
  %_r_cnt_%_app_%-text   = '건수만 확인'.
  %_p_file_%_app_%-text  = 'PC 파일 경로'.
  %_p_chunk_%_app_%-text = '파일 하나당 건수'.
  %_p_xlsx_%_app_%-text  = '엑셀 (xlsx)'.
  %_p_csv_%_app_%-text   = 'CSV (빠름)'.


*----------------------------------------------------------------------*
AT SELECTION-SCREEN OUTPUT.
*----------------------------------------------------------------------*
  " 고른 출력 방식에 맞는 칸만 입력
  LOOP AT SCREEN.
    CASE screen-group1.
      WHEN 'FIL'.
        screen-input = COND #( WHEN r_pc = abap_true THEN '1' ELSE '0' ).
      WHEN OTHERS.
        CONTINUE.
    ENDCASE.
    MODIFY SCREEN.
  ENDLOOP.


*----------------------------------------------------------------------*
AT SELECTION-SCREEN ON VALUE-REQUEST FOR p_file.
*----------------------------------------------------------------------*
  CLEAR: gv_f4_name, gv_f4_path, gv_f4_full.
  cl_gui_frontend_services=>file_save_dialog(
    EXPORTING
      default_extension   = COND #( WHEN p_csv = abap_true THEN `csv` ELSE `xlsx` )
      default_file_name   = `SAP_TABLE_FIELDS`      " 실행할 때 _날짜_시간 이 붙는다
      prompt_on_overwrite = abap_false              " 이름이 매번 달라지므로 덮어쓰기 질문 안 함
    CHANGING
      filename            = gv_f4_name
      path                = gv_f4_path
      fullpath            = gv_f4_full
    EXCEPTIONS
      OTHERS              = 1 ).
  IF sy-subrc = 0 AND gv_f4_full IS NOT INITIAL.
    p_file = gv_f4_full.
  ENDIF.


*----------------------------------------------------------------------*
AT SELECTION-SCREEN.
*----------------------------------------------------------------------*
  CHECK sscrfields-ucomm = 'ONLI' OR sscrfields-ucomm = 'SJOB'.   " 실행(F8) / 백그라운드(F9)

  IF sscrfields-ucomm = 'SJOB' AND r_pc = abap_true.
    MESSAGE 'PC 파일 저장은 백그라운드로 실행할 수 없습니다. F8로 실행하세요.' TYPE 'E'.
  ENDIF.
  IF r_pc = abap_true AND p_file IS INITIAL.
    MESSAGE 'PC 파일 경로를 입력하세요 (F4).' TYPE 'E'.
  ENDIF.
  IF r_pc = abap_true AND ( p_chunk < 1000 OR p_chunk > 1000000 ).
    MESSAGE '파일 하나당 건수는 1,000 ~ 1,000,000 사이로 입력하세요.' TYPE 'E'.
  ENDIF.


*----------------------------------------------------------------------*
START-OF-SELECTION.
*----------------------------------------------------------------------*
  NEW lcl_col_survey( )->run( ).
