*&---------------------------------------------------------------------*
*& Report ZCM_COL_SURVEY
*&---------------------------------------------------------------------*
*& COL 조사 — SAP 테이블/필드 정의(DDIC) 조회 + 엑셀 다운로드 (SAP GUI, 1회성 조회용)
*&
*&  · SAP 기준 : DD03L(필드) + DD02T(테이블 설명) + DD04T/DD03T(필드 설명)
*&  · 모듈     : TADIR → TDEVC-COMPONENT → DF14L-PS_POSID 의 첫 마디 (FI-GL-GL → FI)
*&  · CDS 기준 : DDIC 기반 CDS(define view + @AbapCatalog.sqlViewName)의 SQL 뷰를
*&              DD27S 로 원천 테이블 필드까지 따라간다 (CDS 위에 CDS 가 있어도 최대 10단계)
*&              뷰 엔티티(define view entity)는 SQL 뷰가 없어 추적 못 함 → 실행 후 팝업으로 알려 줌
*&  · 읽기만 한다. 저장·등록 없음.
*&---------------------------------------------------------------------*
REPORT zcm_col_survey.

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
  PARAMETERS: r_alv  RADIOBUTTON GROUP out DEFAULT 'X' USER-COMMAND out,
              r_file RADIOBUTTON GROUP out,
              p_file TYPE localfile.
SELECTION-SCREEN END OF BLOCK b3.


*----------------------------------------------------------------------*
CLASS lcl_col_survey DEFINITION FINAL.
*----------------------------------------------------------------------*
  PUBLIC SECTION.
    METHODS run.

  PRIVATE SECTION.
    CONSTANTS: c_max_depth TYPE i VALUE 10,          " CDS → CDS → … 최대 단계
               c_xlsx_max  TYPE i VALUE 1048575.     " 엑셀 한 시트 최대 행 (헤더 1행 제외)

    TYPES:
      " DD27S 에 나온 이름이 무엇인지: T = 원천 테이블, V = DDIC 뷰(CDS SQL 뷰 포함), X = 못 따라감
      BEGIN OF ty_kind,
        name    TYPE dd27s-tabname,
        kind    TYPE c LENGTH 1,
        sqlview TYPE dd02l-tabname,
      END OF ty_kind.

    DATA: mt_out      TYPE tt_out,
          mt_map      TYPE tt_map,
          mt_vcache   TYPE SORTED TABLE OF ty_vfield WITH NON-UNIQUE KEY viewname viewfield,
          mt_vdone    TYPE SORTED TABLE OF dd02l-tabname WITH UNIQUE KEY table_line,
          mt_kind     TYPE HASHED TABLE OF ty_kind WITH UNIQUE KEY name,
          mt_skip_cds TYPE string_table.

    METHODS:
      build_cds_map,
      resolve_view
        IMPORTING iv_view         TYPE dd02l-tabname
                  iv_depth        TYPE i
        RETURNING VALUE(rt_field) TYPE tt_vfield,
      get_kind
        IMPORTING iv_name        TYPE dd27s-tabname
        RETURNING VALUE(rs_kind) TYPE ty_kind,
      select_fields,
      create_salv
        RETURNING VALUE(ro_salv) TYPE REF TO cl_salv_table,
      set_col
        IMPORTING io_cols TYPE REF TO cl_salv_columns_table
                  iv_name TYPE lvc_fname
                  iv_text TYPE string,
      save_file
        IMPORTING io_salv TYPE REF TO cl_salv_table,
      progress
        IMPORTING iv_text TYPE csequence.

ENDCLASS.


