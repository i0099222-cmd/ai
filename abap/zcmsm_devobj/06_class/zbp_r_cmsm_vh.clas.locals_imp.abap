"! 엑셀 업로드 건수 — uploadexcel 이 넣고, saver(save_modified)가 저장 뒤 '업로드 완료'를 띄울지 본다
"! 핸들러·saver 둘 다 쓰니 Local Types 맨 위에 둔다 (위에 있어야 둘 다 찾는다)
CLASS lcl_upload DEFINITION FINAL.
  PUBLIC SECTION.
    CLASS-DATA count TYPE i.
ENDCLASS.

CLASS lcl_upload IMPLEMENTATION.
ENDCLASS.


"! Value Help BO 로컬 핸들러
"!
"! - VH 이름을 넣으면 구현 방식 자동 판별 (CDS → C, Search Help → S, 못 찾으면 빈 값)
"! - 시스템에 없는 VH는 등록 불가 (저장 시 에러)
"! - 테스트 파일을 올리면 올린 사람·일시 자동, 지우면 같이 비움. 10MB까지
"! - 같은 시스템 ID에 같은 VH 이름은 한 번만 등록
"! - 데이터 소스(자식)는 유형·이름 필수
CLASS lhc_valuehelp DEFINITION INHERITING FROM cl_abap_behavior_handler.

  PRIVATE SECTION.

    TYPES ty_impl TYPE c LENGTH 1.

    CONSTANTS:
      BEGIN OF gc_impl,
        cds         TYPE ty_impl VALUE 'C',
        search_help TYPE ty_impl VALUE 'S',
      END OF gc_impl,

      " 테스트 파일 최대 크기 10MB
      gc_max_file_size TYPE i VALUE 10485760.

    METHODS get_global_authorizations FOR GLOBAL AUTHORIZATION
      IMPORTING REQUEST requested_authorizations FOR ValueHelp RESULT result.

    " 담당자(OwnerId)만 편집·삭제
    METHODS get_instance_features FOR INSTANCE FEATURES
      IMPORTING keys REQUEST requested_features FOR ValueHelp RESULT result.

    " 엑셀 업로드 (static action). 로직은 이 메서드 하나에
    METHODS uploadexcel FOR MODIFY
      IMPORTING keys FOR ACTION ValueHelp~uploadExcel.

    METHODS setinitialvalues FOR DETERMINE ON MODIFY
      IMPORTING keys FOR ValueHelp~setInitialValues.

    METHODS detectvhimpl FOR DETERMINE ON MODIFY
      IMPORTING keys FOR ValueHelp~detectVhImpl.

    METHODS settestinfo FOR DETERMINE ON MODIFY
      IMPORTING keys FOR ValueHelp~setTestInfo.

    METHODS setvhid FOR DETERMINE ON SAVE
      IMPORTING keys FOR ValueHelp~setVhId.

    METHODS validatemandatory FOR VALIDATE ON SAVE
      IMPORTING keys FOR ValueHelp~validateMandatory.

    METHODS validatevhname FOR VALIDATE ON SAVE
      IMPORTING keys FOR ValueHelp~validateVhName.

    METHODS validatetestfile FOR VALIDATE ON SAVE
      IMPORTING keys FOR ValueHelp~validateTestFile.

    "! VH 이름으로 구현 방식 찾기. 못 찾으면 빈 값
    METHODS detect_impl
      IMPORTING iv_name        TYPE string
      RETURNING VALUE(rv_impl) TYPE ty_impl.

ENDCLASS.


