*&---------------------------------------------------------------------*
*& Report ZCM_COL_SURVEY
*&---------------------------------------------------------------------*
*& COL 조사 — SAP 테이블/필드 정의(DDIC) 전체 다운로드 (SAP GUI, 1회성)
*&
*&  · 조건을 비우면 시스템 전체 필드. 수백만 건일 수 있어서 파일을 나눠 저장한다
*&    (기본 10만 건씩: COL_조사_001.xlsx, _002.xlsx …, 한 테이블은 두 파일로 안 나뉨)
*&  · 저장 위치: PC(포그라운드) 또는 서버 AL11(백그라운드 가능 — 시간 제한 걱정 없음)
*&  · 테이블을 500개씩 끊어서 읽는다 → 메모리에는 파일 한 개 분량만 올라간다
*&
*&  · SAP 기준 : DD03L(필드) + DD02T(테이블 설명) + DD04T/DD03T(필드 설명)
*&  · 모듈     : TADIR → TDEVC-COMPONENT → DF14L-PS_POSID 의 첫 마디 (FI-GL-GL → FI)
*&  · CDS 기준 : (선택) CDS 이름을 넣었을 때만. DDIC 기반 CDS 의 SQL 뷰를 DD27S 로
*&              원천 테이블 필드까지 따라간다 (최대 10단계). 뷰 엔티티는 추적 못 함 → 팝업
*&  · 읽기만 한다. 저장·등록 없음.
*&---------------------------------------------------------------------*
REPORT zcm_col_survey LINE-SIZE 255.

TABLES sscrfields.

TYPES:
  " 출력 한 줄 (= 엑셀 한 행). 칸 순서 = 엑셀 칸 순서
  BEGIN OF ty_out,
    module     TYPE c LENGTH 10,            " 모듈 (컴포넌트 첫 마디)
    appl_comp  TYPE df14l-ps_posid,         " 애플리케이션 컴포넌트
    devclass   TYPE tadir-devclass,         " 패키지
    tabname    TYPE dd03l-tabname,          " 테이블
    tabtext    TYPE dd02t-ddtext,           " 테이블 설명
    position   TYPE i,                      " 필드 순번
    keyflag    TYPE dd03l-keyflag,          " 키
    fieldname  TYPE dd03l-fieldname,        " 필드
    rollname   TYPE dd03l-rollname,         " 데이터 엘리먼트
    domname    TYPE dd03l-domname,          " 도메인
    datatype   TYPE dd03l-datatype,         " 데이터 타입
    leng       TYPE i,                      " 길이
    decimals   TYPE i,                      " 소수점
    checktable TYPE dd03l-checktable,       " 체크 테이블
    fieldtext  TYPE dd04t-ddtext,           " 필드 설명
    cds_name   TYPE ddldependency-ddlname,  " CDS 이름 (DDL 소스)
    cds_field  TYPE dd27s-viewfield,        " CDS 필드 (SQL 뷰 필드명, 대문자)
  END OF ty_out,
  tt_out TYPE STANDARD TABLE OF ty_out WITH EMPTY KEY,

  " DD03L 에서 읽은 필드 한 줄
  BEGIN OF ty_raw,
    tabname    TYPE dd03l-tabname,
    position   TYPE dd03l-position,
    keyflag    TYPE dd03l-keyflag,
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

  " 원천 테이블 필드 → CDS 필드 (같은 원천 필드가 CDS 여러 개·필드 여러 개에 걸릴 수 있음)
  BEGIN OF ty_map,
    base_tab   TYPE dd27s-tabname,
    base_field TYPE dd27s-fieldname,
    cds_name   TYPE ddldependency-ddlname,
    cds_field  TYPE dd27s-viewfield,
  END OF ty_map,
  tt_map TYPE SORTED TABLE OF ty_map WITH UNIQUE KEY base_tab base_field cds_name cds_field,

  " DDIC 뷰 필드 → 원천 테이블 필드 (뷰 하나 단위로 캐시)
  BEGIN OF ty_vfield,
    viewname   TYPE dd02l-tabname,
    viewfield  TYPE dd27s-viewfield,
    base_tab   TYPE dd27s-tabname,
    base_field TYPE dd27s-fieldname,
  END OF ty_vfield,
  tt_vfield TYPE STANDARD TABLE OF ty_vfield WITH EMPTY KEY.

