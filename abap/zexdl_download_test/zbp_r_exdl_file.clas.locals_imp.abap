"! 엑셀 다운로드 방식 테스트 BO 로컬 핸들러
"!
"!   prepareExcel (2번): 엑셀 생성 → 임시 테이블 저장(EML) → 키 반환
"!   exportExcel  (3번): 엑셀 생성 → 응답에 바이너리 그대로 (저장 안 함)
"!
"! 두 액션이 같은 엑셀을 만들도록 생성은 build_xlsx 한 곳에서.
"! 서버 생성 시간(BuildMs)을 같이 돌려줘서, 웹에서 잰 전체 시간과 빼보면 순수 전송 시간이 나온다.
CLASS lhc_excelfile DEFINITION INHERITING FROM cl_abap_behavior_handler.

  PRIVATE SECTION.

    CONSTANTS:
      gc_mime_xlsx     TYPE string VALUE 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      gc_default_rows  TYPE i VALUE 1000,
      gc_max_rows      TYPE i VALUE 200000.

    METHODS get_global_authorizations FOR GLOBAL AUTHORIZATION
      IMPORTING REQUEST requested_authorizations FOR ExcelFile RESULT result.

    " 2번
    METHODS prepareexcel FOR MODIFY
      IMPORTING keys FOR ACTION ExcelFile~prepareExcel RESULT result.

    " 3번
    METHODS exportexcel FOR MODIFY
      IMPORTING keys FOR ACTION ExcelFile~exportExcel RESULT result.

    "! 0 이하 → 기본 1,000행 / 최대 200,000행
    METHODS row_count
      IMPORTING iv_rows        TYPE i
      RETURNING VALUE(rv_rows) TYPE i.

    "! 한글 파일명 — 2번은 Content-Disposition 헤더로 나가서 깨지는지 확인용
    METHODS file_name
      IMPORTING iv_rows        TYPE i
      RETURNING VALUE(rv_name) TYPE string.

    "! 테스트 엑셀: 1행 헤더 + iv_rows 행 (한글 포함). 기존 zcl_cm_excel_drm=>convert_itab_to_excel 과 같은 XCO 방식
    METHODS build_xlsx
      IMPORTING iv_rows        TYPE i
      RETURNING VALUE(rv_xlsx) TYPE xstring.

    "! iv_start 부터 지금까지 ms
    METHODS elapsed_ms
      IMPORTING iv_start     TYPE utclong
      RETURNING VALUE(rv_ms) TYPE i.

ENDCLASS.