*----------------------------------------------------------------------*
CLASS lcl_col_survey IMPLEMENTATION.
*----------------------------------------------------------------------*

  METHOD run.

    IF sy-batch = abap_true AND r_file = abap_true.
      MESSAGE '백그라운드에서는 PC로 파일을 저장할 수 없습니다. 화면(ALV)으로 실행하세요.' TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
    ENDIF.

    " 1) CDS 를 넣었으면 원천 필드 ↔ CDS 필드 매핑부터
    build_cds_map( ).

    IF s_tab[] IS INITIAL AND s_mod[] IS INITIAL AND mt_map IS INITIAL.
      " CDS 만 넣었는데 하나도 못 따라감 → 조건 없이 전체 조회가 되지 않게 여기서 끝
      MESSAGE |CDS 에서 원천 테이블을 찾지 못했습니다 (뷰 엔티티는 추적 불가): {
               concat_lines_of( table = mt_skip_cds sep = `, ` ) }| TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
    ENDIF.

    " 2) 필드 정의 조회 + 출력 행 만들기
    select_fields( ).

    IF mt_out IS INITIAL.
      MESSAGE '조회된 데이터가 없습니다.' TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
    ENDIF.

    IF mt_skip_cds IS NOT INITIAL.
      MESSAGE |SQL 뷰가 없어 매핑하지 못한 CDS { lines( mt_skip_cds ) }개 (뷰 엔티티 등): {
               concat_lines_of( table = mt_skip_cds sep = `, ` ) }| TYPE 'I'.
    ENDIF.

    IF r_file = abap_true AND lines( mt_out ) > c_xlsx_max.
      MESSAGE |{ lines( mt_out ) }건 — 엑셀 한 시트 한도(1,048,575행)를 넘습니다. 조건을 나눠서 실행하세요.|
              TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
    ENDIF.

    " 3) 출력: 화면(ALV, 툴바에서 엑셀 내보내기) 또는 바로 파일 저장
    DATA(lo_salv) = create_salv( ).
    IF r_file = abap_true.
      save_file( lo_salv ).
    ELSE.
      lo_salv->display( ).
    ENDIF.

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


  METHOD select_fields.

    DATA lr_tab   TYPE RANGE OF dd02l-tabname.
    DATA lr_tcls  TYPE RANGE OF dd02l-tabclass.
    DATA lr_posid TYPE RANGE OF df14l-ps_posid.

    lr_tcls = s_tcls[].
    DATA(lv_only) = xsdbool( p_only = abap_true AND s_cds[] IS NOT INITIAL ).   " CDS 를 넣었을 때만 의미 있음

    " 테이블 조건: 입력한 테이블. 테이블·모듈 없이 CDS 만 넣었으면 CDS 가 읽는 원천 테이블만
    lr_tab = s_tab[].
    IF lr_tab IS INITIAL AND s_mod[] IS INITIAL.
      LOOP AT mt_map INTO DATA(ls_m).
        IF NOT line_exists( lr_tab[ low = ls_m-base_tab ] ).
          APPEND VALUE #( sign = 'I' option = 'EQ' low = ls_m-base_tab ) TO lr_tab.
        ENDIF.
      ENDLOOP.
    ENDIF.

    " 모듈 조건: 'MM' → 컴포넌트 'MM' 또는 'MM-*'. 패턴(M* 등)은 컴포넌트에 그대로
    LOOP AT s_mod INTO DATA(ls_mod).
      IF ls_mod-option = 'EQ'.
        APPEND ls_mod TO lr_posid.
        APPEND VALUE #( sign = ls_mod-sign option = 'CP' low = |{ ls_mod-low }-*| ) TO lr_posid.
      ELSE.
        APPEND ls_mod TO lr_posid.
      ENDIF.
    ENDLOOP.

    progress( '필드 정의 조회 중…' ).

    " 설명은 선택한 언어 → 없으면 영어. 데이터 엘리먼트 없이 만든 필드는 DD03T 설명
    SELECT FROM dd03l AS f
             INNER JOIN dd02l AS h
               ON  h~tabname  = f~tabname
               AND h~as4local = 'A'
               AND h~as4vers  = '0000'
             LEFT OUTER JOIN dd02t AS ht
               ON  ht~tabname    = f~tabname
               AND ht~ddlanguage = @p_langu
               AND ht~as4local   = 'A'
               AND ht~as4vers    = '0000'
             LEFT OUTER JOIN dd02t AS hte
               ON  hte~tabname    = f~tabname
               AND hte~ddlanguage = 'E'
               AND hte~as4local   = 'A'
               AND hte~as4vers    = '0000'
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
             LEFT OUTER JOIN tadir AS o
               ON  o~pgmid    = 'R3TR'
               AND o~object   = 'TABL'
               AND o~obj_name = f~tabname
             LEFT OUTER JOIN tdevc AS p
               ON  p~devclass = o~devclass
             LEFT OUTER JOIN df14l AS c
               ON  c~fctr_id  = p~component
               AND c~as4local = 'A'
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
             coalesce( ht~ddtext, hte~ddtext )                    AS tabtext,
             coalesce( dt~ddtext, coalesce( ft~ddtext, dte~ddtext ) ) AS fieldtext,
             o~devclass,
             c~ps_posid
      WHERE f~tabname   IN @lr_tab
        AND f~as4local  =  'A'
        AND f~as4vers   =  '0000'
        AND f~fieldname NOT LIKE '.%'          " .INCLUDE / .APPEND 줄은 빼고 펼쳐진 필드만
        AND h~tabclass  IN @lr_tcls
        AND c~ps_posid  IN @lr_posid
      ORDER BY f~tabname, f~position
      INTO TABLE @DATA(lt_raw).

    progress( |출력 데이터 만드는 중… ({ lines( lt_raw ) }건)| ).

    LOOP AT lt_raw INTO DATA(ls_raw).

      DATA(ls_out) = VALUE ty_out( appl_comp  = ls_raw-ps_posid
                                   devclass   = ls_raw-devclass
                                   tabname    = ls_raw-tabname
                                   tabtext    = ls_raw-tabtext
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
      SPLIT ls_raw-ps_posid AT '-' INTO ls_out-module DATA(lv_rest).

      " CDS 매핑이 있으면 매핑 수만큼 줄을 나눠서
      DATA(lv_found) = abap_false.
      LOOP AT mt_map INTO DATA(ls_map) WHERE base_tab   = ls_raw-tabname
                                         AND base_field = ls_raw-fieldname.
        ls_out-cds_name  = ls_map-cds_name.
        ls_out-cds_field = ls_map-cds_field.
        APPEND ls_out TO mt_out.
        lv_found = abap_true.
      ENDLOOP.

      IF lv_found = abap_false AND lv_only = abap_false.
        APPEND ls_out TO mt_out.
      ENDIF.

    ENDLOOP.

  ENDMETHOD.


  METHOD create_salv.

    TRY.
        cl_salv_table=>factory( IMPORTING r_salv_table = ro_salv
                                CHANGING  t_table      = mt_out ).
      CATCH cx_salv_msg INTO DATA(lx_salv).
        MESSAGE lx_salv TYPE 'E'.
    ENDTRY.

    DATA(lo_cols) = ro_salv->get_columns( ).
    lo_cols->set_optimize( abap_true ).

    " 칸 제목 (엑셀 헤더도 이 제목으로 나간다)
    set_col( io_cols = lo_cols iv_name = 'MODULE'     iv_text = `모듈` ).
    set_col( io_cols = lo_cols iv_name = 'APPL_COMP'  iv_text = `애플리케이션 컴포넌트` ).
    set_col( io_cols = lo_cols iv_name = 'DEVCLASS'   iv_text = `패키지` ).
    set_col( io_cols = lo_cols iv_name = 'TABNAME'    iv_text = `테이블` ).
    set_col( io_cols = lo_cols iv_name = 'TABTEXT'    iv_text = `테이블 설명` ).
    set_col( io_cols = lo_cols iv_name = 'POSITION'   iv_text = `순번` ).
    set_col( io_cols = lo_cols iv_name = 'KEYFLAG'    iv_text = `키` ).
    set_col( io_cols = lo_cols iv_name = 'FIELDNAME'  iv_text = `필드` ).
    set_col( io_cols = lo_cols iv_name = 'ROLLNAME'   iv_text = `데이터 엘리먼트` ).
    set_col( io_cols = lo_cols iv_name = 'DOMNAME'    iv_text = `도메인` ).
    set_col( io_cols = lo_cols iv_name = 'DATATYPE'   iv_text = `데이터 타입` ).
    set_col( io_cols = lo_cols iv_name = 'LENG'       iv_text = `길이` ).
    set_col( io_cols = lo_cols iv_name = 'DECIMALS'   iv_text = `소수점` ).
    set_col( io_cols = lo_cols iv_name = 'CHECKTABLE' iv_text = `체크 테이블` ).
    set_col( io_cols = lo_cols iv_name = 'FIELDTEXT'  iv_text = `필드 설명` ).
    set_col( io_cols = lo_cols iv_name = 'CDS_NAME'   iv_text = `CDS` ).
    set_col( io_cols = lo_cols iv_name = 'CDS_FIELD'  iv_text = `CDS 필드` ).

    ro_salv->get_functions( )->set_all( ).                       " 툴바 전부 (엑셀 내보내기 포함)
    ro_salv->get_display_settings( )->set_striped_pattern( abap_true ).
    ro_salv->get_display_settings( )->set_list_header( CONV #( |COL 조사 — { lines( mt_out ) }건| ) ).

    " 레이아웃 저장 허용 (칸 숨김·순서 바꾼 걸 저장해 두고 쓰기)
    DATA(lo_layout) = ro_salv->get_layout( ).
    lo_layout->set_key( VALUE #( report = sy-repid ) ).
    lo_layout->set_save_restriction( if_salv_c_layout=>restrict_none ).
    lo_layout->set_default( abap_true ).

  ENDMETHOD.


  METHOD set_col.

    TRY.
        DATA(lo_col) = io_cols->get_column( iv_name ).
        lo_col->set_short_text( CONV #( iv_text ) ).
        lo_col->set_medium_text( CONV #( iv_text ) ).
        lo_col->set_long_text( CONV #( iv_text ) ).
      CATCH cx_salv_not_found.
    ENDTRY.

  ENDMETHOD.


  METHOD save_file.

    progress( |엑셀 파일 만드는 중… ({ lines( mt_out ) }건)| ).

    " ALV 와 같은 칸·제목으로 xlsx 생성
    DATA(lv_xlsx) = io_salv->to_xml( xml_type = if_salv_bs_xml=>c_type_xlsx ).
    DATA(lt_bin)  = cl_bcs_convert=>xstring_to_solix( lv_xlsx ).

    cl_gui_frontend_services=>gui_download(
      EXPORTING
        bin_filesize = xstrlen( lv_xlsx )
        filename     = CONV string( p_file )
        filetype     = 'BIN'
      CHANGING
        data_tab     = lt_bin
      EXCEPTIONS
        OTHERS       = 1 ).
    IF sy-subrc <> 0.
      MESSAGE |파일 저장 실패: { p_file }| TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
    ENDIF.

    MESSAGE |{ lines( mt_out ) }건 저장: { p_file }| TYPE 'S'.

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
  t_b1 = '조회 조건'.
  t_b2 = 'CDS 매핑 (선택)'.
  t_b3 = '출력'.

  " 선택 텍스트 (텍스트 요소를 안 만들어도 보이게)
  %_s_tab_%_app_%-text   = '테이블'.
  %_s_mod_%_app_%-text   = '모듈 (FI, MM …)'.
  %_s_tcls_%_app_%-text  = '테이블 유형'.
  %_p_langu_%_app_%-text = '설명 언어'.
  %_s_cds_%_app_%-text   = 'CDS 이름 (DDL 소스)'.
  %_p_only_%_app_%-text  = 'CDS 에 매핑된 필드만'.
  %_r_alv_%_app_%-text   = '화면(ALV) 표시'.
  %_r_file_%_app_%-text  = '바로 엑셀 저장'.
  %_p_file_%_app_%-text  = '파일 경로'.


*----------------------------------------------------------------------*
AT SELECTION-SCREEN OUTPUT.
*----------------------------------------------------------------------*
  " 파일 경로는 '바로 엑셀 저장'일 때만 입력
  LOOP AT SCREEN.
    IF screen-name = 'P_FILE'.
      screen-input = COND #( WHEN r_file = abap_true THEN '1' ELSE '0' ).
      MODIFY SCREEN.
    ENDIF.
  ENDLOOP.


*----------------------------------------------------------------------*
AT SELECTION-SCREEN ON VALUE-REQUEST FOR p_file.
*----------------------------------------------------------------------*
  CLEAR: gv_f4_name, gv_f4_path, gv_f4_full.
  cl_gui_frontend_services=>file_save_dialog(
    EXPORTING
      default_extension = 'xlsx'
      default_file_name = |COL_조사_{ sy-datum }.xlsx|
      file_filter       = 'Excel (*.xlsx)|*.xlsx'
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
  CHECK sscrfields-ucomm = 'ONLI'.                   " 실행(F8)할 때만 검사

  IF s_tab[] IS INITIAL AND s_mod[] IS INITIAL AND s_cds[] IS INITIAL.
    MESSAGE '테이블, 모듈, CDS 중 하나 이상 입력하세요.' TYPE 'E'.
  ENDIF.
  IF r_file = abap_true AND p_file IS INITIAL.
    MESSAGE '저장할 파일 경로를 입력하세요 (F4).' TYPE 'E'.
  ENDIF.


*----------------------------------------------------------------------*
START-OF-SELECTION.
*----------------------------------------------------------------------*
  NEW lcl_col_survey( )->run( ).
