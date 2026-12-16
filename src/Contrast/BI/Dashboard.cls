/// The IRIS BI dashboard of the warehouse, <code>Contrast/Warehouse.dashboard</code>, shipped as a class: compiling it
/// puts the dashboard and its five pivots in the namespace's folders, so the install restores them with the rest of
/// the module.
/// <p>The pivots: suppliers on time against the date we asked for and against the promised date, over the product's
/// shipment cube and its delivered shipments only; stock by shelf-life band; parts short in the base workspace; damp
/// spells by the day they started. The dashboard shows each as a table, and first, as bars, the deliveries later than
/// promised by supplier: the promised-date pivot again, through a filter of the widget's own that keeps the late ones.
/// The six widgets are laid out so that every table is whole on a screen of 1280 by 800, which is why the tables' rows
/// are set closer than the viewer's own. Parts are shown by the names the product holds (<method>PartName</method>)
/// and the stock bands in plain words (<method>BandName</method>); their keys stay the stored values.
/// Each of our three pivots heads its rows with the time of the facts it shows: the
/// stock's planning date and the time its plan was published, each part short's planning date and calculation time
/// (<method>AsOf</method>), and each spell's last damp hour (<method>Minute</method>), so a cube that lags behind the
/// plan or the weather is visible. The head is a row level, not a column level, so rows written at different times
/// sit under their own heads and the columns stay the bands or the measures. There is no pivot for orders past their committed ship date: that figure is on the board's
/// strip only.</p>
/// <p><method>Ready</method> is the readiness check <code>bi</code>.</p>
Class Contrast.BI.Dashboard Extends %DeepSee.UserLibrary.Container
{

/// The cubes the check finds built, in the order it tests them: the two late cubes over the product's records, then
/// our three over our own tables. Each is <code>logical name:source table</code>.
Parameter CUBES = "ContrastDecisionProduct:SC_Data.Product,ContrastHumidityLocation:SC_Data.Location,ContrastShortage:Contrast_Data.ShortageState,ContrastLotEligibility:Contrast_Data.LotEligibility,ContrastExposure:Contrast_Data.ExposureEpisode";

/// The damp spells pivot, whose filter names the weather source it shows.
Parameter DAMPPIVOT = "Contrast/DampSpells.pivot";

/// The level of the damp spells pivot's source filter.
Parameter SOURCELEVEL = "[source].[H1].[source]";

/// The dashboard's folder item.
Parameter DASHBOARD = "Contrast/Warehouse.dashboard";

/// The five pivots, in the dashboard's order.
Parameter PIVOTS = "Contrast/SupplierOnTimeRequested.pivot,Contrast/SupplierOnTimeCommitted.pivot,Contrast/StockByBand.pivot,Contrast/PartsShort.pivot,Contrast/DampSpells.pivot";

/// The product's shipment cube, which the two on-time pivots and KPIs read.
Parameter SHIPMENTCUBE = "SupplyShipmentCube";

/// The count of delivered shipments, read from the product's shipment cube.
Parameter DELIVEREDMDX = "SELECT [Measures].[%COUNT] ON 0 FROM [SupplyShipmentCube] WHERE [status].[H1].[status].&[Delivered]";

/// Seconds the cube marker may stay set before the check fails: the hand-off worker synchronises every 2 seconds.
Parameter DIRTYSECONDS = 60;

/// Seconds the list of KPI definitions may take, so the whole check stays inside the readiness limit of 5 seconds.
Parameter KPISECONDS = 3;

/// The check's sentence when the list of KPI definitions does not answer, which a caller that waits may ask again for.
Parameter UNREADKPIS = "The KPI definitions could not be read from Supply Chain Orchestrator.";

Parameter CID = "c-readiness-bi-00000000000000001";

/// Check <code>bi</code>. Passes when, tested in this order: each of the five cubes of <parameter>CUBES</parameter>
/// exists and is built; the count of delivered shipments answers from the product's shipment cube; every KPI expected
/// under the switches in force (<class>Contrast.Product.Kpi</class> <code>Expected</code>) is posted; the dashboard
/// and its five pivots exist; and <code>^Contrast.CubeDirty</code>, when set, holds a time stamp and has not stayed
/// set for more than <parameter>DIRTYSECONDS</parameter> seconds. The first part that fails names itself in
/// <var>detail</var>, in one plain sentence with no product text.
/// <p><var>figures</var> always carries <code>kpis</code>, the count of KPIs expected, and carries
/// <code>deliveredShipments</code> whenever the count was read, on a fail too. It reads only: one MDX count and one
/// list of the product's KPI definitions.</p>
ClassMethod Ready(Output detail As %String, Output figures As %DynamicObject) As %Boolean
{
	Set detail = "", figures = {}, delivered = "", passed = 0, expected = ""
	Try {
		Set expected = ##class(Contrast.Product.Kpi).Expected()
		Set passed = ..Parts(expected, .detail, .delivered)
	} Catch ex {
		Set passed = 0, detail = "The check stopped with an error."
	}
	Do:delivered'="" figures.%Set("deliveredShipments", delivered, "number")
	Do figures.%Set("kpis", $ListLength(expected), "number")
	Quit passed
}

/// The five parts of <method>Ready</method>; <var>delivered</var> is the count once part 2 has read it.
ClassMethod Parts(expected As %List, Output detail As %String, Output delivered As %String) As %Boolean [ Private ]
{
	Set detail = "", delivered = ""
	Set cubes = ..#CUBES
	For i = 1:1:$Length(cubes, ",") {
		Set cube = $Piece($Piece(cubes, ",", i), ":"), table = $Piece($Piece(cubes, ",", i), ":", 2)
		If '..CubeBuilt(cube, table) {
			Set detail = "Cube " _ cube _ " is not built."
			Quit
		}
	}
	Quit:detail'="" 0

	If '..DeliveredShipments(.delivered) {
		Set delivered = "", detail = "The count of delivered shipments could not be read."
		Quit 0
	}
	// A shipment cube that was never built answers 0, so a count of 0 passes only while no shipment is delivered.
	If (delivered = 0) && ..AnyDelivered() {
		Set detail = "Cube " _ ..#SHIPMENTCUBE _ " is not built."
		Quit 0
	}

	Do ##class(Contrast.Product.Kpi).PostedNames(..#CID, .httpStatus, .message, .names, ..#KPISECONDS)
	If httpStatus '= 200 {
		Set detail = ..#UNREADKPIS
		Quit 0
	}
	For i = 1:1:$ListLength(expected) {
		Set name = $List(expected, i)
		If '$ListFind(names, name) {
			Set detail = "KPI " _ name _ " is not posted."
			Quit
		}
	}
	Quit:detail'="" 0

	If '##class(%DeepSee.UserLibrary.Utils).%FolderItemExists(..#DASHBOARD) {
		Set detail = "The dashboard " _ $Piece(..#DASHBOARD, ".dashboard") _ ".dashboard is missing."
		Quit 0
	}
	Set pivots = ..#PIVOTS
	For i = 1:1:$Length(pivots, ",") {
		Set pivot = $Piece(pivots, ",", i)
		If '##class(%DeepSee.UserLibrary.Utils).%FolderItemExists(pivot) {
			Set detail = "Pivot " _ pivot _ " is missing."
			Quit
		}
	}
	Quit:detail'="" 0

	Set waited = ..MarkerWait()
	If waited < 0 {
		Set detail = "Cube changes are marked with a time that cannot be read."
		Quit 0
	}
	If waited > ..#DIRTYSECONDS {
		Set detail = "Cube changes have waited " _ waited _ " s to be synchronised."
		Quit 0
	}
	Set detail = "Cubes, KPIs and dashboard present."
	Quit 1
}

