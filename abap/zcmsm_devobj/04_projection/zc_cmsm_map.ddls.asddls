@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'As-Is/To-Be 매핑'
@Metadata.allowExtensions: true
@ObjectModel.semanticKey: [ 'MapId' ]
@Search.searchable: true
define root view entity ZC_CMSM_Map
  provider contract transactional_query
  as projection on ZR_CMSM_Map
  // 사용처: Z CDS 중 To-Be 를 쓰는 것 (데이터 소스·join·연관). 래퍼가 CDS 소스에서 찾는 custom entity (읽기 전용)
  association [0..*] to ZCE_CMSM_TobeUsage as _Usage on $projection.TobeName = _Usage.TobeName
  // To-Be 데이터 소스: To-Be CDS 의 메인 소스를 맨 아래(테이블)까지. XCO 로 읽는 custom entity (읽기 전용)
  association [0..*] to ZCE_CMSM_TobeSource as _TobeSource on $projection.TobeName = _TobeSource.TobeName
{
  key MapUuid,
      @Search.defaultSearchElement: true
      @Search.fuzzinessThreshold: 0.8
      MapId,
      @Consumption.valueHelpDefinition: [{ entity: { name: 'ZI_CMSM_MapKindVH', element: 'Value' } }]
      @ObjectModel.text.element: [ 'MapKindText' ]
      MapKind,
      @EndUserText.label: '구분 내역'
      _MapKind.Text as MapKindText,
      @Consumption.valueHelpDefinition: [{ entity: { name: 'ZI_CMSM_SysId', element: 'SysId' } }]
      @ObjectModel.text.element: [ 'SrcSysText' ]
      SrcSysId,
      @EndUserText.label: '소스 시스템 설명'
      _SrcSys.Description as SrcSysText,
      @Consumption.valueHelpDefinition: [{ entity: { name: 'ZI_CMSM_AsisTypeVH', element: 'Value' } }]
      @ObjectModel.text.element: [ 'AsisTypeText' ]
      AsisType,
      @EndUserText.label: 'As-Is 유형 내역'
      _AsisType.Text as AsisTypeText,
      @Search.defaultSearchElement: true
      @Search.fuzzinessThreshold: 0.8
      AsisName,
      @Consumption.valueHelpDefinition: [{ entity: { name: 'ZI_CMSM_ModuleVH', element: 'Value' } }]
      @ObjectModel.text.element: [ 'AsisModuleText' ]
      AsisModule,
      @EndUserText.label: 'As-Is 모듈 내역'
      _AsisModule.Text as AsisModuleText,
      @Consumption.valueHelpDefinition: [{ entity: { name: 'ZI_CMSM_SysId', element: 'SysId' } }]
      @ObjectModel.text.element: [ 'TgtSysText' ]
      TgtSysId,
      @EndUserText.label: '타겟 시스템 설명'
      _TgtSys.Description as TgtSysText,
      @Consumption.valueHelpDefinition: [{ entity: { name: 'ZI_CMSM_TobeTypeVH', element: 'Value' } }]
      @ObjectModel.text.element: [ 'TobeTypeText' ]
      TobeType,
      @EndUserText.label: 'To-Be 유형 내역'
      _TobeType.Text as TobeTypeText,
      // 필터바 '오브젝트 유형'(통합 조회 ObjType)이 매핑 탭에도 걸리게 — 필터는 같은 이름의 필드가 있는 탭에만 걸린다.
      // 값 = To-Be 유형 (통합 조회의 매핑 To-Be 줄과 같은 뜻). 연관 경로라 읽기 전용, 초안에서도 값이 나온다. 화면엔 숨김(MDE)
      @EndUserText.label: '오브젝트 유형'
      _TobeType.Value as ObjType,
      @Search.defaultSearchElement: true
      @Search.fuzzinessThreshold: 0.8
      TobeName,
      @Consumption.valueHelpDefinition: [{ entity: { name: 'ZI_CMSM_UiKindVH', element: 'Value' } }]
      @ObjectModel.text.element: [ 'UiKindText' ]
      UiKind,
      @EndUserText.label: 'UI 종류 내역'
      _UiKind.Text as UiKindText,
      UiUri,
      FioriAppId,
      SemObjAction,
      ReactApp,
      @Consumption.valueHelpDefinition: [{ entity: { name: 'ZI_CMSM_ModuleVH', element: 'Value' } }]
      @ObjectModel.text.element: [ 'SapModuleText' ]
      SapModule,
      @EndUserText.label: 'To-Be 모듈 내역'
      _SapModule.Text as SapModuleText,
      @Search.defaultSearchElement: true
      @Search.fuzzinessThreshold: 0.8
      Description,
      @Consumption.valueHelpDefinition: [{ entity: { name: 'ZI_CMSM_UserVH', element: 'UserId' } }]
      @ObjectModel.text.element: [ 'OwnerName' ]
      OwnerId,
      @EndUserText.label: '담당자 이름'
      _Owner.PersonFullName as OwnerName,
      ObjCreator,
      @Consumption.valueHelpDefinition: [{ entity: { name: 'ZI_CMSM_ReqVH', element: 'ReqId' } }]
      @ObjectModel.text.element: [ 'ReqTitle' ]
      ReqId,
      @EndUserText.label: '요청 제목'
      _Request.Title as ReqTitle,
      CreatedBy,
      CreatedAt,
      LastChangedBy,
      LastChangedAt,
      LocalLastChangedAt,

      _Usage,
      _TobeSource,
      _Comp : redirected to composition child ZC_CMSM_MapComp
}
