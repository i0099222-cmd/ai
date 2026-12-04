@EndUserText.label : '엑셀 다운로드 테스트 - 임시 파일 (2번)'
@AbapCatalog.enhancement.category : #NOT_EXTENSIBLE
@AbapCatalog.tableCategory : #TRANSPARENT
@AbapCatalog.deliveryClass : #A
@AbapCatalog.dataMaintenance : #RESTRICTED
// 2번(임시 테이블 → OData GET) 용. 3번은 이 테이블을 쓰지 않고, 액션을 붙일 BO 루트로만 빌린다
// 필드명은 CDS 이름에서 대소문자만 다르게 → BDEF 'mapping … corresponding' 으로 자동 매핑
define table ztexdl_file {
  key client             : abap.clnt not null;
  key fileuuid           : sysuuid_x16 not null;
  filename               : abap.char(128);
  mimetype               : abap.char(128);
  content                : abap.rawstring(0);
  filesize               : abap.int4;
  createdby              : abp_creation_user;
  createdat              : abp_creation_tstmpl;
  locallastchangedat     : abp_locinst_lastchange_tstmpl;
}
