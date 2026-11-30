@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: '고객 함수 모듈'
@Search.searchable: true
// [Standard ABAP 패키지 · Cloud 개발용 릴리즈(C1)] Z·Y 함수 모듈 목록
//   함수 모듈은 TADIR 에 개별로 없다 (함수 그룹 R3TR FUGR 만) → 표준 테이블 TFDIR(함수 모듈) + ENLFDIR(함수 그룹)
//   쓰는 곳: 기술부채 '개발 오브젝트' 값 도움말의 '함수 모듈' 목록, 저장할 때 FM·RFC 존재 확인(validateDevObj)
//   유형: 원격 호출 가능(TFDIR-FMODE = 'R')이면 RFC, 아니면 FM (오브젝트 유형 도메인 값과 같게)
// 릴리즈: ADT → Properties → API State → Use in Cloud Development = Released
// 기술부채로 등록: 개발 오브젝트 ZI_CMSM_FUNCMOD, 부채 구분 TAB(미릴리즈 테이블 조회), Debt Level C, 래핑 여부 W
define view entity ZI_CMSM_FuncMod
  as select from tfdir   as Fm
    inner join   enlfdir as Grp on Grp.funcname = Fm.funcname
{
      @Search.defaultSearchElement: true
      @Search.fuzzinessThreshold: 0.8
      @EndUserText.label: '함수 모듈'
  key Fm.funcname as FuncName,
      @Search.defaultSearchElement: true
      @EndUserText.label: '함수 그룹'
      Grp.area    as FuncGroup,
      @EndUserText.label: '오브젝트 유형'
      cast( case Fm.fmode
              when 'R' then 'RFC'
              else 'FM'
            end as abap.char( 10 ) ) as ObjType
}
where
     Fm.funcname like 'Z%'
  or Fm.funcname like 'Y%'
