/// The SQL view <code>Contrast_Report.OutstandingShipments</code>: one row per line of each supply shipment that is
/// outstanding, for a report outside the instance (Power BI Desktop, through the read-only account of
/// <class>Contrast.Report.Account</class>). It reads the product's supply shipments, their lines, their suppliers and
/// the product records, and the board's own planning date and open shortages, and writes nothing.
/// <p><b>Outstanding</b> is a shipment the data gives the status <code>Shipped</code> (on its way, not delivered) and
/// the board has not recorded as received in its current generation: the undelivered shipments the board itself plans
/// with. <b>Overdue</b> is narrower: an outstanding shipment whose promised date (the supplier's committed time of
/// arrival) is before the planning date. Overdue here is always past the promised date, whatever the
/// setting CONTRAST_OVERDUE_BASIS says. Every date is compared with the board's planning date, the date of the
/// contest's snapshot, never the clock of the reader or of the server. Without the board's workspace (before the first
/// start has made it) the view has no rows.</p>
/// <p>The columns:</p>
/// <ul>
/// <li><code>supplierId</code>, <code>supplierName</code>: the shipment's supplier, its id and its name in the
/// product's supplier records (the name is empty when the records hold none);</li>
/// <li><code>shipmentId</code>: the supply shipment's id;</li>
/// <li><code>lineNumber</code>: the line's number within the shipment;</li>
/// <li><code>itemId</code>, <code>itemName</code>: the item on the line, its id and its name in the product records;</li>
/// <li><code>quantity</code>: the quantity shipped on the line, in the item's own unit (packs for candy canes);</li>
/// <li><code>promisedDate</code>: the date the supplier committed to deliver (committed time of arrival);</li>
/// <li><code>expectedDate</code>: the date the shipment is expected (estimated time of arrival);</li>
/// <li><code>planningDate</code>: the board's planning date, the same on every row;</li>
/// <li><code>overdue</code>: 1 when the promised date is before the planning date, else 0;</li>
/// <li><code>daysOverdue</code>: the whole days from the promised date to the planning date when overdue, else 0;</li>
/// <li><code>itemShortToday</code>: 1 when the board has an open shortage of the item today, else 0.</li>
/// </ul>
/// <p>The two flags are whole numbers, not booleans, because a report tool's direct query reads a boolean column
/// badly.</p>
Class Contrast.Report.OutstandingShipments [ ClassType = view, CompileAfter = (Contrast.Data.Workspace, Contrast.Data.ShortageEpisode, Contrast.Data.Receipt), DdlAllowed, Not ProcedureBlock, SqlTableName = OutstandingShipments, ViewQuery = {
	SELECT s.supplierId AS supplierId, sup.name AS supplierName, s.uid AS shipmentId, l.lineNumber AS lineNumber,
		l.productId AS itemId, p.name AS itemName, l.quantityShipped AS quantity,
		CAST(s.committedTimeOfArrival AS DATE) AS promisedDate, CAST(s.estimatedTimeOfArrival AS DATE) AS expectedDate,
		w.planningDate AS planningDate,
		CASE WHEN CAST(s.committedTimeOfArrival AS DATE) < w.planningDate THEN 1 ELSE 0 END AS overdue,
		CASE WHEN CAST(s.committedTimeOfArrival AS DATE) < w.planningDate
			THEN DATEDIFF('dd', CAST(s.committedTimeOfArrival AS DATE), w.planningDate) ELSE 0 END AS daysOverdue,
		CASE WHEN sh.partId IS NULL THEN 0 ELSE 1 END AS itemShortToday
	FROM Contrast_Data.Workspace w
	JOIN SC_Data.SupplyShipment s ON s.status = 'Shipped'
	JOIN SC_Data.SupplyShipmentLine l ON l.supplyShipmentId = s.uid
	LEFT JOIN SC_Data.Supplier sup ON sup.uid = s.supplierId
	LEFT JOIN SC_Data.Product p ON p.uid = l.productId
	LEFT JOIN (SELECT DISTINCT e.partId AS partId FROM Contrast_Data.ShortageEpisode e
		JOIN Contrast_Data.Workspace ew ON ew.id = e.workspaceId AND ew.generation = e.generation
		WHERE e.workspaceId = 'base' AND e.state <> 'resolved') sh ON sh.partId = l.productId
	LEFT JOIN (SELECT DISTINCT r.shipmentId AS shipmentId FROM Contrast_Data.Receipt r
		JOIN Contrast_Data.Workspace rw ON rw.id = r.workspaceId AND rw.generation = r.generation
		WHERE r.workspaceId = 'base') rc ON rc.shipmentId = s.uid
	WHERE w.id = 'base' AND rc.shipmentId IS NULL
} ]
{

}