" 선택화면용
DATA: gv_tabname  TYPE dd02l-tabname,
      gv_tabclass TYPE dd02l-tabclass,
      gv_posid    TYPE df14l-ps_posid,
      gv_ddlname  TYPE ddldependency-ddlname.

" 파일 저장 대화상자용
DATA: gv_f4_name TYPE string,
      gv_f4_path TYPE string,
      gv_f4_full TYPE string.

*----------------------------------------------------------------------*
* 선택화면 (선택 텍스트는 INITIALIZATION 에서 코드로 넣는다 → 텍스트 요소 따로 안 만들어도 됨)
*----------------------------------------------------------------------*
SELECTION-SCREEN BEGIN OF BLOCK b1 WITH FRAME TITLE t_b1.
  SELECT-OPTIONS: s_tab  FOR gv_tabname,
                  s_mod  FOR gv_posid NO INTERVALS,
                  s_tcls FOR gv_tabclass NO INTERVALS DEFAULT 'TRANSP'.
  PARAMETERS      p_langu TYPE sy-langu DEFAULT sy-langu.
SELECTION-SCREEN END OF BLOCK b1.

SELECTION-SCREEN BEGIN OF BLOCK b2 WITH FRAME TITLE t_b2.
  SELECT-OPTIONS s_cds FOR gv_ddlname NO INTERVALS.
  PARAMETERS     p_only AS CHECKBOX.
SELECTION-SCREEN END OF BLOCK b2.

