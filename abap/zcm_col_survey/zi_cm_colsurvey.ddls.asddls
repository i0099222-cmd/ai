@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'COL 조사 - 테이블 필드 정의'
// [Standard ABAP 패키지] DD03L 한 줄 = 한 행 (ZCM_COL_SURVEY 의 조회를 CDS 로 옮긴 것)
//   설명: 로그온 언어 → 없으면 영어. 데이터 엘리먼트 없이 만든 필드는 DD03T
//   모듈: 애플리케이션 컴포넌트의 '-' 앞 (FI-GL-GL → FI). 컴포넌트 없는 Z 테이블은 빈 값
//   .INCLUDE / .APPEND 줄은 빼고 펼쳐진 필드만
//   버전(AS4VERS)은 안 건다 — 활성(A) 줄은 항상 '0000'이고, 뷰 엔티티에서 NUMC 를 문자 리터럴과 비교하지 않으려고
//   CDS 필드 매핑(DD27S 여러 단계 추적)은 재귀라서 CDS 로 못 한다 → 프로그램(ABAP)에 남김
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

    // 패키지 → 애플리케이션 컴포넌트
    left outer join tadir as o   on  o.pgmid    = 'R3TR'
                                 and o.object   = 'TABL'
                                 and o.obj_name = f.tabname
    left outer join tdevc as p   on  p.devclass = o.devclass
    left outer join df14l as c   on  c.fctr_id  = p.component
                                 and c.as4local = 'A'
{
  key f.tabname                                                   as TableName,
  key f.fieldname                                                 as FieldName,

      // 모듈 = 컴포넌트의 '-' 앞 (2~4글자). '-' 가 없으면 컴포넌트 그대로
      case instr( c.ps_posid, '-' )
        when 3 then cast( left( c.ps_posid, 2 ) as abap.char( 24 ) )
        when 4 then cast( left( c.ps_posid, 3 ) as abap.char( 24 ) )
        when 5 then cast( left( c.ps_posid, 4 ) as abap.char( 24 ) )
        else        cast( c.ps_posid            as abap.char( 24 ) )
      end                                                         as Module,
      c.ps_posid                                                  as ApplComponent,
      o.devclass                                                  as Package,
      coalesce( ht.ddtext, hte.ddtext )                           as TableText,
      h.tabclass                                                  as TableClass,

      f.position                                                  as Position,
      f.keyflag                                                   as IsKey,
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
