@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: '엑셀 다운로드 테스트 - 임시 파일'
// 2번: Content 가 OData V4 스트림 속성이 된다 → GET …/ExcelFile(FileUuid=…)/Content 로 바이너리 그대로
// 테스트라 권한 체크 없음. 실제로 쓸 땐 DCL 로 'CreatedBy = aspect user' (만든 사람만 받기)
define root view entity ZR_EXDL_File
  as select from ztexdl_file
{
  key fileuuid           as FileUuid,
      filename           as FileName,
      @Semantics.mimeType: true
      mimetype           as MimeType,
      @Semantics.largeObject: { mimeType: 'MimeType',
                                fileName: 'FileName',
                                contentDispositionPreference: #ATTACHMENT }
      content            as Content,
      filesize           as FileSize,
      @Semantics.user.createdBy: true
      createdby          as CreatedBy,
      @Semantics.systemDateTime.createdAt: true
      createdat          as CreatedAt,
      @Semantics.systemDateTime.localInstanceLastChangedAt: true
      locallastchangedat as LocalLastChangedAt
}
