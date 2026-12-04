"! 엑셀 다운로드 방식 테스트 BO 로컬 핸들러
"!
"!   downloadFile (3번): 저장된 엑셀을 읽어 응답에 바이너리 그대로
"!   (2번은 CDS 스트림 GET 이라 핸들러에 코드 없음)
CLASS lhc_excelfile DEFINITION INHERITING FROM cl_abap_behavior_handler.

  PRIVATE SECTION.

    METHODS get_global_authorizations FOR GLOBAL AUTHORIZATION
      IMPORTING REQUEST requested_authorizations FOR ExcelFile RESULT result.

    " 3번
    METHODS downloadfile FOR MODIFY
      IMPORTING keys FOR ACTION ExcelFile~downloadFile RESULT result.

ENDCLASS.


CLASS lhc_excelfile IMPLEMENTATION.

  METHOD get_global_authorizations.
    " strict 모드라 권한 제어 선언이 필수라서 둔 자리.
    " result를 비워두면 전부 허용된다 (테스트용).
  ENDMETHOD.


  METHOD downloadfile.
    READ ENTITIES OF zr_exdl_file IN LOCAL MODE
      ENTITY ExcelFile
        FIELDS ( FileName MimeType Content ) WITH CORRESPONDING #( keys )
      RESULT DATA(lt_file)
      FAILED DATA(ls_failed).

    " 저장된 바이너리를 그대로 — JSON 안에 base64url 문자열로 나간다 (파일보다 약 33% 커짐)
    result = VALUE #( FOR ls_file IN lt_file
                      ( %tky   = ls_file-%tky
                        %param = VALUE #( FileName    = ls_file-FileName
                                          MimeType    = ls_file-MimeType
                                          FileSize    = xstrlen( ls_file-Content )
                                          FileContent = ls_file-Content ) ) ).

    " 없는 키
    LOOP AT ls_failed-excelfile INTO DATA(ls_miss).
      APPEND VALUE #( %tky = ls_miss-%tky ) TO failed-excelfile.
      APPEND VALUE #( %tky = ls_miss-%tky
                      %msg = new_message_with_text( text = '파일이 없습니다' ) ) TO reported-excelfile.
    ENDLOOP.
  ENDMETHOD.

ENDCLASS.