SELECTION-SCREEN BEGIN OF BLOCK b3 WITH FRAME TITLE t_b3.
  PARAMETERS: r_pc    RADIOBUTTON GROUP out DEFAULT 'X' USER-COMMAND out,  " PC 파일
              r_srv   RADIOBUTTON GROUP out,                               " 서버 파일 (AL11)
              r_alv   RADIOBUTTON GROUP out,                               " 화면
              r_cnt   RADIOBUTTON GROUP out.                               " 건수만
  PARAMETERS: p_file  TYPE localfile MODIF ID pc,
              p_sfile TYPE localfile MODIF ID srv,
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
    CONSTANTS: c_max_depth TYPE i VALUE 10,        " CDS → CDS → … 최대 단계
               c_batch     TYPE i VALUE 500,       " 필드 조회 한 번에 넣는 테이블 수
               c_alv_max   TYPE i VALUE 300000.    " 화면(ALV)에 띄울 최대 건수

    TYPES:
      tr_tab   TYPE RANGE OF dd02l-tabname,

      " DD27S 에 나온 이름이 무엇인지: T = 원천 테이블, V = DDIC 뷰(CDS SQL 뷰 포함), X = 못 따라감
      BEGIN OF ty_kind,
        name    TYPE dd27s-tabname,
        kind    TYPE c LENGTH 1,
        sqlview TYPE dd02l-tabname,
      END OF ty_kind,

      " 테이블 한 개 정보 (테이블 목록)
      BEGIN OF ty_tab,
        tabname  TYPE dd02l-tabname,
        tabtext  TYPE dd02t-ddtext,
        devclass TYPE tadir-devclass,
        ps_posid TYPE df14l-ps_posid,
      END OF ty_tab,

      " 출력 칸 (ALV 제목·엑셀/CSV 헤더 공용)
      BEGIN OF ty_col,
        name TYPE lvc_fname,
        text TYPE string,
      END OF ty_col.

    DATA: mt_cols     TYPE STANDARD TABLE OF ty_col WITH EMPTY KEY,
          " 조회 조건
          mr_tab      TYPE tr_tab,
          mr_tcls     TYPE RANGE OF dd02l-tabclass,
          mr_posid    TYPE RANGE OF df14l-ps_posid,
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
          mt_vcache   TYPE SORTED TABLE OF ty_vfield WITH NON-UNIQUE KEY viewname viewfield,
          mt_vdone    TYPE SORTED TABLE OF dd02l-tabname WITH UNIQUE KEY table_line,
          mt_kind     TYPE HASHED TABLE OF ty_kind WITH UNIQUE KEY name,
          mt_skip_cds TYPE string_table.

    METHODS:
      confirm_all
        RETURNING VALUE(rv_ok) TYPE abap_bool,
      build_cds_map,
      resolve_view
        IMPORTING iv_view         TYPE dd02l-tabname
                  iv_depth        TYPE i
        RETURNING VALUE(rt_field) TYPE tt_vfield,
      get_kind
        IMPORTING iv_name        TYPE dd27s-tabname
        RETURNING VALUE(rs_kind) TYPE ty_kind,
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
      flush,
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

    " 칸 제목 (ALV 제목, 엑셀·CSV 헤더). 순서 = 파일 칸 순서
    mt_cols = VALUE #( ( name = 'MODULE'     text = `모듈` )
                       ( name = 'APPL_COMP'  text = `애플리케이션 컴포넌트` )
                       ( name = 'DEVCLASS'   text = `패키지` )
                       ( name = 'TABNAME'    text = `테이블` )
                       ( name = 'TABTEXT'    text = `테이블 설명` )
                       ( name = 'POSITION'   text = `순번` )
                       ( name = 'KEYFLAG'    text = `키` )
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
      MESSAGE '백그라운드에서는 PC로 저장할 수 없습니다. 서버 파일로 실행하세요.' TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
    ENDIF.

    mv_only = xsdbool( p_only = abap_true AND s_cds[] IS NOT INITIAL ).   " CDS 를 넣었을 때만 의미 있음

    " 조건 없이 전체 → 한 번 확인 (건수만 확인·백그라운드는 묻지 않음)
    IF s_tab[] IS INITIAL AND s_mod[] IS INITIAL AND s_cds[] IS INITIAL
       AND r_cnt = abap_false AND sy-batch = abap_false.
      IF confirm_all( ) = abap_false.
        MESSAGE '취소했습니다.' TYPE 'S'.
        RETURN.
      ENDIF.
    ENDIF.

    " 1) CDS 를 넣었으면 원천 필드 ↔ CDS 필드 매핑부터
    build_cds_map( ).
    IF s_tab[] IS INITIAL AND s_mod[] IS INITIAL AND s_cds[] IS NOT INITIAL AND mt_map IS INITIAL.
      " CDS 만 넣었는데 하나도 못 따라감 → 의도치 않게 전체 조회가 되지 않게 여기서 끝
      MESSAGE |CDS 에서 원천 테이블을 찾지 못했습니다 (뷰 엔티티는 추적 불가): {
               concat_lines_of( table = mt_skip_cds sep = `, ` ) }| TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
    ENDIF.

    build_ranges( ).

    " 2) 건수만 확인
    IF r_cnt = abap_true.
      count_only( ).
      RETURN.
    ENDIF.

    IF r_pc = abap_true OR r_srv = abap_true.
      set_file_base( ).
    ENDIF.

    " 3) 테이블 목록 → 500개씩 필드 조회 → 파일 한 개 분량마다 저장
    select_tables( ).
    IF mt_tab IS INITIAL.
      MESSAGE '조회된 테이블이 없습니다.' TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
    ENDIF.

    IF process_tables( ) = abap_false.
      RETURN.
    ENDIF.

    IF mt_skip_cds IS NOT INITIAL.
      MESSAGE |SQL 뷰가 없어 매핑하지 못한 CDS { lines( mt_skip_cds ) }개 (뷰 엔티티 등): {
               concat_lines_of( table = mt_skip_cds sep = `, ` ) }| TYPE 'I'.
    ENDIF.

    " 4) 출력
    IF r_alv = abap_true.
      IF mt_buf IS INITIAL.
        MESSAGE '조회된 데이터가 없습니다.' TYPE 'S' DISPLAY LIKE 'E'.
        RETURN.
      ENDIF.
      create_salv( )->display( ).
    ELSE.
      flush( ).                                         " 남은 것 마지막 파일로
      IF mv_part = 0.
        MESSAGE '조회된 데이터가 없습니다.' TYPE 'S' DISPLAY LIKE 'E'.
        RETURN.
      ENDIF.
      MESSAGE |파일 { mv_part }개, 총 { mv_total NUMBER = USER }건 저장 완료| TYPE 'S'.
      " 만든 파일 목록 (백그라운드면 스풀에 남는다)
      DATA(lv_head) = |파일 { mv_part }개, 총 { mv_total NUMBER = USER }건|.
      WRITE: / lv_head.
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

    DATA lr_cds TYPE RANGE OF ddldependency-ddlname.

    CHECK s_cds[] IS NOT INITIAL.
    lr_cds = s_cds[].

    progress( 'CDS 매핑 조회 중…' ).

    " DDIC 기반 CDS → SQL 뷰 이름 (뷰 엔티티는 OBJECTTYPE 'VIEW' 줄이 없다)
    SELECT ddlname, objectname
      FROM ddldependency
      WHERE ddlname    IN @lr_cds
        AND objecttype = 'VIEW'
        AND state      = 'A'
      ORDER BY ddlname
      INTO TABLE @DATA(lt_dep).

    " 활성 CDS 중 SQL 뷰가 없는 것 → 매핑 못 함, 실행 후 알려 준다
    SELECT ddlname, as4local
      FROM ddddlsrc
      WHERE ddlname  IN @lr_cds
        AND as4local = 'A'
      ORDER BY ddlname
      INTO TABLE @DATA(lt_src).
    LOOP AT lt_src INTO DATA(ls_src).
      IF NOT line_exists( lt_dep[ ddlname = ls_src-ddlname ] ).
        APPEND CONV string( ls_src-ddlname ) TO mt_skip_cds.
      ENDIF.
    ENDLOOP.

    LOOP AT lt_dep INTO DATA(ls_dep).
      progress( |CDS 매핑: { ls_dep-ddlname }| ).
      DATA(lt_field) = resolve_view( iv_view  = CONV #( ls_dep-objectname )
                                     iv_depth = 1 ).
      LOOP AT lt_field INTO DATA(ls_field).
        INSERT VALUE #( base_tab   = ls_field-base_tab
                        base_field = ls_field-base_field
                        cds_name   = ls_dep-ddlname
                        cds_field  = ls_field-viewfield ) INTO TABLE mt_map.   " 같은 줄은 무시됨
      ENDLOOP.
    ENDLOOP.

  ENDMETHOD.


  METHOD resolve_view.

    " 한 번 푼 뷰는 캐시에서 (CDS 여러 개가 같은 하위 뷰를 쓰는 경우)
    IF NOT line_exists( mt_vdone[ table_line = iv_view ] ).
      INSERT iv_view INTO TABLE mt_vdone.

      " 뷰 필드 → (테이블, 필드). 계산 필드(case, cast 등)는 테이블/필드가 비어 있어 건너뛴다
      SELECT viewfield, tabname, fieldname
        FROM dd27s
        WHERE viewname = @iv_view
          AND as4local = 'A'
          AND as4vers  = '0000'
        ORDER BY objpos
        INTO TABLE @DATA(lt_dd27s).

      LOOP AT lt_dd27s INTO DATA(ls_dd27s)
           WHERE tabname IS NOT INITIAL
             AND fieldname IS NOT INITIAL.

        DATA(ls_kind) = get_kind( ls_dd27s-tabname ).
        CASE ls_kind-kind.

          WHEN 'T'.          " 원천 테이블 → 그대로
            INSERT VALUE #( viewname   = iv_view
                            viewfield  = ls_dd27s-viewfield
                            base_tab   = ls_dd27s-tabname
                            base_field = ls_dd27s-fieldname ) INTO TABLE mt_vcache.

          WHEN 'V'.          " 또 뷰(하위 CDS) → 한 단계 더 내려가서 그 필드의 원천으로
            IF iv_depth < c_max_depth.
              DATA(lt_inner) = resolve_view( iv_view  = ls_kind-sqlview
                                             iv_depth = iv_depth + 1 ).
              LOOP AT lt_inner INTO DATA(ls_inner) WHERE viewfield = ls_dd27s-fieldname.
                INSERT VALUE #( viewname   = iv_view
                                viewfield  = ls_dd27s-viewfield
                                base_tab   = ls_inner-base_tab
                                base_field = ls_inner-base_field ) INTO TABLE mt_vcache.
              ENDLOOP.
            ENDIF.

          WHEN OTHERS.       " 뷰 엔티티 등 못 따라감 → 뺀다
        ENDCASE.

      ENDLOOP.
    ENDIF.

    LOOP AT mt_vcache INTO DATA(ls_cache) WHERE viewname = iv_view.
      APPEND ls_cache TO rt_field.
    ENDLOOP.

  ENDMETHOD.


  METHOD get_kind.

    READ TABLE mt_kind INTO rs_kind WITH TABLE KEY name = iv_name.
    IF sy-subrc = 0.
      RETURN.
    ENDIF.

    rs_kind-name = iv_name.

    SELECT SINGLE tabclass
      FROM dd02l
      WHERE tabname  = @iv_name
        AND as4local = 'A'
        AND as4vers  = '0000'
      INTO @DATA(lv_tabclass).
    IF sy-subrc = 0.
      IF lv_tabclass = 'VIEW'.
        rs_kind-kind    = 'V'.
        rs_kind-sqlview = iv_name.
      ELSE.
        rs_kind-kind = 'T'.
      ENDIF.
    ELSE.
      " DD02L 에 없으면 CDS 이름일 수 있다 → 그 CDS 의 SQL 뷰로
      SELECT SINGLE objectname
        FROM ddldependency
        WHERE ddlname    = @iv_name
          AND objecttype = 'VIEW'
          AND state      = 'A'
        INTO @DATA(lv_sqlview).
      IF sy-subrc = 0.
        rs_kind-kind    = 'V'.
        rs_kind-sqlview = lv_sqlview.
      ELSE.
        rs_kind-kind = 'X'.
      ENDIF.
    ENDIF.

    INSERT rs_kind INTO TABLE mt_kind.

  ENDMETHOD.


  METHOD build_ranges.

    mr_tcls = s_tcls[].

    " 테이블: 입력한 테이블. 테이블·모듈 없이 CDS 만 넣었으면 CDS 가 읽는 원천 테이블만
    "         아무것도 안 넣었으면 빈 조건 = 전체
    mr_tab = s_tab[].
    IF mr_tab IS INITIAL AND s_mod[] IS INITIAL.
      LOOP AT mt_map INTO DATA(ls_m).
        IF NOT line_exists( mr_tab[ low = ls_m-base_tab ] ).
          APPEND VALUE #( sign = 'I' option = 'EQ' low = ls_m-base_tab ) TO mr_tab.
        ENDIF.
      ENDLOOP.
    ENDIF.

    " 모듈: 'MM' → 컴포넌트 'MM' 또는 'MM-*'. 패턴(M* 등)은 컴포넌트에 그대로
    LOOP AT s_mod INTO DATA(ls_mod).
      APPEND ls_mod TO mr_posid.
      IF ls_mod-option = 'EQ'.
        APPEND VALUE #( sign = ls_mod-sign option = 'CP' low = |{ ls_mod-low }-*| ) TO mr_posid.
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
             LEFT OUTER JOIN tdevc AS p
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
        AND c~ps_posid  IN @mr_posid
      INTO @DATA(ls_cnt).

    DATA(lv_chunk) = COND i( WHEN p_chunk > 0 THEN p_chunk ELSE 100000 ).
    DATA(lv_files) = ( ls_cnt-cnt_fld + lv_chunk - 1 ) DIV lv_chunk.

    DATA(lv_msg) = |테이블 { ls_cnt-cnt_tab NUMBER = USER }개, 필드 { ls_cnt-cnt_fld NUMBER = USER }건 | &&
                   |→ { lv_chunk NUMBER = USER }건씩 나누면 파일 약 { lv_files }개|.
    MESSAGE lv_msg TYPE 'I'.

  ENDMETHOD.


  METHOD set_file_base.

    " 입력한 경로에서 확장자를 떼고, 저장할 때 _001.xlsx / _002.xlsx … 를 붙인다
    DATA(lv_file) = COND string( WHEN r_pc = abap_true THEN p_file ELSE p_sfile ).
    FIND PCRE `\.[^.\\/]*$` IN lv_file MATCH OFFSET DATA(lv_off).
    IF sy-subrc = 0.
      lv_file = substring( val = lv_file len = lv_off ).
    ENDIF.

    mv_base = lv_file.
    mv_ext  = COND #( WHEN p_csv = abap_true THEN `csv` ELSE `xlsx` ).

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
             LEFT OUTER JOIN tdevc AS p
               ON  p~devclass = o~devclass
             LEFT OUTER JOIN df14l AS c
               ON  c~fctr_id  = p~component
               AND c~as4local = 'A'
      FIELDS h~tabname,
             coalesce( ht~ddtext, hte~ddtext ) AS tabtext,
             o~devclass,
             c~ps_posid
      WHERE h~tabname  IN @mr_tab
        AND h~as4local =  'A'
        AND h~as4vers  =  '0000'
        AND h~tabclass IN @mr_tcls
        AND c~ps_posid IN @mr_posid
      ORDER BY h~tabname
      INTO CORRESPONDING FIELDS OF TABLE @mt_tab.

    DELETE ADJACENT DUPLICATES FROM mt_tab COMPARING tabname.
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
             f~keyflag,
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
      ENDIF.

      DATA(ls_out) = VALUE ty_out( appl_comp  = ms_tab-ps_posid
                                   devclass   = ms_tab-devclass
                                   tabname    = ls_raw-tabname
                                   tabtext    = ms_tab-tabtext
                                   position   = ls_raw-position
                                   keyflag    = ls_raw-keyflag
                                   fieldname  = ls_raw-fieldname
                                   rollname   = ls_raw-rollname
                                   domname    = ls_raw-domname
                                   datatype   = ls_raw-datatype
                                   leng       = ls_raw-leng
                                   decimals   = ls_raw-decimals
                                   checktable = ls_raw-checktable
                                   fieldtext  = ls_raw-fieldtext ).
      SPLIT ms_tab-ps_posid AT '-' INTO ls_out-module DATA(lv_rest).

      " CDS 매핑이 있으면 매핑 수만큼 줄을 나눠서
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

    mv_part = mv_part + 1.
    DATA(lv_file) = |{ mv_base }_{ mv_part WIDTH = 3 ALIGN = RIGHT PAD = '0' }.{ mv_ext }|.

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

    IF r_pc = abap_true.
      " ── PC ──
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
        MESSAGE |PC 파일 저장 실패: { iv_file }| TYPE 'E'.
      ENDIF.
      RETURN.
    ENDIF.

    " ── 서버 (AL11) ──
    TRY.
        IF p_csv = abap_true.
          OPEN DATASET iv_file FOR OUTPUT IN TEXT MODE ENCODING UTF-8 WITH BYTE-ORDER MARK.
        ELSE.
          OPEN DATASET iv_file FOR OUTPUT IN BINARY MODE.
        ENDIF.
        IF sy-subrc <> 0.
          MESSAGE |서버 파일을 열 수 없습니다 (경로·권한 확인): { iv_file }| TYPE 'E'.
        ENDIF.

        IF p_csv = abap_true.
          LOOP AT it_csv INTO DATA(lv_line).
            TRANSFER lv_line TO iv_file.
          ENDLOOP.
        ELSE.
          TRANSFER iv_xlsx TO iv_file.
        ENDIF.
        CLOSE DATASET iv_file.

      CATCH cx_sy_file_access_error INTO DATA(lx_file).
        CLOSE DATASET iv_file.
        MESSAGE |서버 파일 저장 실패: { iv_file } ({ lx_file->get_text( ) })| TYPE 'E'.
    ENDTRY.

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
  t_b1 = '조회 조건 (비우면 전체)'.
  t_b2 = 'CDS 매핑 (선택)'.
  t_b3 = '출력'.

  " 선택 텍스트 (텍스트 요소를 안 만들어도 보이게)
  %_s_tab_%_app_%-text   = '테이블'.
  %_s_mod_%_app_%-text   = '모듈 (FI, MM …)'.
  %_s_tcls_%_app_%-text  = '테이블 유형'.
  %_p_langu_%_app_%-text = '설명 언어'.
  %_s_cds_%_app_%-text   = 'CDS 이름 (DDL 소스)'.
  %_p_only_%_app_%-text  = 'CDS 에 매핑된 필드만'.
  %_r_pc_%_app_%-text    = 'PC 파일로 저장'.
  %_r_srv_%_app_%-text   = '서버 파일로 저장 (AL11)'.
  %_r_alv_%_app_%-text   = '화면(ALV) 표시'.
  %_r_cnt_%_app_%-text   = '건수만 확인'.
  %_p_file_%_app_%-text  = 'PC 파일 경로'.
  %_p_sfile_%_app_%-text = '서버 파일 경로'.
  %_p_chunk_%_app_%-text = '파일 하나당 건수'.
  %_p_xlsx_%_app_%-text  = '엑셀 (xlsx)'.
  %_p_csv_%_app_%-text   = 'CSV (빠름)'.


