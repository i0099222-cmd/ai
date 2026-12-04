@EndUserText.label : '엑셀 다운로드 테스트 - 저장된 엑셀 파일'
@AbapCatalog.enhancement.category : #NOT_EXTENSIBLE
@AbapCatalog.tableCategory : #TRANSPARENT
@AbapCatalog.deliveryClass : #A
@AbapCatalog.dataMaintenance : #RESTRICTED
// '이미 DB 에 엑셀이 있다'를 흉내 내는 테스트용 테이블. 데이터는 ZCL_EXDL_TEST_DATA (F9) 로 넣는다
// 실제 테이블로 테스트할 땐 이 테이블은 안 만들고 CDS·BDEF 의 테이블 이름만 바꾼다
define table ztexdl_file {
  key client             : abap.clnt not null;
  key fileuuid           : sysuuid_x16 not null;
  filename               : abap.char(128);
  mimetype               : abap.char(128);
  content                : abap.rawstring(0);
  filesize               : abap.int4;
  createdby              : abp_creation_user;
  createdat              : abp_creation_tstmpl;
}
