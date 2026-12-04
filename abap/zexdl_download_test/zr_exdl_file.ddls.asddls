@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: '엑셀 다운로드 테스트 - 저장된 엑셀 파일'
// 2번: @Semantics.largeObject 만으로 Content 가 OData V4 스트림 속성이 된다
//      → GET …/ExcelFile(FileUuid=…)/Content 로 바이너리 그대로 (액션 필요 없음)
// 실제 테이블로 바꿀 땐 'select from' 과 왼쪽 필드 이름만 고친다 (오른쪽 alias 는 그대로)
// 테스트라 권한 체크 없음. 실제로 쓸 땐 DCL 로 받을 수 있는 사람을 제한
define root view entity ZR_EXDL_File
  as select from ztexdl_file
{
  key fileuuid  as FileUuid,
      filename  as FileName,
      @Semantics.mimeType: true
      mimetype  as MimeType,
      @Semantics.largeObject: { mimeType: 'MimeType',
                                fileName: 'FileName',
                                contentDispositionPreference: #ATTACHMENT }
      content   as Content,
      filesize  as FileSize,
      createdby as CreatedBy,
      createdat as CreatedAt
}