CLASS lhc_valuehelp IMPLEMENTATION.

  METHOD uploadexcel.

    " 엑셀 업로드 — 템플릿 '업로드' 시트 (1행 컬럼명, 2행 필드명, 3행부터 데이터)
    "   DRM 풀기 → itab 변환 → 행마다 '있으면 수정, 없으면 생성' → 에러가 하나라도 있으면 한 건도 안 올림
    "   같은 건 찾기: 시스템 ID + VH 이름 (저장된 것을 SELECT 해 두고 칸 단위로 비교. 시스템 ID 를 비우면 VH 이름만으로)
    "   수정은 엑셀에 값이 있는 칸만 (빈 칸은 저장된 값으로 채워서 UPDATE FIELDS — 결과적으로 그대로). 담당자만 수정 가능 (화면과 같은 규칙)
    "   필수·코드값 등 나머지는 저장할 때 BO 검증이 막는다

    " 엑셀 한 줄 = 템플릿 칸 순서 그대로
    TYPES: BEGIN OF ty_sheet_data,
             vhname      TYPE string,
             sysid       TYPE string,
             sapmodule   TYPE string,
             description TYPE string,
             ownerid     TYPE string,
             objcreator  TYPE string,
             reqid       TYPE string,
           END OF ty_sheet_data.

    DATA lt_sheet  TYPE STANDARD TABLE OF ty_sheet_data WITH EMPTY KEY.
    DATA lt_create TYPE TABLE FOR CREATE zr_cmsm_vh.
    DATA lt_update TYPE TABLE FOR UPDATE zr_cmsm_vh.
    DATA lt_error  TYPE string_table.
    DATA lt_saved  TYPE STANDARD TABLE OF zr_cmsm_vh WITH EMPTY KEY.   " 저장된 것
    DATA ls_target TYPE zr_cmsm_vh.
    DATA lv_hits   TYPE i.

    DATA(ls_key) = keys[ 1 ].

    " 1) DRM 풀고 엑셀 → itab (zcl_cm_common 시그니처가 다르면 이 두 문장만 고친다)
    TRY.
        DATA(lv_xlsx) = zcl_cm_common=>drm_decode( ls_key-%param-attachment ).
        zcl_cm_common=>convert_xlsx_to_itab_v2( EXPORTING iv_xstring = lv_xlsx
                                                IMPORTING et_data    = lt_sheet ).
      CATCH cx_root INTO DATA(lx_file).
        APPEND |엑셀 파일을 읽지 못했습니다: { lx_file->get_text( ) }| TO lt_error.
    ENDTRY.

    IF lt_error IS INITIAL.
      " 2) 저장된 것 — 수정할 건 찾기용
      SELECT VhUuid, SysId, VhName, SapModule, Description, OwnerId, ObjCreator, ReqId
        FROM zi_cmsm_vh
        INTO CORRESPONDING FIELDS OF TABLE @lt_saved.
      DATA(lv_user) = cl_abap_context_info=>get_user_technical_name( ).

      " 3) 3행부터 한 줄씩 (빈 줄은 건너뜀). 코드·이름은 대문자로
      LOOP AT lt_sheet INTO DATA(ls_row) FROM 3.
        DATA(lv_row) = sy-tabix.
        IF ls_row IS INITIAL.
          CONTINUE.
        ENDIF.

        DATA(ls_val) = VALUE zr_cmsm_vh(
                         VhName      = to_upper( condense( ls_row-vhname ) )
                         SysId       = to_upper( condense( ls_row-sysid ) )
                         SapModule   = to_upper( condense( ls_row-sapmodule ) )
                         Description = ls_row-description
                         OwnerId     = to_upper( condense( ls_row-ownerid ) )
                         ObjCreator  = ls_row-objcreator
                         ReqId       = to_upper( condense( ls_row-reqid ) ) ).

        " 같은 건 찾기: 시스템 ID + VH 이름 (시스템 ID 를 비우면 VH 이름만으로)
        CLEAR: ls_target, lv_hits.
        LOOP AT lt_saved INTO DATA(ls_saved) WHERE VhName = ls_val-VhName.
          IF ls_val-SysId IS INITIAL OR ls_saved-SysId = ls_val-SysId.
            lv_hits += 1.
            ls_target = ls_saved.
          ENDIF.
        ENDLOOP.

        IF lv_hits > 1.
          APPEND |{ lv_row }행: 같은 VH({ ls_val-VhName })가 여러 시스템에 있어 시스템 ID 를 적어야 합니다| TO lt_error.
          CONTINUE.
        ENDIF.

        " 수정 — 엑셀에 값이 있는 칸만. 담당자가 아니면 막는다 (업로드는 LOCAL MODE 라 화면 기능 제어를 안 타서 여기서 확인)
        IF lv_hits = 1.
          IF line_exists( lt_update[ VhUuid = ls_target-VhUuid ] ).
            APPEND |{ lv_row }행: 위쪽 행과 같은 VH입니다 ({ ls_val-VhName })| TO lt_error.
            CONTINUE.
          ENDIF.
          IF ls_target-OwnerId IS NOT INITIAL AND ls_target-OwnerId <> lv_user.
            APPEND |{ lv_row }행: 담당자({ ls_target-OwnerId })만 수정할 수 있습니다 ({ ls_val-VhName })| TO lt_error.
            CONTINUE.
          ENDIF.
          " 엑셀 빈 칸은 저장된 값으로 채운다 — UPDATE FIELDS 는 나열한 칸을 값이 비어도 다 덮어쓰기 때문
          "   (같은 순서의 같은 구조라 칸 번호로 하나씩: 엑셀 값이 있으면 엑셀 값, 없으면 저장된 값)
          DATA(ls_new) = ls_target.
          DO.
            ASSIGN COMPONENT sy-index OF STRUCTURE ls_val TO FIELD-SYMBOL(<lv_excel>).
            IF sy-subrc <> 0.
              EXIT.
            ENDIF.
            IF <lv_excel> IS NOT INITIAL.
              ASSIGN COMPONENT sy-index OF STRUCTURE ls_new TO FIELD-SYMBOL(<lv_new>).
              <lv_new> = <lv_excel>.
            ENDIF.
          ENDDO.
          APPEND CORRESPONDING #( ls_new ) TO lt_update REFERENCE INTO DATA(lr_upd).
          lr_upd->%is_draft = if_abap_behv=>mk-off.
          CONTINUE.
        ENDIF.

        " 생성 — 이 파일에서 같은 건을 두 번 만들면 에러
        IF line_exists( lt_create[ SysId = ls_val-SysId VhName = ls_val-VhName ] ).
          APPEND |{ lv_row }행: 위쪽 행과 같은 VH입니다 ({ ls_val-VhName })| TO lt_error.
          CONTINUE.
        ENDIF.
        APPEND CORRESPONDING #( ls_val ) TO lt_create REFERENCE INTO DATA(lr_new).
        lr_new->%cid      = |ROW{ lv_row }|.
        lr_new->%is_draft = if_abap_behv=>mk-off.
      ENDLOOP.

      IF lt_create IS INITIAL AND lt_update IS INITIAL AND lt_error IS INITIAL.
        APPEND `올릴 데이터가 없습니다 (3행부터 적습니다).` TO lt_error.
      ENDIF.
    ENDIF.

    " 에러가 있으면 한 건도 안 올린다
    IF lt_error IS NOT INITIAL.
      LOOP AT lt_error INTO DATA(lv_error).
        APPEND VALUE #( %cid = ls_key-%cid
                        %msg = new_message_with_text( severity = if_abap_behv_message=>severity-error
                                                      text     = lv_error ) ) TO reported-valuehelp.
      ENDLOOP.
      APPEND VALUE #( %cid = ls_key-%cid ) TO failed-valuehelp.
      RETURN.
    ENDIF.

    " 등록 (드래프트 없이 바로 활성 데이터). 채번·기본값·저장 검증은 BO 그대로
    "   성공 메시지는 여기서 안 띄운다: 이 시점엔 저장 검증 전이라, 검증에 걸리면 성공·실패가 같이 나온다
    MODIFY ENTITIES OF zr_cmsm_vh IN LOCAL MODE
      ENTITY ValueHelp
        CREATE FIELDS ( VhName SysId SapModule Description OwnerId ObjCreator ReqId ) WITH lt_create
        UPDATE FIELDS ( SapModule Description OwnerId ObjCreator ReqId ) WITH lt_update   " 빈 칸은 저장된 값으로 채웠다. 시스템 ID·VH 이름은 목록에 없어서 안 바뀜
      FAILED failed
      REPORTED reported.

    " 성공 메시지는 saver 가 저장이 끝난 뒤에 띄운다 (여기선 건수만 남김)
    IF failed IS INITIAL.
      lcl_upload=>count = lines( lt_create ) + lines( lt_update ).
    ENDIF.

  ENDMETHOD.


  METHOD get_global_authorizations.
    " strict 모드라 권한 제어 선언이 필수라서 둔 자리.
    " result를 비워두면 전부 허용된다. 권한 오브젝트/DCL 정할 때 채운다.
  ENDMETHOD.


  METHOD get_instance_features.

    " 담당자만 편집(Edit)·삭제 가능. 담당자가 비어 있으면 누구나 (예전 데이터가 잠기지 않게)
    " 편집 중인 초안은 막지 않는다 — 초안은 이미 편집을 시작한 본인 것이고, 담당자를 바꿔도 마저 저장할 수 있게
    DATA(lv_user) = cl_abap_context_info=>get_user_technical_name( ).

    READ ENTITIES OF zr_cmsm_vh IN LOCAL MODE
      ENTITY ValueHelp
        FIELDS ( OwnerId ) WITH CORRESPONDING #( keys )
      RESULT DATA(lt_vh)
      FAILED failed.

    LOOP AT lt_vh INTO DATA(ls_vh).
      DATA(lv_fc) = COND #( WHEN ls_vh-%is_draft = if_abap_behv=>mk-on
                              OR ls_vh-OwnerId IS INITIAL
                              OR ls_vh-OwnerId = lv_user
                            THEN if_abap_behv=>fc-o-enabled
                            ELSE if_abap_behv=>fc-o-disabled ).
      APPEND VALUE #( %tky         = ls_vh-%tky
                      %update      = lv_fc
                      %delete      = lv_fc
                      %action-Edit = lv_fc ) TO result.     " 화면 '편집' 버튼
    ENDLOOP.

  ENDMETHOD.


  METHOD setinitialvalues.

    READ ENTITIES OF zr_cmsm_vh IN LOCAL MODE
      ENTITY ValueHelp
        FIELDS ( OwnerId ) WITH CORRESPONDING #( keys )
      RESULT DATA(lt_vh).

    DELETE lt_vh WHERE OwnerId IS NOT INITIAL.
    IF lt_vh IS INITIAL.
      RETURN.
    ENDIF.

    DATA(lv_user) = cl_abap_context_info=>get_user_technical_name( ).

    MODIFY ENTITIES OF zr_cmsm_vh IN LOCAL MODE
      ENTITY ValueHelp
        UPDATE FIELDS ( OwnerId )
        WITH VALUE #( FOR ls_vh IN lt_vh
                      ( %tky    = ls_vh-%tky
                        OwnerId = lv_user ) ).

  ENDMETHOD.


  METHOD detectvhimpl.

    DATA lt_update TYPE TABLE FOR UPDATE zr_cmsm_vh.

    READ ENTITIES OF zr_cmsm_vh IN LOCAL MODE
      ENTITY ValueHelp
        FIELDS ( VhName VhImpl ) WITH CORRESPONDING #( keys )
      RESULT DATA(lt_vh).

    LOOP AT lt_vh INTO DATA(ls_vh).

      DATA(lv_impl) = detect_impl( CONV #( ls_vh-VhName ) ).

      IF lv_impl <> ls_vh-VhImpl.
        APPEND VALUE #( %tky   = ls_vh-%tky
                        VhImpl = lv_impl ) TO lt_update.
      ENDIF.

    ENDLOOP.

    IF lt_update IS INITIAL.
      RETURN.
    ENDIF.

    MODIFY ENTITIES OF zr_cmsm_vh IN LOCAL MODE
      ENTITY ValueHelp
        UPDATE FIELDS ( VhImpl ) WITH lt_update.

  ENDMETHOD.


  METHOD settestinfo.

    DATA lv_now TYPE timestampl.

    READ ENTITIES OF zr_cmsm_vh IN LOCAL MODE
      ENTITY ValueHelp
        FIELDS ( TestFile ) WITH CORRESPONDING #( keys )
      RESULT DATA(lt_vh).

    IF lt_vh IS INITIAL.
      RETURN.
    ENDIF.

    DATA(lv_user) = cl_abap_context_info=>get_user_technical_name( ).
    GET TIME STAMP FIELD lv_now.

    " 파일이 있으면 지금 사용자·시각, 지웠으면 비움
    MODIFY ENTITIES OF zr_cmsm_vh IN LOCAL MODE
      ENTITY ValueHelp
        UPDATE FIELDS ( TestBy TestAt )
        WITH VALUE #( FOR ls_vh IN lt_vh
                      ( %tky   = ls_vh-%tky
                        TestBy = COND #( WHEN ls_vh-TestFile IS NOT INITIAL THEN lv_user )
                        TestAt = COND #( WHEN ls_vh-TestFile IS NOT INITIAL THEN lv_now ) ) ).

  ENDMETHOD.


  METHOD setvhid.

    DATA lt_update TYPE TABLE FOR UPDATE zr_cmsm_vh.

    READ ENTITIES OF zr_cmsm_vh IN LOCAL MODE
      ENTITY ValueHelp
        FIELDS ( VhId ) WITH CORRESPONDING #( keys )
      RESULT DATA(lt_vh).

    DELETE lt_vh WHERE VhId IS NOT INITIAL.

    LOOP AT lt_vh INTO DATA(ls_vh).

      DATA(lv_id) = zcl_cmsm_display_id=>next( zcl_cmsm_display_id=>gc_range-value_help ).

      IF lv_id IS INITIAL.
        " 저장은 막지 않는다. 번호 범위를 고친 뒤 다시 저장하면 채번된다
        APPEND VALUE #( %tky = ls_vh-%tky
                        %msg = new_message_with_text(
                                 severity = if_abap_behv_message=>severity-warning
                                 text     = '등록번호를 채번하지 못했습니다. 번호 범위 ZCMSM_DOID 구간 03을 확인하세요.' ) )
               TO reported-valuehelp.
        CONTINUE.
      ENDIF.

      APPEND VALUE #( %tky = ls_vh-%tky
                      VhId = lv_id ) TO lt_update.

    ENDLOOP.

    IF lt_update IS INITIAL.
      RETURN.
    ENDIF.

    MODIFY ENTITIES OF zr_cmsm_vh IN LOCAL MODE
      ENTITY ValueHelp
        UPDATE FIELDS ( VhId ) WITH lt_update.

  ENDMETHOD.


  METHOD validatemandatory.

    READ ENTITIES OF zr_cmsm_vh IN LOCAL MODE
      ENTITY ValueHelp
        FIELDS ( VhName SapModule OwnerId ) WITH CORRESPONDING #( keys )
      RESULT DATA(lt_vh).

    LOOP AT lt_vh INTO DATA(ls_vh).

      " 이전 검사 메시지 지우기
      APPEND VALUE #( %tky        = ls_vh-%tky
                      %state_area = 'MANDATORY' ) TO reported-valuehelp.

      DATA(lv_failed) = abap_false.

      IF ls_vh-VhName IS INITIAL.
        lv_failed = abap_true.
        APPEND VALUE #( %tky            = ls_vh-%tky
                        %state_area     = 'MANDATORY'
                        %element-VhName = if_abap_behv=>mk-on
                        %msg            = new_message_with_text(
                                            severity = if_abap_behv_message=>severity-error
                                            text     = 'VH 이름을 입력하세요.' ) )
               TO reported-valuehelp.
      ENDIF.

      IF ls_vh-SapModule IS INITIAL.
        lv_failed = abap_true.
        APPEND VALUE #( %tky               = ls_vh-%tky
                        %state_area        = 'MANDATORY'
                        %element-SapModule = if_abap_behv=>mk-on
                        %msg               = new_message_with_text(
                                               severity = if_abap_behv_message=>severity-error
                                               text     = '모듈을 선택하세요.' ) )
               TO reported-valuehelp.
      ENDIF.

      IF ls_vh-OwnerId IS INITIAL.
        lv_failed = abap_true.
        APPEND VALUE #( %tky             = ls_vh-%tky
                        %state_area      = 'MANDATORY'
                        %element-OwnerId = if_abap_behv=>mk-on
                        %msg             = new_message_with_text(
                                             severity = if_abap_behv_message=>severity-error
                                             text     = '담당자를 선택하세요.' ) )
               TO reported-valuehelp.
      ENDIF.

      IF lv_failed = abap_true.
        APPEND VALUE #( %tky = ls_vh-%tky ) TO failed-valuehelp.
      ENDIF.

    ENDLOOP.

  ENDMETHOD.


  METHOD validatevhname.

    READ ENTITIES OF zr_cmsm_vh IN LOCAL MODE
      ENTITY ValueHelp
        FIELDS ( VhName SysId ) WITH CORRESPONDING #( keys )
      RESULT DATA(lt_vh).

    LOOP AT lt_vh INTO DATA(ls_vh).

      APPEND VALUE #( %tky        = ls_vh-%tky
                      %state_area = 'VHNAME' ) TO reported-valuehelp.

      IF ls_vh-VhName IS INITIAL.
        CONTINUE.
      ENDIF.

      " 저장된 다른 VH 중 같은 시스템·같은 이름
      SELECT SINGLE vhid FROM ztcmsm00200
        WHERE vhuuid <> @ls_vh-VhUuid
          AND vhname =  @ls_vh-VhName
          AND sysid  =  @ls_vh-SysId
        INTO @DATA(lv_dup_id).

      IF sy-subrc = 0.
        APPEND VALUE #( %tky = ls_vh-%tky ) TO failed-valuehelp.
        APPEND VALUE #( %tky            = ls_vh-%tky
                        %state_area     = 'VHNAME'
                        %element-VhName = if_abap_behv=>mk-on
                        %msg            = new_message_with_text(
                                            severity = if_abap_behv_message=>severity-error
                                            text     = COND string( WHEN lv_dup_id IS INITIAL
                                                                    THEN `같은 VH가 이미 등록돼 있습니다.`
                                                                    ELSE |같은 VH가 이미 등록돼 있습니다 ({ lv_dup_id }).| ) ) )
               TO reported-valuehelp.
        CONTINUE.
      ENDIF.

      " 시스템에 없는 VH는 등록 불가.
      " 구현 방식 필드가 아니라 직접 확인 → 업로드 데이터도 같은 기준, 구현 방식 필드를 빼도 그대로 동작
      IF detect_impl( CONV #( ls_vh-VhName ) ) IS INITIAL.
        APPEND VALUE #( %tky = ls_vh-%tky ) TO failed-valuehelp.
        APPEND VALUE #( %tky            = ls_vh-%tky
                        %state_area     = 'VHNAME'
                        %element-VhName = if_abap_behv=>mk-on
                        %msg            = new_message_with_text(
                                            severity = if_abap_behv_message=>severity-error
                                            text     = |{ ls_vh-VhName }은(는) 시스템에 없습니다. VH를 개발(활성화)한 뒤 등록하세요.| ) )
               TO reported-valuehelp.
      ENDIF.

    ENDLOOP.

  ENDMETHOD.


  METHOD validatetestfile.

    READ ENTITIES OF zr_cmsm_vh IN LOCAL MODE
      ENTITY ValueHelp
        FIELDS ( TestFile ) WITH CORRESPONDING #( keys )
      RESULT DATA(lt_vh).

    LOOP AT lt_vh INTO DATA(ls_vh).

      APPEND VALUE #( %tky        = ls_vh-%tky
                      %state_area = 'TESTFILE' ) TO reported-valuehelp.

      IF xstrlen( ls_vh-TestFile ) > gc_max_file_size.
        APPEND VALUE #( %tky = ls_vh-%tky ) TO failed-valuehelp.
        APPEND VALUE #( %tky              = ls_vh-%tky
                        %state_area       = 'TESTFILE'
                        %element-TestFile = if_abap_behv=>mk-on
                        %msg              = new_message_with_text(
                                              severity = if_abap_behv_message=>severity-error
                                              text     = '테스트 파일은 10MB까지 올릴 수 있습니다.' ) )
               TO reported-valuehelp.
      ENDIF.

    ENDLOOP.

  ENDMETHOD.


  METHOD detect_impl.

    DATA(lv_name) = to_upper( condense( iv_name ) ).

    IF lv_name IS INITIAL.
      RETURN.
    ENDIF.

    " CDS (데이터 정의). DDLS 이름은 30자까지
    IF strlen( lv_name ) <= 30
       AND xco_cp_abap_repository=>object->ddls->for( CONV #( lv_name ) )->exists( ) = abap_true.
      rv_impl = gc_impl-cds.
      RETURN.
    ENDIF.

    " Search Help (고객 오브젝트 디렉터리)
    SELECT SINGLE @abap_true FROM i_custabapobjdirectoryentry
      WHERE abapobject     = @lv_name
        AND abapobjecttype = 'SHLP'
      INTO @DATA(lv_found).

    IF sy-subrc = 0 AND lv_found = abap_true.
      rv_impl = gc_impl-search_help.
    ENDIF.

  ENDMETHOD.

ENDCLASS.


CLASS lhc_valuehelpsource DEFINITION INHERITING FROM cl_abap_behavior_handler.

  PRIVATE SECTION.

    METHODS validatesource FOR VALIDATE ON SAVE
      IMPORTING keys FOR ValueHelpSource~validateSource.

ENDCLASS.


CLASS lhc_valuehelpsource IMPLEMENTATION.

  METHOD validatesource.

    READ ENTITIES OF zr_cmsm_vh IN LOCAL MODE
      ENTITY ValueHelpSource
        FIELDS ( VhUuid SrcKind SrcName ) WITH CORRESPONDING #( keys )
      RESULT DATA(lt_src).

    LOOP AT lt_src INTO DATA(ls_src).

      APPEND VALUE #( %tky        = ls_src-%tky
                      %state_area = 'MANDATORY' ) TO reported-valuehelpsource.

      DATA(lv_failed) = abap_false.

      " %path: 메시지를 부모(VH) 화면의 데이터 소스 행에 붙이기 위함
      IF ls_src-SrcKind IS INITIAL.
        lv_failed = abap_true.
        APPEND VALUE #( %tky             = ls_src-%tky
                        %state_area      = 'MANDATORY'
                        %element-SrcKind = if_abap_behv=>mk-on
                        %path            = VALUE #( valuehelp-%is_draft = ls_src-%is_draft
                                                    valuehelp-VhUuid    = ls_src-VhUuid )
                        %msg             = new_message_with_text(
                                             severity = if_abap_behv_message=>severity-error
                                             text     = '데이터 소스 유형을 선택하세요.' ) )
               TO reported-valuehelpsource.
      ENDIF.

      IF ls_src-SrcName IS INITIAL.
        lv_failed = abap_true.
        APPEND VALUE #( %tky             = ls_src-%tky
                        %state_area      = 'MANDATORY'
                        %element-SrcName = if_abap_behv=>mk-on
                        %path            = VALUE #( valuehelp-%is_draft = ls_src-%is_draft
                                                    valuehelp-VhUuid    = ls_src-VhUuid )
                        %msg             = new_message_with_text(
                                             severity = if_abap_behv_message=>severity-error
                                             text     = '데이터 소스 이름을 입력하세요.' ) )
               TO reported-valuehelpsource.
      ENDIF.

      IF lv_failed = abap_true.
        APPEND VALUE #( %tky = ls_src-%tky ) TO failed-valuehelpsource.
      ENDIF.

    ENDLOOP.

  ENDMETHOD.

ENDCLASS.


"! 저장 뒤 처리 — 엑셀 업로드 성공 메시지만 (BDEF: managed with additional save)
CLASS lsc_zr_cmsm_vh DEFINITION INHERITING FROM cl_abap_behavior_saver.

  PROTECTED SECTION.
    METHODS save_modified REDEFINITION.

ENDCLASS.


CLASS lsc_zr_cmsm_vh IMPLEMENTATION.

  METHOD save_modified.

    " 엑셀 업로드가 저장까지 끝났을 때만 성공 메시지 (저장 검증에 걸리면 save_modified 까지 안 온다)
    "   lcl_upload=>count 는 uploadexcel 액션에서만 채워지니, 화면에서 만들고 저장할 땐 0 이라 안 뜬다
    IF lcl_upload=>count > 0.
      " 특정 건에 붙지 않는 메시지라 %other 로 (화면에는 성공 토스트)
      APPEND new_message_with_text( severity = if_abap_behv_message=>severity-success
                                    text     = '업로드 완료' ) TO reported-%other.
      CLEAR lcl_upload=>count.
    ENDIF.

  ENDMETHOD.

ENDCLASS.
