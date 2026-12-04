@EndUserText.label: '엑셀 다운로드 테스트 - 3번 결과 (바이너리)'
// exportExcel 응답. OData V4 JSON 이라 FileContent(Edm.Binary)는 base64url 문자열로 나간다
// → 웹에서 '-'→'+', '_'→'/' 로 바꾼 뒤 디코딩. xlsx(zip)라 정상이면 'UEsDB' 로 시작
define abstract entity ZA_EXDL_FileBin
{
  FileName    : abap.char(128);
  MimeType    : abap.char(128);
  FileSize    : abap.int4;
  @EndUserText.label: '서버 엑셀 생성 시간(ms)'
  BuildMs     : abap.int4;
  FileContent : abap.rawstring( 0 );
}
