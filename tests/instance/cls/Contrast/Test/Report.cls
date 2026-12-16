/// Instance tests of the two report views and the report's read-only account (<class>Contrast.Report.Account</class>).
/// <p>The tests of the views' figures need the base workspace as a first start leaves it (nothing received, the plan
/// of the first start) and are skipped otherwise; they read the reference's figures from the copied
/// <code>board.json</code> and the board's own answers from the instance, and change nothing. The tests of the account
/// make it with a throwaway password made in the test, never printed, and then apply the start's own setting again, so
/// the account is as the start left it: present with the start's password when the instance was started with the
/// report's Compose file and a password, absent otherwise.</p>
Class Contrast.Test.Report Extends %UnitTest.TestCase
{

/// The workspace of the board.
Parameter WS = "base";

/// Where the harness copies the reference's figures.
Parameter REFERENCE = "/tmp/contrast-reference/";

/// The story's late shipment: 440 packs of candy canes from Cocoa Ridge Chocolatiers, promised Wed 9 Dec.
Parameter LATE = "d9882c88-e199-4d8b-a7c6-42243814230c";

/// The story's shipment expected today: 117 packs of candy canes from Prairie Crunch Snacks.
Parameter TODAY = "a91f55ee-528e-43a5-9dfc-97b445ea05e6";

/// The short item of the story.
Parameter CANES = "PART001";

/// The supplier of the expected result on the report's page.
Parameter EXAMPLESUPPLIER = "SUP-0003";

/// The ten undelivered shipments that carry candy canes, one row each, every one marked short today; the late one is
/// the only overdue one, two days overdue, promised 2026-12-09; the one expected today is outstanding, expected on the
/// planning date and not overdue. The shipments and their quantities are the reference's.
Method TestStoryShipments()
{
	Quit:'..AsFirstStart()
	Set board = ..Reference("board.json")
	If '$$$AssertTrue($IsObject(board), "board.json is at "_..#REFERENCE) Quit
	Kill want
	Set iter = board.inbound.%GetIterator()
	While iter.%GetNext(, .shipment) {
		Set lines = shipment.lines.%GetIterator()
		While lines.%GetNext(, .line) {
			If line.part = ..#CANES Set want(shipment.shipment) = $Get(want(shipment.shipment)) + line.qty
		}
	}
	Set rs = ..Rows("SELECT shipmentId, quantity, overdue, daysOverdue, itemShortToday, promisedDate, expectedDate, planningDate FROM Contrast_Report.OutstandingShipments WHERE itemId = ? ORDER BY shipmentId", ..#CANES)
	Kill got
	Set rows = 0, overdue = 0, short = 0
	While rs.%Next() {
		Set rows = rows + 1, id = rs.shipmentId
		Set got(id) = $Get(got(id)) + rs.quantity, overdue = overdue + rs.overdue, short = short + rs.itemShortToday
		Set row(id) = $ListBuild(rs.overdue, rs.daysOverdue, $ZDate(rs.promisedDate, 3), $ZDate(rs.expectedDate, 3), $ZDate(rs.planningDate, 3))
	}
	Do $$$AssertEquals(rows, 10, "ten rows carry candy canes")
	Do $$$AssertEquals(..Keys(.got), ..Keys(.want), "the ten shipments are the reference's undelivered shipments of candy canes")
	Set id = ""
	For {
		Set id = $Order(want(id), 1, quantity)
		Quit:id=""
		Do $$$AssertEquals($Get(got(id)), quantity, "shipment "_id_" carries "_quantity_" packs of candy canes")
	}
	Do $$$AssertEquals(short, 10, "every one is marked short today")
	Do $$$AssertEquals(overdue, 1, "one of the ten is overdue")
	Do $$$AssertEquals($ListToString($Get(row(..#LATE))), "1,2,2026-12-09,2026-12-08,2026-12-11", "the late shipment: overdue, 2 days, promised 9 Dec, planning date 11 Dec")
	Do $$$AssertEquals($ListToString($Get(row(..#TODAY))), "0,0,2026-12-13,2026-12-11,2026-12-11", "the shipment expected today: outstanding, expected on the planning date, promised 13 Dec, not overdue")
	Do $$$AssertEquals(..Value("SELECT quantity FROM Contrast_Report.OutstandingShipments WHERE shipmentId = ? AND itemId = ?", ..#LATE, ..#CANES), 440, "the late shipment carries 440 packs")
	Do $$$AssertEquals(..Value("SELECT quantity FROM Contrast_Report.OutstandingShipments WHERE shipmentId = ? AND itemId = ?", ..#TODAY, ..#CANES), 117, "the shipment expected today carries 117 packs")
}

/// Every row of the shipments view against the reference: the 110 undelivered shipments and their 184 lines, each
/// line's quantity, each shipment's supplier and dates, and the overdue flag equal to the reference's past its
/// promised date; the planning date of every row is the board's.
Method TestAgainstReference()
{
	Quit:'..AsFirstStart()
	Set board = ..Reference("board.json")
	If '$$$AssertTrue($IsObject(board), "board.json is at "_..#REFERENCE) Quit
	Kill want
	Set shipments = 0, lines = 0
	Set iter = board.inbound.%GetIterator()
	While iter.%GetNext(, .shipment) {
		Set shipments = shipments + 1
		Set head = shipment.supplierId_" "_$Extract(shipment.committed, 1, 10)_" "_$Extract(shipment.eta, 1, 10)_" "_(+shipment.pastCommitted)
		Set parts = shipment.lines.%GetIterator()
		While parts.%GetNext(, .line) {
			Set lines = lines + 1, want(shipment.shipment, line.part) = $Get(want(shipment.shipment, line.part)) + line.qty
			Set want(shipment.shipment) = head
		}
	}
	Kill got
	Set rs = ..Rows("SELECT shipmentId, supplierId, itemId, quantity, promisedDate, expectedDate, overdue, planningDate FROM Contrast_Report.OutstandingShipments")
	Set rows = 0, dates = ""
	While rs.%Next() {
		Set rows = rows + 1, got(rs.shipmentId, rs.itemId) = $Get(got(rs.shipmentId, rs.itemId)) + rs.quantity
		Set got(rs.shipmentId) = rs.supplierId_" "_$ZDate(rs.promisedDate, 3)_" "_$ZDate(rs.expectedDate, 3)_" "_rs.overdue
		Set:'$ListFind(dates, rs.planningDate) dates = dates_$ListBuild(rs.planningDate)
	}
	Do $$$AssertEquals(rows, lines, "one row per undelivered shipment line: "_lines)
	Do $$$AssertEquals(..Value("SELECT COUNT(DISTINCT shipmentId) FROM Contrast_Report.OutstandingShipments"), shipments, "the undelivered shipments: "_shipments)
	Set planning = ..Ws("planningDate")
	Do $$$AssertEquals($ListToString(dates), planning, "every row's planning date is the board's, "_$ZDate(planning, 3))
	Do $$$AssertEquals($ZDate(planning, 3), board.planningDate, "the board plans on the reference's date")
	Set id = "", differ = ""
	For {
		Set id = $Order(want(id), 1, head)
		Quit:id=""
		If $Get(got(id)) '= head Set differ = differ_$ListBuild(id_": "_$Get(got(id))_" not "_head) Continue
		Set part = ""
		For {
			Set part = $Order(want(id, part), 1, quantity)
			Quit:part=""
			Set:$Get(got(id, part))'=quantity differ = differ_$ListBuild(id_" "_part_": "_$Get(got(id, part))_" not "_quantity)
		}
	}
	Do $$$AssertEquals($ListToString(differ, "; "), "", "every shipment's supplier, dates, overdue flag and quantities are the reference's")
	Do $$$AssertEquals(..Value("SELECT COUNT(DISTINCT shipmentId) FROM Contrast_Report.OutstandingShipments WHERE overdue = 1"), ..Count(board.inbound, "pastCommitted"), "the overdue shipments are those past their promised date in the reference")
}

/// The items marked short today are the board's open shortages, and for each one the shipments the board's own
/// evidence lists as undelivered (the table "Undelivered shipments with" the item on the page) are the view's rows of
/// that item, each overdue exactly when the board says it is past its promised date, with the board's quantities.
Method TestAgainstBoard()
{
	Set generation = ..Ws("generation")
	Set open = "", rs = ..Rows("SELECT id, partId FROM Contrast_Data.ShortageEpisode WHERE workspaceId = ? AND generation = ? AND state <> 'resolved' ORDER BY partId", ..#WS, generation)
	Kill episode
	While rs.%Next() { Set open = open_$ListBuild(rs.partId), episode(rs.partId) = rs.id }
	Set marked = "", rs = ..Rows("SELECT DISTINCT itemId FROM Contrast_Report.OutstandingShipments WHERE itemShortToday = 1 ORDER BY itemId")
	While rs.%Next() { Set marked = marked_$ListBuild(rs.itemId) }
	Do $$$AssertTrue($ListLength(open) > 0, "the board has an open shortage")
	Set part = ""
	For {
		Set part = $Order(episode(part), 1, id)
		Quit:part=""
		If '$$$AssertStatusOK(##class(Contrast.Evidence).View(..#WS, generation, id, .evidence), "the board's evidence of "_part_" reads") Continue
		Kill board, view
		Set iter = evidence.inbound.%GetIterator()
		While iter.%GetNext(, .shipment) {
			Set quantity = 0, lines = shipment.lines.%GetIterator()
			While lines.%GetNext(, .line) { Set:line.partId=part quantity = quantity + line.quantity }
			Set board(shipment.shipmentId) = (+shipment.pastCommitted)_" "_quantity
		}
		Set rows = ..Rows("SELECT shipmentId, overdue, SUM(quantity) AS quantity FROM Contrast_Report.OutstandingShipments WHERE itemId = ? GROUP BY %EXACT(shipmentId), overdue", part)
		While rows.%Next() { Set view(rows.shipmentId) = rows.overdue_" "_(+rows.quantity) }
		Do $$$AssertEquals(..Pairs(.view), ..Pairs(.board), "the shipments with "_part_", their overdue flags and quantities are the board's")
		If part = ..#CANES Do $$$AssertEquals(..Count(evidence.inbound, ""), 10, "the board lists ten undelivered shipments of candy canes")
	}
	Do $$$AssertEquals($ListToString(marked), $ListToString(open), "the items marked short today are the board's open shortages")
}

/// One row per supplier of the product's records, each figure the shipments view's added up and, on a first start,
/// the reference's: the example supplier of the report's page, Cocoa Ridge Chocolatiers, has 20 outstanding shipments,
/// 8 of them overdue, 1,001 packs of candy canes outstanding, 440 of them overdue, its earliest promised date 3 Dec and
/// 8 days overdue at most. The contact fields are the supplier records' own.
Method TestSuppliers()
{
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Report.Suppliers"), ..Value("SELECT COUNT(*) FROM SC_Data.Supplier"), "one row per supplier")
	Do $$$AssertEquals(..Value("SELECT SUM(outstandingShipments) FROM Contrast_Report.Suppliers"), ..Value("SELECT COUNT(DISTINCT shipmentId) FROM Contrast_Report.OutstandingShipments"), "the outstanding shipments add up to the shipments view's")
	Do $$$AssertEquals(..Value("SELECT SUM(overdueShipments) FROM Contrast_Report.Suppliers"), ..Value("SELECT COUNT(DISTINCT shipmentId) FROM Contrast_Report.OutstandingShipments WHERE overdue = 1"), "the overdue shipments add up to the shipments view's")
	Do $$$AssertEquals(..Value("SELECT SUM(shortItemPacksOutstanding) FROM Contrast_Report.Suppliers"), +..Value("SELECT SUM(quantity) FROM Contrast_Report.OutstandingShipments WHERE itemShortToday = 1"), "the packs of items short today add up")
	Set rs = ..Rows("SELECT s.supplierId, s.primaryContact, s.primaryPhone, s.planningDate, p.primaryContact AS contact, p.primaryPhone AS phone FROM Contrast_Report.Suppliers s JOIN SC_Data.Supplier p ON p.uid = s.supplierId")
	Set differ = ""
	While rs.%Next() {
		Set:(rs.primaryContact'=rs.contact)||(rs.primaryPhone'=rs.phone) differ = differ_$ListBuild(rs.supplierId)
		Do $$$AssertEquals(rs.planningDate, ..Ws("planningDate"), rs.supplierId_"'s planning date is the board's")
	}
	Do $$$AssertEquals($ListToString(differ), "", "the contact fields are the supplier records' own")
	Quit:'..AsFirstStart()
	Set board = ..Reference("board.json")
	If '$$$AssertTrue($IsObject(board), "board.json is at "_..#REFERENCE) Quit
	Set planning = $ZDateH(board.planningDate, 3)
	Kill want
	Set iter = board.inbound.%GetIterator()
	While iter.%GetNext(, .shipment) {
		Set s = shipment.supplierId, promised = $ZDateH($Extract(shipment.committed, 1, 10), 3), late = (promised < planning)
		Set want(s, "out") = $Get(want(s, "out")) + 1, want(s, "over") = $Get(want(s, "over")) + late
		Set:(promised<$Get(want(s, "first"), promised+1)) want(s, "first") = promised
		Set:late&&((planning-promised)>$Get(want(s, "most"))) want(s, "most") = planning - promised
		Set lines = shipment.lines.%GetIterator()
		While lines.%GetNext(, .line) {
			Continue:line.part'=..#CANES
			Set want(s, "short") = $Get(want(s, "short")) + line.qty
			Set:late want(s, "shortLate") = $Get(want(s, "shortLate")) + line.qty
		}
	}
	Set rs = ..Rows("SELECT supplierId, outstandingShipments, overdueShipments, shortItemPacksOutstanding, shortItemPacksOverdue, earliestPromisedDate, mostDaysOverdue FROM Contrast_Report.Suppliers")
	Set differ = ""
	While rs.%Next() {
		Set s = rs.supplierId
		Set have = rs.outstandingShipments_" "_rs.overdueShipments_" "_rs.shortItemPacksOutstanding_" "_rs.shortItemPacksOverdue_" "_rs.earliestPromisedDate_" "_rs.mostDaysOverdue
		Set should = (+$Get(want(s, "out")))_" "_(+$Get(want(s, "over")))_" "_(+$Get(want(s, "short")))_" "_(+$Get(want(s, "shortLate")))_" "_$Get(want(s, "first"))_" "_(+$Get(want(s, "most")))
		Set:have'=should differ = differ_$ListBuild(s_": "_have_" not "_should)
	}
	Do $$$AssertEquals($ListToString(differ, "; "), "", "every supplier's figures are the reference's")
	Set rs = ..Rows("SELECT supplierName, outstandingShipments, overdueShipments, shortItemPacksOutstanding, shortItemPacksOverdue, earliestPromisedDate, mostDaysOverdue FROM Contrast_Report.Suppliers WHERE supplierId = ?", ..#EXAMPLESUPPLIER)
	If '$$$AssertTrue(rs.%Next(), "the example supplier has a row") Quit
	Do $$$AssertEquals(rs.supplierName_": "_rs.outstandingShipments_" "_rs.overdueShipments_" "_rs.shortItemPacksOutstanding_" "_rs.shortItemPacksOverdue_" "_$ZDate(rs.earliestPromisedDate, 3)_" "_rs.mostDaysOverdue, "Cocoa Ridge Chocolatiers: 20 8 1001 440 2026-12-03 8", "the report page's expected result")
}

/// The board's list "Late deliveries by supplier", as its plan stored it, says what the suppliers view says:
/// each supplier's shipments still on the way are its outstanding shipments and those past their promised date its
/// overdue shipments, and the row of all suppliers holds the views' totals, a supplier with no delivered shipment
/// included. The list counts the engine's own flags on the undelivered shipments it plans with, and the view works the
/// same rule out from the product's tables, so the two agree in any state of the base workspace once its plan is made.
Method TestBoardListAgrees()
{
	Set list = ..Value("SELECT bySupplier FROM Contrast_Data.BoardFigure WHERE workspaceId = ? AND figureId = 'supplier_on_time'", ..#WS)
	If '$$$AssertTrue(list '= "", "the board's plan stored the list") Quit
	Set list = ##class(%DynamicObject).%FromJSON(list)
	Kill view
	Set rs = ..Rows("SELECT supplierId, outstandingShipments, overdueShipments FROM Contrast_Report.Suppliers")
	While rs.%Next() { Set view(rs.supplierId) = rs.outstandingShipments_" "_rs.overdueShipments }
	Set differ = "", rows = list.rows.%GetIterator()
	While rows.%GetNext(, .row) {
		Set got = row.inTransit_" "_row.overdueShipments
		Set:got'=$Get(view(row.supplierId)) differ = differ_$ListBuild(row.supplierId_": "_got_" not "_$Get(view(row.supplierId)))
	}
	Do $$$AssertEquals($ListToString(differ, "; "), "", "each supplier's shipments still on the way and those past their promised date are the view's outstanding and overdue shipments")
	Do $$$AssertEquals(list.all.inTransit_" "_list.all.overdueShipments, (+..Value("SELECT SUM(outstandingShipments) FROM Contrast_Report.Suppliers"))_" "_(+..Value("SELECT SUM(overdueShipments) FROM Contrast_Report.Suppliers")), "all suppliers: the views' totals")
	Do $$$AssertTrue(list.all.overdueShipments > 0, "some shipments are past their promised date: "_list.all.overdueShipments)
}

/// Overdue is reckoned against the board's planning date, never a clock: every row is overdue exactly when its
/// promised date is before the planning date, its days overdue are the days between them, and neither view's
/// definition names a function that reads the date or the time.
Method TestPlanningDateNotClock()
{
	Set rs = ..Rows("SELECT COUNT(*) AS n FROM Contrast_Report.OutstandingShipments WHERE (overdue = 1 AND NOT (promisedDate < planningDate)) OR (overdue = 0 AND promisedDate < planningDate) OR (overdue = 1 AND daysOverdue <> DATEDIFF('dd', promisedDate, planningDate)) OR (overdue = 0 AND daysOverdue <> 0)")
	Do $$$AssertTrue(rs.%Next() && (rs.n = 0), "every row's overdue flag and days follow its promised date and the planning date")
	For class = "Contrast.Report.OutstandingShipments", "Contrast.Report.Suppliers" {
		Set query = $ZConvert(##class(%Dictionary.CompiledClass).%OpenId(class).ViewQuery, "U")
		For clock = "CURRENT_DATE", "CURRENT_TIMESTAMP", "GETDATE", "GETUTCDATE", "NOW(", "SYSDATE", "CURDATE", "CURTIME", "$HOROLOG", "$ZTIMESTAMP" {
			Do $$$AssertTrue(query '[ clock, class_" reads no clock: no "_clock)
		}
	}
}

/// The account exists only while a password is given: with none there is no user and no role; with one, the user
/// holds the report's role and no other, enabled, and the role holds exactly its two resources. The start's own
/// setting is applied again at the end.
Method TestOnlyWithPassword()
{
	Try {
		Do $$$AssertStatusOK(##class(Contrast.Report.Account).Apply(""), "applied with no password")
		Do $$$AssertNotTrue(##class(Contrast.Report.Account).Exists(), "no account without a password")
		Do $$$AssertNotTrue(..SecurityExists("Users", "contrast_report"), "no user contrast_report")
		Do $$$AssertNotTrue(..SecurityExists("Roles", "Contrast_ReportRole"), "no role Contrast_ReportRole")
		Do $$$AssertStatusOK(##class(Contrast.Report.Account).Apply(..Throwaway()), "applied with a password")
		Do $$$AssertTrue(##class(Contrast.Report.Account).Exists(), "the account exists with a password")
		Do ..Security("Users", "contrast_report", .user), ..Security("Roles", "Contrast_ReportRole", .role)
		Do $$$AssertEquals($Get(user("Roles")), "Contrast_ReportRole", "the user holds the report's role and no other")
		Do $$$AssertEquals($Get(user("Enabled")), 1, "the user is enabled")
		Do $$$AssertEquals(..Sorted($Get(role("Resources"))), "%DB_SC:R,%Service_SQL:U", "the role reads the database and uses the SQL service, nothing more")
		Do $$$AssertEquals($Get(role("GrantedRoles")), "", "the role is granted no other role")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran")
	}
	Do $$$AssertStatusOK(##class(Contrast.Report.Account).AtStart(), "the start's own setting applied again")
}

/// In demo mode no account is made whatever the password, and one that exists is removed.
Method TestNoneInDemo()
{
	Try {
		Do $$$AssertStatusOK(##class(Contrast.Report.Account).Apply(..Throwaway()), "the account made")
		Do $$$AssertStatusOK(##class(Contrast.Report.Account).ApplySetting(..Throwaway(), "1"), "applied in demo mode with a password")
		Do $$$AssertNotTrue(##class(Contrast.Report.Account).Exists(), "no account in demo mode")
		Do $$$AssertNotTrue(..SecurityExists("Roles", "Contrast_ReportRole"), "no role in demo mode")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran")
	}
	Do $$$AssertStatusOK(##class(Contrast.Report.Account).AtStart(), "the start's own setting applied again")
}

/// A user of the account's name that is not Contrast's is always left as it is: a password is refused, saying so, and
/// with no password the call succeeds and removes nothing, so a default start never fails on it.
Method TestNotOurs()
{
	Set saved = ##class(Contrast.Report.Account).Exists()
	Try {
		Do $$$AssertStatusOK(##class(Contrast.Report.Account).Apply(""), "no account to start from")
		Do $$$AssertStatusOK(..MakeForeign(), "a user contrast_report of someone else's made")
		Set sc = ##class(Contrast.Report.Account).Apply(..Throwaway())
		Do $$$AssertStatusNotOK(sc, "the account is refused")
		Do $$$AssertEquals($SYSTEM.Status.GetErrorText(sc), "ERROR #5001: the user contrast_report exists and is not Contrast's: rename or delete it in the Management Portal (System Administration > Security > Users)", "the detail names the user")
		Do $$$AssertTrue(..SecurityExists("Users", "contrast_report"), "the other user is still there")
		Do $$$AssertStatusOK(##class(Contrast.Report.Account).Apply(""), "with no password the call succeeds")
		Do $$$AssertTrue(..SecurityExists("Users", "contrast_report"), "and the other user is still there")
		Do $$$AssertNotTrue(##class(Contrast.Report.Account).Exists(), "and no account of ours exists")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran")
	}
	Do $$$AssertStatusOK(..DropForeign(), "the other user removed")
	Do $$$AssertStatusOK(##class(Contrast.Report.Account).AtStart(), "the start's own setting applied again")
}

/// What the account may do, as SQL's own privilege check answers for it: read the two views; not read any table or
/// view of the product, of Contrast (the cubes' listings included) or of Interoperability; not insert, update or delete
/// in the views; not run any procedure of the product or of Contrast, nor any that a user with no role may not. The sign-in
/// through the published port, and what it is refused there, is the report's port check
/// (<code>scripts/checks/lib/skeleton/report-port.sh</code>).
Method TestPrivileges()
{
	Try {
		Do $$$AssertStatusOK(##class(Contrast.Report.Account).Apply(..Throwaway()), "the account made")
		For view = "Contrast_Report.OutstandingShipments", "Contrast_Report.Suppliers" {
			Do $$$AssertTrue(..May(view, "s", 3), "may read "_view)
			For action = "i", "u", "d" {
				Do $$$AssertNotTrue(..May(view, action, 3), "may not "_$Case(action, "i": "insert into ", "u": "update ", : "delete from ")_view)
			}
		}
		Set allowed = "", rs = ..Rows("SELECT TABLE_SCHEMA, TABLE_NAME, TABLE_TYPE FROM INFORMATION_SCHEMA.TABLES WHERE TABLE_SCHEMA %STARTSWITH 'SC_' OR TABLE_SCHEMA %STARTSWITH 'Contrast_' OR TABLE_SCHEMA %STARTSWITH 'Ens'")
		Set tables = 0
		While rs.%Next() {
			Set name = rs.%GetData(1)_"."_rs.%GetData(2), tables = tables + 1
			Continue:$ListFind($ListFromString($Parameter("Contrast.Report.Account", "VIEWS")), name)
			Set:..May(name, "s", $Select(rs.%GetData(3) = "VIEW": 3, 1: 1)) allowed = allowed_$ListBuild(name)
		}
		Do $$$AssertTrue(tables > 50, "the namespace's tables and views were listed: "_tables)
		Do $$$AssertEquals($ListToString(allowed), "", "may read no other table or view of the product, of Contrast or of Interoperability")
		// IRIS's privilege check answers yes for some of the system's own procedures (of the % packages, Interoperability
		// and INFORMATION_SCHEMA) for every user, also one with no role at all; the account may run none beyond those, and
		// none of the product's or Contrast's.
		Do $$$AssertStatusOK(..MakeBare(), "a user with no role made for the comparison")
		Set beyond = "", own = "", procs = 0, rs = ..Rows("SELECT ROUTINE_SCHEMA, ROUTINE_NAME FROM INFORMATION_SCHEMA.ROUTINES")
		While rs.%Next() {
			Set procs = procs + 1, name = rs.%GetData(1)_"."_rs.%GetData(2)
			Continue:'$SYSTEM.SQL.Security.CheckPrivilege("contrast_report", 9, name, "e", "SC")
			Set:($Extract(name, 1, 3)="SC_")||($Extract(name, 1, 9)="Contrast_") own = own_$ListBuild(name)
			Set:'$SYSTEM.SQL.Security.CheckPrivilege(..#BARE, 9, name, "e", "SC") beyond = beyond_$ListBuild(name)
		}
		Do $$$AssertTrue(procs > 0, "the namespace's procedures were listed: "_procs)
		Do $$$AssertEquals($ListToString(own), "", "may run none of the product's or Contrast's procedures")
		Do $$$AssertEquals($ListToString(beyond), "", "may run no procedure that a user with no role may not")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran")
	}
	Do $$$AssertStatusOK(..DropBare(), "the user with no role removed")
	Do $$$AssertStatusOK(##class(Contrast.Report.Account).AtStart(), "the start's own setting applied again")
}

/// The user with no role that <method>TestPrivileges</method> compares the account with.
Parameter BARE = "contrast_report_bare";

/// Makes <parameter>BARE</parameter>: no role, a throwaway password, marked as Contrast's for the length of one test.
ClassMethod MakeBare() As %Status
{
	Set password = ..Throwaway()
	New $Namespace
	Set $Namespace = "%SYS"
	Quit:##class(Security.Users).Exists(..#BARE) $$$OK
	Quit ##class(Security.Users).Create(..#BARE, "", password, "No role (Contrast test)", "", "", "", 0, 0, "Contrast: a user with no role, for one test")
}

/// Removes <parameter>BARE</parameter>.
ClassMethod DropBare() As %Status
{
	New $Namespace
	Set $Namespace = "%SYS"
	Quit:'##class(Security.Users).Exists(..#BARE) $$$OK
	Quit ##class(Security.Users).Delete(..#BARE)
}

/// Whether contrast_report holds the SQL privilege <var>action</var> (s, i, u, d) on <var>name</var>, a table
/// (<var>type</var> 1) or a view (3).
ClassMethod May(name As %String, action As %String, type As %Integer) As %Boolean
{
	Quit ''$SYSTEM.SQL.Security.CheckPrivilege("contrast_report", type, name, action, "SC")
}

/// Whether the base workspace is as a first start leaves it; when not, says the test is skipped and returns 0.
Method AsFirstStart() As %Boolean
{
	If (..Ws("revision") '= 0) || (..Value("SELECT COUNT(*) FROM Contrast_Data.Receipt WHERE workspaceId = ?", ..#WS) '= 0) {
		Do $$$AssertSkipped("the base workspace is no longer as a first start leaves it (revision "_..Ws("revision")_")")
		Quit 0
	}
	Quit 1
}

/// A password for one test: 24 letters and digits from the system's generator, never printed.
ClassMethod Throwaway() As %String
{
	Quit ##class(Contrast.Stage.Code).Random(24, "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789")
}

/// Makes a user contrast_report whose comment is not Contrast's, with no role.
ClassMethod MakeForeign() As %Status
{
	Set password = ..Throwaway()
	New $Namespace
	Set $Namespace = "%SYS"
	Quit ##class(Security.Users).Create("contrast_report", "", password, "Someone else's", "", "", "", 0, 1, "A user of someone else's")
}

/// Removes the user <method>MakeForeign</method> made, when it is there and not Contrast's.
ClassMethod DropForeign() As %Status
{
	New $Namespace
	Set $Namespace = "%SYS"
	Quit:'##class(Security.Users).Exists("contrast_report") $$$OK
	Do ##class(Security.Users).Get("contrast_report", .props)
	Quit:$Get(props("Comment"))'="A user of someone else's" $$$OK
	Quit ##class(Security.Users).Delete("contrast_report")
}

/// Whether a user or role (<var>kind</var> Users or Roles) exists.
ClassMethod SecurityExists(kind As %String, name As %String) As %Boolean
{
	New $Namespace
	Set $Namespace = "%SYS"
	Quit $ClassMethod("Security."_kind, "Exists", name)
}

/// The properties of a user or role.
ClassMethod Security(kind As %String, name As %String, Output props)
{
	New $Namespace
	Set $Namespace = "%SYS"
	Kill props
	Do $ClassMethod("Security."_kind, "Get", name, .props)
}

/// A comma-separated list sorted.
ClassMethod Sorted(text As %String) As %String
{
	Kill sorted
	For i = 1:1:$Length(text, ",") { Set:$Piece(text, ",", i)'="" sorted($Piece(text, ",", i)) = "" }
	Set out = "", key = ""
	For { Set key = $Order(sorted(key)) Quit:key=""  Set out = out_$Select(out = "": "", 1: ",")_key }
	Quit out
}

/// The first-level keys of an array, comma-separated.
ClassMethod Keys(ByRef array) As %String
{
	Set out = "", key = ""
	For { Set key = $Order(array(key)) Quit:key=""  Set out = out_$Select(out = "": "", 1: ",")_key }
	Quit out
}

/// The first-level keys and values of an array, "key=value" separated by semicolons.
ClassMethod Pairs(ByRef array) As %String
{
	Set out = "", key = ""
	For { Set key = $Order(array(key), 1, value) Quit:key=""  Set out = out_$Select(out = "": "", 1: "; ")_key_"="_value }
	Quit out
}

/// How many entries of a dynamic array there are, or with <var>flag</var> how many have that key true.
ClassMethod Count(array As %DynamicArray, flag As %String) As %Integer
{
	Set n = 0, iter = array.%GetIterator()
	While iter.%GetNext(, .item) { Set:(flag="")||item.%Get(flag) n = n + 1 }
	Quit n
}

/// A reference file the harness copied in, or "".
ClassMethod Reference(name As %String) As %DynamicObject
{
	If '##class(%File).Exists(..#REFERENCE_name) Quit ""
	Set stream = ##class(%Stream.FileCharacter).%New()
	Set stream.TranslateTable = "UTF8"
	Do stream.LinkToFile(..#REFERENCE_name)
	Quit ##class(%DynamicObject).%FromJSON(stream)
}

/// A column of the base workspace's row.
ClassMethod Ws(column As %String) As %String
{
	Quit ..Value("SELECT "_column_" FROM Contrast_Data.Workspace WHERE id = ?", ..#WS)
}

/// The rows of a statement, failing loudly when it fails.
ClassMethod Rows(sql As %String, args...) As %SQL.StatementResult
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$SQLError, rs.%SQLCODE, sql_": "_rs.%Message))
	Quit rs
}

/// The first column of the first row of <var>sql</var>, or "".
ClassMethod Value(sql As %String, args...) As %String
{
	Set rs = ..Rows(sql, args...)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

}
