import ControllerExtension from "sap/ui/core/mvc/ControllerExtension";
import ExtensionAPI from "sap/fe/templates/ListReport/ExtensionAPI";
import Context from "sap/ui/model/odata/v4/Context";
import Spreadsheet from "sap/ui/export/Spreadsheet";
import { EdmType } from "sap/ui/export/library";
import MessageToast from "sap/m/MessageToast";

/*
  리스트 리포트(MainList) 컨트롤러 확장
  - 통합 조회 탭에서 행을 누르면 통합 조회 전용 상세(DevObjectObjectPage) 대신, 그 행의 원래 탭 상세 화면으로 보낸다
      To-Be·As-Is → 매핑 상세 / VH → Value Help 상세 / SB → OData 서비스 상세 / TD → 기술부채 상세
      소스 줄: To-Be 소스(TS) → 매핑 상세 / VH 소스(VA) → Value Help 상세
  - 다른 탭(요청·매핑 …)의 행은 원래대로
  - 매핑 탭 '업로드 양식 다운로드' 버튼 (manifest custom action → downloadMappingForUpload)
      선택한 매핑 줄을 업로드 템플릿과 같은 형식(1행 컬럼명, 2행 필드명, 3행부터 코드값, 시트 '업로드')으로 내려준다
      대응 모듈 담당자가 담당 모듈·To-Be 유형·오브젝트만 적어 '엑셀 업로드'로 다시 올리는 용도 (백엔드 수정 없음)
  - 위치: webapp/ext/controller/MainListExt.controller.ts
    manifest: sap.ui5.extends.extensions.sap.ui.controllerExtensions 에 등록 (09_app/manifest.routing.sample.json)
*/

type NavTarget = { route: string; key: string };

// 매핑 업로드 칸 순서 = 업로드 구조(ZBP_R_CMSM_MAP uploadexcel 의 ty_sheet_data)·템플릿 칸 순서. 바꾸면 셋을 같이 바꾼다
const MAP_UPLOAD_COLUMNS: { label: string; field: string }[] = [
	{ label: "구분", field: "MapKind" },
	{ label: "소스 시스템", field: "SrcSysId" },
	{ label: "As-Is 유형", field: "AsisType" },
	{ label: "As-Is 오브젝트", field: "AsisName" },
	{ label: "요청 모듈", field: "AsisModule" },
	{ label: "타겟 시스템", field: "TgtSysId" },
	{ label: "To-Be 유형", field: "TobeType" },
	{ label: "To-Be 오브젝트", field: "TobeName" },
	{ label: "UI 종류", field: "UiKind" },
	{ label: "Fiori 앱 ID", field: "FioriAppId" },
	{ label: "Semantic Object-Action", field: "SemObjAction" },
	{ label: "React 앱 이름", field: "ReactApp" },
	{ label: "URI", field: "UiUri" },
	{ label: "담당 모듈", field: "SapModule" },
	{ label: "설명", field: "Description" },
	{ label: "담당자", field: "OwnerId" },
	{ label: "오브젝트 생성자", field: "ObjCreator" },
	{ label: "요청번호", field: "ReqId" }
];

// 통합 조회 뷰(ZC_CMSM_DevObject)의 등록 구분·원본 UUID 필드 이름 (시스템 이름에 맞춘다)
const TAB_FIELD = "RegTab";
const UUID_FIELD = "RegUuid";

