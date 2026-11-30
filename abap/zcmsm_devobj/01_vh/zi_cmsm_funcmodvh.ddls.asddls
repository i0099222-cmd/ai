@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: '함수 모듈 VH'
@Search.searchable: true
// [ABAP Cloud — 앱 패키지] 고객(Z·Y) 함수 모듈 목록. 함수 모듈은 TADIR 에 개별로 없어서(함수 그룹 R3TR FUGR 만)
//   릴리즈한 얇은 래퍼 두 개를 여기서 조합한다: ZI_CMSM_Tfdir(함수 모듈) ⋈ ZI_CMSM_Enlfdir(함수 그룹)
//   유형: 원격 호출 가능(FuncMode = 'R')이면 RFC, 아니면 FM (오브젝트 유형 도메인 값과 같게)
//   쓰는 곳: 기술부채 '개발 오브젝트' 값 도움말의 '함수 모듈' 목록, 저장할 때 FM·RFC 존재 확인(obj_exists)
define view entity ZI_CMSM_FuncModVH
  as select from ZI_CMSM_Tfdir   as Fm
    inner join   ZI_CMSM_Enlfdir as Grp on Grp.FuncName = Fm.FuncName
{
      @Search.defaultSearchElement: true
      @Search.fuzzinessThreshold: 0.8
      @EndUserText.label: '함수 모듈'
  key Fm.FuncName,
      @Search.defaultSearchElement: true
      @EndUserText.label: '함수 그룹'
      Grp.FuncGroup,
      @EndUserText.label: '오브젝트 유형'
      cast( case Fm.FuncMode
              when 'R' then 'RFC'
              else 'FM'
            end as abap.char( 10 ) ) as ObjType
}
where
     Fm.FuncName like 'Z%'
  or Fm.FuncName like 'Y%'
