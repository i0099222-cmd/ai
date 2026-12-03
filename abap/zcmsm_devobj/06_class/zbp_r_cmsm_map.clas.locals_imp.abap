"! 엑셀 업로드 건수 — uploadexcel 이 넣고, saver(save_modified)가 저장 뒤 '업로드 완료'를 띄울지 본다
"! 핸들러·saver 둘 다 쓰니 Local Types 맨 위에 둔다 (위에 있어야 둘 다 찾는다)
CLASS lcl_upload DEFINITION FINAL.
  PUBLIC SECTION.
    CLASS-DATA count TYPE i.
ENDCLASS.

CLASS lcl_upload IMPLEMENTATION.
ENDCLASS.


"! 매핑 BO 로컬 핸들러
"!
"! 입력 규칙
"!   구분 매핑(M): 소스 시스템·As-Is 유형·As-Is 오브젝트 필수 / 신규(N): As-Is 잠금(값 비움)
"!   구분 모듈 간 매핑(C): 같은 시스템 안에서 요청 모듈의 오브젝트(As-Is) → 대응하는 담당 모듈 오브젝트(To-Be)
"!     As-Is 처럼 소스 시스템·유형·오브젝트 필수 + 요청 모듈 필수, 요청 모듈 ≠ 담당 모듈
"!     To-Be 시스템은 잠그고 소스 시스템과 같게 채운다
"!     To-Be 는 선택 — 한 모듈이 As-Is 만 먼저 등록하고, 대응 모듈 담당자가 나중에 채운다 (To-Be 오브젝트를 적으면 유형·모듈 필수)
"!   모듈: 요청 모듈(AsisModule) = 모듈 간 매핑(C)에서만 (M·N 은 잠금, 값 비움) / 담당 모듈(SapModule) = 모든 구분
"!   To-Be 유형 T-code: UI 종류 필수, 그 외: UI 필드 전부 잠금(값 비움)
"!     Fiori  : Semantic Object-Action 필수, Fiori 앱 ID·URI 선택
"!     React  : React 앱 이름·URI 필수
"!     WebGUI : URI 선택
"!   As-Is 유형은 ZI_CMSM_AsisTypeVH, To-Be 유형은 ZI_CMSM_TobeTypeVH 에 있는 값만
"!   같은 구분·소스 시스템·As-Is·To-Be 조합은 한 번만 등록
CLASS lhc_mapping DEFINITION INHERITING FROM cl_abap_behavior_handler.

  PRIVATE SECTION.

    CONSTANTS:
      BEGIN OF gc_kind,
        mapping TYPE c LENGTH 1 VALUE 'M',
        new     TYPE c LENGTH 1 VALUE 'N',
        module  TYPE c LENGTH 1 VALUE 'C',     " 모듈 간 매핑 (같은 시스템)
      END OF gc_kind,

      BEGIN OF gc_ui,
        fiori  TYPE c LENGTH 1 VALUE 'F',
        webgui TYPE c LENGTH 1 VALUE 'W',
        react  TYPE c LENGTH 1 VALUE 'R',
      END OF gc_ui,

      gc_type_tcode TYPE c LENGTH 10 VALUE 'TCODE'.

    TYPES:
      BEGIN OF ty_missing,
        field TYPE string,
        text  TYPE string,
      END OF ty_missing,
      tt_missing TYPE STANDARD TABLE OF ty_missing WITH EMPTY KEY.

    METHODS get_global_authorizations FOR GLOBAL AUTHORIZATION
      IMPORTING REQUEST requested_authorizations FOR Mapping RESULT result.

    " 엑셀 업로드 (static action). 로직은 이 메서드 하나에
    METHODS uploadexcel FOR MODIFY
      IMPORTING keys FOR ACTION Mapping~uploadExcel.

    METHODS get_instance_features FOR INSTANCE FEATURES
      IMPORTING keys REQUEST requested_features FOR Mapping RESULT result.

    METHODS setinitialvalues FOR DETERMINE ON MODIFY
      IMPORTING keys FOR Mapping~setInitialValues.

    METHODS clearunusedfields FOR DETERMINE ON MODIFY
      IMPORTING keys FOR Mapping~clearUnusedFields.

    METHODS setmapid FOR DETERMINE ON SAVE
      IMPORTING keys FOR Mapping~setMapId.

    METHODS validatemandatory FOR VALIDATE ON SAVE
      IMPORTING keys FOR Mapping~validateMandatory.

    METHODS validateobjecttype FOR VALIDATE ON SAVE
      IMPORTING keys FOR Mapping~validateObjectType.

    METHODS validateduplicate FOR VALIDATE ON SAVE
      IMPORTING keys FOR Mapping~validateDuplicate.

ENDCLASS.


