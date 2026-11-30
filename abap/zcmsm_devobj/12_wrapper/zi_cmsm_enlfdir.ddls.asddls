@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: '함수 모듈 → 함수 그룹 (ENLFDIR 래퍼)'
// [Standard ABAP 패키지 · Cloud 개발용 릴리즈(C1)] 표준 테이블 ENLFDIR 을 그대로 감싼 얇은 래퍼 (필터·로직 없음)
//   조합·필터는 ABAP Cloud 쪽 ZI_CMSM_FuncModVH 에서 한다
// 릴리즈: ADT → Properties → API State → Use in Cloud Development = Released
// 기술부채로 등록: 개발 오브젝트 ZI_CMSM_ENLFDIR, 부채 구분 TAB(미릴리즈 테이블 조회), Debt Level C, 래핑 여부 W
define view entity ZI_CMSM_Enlfdir
  as select from enlfdir
{
      @EndUserText.label: '함수 모듈'
  key funcname as FuncName,
      @EndUserText.label: '함수 그룹'
      area     as FuncGroup
}
