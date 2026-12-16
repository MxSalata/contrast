/// The SQL view <code>Contrast_Report.Suppliers</code>: one row per supplier in the product's supplier records, with
/// what it has outstanding and overdue, for a report outside the instance. It is
/// <class>Contrast.Report.OutstandingShipments</class> added up by supplier, so the two words mean what they mean
/// there: <b>outstanding</b>, on its way and not received; <b>overdue</b>, outstanding and past its promised date on
/// the board's planning date. A supplier with nothing outstanding has a row with zeros. Without the board's workspace
/// the view has no rows. The rows are grouped by the supplier's id exactly as written, not by IRIS's default upper-case
/// collation.
/// <p>The columns:</p>
/// <ul>
/// <li><code>supplierId</code>, <code>supplierName</code>: the supplier's id and name;</li>
/// <li><code>primaryContact</code>, <code>primaryPhone</code>: the supplier's contact person and telephone number, as
/// the product's supplier records hold them (empty where they hold none);</li>
/// <li><code>outstandingShipments</code>: its outstanding shipments;</li>
/// <li><code>overdueShipments</code>: how many of them are overdue;</li>
/// <li><code>shortItemPacksOutstanding</code>: the quantity of items the board is short of today on its outstanding
/// shipments;</li>
/// <li><code>shortItemPacksOverdue</code>: the part of that quantity on overdue shipments;</li>
/// <li><code>earliestPromisedDate</code>: the earliest promised date among its outstanding shipments (empty when none
/// is outstanding);</li>
/// <li><code>mostDaysOverdue</code>: the most days any of its outstanding shipments is overdue, 0 when none is;</li>
/// <li><code>planningDate</code>: the board's planning date, the same on every row.</li>
/// </ul>
Class Contrast.Report.Suppliers [ ClassType = view, CompileAfter = (Contrast.Report.OutstandingShipments, Contrast.Data.Workspace), DdlAllowed, Not ProcedureBlock, SqlTableName = Suppliers, ViewQuery = {
	SELECT sup.uid AS supplierId, sup.name AS supplierName, sup.primaryContact AS primaryContact,
		sup.primaryPhone AS primaryPhone,
		COUNT(DISTINCT o.shipmentId) AS outstandingShipments,
		COUNT(DISTINCT CASE WHEN o.overdue = 1 THEN o.shipmentId ELSE NULL END) AS overdueShipments,
		COALESCE(SUM(CASE WHEN o.itemShortToday = 1 THEN o.quantity ELSE 0 END), 0) AS shortItemPacksOutstanding,
		COALESCE(SUM(CASE WHEN o.itemShortToday = 1 AND o.overdue = 1 THEN o.quantity ELSE 0 END), 0) AS shortItemPacksOverdue,
		MIN(o.promisedDate) AS earliestPromisedDate,
		COALESCE(MAX(o.daysOverdue), 0) AS mostDaysOverdue,
		w.planningDate AS planningDate
	FROM Contrast_Data.Workspace w
	JOIN SC_Data.Supplier sup ON sup.uid IS NOT NULL
	LEFT JOIN Contrast_Report.OutstandingShipments o ON o.supplierId = sup.uid
	WHERE w.id = 'base'
	GROUP BY %EXACT(sup.uid), w.planningDate
} ]
{

}