CLASS lhc_mapping IMPLEMENTATION.

  METHOD uploadexcel.

    " 엑셀 업로드 — 템플릿 '업로드' 시트 (1행 컬럼명, 2행 필드명, 3행부터 데이터)
    "   DRM 풀기 → itab 변환 → 행마다 '있으면 수정, 없으면 생성' → 에러가 하나라도 있으면 한 건도 안 올림
    "   같은 매핑 찾기 (저장된 매핑을 SELECT 해 두고 칸 단위로 비교):
    "     ① 6개 키(구분·소스 시스템·As-Is 유형·As-Is·To-Be 유형·To-Be)가 모두 같은 매핑 → 그 건의 나머지 칸 수정
    "     ② 없으면 같은 구분·같은 As-Is(소스 시스템·유형·이름)의 매핑으로 (구분이 다르면 남의 매핑 — 매핑(M)과 모듈 간 매핑(C)은 섞지 않는다)
    "        To-Be 를 적었으면 To-Be 가 빈(As-Is 만 있는) 매핑에 채움, 없으면 새 매핑 (A→X 가 있는데 A→Y 면 1:N 생성)
    "        To-Be 를 비웠는데 이 As-Is 가 이미 To-Be 까지 매핑돼 있으면 에러 (A→X 가 있는데 A 만 올림)
    "     ③ 그 밖 → 생성. 신규(As-Is 없음)는 ①로만 찾는다. 기존 매핑의 To-Be 를 바꾸는 건 화면에서
    "     ①에 맞는 행을 먼저 다 처리하고 ②·③을 한다 (행 순서와 상관없이 같은 결과)
    "   수정은 엑셀에 값이 있는 칸만 (빈 칸은 저장된 값으로 채워서 UPDATE FIELDS — 결과적으로 그대로). 구분·As-Is 는 안 바꾼다
    "   필수·코드값 등 나머지는 저장할 때 BO 검증이 막는다

    " 엑셀 한 줄 = 템플릿 칸 순서 그대로
    TYPES: BEGIN OF ty_sheet_data,
             mapkind      TYPE string,
             srcsysid     TYPE string,
             asistype     TYPE string,
             asisname     TYPE string,
             asismodule   TYPE string,
             tgtsysid     TYPE string,
             tobetype     TYPE string,
             tobename     TYPE string,
             uikind       TYPE string,
             fioriappid   TYPE string,
             semobjaction TYPE string,
             reactapp     TYPE string,
             uiuri        TYPE string,
             sapmodule    TYPE string,
             description  TYPE string,
             ownerid      TYPE string,
             objcreator   TYPE string,
             reqid        TYPE string,
           END OF ty_sheet_data.

    DATA lt_sheet  TYPE STANDARD TABLE OF ty_sheet_data WITH EMPTY KEY.
    DATA lt_create TYPE TABLE FOR CREATE zr_cmsm_map.
    DATA lt_update TYPE TABLE FOR UPDATE zr_cmsm_map.
    DATA lt_error  TYPE string_table.
    DATA lt_saved  TYPE STANDARD TABLE OF zr_cmsm_map WITH EMPTY KEY.            " 저장된 매핑
    DATA lt_used   TYPE SORTED TABLE OF zr_cmsm_map-MapUuid WITH UNIQUE KEY table_line. " 이 파일에서 수정 대상으로 쓴 건
    DATA lt_done   TYPE SORTED TABLE OF i WITH UNIQUE KEY table_line.                " 1번째에 처리한 엑셀 행
    DATA ls_target TYPE zr_cmsm_map.
    DATA ls_cand   TYPE zr_cmsm_map.
    DATA lv_mapped TYPE i.
    DATA lv_free   TYPE i.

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
      " 2) 저장된 매핑 — 수정할 건 찾기용
      SELECT MapUuid, MapKind, SrcSysId, AsisType, AsisName, AsisModule, TgtSysId, TobeType, TobeName, UiKind, FioriAppId,
             SemObjAction, ReactApp, UiUri, SapModule, Description, OwnerId, ObjCreator, ReqId
        FROM zi_cmsm_map
        INTO CORRESPONDING FIELDS OF TABLE @lt_saved.

      " 3) 3행부터 두 번 돈다 (빈 줄은 건너뜀). 코드·이름은 대문자로
      "    1번째: 6개 키가 모두 같은 저장된 매핑이 있는 행만 → 그 건 수정
      "    2번째: 나머지 행 → 같은 As-Is 한 건이면 수정, 아니면 생성
      "    정확히 맞는 행을 먼저 잡아야 행 순서와 상관없이 결과가 같다
      "    (예: 기존 A(To-Be 없음) 에 A→X, A 순서로 올려도 A 는 그 건 수정, A→X 는 생성)
      DO 2 TIMES.
        DATA(lv_pass) = sy-index.

        LOOP AT lt_sheet INTO DATA(ls_row) FROM 3.
          DATA(lv_row) = sy-tabix.
          IF ls_row IS INITIAL OR line_exists( lt_done[ table_line = lv_row ] ).
            CONTINUE.
          ENDIF.

          DATA(ls_val) = VALUE zr_cmsm_map(
                           MapKind      = to_upper( condense( ls_row-mapkind ) )
                           SrcSysId     = to_upper( condense( ls_row-srcsysid ) )
                           AsisType     = to_upper( condense( ls_row-asistype ) )
                           AsisName     = to_upper( condense( ls_row-asisname ) )
                           AsisModule   = to_upper( condense( ls_row-asismodule ) )
                           TgtSysId     = to_upper( condense( ls_row-tgtsysid ) )
                           TobeType     = to_upper( condense( ls_row-tobetype ) )
                           TobeName     = to_upper( condense( ls_row-tobename ) )
                           UiKind       = to_upper( condense( ls_row-uikind ) )
                           FioriAppId   = ls_row-fioriappid
                           SemObjAction = ls_row-semobjaction
                           ReactApp     = ls_row-reactapp
                           UiUri        = ls_row-uiuri
                           SapModule    = to_upper( condense( ls_row-sapmodule ) )
                           Description  = ls_row-description
                           OwnerId      = to_upper( condense( ls_row-ownerid ) )
                           ObjCreator   = ls_row-objcreator
                           ReqId        = to_upper( condense( ls_row-reqid ) ) ).
          " 구분을 비우면 As-Is 가 있으면 매핑, 없으면 신규로 본다 (찾을 때·만들 때 같게)
          IF ls_val-MapKind IS INITIAL.
            ls_val-MapKind = COND #( WHEN ls_val-AsisName IS INITIAL THEN gc_kind-new ELSE gc_kind-mapping ).
          ENDIF.
          " 요청 모듈은 모듈 간 매핑(C)에서만 쓴다 — 매핑·신규 행에 적혀 있어도 버린다
          IF ls_val-MapKind <> gc_kind-module.
            CLEAR ls_val-AsisModule.
          ENDIF.

          CLEAR ls_target.
          IF lv_pass = 1.
            " ① 6개 키가 모두 같은 저장된 매핑 — 없으면 2번째에서 처리
            LOOP AT lt_saved INTO DATA(ls_saved)
                 WHERE MapKind  = ls_val-MapKind  AND SrcSysId = ls_val-SrcSysId
                   AND AsisType = ls_val-AsisType AND AsisName = ls_val-AsisName
                   AND TobeType = ls_val-TobeType AND TobeName = ls_val-TobeName.
              ls_target = ls_saved.
              EXIT.
            ENDLOOP.
            IF ls_target IS INITIAL.
              CONTINUE.
            ENDIF.
            INSERT lv_row INTO TABLE lt_done.

          ELSEIF ls_val-AsisName IS NOT INITIAL.
            " ② 같은 구분·같은 As-Is(소스 시스템·유형·이름)의 매핑 (신규 매핑은 ①로만 찾는다)
            "    구분까지 같아야 한다: 매핑(M) As-Is 줄에 모듈 간 매핑(C) To-Be 가 채워지거나 그 반대가 되면 안 됨
            "    To-Be 까지 매핑된 건 / As-Is 만 있는 건(이 파일에서 아직 안 쓴)을 따로 센다
            CLEAR: lv_mapped, lv_free, ls_cand.
            LOOP AT lt_saved INTO ls_saved
                 WHERE MapKind  = ls_val-MapKind
                   AND SrcSysId = ls_val-SrcSysId
                   AND AsisType = ls_val-AsisType
                   AND AsisName = ls_val-AsisName.
              IF ls_saved-TobeName IS NOT INITIAL.
                lv_mapped += 1.
              ELSEIF NOT line_exists( lt_used[ table_line = ls_saved-MapUuid ] ).
                lv_free += 1.
                ls_cand = ls_saved.
              ENDIF.
            ENDLOOP.

            IF ls_val-TobeName IS INITIAL AND lv_mapped > 0.
              " As-Is 만 적었는데 이 As-Is 는 이미 To-Be 가 매핑돼 있다 — 어느 걸 고칠지, 새로 만들지 모른다
              APPEND |{ lv_row }행: As-Is({ ls_val-AsisName })는 이미 To-Be 가 매핑돼 있습니다 (그 매핑을 고치려면 To-Be 유형·To-Be 까지 적습니다)| TO lt_error.
              CONTINUE.
            ELSEIF lv_free = 1.
              ls_target = ls_cand.                                 " As-Is 만 있는 매핑 → 그 건 수정 (To-Be 를 적었으면 채움)
            ELSEIF lv_free > 1.
              APPEND |{ lv_row }행: 같은 As-Is({ ls_val-AsisName })로 To-Be 가 빈 매핑이 여러 건입니다 (To-Be 유형 확인)| TO lt_error.
              CONTINUE.
            ENDIF.
            " 그 밖 → 아래에서 생성 (처음 보는 As-Is, 1:N 에 새 To-Be)
          ENDIF.

          " 수정 — 엑셀에 값이 있는 칸만, 구분은 기존 그대로
          IF ls_target IS NOT INITIAL.
            IF line_exists( lt_used[ table_line = ls_target-MapUuid ] ).
              APPEND |{ lv_row }행: 위쪽 행과 같은 매핑입니다 ({ ls_val-AsisName } → { ls_val-TobeName })| TO lt_error.
              CONTINUE.
            ENDIF.
            INSERT ls_target-MapUuid INTO TABLE lt_used.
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

          " 생성 (2번째에만 온다) — 이 파일에서 같은 매핑(6개 키)을 두 번 만들면 에러
          IF line_exists( lt_create[ MapKind  = ls_val-MapKind  SrcSysId = ls_val-SrcSysId
                                     AsisType = ls_val-AsisType AsisName = ls_val-AsisName
                                     TobeType = ls_val-TobeType TobeName = ls_val-TobeName ] ).
            APPEND |{ lv_row }행: 위쪽 행과 같은 매핑입니다 ({ ls_val-AsisName } → { ls_val-TobeName })| TO lt_error.
            CONTINUE.
          ENDIF.
          APPEND CORRESPONDING #( ls_val ) TO lt_create REFERENCE INTO DATA(lr_new).
          lr_new->%cid      = |ROW{ lv_row }|.
          lr_new->%is_draft = if_abap_behv=>mk-off.
        ENDLOOP.

      ENDDO.

      IF lt_create IS INITIAL AND lt_update IS INITIAL AND lt_error IS INITIAL.
        APPEND `올릴 데이터가 없습니다 (3행부터 적습니다).` TO lt_error.
      ENDIF.
    ENDIF.

    " 에러가 있으면 한 건도 안 올린다
    IF lt_error IS NOT INITIAL.
      LOOP AT lt_error INTO DATA(lv_error).
        APPEND VALUE #( %cid = ls_key-%cid
                        %msg = new_message_with_text( severity = if_abap_behv_message=>severity-error
                                                      text     = lv_error ) ) TO reported-mapping.
      ENDLOOP.
      APPEND VALUE #( %cid = ls_key-%cid ) TO failed-mapping.
      RETURN.
    ENDIF.

    " 등록 (드래프트 없이 바로 활성 데이터). 채번·기본값·저장 검증은 BO 그대로
    "   성공 메시지는 여기서 안 띄운다: 이 시점엔 저장 검증 전이라, 검증에 걸리면 성공·실패가 같이 나온다
    "   수정 행: 나열한 칸을 다 넘긴다 (빈 칸은 위에서 저장된 값으로 채움). 구분·소스 시스템·As-Is 는 목록에 없어서 안 바뀜
    "   편집 중(초안)인 매핑이면 잠금 에러로 막힌다
    MODIFY ENTITIES OF zr_cmsm_map IN LOCAL MODE
      ENTITY Mapping
        CREATE FIELDS ( MapKind SrcSysId AsisType AsisName AsisModule TgtSysId TobeType TobeName UiKind FioriAppId SemObjAction ReactApp UiUri
                       SapModule Description OwnerId ObjCreator ReqId ) WITH lt_create
        UPDATE FIELDS ( AsisModule TgtSysId TobeType TobeName UiKind FioriAppId SemObjAction ReactApp UiUri
                        SapModule Description OwnerId ObjCreator ReqId ) WITH lt_update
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

    READ ENTITIES OF zr_cmsm_map IN LOCAL MODE
      ENTITY Mapping
        FIELDS ( MapKind TobeType UiKind ) WITH CORRESPONDING #( keys )
      RESULT DATA(lt_map)
      FAILED failed.

    LOOP AT lt_map INTO DATA(ls_map).

      " 구분이 비어 있으면 매핑으로 본다
      DATA(lv_asis)  = xsdbool( ls_map-MapKind <> gc_kind-new ).
      DATA(lv_tcode) = xsdbool( ls_map-TobeType = gc_type_tcode ).
      DATA(lv_fiori) = xsdbool( lv_tcode = abap_true AND ls_map-UiKind = gc_ui-fiori ).
      DATA(lv_react) = xsdbool( lv_tcode = abap_true AND ls_map-UiKind = gc_ui-react ).
      DATA(lv_uri)   = xsdbool( lv_tcode = abap_true AND ls_map-UiKind IS NOT INITIAL ).

      DATA(lv_asis_fc) = COND #( WHEN lv_asis = abap_true
                                 THEN if_abap_behv=>fc-f-mandatory
                                 ELSE if_abap_behv=>fc-f-read_only ).
      DATA(lv_tobe_fc) = COND #( WHEN ls_map-MapKind = gc_kind-module
                                 THEN if_abap_behv=>fc-f-unrestricted
                                 ELSE if_abap_behv=>fc-f-mandatory ).

      APPEND VALUE #(
        %tky                = ls_map-%tky
        %field-SrcSysId     = lv_asis_fc
        %field-AsisType     = lv_asis_fc
        %field-AsisName     = lv_asis_fc
        " 요청 모듈: 모듈 간 매핑만 (필수), 매핑·신규는 잠금 — 담당 모듈(SapModule)만 쓴다
        %field-AsisModule   = COND #( WHEN ls_map-MapKind = gc_kind-module
                                      THEN if_abap_behv=>fc-f-mandatory
                                      ELSE if_abap_behv=>fc-f-read_only )
        " To-Be 시스템: 모듈 간 매핑은 같은 시스템이라 잠금 (소스 시스템 값이 들어간다)
        %field-TgtSysId     = COND #( WHEN ls_map-MapKind = gc_kind-module
                                      THEN if_abap_behv=>fc-f-read_only
                                      ELSE if_abap_behv=>fc-f-unrestricted )
        " To-Be 유형·오브젝트·담당 모듈: 모듈 간 매핑은 선택 (As-Is 만 먼저 등록), 그 외 필수
        %field-TobeType     = lv_tobe_fc
        %field-TobeName     = lv_tobe_fc
        %field-SapModule    = lv_tobe_fc
        %field-UiKind       = COND #( WHEN lv_tcode = abap_true
                                      THEN if_abap_behv=>fc-f-mandatory
                                      ELSE if_abap_behv=>fc-f-read_only )
        %field-SemObjAction = COND #( WHEN lv_fiori = abap_true
                                      THEN if_abap_behv=>fc-f-mandatory
                                      ELSE if_abap_behv=>fc-f-read_only )
        %field-FioriAppId   = COND #( WHEN lv_fiori = abap_true
                                      THEN if_abap_behv=>fc-f-unrestricted
                                      ELSE if_abap_behv=>fc-f-read_only )
        %field-ReactApp     = COND #( WHEN lv_react = abap_true
                                      THEN if_abap_behv=>fc-f-mandatory
                                      ELSE if_abap_behv=>fc-f-read_only )
        %field-UiUri        = COND #( WHEN lv_react = abap_true
                                      THEN if_abap_behv=>fc-f-mandatory
                                      WHEN lv_uri = abap_true
                                      THEN if_abap_behv=>fc-f-unrestricted
                                      ELSE if_abap_behv=>fc-f-read_only )
      ) TO result.

    ENDLOOP.

  ENDMETHOD.


  METHOD setinitialvalues.

    READ ENTITIES OF zr_cmsm_map IN LOCAL MODE
      ENTITY Mapping
        FIELDS ( MapKind OwnerId ) WITH CORRESPONDING #( keys )
      RESULT DATA(lt_map).

    DELETE lt_map WHERE MapKind IS NOT INITIAL AND OwnerId IS NOT INITIAL.
    IF lt_map IS INITIAL.
      RETURN.
    ENDIF.

    DATA(lv_user) = cl_abap_context_info=>get_user_technical_name( ).

    MODIFY ENTITIES OF zr_cmsm_map IN LOCAL MODE
      ENTITY Mapping
        UPDATE FIELDS ( MapKind OwnerId )
        WITH VALUE #( FOR ls_map IN lt_map
                      ( %tky    = ls_map-%tky
                        MapKind = COND #( WHEN ls_map-MapKind IS INITIAL
                                          THEN gc_kind-mapping
                                          ELSE ls_map-MapKind )
                        OwnerId = COND #( WHEN ls_map-OwnerId IS INITIAL
                                          THEN lv_user
                                          ELSE ls_map-OwnerId ) ) ).

  ENDMETHOD.


  METHOD clearunusedfields.

    DATA lt_update TYPE TABLE FOR UPDATE zr_cmsm_map.

    READ ENTITIES OF zr_cmsm_map IN LOCAL MODE
      ENTITY Mapping
        FIELDS ( MapKind TobeType UiKind SrcSysId AsisType AsisName AsisModule TgtSysId
                 UiUri FioriAppId SemObjAction ReactApp ) WITH CORRESPONDING #( keys )
      RESULT DATA(lt_map).

    LOOP AT lt_map INTO DATA(ls_map).

      DATA(ls_new) = ls_map.

      CASE ls_map-MapKind.
        WHEN gc_kind-new.
          CLEAR: ls_new-SrcSysId, ls_new-AsisType, ls_new-AsisName, ls_new-AsisModule.
        WHEN gc_kind-module.
          ls_new-TgtSysId = ls_map-SrcSysId.     " 모듈 간 매핑은 같은 시스템
        WHEN OTHERS.
          CLEAR ls_new-AsisModule.               " 요청 모듈은 모듈 간 매핑에서만 (C → M 으로 바꾸면 비움)
      ENDCASE.

      IF ls_map-TobeType <> gc_type_tcode.
        CLEAR: ls_new-UiKind, ls_new-UiUri, ls_new-FioriAppId, ls_new-SemObjAction, ls_new-ReactApp.
      ELSE.
        CASE ls_map-UiKind.
          WHEN gc_ui-fiori.
            CLEAR ls_new-ReactApp.
          WHEN gc_ui-react.
            CLEAR: ls_new-FioriAppId, ls_new-SemObjAction.
          WHEN gc_ui-webgui.
            CLEAR: ls_new-FioriAppId, ls_new-SemObjAction, ls_new-ReactApp.
          WHEN OTHERS.
            " UI 종류를 아직 안 고름
            CLEAR: ls_new-UiUri, ls_new-FioriAppId, ls_new-SemObjAction, ls_new-ReactApp.
        ENDCASE.
      ENDIF.

      IF ls_new <> ls_map.
        APPEND CORRESPONDING #( ls_new ) TO lt_update.
      ENDIF.

    ENDLOOP.

    IF lt_update IS INITIAL.
      RETURN.
    ENDIF.

    MODIFY ENTITIES OF zr_cmsm_map IN LOCAL MODE
      ENTITY Mapping
        UPDATE FIELDS ( SrcSysId AsisType AsisName AsisModule TgtSysId UiKind UiUri FioriAppId SemObjAction ReactApp )
        WITH lt_update.

  ENDMETHOD.


  METHOD setmapid.

    DATA lt_update TYPE TABLE FOR UPDATE zr_cmsm_map.

    READ ENTITIES OF zr_cmsm_map IN LOCAL MODE
      ENTITY Mapping
        FIELDS ( MapId ) WITH CORRESPONDING #( keys )
      RESULT DATA(lt_map).

    DELETE lt_map WHERE MapId IS NOT INITIAL.

    LOOP AT lt_map INTO DATA(ls_map).

      DATA(lv_id) = zcl_cmsm_display_id=>next( zcl_cmsm_display_id=>gc_range-mapping ).

      IF lv_id IS INITIAL.
        " 저장은 막지 않는다. 번호 범위를 고친 뒤 다시 저장하면 채번된다
        APPEND VALUE #( %tky = ls_map-%tky
                        %msg = new_message_with_text(
                                 severity = if_abap_behv_message=>severity-warning
                                 text     = '등록번호를 채번하지 못했습니다. 번호 범위 ZCMSM_DOID 구간 02를 확인하세요.' ) )
               TO reported-mapping.
        CONTINUE.
      ENDIF.

      APPEND VALUE #( %tky  = ls_map-%tky
                      MapId = lv_id ) TO lt_update.

    ENDLOOP.

    IF lt_update IS INITIAL.
      RETURN.
    ENDIF.

    MODIFY ENTITIES OF zr_cmsm_map IN LOCAL MODE
      ENTITY Mapping
        UPDATE FIELDS ( MapId ) WITH lt_update.

  ENDMETHOD.


  METHOD validatemandatory.

    READ ENTITIES OF zr_cmsm_map IN LOCAL MODE
      ENTITY Mapping
        FIELDS ( MapKind TobeType TobeName SapModule SrcSysId AsisType AsisName AsisModule
                 UiKind UiUri SemObjAction ReactApp ) WITH CORRESPONDING #( keys )
      RESULT DATA(lt_map).

    LOOP AT lt_map INTO DATA(ls_map).

      " 이전 검사 메시지 지우기
      APPEND VALUE #( %tky        = ls_map-%tky
                      %state_area = 'MANDATORY' ) TO reported-mapping.

      DATA(lt_missing) = VALUE tt_missing( ).

      IF ls_map-MapKind IS INITIAL.
        APPEND VALUE #( field = `MAPKIND`   text = `구분을 선택하세요.` ) TO lt_missing.
      ENDIF.
      " To-Be: 모듈 간 매핑은 As-Is 만 먼저 등록할 수 있다 — To-Be 오브젝트를 적었을 때만 유형·담당 모듈 필수
      IF ls_map-MapKind <> gc_kind-module OR ls_map-TobeName IS NOT INITIAL.
        IF ls_map-TobeType IS INITIAL.
          APPEND VALUE #( field = `TOBETYPE`  text = `To-Be 유형을 선택하세요.` ) TO lt_missing.
        ENDIF.
        IF ls_map-TobeName IS INITIAL.
          APPEND VALUE #( field = `TOBENAME`  text = `To-Be 오브젝트를 입력하세요.` ) TO lt_missing.
        ENDIF.
        IF ls_map-SapModule IS INITIAL.
          APPEND VALUE #( field = `SAPMODULE` text = `담당 모듈을 선택하세요.` ) TO lt_missing.
        ENDIF.
      ENDIF.

      IF ls_map-MapKind <> gc_kind-new.
        IF ls_map-SrcSysId IS INITIAL.
          APPEND VALUE #( field = `SRCSYSID` text = `소스 시스템을 선택하세요.` ) TO lt_missing.
        ENDIF.
        IF ls_map-AsisType IS INITIAL.
          APPEND VALUE #( field = `ASISTYPE` text = `As-Is 유형을 선택하세요.` ) TO lt_missing.
        ENDIF.
        IF ls_map-AsisName IS INITIAL.
          APPEND VALUE #( field = `ASISNAME` text = `As-Is 오브젝트를 입력하세요.` ) TO lt_missing.
        ENDIF.
      ENDIF.

      " 모듈 간 매핑: 요청 모듈 필수, 담당 모듈과 달라야 한다
      IF ls_map-MapKind = gc_kind-module.
        IF ls_map-AsisModule IS INITIAL.
          APPEND VALUE #( field = `ASISMODULE` text = `모듈 간 매핑이면 요청 모듈을 선택하세요.` ) TO lt_missing.
        ELSEIF ls_map-SapModule IS NOT INITIAL AND ls_map-AsisModule = ls_map-SapModule.
          APPEND VALUE #( field = `ASISMODULE` text = `요청 모듈과 담당 모듈이 달라야 합니다.` ) TO lt_missing.
        ENDIF.
      ENDIF.

      IF ls_map-TobeType = gc_type_tcode.
        IF ls_map-UiKind IS INITIAL.
          APPEND VALUE #( field = `UIKIND` text = `T-code면 UI 종류를 선택하세요.` ) TO lt_missing.
        ENDIF.
        IF ls_map-UiKind = gc_ui-fiori AND ls_map-SemObjAction IS INITIAL.
          APPEND VALUE #( field = `SEMOBJACTION` text = `Fiori면 Semantic Object-Action을 입력하세요.` ) TO lt_missing.
        ENDIF.
        IF ls_map-UiKind = gc_ui-react AND ls_map-ReactApp IS INITIAL.
          APPEND VALUE #( field = `REACTAPP` text = `React면 앱 이름을 입력하세요.` ) TO lt_missing.
        ENDIF.
        IF ls_map-UiKind = gc_ui-react AND ls_map-UiUri IS INITIAL.
          APPEND VALUE #( field = `UIURI` text = `React면 URI를 입력하세요.` ) TO lt_missing.
        ENDIF.
      ENDIF.

      IF lt_missing IS INITIAL.
        CONTINUE.
      ENDIF.

      APPEND VALUE #( %tky = ls_map-%tky ) TO failed-mapping.

      LOOP AT lt_missing INTO DATA(ls_missing).
        APPEND VALUE #( %tky        = ls_map-%tky
                        %state_area = 'MANDATORY'
                        %msg        = new_message_with_text(
                                        severity = if_abap_behv_message=>severity-error
                                        text     = ls_missing-text ) )
               TO reported-mapping ASSIGNING FIELD-SYMBOL(<ls_reported>).
        " 해당 입력칸을 빨갛게
        ASSIGN COMPONENT ls_missing-field OF STRUCTURE <ls_reported>-%element TO FIELD-SYMBOL(<lv_element>).
        IF sy-subrc = 0.
          <lv_element> = if_abap_behv=>mk-on.
        ENDIF.
      ENDLOOP.

    ENDLOOP.

  ENDMETHOD.


  METHOD validateobjecttype.

    READ ENTITIES OF zr_cmsm_map IN LOCAL MODE
      ENTITY Mapping
        FIELDS ( AsisType TobeType ) WITH CORRESPONDING #( keys )
      RESULT DATA(lt_map).

    " 허용 유형은 화면 드롭다운과 같은 뷰에서 읽는다
    SELECT Value FROM zi_cmsm_asistypevh INTO TABLE @DATA(lt_asis_ok).
    SELECT Value FROM zi_cmsm_tobetypevh INTO TABLE @DATA(lt_tobe_ok).

    LOOP AT lt_map INTO DATA(ls_map).

      APPEND VALUE #( %tky        = ls_map-%tky
                      %state_area = 'OBJTYPE' ) TO reported-mapping.

      DATA(lv_failed) = abap_false.

      IF ls_map-AsisType IS NOT INITIAL AND NOT line_exists( lt_asis_ok[ value = ls_map-AsisType ] ).
        lv_failed = abap_true.
        APPEND VALUE #( %tky              = ls_map-%tky
                        %state_area       = 'OBJTYPE'
                        %element-AsisType = if_abap_behv=>mk-on
                        %msg              = new_message_with_text(
                                              severity = if_abap_behv_message=>severity-error
                                              text     = |As-Is 유형으로 { ls_map-AsisType }은(는) 쓸 수 없습니다.| ) )
               TO reported-mapping.
      ENDIF.

      IF ls_map-TobeType IS NOT INITIAL AND NOT line_exists( lt_tobe_ok[ value = ls_map-TobeType ] ).
        lv_failed = abap_true.
        APPEND VALUE #( %tky              = ls_map-%tky
                        %state_area       = 'OBJTYPE'
                        %element-TobeType = if_abap_behv=>mk-on
                        %msg              = new_message_with_text(
                                              severity = if_abap_behv_message=>severity-error
                                              text     = |To-Be 유형으로 { ls_map-TobeType }은(는) 쓸 수 없습니다. | &&
                                                         |VH·Service Binding은 각 탭에서 등록하세요.| ) )
               TO reported-mapping.
      ENDIF.

      IF lv_failed = abap_true.
        APPEND VALUE #( %tky = ls_map-%tky ) TO failed-mapping.
      ENDIF.

    ENDLOOP.

  ENDMETHOD.


  METHOD validateduplicate.

    READ ENTITIES OF zr_cmsm_map IN LOCAL MODE
      ENTITY Mapping
        FIELDS ( MapKind SrcSysId AsisType AsisName TobeType TobeName ) WITH CORRESPONDING #( keys )
      RESULT DATA(lt_map).

    IF lt_map IS INITIAL.          " FOR ALL ENTRIES 는 빈 itab 이면 테이블 전체를 읽는다
      RETURN.
    ENDIF.

    " 1) 저장된 매핑 중 같은 조합을 한 번에 읽는다
    "    mapuuid <> : 자기 자신은 뺀다 — 수정할 때 DB 에 있는 자기 자신(같은 키)과 부딪히지 않게
    SELECT mapuuid, mapid, mapkind, srcsysid, asistype, asisname, tobetype, tobename
      FROM ztcmsm00190
      FOR ALL ENTRIES IN @lt_map
      WHERE mapuuid  <> @lt_map-MapUuid
        AND mapkind  =  @lt_map-MapKind
        AND srcsysid =  @lt_map-SrcSysId
        AND asistype =  @lt_map-AsisType
        AND asisname =  @lt_map-AsisName
        AND tobetype =  @lt_map-TobeType
        AND tobename =  @lt_map-TobeName
      INTO TABLE @DATA(lt_dup).

    " 2) 한 건씩 READ TABLE
    LOOP AT lt_map INTO DATA(ls_map).

      APPEND VALUE #( %tky        = ls_map-%tky
                      %state_area = 'DUPLICATE' ) TO reported-mapping.

      " As-Is·To-Be 가 둘 다 비었으면 비교할 게 없다 (필수 검증이 잡는다)
      "   To-Be 만 빈(As-Is 만 있는) 매핑도 검사한다 — 같은 As-Is 로 To-Be 없는 매핑이 여러 건 생기지 않게
      IF ls_map-TobeName IS INITIAL AND ls_map-AsisName IS INITIAL.
        CONTINUE.
      ENDIF.

      READ TABLE lt_dup INTO DATA(ls_dup)
           WITH KEY mapkind  = ls_map-MapKind
                    srcsysid = ls_map-SrcSysId
                    asistype = ls_map-AsisType
                    asisname = ls_map-AsisName
                    tobetype = ls_map-TobeType
                    tobename = ls_map-TobeName.
      " 자기 자신이면 중복 아님 (같이 저장되는 다른 건의 조건으로 읽혀 들어온 경우)
      IF sy-subrc <> 0 OR ls_dup-mapuuid = ls_map-MapUuid.
        CONTINUE.
      ENDIF.

      APPEND VALUE #( %tky = ls_map-%tky ) TO failed-mapping.
      APPEND VALUE #( %tky              = ls_map-%tky
                      %state_area       = 'DUPLICATE'
                      " To-Be 가 비었으면 As-Is 칸에 표시
                      %element-TobeName = COND #( WHEN ls_map-TobeName IS NOT INITIAL THEN if_abap_behv=>mk-on )
                      %element-AsisName = COND #( WHEN ls_map-TobeName IS INITIAL     THEN if_abap_behv=>mk-on )
                      %msg              = new_message_with_text(
                                            severity = if_abap_behv_message=>severity-error
                                            text     = |같은 매핑이 이미 등록돼 있습니다 ({ ls_dup-mapid }).| ) )
             TO reported-mapping.

    ENDLOOP.

  ENDMETHOD.

