@EndUserText.label: '엑셀 다운로드 테스트 - 입력'
// 2번·3번 액션 공통 입력. 행 수를 바꿔가며 용량별로 비교 (0 이하 = 1,000행, 최대 200,000행)
define abstract entity ZA_EXDL_Param
{
  @EndUserText.label: '행 수'
  RowCount : abap.int4;
}