/// 1 when cube <var>cube</var> exists and has been built: it holds facts, or its source table <var>table</var> holds
/// no row, so an empty build is still a build. A cube that was compiled and never built holds no fact.
ClassMethod CubeBuilt(cube As %String, table As %String) As %Boolean
{
	Quit:'##class(%DeepSee.Utils).%CubeExists(cube) 0
	Quit:(##class(%DeepSee.Utils).%GetCubeFactCount(cube) > 0) 1
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 1 AS one FROM " _ table)
	Quit:(rs.%SQLCODE < 0) 0
	Quit 'rs.%Next()
}

/// The MDX count of the product's shipment cube filtered to delivered shipments, in <var>count</var>; 0, with
/// <var>count</var> "", when the MDX does not answer. <var>mdx</var> is the query, <parameter>DELIVEREDMDX</parameter>
/// when "".
ClassMethod DeliveredShipments(Output count As %Integer, mdx As %String = "") As %Boolean
{
	Set count = ""
	Set rs = ##class(%DeepSee.ResultSet).%New()
	Set sc = rs.%PrepareMDX($Select(mdx = "": ..#DELIVEREDMDX, 1: mdx))
	Set:$$$ISOK(sc) sc = rs.%Execute()
	Quit:$$$ISERR(sc) 0
	Set count = +rs.%GetOrdinalValue(1)
	Quit 1
}

/// 1 when the product's shipment table holds a delivered shipment, so its cube cannot rightly count none.
ClassMethod AnyDelivered() As %Boolean
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 1 AS one FROM SC_Data.SupplyShipment WHERE status = 'Delivered'")
	Quit:(rs.%SQLCODE < 0) 0
	Quit rs.%Next()
}

/// The whole seconds since <code>^Contrast.CubeDirty</code> was set, read from the UTC time stamp it holds; 0 when it
/// is not set, and -1 when it is set to something that is not a time stamp, an empty value included, so the check
/// cannot pass on a marker it cannot date.
ClassMethod MarkerWait() As %Integer
{
	// One read for both, since the worker can clear the marker between a test and a later read.
	Quit:'($Data(^Contrast.CubeDirty, stamp) # 2) 0
	Quit:stamp="" -1
	Try {
		Set then = $ZDateTimeH($Extract(stamp, 1, 19), 3)
	} Catch {
		Set then = ""
	}
	Quit:then="" -1
	Set now = $ZTimeStamp
	Set seconds = ((+now - +then) * 86400) + (($Piece(now, ",", 2) \ 1) - ($Piece(then, ",", 2) \ 1))
	Quit $Select(seconds < 0: 0, 1: seconds)
}

/// Sets the damp spells pivot's filter to weather source <var>source</var>, so the pivot shows the spells of the source
/// in use (<code>CONTRAST_WEATHER_SOURCE</code>). The class sets it to <code>fixture</code>, the default, and every
/// compile of the class puts that back, so the first-start stage calls this after the compile. The pivot is saved only
/// when its filter names another source. An error status when the pivot or its filter is missing.
ClassMethod FollowSource(source As %String) As %Status
{
	Set sc = $$$OK
	Try {
		Set pivot = ##class(%DeepSee.UserLibrary.Utils).%OpenFolderItem(..#DAMPPIVOT, .sc)
		$$$ThrowOnError(sc)
		If '$IsObject(pivot) $$$ThrowStatus($$$ERROR($$$GeneralError, "pivot " _ ..#DAMPPIVOT _ " is missing"))
		Set want = ..#SOURCELEVEL _ ".&[" _ source _ "]", filter = ""
		For i = 1:1:pivot.filters.Count() {
			If $Piece(pivot.filters.GetAt(i).spec, ".&[") = ..#SOURCELEVEL Set filter = pivot.filters.GetAt(i) Quit
		}
		If '$IsObject(filter) $$$ThrowStatus($$$ERROR($$$GeneralError, "pivot " _ ..#DAMPPIVOT _ " has no source filter"))
		Quit:filter.spec=want
		Set filter.spec = want
		$$$ThrowOnError(pivot.%Save())
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit sc
}

/// The source the damp spells pivot's filter names, or "" when the pivot or its filter is missing.
ClassMethod SourceShown() As %String
{
	Set pivot = ##class(%DeepSee.UserLibrary.Utils).%OpenFolderItem(..#DAMPPIVOT, .sc)
	Quit:'$IsObject(pivot) ""
	For i = 1:1:pivot.filters.Count() {
		Set spec = pivot.filters.GetAt(i).spec
		If $Piece(spec, ".&[") = ..#SOURCELEVEL Return $Piece($Piece(spec, ".&[", 2), "]")
	}
	Quit ""
}

/// The words that head a row of the parts short pivot: <code>Planning date 2026-12-11, calculated 2026-12-11 09:14 UTC</code>,
/// from a planning date (a <code>%Date</code>) and a UTC time stamp. Either part is left out when it is "".
ClassMethod AsOf(planningDate As %Date, calculatedAt As %TimeStamp) As %String
{
	Set words = $Select(planningDate '= "": "Planning date " _ $ZDate(planningDate, 3), 1: "")
	If calculatedAt '= "" {
		Set at = $Extract(calculatedAt, 1, 16) _ " UTC"
		Set words = $Select(words = "": "Calculated " _ at, 1: words _ ", calculated " _ at)
	}
	Quit words
}

/// A UTC time stamp to the minute, as a row head shows it under its level's caption: <code>2026-12-11 07:00 UTC</code>;
/// "" for "".
ClassMethod Minute(timestamp As %TimeStamp) As %String
{
	Quit:(timestamp = "") ""
	Quit $Extract(timestamp, 1, 16) _ " UTC"
}

/// The name of part <var>partId</var> as Supply Chain Orchestrator holds it, such as <code>Candy Canes (12 ct)</code>,
/// which the stock and parts short pivots show in place of the part's id; the id itself for a part with no name.
ClassMethod PartName(partId As %String) As %String
{
	Quit:(partId = "") ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT name FROM SC_Data.Product WHERE uid = ?", partId)
	If (rs.%SQLCODE = 0) && rs.%Next() && (rs.%GetData(1) '= "") Quit rs.%GetData(1)
	Quit partId
}

/// A stock band in plain words, as the stock pivot heads its columns: what the shelf life rule says of a lot on the
/// planning date. A band with no words here is shown as it is stored.
ClassMethod BandName(band As %String) As %String
{
	Quit $Case(band, "eligible": "Far enough from expiry to ship", "inside_window": "Too close to expiry to ship", "expired": "Expired", "no_expiry": "No expiry date", : band)
}

/// The place of a stock band among the stock pivot's columns: what can ship first, then what cannot.
ClassMethod BandOrder(band As %String) As %Integer
{
	Quit $Case(band, "eligible": 1, "inside_window": 2, "expired": 3, "no_expiry": 4, : 9)
}

/// The UTC time at which plan <var>planId</var> of workspace <var>workspaceId</var> was published; "" when there is
/// no such plan.
ClassMethod PlanTime(workspaceId As %String, planId As %String) As %TimeStamp
{
	Set run = ##class(Contrast.Data.PlanRun).KeyIdxOpen(workspaceId, planId, 0)
	Quit:'$IsObject(run) ""
	Quit run.createdAt
}

XData Contents [ XMLNamespace = "http://www.intersystems.com/deepsee" ]
{
<items>
<dashboard xmlns="http://www.intersystems.com/deepsee/library" name="Warehouse" folderName="Contrast" title="Contrast warehouse" description="Contrast: supplier on-time, stock by band, parts short and damp spells" keywords="" owner="" shared="true" public="true" locked="false" resource="" category="" bookCover="" scheme="" worklistCount="0" snapTo="true" snapGrid="true" gridRows="30" gridCols="30" canResize="true" canModify="true" showTitleBar="true" titleBarOpacity="" titleBarColor="" selectedTitleBarOpacity="" selectedTitleBarColor="" titleBarTextColor="" selectedTitleBarTextColor="" titleBarFont="" companyName="" companyLogo="" companyStyle="" backgroundColor="white" backgroundImage="" backgroundRepeat="no-repeat" backgroundSize="100% 100%" backgroundOpacity="1" widgetBorders="1px solid #F0F0F0" widgetBordersSwitch="edit" widgetBordersColor="#F0F0F0" widgetBordersStyle="solid" widgetBordersWidth="1" widgetBordersToggle="true">
  <widget name="LateBySupplier" type="pivot" subtype="barChart" subtypeClass="barChart" title="Late deliveries by supplier, against the promised date" dataSource="Contrast/SupplierOnTimeCommitted.pivot" dataLink="" drillDownDataSource="" sidebarContent="" showSidebar="false" sidebarWidth="" maximized="false" homeRowL="0" homeColL="0" colSpanL="11" rowSpanL="12" homeRowP="0" homeColP="0" colSpanP="11" rowSpanP="12" showToolbar="true" showToolbarBottomBorder="true" showToolbarOnlyWhenMaximized="false" colorToolbar="#F0F0F0" opacityToolbar="1" backgroundColor="#F0F0F0" opacity="1" theme="" dataColorList="">
    <control name="" action="applyFilter" target="" targetProperty="[actualVsCommittedDelivery].[H1].[status]" location="widget" type="hidden" controlClass="" label="" title="" value="&amp;[Late]" text="Late" readOnly="true" valueList="" displayList="" activeWhen="">
      <valueRequired>false</valueRequired>
    </control>
    <property name="legendPos">none</property>
    <property name="valueLabels">1</property>
    <property name="hasZoom">0</property>
    <override name="barChart">{chartPivot:true,maxLabelLen:30,seriesColorsOverride:'#fd7e14',xAxis:{title:'Deliveries later than promised',_type:'axis'},yAxisList:[{title:'Supplier',_type:'axis'}],_type:'barChart'}</override>
  </widget>
  <widget name="SupplierOnTimeRequested" type="pivot" subtype="pivot" subtypeClass="" title="On time against the date we asked for" dataSource="Contrast/SupplierOnTimeRequested.pivot" dataLink="" drillDownDataSource="" sidebarContent="" showSidebar="false" sidebarWidth="" maximized="false" homeRowL="22" homeColL="0" colSpanL="15" rowSpanL="8" homeRowP="22" homeColP="0" colSpanP="15" rowSpanP="8" showToolbar="true" showToolbarBottomBorder="true" showToolbarOnlyWhenMaximized="false" colorToolbar="#F0F0F0" opacityToolbar="1" backgroundColor="#F0F0F0" opacity="1" theme="" dataColorList="">
  </widget>
  <widget name="SupplierOnTimeCommitted" type="pivot" subtype="pivot" subtypeClass="" title="On time against the promised date" dataSource="Contrast/SupplierOnTimeCommitted.pivot" dataLink="" drillDownDataSource="" sidebarContent="" showSidebar="false" sidebarWidth="" maximized="false" homeRowL="22" homeColL="15" colSpanL="15" rowSpanL="8" homeRowP="22" homeColP="15" colSpanP="15" rowSpanP="8" showToolbar="true" showToolbarBottomBorder="true" showToolbarOnlyWhenMaximized="false" colorToolbar="#F0F0F0" opacityToolbar="1" backgroundColor="#F0F0F0" opacity="1" theme="" dataColorList="">
  </widget>
  <widget name="StockByBand" type="pivot" subtype="pivot" subtypeClass="" title="Stock by shelf life, in units" dataSource="Contrast/StockByBand.pivot" dataLink="" drillDownDataSource="" sidebarContent="" showSidebar="false" sidebarWidth="" maximized="false" homeRowL="0" homeColL="11" colSpanL="19" rowSpanL="17" homeRowP="0" homeColP="11" colSpanP="19" rowSpanP="17" showToolbar="true" showToolbarBottomBorder="true" showToolbarOnlyWhenMaximized="false" colorToolbar="#F0F0F0" opacityToolbar="1" backgroundColor="#F0F0F0" opacity="1" theme="" dataColorList="">
  </widget>
  <widget name="PartsShort" type="pivot" subtype="pivot" subtypeClass="" title="Parts short now, and the orders waiting for them" dataSource="Contrast/PartsShort.pivot" dataLink="" drillDownDataSource="" sidebarContent="" showSidebar="false" sidebarWidth="" maximized="false" homeRowL="17" homeColL="0" colSpanL="30" rowSpanL="5" homeRowP="17" homeColP="0" colSpanP="30" rowSpanP="5" showToolbar="true" showToolbarBottomBorder="true" showToolbarOnlyWhenMaximized="false" colorToolbar="#F0F0F0" opacityToolbar="1" backgroundColor="#F0F0F0" opacity="1" theme="" dataColorList="">
  </widget>
  <widget name="DampSpells" type="pivot" subtype="pivot" subtypeClass="" title="Damp spells by the day they started" dataSource="Contrast/DampSpells.pivot" dataLink="" drillDownDataSource="" sidebarContent="" showSidebar="false" sidebarWidth="" maximized="false" homeRowL="12" homeColL="0" colSpanL="11" rowSpanL="5" homeRowP="12" homeColP="0" colSpanP="11" rowSpanP="5" showToolbar="true" showToolbarBottomBorder="true" showToolbarOnlyWhenMaximized="false" colorToolbar="#F0F0F0" opacityToolbar="1" backgroundColor="#F0F0F0" opacity="1" theme="" dataColorList="">
  </widget>
</dashboard>
<pivot xmlns="http://www.intersystems.com/deepsee/library" name="SupplierOnTimeRequested" folderName="Contrast" title="On time against the date we asked for" description="" keywords="" owner="" shared="true" public="true" locked="false" resource="" category="" bookCover="" mdx="" cellWidth="100" columnHeaderStyle="font-size:12px;" rowHeaderStyle="font-size:12px;height:16px;padding-top:0px;padding-bottom:0px;" cellStyle="font-size:12px;padding-top:0px;padding-bottom:0px;" rowLabelSpan="true" columnLabelSpan="true" cellHeight="16" showEmptyRows="false" showEmptyColumns="false" cubeName="SupplyShipmentCube" caption="" listing="" listingRows="" showStatus="true" canDrillDown="true" pageSize="100" colorScale="" rowTotals="true" columnTotals="false" rowTotalAgg="sum" columnTotalAgg="sum" rowTotalSource="page" showZebra="false" showRowCaption="true" printTitle="" printSubtitle="" printSubtitleOn="" showUser="" printPageSize="" printOrientation="" printMarginTop="" printMarginLeft="" printMarginRight="" printMarginBottom="" printLabelWidth="" printCellWidth="" autoExecute="true" previewMode="false" manualMode="false" userMDX="" chartMarginTop="" chartMarginLeft="" chartMarginRight="" chartMarginBottom="" maxRows="" borderLeftCell="" borderRightCell="" borderTopCell="" borderBottomCell="" borderLeftCol="" borderRightCol="" borderTopCol="" borderBottomCol="" borderLeftRow="" borderRightRow="" borderTopRow="" borderBottomRow="" fontFamilyCell="" fontSizeCell="" fontFamilyCol="" fontSizeCol="" fontFamilyRow="" fontSizeRow="" showFilters="" showListingFilters="" showDate="" listingFontSize="" showZebraStripes="" filterTableStyle="" filterTableCaptionStyle="" filterTableItemStyle="" nowDisplayFormat="" measureLocation="" hideMeasures="" backgroundImage="" backgroundOpacity=".12">
  <rowAxisOptions spec="" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
  </rowAxisOptions>
  <columnAxisOptions spec="" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
  </columnAxisOptions>
  <rowLevel spec="[supplier].[H1].[name].Members" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
  </rowLevel>
  <columnLevel spec="[actualVsRequestedDelivery].[H1].[status].Members" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
  </columnLevel>
  <filter spec="[status].[H1].[status].&amp;[Delivered]" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
  </filter>
  <sqlRestriction></sqlRestriction>
</pivot>
<pivot xmlns="http://www.intersystems.com/deepsee/library" name="SupplierOnTimeCommitted" folderName="Contrast" title="On time against the promised date" description="" keywords="" owner="" shared="true" public="true" locked="false" resource="" category="" bookCover="" mdx="" cellWidth="100" columnHeaderStyle="font-size:12px;" rowHeaderStyle="font-size:12px;height:16px;padding-top:0px;padding-bottom:0px;" cellStyle="font-size:12px;padding-top:0px;padding-bottom:0px;" rowLabelSpan="true" columnLabelSpan="true" cellHeight="16" showEmptyRows="false" showEmptyColumns="false" cubeName="SupplyShipmentCube" caption="" listing="" listingRows="" showStatus="true" canDrillDown="true" pageSize="100" colorScale="" rowTotals="true" columnTotals="false" rowTotalAgg="sum" columnTotalAgg="sum" rowTotalSource="page" showZebra="false" showRowCaption="true" printTitle="" printSubtitle="" printSubtitleOn="" showUser="" printPageSize="" printOrientation="" printMarginTop="" printMarginLeft="" printMarginRight="" printMarginBottom="" printLabelWidth="" printCellWidth="" autoExecute="true" previewMode="false" manualMode="false" userMDX="" chartMarginTop="" chartMarginLeft="" chartMarginRight="" chartMarginBottom="" maxRows="" borderLeftCell="" borderRightCell="" borderTopCell="" borderBottomCell="" borderLeftCol="" borderRightCol="" borderTopCol="" borderBottomCol="" borderLeftRow="" borderRightRow="" borderTopRow="" borderBottomRow="" fontFamilyCell="" fontSizeCell="" fontFamilyCol="" fontSizeCol="" fontFamilyRow="" fontSizeRow="" showFilters="" showListingFilters="" showDate="" listingFontSize="" showZebraStripes="" filterTableStyle="" filterTableCaptionStyle="" filterTableItemStyle="" nowDisplayFormat="" measureLocation="" hideMeasures="" backgroundImage="" backgroundOpacity=".12">
  <rowAxisOptions spec="" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
  </rowAxisOptions>
  <columnAxisOptions spec="" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
  </columnAxisOptions>
  <rowLevel spec="[supplier].[H1].[name].Members" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
  </rowLevel>
  <columnLevel spec="[actualVsCommittedDelivery].[H1].[status].Members" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
  </columnLevel>
  <filter spec="[status].[H1].[status].&amp;[Delivered]" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
  </filter>
  <sqlRestriction></sqlRestriction>
</pivot>
<pivot xmlns="http://www.intersystems.com/deepsee/library" name="StockByBand" folderName="Contrast" title="Stock by shelf life, in units" description="" keywords="" owner="" shared="true" public="true" locked="false" resource="" category="" bookCover="" mdx="" cellWidth="100" columnHeaderStyle="font-size:12px;" rowHeaderStyle="font-size:12px;height:16px;padding-top:0px;padding-bottom:0px;" cellStyle="font-size:12px;padding-top:0px;padding-bottom:0px;" rowLabelSpan="false" columnLabelSpan="true" cellHeight="16" showEmptyRows="false" showEmptyColumns="false" cubeName="ContrastLotEligibility" caption="" listing="" listingRows="" showStatus="true" canDrillDown="true" pageSize="100" colorScale="" rowTotals="true" columnTotals="false" rowTotalAgg="sum" columnTotalAgg="sum" rowTotalSource="page" showZebra="false" showRowCaption="true" printTitle="" printSubtitle="" printSubtitleOn="" showUser="" printPageSize="" printOrientation="" printMarginTop="" printMarginLeft="" printMarginRight="" printMarginBottom="" printLabelWidth="" printCellWidth="" autoExecute="true" previewMode="false" manualMode="false" userMDX="" chartMarginTop="" chartMarginLeft="" chartMarginRight="" chartMarginBottom="" maxRows="" borderLeftCell="" borderRightCell="" borderTopCell="" borderBottomCell="" borderLeftCol="" borderRightCol="" borderTopCol="" borderBottomCol="" borderLeftRow="" borderRightRow="" borderTopRow="" borderBottomRow="" fontFamilyCell="" fontSizeCell="" fontFamilyCol="" fontSizeCol="" fontFamilyRow="" fontSizeRow="" showFilters="" showListingFilters="" showDate="" listingFontSize="" showZebraStripes="" filterTableStyle="" filterTableCaptionStyle="" filterTableItemStyle="" nowDisplayFormat="" measureLocation="" hideMeasures="" backgroundImage="" backgroundOpacity=".12">
  <rowAxisOptions spec="" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
  </rowAxisOptions>
  <columnAxisOptions spec="" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
  </columnAxisOptions>
  <rowLevel spec="[planningDate].[H1].[date].Members" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
    <childLevels spec="[calculated].[H1].[asOf].Members" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
      <childLevels spec="[part].[H1].[id].Members" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
      </childLevels>
    </childLevels>
  </rowLevel>
  <columnLevel spec="[band].[H1].[band].Members" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
  </columnLevel>
  <sqlRestriction></sqlRestriction>
  <measure spec="[Measures].[units]" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
  </measure>
</pivot>
<pivot xmlns="http://www.intersystems.com/deepsee/library" name="PartsShort" folderName="Contrast" title="Parts short now, and the orders waiting for them" description="" keywords="" owner="" shared="true" public="true" locked="false" resource="" category="" bookCover="" mdx="" cellWidth="100" columnHeaderStyle="font-size:12px;" rowHeaderStyle="font-size:12px;height:16px;padding-top:0px;padding-bottom:0px;" cellStyle="font-size:12px;padding-top:0px;padding-bottom:0px;" rowLabelSpan="true" columnLabelSpan="true" cellHeight="16" showEmptyRows="false" showEmptyColumns="false" cubeName="ContrastShortage" caption="" listing="" listingRows="" showStatus="true" canDrillDown="true" pageSize="100" colorScale="" rowTotals="true" columnTotals="false" rowTotalAgg="sum" columnTotalAgg="sum" rowTotalSource="page" showZebra="false" showRowCaption="true" printTitle="" printSubtitle="" printSubtitleOn="" showUser="" printPageSize="" printOrientation="" printMarginTop="" printMarginLeft="" printMarginRight="" printMarginBottom="" printLabelWidth="" printCellWidth="" autoExecute="true" previewMode="false" manualMode="false" userMDX="" chartMarginTop="" chartMarginLeft="" chartMarginRight="" chartMarginBottom="" maxRows="" borderLeftCell="" borderRightCell="" borderTopCell="" borderBottomCell="" borderLeftCol="" borderRightCol="" borderTopCol="" borderBottomCol="" borderLeftRow="" borderRightRow="" borderTopRow="" borderBottomRow="" fontFamilyCell="" fontSizeCell="" fontFamilyCol="" fontSizeCol="" fontFamilyRow="" fontSizeRow="" showFilters="" showListingFilters="" showDate="" listingFontSize="" showZebraStripes="" filterTableStyle="" filterTableCaptionStyle="" filterTableItemStyle="" nowDisplayFormat="" measureLocation="" hideMeasures="" backgroundImage="" backgroundOpacity=".12">
  <rowAxisOptions spec="" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
  </rowAxisOptions>
  <columnAxisOptions spec="" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
  </columnAxisOptions>
  <rowLevel spec="[calculated].[H1].[asOf].Members" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
    <childLevels spec="[part].[H1].[id].Members" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
    </childLevels>
  </rowLevel>
  <filter spec="[workspace].[H1].[id].&amp;[base]" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
  </filter>
  <filter spec="[current].[H1].[value].&amp;[1]" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
  </filter>
  <filter spec="[isOpen].[H1].[value].&amp;[1]" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
  </filter>
  <sqlRestriction></sqlRestriction>
  <measure spec="[Measures].[unitsShort]" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
  </measure>
  <measure spec="[Measures].[ordersOverdue]" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
  </measure>
  <measure spec="[Measures].[ordersToday]" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
  </measure>
  <measure spec="[Measures].[ordersNext7Days]" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
  </measure>
  <measure spec="[Measures].[ordersLater]" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
  </measure>
</pivot>
<pivot xmlns="http://www.intersystems.com/deepsee/library" name="DampSpells" folderName="Contrast" title="Damp spells by the day they started" description="" keywords="" owner="" shared="true" public="true" locked="false" resource="" category="" bookCover="" mdx="" cellWidth="100" columnHeaderStyle="font-size:12px;" rowHeaderStyle="font-size:12px;height:16px;padding-top:0px;padding-bottom:0px;" cellStyle="font-size:12px;padding-top:0px;padding-bottom:0px;" rowLabelSpan="true" columnLabelSpan="true" cellHeight="16" showEmptyRows="false" showEmptyColumns="false" cubeName="ContrastExposure" caption="" listing="" listingRows="" showStatus="true" canDrillDown="true" pageSize="100" colorScale="" rowTotals="false" columnTotals="false" rowTotalAgg="sum" columnTotalAgg="sum" rowTotalSource="page" showZebra="false" showRowCaption="true" printTitle="" printSubtitle="" printSubtitleOn="" showUser="" printPageSize="" printOrientation="" printMarginTop="" printMarginLeft="" printMarginRight="" printMarginBottom="" printLabelWidth="" printCellWidth="" autoExecute="true" previewMode="false" manualMode="false" userMDX="" chartMarginTop="" chartMarginLeft="" chartMarginRight="" chartMarginBottom="" maxRows="" borderLeftCell="" borderRightCell="" borderTopCell="" borderBottomCell="" borderLeftCol="" borderRightCol="" borderTopCol="" borderBottomCol="" borderLeftRow="" borderRightRow="" borderTopRow="" borderBottomRow="" fontFamilyCell="" fontSizeCell="" fontFamilyCol="" fontSizeCol="" fontFamilyRow="" fontSizeRow="" showFilters="" showListingFilters="" showDate="" listingFontSize="" showZebraStripes="" filterTableStyle="" filterTableCaptionStyle="" filterTableItemStyle="" nowDisplayFormat="" measureLocation="" hideMeasures="" backgroundImage="" backgroundOpacity=".12">
  <rowAxisOptions spec="" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
  </rowAxisOptions>
  <columnAxisOptions spec="" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
  </columnAxisOptions>
  <rowLevel spec="[startDay].[H1].[date].Members" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
    <childLevels spec="[calculated].[H1].[asOf].Members" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
    </childLevels>
  </rowLevel>
  <filter spec="[source].[H1].[source].&amp;[fixture]" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
  </filter>
  <sqlRestriction></sqlRestriction>
  <measure spec="[Measures].[hours]" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
  </measure>
  <measure spec="[Measures].[peakPct]" key="" value="" text="" headEnabled="false" headCount="" filterEnabled="false" filterExpression="" orderEnabled="false" orderExpression="" orderDirection="BDESC" aggEnabled="false" aggFunction="" aggFunctionParm="" levelCaption="" levelFormat="" levelSummary="" levelType="" drillLevel="0" advanced="false" levelStyle="" levelHeaderStyle="" suppress8020="false" drilldownSpec="" enabled="true">
  </measure>
</pivot>
</items>
}

}