ENDCLASS.


"! 매핑 구성요소(자식) 핸들러 — As-Is·To-Be 구성요소 중 하나는 필수
CLASS lhc_mappingcomponent DEFINITION INHERITING FROM cl_abap_behavior_handler.

  PRIVATE SECTION.

    METHODS validatecomp FOR VALIDATE ON SAVE
      IMPORTING keys FOR MappingComponent~validateComp.

ENDCLASS.

CLASS lhc_mappingcomponent IMPLEMENTATION.

  METHOD validatecomp.

    READ ENTITIES OF zr_cmsm_map IN LOCAL MODE
      ENTITY MappingComponent
        FIELDS ( MapUuid AsisComp TobeComp ) WITH CORRESPONDING #( keys )
      RESULT DATA(lt_comp).

    LOOP AT lt_comp INTO DATA(ls_comp).

      APPEND VALUE #( %tky        = ls_comp-%tky
                      %state_area = 'MANDATORY' ) TO reported-mappingcomponent.

      IF ls_comp-AsisComp IS INITIAL AND ls_comp-TobeComp IS INITIAL.
        " %path: 메시지를 부모(매핑) 화면의 구성요소 행에 붙이기 위함
        APPEND VALUE #( %tky              = ls_comp-%tky
                        %state_area       = 'MANDATORY'
                        %element-AsisComp = if_abap_behv=>mk-on
                        %element-TobeComp = if_abap_behv=>mk-on
                        %path             = VALUE #( mapping-%is_draft = ls_comp-%is_draft
                                                     mapping-MapUuid   = ls_comp-MapUuid )
                        %msg              = new_message_with_text(
                                              severity = if_abap_behv_message=>severity-error
                                              text     = 'As-Is·To-Be 구성요소 중 하나는 입력하세요.' ) )
               TO reported-mappingcomponent.
        APPEND VALUE #( %tky = ls_comp-%tky ) TO failed-mappingcomponent.
      ENDIF.

    ENDLOOP.

  ENDMETHOD.

ENDCLASS.


"! 저장 뒤 처리 — 엑셀 업로드 성공 메시지만 (BDEF: managed with additional save)
CLASS lsc_zr_cmsm_map DEFINITION INHERITING FROM cl_abap_behavior_saver.

  PROTECTED SECTION.
    METHODS save_modified REDEFINITION.

ENDCLASS.


CLASS lsc_zr_cmsm_map IMPLEMENTATION.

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
