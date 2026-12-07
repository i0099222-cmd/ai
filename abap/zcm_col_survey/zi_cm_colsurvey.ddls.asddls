@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'COL 조사 - 테이블 필드 정의'
// [Standard ABAP 패키지] DD03L 한 줄 = 한 행 (ZCM_COL_SURVEY 의 조회를 CDS 로 옮긴 것)
//   설명: 로그온 언어 → 없으면 영어. 데이터 엘리먼트 없이 만든 필드는 DD03T
//   $ 패키지(로컬 오브젝트) 테이블은 뺀다. TADIR 에 없는 테이블은 남긴다
//   .INCLUDE / .APPEND 줄은 빼고 펼쳐진 필드만
//   버전(AS4VERS)은 안 건다 — 활성(A) 줄은 항상 '0000'이고, 뷰 엔티티에서 NUMC 를 문자 리터럴과 비교하지 않으려고
//   CDS 필드 매핑(사용처 인덱스 + CDS 소스 분석)은 문자열 분석이라 CDS 로 못 한다 → 프로그램(ABAP)에 남김
// 클라우드 개발(ABAP Cloud)에서 쓰려면: ADT → Properties → API State → Use in Cloud Development = Released
define view entity ZI_CM_ColSurvey
  as select from dd03l as f

    inner join   dd02l as h   on  h.tabname    = f.tabname
                              and h.as4local   = 'A'

    // 테이블 설명 (로그온 언어 / 영어)
    left outer join dd02t as ht  on  ht.tabname    = f.tabname
                                 and ht.ddlanguage = $session.system_language
                                 and ht.as4local   = 'A'
    left outer join dd02t as hte on  hte.tabname    = f.tabname
                                 and hte.ddlanguage = 'E'
                                 and hte.as4local   = 'A'

    // 필드 설명 (데이터 엘리먼트: 로그온 언어 / 영어, 직접 타입 필드: DD03T)
    left outer join dd04t as dt  on  dt.rollname   = f.rollname
                                 and dt.ddlanguage = $session.system_language
                                 and dt.as4local   = 'A'
    left outer join dd04t as dte on  dte.rollname   = f.rollname
                                 and dte.ddlanguage = 'E'
                                 and dte.as4local   = 'A'
    left outer join dd03t as ft  on  ft.tabname    = f.tabname
                                 and ft.fieldname  = f.fieldname
                                 and ft.ddlanguage = $session.system_language
                                 and ft.as4local   = 'A'

    // 패키지
    left outer join tadir as o   on  o.pgmid    = 'R3TR'
                                 and o.object   = 'TABL'
                                 and o.obj_name = f.tabname
{
  key f.tabname                                                   as TableName,
  key f.fieldname                                                 as FieldName,

      o.devclass                                                  as Package,
      coalesce( ht.ddtext, hte.ddtext )                           as TableText,
      h.tabclass                                                  as TableClass,

      f.rollname                                                  as DataElement,
      f.domname                                                   as DomainName,
      f.datatype                                                  as DataType,
      f.leng                                                      as Length,
      f.decimals                                                  as Decimals,
      f.checktable                                                as CheckTable,
      coalesce( dt.ddtext, coalesce( ft.ddtext, dte.ddtext ) )    as FieldText
}
where
      f.as4local  = 'A'
  and f.fieldname not like '.%'
  and (    o.devclass is null
        or o.devclass not like '$%' )