// 등록 구분 → 이동할 상세 화면(route 이름 = manifest routing.routes 의 name)과 그 엔터티의 키 필드
//   등록 구분 값은 TOBE/ASIS(이 저장소) 또는 TB/AI(시스템에서 바꾼 이름) 둘 다 받는다
const NAV_TARGETS: Record<string, NavTarget> = {
	TOBE: { route: "MappingObjectPage", key: "MapUuid" },
	ASIS: { route: "MappingObjectPage", key: "MapUuid" },
	TB: { route: "MappingObjectPage", key: "MapUuid" },
	AI: { route: "MappingObjectPage", key: "MapUuid" },
	// 모듈 간 매핑 (요청 쪽·담당 쪽 둘 다 매핑 상세로)
	MC: { route: "MappingObjectPage", key: "MapUuid" },
	VH: { route: "ValueHelpObjectPage", key: "VhUuid" },
	SB: { route: "ODataServiceObjectPage", key: "SbUuid" },
	TD: { route: "TechDebtObjectPage", key: "DebtUuid" },
	// 소스 줄: 주인(매핑·VH) 상세로 — 등록 UUID 가 주인 UUID
	TS: { route: "MappingObjectPage", key: "MapUuid" },
	VA: { route: "ValueHelpObjectPage", key: "VhUuid" },
	// 기술부채 관련 오브젝트 → 그 기술부채 상세
	TR: { route: "TechDebtObjectPage", key: "DebtUuid" }
};

/**
 * @namespace <앱 ID>.ext.controller
 * @controller
 */
export default class MainListExt extends ControllerExtension<ExtensionAPI> {
	static overrides = {
		routing: {
			/**
			 * 행을 눌러 상세로 갈 때마다 불린다. true 를 돌려주면 기본 이동을 막는다
			 */
			onBeforeNavigation(this: MainListExt, navigationInfo: { bindingContext: Context }): boolean {
				const context = navigationInfo?.bindingContext;
				if (!context || !context.getPath().startsWith("/DevObject")) {
					return false; // 통합 조회 행이 아니면 원래대로
				}

				const tab = context.getProperty(TAB_FIELD) as string | undefined;
				const target = tab ? NAV_TARGETS[tab] : undefined;
				if (!target) {
					return false; // 모르는 구분이면 통합 조회 상세로
				}

				// 원래 탭 상세: 활성(저장된) 버전으로 연다. 키 = <키 필드>=<GUID>,IsActiveEntity=true
				const uuid = context.getProperty(UUID_FIELD) as string;
				// 공개 API: ExtensionAPI.getRouting() (TS 타입엔 routing 속성이 없다)
				void this.base.getExtensionAPI().getRouting().navigateToRoute(target.route, {
					key: `${target.key}=${uuid},IsActiveEntity=true`
				});
				return true;
			}
		}
	};

	/**
	 * 매핑 탭 '업로드 양식 다운로드' (manifest custom action, requiresSelection)
	 * Fiori 기본 내보내기는 라벨·텍스트·화면 칸 순서라 그대로 다시 못 올려서, 업로드 형식으로 직접 만든다
	 *   1행 = 컬럼명(엑셀 머리글), 2행 = 필드명, 3행부터 = 선택한 줄의 값(코드값 그대로)
	 */
	async downloadMappingForUpload(_pageContext: Context, selectedContexts: Context[]): Promise<void> {
		if (!selectedContexts?.length) {
			MessageToast.show("다운로드할 매핑을 선택하세요.");
			return;
		}

		// 목록에 안 보이는 칸(시스템·유형·UI 등)은 아직 안 읽었을 수 있어 요청해서 받는다
		const fields = MAP_UPLOAD_COLUMNS.map((c) => c.field);
		const values = (await Promise.all(
			selectedContexts.map((ctx) => ctx.requestProperty(fields))
		)) as unknown[][];

		const toRow = (vals: unknown[]): Record<string, string> =>
			Object.fromEntries(fields.map((f, i) => [f, vals[i] == null ? "" : String(vals[i])]));
		const rows = [
			Object.fromEntries(fields.map((f) => [f, f])), // 2행: 필드명
			...values.map(toRow) // 3행부터: 데이터
		];

		const sheet = new Spreadsheet({
			workbook: {
				columns: MAP_UPLOAD_COLUMNS.map((c) => ({ label: c.label, property: c.field, type: EdmType.String })),
				context: { sheetName: "업로드" }
			},
			dataSource: rows,
			fileName: "ZCMSM_업로드_2_매핑_다운로드.xlsx",
			worker: false
		});
		try {
			await sheet.build();
		} finally {
			sheet.destroy();
		}
	}
}