*----------------------------------------------------------------------*
AT SELECTION-SCREEN OUTPUT.
*----------------------------------------------------------------------*
  " 고른 출력 방식에 맞는 칸만 입력
  LOOP AT SCREEN.
    CASE screen-group1.
      WHEN 'PC'.
        screen-input = COND #( WHEN r_pc = abap_true THEN '1' ELSE '0' ).
      WHEN 'SRV'.
        screen-input = COND #( WHEN r_srv = abap_true THEN '1' ELSE '0' ).
      WHEN 'FIL'.
        screen-input = COND #( WHEN r_pc = abap_true OR r_srv = abap_true THEN '1' ELSE '0' ).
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
      default_extension = COND #( WHEN p_csv = abap_true THEN `csv` ELSE `xlsx` )
      default_file_name = |COL_조사_{ sy-datum }|
    CHANGING
      filename          = gv_f4_name
      path              = gv_f4_path
      fullpath          = gv_f4_full
    EXCEPTIONS
      OTHERS            = 1 ).
  IF sy-subrc = 0 AND gv_f4_full IS NOT INITIAL.
    p_file = gv_f4_full.
  ENDIF.


*----------------------------------------------------------------------*
AT SELECTION-SCREEN.
*----------------------------------------------------------------------*
  CHECK sscrfields-ucomm = 'ONLI' OR sscrfields-ucomm = 'SJOB'.   " 실행(F8) / 백그라운드(F9)

  IF sscrfields-ucomm = 'SJOB' AND r_pc = abap_true.
    MESSAGE '백그라운드 실행은 "서버 파일로 저장"만 됩니다.' TYPE 'E'.
  ENDIF.
  IF r_pc = abap_true AND p_file IS INITIAL.
    MESSAGE 'PC 파일 경로를 입력하세요 (F4).' TYPE 'E'.
  ENDIF.
  IF r_srv = abap_true AND p_sfile IS INITIAL.
    MESSAGE '서버 파일 경로를 입력하세요 (AL11 에서 쓸 수 있는 디렉터리).' TYPE 'E'.
  ENDIF.
  IF ( r_pc = abap_true OR r_srv = abap_true ) AND ( p_chunk < 1000 OR p_chunk > 1000000 ).
    MESSAGE '파일 하나당 건수는 1,000 ~ 1,000,000 사이로 입력하세요.' TYPE 'E'.
  ENDIF.


*----------------------------------------------------------------------*
START-OF-SELECTION.
*----------------------------------------------------------------------*
  NEW lcl_col_survey( )->run( ).