CLASS lhc_excelfile IMPLEMENTATION.

  METHOD get_global_authorizations.
    " strict 모드라 권한 제어 선언이 필수라서 둔 자리.
    " result를 비워두면 전부 허용된다 (테스트용).
  ENDMETHOD.


  METHOD prepareexcel.
    DATA(ls_key)  = keys[ 1 ].
    DATA(lv_rows) = row_count( ls_key-%param-RowCount ).
    DATA(lv_name) = file_name( lv_rows ).

    TRY.
        DATA(lv_start)    = utclong_current( ).
        DATA(lv_xlsx)     = build_xlsx( lv_rows ).
        DATA(lv_build_ms) = elapsed_ms( lv_start ).
      CATCH cx_root INTO DATA(lx_build).
        APPEND VALUE #( %cid = ls_key-%cid ) TO failed-excelfile.
        APPEND VALUE #( %cid = ls_key-%cid
                        %msg = new_message_with_text( text = |엑셀 생성 실패: { lx_build->get_text( ) }| ) )
               TO reported-excelfile.
        RETURN.
    ENDTRY.

    " 임시 테이블에 저장 — strict 모드라 핸들러에서 INSERT 를 직접 못 쓴다 (덤프).
    " EML 로 만들면 프레임워크가 save 단계에서 DB 에 넣는다 → 응답이 나갈 땐 이미 커밋된 상태라 바로 GET 가능
    MODIFY ENTITIES OF zr_exdl_file IN LOCAL MODE
      ENTITY ExcelFile
        CREATE FIELDS ( FileName MimeType Content FileSize )
        WITH VALUE #( ( %cid     = 'NEW'
                        FileName = lv_name
                        MimeType = gc_mime_xlsx
                        Content  = lv_xlsx
                        FileSize = xstrlen( lv_xlsx ) ) )
      MAPPED DATA(ls_mapped)
      FAILED DATA(ls_failed).

    IF ls_failed IS NOT INITIAL OR ls_mapped-excelfile IS INITIAL.
      APPEND VALUE #( %cid = ls_key-%cid ) TO failed-excelfile.
      APPEND VALUE #( %cid = ls_key-%cid
                      %msg = new_message_with_text( text = '임시 파일을 저장하지 못했습니다' ) )
             TO reported-excelfile.
      RETURN.
    ENDIF.

    result = VALUE #( ( %cid   = ls_key-%cid
                        %param = VALUE #( FileUuid = ls_mapped-excelfile[ 1 ]-FileUuid
                                          FileName = lv_name
                                          FileSize = xstrlen( lv_xlsx )
                                          BuildMs  = lv_build_ms ) ) ).
  ENDMETHOD.


  METHOD exportexcel.
    DATA(ls_key)  = keys[ 1 ].
    DATA(lv_rows) = row_count( ls_key-%param-RowCount ).

    TRY.
        DATA(lv_start)    = utclong_current( ).
        DATA(lv_xlsx)     = build_xlsx( lv_rows ).
        DATA(lv_build_ms) = elapsed_ms( lv_start ).
      CATCH cx_root INTO DATA(lx_build).
        APPEND VALUE #( %cid = ls_key-%cid ) TO failed-excelfile.
        APPEND VALUE #( %cid = ls_key-%cid
                        %msg = new_message_with_text( text = |엑셀 생성 실패: { lx_build->get_text( ) }| ) )
               TO reported-excelfile.
        RETURN.
    ENDTRY.

    " 저장 없이 응답에 그대로 — JSON 안에 base64url 문자열로 나간다 (파일보다 약 33% 커짐)
    result = VALUE #( ( %cid   = ls_key-%cid
                        %param = VALUE #( FileName    = file_name( lv_rows )
                                          MimeType    = gc_mime_xlsx
                                          FileSize    = xstrlen( lv_xlsx )
                                          BuildMs     = lv_build_ms
                                          FileContent = lv_xlsx ) ) ).
  ENDMETHOD.


  METHOD row_count.
    rv_rows = COND #( WHEN iv_rows <= 0          THEN gc_default_rows
                      WHEN iv_rows >  gc_max_rows THEN gc_max_rows
                      ELSE iv_rows ).
  ENDMETHOD.


  METHOD file_name.
    rv_name = |엑셀다운로드_테스트_{ iv_rows }행.xlsx|.
  ENDMETHOD.


  METHOD build_xlsx.
    TYPES: BEGIN OF ty_row,
             seq    TYPE string,
             item   TYPE string,
             qty    TYPE string,
             amount TYPE string,
             memo   TYPE string,
           END OF ty_row.
    DATA lt_rows TYPE STANDARD TABLE OF ty_row WITH EMPTY KEY.

    " 1행 헤더 + 데이터 (한글 포함 — 깨짐 확인용)
    lt_rows = VALUE #( ( seq = `번호` item = `품목` qty = `수량` amount = `금액` memo = `비고` ) ).
    DO iv_rows TIMES.
      APPEND VALUE #( seq    = |{ sy-index }|
                      item   = |테스트 품목 { sy-index }|
                      qty    = |{ sy-index MOD 100 }|
                      amount = |{ sy-index * 1000 }|
                      memo   = `다운로드 방식 비교용 테스트 데이터` ) TO lt_rows.
    ENDDO.

    DATA(lo_write) = xco_cp_xlsx=>document->empty( )->write_access( ).
    DATA(lo_sheet) = lo_write->get_workbook( )->worksheet->at_position( 1 ).

    DATA(lo_pattern) = xco_cp_xlsx_selection=>pattern_builder->simple_from_to(
                         )->from_column( xco_cp_xlsx=>coordinate->for_alphabetic_value( 'A' )
                         )->from_row( xco_cp_xlsx=>coordinate->for_numeric_value( 1 )
                         )->get_pattern( ).

    lo_sheet->select( lo_pattern
      )->row_stream(
      )->operation->write_from( REF #( lt_rows )
      )->execute( ).

    rv_xlsx = lo_write->get_file_content( ).
  ENDMETHOD.


  METHOD elapsed_ms.
    rv_ms = CONV i( utclong_diff( high = utclong_current( ) low = iv_start ) * 1000 ).
  ENDMETHOD.

ENDCLASS.
