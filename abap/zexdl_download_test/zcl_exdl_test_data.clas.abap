"! 엑셀 다운로드 테스트 · 테스트 데이터 (ADT에서 F9로 실행)
"!
"! '이미 DB 에 엑셀이 있다'를 만들어 두는 용도. 실제 테이블로 테스트하면 필요 없다.
"! - 행 수별 엑셀 4개 (100 / 1,000 / 10,000 / 100,000행) → 용량별 비교
"! - 다시 실행하면 전부 지우고 새로 넣는다
"! - 파일명은 일부러 한글 — 2번에서 Content-Disposition 헤더로 나갈 때 깨지는지 확인용
CLASS zcl_exdl_test_data DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    INTERFACES if_oo_adt_classrun.

  PRIVATE SECTION.

    CONSTANTS gc_mime_xlsx TYPE string VALUE 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'.

    TYPES tt_rows TYPE STANDARD TABLE OF i WITH EMPTY KEY.

    "! 테스트 엑셀: 1행 헤더 + iv_rows 행 (한글 포함). zcl_cm_excel_drm=>convert_itab_to_excel 과 같은 XCO 방식
    METHODS build_xlsx
      IMPORTING iv_rows        TYPE i
      RETURNING VALUE(rv_xlsx) TYPE xstring.

    "! raw16 → OData Edm.Guid 형식 (xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx)
    METHODS guid_text
      IMPORTING iv_uuid        TYPE sysuuid_x16
      RETURNING VALUE(rv_text) TYPE string.

ENDCLASS.


CLASS zcl_exdl_test_data IMPLEMENTATION.

  METHOD if_oo_adt_classrun~main.
    DATA lt_file TYPE STANDARD TABLE OF ztexdl_file WITH EMPTY KEY.
    DATA lv_now  TYPE timestampl.

    GET TIME STAMP FIELD lv_now.
    DATA(lv_user) = cl_abap_context_info=>get_user_technical_name( ).

    DATA(lt_row_counts) = VALUE tt_rows( ( 100 ) ( 1000 ) ( 10000 ) ( 100000 ) ).

    TRY.
        LOOP AT lt_row_counts INTO DATA(lv_rows).
          DATA(lv_xlsx) = build_xlsx( lv_rows ).
          APPEND VALUE #( fileuuid  = cl_system_uuid=>create_uuid_x16_static( )
                          filename  = |엑셀다운로드_테스트_{ lv_rows }행.xlsx|
                          mimetype  = gc_mime_xlsx
                          content   = lv_xlsx
                          filesize  = xstrlen( lv_xlsx )
                          createdby = lv_user
                          createdat = lv_now ) TO lt_file.
        ENDLOOP.
      CATCH cx_root INTO DATA(lx).
        out->write( |테스트 파일 생성 실패: { lx->get_text( ) }| ).
        RETURN.
    ENDTRY.

    DELETE FROM ztexdl_file.
    INSERT ztexdl_file FROM TABLE @lt_file.
    COMMIT WORK.

    out->write( |{ lines( lt_file ) }건 저장. GET URL 은 서비스 루트 뒤에 붙인다| ).
    LOOP AT lt_file INTO DATA(ls_file).
      out->write( |{ ls_file-filename }  { ls_file-filesize } byte  →  ExcelFile(FileUuid={ guid_text( ls_file-fileuuid ) })/Content| ).
    ENDLOOP.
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


  METHOD guid_text.
    DATA(lv_hex) = to_lower( CONV string( iv_uuid ) ).
    rv_text = |{ substring( val = lv_hex off = 0  len = 8 ) }-{ substring( val = lv_hex off = 8  len = 4 ) }-| &&
              |{ substring( val = lv_hex off = 12 len = 4 ) }-{ substring( val = lv_hex off = 16 len = 4 ) }-| &&
              |{ substring( val = lv_hex off = 20 len = 12 ) }|.
  ENDMETHOD.

ENDCLASS.
