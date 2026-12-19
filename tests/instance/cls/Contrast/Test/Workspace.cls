/// <p><b>In short.</b> Proves the workspace routes and the operator's retry of a hand-off, through the gateway as the
/// page calls them. <code>scripts/checks/run.sh</code> runs each test method on the fixture its row of the id table
/// names. It never sends a request but through <method>Call</method>, and every test but
/// <method>TestNotReadyBeforeData</method>, <method>TestRefreshPublished</method>, <method>TestReset</method> and
/// <method>TestResetReplay</method> leaves the instance in F1's state as it found it.</p>
/// Tests of the workspace routes and of the operator's retry of a hand-off, through the gateway as the page calls
/// them.
/// <p><method>Call</method> is the one way these tests send a request: it sets the change marker, an
/// <code>Idempotency-Key</code>, an <code>X-Contrast-Generation</code>, a visitor cookie and a JSON body when a test
/// asks for them.</p>
/// <p>Every test but <method>TestNotReadyBeforeData</method>, <method>TestRefreshPublished</method>,
/// <method>TestReset</method> and <method>TestResetReplay</method> needs an instance in F1's state and leaves it as it
/// found it. The two reset tests move the base workspace to its next generation for good, so they run last, after
/// every test that reads F1's first generation, or on an F1 of their own. <method>TestInfoOtherWorkspace</method> and the retry tests write their own workspace rows and remove them.
/// <method>TestWorkspaceSwitches</method>, <method>TestInfoOtherWorkspace</method> and <method>TestTagSwitches</method>
/// change settings for their time, and the other tag tests change one part of the body (the base workspace's AI
/// preference, the weather service's last report, the stored readiness answer), each putting it back after.
/// <method>TestRefreshPublished</method> ships one order in the product for its time and publishes twice, so the
/// base workspace's plan moves on by two revisions to a plan with F1's digest again: it needs an F1 of its own, or
/// runs after every test that reads F1's first plan.
/// <method>TestWorkspaceHumidity</method> makes the weather service's first report with its test pass when none has
/// been made, which needs <code>CONTRAST_TEST_MODE=1</code>. <method>TestNotReadyBeforeData</method> needs an instance
/// whose first start stopped before stage <code>data</code> was done.
/// The quota tests make their own visitors' workspaces, lower the limits' settings for their time and put everything
/// back. They call the methods as a route does, so they run on a demo start with <code>CONTRAST_TEST_MODE=1</code>:
/// there <method>TestQuota</method> checks every limit, and on a local install that nothing is limited;
/// <method>TestQuotaAtOnce</method>, <method>TestQuotaRollback</method> and <method>TestQuotaMidnight</method> are
/// skipped on a local install. The visitor tests (<method>TestDemoCreate</method>, <method>TestDemoResolve</method>,
/// <method>TestRateLimit</method>, <method>TestVisitorReservesNoLot</method>,
/// <method>TestVisitorExpiredBeforeCreate</method>, <method>TestVisitorAtOnce</method>) call the routes through the
/// gateway with a client address in <code>X-Forwarded-For</code>, as the demo's edge writes it, on a demo start with
/// test mode; they make their own visitors, raise the limits on new visitors for their time and remove what they made.
/// On a local install they are skipped.</p>
Class Contrast.Test.Workspace Extends %UnitTest.TestCase
{

/// The ids of the sentences the page always shows on Friday, in order.
Parameter NOTICES = "friday_snapshot,material_ready_not_a_promise,expected_not_stock,priority_rule";

/// The next attempt of the tests' hand-off rows: no worker pass reaches it, so none of them is ever claimed.
Parameter PARKED = "2999-12-31 00:00:00";

/// The settings of the limits, which the quota tests lower for their time and put back.
Parameter QUOTASETTINGS = "CONTRAST_MAX_ISSUES_PER_WORKSPACE,CONTRAST_MAX_OPEN_VISITOR_ISSUES,CONTRAST_MAX_VISITOR_ISSUES_PER_DAY,CONTRAST_MAX_ANALYSES_PER_WORKSPACE,CONTRAST_MAX_EVENTS_PER_GENERATION,CONTRAST_MAX_RELEASES_PER_GENERATION,CONTRAST_MAX_VISITOR_TASKS_PER_DAY,CONTRAST_MAX_RESETS_PER_HOUR";

/// A UTC date no visitor's request is charged to, and the date after it, for the daily limits' tests.
Parameter QUOTADATE = "1999-12-31";

Parameter QUOTANEXT = "2000-01-01";

/// Every field of the answer of <code>GET /workspace</code>, in order.
Parameter INFOFIELDS = "context,mode,scenarios,rules,ai,humidity,switches,simulatedEvents,startOrderId,links,limits,notices,parts";

/// AC-16's figures on F1: <code>GET /workspace</code> answers 200 with every field, the base workspace's context, the
/// rules in force, the scenario <code>friday</code> only, the start order, the engine version 1.0.0, no humidity
/// before the weather service has reported and its status after, no switch away from its default, the dashboard and
/// the product's worklist linked, and the four notices. It writes nothing.
Method TestWorkspaceInfo()
{
	Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen("base")
	If '$$$AssertTrue($IsObject(row), "the base workspace exists") Quit
	Set before = ..Footprint()
	If '..Expect("GET", "/workspace", , , 200, .info, .headers) Quit
	Do $$$AssertEquals(..Keys(info), $Replace(..#INFOFIELDS, ",links,", ",links,dashboardSignIn,worklistSignIn,"), "the answer's fields, in order: a local install whose dashboard and worklist are linked carries their sign-ins")
	Do $$$AssertEquals(info.context.%ToJSON(), ##class(Contrast.Workspace).Context("base").%ToJSON(), "context is the base workspace's")
	// The plan in force is the row's, whatever tests before this one on the same instance planned: on a fresh F1 that
	// is pl-1-1.
	Do $$$AssertEquals(info.context.workspaceId_" "_info.context.planId_" "_info.context.readOnly, "base pl-"_row.generation_"-"_row.planRevision_" 0", "the base workspace, its plan in force, writable")
	Do $$$AssertEquals(info.context.planId, row.currentPlanId, "the plan in force is the workspace row's")
	Do $$$AssertEquals(info.mode, "local", "mode local")
	Do $$$AssertEquals(info.scenarios.%ToJSON(), "[""friday""]", "scenarios lists friday only")

	Set rules = info.rules
	Do $$$AssertEquals(..Keys(rules), "priorityRule,shelfLifeDays,shelfLifeLastDay,overdueBasis,timeZone,boundaryForPlanningDate,engineVersion", "the rules' fields")
	Do $$$AssertEquals(rules.shelfLifeLastDay, "too_soon", "the last day of the shelf life is too soon by default")
	Do $$$AssertEquals(rules.priorityRule_" "_rules.shelfLifeDays_" "_rules.overdueBasis_" "_rules.timeZone, "committed_placed_id 21 past_committed America/New_York", "the default rules")
	Do $$$AssertEquals(rules.%GetTypeOf("shelfLifeDays"), "number", "shelfLifeDays is a number")
	Do $$$AssertEquals(rules.boundaryForPlanningDate, $ZDate(row.planningDate + row.shelfLifeDays, 3), "the boundary is the planning date plus the shelf life")
	Do $$$AssertEquals(rules.boundaryForPlanningDate, "2027-01-01", "the boundary on F1")
	Do $$$AssertEquals(rules.engineVersion, "1.0.0", "engineVersion 1.0.0")
	Do $$$AssertEquals(rules.engineVersion, $Get(^Contrast.Config("engineVersion")), "engineVersion as the installation recorded it")

	Do ##class(Contrast.Health).ReadyMode(.detail, .figures, .mode)
	Do $$$AssertEquals(..Keys(info.ai), "effectiveMode,fallbackReason,preference", "the ai fields")
	Do $$$AssertEquals(info.ai.effectiveMode_" "_info.ai.fallbackReason, mode.aiMode_" "_mode.aiFallbackReason, "ai as readiness check mode gives it")
	Do $$$AssertEquals(info.ai.effectiveMode_" "_info.ai.fallbackReason, "rules no_key", "rules mode with no key on F1")
	Do $$$AssertEquals(info.ai.preference, row.aiPreference, "the workspace's preference")
	If $Get(^Contrast.Weather("reportedAt")) = "" {
		Do $$$AssertEquals(info.%GetTypeOf("humidity"), "null", "humidity is null before the weather service has reported")
	} Else {
		Set h = ##class(Contrast.Weather.Status).Header("base")
		Do $$$AssertEquals(info.humidity.%ToJSON(), $Select($IsObject(h): h.%ToJSON(), 1: ""), "humidity is the weather status once the service has reported")
	}
	Do $$$AssertEquals(info.switches.%ToJSON(), "[]", "no switch away from its default")
	Do $$$AssertEquals(info.simulatedEvents.%ToJSON(), "[]", "no simulated event on Friday")
	Do $$$AssertEquals(info.startOrderId, "ee05a91c-f442-4a86-847b-0d0cd7c277d9", "the start order")
	Do $$$AssertEquals(info.links.lotApiExample, "/contrast/api/v1/lots/next?part=PART004&quantity=1", "the lot API example")
	If ##class(Contrast.API.Workspace).DashboardAnswers(##class(Contrast.Health).Stored(1)) {
		Do $$$AssertEquals(info.links.biDashboard, "/contrast/bi/_DeepSee.UserPortal.DashboardViewer.zen?DASHBOARD=Contrast/Warehouse.dashboard", "the dashboard on a local install, once check bi has passed")
	} Else {
		Do $$$AssertEquals(info.links.%GetTypeOf("biDashboard"), "null", "no dashboard link while check bi has not passed")
	}
	Do $$$AssertEquals(info.links.worklist, "/csp/sc/EnsPortal.WFWorklist.zen?$NAMESPACE=SC", "the product's worklist on a local install")
	Do $$$AssertEquals(info.links.worklist, ##class(Contrast.API.Workspace).Worklist(), "in this namespace's web application")
	Do $$$AssertEquals(info.%GetTypeOf("limits"), "null", "no limits outside a visitor workspace")
	Set notices = ""
	Set iter = info.notices.%GetIterator()
	While iter.%GetNext(, .id) { Set notices = notices_$Select(notices = "": "", 1: ",")_id }
	Do $$$AssertEquals(notices, ..#NOTICES, "the four notices")
	Do ..AssertParts(info.parts)
	Do $$$AssertEquals(..Footprint(), before, "the call wrote nothing")
}

/// The workspace's ingredients in the answer of <code>GET /workspace</code>: on F1 the sixteen parts of the supplied
/// data, PART001 to PART016 in order, each with its id and its name as the product holds it.
Method AssertParts(parts As %DynamicArray)
{
	If '$$$AssertEquals($Select($IsObject(parts): parts.%Size(), 1: -1), 16, "sixteen ingredients") Quit
	Set ids = "", same = 1, iter = parts.%GetIterator()
	While iter.%GetNext(, .part) {
		Set ids = ids_$Select(ids = "": "", 1: ",")_part.partId
		If ..Keys(part) '= "partId,partName" Set same = 0 Do $$$LogMessage("fields of "_part.%ToJSON())
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT name FROM SC_Data.Product WHERE uid = ? AND type = 'Part'", part.partId)
		If '(rs.%Next() && (rs.%GetData(1) = part.partName) && (part.partName '= "")) Set same = 0 Do $$$LogMessage("name of "_part.%ToJSON())
	}
	Set want = ""
	For i = 1:1:16 { Set want = want_$Select(i = 1: "", 1: ",")_"PART"_$Translate($Justify(i, 3), " ", "0") }
	Do $$$AssertEquals(ids, want, "the ingredients by part id")
	Do $$$AssertTrue(same, "each with its id and its name as the product holds it")
}

/// A fallback switch away from its default is listed in <code>switches</code> with its value, in the order check
/// <code>mode</code> lists them, and the effective AI mode follows the switch. The settings are put back after.
Method TestWorkspaceSwitches()
{
	Set saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_AI_MODE,CONTRAST_WEATHER_SOURCE")
	Try {
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_WEATHER_SOURCE", "off")
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_AI_MODE", "rules")
		If ..Expect("GET", "/workspace", , , 200, .info) {
			Do $$$AssertEquals(info.switches.%ToJSON(), "[{""name"":""CONTRAST_AI_MODE"",""value"":""rules""},{""name"":""CONTRAST_WEATHER_SOURCE"",""value"":""off""}]", "two switches with their values, in order")
			Do $$$AssertEquals(info.ai.effectiveMode_" "_info.ai.fallbackReason, "rules switched_off", "the AI switched off")
		}
	} Catch ex {
		Do $$$AssertFailure("TestWorkspaceSwitches raised "_ex.DisplayString())
	}
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	If ..Expect("GET", "/workspace", , , 200, .info) {
		Do $$$AssertEquals(info.switches.%ToJSON(), "[]", "none once the settings are back")
	}
}

/// <code>ai</code> is the AI mode in force for the request's workspace, judged in this order: the installation's
/// switch, then a missing provider, model or key, then the workspace's own preference. With no key set and the switch
/// on, the answer is <code>rules</code> for <code>no_key</code>, even with the base workspace's preference
/// <code>rules</code>; with the switch off it is <code>switched_off</code>, whatever else holds. Each time it is what
/// <method>Contrast.AI.Proposal:EffectiveMode</method> gives for the base workspace. The settings and the preference
/// are put back after.
Method TestWorkspaceAi()
{
	Set saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_AI_MODE")
	Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen("base")
	If '$$$AssertTrue($IsObject(row), "the base workspace exists") Quit
	Set was = row.aiPreference
	Kill row
	Try {
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_AI_MODE", "live")
		&sql(UPDATE Contrast_Data.Workspace SET aiPreference = 'rules' WHERE id = 'base')
		If ..Expect("GET", "/workspace", , , 200, .info) {
			Set mode = ##class(Contrast.AI.Proposal).EffectiveMode("base", .reason)
			Do $$$AssertEquals(info.ai.effectiveMode_" "_info.ai.fallbackReason, mode_" "_reason, "the switch on, the preference rules: the mode in force for the workspace")
			If $SYSTEM.Util.GetEnviron("CONTRAST_AI_KEY") = "" {
				Do $$$AssertEquals(info.ai.effectiveMode_" "_info.ai.fallbackReason, "rules no_key", "no key set: no_key, judged before the workspace's preference")
			} Else {
				Do $$$LogMessage("a key is set on this start, so the no_key case is not reached here")
			}
			Do $$$AssertEquals(info.ai.preference, "rules", "the workspace's own preference")
		}
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_AI_MODE", "rules")
		If ..Expect("GET", "/workspace", , , 200, .info) {
			Do $$$AssertEquals(info.ai.effectiveMode_" "_info.ai.fallbackReason, "rules switched_off", "the switch off: switched_off, judged first")
		}
	} Catch ex {
		Do $$$AssertFailure("TestWorkspaceAi raised "_ex.DisplayString())
	}
	&sql(UPDATE Contrast_Data.Workspace SET aiPreference = :was WHERE id = 'base')
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
}

/// <code>ai</code> follows the request's own workspace past the installation's checks: with the switch on and a
/// provider, a model and a key set, a workspace whose preference is <code>rules</code> answers <code>rules</code>
/// <code>switched_off</code> while the base workspace, and so the readiness check's mode, is not switched off; and a
/// workspace whose preference is <code>live</code> answers what <method>Contrast.AI.Proposal:EffectiveMode</method>
/// gives for it, not switched off, while the base workspace's preference <code>rules</code> switches the readiness
/// check's mode off. No provider is called. It needs a start with <code>CONTRAST_AI_KEY</code> set (a placeholder,
/// never a real key); without one it is skipped. The provider and model are set to the test double when the start
/// has none; the settings and both preferences are put back after.
Method TestWorkspaceAiPreference()
{
	If $SYSTEM.Util.GetEnviron("CONTRAST_AI_KEY") = "" {
		Do $$$AssertSkipped("no CONTRAST_AI_KEY on this start: the workspace's preference is reached only past the key's check")
		Quit
	}
	Set saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_AI_MODE,CONTRAST_AI_PROVIDER,CONTRAST_AI_MODEL")
	Set ws = "t-wsp-ai-"_$Job, was = ..Column("SELECT aiPreference FROM Contrast_Data.Workspace WHERE id = 'base'")
	Do ..Clean(ws)
	Try {
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_AI_MODE", "live")
		If ##class(Contrast.Setup).Setting("CONTRAST_AI_PROVIDER") = "" Do ##class(Contrast.Test.API).PutSetting("CONTRAST_AI_PROVIDER", "stub")
		If ##class(Contrast.Setup).Setting("CONTRAST_AI_MODEL") = "" Do ##class(Contrast.Test.API).PutSetting("CONTRAST_AI_MODEL", "stub-ranker")
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 0)
		Set base = ##class(Contrast.Data.Workspace).KeyIdxOpen("base")
		Set plan = ##class(Contrast.Data.PlanRun).KeyIdxOpen("base", base.currentPlanId).%ConstructClone()
		Set plan.workspaceId = ws, plan.id = "pl-1-1", plan.generation = 1
		$$$ThrowOnError(plan.%Save())
		Kill base, plan
		For case = 1, 2 {
			Set mine = $Select(case = 1: "rules", 1: "live"), theirs = $Select(case = 1: "live", 1: "rules")
			&sql(UPDATE Contrast_Data.Workspace SET aiPreference = :mine WHERE id = :ws)
			&sql(UPDATE Contrast_Data.Workspace SET aiPreference = :theirs WHERE id = 'base')
			Do ##class(Contrast.Health).ReadyMode(.detail, .figures, .mode)
			Set ready = mode.aiMode_" "_mode.aiFallbackReason
			Set info = ##class(Contrast.API.Workspace).Info(ws, {"workspaceId": (ws)})
			Set got = info.ai.effectiveMode_" "_info.ai.fallbackReason
			Set name = "this workspace "_mine_", the base workspace "_theirs
			Do $$$AssertEquals(info.ai.preference, mine, name_": the workspace's own preference")
			If case = 1 {
				Do $$$AssertEquals(got, "rules switched_off", name_": switched off by this workspace's preference")
				Do $$$AssertTrue(mode.aiFallbackReason '= "switched_off", name_": the readiness check's mode is not switched off: "_ready)
			} Else {
				Set want = ##class(Contrast.AI.Proposal).EffectiveMode(ws, .reason)
				Do $$$AssertEquals(got, want_" "_reason, name_": the mode in force for this workspace")
				Do $$$AssertTrue(info.ai.fallbackReason '= "switched_off", name_": not switched off: "_got)
				Do $$$AssertEquals(ready, "rules switched_off", name_": the readiness check's mode is switched off by the base workspace")
			}
			Do $$$AssertTrue(got '= ready, name_": the route's mode is this workspace's, not the readiness check's")
		}
	} Catch ex {
		Do $$$AssertFailure("TestWorkspaceAiPreference raised "_ex.DisplayString())
	}
	&sql(UPDATE Contrast_Data.Workspace SET aiPreference = :was WHERE id = 'base')
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	Do ..Clean(ws)
}

/// <code>POST /workspace</code> on a demo start, through the gateway as the page calls it, from a client address the edge would give. A
/// request with no cookie becomes a new visitor: <code>201</code> with <code>created</code> true, the visitor's id and
/// its <code>friday</code> workspace's context, the cookie <code>contrast_visitor</code> with its attributes (the token
/// 43 base64url characters, never in the body), the day's <code>visits</code> one more. The same cookie again is
/// answered <code>200</code> with the same visitor and no new cookie, and its workspace made again when it is missing.
/// An expired visitor's cookie, a workspace past its lifetime, and a visitor whose row still reads active past its
/// <code>expiresAt</code> give a new visitor. A request with no client address
/// is refused as a quota of new visitors, with the sentence that says why, no cookie and no visitor written. A workspace
/// route with no cookie answers <code>401 visitor_required</code>. No log line holds the token. On a local install it is
/// skipped.
Method TestDemoCreate()
{
	If ##class(Contrast.Setup).Setting("CONTRAST_DEMO") '= "1" {
		Do $$$AssertSkipped("this start is not a demo start")
		Quit
	}
	Set saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_NEW_VISITORS_PER_ADDRESS_HOUR,CONTRAST_NEW_VISITORS_PER_HOUR,CONTRAST_MAX_VISITORS"), made = ""
	Try {
		Do ..Room()
		Set today = $ZDate($ZTimeStamp, 3), visits = +$Get(^Contrast.Count("visits", today))
		If '..Expect("POST", "/workspace", {"X-Contrast-Request": "1", "X-Forwarded-For": "198.51.100.81"}, , 201, .answer, .got) Quit
		Set visitorId = answer.visitorId, made = made_$ListBuild(visitorId)
		Do $$$AssertEquals(answer.created, 1, "created")
		Do $$$AssertTrue($Match(visitorId, "[0-9a-f]{16}"), "the visitor's id")
		Do $$$AssertEquals(answer.context.workspaceId_" "_answer.context.kind_" "_answer.context.scenario, "v-"_visitorId_"-friday visitor friday", "its friday workspace's context")
		Do $$$AssertEquals(answer.context.readOnly, 0, "its own workspace takes changes")
		Set cookie = $Get(got("SET-COOKIE")), token = $Piece($Piece(cookie, ";", 1), "=", 2)
		Do $$$AssertEquals($Piece(cookie, ";", 1), "contrast_visitor="_token, "the cookie's name")
		Do $$$AssertTrue($Match(token, "[A-Za-z0-9_-]{43}"), "the token: 43 base64url characters")
		Do $$$AssertEquals($Piece(cookie, ";", 2, *), " Path=/contrast/; Max-Age=604800; HttpOnly; SameSite=Strict; Secure", "the cookie's attributes")
		Do $$$AssertTrue(answer.%ToJSON() '[ token, "the token is not in the body")
		Do $$$AssertEquals(+$Get(^Contrast.Count("visits", today)), visits + 1, "the day's visits one more")
		Do $$$AssertEquals(..Column("SELECT tokenHash FROM Contrast_Data.Visitor WHERE visitorId = ?", visitorId), $ZConvert(##class(%xsd.hexBinary).LogicalToXSD($System.Encryption.SHAHash(256, token)), "L"), "the visitor's row holds the token's hash")

		If ..Expect("POST", "/workspace", {"X-Contrast-Request": "1", "X-Forwarded-For": "198.51.100.81", "cookie": (token)}, , 200, .answer, .got) {
			Do $$$AssertEquals(answer.created_" "_answer.visitorId_" "_answer.context.workspaceId, "0 "_visitorId_" v-"_visitorId_"-friday", "the same visitor again, nothing made")
			Do $$$AssertEquals($Get(got("SET-COOKIE")), "", "no new cookie")
		}
		Do $$$AssertEquals(+$Get(^Contrast.Count("visits", today)), visits + 1, "a visitor coming back is not a new visit")
		Do ..Forget("v-"_visitorId_"-friday")
		If ..Expect("POST", "/workspace", {"X-Contrast-Request": "1", "X-Forwarded-For": "198.51.100.81", "cookie": (token)}, , 200, .answer) {
			Do $$$AssertEquals(answer.created_" "_answer.visitorId, "0 "_visitorId, "a missing workspace is made again for the same visitor")
			Do $$$AssertEquals(..Column("SELECT kind FROM Contrast_Data.Workspace WHERE id = ?", "v-"_visitorId_"-friday"), "visitor", "its row is there again")
		}

		&sql(UPDATE Contrast_Data.Visitor SET state = 'expired' WHERE visitorId = :visitorId)
		If ..Expect("POST", "/workspace", {"X-Contrast-Request": "1", "X-Forwarded-For": "198.51.100.81", "cookie": (token)}, , 201, .answer, .got) {
			Set made = made_$ListBuild(answer.visitorId)
			Do $$$AssertTrue((answer.visitorId '= visitorId) && (answer.created = 1), "an expired visitor's cookie gives a new visitor")
			Do $$$AssertTrue($Get(got("SET-COOKIE")) [ "contrast_visitor=", "with a new cookie")
			Set second = answer.visitorId, token2 = $Piece($Piece($Get(got("SET-COOKIE")), ";", 1), "=", 2)
			Set old = ..Stamp(-90000)
			&sql(UPDATE Contrast_Data.Workspace SET createdAt = :old WHERE id = 'v-' || :second || '-friday')
			If ..Expect("POST", "/workspace", {"X-Contrast-Request": "1", "X-Forwarded-For": "198.51.100.81", "cookie": (token2)}, , 201, .answer) {
				Set made = made_$ListBuild(answer.visitorId)
				Do $$$AssertTrue(answer.visitorId '= second, "a workspace past its lifetime of 24 hours gives a new visitor")
			}
		}
		// A visit whose time is up while its row still reads active (the clean-up has not marked it yet) gives a new
		// visitor too, never the old visit that every other route answers as expired.
		Set third = ..Visit("198.51.100.81", .token3), made = made_$ListBuild(third)
		If $$$AssertTrue(third '= "", "a visitor to let run out") {
			Set past = ..Stamp(-60), long = ..Stamp(-600)
			&sql(UPDATE Contrast_Data.Visitor SET expiresAt = :past, lastSeenAt = :long WHERE visitorId = :third)
			Do $$$AssertEquals(..Column("SELECT state FROM Contrast_Data.Visitor WHERE visitorId = ?", third), "active", "its row still reads active")
			If ..Expect("POST", "/workspace", {"X-Contrast-Request": "1", "X-Forwarded-For": "198.51.100.81", "cookie": (token3)}, , 201, .answer, .got) {
				Set made = made_$ListBuild(answer.visitorId)
				Do $$$AssertTrue((answer.visitorId '= third) && (answer.created = 1), "an active visitor past its expiresAt gives a new visitor")
				Do $$$AssertTrue($Get(got("SET-COOKIE")) [ "contrast_visitor=", "with a new cookie")
			}
		}

		Set before = ##class(Contrast.Test.API).Count("Visitor")
		If ..Expect("POST", "/workspace", {"X-Contrast-Request": "1"}, , 429, .answer, .got) {
			Do $$$AssertEquals(answer.code_" "_answer.details.limit, "quota_exceeded new_visitors", "no client address: a quota of new visitors")
			Do $$$AssertEquals(answer.message, "The demo cannot tell where this request came from, so it cannot open a workspace for it.", "the sentence says why")
			Do $$$AssertEquals($Get(got("SET-COOKIE")), "", "no cookie")
		}
		Do $$$AssertEquals(##class(Contrast.Test.API).Count("Visitor"), before, "no visitor written")
		Do ..Refused("POST", "/workspace", {"X-Forwarded-For": "198.51.100.81"}, , 403, "csrf")
		Do ..Refused("GET", "/workspace", , , 401, "visitor_required")
		Do $$$AssertEquals(..Column("SELECT COUNT(*) FROM Ens_Util.Log WHERE Text [ ?", token), 0, "no log line holds the token")
	} Catch ex {
		Do $$$AssertFailure("TestDemoCreate raised "_ex.DisplayString())
	}
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	Do ..Unvisit(made)
}

/// The demo's checks of <method>Contrast.Workspace:Resolve</method> on a visitor's requests, in their order: no cookie,
/// a cookie of another form and a well-formed token that names no visitor answer <code>401 visitor_required</code>, also
/// before the change marker; an expired visitor, a visitor active past its <code>expiresAt</code>, a workspace
/// <code>expired</code> and one past its lifetime answer <code>410 workspace_expired</code>, also before the change
/// marker. The visitor's own workspace is served on <code>friday</code>; <code>scenario=base</code> reads the base
/// workspace read only, and a change to it answers <code>403 read_only</code> with the sentence that says where changes
/// go, after <code>403 csrf</code>; <code>monday</code>, not enabled, answers <code>404 not_found</code>. A missing
/// workspace is made on first use. The visitor's last call is noted when it is over a minute old, its expiry moved on,
/// and left as it is within the minute; a last call noted later than now is never moved back. A visitor reads only its
/// own workspace. On a local install it is skipped.
Method TestDemoResolve()
{
	If ##class(Contrast.Setup).Setting("CONTRAST_DEMO") '= "1" {
		Do $$$AssertSkipped("this start is not a demo start")
		Quit
	}
	Set saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_NEW_VISITORS_PER_ADDRESS_HOUR,CONTRAST_NEW_VISITORS_PER_HOUR,CONTRAST_MAX_VISITORS,CONTRAST_RATE_LIMIT_PER_MINUTE"), made = ""
	Try {
		Do ..Room()
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_RATE_LIMIT_PER_MINUTE", 1000)
		Set a = ..Visit("198.51.100.82", .tokenA), b = ..Visit("198.51.100.83", .tokenB), made = $ListBuild(a, b)
		If '$$$AssertTrue((a '= "") && (b '= "") && (a '= b), "two visitors") Quit
		Set wsA = "v-"_a_"-friday", wsB = "v-"_b_"-friday"
		If ..Expect("GET", "/workspace", {"cookie": (tokenA)}, , 200, .answer) {
			Do $$$AssertEquals(answer.context.workspaceId_" "_answer.context.readOnly_" "_answer.mode, wsA_" 0 demo", "a visitor reads its own workspace")
			Do $$$AssertEquals(answer.limits.%ToJSON(), {"issuesUsed": 0, "issuesAllowed": (+##class(Contrast.Setup).Setting("CONTRAST_MAX_ISSUES_PER_WORKSPACE"))}.%ToJSON(), "with its limits")
		}
		If ..Expect("GET", "/workspace", {"cookie": (tokenB)}, , 200, .answer) {
			Do $$$AssertEquals(answer.context.workspaceId, wsB, "the other visitor reads its own")
		}
		Do ..Call("GET", "/workspace", "base", {"cookie": (tokenA)}, , .status, , .text)
		Do $$$AssertEquals(status_" "_..Parse(text).context.workspaceId_" "_..Parse(text).context.readOnly, "200 base 1", "scenario=base reads the base workspace, read only")
		Do ..Call("POST", "/plan/refresh", "base", {"cookie": (tokenA)}, , .status, , .text)
		Do $$$AssertEquals(status_" "_..Parse(text).code, "403 csrf", "a change to base without the marker: csrf first")
		Do ..Call("POST", "/plan/refresh", "base", {"cookie": (tokenA), "X-Contrast-Request": "1"}, , .status, , .text)
		Do $$$AssertEquals(status_" "_..Parse(text).code, "403 read_only", "a change to base: read only")
		Do $$$AssertEquals(..Parse(text).message, ##class(Contrast.API.Errors).Sentence("read_only"), "with the sentence")
		Do $$$AssertTrue(..Parse(text).message [ "your own workspace", "which says where changes go")
		If (","_$Translate(##class(Contrast.Setup).Setting("CONTRAST_SCENARIOS"), " ")_",") '[ ",monday," {
			Do ..Call("GET", "/workspace", "monday", {"cookie": (tokenA)}, , .status, , .text)
			Do $$$AssertEquals(status_" "_..Parse(text).code, "404 not_found", "monday, not enabled")
		}

		Do ..Refused("GET", "/workspace", , , 401, "visitor_required")
		Do ..Refused("GET", "/workspace", {"cookie": "not-a-token"}, , 401, "visitor_required")
		Do ..Refused("GET", "/workspace", {"cookie": ($Extract(tokenA, 1, 42)_$Select($Extract(tokenA, 43) = "A": "B", 1: "A"))}, , 401, "visitor_required")
		Do ..Refused("POST", "/plan/refresh", , , 401, "visitor_required")
		Do $$$AssertEquals(..Parse(..Text("GET", "/workspace", {"cookie": "x"})).message, "Open the demo page first to get a workspace.", "the sentence of a missing visit")

		&sql(UPDATE Contrast_Data.Visitor SET state = 'expired' WHERE visitorId = :a)
		Do ..Refused("GET", "/workspace", {"cookie": (tokenA)}, , 410, "workspace_expired")
		Do ..Refused("POST", "/plan/refresh", {"cookie": (tokenA)}, , 410, "workspace_expired")
		Do $$$AssertEquals(..Parse(..Text("GET", "/workspace", {"cookie": (tokenA)})).message, "This demo workspace has expired; reload to start a new one.", "the sentence of an expired visit")
		Set later = ..Stamp(3600), past = ..Stamp(-60), long = ..Stamp(-600)
		&sql(UPDATE Contrast_Data.Visitor SET state = 'active', expiresAt = :past, lastSeenAt = :long WHERE visitorId = :a)
		Do ..Refused("GET", "/workspace", {"cookie": (tokenA)}, , 410, "workspace_expired")
		&sql(UPDATE Contrast_Data.Visitor SET expiresAt = :later WHERE visitorId = :a)
		&sql(UPDATE Contrast_Data.Workspace SET state = 'expired' WHERE id = :wsA)
		Do ..Refused("GET", "/workspace", {"cookie": (tokenA)}, , 410, "workspace_expired")
		Set created = ..Column("SELECT createdAt FROM Contrast_Data.Workspace WHERE id = ?", wsA), old = ..Stamp(-90000)
		&sql(UPDATE Contrast_Data.Workspace SET state = 'active', createdAt = :old WHERE id = :wsA)
		Do ..Refused("GET", "/workspace", {"cookie": (tokenA)}, , 410, "workspace_expired")
		&sql(UPDATE Contrast_Data.Workspace SET createdAt = :created WHERE id = :wsA)

		If ..Expect("GET", "/workspace", {"cookie": (tokenA)}, , 200, .answer) {
			Set seen = ..Column("SELECT lastSeenAt FROM Contrast_Data.Visitor WHERE visitorId = ?", a)
			Do $$$AssertTrue(seen ]] ..Stamp(-5), "a call after more than a minute notes the visitor's last call")
			Do $$$AssertTrue(..Column("SELECT expiresAt FROM Contrast_Data.Visitor WHERE visitorId = ?", a) ]] ..Stamp((3600 * ##class(Contrast.Setup).Setting("CONTRAST_VISITOR_TTL_HOURS")) - 5), "and moves its expiry on")
			Set recent = ..Stamp(-10)
			&sql(UPDATE Contrast_Data.Visitor SET lastSeenAt = :recent WHERE visitorId = :a)
			Do ..Call("GET", "/workspace", , {"cookie": (tokenA)}, , .status)
			Do $$$AssertEquals(..Column("SELECT lastSeenAt FROM Contrast_Data.Visitor WHERE visitorId = ?", a), recent, "within the minute it is left as it is")
			Set ahead = ..Stamp(600)
			&sql(UPDATE Contrast_Data.Visitor SET lastSeenAt = :ahead WHERE visitorId = :a)
			Do ..Call("GET", "/workspace", , {"cookie": (tokenA)}, , .status)
			Do $$$AssertEquals(status_" "_..Column("SELECT lastSeenAt FROM Contrast_Data.Visitor WHERE visitorId = ?", a), "200 "_ahead, "a last call noted later than now is never moved back")
		}
		Do ..Forget(wsA)
		If ..Expect("GET", "/workspace", {"cookie": (tokenA)}, , 200, .answer) {
			Do $$$AssertEquals(answer.context.workspaceId_" "_answer.context.generation, wsA_" 1", "a missing workspace is made on its first use")
		}
		Do ..Call("GET", "/workspace", , {"cookie": (tokenB)}, , .status, , .text)
		Do $$$AssertEquals(..Parse(text).context.workspaceId, wsB, "each cookie reads only its own visitor's workspace")
	} Catch ex {
		Do $$$AssertFailure("TestDemoResolve raised "_ex.DisplayString())
	}
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	Do ..Unvisit(made)
}

/// The demo's limit on a visitor's requests in a UTC minute, set to 4: every request is counted, one refused for want
/// of its <code>Idempotency-Key</code> (a check after the limit's) and one sent again with its key and replayed
/// included; the fifth answers <code>429 rate_limited</code> with <code>details</code>
/// <code>{limit: 4, windowSeconds: 60}</code>, <code>Retry-After</code> to the minute's end and a sentence that says
/// to wait, and a replay over the limit is refused the same. The minute's count holds every request. Another visitor is
/// not limited by it. On a local install it is skipped.
Method TestRateLimit()
{
	If ##class(Contrast.Setup).Setting("CONTRAST_DEMO") '= "1" {
		Do $$$AssertSkipped("this start is not a demo start")
		Quit
	}
	Set saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_NEW_VISITORS_PER_ADDRESS_HOUR,CONTRAST_NEW_VISITORS_PER_HOUR,CONTRAST_MAX_VISITORS,CONTRAST_RATE_LIMIT_PER_MINUTE"), made = ""
	Try {
		Do ..Room()
		Set a = ..Visit("198.51.100.84", .tokenA), b = ..Visit("198.51.100.85", .tokenB), made = $ListBuild(a, b)
		If '$$$AssertTrue((a '= "") && (b '= ""), "two visitors") Quit
		// Start early in a minute, so the five requests fall in one.
		If ($Piece($ZTimeStamp, ",", 2) # 60) > 30 Hang 61 - ($Piece($ZTimeStamp, ",", 2) # 60)
		Set minute = $Extract($Translate($ZDateTime($ZTimeStamp, 3, 1, 0), " ", "T"), 1, 16)
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_RATE_LIMIT_PER_MINUTE", 4)
		Kill ^Contrast.Rate(a)
		Set key = ##class(Contrast.Test.Analysis).Key(), reset = {"cookie": (tokenA), "X-Contrast-Request": "1", "Idempotency-Key": (key)}
		Do ..Expect("GET", "/workspace", {"cookie": (tokenA)}, , 200)
		// Refused after the limit's check, for want of its key: it is counted all the same.
		Do ..Refused("POST", "/workspace/reset", {"cookie": (tokenA), "X-Contrast-Request": "1"}, , 400, "idempotency_key_required")
		Do $$$AssertEquals($Get(^Contrast.Rate(a, minute)), 2, "a request refused for its key is counted")
		Do ..Expect("POST", "/workspace/reset", reset, , 200)
		Do ..Expect("POST", "/workspace/reset", reset, , 200, , .got)
		Do $$$AssertEquals($Get(got("IDEMPOTENCY-REPLAYED")), "true", "the fourth request is a replay")
		If ..Expect("GET", "/workspace", {"cookie": (tokenA)}, , 429, .answer, .got) {
			Do $$$AssertEquals(answer.code, "rate_limited", "the fifth request in the minute, the refused one and the replay counted")
			Do $$$AssertEquals(answer.details.%ToJSON(), {"limit": 4, "windowSeconds": 60}.%ToJSON(), "the limit and the window")
			Do $$$AssertTrue(($Get(got("RETRY-AFTER")) >= 1) && ($Get(got("RETRY-AFTER")) <= 60), "Retry-After to the minute's end")
			Do $$$AssertEquals(answer.message, "Too many requests; wait a moment.", "the sentence says to wait")
		}
		Do ..Refused("POST", "/workspace/reset", reset, , 429, "rate_limited")
		Do $$$AssertEquals($Get(^Contrast.Rate(a, minute)), 6, "every request counted in the minute")
		Do ..Expect("GET", "/workspace", {"cookie": (tokenB)}, , 200)
	} Catch ex {
		Do $$$AssertFailure("TestRateLimit raised "_ex.DisplayString())
	}
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	If $ListValid(made) && (made '= "") Kill ^Contrast.Rate($ListGet(made, 1)), ^Contrast.Rate($ListGet(made, 2))
	Do ..Unvisit(made)
}

/// AC-25.2: a visitor's release reserves no lot of the product. A visitor made through <code>POST /workspace</code>
/// previews and approves the orders due now in its own workspace through the routes; the release is made with its
/// reservations, no <code>reservation_mirror</code> hand-off is written, and the product's
/// <code>quantityReserved</code> of every lot is as it was. On a local install it is skipped.
Method TestVisitorReservesNoLot()
{
	If ##class(Contrast.Setup).Setting("CONTRAST_DEMO") '= "1" {
		Do $$$AssertSkipped("this start is not a demo start")
		Quit
	}
	Set saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_NEW_VISITORS_PER_ADDRESS_HOUR,CONTRAST_NEW_VISITORS_PER_HOUR,CONTRAST_MAX_VISITORS"), made = ""
	Set today = $ZDate($ZTimeStamp, 3), tasks = $Get(^Contrast.Count("tasks", today))
	Try {
		Do ..Room()
		Set a = ..Visit("198.51.100.86", .token), made = $ListBuild(a), ws = "v-"_a_"-friday"
		If '$$$AssertTrue(a '= "", "a visitor") Quit
		Set lots = ..Reserved()
		Set change = {"cookie": (token), "X-Contrast-Request": "1"}
		If '..Expect("POST", "/releases/preview", change, {"selection": "due_now"}, 200, .preview) Quit
		Do change.%Set("Idempotency-Key", ##class(Contrast.Test.Analysis).Key()), change.%Set("X-Contrast-Generation", "1")
		If '..Expect("POST", "/releases", change, {"previewToken": (preview.previewToken)}, 201, .release) Quit
		Do $$$AssertTrue(release.release.releaseId '= "", "the visitor's release is made")
		Do $$$AssertTrue(+..Column("SELECT COUNT(*) FROM Contrast_Data.Reservation WHERE workspaceId = ? AND state = 'active'", ws) > 0, "with its reservations in its own workspace")
		Do $$$AssertEquals(+..Column("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'reservation_mirror'", ws), 0, "no reservation_mirror hand-off")
		Hang 2
		Do $$$AssertEquals(..Reserved(), lots, "no lot's quantityReserved changed in the product")
	} Catch ex {
		Do $$$AssertFailure("TestVisitorReservesNoLot raised "_ex.DisplayString())
	}
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	Do ..PutCount("tasks", today, tasks)
	Do ..Unvisit(made)
}

/// Every lot of the product with its <code>quantityReserved</code>, as one text.
ClassMethod Reserved() As %String
{
	Set out = "", rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT uid, quantityReserved FROM SC_Data.ProductInventory ORDER BY uid")
	While rs.%Next() { Set out = out_rs.%GetData(1)_"="_(+rs.%GetData(2))_";" }
	Quit out
}

/// A visitor expired between the cookie's check and the making of its workspace gets none: a visitor whose
/// <code>friday</code> workspace is missing calls <code>GET /workspace</code> while the workspace's lock is held by
/// another process; the request is seen to have passed the visitor's checks (its count in the visitor's rate rises,
/// which the request writes after the cookie's check and before it asks for the lock) and waits for the lock;
/// meanwhile the visitor's expiry is moved back and the clean-up's conditional update marks it <code>expired</code>;
/// only then is the lock let go, and the request answers <code>410 workspace_expired</code> and no workspace row is
/// written. So the answer can come only from the check made again under the lock. On a local install it is skipped.
Method TestVisitorExpiredBeforeCreate()
{
	If ##class(Contrast.Setup).Setting("CONTRAST_DEMO") '= "1" {
		Do $$$AssertSkipped("this start is not a demo start")
		Quit
	}
	Set saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_NEW_VISITORS_PER_ADDRESS_HOUR,CONTRAST_NEW_VISITORS_PER_HOUR,CONTRAST_MAX_VISITORS"), made = ""
	Set node = $Name(^IRIS.Temp.ContrastWorkspaceTest("fetch"))
	Try {
		Do ..Room()
		Set a = ..Visit("198.51.100.87", .token), made = $ListBuild(a), ws = "v-"_a_"-friday"
		If '$$$AssertTrue(a '= "", "a visitor") Quit
		Do ..Forget(ws)
		Kill ^IRIS.Temp.ContrastWorkspaceTest(ws), @node
		Job ##class(Contrast.Test.Workspace).HoldLockUntilReleased(ws)
		For i = 1:1:100 { Quit:$Get(^IRIS.Temp.ContrastWorkspaceTest(ws))  Hang 0.05 }
		If '$$$AssertEquals($Get(^IRIS.Temp.ContrastWorkspaceTest(ws)), 1, "the workspace's lock is held") Quit
		Set counted = ..RateCount(a)
		Job ##class(Contrast.Test.Workspace).Fetch("GET", "/workspace", token)
		// The request has arrived once its count in the visitor's rate has risen: past the cookie's check, on its way to
		// the lock, with no check of the visitor between the two.
		For i = 1:1:100 { Quit:..RateCount(a)>counted  Quit:$Get(@node@("status"))'=""  Hang 0.05 }
		If '$$$AssertTrue(..RateCount(a) > counted, "the request has arrived and passed the visitor's checks") Quit
		Do $$$AssertEquals($Get(@node@("status")), "", "the request waits for the workspace's lock")
		Set past = ..Stamp(-1), now = ..Stamp(0)
		&sql(UPDATE Contrast_Data.Visitor SET expiresAt = :past WHERE visitorId = :a)
		&sql(UPDATE Contrast_Data.Visitor SET state = 'expired' WHERE visitorId = :a AND state = 'active' AND expiresAt <= :now)
		Do $$$AssertEquals(SQLCODE_" "_%ROWCOUNT, "0 1", "the clean-up's conditional update marks the visitor expired")
		Do $$$AssertEquals($Get(@node@("status")), "", "the request still waits for the lock once the visitor is expired")
		Set ^IRIS.Temp.ContrastWorkspaceTest(ws, "release") = 1
		For i = 1:1:200 { Quit:$Get(@node@("status"))'=""  Hang 0.05 }
		Do $$$AssertEquals($Get(@node@("status"))_" "_$Get(@node@("code")), "410 workspace_expired", "once the lock is let go the request is answered expired")
		Do $$$AssertEquals(..Column("SELECT COUNT(*) FROM Contrast_Data.Workspace WHERE id = ?", ws), 0, "and no workspace is made")
	} Catch ex {
		Do $$$AssertFailure("TestVisitorExpiredBeforeCreate raised "_ex.DisplayString())
	}
	// The holder let go, in case the test ended before it did, and its nodes removed once the lock is free.
	If $Data(ws) {
		Set ^IRIS.Temp.ContrastWorkspaceTest(ws, "release") = 1
		Lock +^Contrast.Lock(ws):10
		Lock -^Contrast.Lock(ws)
		Kill ^IRIS.Temp.ContrastWorkspaceTest(ws)
	}
	Kill @node
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	Do ..Unvisit(made)
}

/// The requests of visitor <var>visitorId</var> counted in its rate, over every minute.
ClassMethod RateCount(visitorId As %String) As %Integer
{
	Set total = 0, minute = ""
	For {
		Set minute = $Order(^Contrast.Rate(visitorId, minute), 1, count)
		Quit:minute=""
		Set total = total + count
	}
	Quit total
}

/// Sends one request with the visitor cookie <var>token</var> in its own process, and records its status and code
/// under <code>^IRIS.Temp.ContrastWorkspaceTest("fetch")</code>.
ClassMethod Fetch(method As %String, path As %String, token As %String)
{
	Set sc = ..Call(method, path, , {"cookie": (token)}, , .status, , .text)
	Set body = ..Parse(text)
	Set ^IRIS.Temp.ContrastWorkspaceTest("fetch", "code") = $Select($IsObject(body): body.code, 1: "")
	Set ^IRIS.Temp.ContrastWorkspaceTest("fetch", "status") = $Select($$$ISOK(sc): status, 1: "error")
}

/// Two admissions at once at the limit of active visitors: while another process holds the admissions' lock
/// <code>^Contrast.Count("visitors")</code>, two <method>Contrast.Workspace:IssueVisitor</method> calls are started
/// with one place left; both are seen waiting for that lock (each job's process in its lock wait) before the test
/// lets it go; then exactly one is admitted and the other answers <code>quota_exceeded</code> with
/// <code>details.limit</code> <code>visitors</code> and the value, so the active visitors are one more. On a local
/// install it is skipped.
Method TestVisitorAtOnce()
{
	If ##class(Contrast.Setup).Setting("CONTRAST_DEMO") '= "1" {
		Do $$$AssertSkipped("this start is not a demo start")
		Quit
	}
	Set saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_NEW_VISITORS_PER_ADDRESS_HOUR,CONTRAST_NEW_VISITORS_PER_HOUR,CONTRAST_MAX_VISITORS"), made = ""
	Set node = $Name(^IRIS.Temp.ContrastWorkspaceTest("admit"))
	Try {
		Do ..Room()
		Set active = +..Column("SELECT COUNT(*) FROM Contrast_Data.Visitor WHERE state = 'active'"), value = active + 1
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_MAX_VISITORS", value)
		Kill @node, ^IRIS.Temp.ContrastWorkspaceTest("visitors")
		Job ##class(Contrast.Test.Workspace).HoldVisitors()
		For i = 1:1:100 { Quit:$Get(^IRIS.Temp.ContrastWorkspaceTest("visitors"))  Hang 0.05 }
		If '$$$AssertEquals($Get(^IRIS.Temp.ContrastWorkspaceTest("visitors")), 1, "the admissions' lock is held") Quit
		Job ##class(Contrast.Test.Workspace).Admit("a", "198.51.100.88")
		Set jobs = $ListBuild($ZChild)
		Job ##class(Contrast.Test.Workspace).Admit("b", "198.51.100.89")
		Set jobs = jobs_$ListBuild($ZChild)
		// Both are seen started and waiting in a lock, which only the held admissions' lock can make them do, before it
		// is let go.
		For i = 1:1:100 { Quit:..LockWaits(jobs)=2  Hang 0.05 }
		Do $$$AssertEquals(..LockWaits(jobs), 2, "both have started and wait in a lock")
		Do $$$AssertEquals($Get(@node@("a", "started"))_$Get(@node@("b", "started")), "11", "both admissions have started")
		Do $$$AssertEquals($Get(@node@("a", "result"))_"/"_$Get(@node@("b", "result")), "/", "both wait for the admissions' lock")
		Set ^IRIS.Temp.ContrastWorkspaceTest("visitors", "release") = 1
		For i = 1:1:600 { Quit:($Get(@node@("a", "result"))'="")&&($Get(@node@("b", "result"))'="")  Hang 0.05 }
		Set results = $Get(@node@("a", "result"))_" "_$Get(@node@("b", "result"))
		For tag = "a", "b" { If $Get(@node@(tag, "visitorId")) '= "" Set made = made_$ListBuild(@node@(tag, "visitorId")) }
		Do $$$AssertTrue((results = "ok quota_exceeded") || (results = "quota_exceeded ok"), "exactly one is admitted: "_results)
		For tag = "a", "b" {
			If $Get(@node@(tag, "result")) = "quota_exceeded" Do $$$AssertEquals(@node@(tag, "details"), {"limit": "visitors", "value": (value)}.%ToJSON(), "the other is refused at the limit of visitors")
		}
		Do $$$AssertEquals(+..Column("SELECT COUNT(*) FROM Contrast_Data.Visitor WHERE state = 'active'"), value, "the active visitors one more, at the limit")
	} Catch ex {
		Do $$$AssertFailure("TestVisitorAtOnce raised "_ex.DisplayString())
	}
	// The holder let go, in case the test ended before it did, and its nodes removed once the lock is free.
	Set ^IRIS.Temp.ContrastWorkspaceTest("visitors", "release") = 1
	Lock +^Contrast.Count("visitors"):10
	Lock -^Contrast.Count("visitors")
	Kill @node, ^IRIS.Temp.ContrastWorkspaceTest("visitors")
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	Do ..Unvisit(made)
}

/// How many of the processes in <var>jobs</var> wait in a lock now.
ClassMethod LockWaits(jobs As %List) As %Integer
{
	Set n = 0, p = 0
	While $ListNext(jobs, p, job) { Set:$System.Process.State(job)="LOCKW" n = n + 1 }
	Quit n
}

/// Holds the admissions' lock <code>^Contrast.Count("visitors")</code> in its own process, for
/// <method>TestVisitorAtOnce</method>, until the test sets <code>^IRIS.Temp.ContrastWorkspaceTest("visitors",
/// "release")</code>, and at most <code>CONTRAST_LOCK_WAIT_SECONDS</code>, as long as an admission waits for it.
ClassMethod HoldVisitors()
{
	Lock +^Contrast.Count("visitors"):10
	If '$Test Quit
	Set ^IRIS.Temp.ContrastWorkspaceTest("visitors") = 1
	Set until = $ZHorolog + ##class(Contrast.Setup).Setting("CONTRAST_LOCK_WAIT_SECONDS")
	For { Quit:$Data(^IRIS.Temp.ContrastWorkspaceTest("visitors", "release"))  Quit:$ZHorolog>until  Hang 0.05 }
	Lock -^Contrast.Count("visitors")
	Kill ^IRIS.Temp.ContrastWorkspaceTest("visitors", "release")
}

/// One admission of <method>TestVisitorAtOnce</method>, in its own process, from <var>address</var>; marks under
/// <code>^IRIS.Temp.ContrastWorkspaceTest("admit", tag)</code> that it has started, then records its outcome there.
ClassMethod Admit(tag As %String, address As %String)
{
	Set ^IRIS.Temp.ContrastWorkspaceTest("admit", tag, "started") = 1
	Set sc = ##class(Contrast.Workspace).IssueVisitor(address, "c-visitor-test-000000000001", .visitorId, .token, .planId)
	Set details = "", code = $Select($$$ISOK(sc): "ok", 1: ##class(Contrast.Engine).ErrorCode(sc, .details))
	Set ^IRIS.Temp.ContrastWorkspaceTest("admit", tag, "visitorId") = $Get(visitorId)
	Set ^IRIS.Temp.ContrastWorkspaceTest("admit", tag, "details") = $Select($IsObject(details): details.%ToJSON(), 1: "")
	Set ^IRIS.Temp.ContrastWorkspaceTest("admit", tag, "result") = code
}

/// The resets of an hour are all kept, beyond 20: a visitor's workspace with 20 resets in the last hour and two older
/// ones in <code>resetTimes</code>, its limit set to 21. The next reset goes ahead and keeps its own instant and the 20
/// of the hour, the two older ones dropped. On a demo start the one after answers <code>quota_exceeded</code> with
/// <code>resets</code> and 21: a limit above 20 is reached. On a local install it goes ahead and the hour's 22 are kept.
Method TestResetTimesOverTwenty()
{
	Set saved = ##class(Contrast.Test.API).SaveSettings(..#QUOTASETTINGS), ws = ""
	Try {
		Set ws = ..Visitor("h")
		If '$$$AssertTrue(ws '= "", "a visitor's workspace is created") Quit
		Set ts = $ZTimeStamp, t = (+ts * 86400) + ($Piece(ts, ",", 2) \ 1), times = []
		For i = 1:1:20 Do times.%Push(..Instant(t - (i * 60)))
		Do times.%Push(..Instant(t - 7200)), times.%Push(..Instant(t - 7260))
		Set json = times.%ToJSON()
		&sql(UPDATE Contrast_Data.Workspace SET resetTimes = :json WHERE id = :ws)
		Do ..Limit("resets", 21)
		Do $$$AssertStatusOK(..ResetOnce(ws, 1), "the 21st reset of the hour")
		Do $$$AssertEquals(..ResetState(ws), "2 1 21", "its instant and the hour's 20 kept, the older two dropped")
		Set sc = ..ResetOnce(ws, 2)
		If ##class(Contrast.Setup).Setting("CONTRAST_DEMO") = "1" {
			Do ..AssertQuota(sc, "resets", 21, "the 22nd within the hour, on the demo")
			Do $$$AssertEquals(..ResetState(ws), "2 1 21", "the refused reset wrote nothing")
		} Else {
			Do $$$AssertStatusOK(sc, "the 22nd within the hour: a local install is not limited")
			Do $$$AssertEquals(..ResetState(ws), "3 2 22", "the hour's 22 kept")
		}
	} Catch ex {
		Do $$$AssertFailure("TestResetTimesOverTwenty raised "_ex.DisplayString())
	}
	Kill ^||Contrast.Request
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	If ws '= "" Do ..Forget(ws)
}

/// Room for the tests' visitors: the limits on new and active visitors raised for the test's time.
ClassMethod Room()
{
	Set active = +..Column("SELECT COUNT(*) FROM Contrast_Data.Visitor WHERE state = 'active'")
	Do ##class(Contrast.Test.API).PutSetting("CONTRAST_NEW_VISITORS_PER_ADDRESS_HOUR", 1000)
	Do ##class(Contrast.Test.API).PutSetting("CONTRAST_NEW_VISITORS_PER_HOUR", 10000)
	Do ##class(Contrast.Test.API).PutSetting("CONTRAST_MAX_VISITORS", active + 100)
}

/// A new visitor made through <code>POST /workspace</code> from client address <var>address</var>; returns its id, with
/// its <var>token</var> from the cookie, or "" when none was made.
ClassMethod Visit(address As %String, Output token As %String) As %String
{
	Set token = ""
	Set sc = ..Call("POST", "/workspace", , {"X-Contrast-Request": "1", "X-Forwarded-For": (address)}, , .status, .got, .text)
	If $$$ISERR(sc) || (status '= 201) Quit ""
	Set token = $Piece($Piece($Get(got("SET-COOKIE")), ";", 1), "=", 2)
	Quit ..Parse(text).visitorId
}

/// The body of one request's answer, as text.
ClassMethod Text(method As %String, path As %String, headers As %DynamicObject = "") As %String
{
	Do ..Call(method, path, , headers, , .status, , .text)
	Quit text
}

/// <var>seconds</var> from now (UTC) as a <code>%TimeStamp</code>.
ClassMethod Stamp(seconds As %Integer) As %String
{
	Set ts = $ZTimeStamp, t = (+ts * 86400) + ($Piece(ts, ",", 2) \ 1) + seconds
	Quit $ZDateTime((t \ 86400)_","_(t # 86400), 3, 1, 0)
}

/// Removes the visitors of <var>visitors</var> (a list of ids), their workspaces and every row written for them.
ClassMethod Unvisit(visitors As %List)
{
	If '$ListValid(visitors) Quit
	For i = 1:1:$ListLength(visitors) {
		Set id = $ListGet(visitors, i)
		Continue:id=""
		Do ..Forget("v-"_id_"-friday")
		Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.Visitor WHERE visitorId = ?", id)
		Kill ^Contrast.Rate(id)
	}
}

/// The sentence of <code>quota_exceeded</code> by limit: for each limit of the demo one plain sentence of its own
/// that says what the visitor can do, with no code word in it; the code's own sentence for a limit it does not know or
/// no details. <code>Retry-After</code> as built: to the next midnight UTC for the daily limits, an hour for
/// <code>new_visitors</code> and <code>resets</code>, 300 seconds for the others.
Method TestQuotaSentences()
{
	Set default = ##class(Contrast.API.Errors).Sentence("quota_exceeded"), seen = ""
	For limit = "visitors", "new_visitors", "storage", "issues", "open_issues", "daily_issues", "analyses", "events", "releases", "daily_tasks", "resets" {
		Set details = {"limit": (limit), "value": 1}
		Set body = ##class(Contrast.API.Errors).Body("quota_exceeded", details, , "c-quota-test-0000000000004")
		Set message = body.message
		Do $$$AssertTrue((message '= "") && (message '= default), limit_": a sentence of its own: "_message)
		Do $$$AssertTrue(($Extract(message, *) = ".") && ($Length(message, ". ") = 1), limit_": one sentence")
		Do $$$AssertTrue((message '[ "_") && (message '[ "quota") && (message '[ "CONTRAST"), limit_": no code word")
		Do $$$AssertTrue(seen '[ ("|"_message_"|"), limit_": not another limit's")
		Set seen = seen_"|"_message_"|"
		Do $$$AssertEquals(body.details.%ToJSON(), details.%ToJSON(), limit_": the details as given")
		Set retry = ##class(Contrast.API.Errors).RetryAfter("quota_exceeded", details)
		Set seconds = $Piece($ZTimeStamp, ",", 2) \ 1
		If (limit = "daily_issues") || (limit = "daily_tasks") {
			Do $$$AssertTrue((retry > 0) && (retry <= 86400) && ((retry + seconds) >= 86399) && ((retry + seconds) <= 86401), limit_": Retry-After to midnight UTC")
		} Else {
			Do $$$AssertEquals(retry, $Select((limit = "new_visitors") || (limit = "resets"): 3600, 1: 300), limit_": Retry-After")
		}
	}
	// At one address's share of the open issues the visitor may hold none of them, so the sentence asks only for a wait.
	Do $$$AssertEquals(##class(Contrast.API.Errors).QuotaSentence({"limit": "open_issues", "value": 2, "scope": "address"}), "Too many issues are open from your address right now; wait a few minutes and try again.", "open_issues at one address's share: a wait, which a visitor holding no issue can do")
	Do $$$AssertTrue(##class(Contrast.API.Errors).QuotaSentence({"limit": "rate"}) = default, "a limit it does not know: the code's own sentence")
	Do $$$AssertTrue(##class(Contrast.API.Errors).Body("quota_exceeded").message = default, "no details: the code's own sentence")
	Do $$$AssertEquals(##class(Contrast.API.Errors).Body("quota_exceeded", {"limit": "issues", "value": 6}, "Told otherwise.").message, "Told otherwise.", "a route's own message still wins")
}

/// Once the weather service has reported, <code>humidity</code> is a valid <code>WeatherStatus</code>: the status of the
/// source in use, with every field the description requires and each value of its kind. Before the first report it is
/// null, the state in which the header shows nothing. A report is made with the service's test pass when none has been
/// made yet, which needs <code>CONTRAST_TEST_MODE=1</code>; the time of the last report is put back after.
Method TestWorkspaceHumidity()
{
	Set last = ""
	Try {
		If $Get(^Contrast.Weather("reportedAt")) = "" {
			If '$$$AssertStatusOK(##class(Contrast.BS.WeatherService).TestRun(), "the weather service reports once (test mode)") Quit
		}
		Set last = $Get(^Contrast.Weather("reportedAt"))
		If '$$$AssertTrue(last '= "", "the weather service has reported") Quit
		If '..Expect("GET", "/workspace", , , 200, .info) Quit
		If '$$$AssertEquals(info.%GetTypeOf("humidity"), "object", "humidity is an object once the service has reported") Quit
		Do ..AssertWeatherStatus(info.humidity)
		Do $$$AssertStatusOK(##class(Contrast.Weather.Status).Read("base", .status), "the status is read")
		Do $$$AssertEquals(info.humidity.%ToJSON(), status.%ToJSON(), "humidity is the weather status of the base workspace")
		Do $$$AssertEquals(info.humidity.source, ##class(Contrast.Setup).Setting("CONTRAST_WEATHER_SOURCE"), "of the source in use")

		Kill ^Contrast.Weather("reportedAt")
		If ..Expect("GET", "/workspace", , , 200, .before) {
			Do $$$AssertEquals(before.%GetTypeOf("humidity"), "null", "humidity is null before the first report")
		}
	} Catch ex {
		Do $$$AssertFailure("TestWorkspaceHumidity raised "_ex.DisplayString())
	}
	// The time of the last report goes back: the one found, or the test pass's own.
	If $Get(last) '= "" Set ^Contrast.Weather("reportedAt") = last
}

/// Asserts that <var>s</var> is a <code>WeatherStatus</code> as the API description gives it: every required field,
/// the enumerated values, the integers and the instants.
Method AssertWeatherStatus(s As %DynamicObject)
{
	Set instant = "[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z"
	Set missing = ""
	For key = "source", "freshness", "threshold", "minHours", "latestReading", "episode", "humidityIssue", "humidityDecision", "expected", "fixtureWindow", "label" {
		If s.%GetTypeOf(key) = "unassigned" Set missing = missing_" "_key
	}
	Do $$$AssertEquals(missing, "", "every required field of WeatherStatus is there")
	Do $$$AssertTrue($ListFind($ListBuild("live", "fixture", "off"), s.source), "source is live, fixture or off: "_s.source)
	Do $$$AssertTrue($ListFind($ListBuild("fresh", "stale", "replay", "none"), s.freshness), "freshness is fresh, stale, replay or none: "_s.freshness)
	Do $$$AssertEquals(s.%GetTypeOf("threshold")_" "_s.%GetTypeOf("minHours"), "number number", "threshold and minHours are numbers")
	Do $$$AssertTrue((s.threshold = (s.threshold \ 1)) && (s.minHours = (s.minHours \ 1)), "threshold and minHours are integers")
	If s.%GetTypeOf("latestReading") '= "null" {
		Do $$$AssertTrue($Match(s.latestReading.observedAt, instant), "the latest reading's time is an instant")
		Set rh = s.latestReading.relativeHumidity
		Do $$$AssertTrue((s.latestReading.%GetTypeOf("relativeHumidity") = "number") && (rh = (rh \ 1)) && (rh >= 0) && (rh <= 100), "its humidity is an integer from 0 to 100")
	}
	If s.%GetTypeOf("episode") '= "null" {
		Set e = s.episode
		Do $$$AssertTrue($Match(e.exposureEpisodeId, "ex-(live|fixture)-[0-9]{10}"), "the episode's id: "_e.exposureEpisodeId)
		Do $$$AssertTrue($ListFind($ListBuild("active", "ended"), e.state), "the episode is active or ended")
		Do $$$AssertTrue($Match(e.startedAt, instant), "the episode's start is an instant")
		Do $$$AssertTrue((e.%GetTypeOf("endedAt") = "null") || $Match(e.endedAt, instant), "its end is null or an instant")
		Do $$$AssertEquals(e.%GetTypeOf("hours")_" "_e.%GetTypeOf("peak"), "number number", "its hours and peak are numbers")
	}
	If s.%GetTypeOf("humidityIssue") '= "null" {
		Do $$$AssertEquals(s.humidityIssue.%GetTypeOf("uid")_" "_s.humidityIssue.%GetTypeOf("status"), "string string", "the issue has its uid and status")
	}
	Do $$$AssertTrue($ListFind($ListBuild("object", "null"), s.%GetTypeOf("humidityDecision")), "humidityDecision is an object or null")
	Do $$$AssertTrue($ListFind($ListBuild("object", "null"), s.%GetTypeOf("expected")), "expected is an object or null")
	Do $$$AssertTrue($ListFind($ListBuild("object", "null"), s.%GetTypeOf("fixtureWindow")), "fixtureWindow is an object or null")
	Do $$$AssertTrue((s.%GetTypeOf("label") = "null") || (s.label = "replay_labelled_fixture"), "label is null or the replay's")
	If s.source = "fixture" {
		Do $$$AssertEquals(s.%GetTypeOf("expected")_" "_s.%GetTypeOf("fixtureWindow")_" "_s.label, "object object replay_labelled_fixture", "the replay carries its expected block, window and label")
	}
}

/// The dashboard is linked only where the readiness answer says it answers: with no answer, with an answer that has no
/// check <code>bi</code>, or one whose check <code>bi</code> failed, there is no link; only a passed check gives one.
/// Through the route, the link follows the answer this instance last stored.
Method TestDashboardLink()
{
	Do $$$AssertEquals(##class(Contrast.API.Workspace).DashboardAnswers(""), 0, "no answer: no link")
	Do $$$AssertEquals(##class(Contrast.API.Workspace).DashboardAnswers({"state": "not_ready"}), 0, "an answer without checks: no link")
	Do $$$AssertEquals(##class(Contrast.API.Workspace).DashboardAnswers({"checks": [{"id": "plan", "state": "pass"}]}), 0, "no check bi: no link")
	Do $$$AssertEquals(##class(Contrast.API.Workspace).DashboardAnswers({"checks": [{"id": "bi", "state": "fail", "detail": "not built"}]}), 0, "check bi failed: no link")
	Do $$$AssertEquals(##class(Contrast.API.Workspace).DashboardAnswers({"checks": [{"id": "plan", "state": "fail"}, {"id": "bi", "state": "pass"}]}), 1, "check bi passed: the link")
	If ..Expect("GET", "/workspace", , , 200, .info) {
		Set answers = ##class(Contrast.API.Workspace).DashboardAnswers(##class(Contrast.Health).Stored(1))
		Do $$$AssertEquals(info.links.%GetTypeOf("biDashboard"), $Select(answers: "string", 1: "null"), "the route follows the stored answer's check bi")
	}
}

/// The dashboard's sign-in on the board: on a local install whose dashboard is linked, the answer carries
/// <code>dashboardSignIn</code> with the read-only user <code>contrast_viewer</code> and its password as the
/// instance's file of generated passwords holds it, and no other account's password; with
/// <code>CONTRAST_DEMO</code> 1 the field is never sent and the password is nowhere in the answer.
Method TestDashboardSignIn()
{
	Set saved = ""
	Try {
		Set file = ##class(Contrast.Stage.Code).UsersFile(), stream = ##class(%Stream.FileCharacter).%New()
		Quit:'$$$AssertStatusOK(stream.LinkToFile(file), "the file of generated passwords is there")
		While 'stream.AtEnd {
			Set line = $ZStrip(stream.ReadLine(), "<>W")
			If line '= "" Set password($Piece(line, " ")) = $Piece(line, " ", 2, *)
		}
		Kill stream
		Set viewer = $Get(password("contrast_viewer"))
		Quit:'$$$AssertTrue(viewer '= "", "the file holds the viewer's password")
		Set linked = ##class(Contrast.API.Workspace).DashboardAnswers(##class(Contrast.Health).Stored(1))
		If ..Expect("GET", "/workspace", , , 200, .info) {
			Do $$$AssertEquals(info.mode, "local", "a local install")
			If linked {
				Do $$$AssertEquals(info.%GetTypeOf("dashboardSignIn"), "object", "with the dashboard linked, the answer carries its sign-in")
				Do $$$AssertEquals(..Keys(info.dashboardSignIn), "userName,password", "its two fields")
				Do $$$AssertEquals(info.dashboardSignIn.userName, "contrast_viewer", "the read-only account")
				Do $$$AssertTrue(info.dashboardSignIn.password = viewer, "its password is the one the instance generated for it")
			} Else {
				Do $$$AssertEquals(info.%GetTypeOf("dashboardSignIn"), "unassigned", "with no dashboard linked, no sign-in")
			}
			Set json = info.%ToJSON(), name = ""
			For {
				Set name = $Order(password(name), 1, value)
				Quit:name=""
				Continue:(name="contrast_viewer")||(name="contrast_worklist")
				Do $$$AssertNotTrue((value '= "") && (json [ value), "the password of " _ name _ " is not in the answer")
			}
		}
		Set saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_DEMO")
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_DEMO", "1")
		Set demo = ##class(Contrast.API.Workspace).Info("base", ##class(Contrast.Workspace).Context("base"))
		Do ##class(Contrast.Test.API).RestoreSettings(saved)
		Set saved = ""
		Do $$$AssertEquals(demo.mode, "demo", "with CONTRAST_DEMO 1 the install is a demo")
		Do $$$AssertEquals(demo.%GetTypeOf("dashboardSignIn"), "unassigned", "the demo never sends the dashboard's sign-in")
		Do $$$AssertNotTrue(demo.%ToJSON() [ viewer, "the viewer's password is nowhere in the demo's answer")
	} Catch ex {
		Do $$$AssertFailure("TestDashboardSignIn raised " _ ex.DisplayString())
	}
	If saved '= "" Do ##class(Contrast.Test.API).RestoreSettings(saved)
}

/// The body for a visitor workspace on the Monday scenario: the three notices without Friday's, the visitor's
/// limits, and the simulated receipts of the current generation only, oldest first with their lines in part
/// order. On a demo install <code>mode</code> is <code>demo</code> and there is no dashboard or worklist link.
Method TestInfoOtherWorkspace()
{
	Set ws = "t-wsp-info-"_$Job, saved = ""
	Try {
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 0)
		Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen(ws)
		Set row.scenario = "monday", row.issuesRaised = 2
		$$$ThrowOnError(row.%Save())
		Set base = ##class(Contrast.Data.Workspace).KeyIdxOpen("base")
		Set plan = ##class(Contrast.Data.PlanRun).KeyIdxOpen("base", base.currentPlanId).%ConstructClone()
		Set plan.workspaceId = ws, plan.id = "pl-1-1", plan.generation = 1
		$$$ThrowOnError(plan.%Save())
		Do ..Receipt(ws, 1, "rc-1-2", "simulated", "2026-12-13", "PART009 1 2027-02-01")
		Do ..Receipt(ws, 1, "rc-1-1", "simulated", "2026-12-12", "PART007 3 2027-01-25,PART004 5 2027-01-20")
		Do ..Receipt(ws, 1, "rc-1-3", "dock", "2026-12-12", "PART004 2 2027-01-20")
		Do ..Receipt(ws, 0, "rc-0-1", "simulated", "2026-12-12", "PART004 4 2027-01-20")

		Set info = ##class(Contrast.API.Workspace).Info(ws, {"workspaceId": (ws)})
		Do $$$AssertEquals($Replace($Replace(..Keys(info), ",dashboardSignIn,", ","), ",worklistSignIn,", ","), ..#INFOFIELDS, "the answer's fields, in order")
		Set notices = "", iter = info.notices.%GetIterator()
		While iter.%GetNext(, .id) { Set notices = notices_$Select(notices = "": "", 1: ",")_id }
		Do $$$AssertEquals(notices, "material_ready_not_a_promise,expected_not_stock,priority_rule", "no Friday notice on Monday")
		Set allowed = +##class(Contrast.Setup).Setting("CONTRAST_MAX_ISSUES_PER_WORKSPACE")
		Do $$$AssertEquals(info.limits.%ToJSON(), "{""issuesUsed"":2,""issuesAllowed"":"_allowed_"}", "the visitor's limits")
		Set want = "[{""receiptId"":""rc-1-1"",""kind"":""simulated"",""shipmentId"":""sh-rc-1-1"",""receivedDate"":""2026-12-12"",""lines"":["
		Set want = want_"{""partId"":""PART004"",""quantity"":5,""expiryDate"":""2027-01-20""},{""partId"":""PART007"",""quantity"":3,""expiryDate"":""2027-01-25""}]},"
		Set want = want_"{""receiptId"":""rc-1-2"",""kind"":""simulated"",""shipmentId"":""sh-rc-1-2"",""receivedDate"":""2026-12-13"",""lines"":["
		Set want = want_"{""partId"":""PART009"",""quantity"":1,""expiryDate"":""2027-02-01""}]}]"
		Do $$$AssertEquals(info.simulatedEvents.%ToJSON(), want, "the simulated receipts of generation 1, oldest first")
		Set answers = ##class(Contrast.API.Workspace).DashboardAnswers(##class(Contrast.Health).Stored(1))
		Do $$$AssertEquals(info.mode_" "_info.links.biDashboard, "local "_$Select(answers: "/contrast/bi"_##class(Contrast.API.Workspace).#DASHBOARDPAGE, 1: ""), "a local install links the dashboard once it answers")

		Set saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_DEMO")
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_DEMO", "1")
		Set demo = ##class(Contrast.API.Workspace).Info(ws, {"workspaceId": (ws)})
		Do ##class(Contrast.Test.API).RestoreSettings(saved)
		Set saved = ""
		Do $$$AssertEquals(demo.mode_" "_demo.links.%GetTypeOf("biDashboard"), "demo null", "a demo install has no dashboard link")
		Do $$$AssertEquals(demo.links.%GetTypeOf("worklist"), "null", "nor a worklist link")
		Do $$$AssertEquals(info.links.worklist, ##class(Contrast.API.Workspace).Worklist(), "a local install links the worklist")
	} Catch ex {
		Do $$$AssertFailure("TestInfoOtherWorkspace raised "_ex.DisplayString())
	}
	If saved '= "" Do ##class(Contrast.Test.API).RestoreSettings(saved)
	Do ..Clean(ws)
}

/// Writes one receipt of workspace <var>ws</var> with its lines, each line "part quantity expiry".
ClassMethod Receipt(ws As %String, generation As %Integer, id As %String, kind As %String, received As %String, lines As %String)
{
	Set now = $ZDateTime($ZTimeStamp, 3, 1, 0)
	Set receipt = ##class(Contrast.Data.Receipt).%New()
	Set receipt.workspaceId = ws, receipt.generation = generation, receipt.id = id, receipt.kind = kind
	Set receipt.shipmentId = "sh-"_id, receipt.receivedDate = $ZDateH(received, 3)
	Set receipt.planningDate = $ZDateH("2026-12-11", 3), receipt.recordedAt = now
	$$$ThrowOnError(receipt.%Save())
	For i = 1:1:$Length(lines, ",") {
		Set one = $Piece(lines, ",", i)
		Set line = ##class(Contrast.Data.ReceiptLine).%New()
		Set line.workspaceId = ws, line.generation = generation, line.receiptId = id, line.partId = $Piece(one, " ", 1)
		Set line.shipmentLineId = "sh-"_id_"-"_i, line.lotId = "lot-"_id_"-"_i, line.quantity = $Piece(one, " ", 2)
		Set line.expiryDate = $ZDateH($Piece(one, " ", 3), 3)
		$$$ThrowOnError(line.%Save())
	}
}

/// The answer is workspace data: <code>private, no-cache</code> with the entity tag of the current plan and
/// revision and a digest of the rest of the body, and a request that holds that tag in <code>If-None-Match</code> is
/// answered 304 with no body.
Method TestWorkspaceCaching()
{
	If '..Expect("GET", "/workspace", , , 200, .info, .headers) Quit
	// The tag worked out here from the answer itself, not by the code under test: the SHA-256 of the body without
	// its context, as UTF-8 JSON, its first 16 hexadecimal characters after the plan's id and revision.
	Set rest = {}.%FromJSON(info.%ToJSON()), digest = "", hex = ""
	Do rest.%Remove("context")
	Set digest = $System.Encryption.SHAHash(256, $ZConvert(rest.%ToJSON(), "O", "UTF8"))
	For i = 1:1:8 { Set hex = hex_$ZConvert($Translate($Justify($ZHex($Ascii(digest, i)), 2), " ", "0"), "L") }
	Set tag = """"_info.context.planId_"."_info.context.revision_"."_hex_""""
	Do $$$AssertEquals(##class(Contrast.API.Workspace).Tag(info.context, info), tag, "the route's tag method gives the same tag")
	Do $$$AssertTrue($Match(tag, """"_info.context.planId_"\."_info.context.revision_"\.[0-9a-f]{16}"""), "the tag is the plan's id and revision and a digest of the rest: "_tag)
	Do $$$AssertEquals($Get(headers("CACHE-CONTROL")), "private, no-cache", "Cache-Control")
	Do $$$AssertEquals($Get(headers("ETAG")), tag, "ETag")
	Set sc = ..Call("GET", "/workspace", , {"If-None-Match": (tag)}, , .status, .headers, .text)
	Do $$$AssertStatusOK(sc, "GET /workspace with If-None-Match")
	Do $$$AssertEquals(status, 304, "the same tag answers 304")
	Do $$$AssertEquals(text, "", "with no body")
	Set sc = ..Call("GET", "/workspace", , {"If-None-Match": ("""pl-0-0.0""")}, , .status, .headers, .text)
	Do $$$AssertEquals(status, 200, "another tag answers 200")
}

/// A switch changed while the plan stands: the old tag gets the new body, whose <code>switches</code> lists it, and
/// a new tag. With the setting put back the old tag answers 304 again.
Method TestTagSwitches()
{
	Set saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_PACKING_ROUTE")
	Try {
		If '..TagBefore(.tag, .before) Quit
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_PACKING_ROUTE", "table")
		If '..TagAfter(tag, .after) Quit
		Do $$$AssertEquals(after.switches.%ToJSON(), "[{""name"":""CONTRAST_PACKING_ROUTE"",""value"":""table""}]", "the new body lists the switch")
		Do $$$AssertEquals(..Without(after, "switches"), ..Without(before, "switches"), "and nothing else changed")
	} Catch ex {
		Do $$$AssertFailure("TestTagSwitches raised "_ex.DisplayString())
	}
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	Do ..TagBack(tag)
}

/// The model's mode the workspace prefers changed while the plan stands: the old tag gets the new body with the new
/// <code>ai.preference</code>, and a new tag. With the row put back the old tag answers 304 again.
Method TestTagAi()
{
	Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen("base")
	If '$$$AssertTrue($IsObject(row), "the base workspace exists") Quit
	Set was = row.aiPreference, other = $Select(was = "rules": "live", 1: "rules")
	Try {
		If '..TagBefore(.tag, .before) Quit
		&sql(UPDATE Contrast_Data.Workspace SET aiPreference = :other WHERE id = 'base')
		If '$$$AssertEquals(SQLCODE, 0, "the preference is changed") Quit
		If '..TagAfter(tag, .after) Quit
		Do $$$AssertEquals(after.ai.preference, other, "the new body carries the new preference")
		Do $$$AssertEquals(..Without(after, "ai"), ..Without(before, "ai"), "and nothing else changed")
	} Catch ex {
		Do $$$AssertFailure("TestTagAi raised "_ex.DisplayString())
	}
	&sql(UPDATE Contrast_Data.Workspace SET aiPreference = :was WHERE id = 'base')
	Do ..TagBack(tag)
}

/// Humidity changed while the plan stands: with the weather service's report removed the old tag gets the new body,
/// whose <code>humidity</code> is null, and a new tag. With the report's time put back the old tag answers 304 again.
Method TestTagHumidity()
{
	Set reported = $Get(^Contrast.Weather("reportedAt"))
	If '$$$AssertTrue(reported '= "", "the weather service has reported (Contrast.Test.Workspace:TestWorkspaceHumidity makes it)") Quit
	Try {
		If '..TagBefore(.tag, .before) Quit
		Kill ^Contrast.Weather("reportedAt")
		If '..TagAfter(tag, .after) Quit
		Do $$$AssertEquals(before.%GetTypeOf("humidity")_" "_after.%GetTypeOf("humidity"), "object null", "the new body has no humidity")
		Do $$$AssertEquals(..Without(after, "humidity"), ..Without(before, "humidity"), "and nothing else changed")
	} Catch ex {
		Do $$$AssertFailure("TestTagHumidity raised "_ex.DisplayString())
	}
	Set ^Contrast.Weather("reportedAt") = reported
	Do ..TagBack(tag)
}

/// The links changed while the plan stands: when the stored readiness answer turns check <code>bi</code> the other way
/// (passed where it had not, or not passed where it had), the old tag gets the new body, with the dashboard's address
/// or with none, and a new tag. The answer written here is the stored one with that check turned, dated so long ago
/// that no readiness request or route guard serves it; the stored answer is put back after, and the old tag answers
/// 304 again. With no stored answer it fails, saying so, and changes nothing.
Method TestTagLinks()
{
	Set stored = $Get(^Contrast.Health("ready")), tag = ""
	Try {
		If '$$$AssertTrue(stored '= "", "a readiness answer is stored") Quit
		Set answer = {}.%FromJSON($ListGet(stored, 2))
		Set passed = ##class(Contrast.API.Workspace).DashboardAnswers(answer)
		If '..TagBefore(.tag, .before) Quit
		Set link = "/contrast/bi"_##class(Contrast.API.Workspace).#DASHBOARDPAGE
		Do $$$AssertEquals(before.links.%GetTypeOf("biDashboard"), $Select(passed: "string", 1: "null"), "the body links the dashboard only while check bi has passed")
		Set iter = answer.checks.%GetIterator()
		While iter.%GetNext(, .check) {
			If check.id = "bi" Set check.state = $Select(passed: "fail", 1: "pass")
		}
		Set ^Contrast.Health("ready") = $ListBuild(0, answer.%ToJSON())
		If '..TagAfter(tag, .after) Quit
		If passed {
			Do $$$AssertEquals(after.links.%GetTypeOf("biDashboard"), "null", "check bi no longer passed: the new body links no dashboard")
			Do $$$AssertEquals(after.%GetTypeOf("dashboardSignIn"), "unassigned", "and gives no sign-in for it")
		} Else {
			Do $$$AssertEquals(after.links.biDashboard, link, "check bi passed: the new body links the dashboard")
			Do $$$AssertEquals(after.%GetTypeOf("dashboardSignIn"), "object", "and gives its sign-in")
		}
		// The dashboard's sign-in comes and goes with its link; nothing else changes.
		Do $$$AssertEquals(..Without({}.%FromJSON(..Without(after, "links")), "dashboardSignIn"), ..Without({}.%FromJSON(..Without(before, "links")), "dashboardSignIn"), "and nothing else changed")
	} Catch ex {
		Do $$$AssertFailure("TestTagLinks raised "_ex.DisplayString())
	}
	If stored '= "" Set ^Contrast.Health("ready") = stored
	Do ..TagBack(tag)
}

/// Reads the route and gives its tag and body; fails the test when it does not answer 200 with a tag.
Method TagBefore(Output tag As %String, Output body As %DynamicObject) As %Boolean
{
	Set tag = "", body = ""
	If '..Expect("GET", "/workspace", , , 200, .body, .headers) Quit 0
	Set tag = $Get(headers("ETAG"))
	Quit $$$AssertTrue(tag '= "", "the route gives a tag")
}

/// Sends the old tag <var>tag</var> after a change: the route answers 200 with the new body and a new tag.
Method TagAfter(tag As %String, Output body As %DynamicObject) As %Boolean
{
	Set body = ""
	If '..Expect("GET", "/workspace", {"If-None-Match": (tag)}, , 200, .body, .headers) Quit 0
	Do $$$AssertTrue($Get(headers("ETAG")) '= tag, "a new tag")
	Do $$$AssertEquals(body.context.planId_"."_body.context.revision, $Piece($Extract(tag, 2, *), ".", 1, 2), "the plan and revision did not move")
	Quit 1
}

/// After a test has put its change back, the old tag <var>tag</var> answers 304 again.
Method TagBack(tag As %String)
{
	If tag = "" Quit
	Set sc = ..Call("GET", "/workspace", , {"If-None-Match": (tag)}, , .status, .headers, .text)
	Do $$$AssertEquals(status, 304, "with the change put back, the old tag answers 304")
}

/// The body <var>body</var> as JSON without its member <var>name</var>.
ClassMethod Without(body As %DynamicObject, name As %String) As %String
{
	Set copy = {}.%FromJSON(body.%ToJSON())
	Do copy.%Remove(name)
	Quit copy.%ToJSON()
}

/// The route takes <code>scenario</code> only: another parameter, or the scenario given twice, answers
/// <code>400 bad_request</code> naming it; a scenario that is not enabled answers <code>404 not_found</code>.
Method TestWorkspaceParameters()
{
	Do ..Refused("GET", "/workspace?limit=5", , , 400, "bad_request", "limit", "unknown")
	Do ..Refused("GET", "/workspace?scenario=friday&scenario=friday", , , 400, "bad_request", "scenario", "malformed")
	Do ..Refused("GET", "/workspace?scenario=sunday", , , 400, "bad_request", "scenario", "out_of_range")
	Do ..Refused("GET", "/workspace?scenario=monday", , , 404, "not_found")
	Do ..Expect("GET", "/workspace?scenario=friday", , , 200, .info)
}

/// <code>POST /workspace</code> on a local install: 200, <code>created</code> false, no visitor, the base workspace's
/// context and no cookie, with no body and with the empty object; nothing is created.
Method TestCreateLocal()
{
	Set before = ..Footprint(), rows = ##class(Contrast.Test.API).Count("Workspace")
	For body = "", "{}" {
		Set name = "POST /workspace with "_$Select(body = "": "no body", 1: "the body {}")
		If '..Expect("POST", "/workspace", {"X-Contrast-Request": "1"}, body, 200, .answer, .headers) Continue
		Do $$$AssertEquals(..Keys(answer), "created,visitorId,context", name_": the fields")
		Do $$$AssertEquals(answer.%GetTypeOf("created")_" "_answer.created, "boolean 0", name_": created is false")
		Do $$$AssertEquals(answer.%GetTypeOf("visitorId"), "null", name_": no visitor")
		Do $$$AssertEquals(answer.context.%ToJSON(), ##class(Contrast.Workspace).Context("base").%ToJSON(), name_": the base workspace's context")
		Do $$$AssertEquals($Data(headers("SET-COOKIE")), 0, name_": no cookie")
		Do $$$AssertEquals($Get(headers("CACHE-CONTROL")), "no-store", name_": no-store")
	}
	Do $$$AssertEquals(##class(Contrast.Test.API).Count("Workspace"), rows, "no workspace was created")
	Do $$$AssertEquals(..Footprint(), before, "nothing was written")
}

/// <code>POST /workspace</code> refuses a call without the change marker (<code>403 csrf</code>), a query
/// parameter, a body that is not JSON or not an object, and a body field (<code>400 bad_request</code>).
Method TestCreateRefusals()
{
	Do ..Refused("POST", "/workspace", , , 403, "csrf")
	Do ..Refused("POST", "/workspace", {"X-Contrast-Request": "0"}, , 403, "csrf")
	Do ..Refused("POST", "/workspace?scenario=friday", {"X-Contrast-Request": "1"}, , 400, "bad_request", "scenario", "unknown")
	Do ..Refused("POST", "/workspace", {"X-Contrast-Request": "1"}, "{""visitorId"": ""5f0c9a1e77b2d340""}", 400, "bad_request", "visitorId", "unknown")
	Do ..Refused("POST", "/workspace", {"X-Contrast-Request": "1"}, "[]", 400, "bad_request", "body", "malformed")
	Do ..Refused("POST", "/workspace", {"X-Contrast-Request": "1"}, "{", 400, "bad_request", "body", "malformed")
	Do ..Refused("POST", "/workspace", {"X-Contrast-Request": "1", "Content-Type": "text/plain"}, "{}", 400, "bad_request", "Content-Type", "malformed")
}

/// On an instance whose first start stopped before stage <code>data</code> was done, so the base workspace has no
/// row: both workspace routes answer <code>503 not_ready</code> naming check <code>data</code>, with
/// <code>Retry-After: 5</code>, and the change marker is still checked first on <code>POST /workspace</code>.
Method TestNotReadyBeforeData()
{
	Set stage = ##class(Contrast.Data.InstallStage).KeyIdxOpen("data")
	If '$$$AssertTrue('$IsObject(stage) || (stage.state '= "done"), "this instance stopped before stage data was done") Quit
	If '$$$AssertTrue('##class(Contrast.Data.Workspace).KeyIdxExists("base"), "the base workspace has no row") Quit
	For method = "POST", "GET" {
		Set sc = ..Call(method, "/workspace", , {"X-Contrast-Request": "1"}, , .status, .headers, .text)
		If '$$$AssertStatusOK(sc, method_" /workspace") Continue
		Set body = ..Parse(text)
		Do $$$AssertEquals(status_" "_$Select($IsObject(body): body.code, 1: text), "503 not_ready", method_" /workspace answers 503 not_ready")
		If $IsObject(body) Do $$$AssertEquals(body.details.failedChecks.%ToJSON(), "[""data""]", method_" /workspace: failedChecks names check data")
		Do $$$AssertEquals($Get(headers("RETRY-AFTER")), 5, method_" /workspace: Retry-After 5")
	}
	Do ..Refused("POST", "/workspace", , , 403, "csrf")
	Do $$$AssertTrue('##class(Contrast.Data.Workspace).KeyIdxExists("base"), "still no base workspace")
}

/// The operator's commands are on no route.
Method TestRoutesNotServed()
{
	Set map = ##class(%Dictionary.CompiledXData).%OpenId("Contrast.API.Dispatch||UrlMap")
	If $$$AssertTrue($IsObject(map), "the route table is compiled") {
		Set table = map.Data.Read(1000000)
		Do $$$AssertTrue(table '[ "Contrast.Operator", "no route calls Contrast.Operator")
		Do $$$AssertTrue(table [ "Contrast.API.Workspace:createWorkspace", "the route table names createWorkspace")
	}
}

/// A refresh on F1, where nothing has changed since the plan: <code>200</code> with <code>published</code> false, no
/// previous plan and the id of its operation, which has succeeded with that result and is read so by
/// <code>GET /operations/{operationId}</code>; the plan stands and the request records no event. No key is asked
/// for. The change marker is required, and a body other than the empty object is refused. Only the base workspace's
/// rows are counted, so the worker's own writes meanwhile do not count.
Method TestRefresh()
{
	Set made = "", cid = ""
	Try {
		Set plan = ..Column("SELECT currentPlanId FROM Contrast_Data.Workspace WHERE id = 'base'")
		Set operations = ##class(Contrast.Test.API).Count("Operation", "base")
		If ..Expect("POST", "/plan/refresh", {"X-Contrast-Request": "1"}, , 200, .answer, .got) {
			Set made = answer.operationId
			Do $$$AssertEquals(..Keys(answer), "published,previousPlanId,operationId,context", "the answer's fields, in order")
			Do $$$AssertEquals(answer.%GetTypeOf("published")_" "_answer.published, "boolean 0", "nothing to publish on F1")
			Do $$$AssertEquals(answer.%GetTypeOf("previousPlanId"), "null", "so no previous plan")
			Do $$$AssertTrue($Match(made, "op-[0-9]+-[0-9]+"), "the id of its operation")
			Do $$$AssertEquals(answer.context.planId, plan, "the plan stands")
			Do $$$AssertEquals(answer.context.%ToJSON(), ##class(Contrast.Workspace).Context("base").%ToJSON(), "the base workspace's context")
			Set row = ##class(Contrast.Data.Operation).KeyIdxOpen("base", made)
			If $$$AssertTrue($IsObject(row), "its operation is recorded") {
				Do $$$AssertEquals(row.kind_" "_row.state_" "_row.objectType_" "_row.objectId, "plan_refresh succeeded workspace base", "a refresh of the workspace, succeeded")
				Do $$$AssertEquals(row.result, "{""published"":false,""previousPlanId"":null}", "its result")
				Set cid = $Get(got("X-CORRELATION-ID"))
				Do $$$AssertEquals(row.correlationId, cid, "under the request's correlation id")
			}
			If ..Expect("GET", "/operations/"_made, , , 200, .read) {
				Set view = read.operation
				Do $$$AssertEquals(view.kind_" "_view.state_" "_view.%GetTypeOf("step")_" "_view.%GetTypeOf("deadlineAt")_" "_view.pollAfterSeconds, "plan_refresh succeeded null null 0", "read as succeeded, with no step, no deadline and no further poll")
				Do $$$AssertEquals(view.result.%ToJSON(), "{""published"":false,""previousPlanId"":null}", "with its result")
			}
		}
		Do $$$AssertEquals(..Column("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = 'base' AND correlationId = ?", cid), 0, "no event is recorded under the request's correlation id")
		Do $$$AssertEquals(##class(Contrast.Test.API).Count("Operation", "base"), operations + 1, "one operation is written")
		Do ..Refused("POST", "/plan/refresh", , , 403, "csrf")
		Do ..Refused("POST", "/plan/refresh", {"X-Contrast-Request": "1"}, "{""force"":true}", 400, "bad_request", "force", "unknown")
		Do ..Refused("POST", "/plan/refresh?force=1", {"X-Contrast-Request": "1"}, , 400, "bad_request", "force", "unknown")
		Do $$$AssertEquals(##class(Contrast.Test.API).Count("Operation", "base"), operations + 1, "a refused request writes no operation")
	} Catch ex {
		Do $$$AssertFailure("TestRefresh raised "_ex.DisplayString())
	}
	Do ..RemoveOperations(made)
}

/// While another process holds the workspace lock, a refresh waits at most <code>CONTRAST_LOCK_WAIT_SECONDS</code>
/// and then answers <code>202</code> with the refresh of the current generation that is running, its
/// <code>Location</code> and the context, ending nothing; with none running it answers <code>503 workspace_busy</code>.
Method TestRefreshRunning()
{
	Set g = ..Generation(), running = ..OperationId(g, 20), operations = ##class(Contrast.Test.API).Count("Operation")
	Try {
		Set wait = +##class(Contrast.Setup).Setting("CONTRAST_LOCK_WAIT_SECONDS")
		Do ##class(Contrast.Test.Operations).Operation(running, g, "plan_refresh", "workspace", "base", "running")
		Kill ^IRIS.Temp.ContrastWorkspaceTest("base")
		Job ##class(Contrast.Test.Workspace).HoldLock("base", (2 * wait) + 6)
		For i = 1:1:50 { Quit:$Get(^IRIS.Temp.ContrastWorkspaceTest("base"))  Hang 0.1 }
		If $$$AssertTrue($Get(^IRIS.Temp.ContrastWorkspaceTest("base")), "another process holds the lock") {
			Set started = $ZHorolog
			If ..Expect("POST", "/plan/refresh", {"X-Contrast-Request": "1"}, , 202, .answer, .got) {
				Set waited = $ZHorolog - started
				Do $$$AssertTrue((waited >= (wait - 0.5)) && (waited < (wait + 3)), "it waited about "_wait_" s ("_$Justify(waited, 0, 1)_" s)")
				Do $$$AssertEquals(..Keys(answer), "operation,context", "the operation and the context")
				Do $$$AssertEquals(answer.operation.operationId_" "_answer.operation.kind_" "_answer.operation.state, running_" plan_refresh running", "the refresh that is running")
				Do $$$AssertEquals(answer.operation.pollAfterSeconds, 1, "to be read again in a second")
				Do $$$AssertEquals($Get(got("LOCATION")), "/contrast/api/v1/operations/"_running, "its Location")
				Do $$$AssertEquals(answer.context.workspaceId, "base", "the base workspace's context")
			}
			Do $$$AssertEquals(..Column("SELECT state FROM Contrast_Data.Operation WHERE workspaceId = 'base' AND id = ?", running), "running", "nothing is ended")
			&sql(UPDATE Contrast_Data.Operation SET state = 'succeeded', endedAt = CURRENT_TIMESTAMP WHERE workspaceId = 'base' AND id = :running)
			Do ..Refused("POST", "/plan/refresh", {"X-Contrast-Request": "1"}, , 503, "workspace_busy")
			Do $$$AssertEquals(##class(Contrast.Test.API).Count("Operation"), operations + 1, "neither request wrote an operation")
		}
		// The holder's own end releases the lock; wait for it before the row is removed.
		Lock +^Contrast.Lock("base"):((2 * wait) + 10)
		Lock -^Contrast.Lock("base")
	} Catch ex {
		Do $$$AssertFailure("TestRefreshRunning raised "_ex.DisplayString())
	}
	Kill ^IRIS.Temp.ContrastWorkspaceTest("base")
	Do ..RemoveOperations(running)
}

/// A refresh whose owner died is ended once and a new one runs: a refresh planted running with no lock held is read
/// by <code>GET /operations/{operationId}</code> as running and left so; the next refresh, granted the lock, ends it
/// as failed with <code>server_error</code> and one warning line <code>refresh_interrupted</code>, then runs and
/// answers <code>200</code>; a later refresh leaves its end as it was. A refresh of an earlier generation left
/// running is ended so too, with its own line.
Method TestRefreshOwnerDied()
{
	Set g = ..Generation(), dead = ..OperationId(g, 21), older = ..OperationId(g - 1, 26), made = ""
	Try {
		Do ##class(Contrast.Test.Operations).Operation(dead, g, "plan_refresh", "workspace", "base", "running")
		Do ##class(Contrast.Test.Operations).Operation(older, g - 1, "plan_refresh", "workspace", "base", "running")
		If ..Expect("GET", "/operations/"_dead, , , 200, .read) {
			Do $$$AssertEquals(read.operation.state, "running", "a read answers it as it stands")
		}
		Do $$$AssertEquals(..Column("SELECT state FROM Contrast_Data.Operation WHERE workspaceId = 'base' AND id = ?", dead), "running", "and leaves it running")
		Set mark = ##class(Contrast.Test.Analysis).LastLogId()
		If ..Expect("POST", "/plan/refresh", {"X-Contrast-Request": "1"}, , 200, .answer) {
			Set made = answer.operationId
			Do $$$AssertTrue((made '= "") && (made '= dead), "a new refresh ran: "_made)
		}
		Set row = ##class(Contrast.Data.Operation).KeyIdxOpen("base", dead)
		If $$$AssertTrue($IsObject(row), "the dead refresh's row is kept") {
			Do $$$AssertEquals(row.state_" "_row.errorCode, "failed server_error", "it is ended as failed, server_error")
			Do $$$AssertTrue(row.endedAt '= "", "with its end")
			Set ended = row.endedAt
		}
		Do $$$AssertEquals(##class(Contrast.Test.Analysis).LogLines(mark, "refresh_interrupted", dead_" interrupted"), 1, "one line refresh_interrupted names it")
		Set row = ##class(Contrast.Data.Operation).KeyIdxOpen("base", older)
		If $$$AssertTrue($IsObject(row), "the earlier generation's dead refresh is kept") {
			Do $$$AssertEquals(row.state_" "_row.errorCode_" "_row.generation, "failed server_error "_(g - 1), "it is ended as failed, server_error, in its own generation")
			Do $$$AssertTrue(row.endedAt '= "", "with its end")
			Set olderEnded = row.endedAt
		}
		Do $$$AssertEquals(##class(Contrast.Test.Analysis).LogLines(mark, "refresh_interrupted", older_" interrupted"), 1, "one line refresh_interrupted names it too")
		Hang 1.1
		Set again = ""
		If ..Expect("POST", "/plan/refresh", {"X-Contrast-Request": "1"}, , 200, .answer) Set again = answer.operationId
		Set row = ##class(Contrast.Data.Operation).KeyIdxOpen("base", dead)
		Do $$$AssertEquals(row.state_" "_row.endedAt, "failed "_$Get(ended), "a later refresh leaves its end as it was")
		Do $$$AssertEquals(##class(Contrast.Test.Analysis).LogLines(mark, "refresh_interrupted", dead_" interrupted"), 1, "and writes no second line about it")
		Set row = ##class(Contrast.Data.Operation).KeyIdxOpen("base", older)
		Do $$$AssertEquals(row.state_" "_row.endedAt, "failed "_$Get(olderEnded), "nor about the earlier generation's")
		Do $$$AssertEquals(##class(Contrast.Test.Analysis).LogLines(mark, "refresh_interrupted", older_" interrupted"), 1, "which has one line still")
		Do $$$AssertEquals(..Column("SELECT state FROM Contrast_Data.Operation WHERE workspaceId = 'base' AND id = ?", made), "succeeded", "the new refresh succeeded")
		Do ..RemoveOperations(again)
	} Catch ex {
		Do $$$AssertFailure("TestRefreshOwnerDied raised "_ex.DisplayString())
	}
	Do ..RemoveOperations(dead_","_older_","_made)
}

/// The generation of a refresh: one asked for an earlier generation is refused <code>409 generation_ended</code> with
/// the current one; one whose workspace moved to another generation while it waited for the lock is refused so under
/// the lock, before it writes anything. The test moves the base workspace's generation for that time only, under the
/// lock, and puts it back under the lock.
Method TestRefreshGeneration()
{
	Set g = ..Generation(), before = ..Footprint()
	Try {
		Set answer = ""
		Do ..Refused("POST", "/plan/refresh", {"X-Contrast-Request": "1", "X-Contrast-Generation": (g + 7)}, , 409, "generation_ended")
		Kill ^IRIS.Temp.ContrastWorkspaceTest("base")
		Job ##class(Contrast.Test.Workspace).MoveGeneration("base", 2)
		For i = 1:1:50 { Quit:$Get(^IRIS.Temp.ContrastWorkspaceTest("base"))  Hang 0.1 }
		If $$$AssertTrue($Get(^IRIS.Temp.ContrastWorkspaceTest("base")), "another process holds the lock") {
			If ..Expect("POST", "/plan/refresh", {"X-Contrast-Request": "1"}, , 409, .answer) {
				Do $$$AssertEquals(answer.code_" "_answer.details.currentGeneration, "generation_ended "_(g + 1), "the generation read under the lock is named")
			}
			Lock +^Contrast.Lock("base"):20
			If $$$AssertTrue($Test, "the lock is had back") {
				&sql(UPDATE Contrast_Data.Workspace SET generation = :g WHERE id = 'base')
				Lock -^Contrast.Lock("base")
			}
		}
	} Catch ex {
		Do $$$AssertFailure("TestRefreshGeneration raised "_ex.DisplayString())
	}
	Kill ^IRIS.Temp.ContrastWorkspaceTest("base")
	Do $$$AssertEquals(..Generation(), g, "the generation is put back")
	Do $$$AssertEquals(..Footprint(), before, "nothing was written")
}

/// For <method>TestRefreshGeneration</method>: holds the workspace lock of <var>ws</var> in its own process, moves
/// the workspace to its next generation after <var>seconds</var>, and releases the lock.
ClassMethod MoveGeneration(ws As %String, seconds As %Integer)
{
	Lock +^Contrast.Lock(ws):10
	If '$Test Quit
	Set ^IRIS.Temp.ContrastWorkspaceTest(ws) = 1
	Hang seconds
	&sql(UPDATE Contrast_Data.Workspace SET generation = generation + 1 WHERE id = :ws)
	Lock -^Contrast.Lock(ws)
}

/// A refresh after a change in the product publishes: the last ready order of the plan, with no release, is marked
/// shipped in <code>SC_Data.SalesOrder</code>, and the refresh answers <code>200</code> with <code>published</code>
/// true, the plan before it as <code>previousPlanId</code> and the new plan in its context, one revision on; the new
/// plan's run has the cause <code>refresh</code>. The order's status is then put back and a second refresh publishes
/// the plan of F1 again (the same digest as the plan before the test), with the test's plan as its previous one. The
/// base workspace is left two plan revisions on, so the test needs an F1 of its own.
Method TestRefreshPublished()
{
	Set order = "", status = "", made = ""
	Try {
		Set before = ##class(Contrast.Workspace).Context("base")
		If '$$$AssertTrue($IsObject(before), "the base workspace has a context") Quit
		Set plan = before.planId, digest = ..Column("SELECT planDigest FROM Contrast_Data.PlanRun WHERE workspaceId = 'base' AND id = ?", plan)
		Set order = ..Column("SELECT TOP 1 orderId FROM Contrast_Data.PlanLine WHERE workspaceId = 'base' AND planId = ? AND state = 'ready' AND releaseId IS NULL ORDER BY position DESC", plan)
		If '$$$AssertTrue(order '= "", "a ready order with no release is found in the plan") Quit
		Set status = ..Column("SELECT orderStatus FROM SC_Data.SalesOrder WHERE uid = ?", order)
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "UPDATE SC_Data.SalesOrder SET orderStatus = 'Shipped' WHERE uid = ?", order)
		If '$$$AssertEquals(rs.%SQLCODE, 0, "the order "_order_" is shipped in the product") Set order = "" Quit
		If ..Expect("POST", "/plan/refresh", {"X-Contrast-Request": "1"}, , 200, .answer) {
			Set made = answer.operationId, newPlan = answer.context.planId
			Do $$$AssertEquals(answer.%GetTypeOf("published")_" "_answer.published, "boolean 1", "the changed plan is published")
			Do $$$AssertEquals(answer.%GetTypeOf("previousPlanId")_" "_answer.previousPlanId, "string "_plan, "the plan before it is the previous one")
			Do $$$AssertTrue((newPlan '= "") && (newPlan '= plan), "the context names the new plan: "_newPlan)
			Do $$$AssertEquals(answer.context.planRevision, before.planRevision + 1, "one plan revision on")
			Do $$$AssertEquals(..Column("SELECT currentPlanId FROM Contrast_Data.Workspace WHERE id = 'base'"), newPlan, "it is the workspace's current plan")
			Do $$$AssertEquals(..Column("SELECT cause FROM Contrast_Data.PlanRun WHERE workspaceId = 'base' AND id = ?", newPlan), "refresh", "its run has the cause refresh")
			Do $$$AssertEquals(..Column("SELECT result FROM Contrast_Data.Operation WHERE workspaceId = 'base' AND id = ?", made), "{""published"":true,""previousPlanId"":"""_plan_"""}", "the operation's result says so")
			Do $$$AssertEquals(..Column("SELECT COUNT(*) FROM Contrast_Data.PlanLine WHERE workspaceId = 'base' AND planId = ? AND orderId = ?", newPlan, order), 0, "the shipped order has left the plan")
		}
	} Catch ex {
		Do $$$AssertFailure("TestRefreshPublished raised "_ex.DisplayString())
	}
	If order '= "" {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "UPDATE SC_Data.SalesOrder SET orderStatus = ? WHERE uid = ?", status, order)
		If $$$AssertEquals(rs.%SQLCODE, 0, "the order's status is put back") {
			Set again = ""
			If ..Expect("POST", "/plan/refresh", {"X-Contrast-Request": "1"}, , 200, .answer) {
				Set again = answer.operationId
				Do $$$AssertEquals(answer.published_" "_answer.previousPlanId, "1 "_$Get(newPlan), "the next refresh publishes again, after the test's plan")
				Do $$$AssertEquals(..Column("SELECT planDigest FROM Contrast_Data.PlanRun WHERE workspaceId = 'base' AND id = ?", answer.context.planId), digest, "the plan of F1 again")
				Do $$$AssertEquals(..Column("SELECT cause FROM Contrast_Data.PlanRun WHERE workspaceId = 'base' AND id = ?", answer.context.planId), "refresh", "with the cause refresh")
			}
			Do ..RemoveOperations(again)
		}
	}
	Do ..RemoveOperations(made)
}

/// The generation is read again before publication: while a refresh holds the lock and plans, another process
/// moves the base workspace to its next generation without the lock (the state the lock prevents). The refresh
/// answers <code>409 generation_ended</code> with the new generation, publishes nothing, and its operation is failed
/// with <code>generation_ended</code>. The generation is put back under the lock.
Method TestRefreshGenerationMoved()
{
	Set g = ..Generation(), moved = ""
	Try {
		Set plan = ..Column("SELECT currentPlanId FROM Contrast_Data.Workspace WHERE id = 'base'")
		If '$$$AssertEquals(..Column("SELECT COUNT(*) FROM Contrast_Data.Operation WHERE workspaceId = 'base' AND kind = 'plan_refresh' AND state = 'running'"), 0, "no refresh is running before the test") Quit
		Kill ^IRIS.Temp.ContrastWorkspaceTest("base")
		Job ##class(Contrast.Test.Workspace).MoveGenerationWhilePlanning("base", 30)
		For i = 1:1:50 { Quit:$Get(^IRIS.Temp.ContrastWorkspaceTest("base"))  Hang 0.1 }
		If $$$AssertTrue($Get(^IRIS.Temp.ContrastWorkspaceTest("base")), "another process waits for the refresh") {
			If ..Expect("POST", "/plan/refresh", {"X-Contrast-Request": "1"}, , 409, .answer) {
				Do $$$AssertEquals(answer.code_" "_answer.details.currentGeneration, "generation_ended "_(g + 1), "the generation read before publication is named")
			}
			// The other process stops waiting now, so that it cannot move the generation under a later request.
			Set ^IRIS.Temp.ContrastWorkspaceTest("base", "stop") = 1
			For i = 1:1:50 { Quit:$Get(^IRIS.Temp.ContrastWorkspaceTest("base", "done"))  Hang 0.1 }
			Do $$$AssertTrue($Get(^IRIS.Temp.ContrastWorkspaceTest("base", "done")), "the other process has ended")
			Set moved = $Get(^IRIS.Temp.ContrastWorkspaceTest("base", "moved"))
			If $$$AssertTrue(moved '= "", "the generation moved while the refresh "_moved_" was running") {
				Do $$$AssertEquals(..Column("SELECT state||' '||errorCode FROM Contrast_Data.Operation WHERE workspaceId = 'base' AND id = ?", moved), "failed generation_ended", "its operation is failed, generation_ended")
			}
			Do $$$AssertEquals(..Column("SELECT currentPlanId FROM Contrast_Data.Workspace WHERE id = 'base'"), plan, "nothing is published")
		}
	} Catch ex {
		Do $$$AssertFailure("TestRefreshGenerationMoved raised "_ex.DisplayString())
	}
	Lock +^Contrast.Lock("base"):40
	If $$$AssertTrue($Test, "the lock is had back") {
		&sql(UPDATE Contrast_Data.Workspace SET generation = :g WHERE id = 'base')
		Lock -^Contrast.Lock("base")
	}
	Kill ^IRIS.Temp.ContrastWorkspaceTest("base")
	Do $$$AssertEquals(..Generation(), g, "the generation is put back")
	If moved '= "" Do ..RemoveOperations(moved)
}

/// For <method>TestRefreshGenerationMoved</method>: waits at most <var>seconds</var> for a refresh of <var>ws</var>
/// marked running, then moves the workspace to its next generation without the lock and names that refresh in
/// <code>^IRIS.Temp.ContrastWorkspaceTest(ws, "moved")</code>. The refresh is then planning, since its operation is
/// written just before the plan is made. It stops waiting once <code>^IRIS.Temp.ContrastWorkspaceTest(ws, "stop")</code>
/// is set, and sets <code>^IRIS.Temp.ContrastWorkspaceTest(ws, "done")</code> when it ends.
ClassMethod MoveGenerationWhilePlanning(ws As %String, seconds As %Integer)
{
	Set ^IRIS.Temp.ContrastWorkspaceTest(ws) = 1
	Set until = $ZHorolog + seconds, id = ""
	While (id = "") && ($ZHorolog < until) && '$Data(^IRIS.Temp.ContrastWorkspaceTest(ws, "stop")) {
		&sql(SELECT TOP 1 id INTO :id FROM Contrast_Data.Operation WHERE workspaceId = :ws AND kind = 'plan_refresh' AND state = 'running')
		If SQLCODE '= 0 Set id = "" Hang 0.005
	}
	If id '= "" {
		&sql(UPDATE Contrast_Data.Workspace SET generation = generation + 1 WHERE id = :ws)
		Set ^IRIS.Temp.ContrastWorkspaceTest(ws, "moved") = id
	}
	Set ^IRIS.Temp.ContrastWorkspaceTest(ws, "done") = 1
}

/// Reading an operation reads the caller's workspace only: another workspace's operation id, and one of the same
/// form that never existed, are answered with the same <code>404 not_found</code>; in the caller's workspace a
/// current operation answers <code>200</code> and one of an ended generation <code>409 generation_ended</code> with
/// the current generation.
Method TestOperationOtherWorkspace()
{
	Set g = ..Generation(), other = "t-wsp-ops-"_$Job
	Set theirs = ..OperationId(g, 22), never = ..OperationId(g, 23), ours = ..OperationId(g, 24), old = ..OperationId(g - 1, 25)
	Try {
		Do ##class(Contrast.Test.API).MakeWorkspace(other, g, 0)
		Do ##class(Contrast.Test.Operations).Operation(theirs, g, "plan_refresh", "workspace", other, "succeeded", , other)
		Do ##class(Contrast.Test.Operations).Operation(ours, g, "plan_refresh", "workspace", "base", "succeeded")
		Do ##class(Contrast.Test.Operations).Operation(old, g - 1, "plan_refresh", "workspace", "base", "succeeded")
		Set said = ""
		If ..Expect("GET", "/operations/"_theirs, , , 404, .answer) Set said = answer.code_" "_answer.message
		Do $$$AssertEquals(said, "not_found No operation by that name in this workspace.", "another workspace's operation is not found")
		If ..Expect("GET", "/operations/"_never, , , 404, .answer) {
			Do $$$AssertEquals(answer.code_" "_answer.message, said, "one that never existed is answered alike")
		}
		If ..Expect("GET", "/operations/"_ours, , , 200, .answer) {
			Do $$$AssertEquals(answer.operation.operationId_" "_answer.operation.state, ours_" succeeded", "the caller's current operation")
		}
		If ..Expect("GET", "/operations/"_old, , , 409, .answer) {
			Do $$$AssertEquals(answer.code_" "_answer.details.currentGeneration, "generation_ended "_g, "one of an ended generation names the current one")
		}
	} Catch ex {
		Do $$$AssertFailure("TestOperationOtherWorkspace raised "_ex.DisplayString())
	}
	&sql(DELETE FROM Contrast_Data.Operation WHERE workspaceId = :other)
	Do ..RemoveOperations(ours_","_old)
	Do ..Clean(other)
}

/// The base workspace's current generation.
ClassMethod Generation() As %Integer
{
	Quit ##class(Contrast.Test.Operations).Generation()
}

/// An operation id of these tests in <var>generation</var>: numbered from 900000 up, far above any the installation
/// reaches on a test run.
ClassMethod OperationId(generation As %Integer, n As %Integer) As %String
{
	Quit "op-"_generation_"-"_(900000 + n)
}

/// Removes the base workspace's operations named in <var>ids</var> (comma separated; empty entries are skipped).
ClassMethod RemoveOperations(ids As %String)
{
	For i = 1:1:$Length(ids, ",") {
		Set id = $Piece(ids, ",", i)
		If id = "" Continue
		&sql(DELETE FROM Contrast_Data.Operation WHERE workspaceId = 'base' AND id = :id)
	}
}

/// The first column of the first row of <var>sql</var> with its arguments, or "" when there is no row.
ClassMethod Column(sql As %String, args...) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// No refusal is kept for its idempotency key. <method>Contrast.Workspace.Remember</method> stores a success
/// (<code>2xx</code>) only: for a 4xx, a 429 or a 5xx it answers OK and writes no row, even with the key and the lock
/// held. An error answer sent while the request holds its key and the workspace lock writes no row either. A success
/// is still stored. It runs on a test workspace of its own, removed after.
Method TestRefusalNotStored()
{
	New %request, %response
	Set ws = "t-wsp-refusal-"_$Job, n = 0
	Try {
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 0)
		For status = 400, 404, 409, 410, 413, 422, 429, 500, 502, 503 {
			Set key = ##class(Contrast.Test.API).Key(700 + $Increment(n))
			Do ##class(Contrast.Test.API).Holder(ws, 1, key, "hash-"_status)
			Set ^||Contrast.Request("locked") = ws
			Do $$$AssertStatusOK(##class(Contrast.Workspace).Remember(status, {"code": "x"}), status_": Remember answers OK")
			Do $$$AssertTrue('##class(Contrast.Data.RequestKey).KeyIdxExists(ws, 1, key), status_": and stores nothing")
		}
		For code = "bad_request", "not_found", "invalid_state", "generation_ended", "workspace_expired", "quota_exceeded", "server_error", "workspace_busy" {
			Set key = ##class(Contrast.Test.API).Key(700 + $Increment(n))
			Do ##class(Contrast.Test.API).Holder(ws, 1, key, "hash-"_code)
			Set ^||Contrast.Request("locked") = ws
			Set text = ##class(Contrast.Test.API).Capture(code, "", "")
			Do $$$AssertEquals(..Parse(text).code, code, code_": the error answer is sent")
			Do $$$AssertTrue('##class(Contrast.Data.RequestKey).KeyIdxExists(ws, 1, key), code_": sent with the key and the lock held, it is not stored")
		}
		For status = 200, 201, 202 {
			Set key = ##class(Contrast.Test.API).Key(700 + $Increment(n))
			Do ##class(Contrast.Test.API).Holder(ws, 1, key, "hash-"_status)
			Set ^||Contrast.Request("locked") = ws
			Do $$$AssertStatusOK(##class(Contrast.Workspace).Remember(status, {"ok": 1}), status_": Remember answers OK")
			Set row = ##class(Contrast.Data.RequestKey).KeyIdxOpen(ws, 1, key)
			Do $$$AssertEquals($Select($IsObject(row): row.httpStatus, 1: "none"), status, status_": a success is stored")
		}
	} Catch ex {
		Do $$$AssertFailure("TestRefusalNotStored raised "_ex.DisplayString())
	}
	While $TLevel > 0 { TRollback 1 }
	Kill ^||Contrast.Request
	Do ##class(Contrast.Test.API).Delete("RequestKey", ws)
	Do ..Clean(ws)
}

/// Which request may replay across a reset, on a test workspace in generation 3. A stored answer records the
/// generation its request carried: a reset's answer, written in the new generation 3, records 2; any other records its
/// own. A request that carries generation 3 replays a row of its key or conflicts with it. A request that carries 2
/// replays the reset's answer under the same key and the same request only: with another request, or for a row that
/// is not a reset's, it goes on, answered nothing, and so does one that carries 1. A row stored before the column
/// existed reads as carrying its own generation.
Method TestReplayCarriedGeneration()
{
	New %request, %response
	Set ws = "t-wsp-carried-"_$Job, reset = ##class(Contrast.Test.API).Key(751), other = ##class(Contrast.Test.API).Key(752)
	Try {
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 3, 0)
		Do ..Hold(ws, 3, reset, "hash-reset", 2)
		Do $$$AssertStatusOK(##class(Contrast.Workspace).Remember(200, {"previousGeneration": 2, "correlationId": "c-reset-request-0000000"}, 3), "a reset's answer is stored in generation 3")
		Do ..Hold(ws, 3, other, "hash-other")
		Do $$$AssertStatusOK(##class(Contrast.Workspace).Remember(202, {"operation": {"operationId": "op-3-1"}}), "another answer is stored")
		Kill ^||Contrast.Request("locked")
		Set row = ##class(Contrast.Data.RequestKey).KeyIdxOpen(ws, 3, reset)
		Do $$$AssertEquals($Select($IsObject(row): row.generation_" "_row.requestGeneration, 1: "none"), "3 2", "the reset's row is in generation 3 and records 2")
		Set row = ##class(Contrast.Data.RequestKey).KeyIdxOpen(ws, 3, other)
		Do $$$AssertEquals($Select($IsObject(row): row.generation_" "_row.requestGeneration, 1: "none"), "3 3", "another row records its own generation")
		Kill row

		Do ..Hold(ws, 3, reset, "hash-reset", 2)
		Do $$$AssertEquals(..TryReplay(.status, .replayed), 0, "the reset sent again with generation 2 is answered")
		Do $$$AssertEquals(status_" "_replayed, "200 true", "with its stored 200, marked replayed")
		Do ..Hold(ws, 3, reset, "hash-reset", 3)
		Do $$$AssertEquals(..TryReplay(.status, .replayed), 0, "the same with generation 3 is answered")
		Do $$$AssertEquals(status_" "_replayed, "200 true", "with the same 200")
		Do ..Hold(ws, 3, reset, "hash-another", 2)
		Do $$$AssertEquals(..TryReplay(), 1, "another request with that key and generation 2 goes on, with no conflict")
		Do ..Hold(ws, 3, reset, "hash-reset", 1)
		Do $$$AssertEquals(..TryReplay(), 1, "the reset's request with generation 1 goes on")
		Do ..Hold(ws, 3, other, "hash-other", 2)
		Do $$$AssertEquals(..TryReplay(), 1, "a key of generation 3 sent with generation 2 goes on")
		Do ..Hold(ws, 3, other, "hash-other")
		Do $$$AssertEquals(..TryReplay(.status, .replayed), 0, "sent with generation 3 it is answered")
		Do $$$AssertEquals(status_" "_replayed, "202 true", "with its stored 202")
		Do ..Hold(ws, 3, other, "hash-another")
		Do $$$AssertEquals(..TryReplay(.status, .replayed, .code), 0, "another request with that key and generation 3 is answered")
		Do $$$AssertEquals(status_" "_code, "409 idempotency_conflict", "as a conflict")

		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.RequestKey SET requestGeneration = NULL WHERE workspaceId = ? AND key = ?", ws, other)
		Do ..Hold(ws, 3, other, "hash-other", 2)
		Do $$$AssertEquals(..TryReplay(), 1, "a row with no recorded generation does not answer generation 2")
		Do ..Hold(ws, 3, other, "hash-other")
		Do $$$AssertEquals(..TryReplay(.status), 0, "and still answers generation 3")
	} Catch ex {
		Do $$$AssertFailure("TestReplayCarriedGeneration raised "_ex.DisplayString())
	}
	Kill ^||Contrast.Request
	Do ##class(Contrast.Test.API).Delete("RequestKey", ws)
	Do ..Clean(ws)
}

/// Sets the request holder as <method>Contrast.Workspace.Resolve</method> leaves it for a keyed change of
/// <var>ws</var> in <var>generation</var>, the request carrying <var>carried</var> when given, with the workspace lock
/// marked as held.
ClassMethod Hold(ws As %String, generation As %Integer, key As %String, hash As %String, carried As %Integer = "")
{
	Do ##class(Contrast.Test.API).Holder(ws, generation, key, hash)
	If carried '= "" Set ^||Contrast.Request("carried") = carried
	Set ^||Contrast.Request("locked") = ws
}

/// Runs <method>Contrast.Workspace.Replay</method> with what it writes caught, and returns what it returns, with the
/// status it answered, whether it was marked replayed and the code of an error answer.
ClassMethod TryReplay(Output status As %Integer, Output replayed As %String, Output code As %String) As %Boolean
{
	Set %response = ##class(%CSP.Response).%New(), status = "", replayed = "", code = ""
	Do ##class(Contrast.Test.API).Begin(.io, .file)
	Try {
		Set result = ##class(Contrast.Workspace).Replay()
	} Catch ex {
		Set result = "raised "_ex.DisplayString()
	}
	Set text = ##class(Contrast.Test.API).End(io, file)
	If result = 0 {
		Set status = +%response.Status, replayed = %response.GetHeader("Idempotency-Replayed")
		Set body = ..Parse(text)
		If $IsObject(body) && (body.%GetTypeOf("code") = "string") Set code = body.code
	}
	Quit result
}

/// Every keyed route checks a refused request again when it is sent again with the same key, by HTTP on the base
/// workspace: the request to analyse, decide and retry a shortage that does not exist, to approve a preview that does
/// not exist, to cancel, start and send the packing of a release that does not exist, and to decide a humidity issue
/// that does not exist. Each answers a refusal; the same request with the same key answers the same refusal, worked
/// out again: not marked replayed, and with its own correlation id, not the first request's. No row is stored for any
/// of the keys. It first waits for the readiness checks the routes ask for, as a route's refusal is the point here.
/// <p>It is a check of the routes' behaviour as a person meets it, not the proof that the shared helpers keep no
/// refusal: every keyed route releases the workspace lock before it sends a refusal, so none of these refusals reaches
/// <method>Contrast.API.Errors.Send</method> with the lock held, and this test would pass with helpers that still stored
/// one. That proof is <method>TestRefusalNotStored</method>, which calls both helpers with the key and the lock held.</p>
Method TestRefusalsCheckedAgain()
{
	Do ##class(Contrast.Test.Release).Ready("data,python,plan,production", 30)
	Set g = ..Generation(), before = ##class(Contrast.Test.API).Count("RequestKey", "base")
	Set episode = "se-"_g_"-PART999-1", issue = "di-"_g_"-PART999-1-r1", release = "rel-"_g_"-999999"
	Set cases = $ListBuild(
		$ListBuild("/shortages/"_episode_"/analyse", "{}"),
		$ListBuild("/shortages/"_episode_"/decide", "{""decisionIssueId"":"""_issue_""",""evidenceRevision"":1,""optionId"":""ask_dock""}"),
		$ListBuild("/shortages/"_episode_"/retry", "{""decisionIssueId"":"""_issue_""",""evidenceRevision"":1}"),
		$ListBuild("/releases", "{""previewToken"":""pv-00000000000000000000000000000000""}"),
		$ListBuild("/releases/"_release_"/cancel", "{""reason"":""Wrong orders chosen""}"),
		$ListBuild("/releases/"_release_"/packing/start", "{}"),
		$ListBuild("/releases/"_release_"/packing/send", "{}"),
		$ListBuild("/weather/decisions/dh-"_g_"-ex-fixture-2099010100/decide", "{""optionId"":""inspect""}"))
	For i = 1:1:$ListLength(cases) {
		Set path = $List($List(cases, i), 1), body = $List($List(cases, i), 2)
		Set key = ##class(Contrast.Test.API).Key(800 + i), headers = {"X-Contrast-Request": "1", "Idempotency-Key": (key)}
		Set sc = ..Call("POST", path, , headers, body, .status, .got, .text)
		If '$$$AssertStatusOK(sc, "POST "_path) Continue
		Set first = ..Parse(text)
		If '$$$AssertTrue((status >= 400) && (status < 500) && $IsObject(first), "POST "_path_" is refused by the route: "_status_" "_$Extract(text, 1, 200)) Continue
		Set sc = ..Call("POST", path, , headers, body, .again, .gotAgain, .textAgain)
		If '$$$AssertStatusOK(sc, "POST "_path_" again") Continue
		Set second = ..Parse(textAgain)
		If '$$$AssertTrue($IsObject(second), "POST "_path_" again answers JSON") Continue
		Do $$$AssertEquals(again_" "_second.code, status_" "_first.code, "POST "_path_" again: the same refusal")
		Do $$$AssertEquals($Get(gotAgain("IDEMPOTENCY-REPLAYED")), "", "POST "_path_" again: not a replay")
		Do $$$AssertTrue(second.correlationId '= first.correlationId, "POST "_path_" again: checked again, with its own correlation id")
		Do $$$AssertTrue('##class(Contrast.Data.RequestKey).KeyIdxExists("base", g, key), "POST "_path_": nothing stored for the key")
	}
	Do $$$AssertEquals(##class(Contrast.Test.API).Count("RequestKey", "base"), before, "no row was stored for any refusal")
}

/// A failed hand-off goes back to queued with attempts 0, and firstAttemptAt and firstNotYetAt cleared; every other
/// column stays.
Method TestRetryFailed()
{
	Set ws = "t-wsp-retry-"_$Job
	Try {
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 0)
		Do ..Handoff(ws, 1, "ho-1-1", "failed", 8)
		// Its first not yet was three minutes ago, as a bounded row's is when it fails at the end of its window.
		Set ts = $ZTimeStamp, t = (+ts * 86400) + ($Piece(ts, ",", 2) \ 1) - 180
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET firstNotYetAt = ? WHERE workspaceId = ? AND id = ?", $ZDateTime((t \ 86400)_","_(t # 86400), 3, 1, 0), ws, "ho-1-1")
		Set before = ..Row(ws, "ho-1-1")
		Do $$$AssertTrue(before.firstNotYetAt '= "", "the failed row's first not yet is set")
		Set sc = ##class(Contrast.Operator).RetryHandoff(ws, "ho-1-1")
		Do $$$AssertStatusOK(sc, "the retry answers OK")
		Set after = ..Row(ws, "ho-1-1")
		Do $$$AssertEquals(after.state_" "_after.attempts_" "_after.firstAttemptAt_" "_after.firstNotYetAt, "queued 0  ", "queued, attempts 0, firstAttemptAt and firstNotYetAt cleared")
		For column = "state", "attempts", "firstAttemptAt", "firstNotYetAt" { Do before.%Remove(column), after.%Remove(column) }
		Do $$$AssertEquals(after.%ToJSON(), before.%ToJSON(), "no other column changed")
		Do $$$AssertEquals(##class(Contrast.Test.API).Count("AuditEvent", ws), 0, "no audit row")
		Do $$$AssertEquals($Get(^||Contrast.Request("locked")), "", "the lock was released")
		Set sc = ##class(Contrast.Operator).RetryHandoff(ws, "ho-1-1")
		Do ..AssertRefusal(sc, "invalid_state", "a second retry of the now queued row")
	} Catch ex {
		Do $$$AssertFailure("TestRetryFailed raised "_ex.DisplayString())
	}
	Do ..Clean(ws)
}

/// A row in any state but failed is refused with <code>invalid_state</code>, naming its state, and nothing is
/// written; an unknown hand-off or workspace is <code>not_found</code>.
Method TestRetryRefused()
{
	Set ws = "t-wsp-refused-"_$Job
	Try {
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 0)
		Set n = 0
		For state = "delivered", "queued", "running", "cancelled" {
			Set id = "ho-1-"_$Increment(n)
			Do ..Handoff(ws, 1, id, state, 3)
			Set before = ..Row(ws, id).%ToJSON()
			Set sc = ##class(Contrast.Operator).RetryHandoff(ws, id)
			If ..AssertRefusal(sc, "invalid_state", "a "_state_" row", .details, .message) {
				Do $$$AssertEquals($Select($IsObject(details): details.state, 1: ""), state, "a "_state_" row: details.state")
				Do $$$AssertEquals(message, "Only a failed hand-off can be sent again.", "a "_state_" row: the sentence")
			}
			Do $$$AssertEquals(..Row(ws, id).%ToJSON(), before, "a "_state_" row is unchanged")
		}
		Set sc = ##class(Contrast.Operator).RetryHandoff(ws, "ho-1-99")
		Do ..AssertRefusal(sc, "not_found", "an unknown hand-off")
		Set sc = ##class(Contrast.Operator).RetryHandoff("t-wsp-none-"_$Job, "ho-1-1")
		Do ..AssertRefusal(sc, "not_found", "an unknown workspace")
		Do $$$AssertEquals(##class(Contrast.Test.API).Count("AuditEvent", ws), 0, "no audit row")
	} Catch ex {
		Do $$$AssertFailure("TestRetryRefused raised "_ex.DisplayString())
	}
	Do ..Clean(ws)
}

/// A failed row of an earlier generation is refused with <code>generation_ended</code> and audited as late work in
/// the current generation; the row stays failed.
Method TestRetryEndedGeneration()
{
	Set ws = "t-wsp-ended-"_$Job
	Try {
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 2, 0)
		Do ..Handoff(ws, 1, "ho-1-1", "failed", 8)
		Set sc = ##class(Contrast.Operator).RetryHandoff(ws, "ho-1-1")
		If ..AssertRefusal(sc, "generation_ended", "a row of generation 1 in generation 2", .details) {
			Do $$$AssertEquals($Select($IsObject(details): details.currentGeneration, 1: ""), 2, "details.currentGeneration")
		}
		Set row = ..Row(ws, "ho-1-1")
		Do $$$AssertEquals(row.state_" "_row.attempts, "failed 8", "the row stays failed")
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT generation, type, objectType, objectId FROM Contrast_Data.AuditEvent WHERE workspaceId = ?", ws)
		Set seen = ""
		While rs.%Next() { Set seen = seen_$Select(seen = "": "", 1: "; ")_rs.generation_" "_rs.type_" "_rs.objectType_" "_rs.objectId }
		Do $$$AssertEquals(seen, "2 late_work_refused handoff ho-1-1", "one late_work_refused row in generation 2")
	} Catch ex {
		Do $$$AssertFailure("TestRetryEndedGeneration raised "_ex.DisplayString())
	}
	Do ..Clean(ws)
}

/// While another process holds the workspace lock, the retry waits at most <code>CONTRAST_LOCK_WAIT_SECONDS</code>
/// and answers <code>workspace_busy</code>, writing nothing.
Method TestRetryBusy()
{
	Set ws = "t-wsp-busy-"_$Job
	Try {
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 0)
		Do ..Handoff(ws, 1, "ho-1-1", "failed", 8)
		Set wait = +##class(Contrast.Setup).Setting("CONTRAST_LOCK_WAIT_SECONDS")
		Kill ^IRIS.Temp.ContrastWorkspaceTest(ws)
		Job ##class(Contrast.Test.Workspace).HoldLock(ws, wait + 4)
		For i = 1:1:50 { Quit:$Get(^IRIS.Temp.ContrastWorkspaceTest(ws))  Hang 0.1 }
		If $$$AssertTrue($Get(^IRIS.Temp.ContrastWorkspaceTest(ws)), "another process holds the lock") {
			Set started = $ZHorolog
			Set sc = ##class(Contrast.Operator).RetryHandoff(ws, "ho-1-1")
			Set waited = $ZHorolog - started
			Do ..AssertRefusal(sc, "workspace_busy", "a retry while the lock is held")
			Do $$$AssertTrue((waited >= (wait - 0.5)) && (waited < (wait + 3)), "it waited about "_wait_" s ("_$Justify(waited, 0, 1)_" s)")
			Set row = ..Row(ws, "ho-1-1")
			Do $$$AssertEquals(row.state_" "_row.attempts, "failed 8", "the row stays failed")
		}
		// The holder's own end releases the lock; wait for it before the row is removed.
		Lock +^Contrast.Lock(ws):(wait + 10)
		Lock -^Contrast.Lock(ws)
	} Catch ex {
		Do $$$AssertFailure("TestRetryBusy raised "_ex.DisplayString())
	}
	Kill ^IRIS.Temp.ContrastWorkspaceTest(ws)
	Do ..Clean(ws)
}

/// AC-67, every writer holds the lock: on F1 in test mode, once a release of one ready order is approved and a second
/// preview is made, the test hook <method>Contrast.Workspace:TestPause</method> holds the base workspace's lock for
/// longer than three waits of <code>CONTRAST_LOCK_WAIT_SECONDS</code>. Meanwhile an approval of the second preview, the
/// cancel of the release and a reset of the workspace are sent through the gateway as the page sends them: each waits
/// the lock's wait, then answers <code>503 workspace_busy</code> with <code>Retry-After</code>, the correlation id of
/// its header in its body, and writes nothing (<method>Contrast.Test.Release:Snapshot</method> of the base workspace,
/// before the pause and once the three have answered, while the lock is still held, its audit events counted by the
/// correlation ids of the three requests and by the events only a request writes). The hand-off worker is held for
/// the test, and the test ends once the pause has let the lock go, with the release cancelled so that no release of it
/// is in force for the tests that follow (a reset after it undoes only what those tests made).
Method TestLock()
{
	Set held = 0
	Try {
		Quit:'$$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE"), "1", "the pause is a test hook, which needs CONTRAST_TEST_MODE=1")
		Set ws = "base", wait = +##class(Contrast.Setup).Setting("CONTRAST_LOCK_WAIT_SECONDS")
		Do ##class(Contrast.Test.Release).Ready("data,python,plan", 30)
		Set held = ##class(Contrast.Test.Release).HoldWorker()
		Set extra("X-Contrast-Generation") = ##class(Contrast.Test.Loop).Generation(ws)
		Set ids = ##class(Contrast.Test.Release).ReadyOrders(2)
		Quit:'$$$AssertEquals(ids.%Size(), 2, "two ready orders")
		Set status = ##class(Contrast.Test.Release).Http("POST", "/releases/preview", {"orderIds": [(ids.%Get(0))]}, "", .extra, .preview)
		Quit:'$$$AssertEquals(status, 200, "a preview of one order answers 200")
		Set status = ##class(Contrast.Test.Release).Http("POST", "/releases", {"previewToken": (preview.previewToken)}, ##class(Contrast.Test.Release).NewKey(), .extra, .approval)
		Quit:'$$$AssertEquals(status, 201, "its approval answers 201 ("_##class(Contrast.Test.Release).Text(approval)_")")
		Set release = approval.release.releaseId
		Set status = ##class(Contrast.Test.Release).Http("POST", "/releases/preview", {"orderIds": [(ids.%Get(1))]}, "", .extra, .second)
		Quit:'$$$AssertEquals(status, 200, "a preview of the other order answers 200")

		// The three refused requests carry correlation ids of their own, so the audit events they could write are told
		// from those the instance's own work writes meanwhile.
		Set own = ##class(Contrast.Test.Release).Own("c-lock-test-"_$Job_"-")
		Set before = ##class(Contrast.Test.Release).Snapshot(own), seconds = (wait * 3) + 15
		Quit:'$$$AssertStatusOK(##class(Contrast.Workspace).TestPause(ws, seconds), "another process holds the lock for "_seconds_" seconds")
		Set pausedAt = $ZHorolog
		Do ..AssertBusy("POST", "/releases", {"previewToken": (second.previewToken)}, .extra, wait, "the approval")
		Do ..AssertBusy("POST", "/releases/"_release_"/cancel", {}, .extra, wait, "the cancel of "_release)
		Do ..AssertBusy("POST", "/workspace/reset", "", .extra, wait, "the reset")
		Do ##class(Contrast.Test.Release).Own("")
		Do $$$AssertTrue(($ZHorolog - pausedAt) < seconds, "the three answered while the lock was still held")
		Set now = ##class(Contrast.Test.Release).Snapshot(own)
		For i = 1:1:$ListLength(before) {
			Do $$$AssertEquals($List($List(now, i), 2), $List($List(before, i), 2), "the three refused writers left "_$List($List(before, i), 1)_" as it was")
		}
		Hang (seconds - ($ZHorolog - pausedAt)) + 1
		Do $$$AssertEquals(##class(Contrast.Test.Loop).Col("Release", ws, release, "state"), "released", "the release is still released")
		// The tests after this one find no release of it in force: once the lock is free, the release is cancelled.
		Set status = ##class(Contrast.Test.Release).Http("POST", "/releases/"_release_"/cancel", {}, ##class(Contrast.Test.Release).NewKey(), .extra, .cancelled)
		Do $$$AssertEquals(status_" "_##class(Contrast.Test.Loop).Col("Release", ws, release, "state"), "200 cancelled", "once the lock is free, the cancel of "_release_" answers 200 and the release reads cancelled")
	} Catch ex {
		Do $$$AssertFailure("TestLock raised "_ex.DisplayString())
	}
	Do ##class(Contrast.Test.Release).Own("")
	Do ##class(Contrast.Test.Release).ReleaseWorker(held)
}

/// For <method>TestLock</method>: sends a change through the gateway with a new key while another process holds the
/// lock, and asserts that it answers <code>503 workspace_busy</code> after waiting at least <var>wait</var> seconds,
/// with a <code>Retry-After</code> of whole seconds and the correlation id of its header in its body.
Method AssertBusy(method As %String, path As %String, body, ByRef extra, wait As %Integer, what As %String)
{
	Set began = $ZHorolog
	Set status = ##class(Contrast.Test.Release).Http(method, path, body, ##class(Contrast.Test.Release).NewKey(), .extra, .answer, .headers)
	Set took = $ZHorolog - began
	Do $$$AssertEquals(status_" "_##class(Contrast.Test.Release).Code(answer), "503 workspace_busy", what_" answers 503 workspace_busy")
	Do $$$AssertTrue((+$Get(headers("RETRY-AFTER")) > 0) && ($Get(headers("RETRY-AFTER")) = ($Get(headers("RETRY-AFTER")) \ 1)), what_" carries Retry-After ("_$Get(headers("RETRY-AFTER"))_")")
	Do $$$AssertEquals($Select($IsObject(answer): answer.correlationId, 1: ""), $Get(headers("X-CORRELATION-ID")), what_": the body's correlation id is the header's")
	Do $$$AssertTrue(took >= (wait - 0.5), what_" waited the lock's "_wait_" seconds first ("_$FNumber(took, "", 1)_" s)")
}

/// The lock taken again by a process that holds it: the mark that it is held stays while the outer level is held, so
/// the outer caller's writes still find it, and goes with the outer level's release; the lock is then free for another
/// process. A release with no level held clears the mark too.
Method TestUnlockKeepsOuter()
{
	Set ws = "t-wsp-levels-"_$Job
	Try {
		Kill ^||Contrast.Request
		If '$$$AssertTrue(##class(Contrast.Workspace).Lock(ws), "the outer level is taken") Quit
		If '$$$AssertTrue(##class(Contrast.Workspace).Lock(ws), "the inner level is taken by the same process") Quit
		Do ##class(Contrast.Workspace).Unlock(ws)
		Do $$$AssertEquals($Get(^||Contrast.Request("locked")), ws, "the inner release keeps the mark while the outer level is held")
		Kill ^IRIS.Temp.ContrastWorkspaceTest(ws)
		Job ##class(Contrast.Test.Workspace).TryLock(ws)::10
		For i = 1:1:50 { Quit:$Data(^IRIS.Temp.ContrastWorkspaceTest(ws))  Hang 0.1 }
		Do $$$AssertEquals($Get(^IRIS.Temp.ContrastWorkspaceTest(ws)), 0, "another process does not get the lock meanwhile")
		Do ##class(Contrast.Workspace).Unlock(ws)
		Do $$$AssertEquals($Get(^||Contrast.Request("locked")), "", "the outer release clears it")
		Kill ^IRIS.Temp.ContrastWorkspaceTest(ws)
		Job ##class(Contrast.Test.Workspace).TryLock(ws)::10
		For i = 1:1:50 { Quit:$Data(^IRIS.Temp.ContrastWorkspaceTest(ws))  Hang 0.1 }
		Do $$$AssertEquals($Get(^IRIS.Temp.ContrastWorkspaceTest(ws)), 1, "then another process gets it")
		Set ^||Contrast.Request("locked") = ws
		Do ##class(Contrast.Workspace).Unlock(ws)
		Do $$$AssertEquals($Get(^||Contrast.Request("locked")), "", "a release with no level held clears the mark")
	} Catch ex {
		Do $$$AssertFailure("TestUnlockKeepsOuter raised "_ex.DisplayString())
	}
	Lock -^Contrast.Lock(ws)
	Kill ^IRIS.Temp.ContrastWorkspaceTest(ws), ^||Contrast.Request
}

/// For <method>TestUnlockKeepsOuter</method>: asks for the workspace lock of <var>ws</var> without waiting, records in
/// <code>^IRIS.Temp.ContrastWorkspaceTest(ws)</code> whether it was granted (1 or 0), and lets it go.
ClassMethod TryLock(ws As %String)
{
	Lock +^Contrast.Lock(ws):0
	Set got = $Test
	If got Lock -^Contrast.Lock(ws)
	Set ^IRIS.Temp.ContrastWorkspaceTest(ws) = got
}

/// The end of a reset's clean-up, on test workspaces of their own, each undo hand-off on an object of its own as a
/// reset writes them: <method>Contrast.Workspace.EndCleanup</method> is refused outside the lock and a transaction;
/// it leaves the operation running while an undo hand-off is queued or running, whatever the hand-offs that undo
/// nothing. An undo hand-off cancelled before it did its work is not done: with one delivered and the other cancelled
/// the operation stays running, since that object is still open; while the cancel written again for that object (as
/// the next reset writes it) is queued it stays running; once that is delivered it ends <code>succeeded</code>. It
/// ends <code>failed</code> with <code>product_call_failed</code> once one has failed, and also when a cancelled one's
/// cancel written again has failed. Asked again it changes nothing, its end time included. An operation of an earlier
/// generation is not touched, and a generation with no reset is answered OK with nothing written. The undoing of a
/// product side is refused for a generation after the workspace's own, the one form neither a reset nor an expiry is.
Method TestResetCleanupEnds()
{
	Set done = "t-wsp-cleanup-"_$Job, failed = "t-wsp-cleanfail-"_$Job
	Try {
		Do ##class(Contrast.Test.API).MakeWorkspace(done, 2, 0)
		Do ##class(Contrast.Test.API).MakeWorkspace(failed, 3, 0)
		Set op = ..Cleanup(done, 2, "ho-2-1,ho-2-2"), earlier = ..Cleanup(done, 1, "")
		Do ..Object(done, "ho-2-1", "di-1-PART001-1-r1"), ..Object(done, "ho-2-2", "di-1-PART002-1-r1")
		Do ..Handoff(done, 2, "ho-2-3", "queued", 0)
		Set sc = ##class(Contrast.Workspace).EndCleanup(done, 2)
		Do ..AssertRefusal(sc, "server_error", "an end asked outside the lock and a transaction")
		Do $$$AssertEquals(..EndOnce(done, 2), "ok", "asked under the lock with two undo hand-offs queued")
		Do $$$AssertEquals(..OperationState(done, op), "running ", "it stays running")
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET state = 'delivered' WHERE workspaceId = ? AND id = 'ho-2-1'", done)
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET state = 'running' WHERE workspaceId = ? AND id = 'ho-2-2'", done)
		Do ..EndOnce(done, 2)
		Do $$$AssertEquals(..OperationState(done, op), "running ", "one delivered and one running: still running")
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET state = 'cancelled' WHERE workspaceId = ? AND id = 'ho-2-2'", done)
		Do $$$AssertEquals(..EndOnce(done, 2), "ok", "asked once none of its own is left to run")
		Do $$$AssertEquals(..OperationState(done, op), "running ", "one delivered and one cancelled before it did its work: still running, its object still open")
		Do ..Handoff(done, 3, "ho-3-1", "queued", 0), ..Object(done, "ho-3-1", "di-1-PART002-1-r1", 1)
		Do ..EndOnce(done, 2)
		Do $$$AssertEquals(..OperationState(done, op), "running ", "while the cancel written again for that object is queued: still running")
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET state = 'delivered' WHERE workspaceId = ? AND id = 'ho-3-1'", done)
		Do $$$AssertEquals(..EndOnce(done, 2), "ok", "asked once that cancel is delivered")
		Do $$$AssertEquals(..OperationState(done, op), "succeeded ", "every object undone: succeeded, while a hand-off that undoes nothing is still queued")
		Set ended = ..Column("SELECT endedAt FROM Contrast_Data.Operation WHERE workspaceId = ? AND id = ?", done, op)
		Do $$$AssertTrue(ended '= "", "its end time is set")
		Hang 1.1
		Do $$$AssertEquals(..EndOnce(done, 2), "ok", "asked again")
		Do $$$AssertEquals(..OperationState(done, op)_" "_..Column("SELECT endedAt FROM Contrast_Data.Operation WHERE workspaceId = ? AND id = ?", done, op), "succeeded  "_ended, "nothing changes, its end time included")
		Do $$$AssertEquals(..OperationState(done, earlier), "running ", "the operation of an earlier generation is not touched")
		Do $$$AssertEquals(..EndOnce(done, 5), "ok", "a generation with no reset answers OK")

		Set op = ..Cleanup(failed, 3, "ho-3-1,ho-3-2")
		Do ..Object(failed, "ho-3-1", "di-2-PART001-1-r1"), ..Object(failed, "ho-3-2", "di-2-PART002-1-r1")
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET state = 'failed' WHERE workspaceId = ? AND id = 'ho-3-1'", failed)
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET state = 'delivered' WHERE workspaceId = ? AND id = 'ho-3-2'", failed)
		Do $$$AssertEquals(..EndOnce(failed, 3), "ok", "asked once one undo hand-off has failed")
		Do $$$AssertEquals(..OperationState(failed, op), "failed product_call_failed", "failed, product_call_failed")
		Set op = ..Cleanup(failed, 4, "ho-4-1")
		Do ..Object(failed, "ho-4-1", "di-3-PART001-1-r1")
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET state = 'cancelled' WHERE workspaceId = ? AND id = 'ho-4-1'", failed)
		Do ..Handoff(failed, 5, "ho-5-1", "failed", 8), ..Object(failed, "ho-5-1", "di-3-PART001-1-r1", 3)
		Do $$$AssertEquals(..EndOnce(failed, 4), "ok", "asked once a cancelled undo's cancel written again has failed")
		Do $$$AssertEquals(..OperationState(failed, op), "failed product_call_failed", "that object is not undone: failed, product_call_failed")

		If ##class(Contrast.Workspace).Lock(failed) {
			TStart
			Set sc = ##class(Contrast.Workspace).UndoProductSide(failed, 4, 3, "Contrast: reset", "c-cleanup-test-000000000001", .count)
			TRollback 1
			Do ##class(Contrast.Workspace).Unlock(failed)
			Do ..AssertRefusal(sc, "server_error", "the undoing of a product side from a generation after the one it writes in")
		}
	} Catch ex {
		Do $$$AssertFailure("TestResetCleanupEnds raised "_ex.DisplayString())
	}
	While $TLevel > 0 { TRollback 1 }
	For ws = done, failed {
		Do ##class(Contrast.Test.API).Delete("Operation", ws)
		Do ..Clean(ws)
	}
}

/// Two resets of a visitor's workspace with the hand-off worker held, the second sent before any undo of the first
/// has run, on issues the product really holds. Every shortage of generation 1 that wants a decision (the Friday data
/// gives a visitor one) is opened by the analyse route; the product raises its issue and its analysis brings it to its
/// decision task. The first reset writes a cancel of each in generation 2; the second cancels those before they run,
/// and writes them again in generation 3, still naming generation 1. The first reset's clean-up, asked to end as the
/// housekeeping pass asks, does not read <code>succeeded</code> while those issues are open. Once the worker runs, one
/// cancel is delivered for each: the product's issue reads closed and no decision task is left open on it; the first
/// reset's clean-up then reads <code>succeeded</code>, and so does the second's, which the worker ends.
/// <p>Runs on a start with <code>CONTRAST_TEST_MODE=1</code>, local or demo, and fails without it: the worker's passes
/// are the test's own (<method>Contrast.BS.HandoffWorker.TestRun</method>), the product and its analysis run as
/// installed. The worker's production item is held from the start. It makes its own visitor, with a visitor's row so
/// no housekeeping pass expires it meanwhile. On every path, passed or not, the product's issues it raised are closed
/// before its rows are removed, and the worker is let go even when that clean-up fails (<method>UndoEnd</method>).</p>
Method TestResetTwiceUndoes()
{
	Set saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_VISITOR_ISSUES"), ws = "", visitorId = "", ids = "", uids = ""
	Set held = ##class(Contrast.Test.Worker).HoldWorker()
	Try {
		If '$$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE"), "1", "the test runs the worker's passes, which need CONTRAST_TEST_MODE=1") Quit
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_VISITOR_ISSUES", "product")
		Set ws = ..UndoVisitor("u2", .visitorId)
		If '$$$AssertTrue(ws '= "", "a visitor's workspace is made") Quit
		Set awaiting = ""
		For n = 1:1:6 {
			Set part = ##class(Contrast.Test.DecisionGuards).ShortPart(ws, .episodeId)
			Quit:part=""
			Do ##class(Contrast.Test.VisitorIssues).Route("analyse", ws, episodeId, {}, ##class(Contrast.Test.DecisionGuards).NewKey(), .status, .headers, .answer)
			If '$$$AssertEquals(status, 202, "the analyse route opens the shortage of "_part) Quit
			Set ids = ids_$ListBuild(##class(Contrast.Test.VisitorIssues).Current(ws, episodeId))
			Set awaiting = awaiting_$Select(awaiting = "": "", 1: " ")_"awaiting_decision"
		}
		If '$$$AssertTrue($ListLength(ids) > 0, "decision issues are raised in generation 1: "_$ListLength(ids)) Quit
		Set states = ..UndoIssues(ws, ids, "awaiting_decision", 180)
		If '$$$AssertEquals(states, awaiting, "the product raises each issue and its analysis brings each to its decision task") Quit
		Kill want
		For i = 1:1:$ListLength(ids) {
			Set id = $List(ids, i), want("decision_task_cancel", id) = 1
			Set uid = ..Column("SELECT productIssueUid FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ws, id), uids = uids_$ListBuild(uid)
			Set status = ..ProductStatus(uid)
			Do $$$AssertTrue((status '= "") && (status '= "closed"), id_": the product holds its issue "_uid_" open ("_status_")")
			Do $$$AssertTrue(##class(Contrast.Product.Workflow).FindOpenTask(ws_"/"_id, "decision") '= "", id_": with its decision task open")
		}

		Do $$$AssertStatusOK(..ResetOnce(ws, 1), "the first reset")
		Set first = ..ResetOperation(ws, 2)
		Do $$$AssertEquals(..UndoRows(ws, 2, "queued"), ..UndoList(.want), "it writes in generation 2 a cancel of each of generation 1's issues")
		Do $$$AssertStatusOK(..ResetOnce(ws, 2), "the second reset, before any undo of the first has run")
		Do $$$AssertEquals(..UndoRows(ws, 2, "cancelled"), ..UndoList(.want), "it cancels the first reset's cancels before they run")
		Do $$$AssertEquals(..UndoRows(ws, 3, "queued"), ..UndoList(.want), "and writes them again in generation 3, still naming generation 1")
		Do $$$AssertEquals(..EndOnce(ws, 2), "ok", "the first reset's clean-up asked to end, as the housekeeping pass asks")
		Do $$$AssertEquals(..OperationState(ws, first), "running ", "it does not read succeeded while generation 1's issues are open")

		Do $$$AssertEquals(..UndoWait(ws, 180), 0, "the worker runs every undo")
		For i = 1:1:$ListLength(ids) {
			Set id = $List(ids, i), uid = $List(uids, i)
			Do $$$AssertEquals(..UndoCount(ws, "decision_task_cancel", id, "delivered"), 1, id_": one cancel delivered")
			Do $$$AssertEquals(..ProductStatus(uid), "closed", id_": the product's issue "_uid_" reads closed")
			Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(ws_"/"_id, "decision"), "", id_": no decision task is left open on it")
		}
		Do $$$AssertEquals(..EndOnce(ws, 2), "ok", "the first reset's clean-up asked to end again")
		Do $$$AssertEquals(..OperationState(ws, first), "succeeded ", "it reads succeeded once generation 1's issues are closed")
		Do $$$AssertEquals(..OperationState(ws, ..ResetOperation(ws, 3)), "succeeded ", "and the second reset's, ended by the worker, reads succeeded")
	} Catch ex {
		Do $$$AssertFailure("TestResetTwiceUndoes raised "_ex.DisplayString())
	}
	Do ..UndoEnd(ws, visitorId, ids, saved, held)
}

/// A decision issue closed in our tables before the product's cancel of it has run, then a reset: that cancel still
/// runs. Generation 1 of a visitor's workspace: its shortage that wants a decision opened by the analyse route, the
/// product's issue raised and at its decision task; then the row closed as a supersede closes it (state
/// <code>superseded</code> and its cancel written by <method>Contrast.Handoff.Enqueue</method>, in one transaction
/// under the lock), the worker held so the cancel stays queued. Beside it an old final issue: <code>superseded</code>,
/// naming a product uid, with no cancel of ours ever written. One reset cancels the queued cancel and writes it again
/// in generation 2, naming generation 1, and writes nothing for the old final issue. The worker let run: the cancel
/// written again is delivered, the product's issue reads closed and no decision task is left open on it; the product
/// call log holds calls naming the closed issue's uid and none naming the old final issue's.
/// <p>Runs on a start with <code>CONTRAST_TEST_MODE=1</code>, local or demo, and fails without it; the product and its
/// analysis run as installed. The worker's item is held from the start; on every path the product's issue it raised is
/// closed before its rows go and the worker is let go (<method>UndoEnd</method>).</p>
Method TestResetClosedLocally()
{
	Set saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_VISITOR_ISSUES"), ws = "", visitorId = "", ids = ""
	Set held = ##class(Contrast.Test.Worker).HoldWorker()
	Try {
		If '$$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE"), "1", "the test runs the worker's passes, which need CONTRAST_TEST_MODE=1") Quit
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_VISITOR_ISSUES", "product")
		Set ws = ..UndoVisitor("uc", .visitorId)
		If '$$$AssertTrue(ws '= "", "a visitor's workspace is made") Quit
		Set part = ##class(Contrast.Test.DecisionGuards).ShortPart(ws, .episodeId)
		If '$$$AssertTrue(part '= "", "it has a shortage that wants a decision") Quit
		Do ##class(Contrast.Test.VisitorIssues).Route("analyse", ws, episodeId, {}, ##class(Contrast.Test.DecisionGuards).NewKey(), .status, .headers, .answer)
		If '$$$AssertEquals(status, 202, "the analyse route opens the shortage of "_part) Quit
		Set id = ##class(Contrast.Test.VisitorIssues).Current(ws, episodeId), ids = $ListBuild(id)
		If '$$$AssertEquals(..UndoIssues(ws, ids, "awaiting_decision", 180), "awaiting_decision", "the product raises the issue and its analysis brings it to its decision task") Quit
		Set uid = ..Column("SELECT productIssueUid FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ws, id)
		Set status = ..ProductStatus(uid)
		Do $$$AssertTrue((status '= "") && (status '= "closed"), "the product holds its issue "_uid_" open ("_status_")")

		// Closed in our tables as a supersede closes it; the worker held, its cancel stays queued.
		If '$$$AssertTrue(##class(Contrast.Workspace).Lock(ws), "the test takes the lock") Quit
		Try {
			TStart
			&sql(UPDATE Contrast_Data.DecisionIssue SET state = 'superseded' WHERE workspaceId = :ws AND id = :id)
			Set cancel = ##class(Contrast.Handoff).Enqueue(ws, 1, "decision_task_cancel", "decision_issue", id, {"note": "Contrast: superseded by r2"}, "c-undo-test-000000000001")
			TCommit
		} Catch ex {
			While $TLevel > 0 { TRollback 1 }
			Set cancel = ""
		}
		Do ##class(Contrast.Workspace).Unlock(ws)
		If '$$$AssertTrue(cancel '= "", "the row is closed locally and its cancel queued") Quit
		Set old = "di-1-PART905-1-r1"
		Do ..Issue(ws, 1, 905, "superseded", "shortage", "")
		Set oldUid = ##class(Contrast.Shortage).IssueUid(ws, old)
		&sql(UPDATE Contrast_Data.DecisionIssue SET productIssueUid = :oldUid WHERE workspaceId = :ws AND id = :old)
		Set mark = ##class(Contrast.Test.Housekeeping).LastLogId()

		Do $$$AssertStatusOK(..ResetOnce(ws, 1), "a reset while that cancel is queued")
		Do $$$AssertEquals(..Column("SELECT state FROM Contrast_Data.Handoff WHERE workspaceId = ? AND id = ?", ws, cancel), "cancelled", "the queued cancel is cancelled")
		Kill want
		Set want("decision_task_cancel", id) = 1
		Do $$$AssertEquals(..UndoRows(ws, 2, "queued"), ..UndoList(.want), "and written again in generation 2 for generation 1; nothing for the old final issue")

		Do $$$AssertEquals(..UndoWait(ws, 180), 0, "the worker runs every undo")
		Do $$$AssertEquals(..UndoCount(ws, "decision_task_cancel", id, "delivered"), 1, id_": one cancel delivered")
		Do $$$AssertEquals(..ProductStatus(uid), "closed", id_": the product's issue "_uid_" reads closed")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(ws_"/"_id, "decision"), "", id_": no decision task is left open on it")
		Do $$$AssertTrue(##class(Contrast.Test.Housekeeping).LogLines(mark, "product_call", uid) > 0, "the call log names the closed issue's uid")
		Do $$$AssertEquals(##class(Contrast.Test.Housekeeping).LogLines(mark, "product_call", oldUid)_" "_..UndoCount(ws, "decision_task_cancel", old, ""), "0 0", "and no call names the old final issue's uid, for which no cancel is written")
	} Catch ex {
		Do $$$AssertFailure("TestResetClosedLocally raised "_ex.DisplayString())
	}
	Do ..UndoEnd(ws, visitorId, ids, saved, held)
}

/// The trim keeps an ended generation that still leaves an object open in the product. A visitor's workspace in
/// generation 2, its reset two hours old, holds in generation 1 a decision issue closed in our tables whose cancel of
/// ours failed (planted rows: nothing of generation 1 is queued or running, so the trim would delete it). A
/// housekeeping pass (<method>Contrast.BS.Housekeeping.Pass</method>, as the production runs it) keeps generation 1:
/// the issue's row and its cancel's row are still there for the next reset or the expiry to write that cancel again.
/// Once a cancel of it is delivered in generation 2, the next pass deletes generation 1.
/// <p>Runs on any start, with or without test mode. The worker's item is held from the start; its visitor and rows are
/// removed and the worker is let go on every path (<method>UndoEnd</method>).</p>
Method TestTrimKeepsOpen()
{
	Set ws = "", visitorId = "", held = ##class(Contrast.Test.Worker).HoldWorker()
	Try {
		Set ws = ..UndoVisitor("ut", .visitorId)
		If '$$$AssertTrue(ws '= "", "a visitor's workspace is made") Quit
		If '$$$AssertStatusOK(..ResetOnce(ws, 1), "the workspace moves to generation 2") Quit
		Set id = "di-1-PART906-1-r1"
		Do ..Issue(ws, 1, 906, "superseded", "shortage", "")
		Do ##class(Contrast.Test.Housekeeping).Handoff(ws, 1, "ho-1-906", "decision_task_cancel", "failed", "decision_issue", id, 1)
		Set t = ##class(Contrast.Test.Housekeeping).Now(), past = ##class(Contrast.Test.Housekeeping).Stamp(t - 7200)
		&sql(UPDATE Contrast_Data.Operation SET createdAt = :past WHERE workspaceId = :ws AND generation = 2 AND kind = 'reset')
		Set sc = ##class(Contrast.BS.Housekeeping).Pass(##class(Contrast.Test.Housekeeping).Utc(t), .done)
		Do $$$AssertStatusOK(sc, "a pass two hours after the reset answers OK")
		Do $$$AssertEquals(..Column("SELECT state FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ws, id)_" "_..Column("SELECT state FROM Contrast_Data.Handoff WHERE workspaceId = ? AND id = 'ho-1-906'", ws), "superseded failed", "and keeps generation 1: the issue whose cancel failed and that cancel's row")
		Do ##class(Contrast.Test.Housekeeping).Handoff(ws, 2, "ho-2-906", "decision_task_cancel", "delivered", "decision_issue", id, 1)
		Set sc = ##class(Contrast.BS.Housekeeping).Pass(##class(Contrast.Test.Housekeeping).Utc(t), .done)
		Do $$$AssertStatusOK(sc, "the next pass answers OK")
		Do $$$AssertEquals(##class(Contrast.Test.Housekeeping).GenerationRows(ws, 1), 0, "and deletes generation 1 once a cancel of that issue is delivered")
	} Catch ex {
		Do $$$AssertFailure("TestTrimKeepsOpen raised "_ex.DisplayString())
	}
	Do ..UndoEnd(ws, visitorId, "", "", held)
}

/// Three resets in a row of a visitor's workspace with the worker held, no undo run between them, on objects of
/// generation 1 planted as rows: a decision issue awaiting its decision, a failed one, a humidity decision decided with
/// <code>inspect</code>, a decided one (final: nothing to undo) and a pending packing task. None holds a product
/// issue, so each cancel is done with no call to the product. Each reset cancels the undo hand-offs of the one before
/// and writes them again, so after the third, generation 4 holds exactly one queued undo of each open object of
/// generation 1, naming generation 1 (the packing task's only while the product keeps the packing list), and
/// generations 2 and 3 hold theirs cancelled. Neither the first nor the second reset's clean-up reads
/// <code>succeeded</code> while those objects are open. Once the worker runs, each object has one undo delivered of
/// the three written for it, and every clean-up reads <code>succeeded</code>.
/// <p>Needs <code>CONTRAST_TEST_MODE=1</code>, local or demo, and fails without it. The worker's item is held and let
/// go on every path; its visitor and rows are removed after.</p>
Method TestResetThriceUndoes()
{
	Set ws = "", visitorId = "", held = ##class(Contrast.Test.Worker).HoldWorker()
	Try {
		If '$$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE"), "1", "the test runs the worker's passes, which need CONTRAST_TEST_MODE=1") Quit
		Set ws = ..UndoVisitor("u3", .visitorId)
		If '$$$AssertTrue(ws '= "", "a visitor's workspace is made") Quit
		Do ..Leftovers(ws, .want)
		Do $$$AssertStatusOK(..ResetOnce(ws, 1), "the first reset")
		Do $$$AssertStatusOK(..ResetOnce(ws, 2), "the second reset, before any undo has run")
		Do $$$AssertStatusOK(..ResetOnce(ws, 3), "the third reset, before any undo has run")
		Do $$$AssertEquals(..UndoRows(ws, 4, "queued"), ..UndoList(.want), "generation 4 holds one queued undo of each open object of generation 1, naming generation 1")
		Do $$$AssertEquals(..UndoRows(ws, 2, "cancelled")_" | "_..UndoRows(ws, 3, "cancelled"), ..UndoList(.want)_" | "_..UndoList(.want), "generations 2 and 3 hold theirs cancelled")
		For g = 2, 3 {
			Do $$$AssertEquals(..EndOnce(ws, g)_" "_..OperationState(ws, ..ResetOperation(ws, g)), "ok running ", "the clean-up of generation "_g_", asked to end, does not read succeeded while generation 1's objects are open")
		}

		Do $$$AssertEquals(..UndoWait(ws, 60), 0, "the worker runs every undo")
		Set kind = ""
		For {
			Set kind = $Order(want(kind))
			Quit:kind=""
			Set id = ""
			For {
				Set id = $Order(want(kind, id))
				Quit:id=""
				Do $$$AssertEquals(..UndoCount(ws, kind, id, "delivered")_" of "_..UndoCount(ws, kind, id, ""), "1 of 3", kind_" "_id_": one undo delivered of the three written")
			}
		}
		For g = 2, 3 {
			Do $$$AssertEquals(..EndOnce(ws, g)_" "_..OperationState(ws, ..ResetOperation(ws, g)), "ok succeeded ", "the clean-up of generation "_g_" reads succeeded once those objects are undone")
		}
		Do $$$AssertEquals(..OperationState(ws, ..ResetOperation(ws, 4)), "succeeded ", "and the third reset's, ended by the worker")
	} Catch ex {
		Do $$$AssertFailure("TestResetThriceUndoes raised "_ex.DisplayString())
	}
	While $TLevel > 0 { TRollback 1 }
	Kill ^||Contrast.Request
	If visitorId '= "" Do ..UndoForget(ws, visitorId)
	Do ##class(Contrast.Test.Worker).ReleaseWorker(held)
}

/// A reset while an undo of the reset before it is inside its product call. Generation 1 of a visitor's workspace holds
/// two decision issues awaiting their decisions (planted rows: the first names the product issue it would have, which
/// the product does not hold, so its cancel makes one call, the read; the second names none, so its cancel makes no
/// call). The first reset writes their cancels in generation 2. The worker's pass then runs in a process of its own
/// whose issue reads the product calls' test point holds back eight seconds before they are sent
/// (<method>Contrast.Product.Issues.TestDelay</method>, test mode only); while the first cancel is inside that read,
/// the second reset comes. The second reset leaves the running cancel running and writes nothing for its object, and
/// replaces the queued cancel of the second issue (cancelled in generation 2, written again in generation 3). The held
/// call goes on: the call log holds exactly one call naming the first issue's product uid, not two; its object has one
/// cancel row, delivered in generation 2, which ends the first reset's clean-up <code>succeeded</code> once the second
/// issue's cancel written again is delivered too.
/// <p>Needs <code>CONTRAST_TEST_MODE=1</code>, local or demo, and fails without it. The worker's item is held from the
/// start; the delay is ended, its visitor and rows are removed and the worker is let go on every path
/// (<method>UndoEnd</method>).</p>
Method TestResetDuringUndo()
{
	Set ws = "", visitorId = "", job = "", held = ##class(Contrast.Test.Worker).HoldWorker()
	Try {
		If '$$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE"), "1", "the test runs the worker's passes and the product calls' test point, which need CONTRAST_TEST_MODE=1") Quit
		Set ws = ..UndoVisitor("ur", .visitorId)
		If '$$$AssertTrue(ws '= "", "a visitor's workspace is made") Quit
		Do ..Issue(ws, 1, 901, "awaiting_decision", "shortage", ""), ..Issue(ws, 1, 902, "awaiting_decision", "shortage", "")
		Set a = "di-1-PART901-1-r1", b = "di-1-PART902-1-r1", uid = ##class(Contrast.Shortage).IssueUid(ws, a)
		&sql(UPDATE Contrast_Data.DecisionIssue SET productIssueUid = :uid WHERE workspaceId = :ws AND id = :a)
		Do $$$AssertStatusOK(..ResetOnce(ws, 1), "the first reset")
		Set first = ..ResetOperation(ws, 2)
		Set running = ..Column("SELECT id FROM Contrast_Data.Handoff WHERE workspaceId = ? AND generation = 2 AND kind = 'decision_task_cancel' AND objectId = ?", ws, a)
		If '$$$AssertTrue(running '= "", "it writes the cancel of "_a_" in generation 2") Quit
		Set mark = ##class(Contrast.Test.Housekeeping).LastLogId()

		// The worker's pass in a process of its own, its issue reads held back eight seconds.
		Job ##class(Contrast.Test.Workspace).HeldPass(8)
		Set job = $ZChild
		Set until = $ZHorolog + 60
		While (..Column("SELECT state FROM Contrast_Data.Handoff WHERE workspaceId = ? AND id = ?", ws, running) '= "running") && ($ZHorolog < until) { Hang 0.2 }
		If '$$$AssertEquals(..Column("SELECT state FROM Contrast_Data.Handoff WHERE workspaceId = ? AND id = ?", ws, running), "running", "the worker claims the cancel of "_a) Quit
		Hang 1
		Do $$$AssertStatusOK(..ResetOnce(ws, 2), "the second reset, while that cancel is inside its read")
		Do $$$AssertEquals(..Column("SELECT state FROM Contrast_Data.Handoff WHERE workspaceId = ? AND id = ?", ws, running), "running", "the running cancel is left running")
		Kill want
		Set want("decision_task_cancel", b) = 1
		Do $$$AssertEquals(..UndoRows(ws, 2, "cancelled"), ..UndoList(.want), "the queued cancel of "_b_" is cancelled")
		Do $$$AssertEquals(..UndoRows(ws, 3, "queued"), ..UndoList(.want), "and written again in generation 3; nothing is written for "_a)

		// The pass in its own process ends first, so every call it made is in the log before the calls are counted.
		Set until = $ZHorolog + 60
		While $Data(^$JOB(job)) && ($ZHorolog < until) { Hang 0.5 }
		Do $$$AssertEquals(..UndoWait(ws, 60), 0, "the worker runs every undo")
		Do $$$AssertEquals(##class(Contrast.Test.Housekeeping).LogLines(mark, "product_call", uid), 1, "one call names "_uid_" in the call log, not two")
		Do $$$AssertEquals(..UndoCount(ws, "decision_task_cancel", a, "")_" "_..Column("SELECT state||' '||productRef FROM Contrast_Data.Handoff WHERE workspaceId = ? AND id = ?", ws, running), "1 delivered "_uid, a_": one cancel row, the one that was running, delivered after reading "_uid)
		Do $$$AssertEquals(..UndoCount(ws, "decision_task_cancel", b, "delivered"), 1, b_": its cancel written again delivered")
		Do $$$AssertEquals(..EndOnce(ws, 2)_" "_..OperationState(ws, first), "ok succeeded ", "the first reset's clean-up reads succeeded once both are undone")
		Do $$$AssertEquals(..OperationState(ws, ..ResetOperation(ws, 3)), "succeeded ", "and the second's, ended by the worker")
	} Catch ex {
		Do $$$AssertFailure("TestResetDuringUndo raised "_ex.DisplayString())
	}
	If job '= "" {
		// The pass ends before the rows go; its delay is ended in any case.
		Set until = $ZHorolog + 30
		While $Data(^$JOB(job)) && ($ZHorolog < until) { Hang 0.5 }
		Do ##class(Contrast.Product.Issues).TestDelay(0, job)
	}
	Do ..UndoEnd(ws, visitorId, "", "", held)
}

/// A cancel that is running when a reset arrives, and then fails. A visitor's decision issue awaiting its decision is
/// the one open object of generation 1; the first reset writes its cancel in generation 2. The worker's pass, in a
/// process of its own, claims that cancel and holds its issue read back by the product calls' test point for the whole
/// bound of a product call, so the read sends nothing and the attempt fails, the last one allowed. While it is held a
/// second reset arrives: it leaves the running cancel running and writes no second undo for that issue, and its
/// clean-up reads <code>running</code>, not <code>succeeded</code>, also when asked to end while the cancel runs. Once
/// the cancel has failed, the first reset's clean-up, which the worker's record ends, reads <code>failed</code> with
/// <code>product_call_failed</code>, and so does the second's, asked to end as the housekeeping pass asks: neither ever
/// reads <code>succeeded</code>.
/// <p>Needs <code>CONTRAST_TEST_MODE=1</code> (the worker's passes and the product calls' test point), local or demo,
/// and fails without it. Nothing reaches the product: the one read is held until it gives up. The worker is held, the
/// test point ended and the setting of attempts put back on every path.</p>
Method TestResetRunningCancelFails()
{
	Set ws = "", visitorId = "", job = "", held = ##class(Contrast.Test.Worker).HoldWorker()
	Set saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_HANDOFF_MAX_ATTEMPTS")
	Try {
		If '$$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE"), "1", "the test runs the worker's passes and the product calls' test point, which need CONTRAST_TEST_MODE=1") Quit
		Set ws = ..UndoVisitor("uf", .visitorId)
		If '$$$AssertTrue(ws '= "", "a visitor's workspace is made") Quit
		Do ..Issue(ws, 1, 901, "awaiting_decision", "shortage", "")
		Set a = "di-1-PART901-1-r1", uid = ##class(Contrast.Shortage).IssueUid(ws, a)
		&sql(UPDATE Contrast_Data.DecisionIssue SET productIssueUid = :uid WHERE workspaceId = :ws AND id = :a)
		// One attempt, so the failed read is the cancel's end rather than a retry later.
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_HANDOFF_MAX_ATTEMPTS", 1)
		Do $$$AssertStatusOK(..ResetOnce(ws, 1), "the first reset")
		Set first = ..ResetOperation(ws, 2)
		Set running = ..Column("SELECT id FROM Contrast_Data.Handoff WHERE workspaceId = ? AND generation = 2 AND kind = 'decision_task_cancel' AND objectId = ?", ws, a)
		If '$$$AssertTrue(running '= "", "it writes the cancel of "_a_" in generation 2") Quit

		// The worker's pass in a process of its own, its issue read held back the whole bound of a product call.
		Job ##class(Contrast.Test.Workspace).HeldPass(##class(Contrast.Product.Issues).#TIMEOUT)
		Set job = $ZChild
		Set until = $ZHorolog + 60
		While (..Column("SELECT state FROM Contrast_Data.Handoff WHERE workspaceId = ? AND id = ?", ws, running) '= "running") && ($ZHorolog < until) { Hang 0.2 }
		If '$$$AssertEquals(..Column("SELECT state FROM Contrast_Data.Handoff WHERE workspaceId = ? AND id = ?", ws, running), "running", "the worker claims the cancel of "_a) Quit
		Hang 1
		Do $$$AssertStatusOK(..ResetOnce(ws, 2), "the second reset, while that cancel is inside its read")
		Set second = ..ResetOperation(ws, 3)
		Do $$$AssertEquals(..Column("SELECT state FROM Contrast_Data.Handoff WHERE workspaceId = ? AND id = ?", ws, running), "running", "the running cancel is left running")
		Do $$$AssertEquals(..UndoCount(ws, "decision_task_cancel", a, ""), 1, "no second undo is written for "_a)
		Do $$$AssertEquals(..OperationState(ws, second), "running ", "the second reset's clean-up waits for the running cancel: running, not succeeded")
		Do $$$AssertEquals(..EndOnce(ws, 3)_" "_..OperationState(ws, second), "ok running ", "and stays running when asked to end while that cancel runs")

		Set until = $ZHorolog + ##class(Contrast.Product.Issues).#TIMEOUT + 45
		While $Data(^$JOB(job)) && ($ZHorolog < until) { Hang 0.5 }
		Do $$$AssertEquals(..Column("SELECT state FROM Contrast_Data.Handoff WHERE workspaceId = ? AND id = ?", ws, running), "failed", "the cancel fails: its read sent nothing within the bound")
		Do $$$AssertEquals(..OperationState(ws, first), "failed product_call_failed", "the first reset's clean-up, ended by the worker's record, reads failed")
		Do $$$AssertEquals(..EndOnce(ws, 3)_" "_..OperationState(ws, second), "ok failed product_call_failed", "the second's, asked to end as the housekeeping pass asks, reads failed, not succeeded")
	} Catch ex {
		Do $$$AssertFailure("TestResetRunningCancelFails raised "_ex.DisplayString())
	}
	If job '= "" {
		// The pass ends before the rows go; its delay is ended in any case.
		Set until = $ZHorolog + ##class(Contrast.Product.Issues).#TIMEOUT + 15
		While $Data(^$JOB(job)) && ($ZHorolog < until) { Hang 0.5 }
		Do ##class(Contrast.Product.Issues).TestDelay(0, job)
	}
	Do ..UndoEnd(ws, visitorId, "", saved, held)
}

/// For <method>TestResetDuringUndo</method>, run as a job: one pass of the hand-off worker in this process, with this
/// process's issue reads held back <var>seconds</var> seconds by the product calls' test point, the delay ended after.
ClassMethod HeldPass(seconds As %Numeric)
{
	Do ##class(Contrast.Product.Issues).TestDelay(seconds, $Job)
	Do ##class(Contrast.BS.HandoffWorker).TestRun()
	Do ##class(Contrast.Product.Issues).TestDelay(0, $Job)
}

/// The expiry of a visitor whose workspace is in generation 2 and still holds open objects of generation 1, as a reset
/// whose undo was stopped leaves them (planted rows): a decision issue awaiting its decision, a failed one, a humidity
/// decision decided with <code>inspect</code> and a pending packing task, none with an undo; beside them a decided
/// issue (nothing to undo), one already undone (its cancel delivered in generation 2) and one whose cancel is still
/// queued. The housekeeping pass that expires it writes in generation 2 a cancel with the note
/// <code>Contrast: expired</code> of each of the three open issues and the packing task's withdrawal (while the product
/// keeps the packing list), each naming generation 1, and nothing for the other three. The waiting cancel then runs;
/// an hour after the expiry the purge still waits while the expiry's cancels are queued. Once the worker has run them,
/// each open object has one undo delivered, and the next pass purges the workspace.
/// <p>Needs <code>CONTRAST_TEST_MODE=1</code> (the housekeeping's and the worker's test passes), local or demo, and
/// fails without it. The worker's item is held and let go on every path; its visitor and rows are removed after.</p>
Method TestExpireOlderLeftovers()
{
	Set ws = "", visitorId = "", held = ##class(Contrast.Test.Worker).HoldWorker()
	Try {
		If '$$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE"), "1", "the test runs the housekeeping's and the worker's passes, which need CONTRAST_TEST_MODE=1") Quit
		Set ws = ..UndoVisitor("ux", .visitorId)
		If '$$$AssertTrue(ws '= "", "a visitor's workspace is made") Quit
		Do $$$AssertStatusOK(..ResetOnce(ws, 1), "the workspace moves to generation 2")
		Do ..Leftovers(ws, .want)
		Do ..Issue(ws, 1, 904, "awaiting_decision", "shortage", ""), ..Issue(ws, 1, 905, "awaiting_decision", "shortage", "")
		Do ##class(Contrast.Test.Housekeeping).Handoff(ws, 2, "ho-2-901", "decision_task_cancel", "delivered", "decision_issue", "di-1-PART904-1-r1", 1)
		Do ##class(Contrast.Test.Housekeeping).Handoff(ws, 2, "ho-2-902", "decision_task_cancel", "queued", "decision_issue", "di-1-PART905-1-r1", 1)
		Set t = ##class(Contrast.Test.Housekeeping).Now(), past = ##class(Contrast.Test.Housekeeping).Stamp(t - 120)
		&sql(UPDATE Contrast_Data.Visitor SET expiresAt = :past WHERE visitorId = :visitorId)
		Set sc = ##class(Contrast.BS.Housekeeping).TestRun(##class(Contrast.Test.Housekeeping).Utc(t), .done)
		Do $$$AssertStatusOK(sc, "the pass after the visitor's time answers OK")
		If '$$$AssertEquals(..Column("SELECT state FROM Contrast_Data.Workspace WHERE id = ?", ws), "expired", "and expires the visitor's workspace") Quit
		Do $$$AssertEquals(..UndoRows(ws, 2, "queued", "ho-2-902"), ..UndoList(.want), "it writes in generation 2 the undo of each open object of generation 1, naming generation 1")
		Set notes = ..Column("SELECT LIST(DISTINCT payload) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'decision_task_cancel' AND targetGeneration = 1 AND state = 'queued' AND id <> 'ho-2-902'", ws)
		Do $$$AssertEquals(notes, "{""note"":""Contrast: expired""}", "each cancel with the note Contrast: expired")
		Do $$$AssertEquals(..UndoCount(ws, "decision_task_cancel", "di-1-PART903-1-r1", "")_" "_..UndoCount(ws, "decision_task_cancel", "di-1-PART904-1-r1", "")_" "_..UndoCount(ws, "decision_task_cancel", "di-1-PART905-1-r1", ""), "0 1 1", "nothing for the decided issue, the one undone or the one whose cancel waits")

		// The waiting cancel runs, as the worker would run it, so only the cancels the expiry wrote are left to run.
		&sql(UPDATE Contrast_Data.Handoff SET state = 'delivered' WHERE workspaceId = :ws AND id = 'ho-2-902')
		Set hour = 3600 * ##class(Contrast.Setup).Setting("CONTRAST_PURGE_AFTER_HOURS"), past = ##class(Contrast.Test.Housekeeping).Stamp(t - hour - 60)
		&sql(UPDATE Contrast_Data.Workspace SET expiredAt = :past WHERE id = :ws)
		Set sc = ##class(Contrast.BS.Housekeeping).TestRun(##class(Contrast.Test.Housekeeping).Utc(t), .done)
		Do $$$AssertStatusOK(sc, "the pass an hour after the expiry answers OK")
		Do $$$AssertEquals(..Column("SELECT state FROM Contrast_Data.Workspace WHERE id = ?", ws), "expired", "and does not purge the workspace while the undo of generation 1 is queued")

		Do $$$AssertEquals(..UndoWait(ws, 60), 0, "the worker runs every undo")
		Set kind = ""
		For {
			Set kind = $Order(want(kind))
			Quit:kind=""
			Set id = ""
			For {
				Set id = $Order(want(kind, id))
				Quit:id=""
				Do $$$AssertEquals(..UndoCount(ws, kind, id, "delivered"), 1, kind_" "_id_": one undo delivered")
			}
		}
		Set sc = ##class(Contrast.BS.Housekeeping).TestRun(##class(Contrast.Test.Housekeeping).Utc(t), .done)
		Do $$$AssertStatusOK(sc, "the next pass answers OK")
		Do $$$AssertEquals(..Column("SELECT state FROM Contrast_Data.Workspace WHERE id = ?", ws), "purged", "and purges the workspace once nothing of it is left to run")
	} Catch ex {
		Do $$$AssertFailure("TestExpireOlderLeftovers raised "_ex.DisplayString())
	}
	While $TLevel > 0 { TRollback 1 }
	Kill ^||Contrast.Request
	If visitorId '= "" Do ..UndoForget(ws, visitorId)
	Do ##class(Contrast.Test.Worker).ReleaseWorker(held)
}

/// The expiry of a visitor's workspace in its first generation, by the one rule the reset's undo follows: of its open
/// objects (planted rows), a decision issue whose cancel of ours is already queued and one whose cancel is running get
/// no second cancel; a decision issue closed in our tables (<code>superseded</code>) whose cancel was written and never
/// delivered (it reads <code>cancelled</code>) gets one; and an issue awaiting its decision with no cancel gets one.
/// The housekeeping pass that expires the workspace writes each new cancel in generation 1, naming generation 1, with
/// the note <code>Contrast: expired</code>, and leaves the planted cancels as they were.
/// <p>Needs <code>CONTRAST_TEST_MODE=1</code> (the housekeeping's test pass), local or demo, and fails without it. The
/// worker's item is held and let go on every path; its visitor and rows are removed after.</p>
Method TestExpireCurrentGeneration()
{
	Set ws = "", visitorId = "", held = ##class(Contrast.Test.Worker).HoldWorker()
	Try {
		If '$$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE"), "1", "the test runs the housekeeping's pass, which needs CONTRAST_TEST_MODE=1") Quit
		Set ws = ..UndoVisitor("uc", .visitorId)
		If '$$$AssertTrue(ws '= "", "a visitor's workspace is made") Quit
		Do ..Issue(ws, 1, 906, "awaiting_decision", "shortage", ""), ..Issue(ws, 1, 907, "awaiting_decision", "shortage", "")
		Do ..Issue(ws, 1, 908, "superseded", "shortage", ""), ..Issue(ws, 1, 909, "awaiting_decision", "shortage", "")
		Do ##class(Contrast.Test.Housekeeping).Handoff(ws, 1, "ho-1-906", "decision_task_cancel", "queued", "decision_issue", "di-1-PART906-1-r1", 1)
		Do ##class(Contrast.Test.Housekeeping).Handoff(ws, 1, "ho-1-907", "decision_task_cancel", "running", "decision_issue", "di-1-PART907-1-r1", 1)
		Do ##class(Contrast.Test.Housekeeping).Handoff(ws, 1, "ho-1-908", "decision_task_cancel", "cancelled", "decision_issue", "di-1-PART908-1-r1", 1)
		Set planted = ..Column("SELECT LIST(id||' '||state) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND id IN ('ho-1-906', 'ho-1-907', 'ho-1-908')", ws)
		Set t = ##class(Contrast.Test.Housekeeping).Now(), past = ##class(Contrast.Test.Housekeeping).Stamp(t - 120)
		&sql(UPDATE Contrast_Data.Visitor SET expiresAt = :past WHERE visitorId = :visitorId)
		Set sc = ##class(Contrast.BS.Housekeeping).TestRun(##class(Contrast.Test.Housekeeping).Utc(t), .done)
		Do $$$AssertStatusOK(sc, "the pass after the visitor's time answers OK")
		If '$$$AssertEquals(..Column("SELECT state FROM Contrast_Data.Workspace WHERE id = ?", ws), "expired", "and expires the visitor's workspace") Quit
		Set counts = ""
		For n = 906, 907, 908, 909 { Set counts = counts_$Select(counts = "": "", 1: " ")_..UndoCount(ws, "decision_task_cancel", "di-1-PART"_n_"-1-r1", "") }
		Do $$$AssertEquals(counts, "1 1 2 1", "cancels of 906 to 909: none more for the queued and the running cancel, one for the closed issue whose cancel never went out and one for the open issue")
		Set sql = "SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'decision_task_cancel' AND objectId = ? AND generation = 1 AND targetGeneration = 1 AND state = 'queued' AND payload = ?"
		Set note = {"note": "Contrast: expired"}.%ToJSON()
		Do $$$AssertEquals(..Column(sql, ws, "di-1-PART908-1-r1", note)_" "_..Column(sql, ws, "di-1-PART909-1-r1", note), "1 1", "each new cancel is queued in generation 1, naming generation 1, with the note Contrast: expired")
		Do $$$AssertEquals(..Column("SELECT LIST(id||' '||state) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND id IN ('ho-1-906', 'ho-1-907', 'ho-1-908')", ws), planted, "the planted cancels are left as they were")
	} Catch ex {
		Do $$$AssertFailure("TestExpireCurrentGeneration raised "_ex.DisplayString())
	}
	While $TLevel > 0 { TRollback 1 }
	Kill ^||Contrast.Request
	If visitorId '= "" Do ..UndoForget(ws, visitorId)
	Do ##class(Contrast.Test.Worker).ReleaseWorker(held)
}

/// For the undo tests: a visitor's workspace made by <method>Visitor</method> for the tag <var>tag</var>, with an active
/// visitor's row that expires in a day, so no housekeeping pass expires the workspace while a test runs; returns its
/// id ("" when it could not be made) and the visitor's in <var>visitorId</var>.
ClassMethod UndoVisitor(tag As %String, Output visitorId As %String) As %String
{
	Set visitorId = "", ws = ..Visitor(tag)
	If ws = "" Quit ""
	Set visitorId = "t"_tag_$Job
	Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.Visitor WHERE visitorId = ?", visitorId)
	Do ##class(Contrast.Test.Housekeeping).Visitor(visitorId, "active", ##class(Contrast.Test.Housekeeping).Now() + 86400)
	Quit ws
}

/// For the undo tests: removes the visitor <var>visitorId</var>, its workspace <var>ws</var>, its rows and its nodes.
ClassMethod UndoForget(ws As %String, visitorId As %String)
{
	If ws '= "" Do ##class(Contrast.Test.Housekeeping).Clean(ws)
	Do ..Unvisit($ListBuild(visitorId))
}

/// For the undo tests that raise issues in the product: the end of a test, whatever its result, in one protected
/// block. The request's state goes, the settings in <var>saved</var> are put back, the product's issues of the decision
/// issues <var>ids</var> (a list) of <var>ws</var> are closed with their decision tasks (<method>CloseRaised</method>)
/// before the visitor <var>visitorId</var> and its rows are removed; an error on the way is reported as a failed
/// assertion with its text. The worker held in <var>held</var> is let go after the block, so also when it failed.
Method UndoEnd(ws As %String, visitorId As %String, ids As %List, saved, held As %Boolean)
{
	While $TLevel > 0 { TRollback 1 }
	Try {
		Kill ^||Contrast.Request
		If saved '= "" Do ##class(Contrast.Test.API).RestoreSettings(saved)
		Set left = ..CloseRaised(ws, ids)
		If left '= "" Do $$$AssertFailure("clean-up: the product's issues the test raised are not all closed: "_left)
		If visitorId '= "" Do ..UndoForget(ws, visitorId)
	} Catch ex {
		Do $$$AssertFailure("clean-up raised "_ex.DisplayString())
	}
	Do ##class(Contrast.Test.Worker).ReleaseWorker(held)
}

/// For the undo tests: closes in the product the issue of each decision issue of <var>ids</var> (a list) of
/// <var>ws</var> that the product holds and does not read <code>closed</code>, and ends a decision task still open on
/// it, so a test leaves no open issue of its own behind. A close the product refuses while its analysis of the issue is
/// starting or running is tried again every two seconds for at most 150 seconds (the product begins an analysis at its
/// next full minute). Returns "" when nothing of them is left open, else what is, in words.
ClassMethod CloseRaised(ws As %String, ids As %List) As %String
{
	Set left = "", cid = "c-undo-test-000000000001"
	If '$ListValid(ids) Quit left
	For i = 1:1:$ListLength(ids) {
		Set id = $ListGet(ids, i)
		Continue:id=""
		Set uid = ..Column("SELECT productIssueUid FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ws, id)
		If uid '= "" {
			Set until = $ZHorolog + 150, status = ""
			For {
				Set sc = ##class(Contrast.Product.Issues).Read(uid, cid, .code, .text, .issue)
				Set status = $Select(code = 404: "gone", $IsObject(issue): issue.status, 1: "unread "_code)
				Quit:(status = "gone")||(status = "closed")
				If $IsObject(issue) Do ##class(Contrast.Product.Issues).Close(uid, "Contrast: test ended", cid, .code, .text)
				Quit:$ZHorolog>=until
				Hang 2
			}
			If (status '= "gone") && (status '= "closed") Set left = left_$Select(left = "": "", 1: "; ")_uid_" "_status
		}
		Set task = ##class(Contrast.Product.Workflow).FindOpenTask(ws_"/"_id, "decision")
		If task '= "" {
			Set sc = ##class(Contrast.Product.Workflow).EndTask(task)
			If $$$ISERR(sc) Set left = left_$Select(left = "": "", 1: "; ")_"task "_task_" "_$System.Status.GetOneErrorText(sc)
		}
	}
	Quit left
}

/// For the undo tests: the objects a visitor's generation 1 leaves open, planted in <var>ws</var>, with a decided
/// decision issue that leaves nothing open; <var>want</var> is set to the undo each open one needs,
/// <code>want(kind, objectId)</code> = 1, the generation it names.
ClassMethod Leftovers(ws As %String, Output want)
{
	Kill want
	Do ..Issue(ws, 1, 901, "awaiting_decision", "shortage", ""), ..Issue(ws, 1, 902, "failed", "shortage", "")
	Do ..Issue(ws, 1, 91, "decided", "humidity", "inspect"), ..Issue(ws, 1, 903, "decided", "shortage", "ask_dock")
	Do ..Task(ws, 1, 901, "pending")
	For id = "di-1-PART901-1-r1", "di-1-PART902-1-r1", "dh-1-ex-fixture-2026121191" { Set want("decision_task_cancel", id) = 1 }
	If ##class(Contrast.Setup).Setting("CONTRAST_PACKING_ROUTE") '= "table" Set want("packing_task_cancel", "pk-1-901") = 1
}

/// For the undo tests: the states of the decision issues <var>ids</var> (a list) of <var>ws</var>, joined by spaces,
/// once each is <var>want</var>, failed or cancelled and no raise of the workspace is left to run, running one pass of
/// the hand-off worker every second for at most <var>seconds</var> seconds: the product begins an analysis at its next
/// full minute.
ClassMethod UndoIssues(ws As %String, ids As %List, want As %String, seconds As %Integer) As %String
{
	Set until = $ZHorolog + seconds
	For {
		Do ##class(Contrast.BS.HandoffWorker).TestRun()
		Set states = "", settled = 1
		For i = 1:1:$ListLength(ids) {
			Set state = ..Column("SELECT state FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ws, $List(ids, i))
			Set states = states_$Select(i > 1: " ", 1: "")_state
			If (state '= want) && (state '= "failed") && (state '= "cancelled") Set settled = 0
		}
		If settled && (+..Column("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'decision_issue_raise' AND state IN ('queued', 'running')", ws) = 0) Quit
		Quit:$ZHorolog>=until
		Hang 1
	}
	Quit states
}

/// For the undo tests: how many undo hand-offs of <var>ws</var> (each naming a generation before its own) are still
/// queued or running, once none is or after <var>seconds</var> seconds, running one pass of the hand-off worker every
/// second meanwhile.
ClassMethod UndoWait(ws As %String, seconds As %Integer) As %Integer
{
	Set until = $ZHorolog + seconds
	For {
		Set left = +..Column("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND targetGeneration < generation AND state IN ('queued', 'running')", ws)
		Quit:left=0
		Quit:$ZHorolog>=until
		Do ##class(Contrast.BS.HandoffWorker).TestRun()
		Hang 1
	}
	Quit left
}

/// For the undo tests: the undo hand-offs of <var>ws</var> written in <var>generation</var> (each naming an earlier
/// one) in <var>state</var>, all but the row <var>except</var>, as <method>UndoList</method> gives them; two rows on one
/// object show both their generations.
ClassMethod UndoRows(ws As %String, generation As %Integer, state As %String, except As %String = "") As %String
{
	Kill set
	// An empty argument is SQL's null, which no comparison matches, so the row left out is named only when there is one.
	Set sql = "SELECT kind, objectId, targetGeneration FROM Contrast_Data.Handoff WHERE workspaceId = ? AND generation = ? AND targetGeneration < ? AND state = ?"
	If except = "" {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, ws, generation, generation, state)
	} Else {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, sql_" AND id <> ?", ws, generation, generation, state, except)
	}
	While rs.%Next() {
		Set kind = rs.%GetData(1), id = rs.%GetData(2)
		Set set(kind, id) = $Select($Data(set(kind, id)): set(kind, id)_",", 1: "")_rs.%GetData(3)
	}
	Quit ..UndoList(.set)
}

/// For the undo tests: <code>set(kind, objectId)</code> = the generation named, as one line of
/// <code>kind objectId generation</code> entries in collation order, joined by "; ".
ClassMethod UndoList(ByRef set) As %String
{
	Set out = "", kind = ""
	For {
		Set kind = $Order(set(kind))
		Quit:kind=""
		Set id = ""
		For {
			Set id = $Order(set(kind, id), 1, named)
			Quit:id=""
			Set out = out_$Select(out = "": "", 1: "; ")_kind_" "_id_" "_named
		}
	}
	Quit out
}

/// For the undo tests: how many hand-offs of <var>kind</var> on object <var>objectId</var> of <var>ws</var> are in
/// <var>state</var> ("" for any state).
ClassMethod UndoCount(ws As %String, kind As %String, objectId As %String, state As %String) As %Integer
{
	If state = "" Quit +..Column("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = ? AND objectId = ?", ws, kind, objectId)
	Quit +..Column("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = ? AND objectId = ? AND state = ?", ws, kind, objectId, state)
}

/// The id of the clean-up operation of the reset that started generation <var>generation</var> of <var>ws</var>.
ClassMethod ResetOperation(ws As %String, generation As %Integer) As %String
{
	Quit ..Column("SELECT id FROM Contrast_Data.Operation WHERE workspaceId = ? AND generation = ? AND kind = 'reset'", ws, generation)
}

/// The status of the product's issue of uid <var>uid</var>, "" when the product holds none.
ClassMethod ProductStatus(uid As %String) As %String
{
	Quit ..Column("SELECT status FROM SC_Data.Issue WHERE uid = ?", uid)
}

/// For <method>TestResetCleanupEnds</method>: sets the object of hand-off <var>id</var> of <var>ws</var> to the decision
/// issue <var>objectId</var>; with <var>target</var>, also makes it a cancel naming that generation.
ClassMethod Object(ws As %String, id As %String, objectId As %String, target As %Integer = "")
{
	If target = "" {
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET objectId = ? WHERE workspaceId = ? AND id = ?", objectId, ws, id)
	} Else {
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET objectId = ?, kind = 'decision_task_cancel', targetGeneration = ? WHERE workspaceId = ? AND id = ?", objectId, target, ws, id)
	}
}

/// For <method>TestResetCleanupEnds</method>: the clean-up operation of a reset into <var>generation</var> of
/// <var>ws</var>, running, with an undo hand-off queued for each id of <var>ids</var> (comma separated); returns the
/// operation's id.
ClassMethod Cleanup(ws As %String, generation As %Integer, ids As %String) As %String
{
	Set operationId = ""
	If '##class(Contrast.Workspace).Lock(ws) $$$ThrowStatus(##class(Contrast.Engine).Error("workspace_busy"))
	Try {
		TStart
		$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(ws, generation, .operationId, "reset", "workspace", ws, "running", "c-cleanup-test-000000000001"))
		TCommit
	} Catch ex {
		While $TLevel > 0 { TRollback 1 }
		Do ##class(Contrast.Workspace).Unlock(ws)
		Throw ex
	}
	Do ##class(Contrast.Workspace).Unlock(ws)
	For i = 1:1:$Length(ids, ",") {
		Set id = $Piece(ids, ",", i)
		Continue:id=""
		Do ..Handoff(ws, generation, id, "queued", 0)
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET kind = 'decision_task_cancel', targetGeneration = ? WHERE workspaceId = ? AND id = ?", generation - 1, ws, id)
	}
	Quit operationId
}

/// Asks <method>Contrast.Workspace.EndCleanup</method> once, as a caller does: under the lock and in a transaction it
/// commits. Returns "ok", or the error's code.
ClassMethod EndOnce(ws As %String, generation As %Integer) As %String
{
	If '##class(Contrast.Workspace).Lock(ws) Quit "busy"
	TStart
	Set sc = ##class(Contrast.Workspace).EndCleanup(ws, generation)
	If $$$ISOK(sc) {
		TCommit
	} Else {
		TRollback 1
	}
	Do ##class(Contrast.Workspace).Unlock(ws)
	Quit $Select($$$ISOK(sc): "ok", 1: ##class(Contrast.Engine).ErrorCode(sc))
}

/// An operation's state and error code, read by SQL.
ClassMethod OperationState(ws As %String, operationId As %String) As %String
{
	Quit ..Column("SELECT state||' '||NVL(errorCode, '') FROM Contrast_Data.Operation WHERE workspaceId = ? AND id = ?", ws, operationId)
}

/// <method>Contrast.Workspace.UndoProductSide</method>'s reset form on rows planted in a test workspace (a visitor's)
/// that moves from generation 1 to 2. Generation 1 holds a decision issue in each state, among them a humidity decision
/// decided with <code>inspect</code> and one decided with <code>dismiss</code>; a packing task in each state; and
/// hand-offs queued, running, delivered and failed. Generation 2 holds an open issue, an open task and a queued
/// hand-off of its own.
/// <p>In generation 2, with target generation 1, it writes exactly: a cancel with the note of each issue raising,
/// analysing, awaiting a decision, deciding or failed (a humidity decision awaiting one among them), and of the
/// humidity decision decided with <code>inspect</code>; and the withdrawal of each packing task pending or open (none while the packing list is kept by
/// Contrast itself). A visitor's workspace gets no reservation mirror and no flag sync. The count it gives is the number
/// written. Generation 1's queued and running hand-offs are cancelled; its delivered and failed ones, and everything of
/// generation 2, are left as they were.</p>
/// <p>The worker's production item is held for the whole test, as the release tests hold it, so no row the test
/// plants or the undo writes is claimed before it is read; it is let go on every path, after the rows are removed.</p>
Method TestUndoProductSide()
{
	Set ws = "t-wsp-undo-"_$Job, n = 0
	Set held = ##class(Contrast.Test.Release).HoldWorker()
	Try {
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 2, 0)
		For item = "raising shortage", "analysing shortage", "awaiting_decision shortage", "deciding shortage", "failed shortage", "decided shortage ask_dock", "superseded shortage", "cancelled shortage", "decided humidity inspect", "decided humidity dismiss", "awaiting_decision humidity" {
			Do ..Issue(ws, 1, $Increment(n), $Piece(item, " "), $Piece(item, " ", 2), $Piece(item, " ", 3))
		}
		Do ..Issue(ws, 2, 1, "awaiting_decision", "shortage", "")
		Set n = 0
		For state = "pending", "open", "started", "cancelled" { Do ..Task(ws, 1, $Increment(n), state) }
		Do ..Task(ws, 2, 1, "open")
		Do ..Handoff(ws, 1, "ho-1-1", "queued", 0), ..Handoff(ws, 1, "ho-1-2", "running", 1)
		Do ..Handoff(ws, 1, "ho-1-3", "delivered", 1), ..Handoff(ws, 1, "ho-1-4", "failed", 8)
		Do ..Handoff(ws, 2, "ho-2-90", "queued", 0)

		If '$$$AssertTrue(##class(Contrast.Workspace).Lock(ws), "the test takes the lock") Quit
		TStart
		Set sc = ##class(Contrast.Workspace).UndoProductSide(ws, 1, 2, "Contrast: reset", "c-undo-test-000000000001", .count)
		If $$$ISOK(sc) {
			TCommit
		} Else {
			TRollback 1
		}
		Do ##class(Contrast.Workspace).Unlock(ws)
		If '$$$AssertStatusOK(sc, "the product side of generation 1 is undone") Quit

		Kill want
		For id = "di-1-PART001-1-r1", "di-1-PART002-1-r1", "di-1-PART003-1-r1", "di-1-PART004-1-r1", "di-1-PART005-1-r1", "dh-1-ex-fixture-2026121109", "dh-1-ex-fixture-2026121111" {
			Set want("decision_task_cancel", id) = ""
		}
		If ##class(Contrast.Setup).Setting("CONTRAST_PACKING_ROUTE") '= "table" Set want("packing_task_cancel", "pk-1-1") = "", want("packing_task_cancel", "pk-1-2") = ""
		Kill made
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT kind, objectId, payload, targetGeneration, state, correlationId FROM Contrast_Data.Handoff WHERE workspaceId = ? AND generation = 2 AND id <> 'ho-2-90'", ws)
		While rs.%Next() {
			Set kind = rs.%Get("kind"), id = rs.%Get("objectId"), made(kind, id) = rs.%Get("payload")
			Do $$$AssertEquals(rs.%Get("targetGeneration")_" "_rs.%Get("state")_" "_rs.%Get("correlationId"), "1 queued c-undo-test-000000000001", kind_" "_id_": queued for generation 1 with the caller's correlation id")
		}
		Do $$$AssertEquals(..Listed(.made), ..Listed(.want, , .total), "exactly the cancels of the open issues and of the inspection, and the withdrawals of the pending and open tasks")
		Do $$$AssertEquals(count, total, "the count is the number written")
		Set id = "" For { Set id = $Order(made("decision_task_cancel", id), 1, payload) Quit:id=""  Do $$$AssertEquals(payload, "{""note"":""Contrast: reset""}", id_" with the note") }
		Set states = ""
		For id = "ho-1-1", "ho-1-2", "ho-1-3", "ho-1-4", "ho-2-90" { Set states = states_" "_..Column("SELECT state FROM Contrast_Data.Handoff WHERE workspaceId = ? AND id = ?", ws, id) }
		Do $$$AssertEquals(states, " cancelled cancelled delivered failed queued", "generation 1's queued and running hand-offs are cancelled, the rest left as they were")
		Do $$$AssertEquals(..Column("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND generation = 1", ws), 4, "nothing is written in generation 1")
	} Catch ex {
		Do $$$AssertFailure("TestUndoProductSide raised "_ex.DisplayString())
	}
	While $TLevel > 0 { TRollback 1 }
	Kill ^||Contrast.Request
	Try {
		For table = "DecisionIssue", "PackingTask" { Do ##class(Contrast.Test.API).Delete(table, ws) }
		Do ..Clean(ws)
	} Catch ex {
		Do $$$AssertFailure("TestUndoProductSide's rows were not all removed: "_ex.DisplayString())
	}
	Do ##class(Contrast.Test.Release).ReleaseWorker(held)
}

/// For <method>TestUndoProductSide</method>: decision issue number <var>n</var> of <var>ws</var>'s generation
/// <var>generation</var>, about a shortage (<code>di-&lt;g&gt;-PART00n-1-r1</code>) or the humidity
/// (<code>dh-&lt;g&gt;-ex-fixture-20261211nn</code>), in <var>state</var>, with <var>option</var> chosen when given.
ClassMethod Issue(ws As %String, generation As %Integer, n As %Integer, state As %String, subject As %String, option As %String)
{
	Set now = $ZDateTime($ZTimeStamp, 3, 1, 0), row = ##class(Contrast.Data.DecisionIssue).%New()
	Set row.workspaceId = ws, row.generation = generation, row.subjectKind = subject, row.evidenceRevision = 1
	If subject = "humidity" {
		Set row.id = "dh-"_generation_"-ex-fixture-20261211"_$Translate($Justify(n, 2), " ", "0"), row.episodeId = "hu-"_generation_"-"_n
		Set row.route = "kpi", row.legalOptions = "D,E", row.rulesPick = "inspect"
	} Else {
		Set row.id = "di-"_generation_"-PART"_$Translate($Justify(n, 3), " ", "0")_"-1-r1", row.episodeId = "se-"_generation_"-PART"_$Translate($Justify(n, 3), " ", "0")_"-1"
		Set row.route = "api", row.legalOptions = "A,B", row.rulesPick = "ask_dock"
	}
	Set row.state = state, row.simulated = 0, row.decisionDigest = "digest-"_n, row.raisedAt = now
	Set row.correlationId = "c-undo-test-000000000001"
	If option '= "" Set row.selectedOption = option, row.decidedBy = "local", row.decidedAt = now
	$$$ThrowOnError(row.%Save())
}

/// For <method>TestUndoProductSide</method>: packing task <code>pk-&lt;g&gt;-n</code> of <var>ws</var>'s generation
/// <var>generation</var>, for its own release, in <var>state</var>.
ClassMethod Task(ws As %String, generation As %Integer, n As %Integer, state As %String)
{
	Set row = ##class(Contrast.Data.PackingTask).%New()
	Set row.workspaceId = ws, row.generation = generation, row.id = "pk-"_generation_"-"_n, row.releaseId = "rel-"_generation_"-"_n
	Set row.state = state, row.subject = "Contrast packing test "_n
	Do row.manifest.Write("{}")
	$$$ThrowOnError(row.%Save())
}

/// A reset of the base workspace by its route, as the page sends it: the change marker, a key, the generation it
/// shows and no body. First a release is approved in the generation the reset ends, so that generation holds a
/// packing task, reservations of product lots and their hand-offs, and the worker is held, so they are still queued.
/// <p>The reset answers <code>200</code> with the new generation's context (revision 0, plan revision 1, plan
/// <code>pl-&lt;g+1&gt;-1</code>), the generation it ended and its clean-up operation, of kind <code>reset</code>,
/// <code>running</code>, about the workspace, with no step and no deadline; no readiness answer begun before it is served
/// after it (<class>Contrast.Health</class>, <code>Moved</code>). The workspace counts the reset and lists its
/// instant first. In the new generation it wrote the hand-offs that undo the old one's product side, and no other: the
/// withdrawal of each packing task still pending or open, the product reserved quantity of each product lot with an
/// active reservation, a cancel with the note <code>Contrast: reset</code> of each decision issue still open (and of
/// each closed in our tables whose cancel of ours was never delivered), a flag sync of each part whose episode wanted a
/// decision, and on the KPI's route the warehouse location's humidity flag sync while its alert was wanted. In F1's
/// first generation with no release before the test's own and no decision issue but the start's two (a fresh F1's)
/// these are known: the release's packing task, its ten product lots, the humidity decision
/// <code>dh-1-ex-fixture-2026121103</code> and the start's <code>di-1-PART001-1-r1</code>, the part
/// <code>PART001</code> and the location <code>LOC-WARE-001</code>; in a
/// later generation, or a first one that tests before it on the same instance have changed, they are read from the
/// generation's rows before the reset, and with them the objects of earlier generations whose undo was never delivered
/// (a reset cancelled it before it ran, as when the product's analysis answered "not yet" and the next reset came
/// first, or it failed), which the reset writes again under the earliest generation that still wants each, as the
/// product's own list of them gives (<method>Contrast.Workspace.StillOpen</method>, whose rules the tests of two and
/// three resets and of the undo itself hold). The hand-offs written are those objects, each once, and their number is
/// the audit row's. No hand-off of the old generation is left to run. The audit row
/// <code>workspace_reset</code> names the old generation; the old shortage figures are no longer current, the new
/// plan's are; the new plan's cause is <code>reset</code>; the old generation's effects are gone. The clean-up
/// operation reads <code>running</code> by its route and stays so while the worker is held, whoever asks it to end. A
/// cancel of the old release with a new key and the old generation answers <code>409 generation_ended</code>, and the
/// board is read in the new generation.</p>
/// <p>It covers the reset of a generation with a release approved. It reads Contrast's rows only: what Supply Chain
/// Orchestrator shows once the worker has run the undo hand-offs is not read here.</p>
/// <p>It moves the base workspace to its next generation for good: it needs an F1 of its own, or runs after every test
/// that reads F1's first generation.</p>
Method TestReset()
{
	Set held = ##class(Contrast.Test.Release).HoldWorker(), g = ..Generation()
	Try {
		Do ##class(Contrast.Test.Release).Ready("data,python,plan", 30)
		// What a fresh F1 leaves open is known only while the first generation holds no release before this test's own
		// and no decision issue but the two the start raises (a settings change or a refresh raises the part's again).
		Set fresh = (g = 1) && (##class(Contrast.Test.Release).Value("SELECT COUNT(*) FROM Contrast_Data.Release WHERE workspaceId = 'base' AND generation = ?", g) = 0)
		Set fresh = fresh && (##class(Contrast.Test.Release).Value("SELECT COUNT(*) FROM Contrast_Data.DecisionIssue WHERE workspaceId = 'base' AND generation = ? AND id NOT IN ('dh-1-ex-fixture-2026121103', 'di-1-PART001-1-r1')", g) = 0)
		Do $$$LogMessage("generation "_g_$Select(fresh: ", as a fresh F1 leaves it: the known undo hand-offs", 1: ": the undo hand-offs read from its rows"))
		Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen("base"), resets = row.resetsTotal, times = row.resetTimes
		Kill row
		Set ids = ##class(Contrast.Test.Release).ReadyOrders(2)
		Set status = ##class(Contrast.Test.Release).Http("POST", "/releases/preview", {"orderIds": (ids)}, "", , .preview, , .text)
		If '$$$AssertEquals(status, 200, "a preview in generation "_g_": "_$Extract(text, 1, 200)) Quit
		Set status = ##class(Contrast.Test.Release).Http("POST", "/releases", {"previewToken": (preview.previewToken)}, ##class(Contrast.Test.Release).NewKey(), , .approval, , .text)
		If '$$$AssertEquals(status, 201, "its approval: "_$Extract(text, 1, 200)) Quit
		Set releaseId = approval.release.releaseId, taskId = approval.release.packingTask.packingTaskId
		// The undo hand-offs the reset must write, by kind and object, whatever generation each names.
		Kill want, mine
		Set packing = (##class(Contrast.Setup).Setting("CONTRAST_PACKING_ROUTE") '= "table")
		// Each lot by its uid exactly as stored, the form the product takes a write to it in.
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT DISTINCT %EXACT(lotId) FROM Contrast_Data.Reservation WHERE workspaceId = 'base' AND releaseId = ? AND lotId IN (SELECT uid FROM SC_Data.ProductInventory)", releaseId)
		While rs.%Next() { Set mine(rs.%GetData(1)) = "" }
		Set location = ##class(Contrast.Setup).Setting("CONTRAST_LOCATION_ID")
		Set humidity = (##class(Contrast.Weather.Alert).RouteInForce() = "kpi") && ##class(Contrast.Weather.Alert).WantedIn("base", g, location)
		If humidity Set want("humidity_flag_sync", location) = ""
		If fresh {
			// A fresh F1's first generation: what the start left open is known, and the release is the only one.
			If packing Set want("packing_task_cancel", taskId) = ""
			Merge want("reservation_mirror") = mine
			Do $$$AssertEquals(..Listed(.want, "reservation_mirror"), 10, "F1: the release reserves ten product lots")
			Do $$$AssertEquals(location_" "_humidity, "LOC-WARE-001 1", "F1: the humidity alert is wanted at LOC-WARE-001 on the KPI's route")
			Set want("decision_task_cancel", "dh-1-ex-fixture-2026121103") = "", want("decision_task_cancel", "di-1-PART001-1-r1") = ""
			Set want("decision_flag_sync", "PART001") = ""
		} Else {
			// A later generation, or a first one that tests before this one changed: every packing task still to
			// withdraw, every lot with an active reservation, each decision issue by its state (and each closed in our
			// tables whose cancel of ours was never delivered), each part whose episode wanted a decision.
			If packing {
				Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id FROM Contrast_Data.PackingTask WHERE workspaceId = 'base' AND generation = ? AND state IN ('pending', 'open')", g)
				While rs.%Next() { Set want("packing_task_cancel", rs.%Get("id")) = "" }
				Do $$$AssertTrue($Data(want("packing_task_cancel", taskId)), "the release's packing task "_taskId_" is still to withdraw")
			}
			Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT DISTINCT %EXACT(lotId) FROM Contrast_Data.Reservation WHERE workspaceId = 'base' AND generation = ? AND state = 'active' AND lotId IN (SELECT uid FROM SC_Data.ProductInventory)", g)
			While rs.%Next() { Set want("reservation_mirror", rs.%GetData(1)) = "" }
			Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id, state, subjectKind, selectedOption FROM Contrast_Data.DecisionIssue WHERE workspaceId = 'base' AND generation = ?", g)
			While rs.%Next() {
				Set id = rs.%Get("id"), state = rs.%Get("state"), inspect = (rs.%Get("subjectKind") = "humidity") && (state = "decided") && (rs.%Get("selectedOption") = "inspect")
				Set closed = $ListFind($ListBuild("superseded", "cancelled"), state) && ..Column("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND kind = 'decision_task_cancel' AND objectId = ?", id) && '..Column("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND kind = 'decision_task_cancel' AND objectId = ? AND state = 'delivered'", id)
				If $ListFind($ListBuild("raising", "analysing", "awaiting_decision", "deciding", "failed"), state) || inspect || closed Set want("decision_task_cancel", id) = ""
			}
			Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT partId FROM Contrast_Data.ShortageEpisode WHERE workspaceId = 'base' AND generation = ? AND state = 'decision_required'", g)
			While rs.%Next() { Set want("decision_flag_sync", rs.%Get("partId")) = "" }
			// The objects of earlier generations whose undo was never delivered, read with nothing running, as the reset
			// reads them once it has cancelled every undo still queued.
			Do $$$AssertEquals(..Column("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND state = 'running'"), 0, "the worker is held: no hand-off of the base workspace is running")
			Set earlier = ##class(Contrast.Workspace).StillOpen("base", g - 1, "base")
			For i = 1:1:$ListLength(earlier) { Set want($List($List(earlier, i), 1), $List($List(earlier, i), 3)) = "" }
		}
		Set lot = "", missing = "" For { Set lot = $Order(mine(lot)) Quit:lot=""  If '$Data(want("reservation_mirror", lot)) Set missing = missing_" "_lot }
		Do $$$AssertTrue(($Data(mine) > 0) && (missing = ""), "the release reserves product lots, each wanted:"_$Select(missing = "": " yes", 1: missing))
		Do $$$AssertTrue(..OpenHandoffs(g) > 0, "the old generation has hand-offs still to run")

		Set headers = {"X-Contrast-Request": "1", "Idempotency-Key": (##class(Contrast.Test.Release).NewKey()), "X-Contrast-Generation": (g)}
		Set movedBefore = $Get(^Contrast.Health("moved"))
		If '..Expect("POST", "/workspace/reset", headers, , 200, .answer, .got) Quit
		Do $$$AssertTrue($Get(^Contrast.Health("moved")) > movedBefore, "a reset of the base workspace ends every readiness answer begun before it")
		Do $$$AssertEquals(..Keys(answer), "context,previousGeneration,cleanupOperation", "the answer's fields")
		Set context = answer.context, op = answer.cleanupOperation, next = g + 1
		Do $$$AssertEquals(context.generation_" "_context.revision_" "_context.planRevision_" "_context.planId, next_" 0 1 pl-"_next_"-1", "the new generation, revision 0, plan revision 1")
		Do $$$AssertEquals(answer.previousGeneration, g, "the generation it ended")
		Do $$$AssertTrue($Match(op.operationId, "op-"_next_"-[0-9]+"), "the clean-up operation is of the new generation: "_op.operationId)
		Do $$$AssertEquals(op.kind_" "_op.state_" "_op.subject.type_" "_op.subject.id, "reset running workspace base", "a running reset about the workspace")
		Do $$$AssertEquals(op.%GetTypeOf("step")_" "_op.%GetTypeOf("deadlineAt")_" "_op.%GetTypeOf("result")_" "_op.%GetTypeOf("error")_" "_op.pollAfterSeconds, "null null null null 1", "no step, no deadline, no result, no error, a poll in one second")
		Do $$$AssertEquals(op.correlationId, $Get(got("X-CORRELATION-ID")), "the reset's correlation id")
		Do $$$AssertEquals(..Generation(), next, "the workspace is in its next generation")

		Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen("base")
		Set after = ##class(%DynamicArray).%FromJSON(row.resetTimes), was = ##class(%DynamicArray).%FromJSON($Select(times '= "": times, 1: "[]"))
		Do $$$AssertEquals(row.resetsTotal_" "_row.issuesRaised_" "_row.analysesRun, (resets + 1)_" 0 0", "the reset is counted and the generation's counters start again")
		// The list keeps the last 20 and, beyond them, every instant of the hour before the newest, however many: on one
		// start the tests may reset more than 20 times within the hour.
		Set newest = after.%Get(0), h = $ZDateTimeH($Translate($Extract(newest, 1, 19), "T", " "), 3, 1), t = (+h * 86400) + ($Piece(h, ",", 2) \ 1) - 3600
		Set since = $Translate($ZDateTime((t \ 86400)_","_(t # 86400), 3, 1), " ", "T")_"Z", keep = 1
		For i = 0:1:(was.%Size() - 1) { If (i < 19) || (was.%Get(i) ] since) Set keep = keep + 1 }
		Do $$$AssertEquals(after.%Size(), keep, "its instant is added to resetTimes, which keeps the last 20 and beyond them every instant of the last hour")
		Do $$$AssertTrue($Match(after.%Get(0), "\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z") && (after.%Get(0) ] $Select(was.%Size(): was.%Get(0), 1: "")), "newest first: "_after.%Get(0))
		Kill row

		// Every undo the reset wrote names the generation of its object, the old one or an earlier one; the new plan's own
		// hand-offs name the new generation.
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT kind, objectId, payload, correlationId FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND generation = ? AND targetGeneration <= ?", next, g)
		Kill made
		Set rows = 0
		While rs.%Next() {
			Set kind = rs.%Get("kind"), made(kind) = $Get(made(kind)) + 1, made(kind, rs.%Get("objectId")) = rs.%Get("payload"), rows = rows + 1
			Do $$$AssertEquals(rs.%Get("correlationId"), op.correlationId, kind_" "_rs.%Get("objectId")_" carries the reset's correlation id")
		}
		Set madeList = ..Listed(.made, , .madeCount), wantList = ..Listed(.want, , .total)
		Do $$$AssertEquals(madeList, wantList, "exactly the undo hand-offs wanted: the packing task's withdrawal, each reserved product lot, each open decision issue, each part whose episode wanted a decision and the humidity flag while its alert was wanted"_$Select(madeList = wantList: "", 1: "; written ("_madeCount_"): "_madeList_"; wanted, listed before the reset ("_total_"): "_wantList))
		Do $$$AssertEquals(rows, madeCount, "each object's undo written once")
		If $Data(want("packing_task_cancel")) Do $$$AssertEquals($Get(made("packing_task_cancel", taskId)), "{}", "the packing task "_taskId_" is withdrawn")
		Set id = "" For { Set id = $Order(made("decision_task_cancel", id), 1, payload) Quit:id=""  Do $$$AssertEquals(payload, "{""note"":""Contrast: reset""}", id_" with the note Contrast: reset") }
		If humidity Do $$$AssertEquals($Get(made("humidity_flag_sync", location)), "{}", "the humidity flag of "_location_" is synced")
		Do $$$AssertEquals(..OpenHandoffs(g), 0, "no hand-off of the old generation is left to run")

		Set audit = ..Column("SELECT detail FROM Contrast_Data.AuditEvent WHERE workspaceId = 'base' AND generation = ? AND type = 'workspace_reset'", next)
		Set detail = ..Parse(audit)
		If $$$AssertTrue($IsObject(detail), "the audit row workspace_reset is in the new generation") {
			// On a failure, both sides: the row's values, the test's count of wanted hand-offs, and every hand-off the
			// reset wrote, by the generation of its object.
			Set written = "", rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT targetGeneration, kind, COUNT(*) AS c FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND generation = ? AND correlationId = ? GROUP BY targetGeneration, kind ORDER BY targetGeneration, kind", next, op.correlationId)
			While rs.%Next() { Set written = written_$Select(written = "": "", 1: ", ")_rs.%Get("kind")_" of generation "_rs.%Get("targetGeneration")_" "_rs.%Get("c") }
			Set expected = g_" "_total_" "_op.operationId, found = detail.previousGeneration_" "_detail.undoHandoffs_" "_detail.cleanupOperationId
			Do $$$AssertEquals(found, expected, "naming the old generation, the undo hand-offs written and the clean-up"_$Select(found = expected: "", 1: ": the audit row says previousGeneration "_detail.previousGeneration_", undoHandoffs "_detail.undoHandoffs_", cleanupOperationId "_detail.cleanupOperationId_"; the test wanted "_total_" hand-offs, listed before the reset (generation "_g_"'s objects and earlier ones never undone), and "_op.operationId_"; the reset wrote "_$Select(written = "": "none", 1: written)))
		}
		Do $$$AssertEquals(..Column("SELECT COUNT(*) FROM Contrast_Data.ShortageState WHERE workspaceId = 'base' AND generation = ? AND isCurrent = 1", g), 0, "the old shortage figures are no longer current")
		Do $$$AssertTrue(..Column("SELECT COUNT(*) FROM Contrast_Data.ShortageState WHERE workspaceId = 'base' AND generation = ? AND isCurrent = 1", next) > 0, "the new plan's are")
		Do $$$AssertEquals(..Column("SELECT cause FROM Contrast_Data.PlanRun WHERE workspaceId = 'base' AND id = ?", "pl-"_next_"-1"), "reset", "the new plan's cause is reset")
		Do $$$AssertEquals($Data(^Contrast.Effect("base", g)), 0, "the old generation's effects are gone")

		If ..Expect("GET", "/operations/"_op.operationId, , , 200, .read) {
			Do $$$AssertEquals(read.operation.state_" "_read.operation.kind, "running reset", "the clean-up reads running by its route")
		}
		Do $$$AssertEquals(..EndOnce("base", next), "ok", "an end asked while the undo hand-offs are queued")
		Do $$$AssertEquals(..OperationState("base", op.operationId), "running ", "leaves it running")

		Kill extra
		Set extra("X-Contrast-Generation") = g
		Set status = ##class(Contrast.Test.Release).Http("POST", "/releases/"_releaseId_"/cancel", {"reason": "Wrong orders chosen"}, ##class(Contrast.Test.Release).NewKey(), .extra, .refusal)
		Do $$$AssertEquals(status_" "_$Select($IsObject(refusal): refusal.code_" "_refusal.details.currentGeneration, 1: ""), "409 generation_ended "_next, "a cancel of "_releaseId_" sent with generation "_g_" has ended")
		If ..Expect("GET", "/board", , , 200, .board) {
			Do $$$AssertEquals(board.context.generation_" "_board.context.planId, next_" pl-"_next_"-1", "the board is read in the new generation")
		}
	} Catch ex {
		Do $$$AssertFailure("TestReset raised "_ex.DisplayString())
	}
	Do ##class(Contrast.Test.Release).ReleaseWorker(held)
}

/// The second-level nodes of <var>set</var> (<code>set(kind, id)</code>), as one line of <code>kind id</code> entries
/// in collation order, joined by "; ". With <var>only</var>, the number of entries of that kind instead.
/// <var>count</var> is the number of entries listed.
ClassMethod Listed(ByRef set, only As %String = "", Output count As %Integer) As %String
{
	Set out = "", count = 0, kind = ""
	If only '= "" {
		Set id = "" For { Set id = $Order(set(only, id)) Quit:id=""  Set count = count + 1 }
		Quit count
	}
	For {
		Set kind = $Order(set(kind))
		Quit:kind=""
		Set id = ""
		For {
			Set id = $Order(set(kind, id))
			Quit:id=""
			Set count = count + 1, out = out_$Select(out = "": "", 1: "; ")_kind_" "_id
		}
	}
	Quit out
}

/// The hand-offs of the base workspace's generation <var>generation</var> still queued or running.
ClassMethod OpenHandoffs(generation As %Integer) As %Integer
{
	Quit +..Column("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND generation = ? AND state IN ('queued', 'running')", generation)
}

/// A reset whose answer was lost, sent again, by HTTP on the base workspace. The same key, no body and the generation
/// it ended replay its stored <code>200</code>, marked replayed, byte for byte, and change nothing: the generation,
/// the count of resets and their instants stay as after the first; so does the same request carrying the new
/// generation. The same key with another request is refused: with the old generation as ended (no replay and no
/// conflict), with the new one as a conflict. A new key with the old generation is refused as ended. A key of the new
/// generation whose success is stored (an approval) answers a request of the old generation as ended, not with its
/// <code>201</code> and not as a conflict.
/// <p>It moves the base workspace to its next generation for good: it needs an F1 of its own, or runs after every test
/// that reads F1's first generation.</p>
Method TestResetReplay()
{
	Set g = ..Generation(), next = g + 1, key = ##class(Contrast.Test.Release).NewKey()
	Try {
		Do ##class(Contrast.Test.Release).Ready("data,python,plan", 30)
		Set old = {"X-Contrast-Request": "1", "Idempotency-Key": (key), "X-Contrast-Generation": (g)}
		Set sc = ..Call("POST", "/workspace/reset", , old, , .status, .got, .first)
		If '$$$AssertEquals(status, 200, "the first reset: "_$Extract(first, 1, 200)) Quit
		Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen("base"), state = row.generation_" "_row.resetsTotal_" "_row.resetTimes
		Kill row
		Do $$$AssertEquals(..Generation(), next, "the first reset moved the generation")

		Set sc = ..Call("POST", "/workspace/reset", , old, , .status, .again, .text)
		Do $$$AssertEquals(status_" "_$Get(again("IDEMPOTENCY-REPLAYED")), "200 true", "sent again with generation "_g_": the stored 200, marked replayed")
		Do $$$AssertEquals(text, first, "byte for byte")
		Set replayed = ..Parse(text)
		Do $$$AssertEquals($Select($IsObject(replayed): replayed.cleanupOperation.correlationId, 1: ""), $Get(got("X-CORRELATION-ID")), "its clean-up names the first request's correlation id")
		Set current = {"X-Contrast-Request": "1", "Idempotency-Key": (key), "X-Contrast-Generation": (next)}
		Set sc = ..Call("POST", "/workspace/reset", , current, , .status, .again, .text)
		Do $$$AssertEquals(status_" "_$Get(again("IDEMPOTENCY-REPLAYED"))_" "_(text = first), "200 true 1", "sent with generation "_next_": the same replay")
		Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen("base")
		Do $$$AssertEquals(row.generation_" "_row.resetsTotal_" "_row.resetTimes, state, "no second reset: the generation, the count and the instants are as after the first")
		Kill row

		If ..Expect("POST", "/workspace/reset", old, "{}", 409, .answer) {
			Do $$$AssertEquals(answer.code_" "_answer.details.currentGeneration, "generation_ended "_next, "the key with another request and generation "_g_": ended, not a conflict")
		}
		Do ..Refused("POST", "/workspace/reset", current, "{}", 409, "idempotency_conflict")
		If ..Expect("POST", "/workspace/reset", {"X-Contrast-Request": "1", "Idempotency-Key": (##class(Contrast.Test.Release).NewKey()), "X-Contrast-Generation": (g)}, , 409, .answer) {
			Do $$$AssertEquals(answer.code_" "_answer.details.currentGeneration, "generation_ended "_next, "a new key with generation "_g_": ended")
		}

		// The readiness answer is read again for the new generation's plan before a release is previewed in it.
		Do $$$AssertTrue(##class(Contrast.Test.Release).Ready("data,python,plan", 30, .failing), "the readiness checks pass in generation "_next_$Select(failing '= "": ", not: "_failing, 1: ""))
		Set ids = ##class(Contrast.Test.Release).ReadyOrders(1)
		Set status = ##class(Contrast.Test.Release).Http("POST", "/releases/preview", {"orderIds": (ids)}, "", , .preview, , .text)
		If '$$$AssertEquals(status, 200, "a preview in generation "_next_": "_$Extract(text, 1, 200)) Quit
		Set approve = ##class(Contrast.Test.Release).NewKey(), body = {"previewToken": (preview.previewToken)}
		Set status = ##class(Contrast.Test.Release).Http("POST", "/releases", body, approve, , .approval)
		If '$$$AssertEquals(status, 201, "an approval in generation "_next_" is stored for its key") Quit
		Do $$$AssertTrue(##class(Contrast.Data.RequestKey).KeyIdxExists("base", next, approve), "its row is stored")
		Set sc = ..Call("POST", "/releases", , {"X-Contrast-Request": "1", "Idempotency-Key": (approve), "X-Contrast-Generation": (g)}, body, .status, .again, .text)
		Set answer = ..Parse(text)
		Do $$$AssertEquals(status_" "_$Select($IsObject(answer): answer.code, 1: "")_" "_$Get(again("IDEMPOTENCY-REPLAYED")), "409 generation_ended ", "that key with generation "_g_": ended, neither its 201 nor a conflict")
	} Catch ex {
		Do $$$AssertFailure("TestResetReplay raised "_ex.DisplayString())
	}
}

/// The limits, one at a time, on a visitor's workspace made by <method>Contrast.Workspace:Create</method>, each with
/// its setting lowered for the test. On a demo start: a limit with a counter of its own takes one (the count moves by
/// one) until the limit, then answers <code>quota_exceeded</code> with <code>details.limit</code> and
/// <code>details.value</code> and the count stays; a limit counted by the caller's own write only checks and writes
/// nothing; <code>resets</code> counts the last 60 minutes only; <code>open_issues</code> counts the visitors' decision
/// issues in an open state and not simulated; the base workspace is not limited; a name outside the list, and a call
/// outside the workspace's lock, are server errors. On a local install: nothing is limited or counted, even at 0,
/// but a visitor's workspace's events, which apply in both modes; the base workspace's events never.
Method TestQuota()
{
	Set saved = ##class(Contrast.Test.API).SaveSettings(..#QUOTASETTINGS), ws = "", date = ..#QUOTADATE
	Set before = $ListBuild(..DayIssues(date), $Get(^Contrast.Count("tasks", date)))
	Kill ^Contrast.Count("issues", date), ^Contrast.Count("tasks", date)
	Try {
		Set ws = ..Visitor("q")
		If '$$$AssertTrue(ws '= "", "a visitor's workspace is created") Quit
		Set w = {"workspaceId": (ws), "kind": "visitor"}
		If ##class(Contrast.Setup).Setting("CONTRAST_DEMO") '= "1" {
			For limit = "issues", "open_issues", "daily_issues", "analyses", "releases", "daily_tasks", "resets" {
				Do ..Limit(limit, 0)
				Do $$$AssertStatusOK(..Take(w, limit, date), "on a local install "_limit_" is not limited, even at 0")
			}
			Do $$$AssertEquals(..Counts(ws, date), "0 0 0 0", "nothing counted on a local install")
			Do ..Limit("events", 0)
			Do ..AssertQuota(..Take(w, "events", date), "events", 0, "a visitor's workspace's events, on a local install too")
			Do $$$AssertStatusOK(..Take({"workspaceId": "base", "kind": "base"}, "events", date), "the base workspace's events are never limited")
			Quit
		}

		// A limit with a counter of its own: taken one by one, then refused, the count kept.
		For limit = "issues", "analyses", "daily_issues", "daily_tasks" {
			Do ..Limit(limit, 2)
			Do $$$AssertStatusOK(..Take(w, limit, date), limit_": the first take")
			Do $$$AssertStatusOK(..Take(w, limit, date), limit_": the second take")
			Do ..AssertQuota(..Take(w, limit, date), limit, 2, limit_": the third, at the limit")
		}
		Do $$$AssertEquals(..Counts(ws, date), "2 2 2 2", "each counter at its limit, the refusals not counted")

		// Counted by the caller's own write: checked, nothing written.
		Do ..Limit("events", 1)
		Do $$$AssertStatusOK(..Take(w, "events", date), "events: revision 0 of 1")
		Do $$$AssertEquals(..Column("SELECT revision FROM Contrast_Data.Workspace WHERE id = ?", ws), 0, "events: the quota moves no revision")
		Do ##class(Contrast.Test.API).SetRevision(ws, 1)
		Do ..AssertQuota(..Take(w, "events", date), "events", 1, "events: revision 1 of 1")
		Do ..Limit("releases", 0)
		Do ..AssertQuota(..Take(w, "releases", date), "releases", 0, "releases: none of 0")
		Do ..Limit("releases", 1)
		Do $$$AssertStatusOK(..Take(w, "releases", date), "releases: none of 1")
		Do $$$AssertEquals(##class(Contrast.Test.API).Count("Release", ws), 0, "releases: the quota writes no release")
		Set ts = $ZTimeStamp, t = (+ts * 86400) + ($Piece(ts, ",", 2) \ 1)
		Set times = [(..Instant(t - 600)), (..Instant(t - 7200))]
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Workspace SET resetTimes = ? WHERE id = ?", times.%ToJSON(), ws)
		Do ..Limit("resets", 2)
		Do $$$AssertStatusOK(..Take(w, "resets", date), "resets: one in the last hour of 2 (the one two hours ago not counted)")
		Do ..Limit("resets", 1)
		Do ..AssertQuota(..Take(w, "resets", date), "resets", 1, "resets: one in the last hour of 1")
		Do $$$AssertEquals(..Column("SELECT resetTimes FROM Contrast_Data.Workspace WHERE id = ?", ws), times.%ToJSON(), "resets: the quota writes no instant")

		// Open issues: the visitors' decision issues in an open state, not simulated.
		Set open = ..OpenIssues()
		Do ..Limit("open_issues", open + 1)
		Do $$$AssertStatusOK(..Take(w, "open_issues", date), "open_issues: "_open_" open of "_(open + 1))
		Do ..Issue(ws, 1, 1, "raising", "shortage", "")
		Do $$$AssertEquals(..OpenIssues(), open + 1, "open_issues: a raising row counts")
		Do ..AssertQuota(..Take(w, "open_issues", date), "open_issues", open + 1, "open_issues: "_(open + 1)_" open of "_(open + 1))
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET simulated = 1 WHERE workspaceId = ?", ws)
		Do $$$AssertStatusOK(..Take(w, "open_issues", date), "open_issues: a simulated row is not counted")
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET simulated = 0, state = 'decided' WHERE workspaceId = ?", ws)
		Do $$$AssertStatusOK(..Take(w, "open_issues", date), "open_issues: a decided row is not counted")

		// The base workspace, a name outside the list, and a call outside the lock.
		Set base = ..Column("SELECT issuesRaised FROM Contrast_Data.Workspace WHERE id = ?", "base")
		Do ..Limit("issues", 0)
		Do $$$AssertStatusOK(..Take({"workspaceId": "base", "kind": "base"}, "issues", date), "the base workspace is not limited on the demo")
		Do $$$AssertEquals(..Column("SELECT issuesRaised FROM Contrast_Data.Workspace WHERE id = ?", "base"), base, "nothing taken from the base workspace")
		If ..AssertRefusal(..Take(w, "visitors", date), "server_error", "a limit Quota does not take", , .message) {
			Do $$$AssertEquals(message, "no such limit: visitors", "the message names it")
		}
		Do ..AssertRefusal(##class(Contrast.Workspace).Quota(w, "issues", date), "server_error", "a quota outside the lock and a transaction")
		Do ..AssertRefusal(##class(Contrast.Workspace).QuotaLocks(w, "issues,daily_task", date), "server_error", "a list with a name outside it")
	} Catch ex {
		Do $$$AssertFailure("TestQuota raised "_ex.DisplayString())
	}
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	If ws '= "" Do ..Forget(ws)
	Do ..PutCount("issues", date, $List(before, 1)), ..PutCount("tasks", date, $List(before, 2))
}

/// Two requests at a limit at once, the first committing: two processes from two visitors' workspaces, each in its own
/// transaction calling <method>Contrast.Workspace:QuotaLocks</method> and <method>Contrast.Workspace:Quota</method> as a
/// route does, the first held after its take and before its commit. While it is held the second is answered at once,
/// without waiting for the first's transaction: <code>quota_exceeded</code> with <code>details.limit</code> and
/// <code>details.value</code>, since the first's take counts from the moment it is made. Once the first commits the
/// count is the limit, taken once. Once on a counter (<code>daily_issues</code>, one
/// below its limit) and twice on a limit counted by rows (<code>open_issues</code>, the first's take a decision issue
/// in an open state): once held after its row is written, and once held after its take and before its row, as the
/// analyse route is while it builds its bundle. It needs a demo start: on a local install the limits do not apply.
Method TestQuotaAtOnce()
{
	Do ..Barriers("commit")
}

/// Two requests at a limit at once, the first rolling back: as <method>TestQuotaAtOnce</method>, but the first rolls
/// back after its take. The rollback gives the first's count back and no other: the count is the start again, a
/// third request then passes, and the durable count is exactly the third's take, one above the start. It needs a
/// demo start.
Method TestQuotaRollback()
{
	Do ..Barriers("rollback")
}

/// A count across midnight: one transaction reads its UTC date once and charges every daily limit it takes to that
/// date, whatever the clock says, and the next date's count starts from 0. Two dates far from today stand for the
/// two sides of a midnight. It needs a demo start.
Method TestQuotaMidnight()
{
	If ##class(Contrast.Setup).Setting("CONTRAST_DEMO") '= "1" {
		Do $$$AssertSkipped("this start is not a demo start: the daily limits apply in demo mode only")
		Quit
	}
	Set saved = ##class(Contrast.Test.API).SaveSettings(..#QUOTASETTINGS), ws = "", first = ..#QUOTADATE, next = ..#QUOTANEXT
	Set before = ""
	For date = first, next { For name = "issues", "tasks" { Set before = before_$ListBuild($Select(name = "issues": ..DayIssues(date), 1: $Get(^Contrast.Count(name, date)))) Kill ^Contrast.Count(name, date) } }
	Try {
		Set ws = ..Visitor("m")
		If '$$$AssertTrue(ws '= "", "a visitor's workspace is created") Quit
		Set w = {"workspaceId": (ws), "kind": "visitor"}
		Do ..Limit("daily_issues", 1), ..Limit("daily_tasks", 1)
		Do $$$AssertStatusOK(..Take(w, "daily_issues,daily_tasks", first), "one transaction takes both daily limits on the date it read")
		Do $$$AssertEquals(##class(Contrast.Workspace).DailyIssues(first)_" "_+$Get(^Contrast.Count("tasks", first)), "1 1", "both charged to the date read")
		Do $$$AssertEquals($Data(^Contrast.Count("issues", next))_" "_$Data(^Contrast.Count("tasks", next)), "0 0", "nothing charged to the next date")
		Do ..AssertQuota(..Take(w, "daily_issues", first), "daily_issues", 1, "the date read is at its limit")
		Do $$$AssertStatusOK(..Take(w, "daily_issues,daily_tasks", next), "the next date starts from 0")
		Do $$$AssertEquals(##class(Contrast.Workspace).DailyIssues(next)_" "_+$Get(^Contrast.Count("tasks", next)), "1 1", "the next date counts from 0")
		Do $$$AssertEquals(##class(Contrast.Workspace).DailyIssues(first)_" "_+$Get(^Contrast.Count("tasks", first)), "1 1", "the date before is unchanged")
	} Catch ex {
		Do $$$AssertFailure("TestQuotaMidnight raised "_ex.DisplayString())
	}
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	If ws '= "" Do ..Forget(ws)
	Set i = 0
	For date = first, next { For name = "issues", "tasks" { Set i = i + 1 Do ..PutCount(name, date, $List(before, i)) } }
}

/// Which counter's lock lasts how long. <method>Contrast.Workspace:QuotaLocks</method> holds the lock of
/// <code>daily_tasks</code> to the end of the caller's transaction and takes no other: while a transaction that asked
/// it for <code>daily_tasks,daily_issues,open_issues</code> runs, another process can take the counters of
/// <code>open_issues</code> and <code>daily_issues</code> and not that of <code>daily_tasks</code>, and after its
/// rollback all three. <method>Contrast.Workspace:Quota</method> locks <code>open_issues</code> and
/// <code>daily_issues</code> for the counting only: while a transaction that took one of each is still open, another
/// process can take both counters' locks, and the day's count already holds the take. With the daily issues' counter
/// held by another process and a lock wait of one second, a take of <code>daily_issues</code> answers
/// <code>workspace_busy</code> and takes nothing, while <method>Contrast.Workspace:QuotaLocks</method> of the three
/// passes, since it never asks for that counter. It needs a demo start.
Method TestQuotaLocks()
{
	If ##class(Contrast.Setup).Setting("CONTRAST_DEMO") '= "1" {
		Do $$$AssertSkipped("this start is not a demo start: the shared counters' limits apply in demo mode only")
		Quit
	}
	Set saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_LOCK_WAIT_SECONDS,"_..#QUOTASETTINGS), ws = "", date = ..#QUOTADATE
	Set node = $Name(^IRIS.Temp.ContrastWorkspaceTest("locks")), before = ..DayIssues(date), locked = 0
	Kill @node, ^Contrast.Count("issues", date)
	Try {
		Set ws = ..Visitor("k")
		If '$$$AssertTrue(ws '= "", "a visitor's workspace is created") Quit
		Set w = {"workspaceId": (ws), "kind": "visitor"}
		TStart
		Do $$$AssertStatusOK(##class(Contrast.Workspace).QuotaLocks(w, "daily_tasks,daily_issues,open_issues", date), "the locks of the three limits are asked for")
		Do $$$AssertEquals(..Counters(date, "held"), "1 1 0", "while the transaction runs another process takes open_issues and daily_issues, and not daily_tasks")
		While $TLevel > 0 { TRollback 1 }
		Do $$$AssertEquals(..Counters(date, "after"), "1 1 1", "after the rollback another process takes all three")

		Do ..Limit("open_issues", ..OpenIssues() + 5), ..Limit("daily_issues", 5)
		Set locked = ##class(Contrast.Workspace).Lock(ws)
		If '$$$AssertTrue(locked, "the workspace's lock is granted") Quit
		TStart
		Do $$$AssertStatusOK(##class(Contrast.Workspace).Quota(w, "open_issues", date), "open_issues is taken")
		Do $$$AssertStatusOK(##class(Contrast.Workspace).Quota(w, "daily_issues", date), "daily_issues is taken")
		Do $$$AssertEquals(..Counters(date, "taken"), "1 1 1", "while the transaction that took both is still open another process takes both counters' locks")
		Do $$$AssertEquals(##class(Contrast.Workspace).DailyIssues(date), 1, "and the day's count holds the take already")
		While $TLevel > 0 { TRollback 1 }
		Do $$$AssertEquals(##class(Contrast.Workspace).DailyIssues(date), 0, "the rollback gives the take back")

		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_LOCK_WAIT_SECONDS", 1)
		Job ##class(Contrast.Test.Workspace).HoldCounter(date)
		For i = 1:1:200 { Quit:$Data(@node@("holding"))  Hang 0.05 }
		If '$$$AssertTrue($Data(@node@("holding")), "another process holds the daily issues' counter") Quit
		TStart
		Do $$$AssertStatusOK(##class(Contrast.Workspace).QuotaLocks(w, "daily_tasks,daily_issues,open_issues", date), "the locks of the three limits are asked for while the daily issues' counter is held elsewhere: it is never asked for")
		Do ..AssertRefusal(##class(Contrast.Workspace).Quota(w, "daily_issues", date), "workspace_busy", "a take of daily_issues while its counter is held elsewhere")
		Do $$$AssertEquals(##class(Contrast.Workspace).DailyIssues(date), 0, "and nothing is taken")
	} Catch ex {
		Do $$$AssertFailure("TestQuotaLocks raised "_ex.DisplayString())
	}
	While $TLevel > 0 { TRollback 1 }
	If locked Do ##class(Contrast.Workspace).Unlock(ws)
	Set @node@("end") = 1
	For i = 1:1:200 { Quit:'$Data(@node@("holding"))  Hang 0.05 }
	Kill @node
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	If ws '= "" Do ..Forget(ws)
	Do ..PutCount("issues", date, before)
}

/// From another process, whether each of the counters <code>open_issues</code>, the daily issues of <var>date</var>
/// and the daily tasks of <var>date</var> can be locked at once: "1" or "0" each, space separated, in that order.
ClassMethod Counters(date As %String, tag As %String) As %String
{
	Set node = $Name(^IRIS.Temp.ContrastWorkspaceTest("locks", "try", tag))
	Kill @node
	Job ##class(Contrast.Test.Workspace).TryCounters(date, tag)
	For i = 1:1:200 { Quit:$Data(@node)  Hang 0.05 }
	Quit $Get(@node, "no answer")
}

/// In its own process, for <method>Counters</method>: tries each counter's lock with no wait, lets go what it took, and
/// records the outcomes.
ClassMethod TryCounters(date As %String, tag As %String)
{
	Lock +^Contrast.Count("open_issues"):0
	Set one = $Test
	If one Lock -^Contrast.Count("open_issues")
	Lock +^Contrast.Count("issues", date):0
	Set two = $Test
	If two Lock -^Contrast.Count("issues", date)
	Lock +^Contrast.Count("tasks", date):0
	Set three = $Test
	If three Lock -^Contrast.Count("tasks", date)
	Set ^IRIS.Temp.ContrastWorkspaceTest("locks", "try", tag) = one_" "_two_" "_three
}

/// In its own process, for <method>TestQuotaLocks</method>: holds the daily issues' counter of <var>date</var> until
/// told to let go, at most 30 seconds.
ClassMethod HoldCounter(date As %String)
{
	Lock +^Contrast.Count("issues", date):10
	If '$Test Quit
	Set ^IRIS.Temp.ContrastWorkspaceTest("locks", "holding") = 1
	For i = 1:1:600 { Quit:$Data(^IRIS.Temp.ContrastWorkspaceTest("locks", "end"))  Hang 0.05 }
	Lock -^Contrast.Count("issues", date)
	Kill ^IRIS.Temp.ContrastWorkspaceTest("locks", "holding")
}

/// A visitor admitted by <method>Contrast.Workspace:IssueVisitor</method>, then each admission check refusing in turn
/// when it alone has no room, each with its limit lowered to the count as it stands. Admitted: a visitor id of 16
/// lower-case hex characters, a token of 43 base64url characters stored only as its SHA-256, an active row whose
/// address is kept only as a hash, its <code>friday</code> workspace made with the plan id answered. Refused, with
/// <code>quota_exceeded</code>, its limit and value, and no row written: <code>visitors</code>; <code>new_visitors</code>
/// from the same address, while another address still passes it, with the sentence that names the address;
/// <code>new_visitors</code> from every address, with the demo's own sentence that does not; <code>storage</code>, with
/// a sentence that promises no time. With no address: <code>new_visitors</code> with the sentence that says why. Every
/// visitor it admits is removed after.
Method TestVisitorIssue()
{
	Set names = ..#QUOTASETTINGS_",CONTRAST_MAX_VISITORS,CONTRAST_NEW_VISITORS_PER_ADDRESS_HOUR,CONTRAST_NEW_VISITORS_PER_HOUR,CONTRAST_DB_LIMIT_MB"
	Set saved = ##class(Contrast.Test.API).SaveSettings(names), made = "", one = "198.51.100.71", two = "198.51.100.72"
	Try {
		Set sc = ##class(Contrast.Workspace).IssueVisitor(one, "c-quota-test-0000000000007", .visitorId, .token, .planId)
		If '$$$AssertStatusOK(sc, "a visitor admitted") Quit
		Set made = made_$ListBuild(visitorId)
		Do $$$AssertTrue($Match(visitorId, "[0-9a-f]{16}"), "the visitor id: 16 lower-case hex characters")
		Do $$$AssertTrue($Match(token, "[A-Za-z0-9_-]{43}"), "the token: 43 base64url characters")
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT tokenHash, state, sourceHash, expiresAt FROM Contrast_Data.Visitor WHERE visitorId = ?", visitorId)
		If $$$AssertTrue(rs.%Next(), "its row") {
			Set hash = $ZConvert(##class(%xsd.hexBinary).LogicalToXSD($System.Encryption.SHAHash(256, token)), "L")
			Do $$$AssertEquals(rs.%GetData(1), hash, "only the token's SHA-256 is stored")
			Do $$$AssertEquals(rs.%GetData(2), "active", "active")
			Do $$$AssertTrue($Match(rs.%GetData(3), "[0-9a-f]{16}") && (rs.%GetData(3) '[ one), "the address kept only as a hash")
			Do $$$AssertTrue(rs.%GetData(4) ]] $ZDateTime($ZTimeStamp, 3, 1, 0), "it expires later")
		}
		Set ws = "v-"_visitorId_"-friday"
		Do $$$AssertEquals(..Column("SELECT kind||' '||scenario||' '||visitorId||' '||currentPlanId FROM Contrast_Data.Workspace WHERE id = ?", ws), "visitor friday "_visitorId_" "_planId, "its friday workspace, with the plan id answered")
		Do $$$AssertEquals(..Column("SELECT COUNT(*) FROM Contrast_Data.Visitor WHERE tokenHash = ? OR sourceHash = ?", token, one), 0, "neither the token nor the address is stored as it is")

		Set before = ##class(Contrast.Test.API).Count("Visitor")
		Set active = +..Column("SELECT COUNT(*) FROM Contrast_Data.Visitor WHERE state = 'active'")
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_MAX_VISITORS", active)
		Do ..AssertQuota(##class(Contrast.Workspace).IssueVisitor(two, "c-quota-test-0000000000007", .id), "visitors", active, "the active visitors at their limit")
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_MAX_VISITORS", active + 10)
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_NEW_VISITORS_PER_ADDRESS_HOUR", 1)
		Set sc = ##class(Contrast.Workspace).IssueVisitor(one, "c-quota-test-0000000000007", .id)
		Do ..AssertQuota(sc, "new_visitors", 1, "a second new visitor from the same address within the hour")
		Do $$$AssertEquals(..Said(sc), ##class(Contrast.API.Errors).QuotaSentence({"limit": "new_visitors"}), "the visitor reads that their address is the cause")
		Set ts = $ZTimeStamp, t = (+ts * 86400) + ($Piece(ts, ",", 2) \ 1) - 3600
		Set hour = +..Column("SELECT COUNT(*) FROM Contrast_Data.Visitor WHERE createdAt > ?", $ZDateTime((t \ 86400)_","_(t # 86400), 3, 1, 0))
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_NEW_VISITORS_PER_HOUR", hour)
		Set sc = ##class(Contrast.Workspace).IssueVisitor(two, "c-quota-test-0000000000007", .id)
		Do ..AssertQuota(sc, "new_visitors", hour, "another address passes its own, but every address together is at the limit")
		Do $$$AssertEquals(..Said(sc), ##class(Contrast.Workspace).#MANYVISITORS, "the visitor reads that the whole demo is at its limit")
		Do $$$AssertTrue(..Said(sc) '[ "address", "the demo-wide refusal does not blame the visitor's address")
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_NEW_VISITORS_PER_HOUR", hour + 10)
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_DB_LIMIT_MB", 0)
		Set sc = ##class(Contrast.Workspace).IssueVisitor(two, "c-quota-test-0000000000007", .id)
		Do ..AssertQuota(sc, "storage", 0, "the database over its limit")
		Do $$$AssertEquals(..Said(sc), ##class(Contrast.API.Errors).QuotaSentence({"limit": "storage"}), "the storage sentence")
		Do $$$AssertTrue((..Said(sc) '[ "minute") && (..Said(sc) '[ "hour"), "the storage sentence promises no time")
		If ..AssertRefusal(##class(Contrast.Workspace).IssueVisitor("", "c-quota-test-0000000000007", .id), "quota_exceeded", "no address", .details, .message) {
			Do $$$AssertEquals(details.limit, "new_visitors", "counted as a quota of new visitors")
			Do $$$AssertEquals(message, "The demo cannot tell where this request came from, so it cannot open a workspace for it.", "the sentence says why")
		}
		Do $$$AssertEquals(##class(Contrast.Test.API).Count("Visitor"), before, "no refusal wrote a visitor")
		Do ##class(Contrast.Test.API).RestoreSettings(saved)
		Set sc = ##class(Contrast.Workspace).IssueVisitor(two, "c-quota-test-0000000000007", .visitorId, .token, .planId)
		If $$$AssertStatusOK(sc, "with room again another address is admitted") Set made = made_$ListBuild(visitorId)
	} Catch ex {
		Do $$$AssertFailure("TestVisitorIssue raised "_ex.DisplayString())
	}
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	For i = 1:1:$ListLength(made) {
		Do ..Forget("v-"_$List(made, i)_"-friday")
		Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.Visitor WHERE visitorId = ?", $List(made, i))
	}
}

/// The message a client reads for the refusal <var>sc</var>, as the error's body gives it.
ClassMethod Said(sc As %Status) As %String
{
	Set code = ##class(Contrast.Engine).ErrorCode(sc, .details, .message)
	Quit ##class(Contrast.API.Errors).Body(code, details, message, "c-quota-test-0000000000007").message
}

/// <method>Contrast.Workspace:VisitorWorkspace</method> reads the visitor again before it makes the workspace, so a
/// visitor that expired, or whose time ran out, between its admission and its workspace gets none: a visitor row in
/// state <code>expired</code>, one still <code>active</code> past its <code>expiresAt</code>, and an id with no row
/// each answer <code>workspace_expired</code> with no workspace row written. The same visitor made active again, with
/// time left, gets its <code>friday</code> workspace. The rows it writes are removed after.
Method TestVisitorWorkspaceExpired()
{
	Set visitorId = "tx"_$Job, ws = "v-"_visitorId_"-friday", absent = "ty"_$Job
	Do ..Forget(ws), ..Forget("v-"_absent_"-friday")
	Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.Visitor WHERE visitorId = ? OR visitorId = ?", visitorId, absent)
	Try {
		Set ts = $ZTimeStamp, t = (+ts * 86400) + ($Piece(ts, ",", 2) \ 1)
		Set past = $ZDateTime(((t - 60) \ 86400)_","_((t - 60) # 86400), 3, 1, 0)
		Set later = $ZDateTime(((t + 3600) \ 86400)_","_((t + 3600) # 86400), 3, 1, 0)
		Set row = ##class(Contrast.Data.Visitor).%New()
		Set row.visitorId = visitorId, row.tokenHash = $Translate($Justify("", 64), " ", "0"), row.state = "expired"
		Set row.createdAt = past, row.lastSeenAt = past, row.expiresAt = later
		If '$$$AssertStatusOK(row.%Save(), "a visitor's row") Quit
		Kill row
		For case = 1, 2 {
			Set state = $Select(case = 1: "expired", 1: "active"), until = $Select(case = 1: later, 1: past)
			&sql(UPDATE Contrast_Data.Visitor SET state = :state, expiresAt = :until WHERE visitorId = :visitorId)
			Set name = "a visitor "_$Select(case = 1: "expired", 1: "active past its expiry")
			Do ..AssertRefusal(##class(Contrast.Workspace).VisitorWorkspace(visitorId, "friday", "c-quota-test-0000000000008", .made), "workspace_expired", name)
			Do $$$AssertEquals(..Column("SELECT COUNT(*) FROM Contrast_Data.Workspace WHERE id = ?", ws), 0, name_": no workspace row")
		}
		Do ..AssertRefusal(##class(Contrast.Workspace).VisitorWorkspace(absent, "friday", "c-quota-test-0000000000008", .made), "workspace_expired", "a visitor with no row")
		Do $$$AssertEquals(..Column("SELECT COUNT(*) FROM Contrast_Data.Workspace WHERE id = ?", "v-"_absent_"-friday"), 0, "a visitor with no row: no workspace row")
		&sql(UPDATE Contrast_Data.Visitor SET state = 'active', expiresAt = :later WHERE visitorId = :visitorId)
		If $$$AssertStatusOK(##class(Contrast.Workspace).VisitorWorkspace(visitorId, "friday", "c-quota-test-0000000000008", .made), "an active visitor with time left") {
			Do $$$AssertEquals(made, ws, "its workspace's id")
			Do $$$AssertEquals(..Column("SELECT kind||' '||scenario||' '||visitorId FROM Contrast_Data.Workspace WHERE id = ?", ws), "visitor friday "_visitorId, "its friday workspace is made")
		}
	} Catch ex {
		Do $$$AssertFailure("TestVisitorWorkspaceExpired raised "_ex.DisplayString())
	}
	Do ..Forget(ws), ..Forget("v-"_absent_"-friday")
	Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.Visitor WHERE visitorId = ? OR visitorId = ?", visitorId, absent)
}

/// The reset's limit, by <method>Contrast.Workspace:Reset</method> as <code>POST /workspace/reset</code> calls it, on a visitor's workspace with
/// one reset allowed in the hour. The first reset goes ahead. On a demo start the second, within the hour, answers
/// <code>quota_exceeded</code> with <code>details.limit</code> <code>resets</code> and <code>details.value</code> 1,
/// writes nothing (the generation and the reset count stay) and leaves the lock released; with room for two it goes
/// ahead. On a local install the second goes ahead: nothing is limited.
Method TestResetQuota()
{
	Set saved = ##class(Contrast.Test.API).SaveSettings(..#QUOTASETTINGS), ws = ""
	Try {
		Set ws = ..Visitor("r")
		If '$$$AssertTrue(ws '= "", "a visitor's workspace is created") Quit
		Do ..Limit("resets", 1)
		Do $$$AssertStatusOK(..ResetOnce(ws, 1), "the first reset of the hour")
		Do $$$AssertEquals(..ResetState(ws), "2 1 1", "generation 2, one reset counted, one instant")
		Set sc = ..ResetOnce(ws, 2)
		If ##class(Contrast.Setup).Setting("CONTRAST_DEMO") = "1" {
			Do ..AssertQuota(sc, "resets", 1, "a second reset within the hour, on the demo")
			Do $$$AssertEquals(..ResetState(ws), "2 1 1", "the refused reset wrote nothing")
			Do $$$AssertEquals($Get(^||Contrast.Request("locked")), "", "the lock was released")
			Do ..Limit("resets", 2)
			Do $$$AssertStatusOK(..ResetOnce(ws, 2), "with room for two the second goes ahead")
		} Else {
			Do $$$AssertStatusOK(sc, "a second reset within the hour: a local install is not limited")
		}
		Do $$$AssertEquals(..ResetState(ws), "3 2 2", "generation 3, two resets counted, two instants")
	} Catch ex {
		Do $$$AssertFailure("TestResetQuota raised "_ex.DisplayString())
	}
	Kill ^||Contrast.Request
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	If ws '= "" Do ..Forget(ws)
}

/// The retry's limits: a failed decision issue of a visitor's workspace tried again by
/// <method>Contrast.Operator:RetryUnderLock</method>, as the route and the operator's command call it, goes back into
/// an open state, so it counts among the visitors' open issues. On a demo start, with no room left the retry answers
/// <code>quota_exceeded</code> with <code>details.limit</code> <code>open_issues</code> and the value, and the row stays
/// <code>failed</code>; with room for one it goes back to <code>raising</code>. A simulated row is never counted. A
/// retry that replaces the product's issue (the issue read closed) raises a new one, so it also takes the workspace's
/// issues and the day's: with either at its limit it answers <code>quota_exceeded</code> with that limit and its
/// value, the row stays <code>failed</code> on its old issue and nothing is counted; with room in both it goes back to
/// <code>raising</code> on an issue of its own, one of each counted. A retry that raises a new issue because the
/// product answered 404 for the old one is counted the same way: refused at either limit, the row left
/// <code>failed</code> on its issue and nothing counted, and with room in both raising, one of each counted. The retry
/// of a failed analysis keeps to the open issues: with the issues and the day's at their limits it goes ahead on the
/// same issue, counting neither. On a local
/// install every retry goes ahead at 0 and nothing is counted. Each retry that goes ahead is rolled back, so nothing
/// reaches the product.
Method TestRetryQuota()
{
	Set saved = ##class(Contrast.Test.API).SaveSettings(..#QUOTASETTINGS), ws = "t-wsp-quota-"_$Job, part = "PARTQT1"
	Set today = $ZDate($ZTimeStamp, 3), day = ..DayIssues(today), uid = "CONTRAST-D-QUOTATEST"_$Job
	Set demo = (##class(Contrast.Setup).Setting("CONTRAST_DEMO") = "1")
	Try {
		Do ..Forget(ws)
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
		Do ##class(Contrast.Test.Retry).Episode("decision_required", ws, 1, part)
		Set id = ##class(Contrast.Test.Retry).Row("failed", "api", "", "", .operationId, ws, 1, part)
		If '$$$AssertTrue(id '= "", "a failed decision issue of a visitor's workspace") Quit
		Set open = ..OpenIssues()
		Do ..Limit("open_issues", open)
		If demo {
			Do ..AssertQuota(..Retry(ws, id, part, .state), "open_issues", open, "no room left among the open issues")
			Do $$$AssertEquals(state, "failed", "the refused retry left the row failed")
			Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET simulated = 1 WHERE workspaceId = ?", ws)
			Do $$$AssertStatusOK(..Retry(ws, id, part, .state), "a simulated row is not counted")
			Do $$$AssertEquals(state, "raising", "the simulated row goes back to raising")
			Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET simulated = 0 WHERE workspaceId = ?", ws)
			Do ..Limit("open_issues", open + 1)
			Do $$$AssertStatusOK(..Retry(ws, id, part, .state), "room for one")
			Do $$$AssertEquals(state, "raising", "the row goes back to raising")
		} Else {
			Do ..Limit("open_issues", 0)
			Do $$$AssertStatusOK(..Retry(ws, id, part, .state), "a local install is not limited, even at 0")
			Do $$$AssertEquals(state, "raising", "the row goes back to raising")
		}
		Do $$$AssertEquals(##class(Contrast.Test.Retry).Col(id, "state", ws), "failed", "each retry was rolled back")

		// A failed row on a product issue that reads closed: its retry replaces the issue with a new one.
		Do ..Forget(ws)
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
		Do ##class(Contrast.Test.Retry).Episode("decision_required", ws, 1, part)
		Set id = ##class(Contrast.Test.Retry).Row("failed", "api", uid, "", .operationId, ws, 1, part)
		If '$$$AssertTrue(id '= "", "a failed decision issue of a visitor's workspace on a product issue") Quit
		Set replace = {"checked": 1, "uid": (uid), "code": 200, "status": "closed", "analysis": "", "running": 0, "taskId": ""}
		Do ..Limit("open_issues", ..OpenIssues() + 10)
		Do ..PutCount("issues", today, 5)
		If demo {
			Do ..Limit("issues", 0), ..Limit("daily_issues", 10)
			Do ..AssertQuota(..RetryWith(ws, id, part, replace, .inside), "issues", 0, "a replace with the workspace's issues at their limit")
			Do $$$AssertEquals($Piece(inside, " ", 1, 2), "failed "_uid, "the refused replace did not reopen the row")
			Do $$$AssertEquals(..RetryCounts(ws, id), "failed "_uid_" 0 5", "rolled back as its route does, it left the row failed on its issue and counted nothing")
			Do ..Limit("issues", 6), ..Limit("daily_issues", 5)
			Do ..AssertQuota(..RetryWith(ws, id, part, replace, .inside), "daily_issues", 5, "a replace with the day's issues at their limit")
			Do $$$AssertEquals($Piece(inside, " ", 1, 2), "failed "_uid, "the refused replace did not reopen the row")
			Do $$$AssertEquals(..RetryCounts(ws, id), "failed "_uid_" 0 5", "rolled back as its route does, it left the row failed on its issue and counted nothing")
			Do ..Limit("daily_issues", 6)
			Do $$$AssertStatusOK(..RetryWith(ws, id, part, replace, .inside), "a replace with room in both")
			Do $$$AssertEquals($Piece(inside, " ", 1)_" "_$Piece(inside, " ", 3, 4), "raising 1 6", "the row raising, one issue of the workspace and one of the day counted")
		} Else {
			Do ..Limit("issues", 0), ..Limit("daily_issues", 0)
			Do $$$AssertStatusOK(..RetryWith(ws, id, part, replace, .inside), "a replace on a local install is not limited, even at 0")
			Do $$$AssertEquals($Piece(inside, " ", 1)_" "_$Piece(inside, " ", 3, 4), "raising 0 5", "the row raising, nothing counted")
		}
		Set fresh = $Piece(inside, " ", 2)
		Do $$$AssertTrue((fresh '= "") && (fresh '= uid), "the replace raises an issue of its own ("_fresh_")")

		// The product answers that it no longer has the issue (404): the retry raises a new one in its place, counted
		// as a replace is.
		Set raise = {"checked": 1, "uid": (uid), "code": 404, "status": "", "analysis": "", "running": 0, "taskId": ""}
		Do $$$AssertEquals(##class(Contrast.Operator).RetryPlan(raise, 0, .closeOld), "raise", "the product's 404 plans a raise")
		If demo {
			Do ..Limit("issues", 0), ..Limit("daily_issues", 10)
			Do ..AssertQuota(..RetryWith(ws, id, part, raise, .inside), "issues", 0, "a raise after a 404 with the workspace's issues at their limit")
			Do $$$AssertEquals($Piece(inside, " ", 1, 2), "failed "_uid, "the refused raise did not reopen the row")
			Do $$$AssertEquals(..RetryCounts(ws, id), "failed "_uid_" 0 5", "rolled back as its route does, it left the row failed on its issue and counted nothing")
			Do ..Limit("issues", 6), ..Limit("daily_issues", 5)
			Do ..AssertQuota(..RetryWith(ws, id, part, raise, .inside), "daily_issues", 5, "a raise after a 404 with the day's issues at their limit")
			Do $$$AssertEquals($Piece(inside, " ", 1, 2), "failed "_uid, "the refused raise did not reopen the row")
			Do $$$AssertEquals(..RetryCounts(ws, id), "failed "_uid_" 0 5", "rolled back as its route does, it left the row failed on its issue and counted nothing")
			Do ..Limit("daily_issues", 6)
			Do $$$AssertStatusOK(..RetryWith(ws, id, part, raise, .inside), "a raise after a 404 with room in both")
			Do $$$AssertEquals($Piece(inside, " ", 1)_" "_$Piece(inside, " ", 3, 4), "raising 1 6", "the row raising, one issue of the workspace and one of the day counted")
		} Else {
			Do ..Limit("issues", 0), ..Limit("daily_issues", 0)
			Do $$$AssertStatusOK(..RetryWith(ws, id, part, raise, .inside), "a raise after a 404 on a local install is not limited, even at 0")
			Do $$$AssertEquals($Piece(inside, " ", 1)_" "_$Piece(inside, " ", 3, 4), "raising 0 5", "the row raising, nothing counted")
		}

		// The retry of a failed analysis of the same issue takes only the open issues.
		Set analyse = {"checked": 1, "uid": (uid), "code": 200, "status": "open", "analysis": "failed", "running": 0, "taskId": ""}
		Do ..Limit("issues", 0), ..Limit("daily_issues", 5)
		Do $$$AssertStatusOK(..RetryWith(ws, id, part, analyse, .inside), "a failed analysis tried again with the issues and the day's at their limits")
		Do $$$AssertEquals(inside, "raising "_uid_" 0 5", "on the same issue, neither counted")
		Do $$$AssertEquals(..RetryCounts(ws, id), "failed "_uid_" 0 5", "each retry was rolled back")
	} Catch ex {
		Do $$$AssertFailure("TestRetryQuota raised "_ex.DisplayString())
	}
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	Do ..PutCount("issues", today, day)
	Do ..Forget(ws)
}

/// A retry that starts an analysis again takes one from the workspace's analyses, as the analyse route does. A failed
/// decision issue of a visitor's workspace, its workspace's analyses at 3, is tried again by
/// <method>Contrast.Operator:RetryUnderLock</method> as the route calls it, three ways: a new analysis of the same
/// issue (the issue reads open, its analysis failed), a raise (the product does not have the issue) and a replace (the
/// issue reads closed). On a demo start, with the analyses at their limit each answers <code>quota_exceeded</code>
/// with <code>details.limit</code> <code>analyses</code> and the value, the row stays <code>failed</code> and nothing
/// is counted; with room for one each goes back to <code>raising</code> and the analyses rise to 4. A simulated row
/// counts no open issue but takes the analyses the same way: refused at their limit with the open issues at 0, and
/// counted with room. A retry that only sends the decision task again starts no analysis: at the analyses' limit it
/// goes ahead and counts none. On a local install every retry goes ahead at 0 and nothing is counted. Each retry is
/// rolled back, so nothing reaches the product.
Method TestRetryAnalysesQuota()
{
	Set saved = ##class(Contrast.Test.API).SaveSettings(..#QUOTASETTINGS), ws = "t-wsp-analyses-"_$Job, part = "PARTQT2"
	Set today = $ZDate($ZTimeStamp, 3), day = ..DayIssues(today), uid = "CONTRAST-D-ANALYSESTEST"_$Job
	Set demo = (##class(Contrast.Setup).Setting("CONTRAST_DEMO") = "1")
	Try {
		Do ..Forget(ws)
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
		Do ##class(Contrast.Test.Retry).Episode("decision_required", ws, 1, part)
		Set id = ##class(Contrast.Test.Retry).Row("failed", "api", uid, "", .operationId, ws, 1, part)
		If '$$$AssertTrue(id '= "", "a failed decision issue of a visitor's workspace on a product issue") Quit
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Workspace SET analysesRun = 3 WHERE id = ?", ws)
		Do ..Limit("open_issues", ..OpenIssues() + 10), ..Limit("issues", 100), ..Limit("daily_issues", 100)
		Do ..PutCount("issues", today, 5)
		Set reads = {}
		Do reads.%Set("analyse", {"checked": 1, "uid": (uid), "code": 200, "status": "open", "analysis": "failed", "running": 0, "taskId": ""})
		Do reads.%Set("raise", {"checked": 1, "uid": (uid), "code": 404, "status": "", "analysis": "", "running": 0, "taskId": ""})
		Do reads.%Set("replace", {"checked": 1, "uid": (uid), "code": 200, "status": "closed", "analysis": "", "running": 0, "taskId": ""})
		For how = "analyse", "raise", "replace" {
			Set read = reads.%Get(how)
			Do $$$AssertEquals(##class(Contrast.Operator).RetryPlan(read, 0, .closeOld), how, how_": the product's answer plans that retry")
			If demo {
				Do ..Limit("analyses", 3)
				Do ..AssertQuota(..RetryWith(ws, id, part, read, .inside, .analyses), "analyses", 3, how_" with the workspace's analyses at their limit")
				Do $$$AssertEquals($Piece(inside, " ", 1)_" "_analyses, "failed 3", how_": the refused retry left the row failed and counted no analysis")
				Do ..Limit("analyses", 4)
				Do $$$AssertStatusOK(..RetryWith(ws, id, part, read, .inside, .analyses), how_" with room for one more analysis")
				Do $$$AssertEquals($Piece(inside, " ", 1)_" "_analyses, "raising 4", how_": the row raising, one analysis counted")
			} Else {
				Do ..Limit("analyses", 0)
				Do $$$AssertStatusOK(..RetryWith(ws, id, part, read, .inside, .analyses), how_" on a local install is not limited, even at 0")
				Do $$$AssertEquals($Piece(inside, " ", 1)_" "_analyses, "raising 3", how_": the row raising, nothing counted")
			}
		}

		// A simulated row: no open issue is counted, but its raise runs the simulated analysis again.
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET simulated = 1 WHERE workspaceId = ?", ws)
		Do ..Limit("open_issues", 0)
		If demo {
			Do ..Limit("analyses", 3)
			Do ..AssertQuota(..RetryWith(ws, id, part, reads.raise, .inside, .analyses), "analyses", 3, "a simulated raise with the workspace's analyses at their limit")
			Do $$$AssertEquals($Piece(inside, " ", 1)_" "_analyses, "failed 3", "the refused simulated retry left the row failed and counted nothing")
			Do ..Limit("analyses", 4)
			Do $$$AssertStatusOK(..RetryWith(ws, id, part, reads.raise, .inside, .analyses), "a simulated raise with room for one, the open issues at 0")
			Do $$$AssertEquals($Piece(inside, " ", 1)_" "_analyses, "raising 4", "the simulated row raising, one analysis counted")
		} Else {
			Do $$$AssertStatusOK(..RetryWith(ws, id, part, reads.raise, .inside, .analyses), "a simulated raise on a local install")
			Do $$$AssertEquals($Piece(inside, " ", 1)_" "_analyses, "raising 3", "the simulated row raising, nothing counted")
		}
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET simulated = 0 WHERE workspaceId = ?", ws)

		// The decision task sent again starts no analysis.
		Set task = {"checked": 1, "uid": (uid), "code": 200, "status": "workflow", "analysis": "", "running": 0, "taskId": "T-ANALYSESTEST"}
		Do $$$AssertEquals(##class(Contrast.Operator).RetryPlan(task, 0, .closeOld), "task", "task: the product's answer plans that retry")
		Do ..Limit("open_issues", ..OpenIssues() + 10), ..Limit("analyses", $Select(demo: 3, 1: 0))
		Do $$$AssertStatusOK(..RetryWith(ws, id, part, task, .inside, .analyses), "the decision task sent again with the analyses at their limit")
		Do $$$AssertEquals(analyses, 3, "and no analysis counted")
		Do $$$AssertEquals(##class(Contrast.Test.Retry).Col(id, "state", ws)_" "_..Column("SELECT analysesRun FROM Contrast_Data.Workspace WHERE id = ?", ws), "failed 3", "each retry was rolled back")
	} Catch ex {
		Do $$$AssertFailure("TestRetryAnalysesQuota raised "_ex.DisplayString())
	}
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	Do ..PutCount("issues", today, day)
	Do ..Forget(ws)
}

/// Runs <method>Contrast.Operator:RetryUnderLock</method> for failed decision issue <var>id</var> of <var>ws</var>
/// (generation 1, part <var>part</var>) with <var>read</var> as the product's answer, under the workspace's lock in one
/// transaction, reads <method>RetryCounts</method> inside it into <var>inside</var> and the workspace's analyses run
/// into <var>analyses</var>, then rolls back. Returns the retry's status.
ClassMethod RetryWith(ws As %String, id As %String, part As %String, read As %DynamicObject, Output inside As %String, Output analyses As %Integer) As %Status
{
	Set inside = "", analyses = ""
	Quit:'##class(Contrast.Workspace).Lock(ws, .generation) $$$ERROR($$$GeneralError, "the workspace's lock was not granted")
	Set sc = $$$OK, level = $TLevel
	Try {
		TStart
		Set sc = ##class(Contrast.Operator).RetryUnderLock(ws, generation, "se-1-"_part_"-1", id, 1, read, "c-quota-test-0000000000008", .operation, .after)
		Set inside = ..RetryCounts(ws, id)
		Set analyses = +..Column("SELECT analysesRun FROM Contrast_Data.Workspace WHERE id = ?", ws)
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	While $TLevel > level { TRollback 1 }
	Do ##class(Contrast.Workspace).Unlock(ws)
	Quit sc
}

/// "state uid issues day" for decision issue <var>id</var> of <var>ws</var>: its state, its product uid, the
/// workspace's issues raised and today's count of the visitors' issues.
ClassMethod RetryCounts(ws As %String, id As %String) As %String
{
	Set issues = +..Column("SELECT issuesRaised FROM Contrast_Data.Workspace WHERE id = ?", ws)
	Quit ##class(Contrast.Test.Retry).Col(id, "state", ws)_" "_##class(Contrast.Test.Retry).Col(id, "productIssueUid", ws)_" "_issues_" "_##class(Contrast.Workspace).DailyIssues($ZDate($ZTimeStamp, 3))
}

/// The retry of a failed simulated decision issue, with <code>CONTRAST_VISITOR_ISSUES=simulated</code>: a visitor's
/// analyse raises a simulated issue in a workspace made by Create, and the worker's simulated analysis brings it to its
/// decision. Twice, the analysis deadline fails the row and it is tried again as the route does (the read with no lock,
/// the checks and the reopening under the lock in one transaction, the new analysis asked after the commit): the row
/// goes back to <code>raising</code>, simulated, with no product uid and one raise hand-off, audited as a retry of a
/// simulated issue with no uid, and the worker's pass runs the simulated analysis again, the row awaiting its decision
/// with still no uid. Then the clean-up a reset or an expiry writes for it, the decision task's cancel, is delivered by
/// the worker. Through all of it no log line of a call to the product carries the retries' correlation id or the uid
/// the row would have been given, and the product holds no new issue. Needs <code>CONTRAST_TEST_MODE=1</code>; the
/// worker is held, so every hand-off runs in the test's own passes.
Method TestRetrySimulated()
{
	Set saved = ##class(Contrast.Test.API).SaveSettings(..#QUOTASETTINGS_",CONTRAST_VISITOR_ISSUES"), ws = ""
	Set cid = "c-retry-simulated-0000000001", held = ##class(Contrast.Test.Worker).HoldWorker()
	Try {
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_VISITOR_ISSUES", "simulated")
		Do ..Limit("analyses", 1000)
		Set ws = ##class(Contrast.Test.VisitorIssues).Visitor("rs")
		If '$$$AssertTrue(ws '= "", "a visitor's workspace is made by Create") Quit
		Set part = ##class(Contrast.Test.VisitorIssues).ShortPart(ws, .episodeId)
		If '$$$AssertTrue(part '= "", "it has a shortage that wants a decision") Quit
		Do ##class(Contrast.Test.VisitorIssues).Route("analyse", ws, episodeId, {}, ##class(Contrast.Test.VisitorIssues).NewKey(), .status, .headers, .answer)
		If '$$$AssertEquals(status, 202, "the visitor's analyse answers 202") Quit
		Set id = ##class(Contrast.Test.VisitorIssues).Current(ws, episodeId)
		If '$$$AssertEquals(..IssueCols(ws, id), "raising 1 []", "the row raising, simulated, with no product uid") Quit
		Set stable = ##class(Contrast.Shortage).IssueUid(ws, id), mark = ##class(Contrast.Test.DecisionHandoffs).LastLogId()
		Set issues = ##class(Contrast.Test.VisitorIssues).ProductIssues()
		If '$$$AssertEquals(##class(Contrast.Test.VisitorIssues).Await(ws, id, "awaiting_decision", 30), "awaiting_decision", "the simulated analysis brings the row to its decision") Quit

		For attempt = 1, 2 {
			Set name = "attempt "_attempt_": "
			If '$$$AssertStatusOK(##class(Contrast.Shortage).RecordFailed(ws, id, "", cid, .outcome, "deadline"), name_"the analysis deadline fails the row") Quit
			If '$$$AssertEquals(..IssueCols(ws, id, 1), "failed", name_"the row failed") Quit
			If '$$$AssertStatusOK(..RetryAsRoute(ws, id, cid), name_"the failed simulated row is tried again") Quit
			Do $$$AssertEquals(..IssueCols(ws, id), "raising 1 []", name_"raising again, simulated, with no product uid")
			Do $$$AssertEquals(##class(Contrast.Test.VisitorIssues).Handoffs(ws, "decision_issue_raise", "queued"), 1, name_"one raise hand-off queued")
			Set detail = {"decisionIssueId": (id), "issueUid": null, "retry": "raise", "route": "api", "simulated": true}
			Do $$$AssertEquals(##class(Contrast.Test.VisitorIssues).Audit(ws, "decision_issue_raised", id), detail.%ToJSON(), name_"audited as a retry of a simulated issue, with no uid")
			Do $$$AssertEquals(##class(Contrast.Test.VisitorIssues).Await(ws, id, "awaiting_decision", 30), "awaiting_decision", name_"the worker ran the simulated analysis again")
			Do $$$AssertEquals(..IssueCols(ws, id), "awaiting_decision 1 []", name_"the row awaits its decision, still with no product uid")
		}

		// The clean-up a reset or an expiry writes for the row: its decision task's cancel, delivered by the worker.
		Set generation = ##class(Contrast.Test.VisitorIssues).Value("SELECT generation FROM Contrast_Data.Workspace WHERE id = ?", ws)
		TStart
		Do ##class(Contrast.Handoff).Enqueue(ws, generation, "decision_task_cancel", "decision_issue", id, {"note": "Contrast: reset"}, cid)
		TCommit
		Set until = $ZHorolog + 30, state = ""
		For {
			Do ##class(Contrast.BS.HandoffWorker).TestRun()
			Set state = ##class(Contrast.Test.VisitorIssues).Value("SELECT state FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'decision_task_cancel' AND objectId = ?", ws, id)
			Quit:(state="delivered")||(state="failed")||($ZHorolog>=until)
			Hang 1
		}
		Do $$$AssertEquals(state, "delivered", "the decision task's cancel of the simulated row was delivered")

		Do $$$AssertEquals(..ProductCalls(mark, cid, stable), "", "no call to the product carried the retries' correlation id or the uid "_stable)
		Do $$$AssertEquals(##class(Contrast.Test.VisitorIssues).ProductIssues(), issues, "the product holds no new issue")
	} Catch ex {
		Do $$$AssertFailure("TestRetrySimulated raised "_ex.DisplayString())
	}
	While $TLevel > 0 { TRollback 1 }
	Kill ^||Contrast.Request
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	If ws '= "" Do ##class(Contrast.Test.VisitorIssues).Forget(ws)
	Do ##class(Contrast.Test.Worker).ReleaseWorker(held)
}

/// The retry route's refusal at a visitor's limit when the retry would replace the product's issue with a new one. A
/// visitor is made through <code>POST /workspace</code>; its workspace is given a failed decision issue on a product
/// issue that reads <code>closed</code> (the retry read's test point stands in for the product), so its retry is a
/// replace. Sent through <code>POST /shortages/{episodeId}/retry</code> with the visitor's cookie, with the
/// workspace's issues at their limit it answers <code>429 quota_exceeded</code> with <code>details.limit</code>
/// <code>issues</code> and <code>details.value</code> the limit in force, the one plain sentence of that limit, the
/// correlation id of its header, <code>Retry-After: 300</code> and <code>no-store</code>; with the day's issues at
/// their limit instead, <code>daily_issues</code> and a <code>Retry-After</code> of the seconds to the next 00:00 UTC.
/// Each refusal leaves the row <code>failed</code> on its issue and counts nothing, neither the workspace's issues nor
/// the day's. It runs on a demo start with <code>CONTRAST_TEST_MODE=1</code>, as F5 is, and is skipped on a local
/// install; it raises the limits on new visitors for its time and puts back everything it changed.
Method TestRetryReplaceAtLimit()
{
	If ##class(Contrast.Setup).Setting("CONTRAST_DEMO") '= "1" {
		Do $$$AssertSkipped("this start is not a demo start")
		Quit
	}
	Set saved = ##class(Contrast.Test.API).SaveSettings(..#QUOTASETTINGS_",CONTRAST_NEW_VISITORS_PER_ADDRESS_HOUR,CONTRAST_NEW_VISITORS_PER_HOUR,CONTRAST_MAX_VISITORS")
	Set made = "", uid = "CONTRAST-D-REPLACEROUTE"_$Job, part = "PART986", today = $ZDate($ZTimeStamp, 3), day = ..DayIssues(today)
	Try {
		If '$$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE"), "1", "the retry read's test point needs CONTRAST_TEST_MODE=1") Quit
		Do ..Room()
		Set a = ..Visit("198.51.100.93", .token), made = $ListBuild(a), ws = "v-"_a_"-friday"
		If '$$$AssertTrue((a '= "") && (token '= ""), "a visitor, with its cookie") Quit
		Do ##class(Contrast.Test.Retry).Episode("decision_required", ws, 1, part)
		Set id = ##class(Contrast.Test.Retry).Row("failed", "api", uid, "", .operationId, ws, 1, part)
		If '$$$AssertTrue(id '= "", "a failed decision issue of the visitor's workspace on product issue "_uid) Quit
		Set ^Contrast.TestFailAt("retry_read", uid) = {"code": 200, "text": "", "issue": {"uid": (uid), "status": "closed"}}.%ToJSON()
		Set path = "/shortages/se-1-"_part_"-1/retry", body = {"decisionIssueId": (id), "evidenceRevision": 1}
		Do ..Limit("open_issues", ..OpenIssues() + 10)
		Do ..PutCount("issues", today, 5)

		Do ..Limit("issues", 0), ..Limit("daily_issues", 10)
		Set retry = ..AtLimit("POST", path, token, body, "issues", 0, "the replace with the workspace's issues at their limit")
		Do $$$AssertEquals(retry, 300, "Retry-After: 300")
		Do $$$AssertEquals(..RetryCounts(ws, id), "failed "_uid_" 0 5", "the refusal left the row failed on its issue and counted nothing")

		Do ..Limit("issues", 6), ..Limit("daily_issues", 5)
		Set retry = ..AtLimit("POST", path, token, body, "daily_issues", 5, "the replace with the day's issues at their limit")
		Set seconds = $Piece($ZTimeStamp, ",", 2) \ 1
		Do $$$AssertTrue((retry > 0) && (retry <= 86400) && ((retry + seconds) >= 86398) && ((retry + seconds) <= 86402), "Retry-After the seconds to the next 00:00 UTC: "_retry)
		Do $$$AssertEquals(..RetryCounts(ws, id), "failed "_uid_" 0 5", "the refusal left the row failed on its issue and counted nothing")
	} Catch ex {
		Do $$$AssertFailure("TestRetryReplaceAtLimit raised "_ex.DisplayString())
	}
	Kill ^Contrast.TestFailAt("retry_read", uid)
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	Do ..PutCount("issues", today, day)
	Do ..Unvisit(made)
}

/// The counter-case of <method>TestRetryReplaceAtLimit</method>: a retry that is not a replace is not held back by the
/// limits on new issues. A visitor is made through <code>POST /workspace</code>; its workspace is given a failed
/// decision issue whose product issue reads <code>open</code> with its latest analysis <code>failed</code> (the retry
/// read's test point stands in for the product, which then refuses the new analysis, so nothing reaches it), so its
/// retry is one new analysis of the same issue. With the workspace's issues and the day's at the same limits that
/// refuse the replace, <code>POST /shortages/{episodeId}/retry</code> with the visitor's cookie answers
/// <code>202</code> with an analysis operation, the row stays on its issue, and neither the workspace's issues nor the
/// day's are counted. It runs on a demo start with <code>CONTRAST_TEST_MODE=1</code>, as F5 is, and is skipped on a
/// local install; it raises the limits on new visitors for its time and puts back everything it changed.
Method TestRetryAnalyseAtLimit()
{
	If ##class(Contrast.Setup).Setting("CONTRAST_DEMO") '= "1" {
		Do $$$AssertSkipped("this start is not a demo start")
		Quit
	}
	Set saved = ##class(Contrast.Test.API).SaveSettings(..#QUOTASETTINGS_",CONTRAST_NEW_VISITORS_PER_ADDRESS_HOUR,CONTRAST_NEW_VISITORS_PER_HOUR,CONTRAST_MAX_VISITORS")
	Set made = "", uid = "CONTRAST-D-ANALYSEROUTE"_$Job, part = "PART985", today = $ZDate($ZTimeStamp, 3), day = ..DayIssues(today)
	Try {
		If '$$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE"), "1", "the retry read's test point needs CONTRAST_TEST_MODE=1") Quit
		Do ..Room()
		Set a = ..Visit("198.51.100.94", .token), made = $ListBuild(a), ws = "v-"_a_"-friday"
		If '$$$AssertTrue((a '= "") && (token '= ""), "a visitor, with its cookie") Quit
		Do ##class(Contrast.Test.Retry).Episode("decision_required", ws, 1, part)
		Set id = ##class(Contrast.Test.Retry).Row("failed", "api", uid, "", .operationId, ws, 1, part)
		If '$$$AssertTrue(id '= "", "a failed decision issue of the visitor's workspace on product issue "_uid) Quit
		Set ^Contrast.TestFailAt("retry_read", uid) = {"code": 200, "issue": {"status": "open", "latestAnalysis": {"status": "failed"}}, "run": 409, "runText": "refused"}.%ToJSON()
		Set path = "/shortages/se-1-"_part_"-1/retry", body = {"decisionIssueId": (id), "evidenceRevision": 1}
		Do ..Limit("open_issues", ..OpenIssues() + 10), ..Limit("analyses", 100)
		Do ..PutCount("issues", today, 5)
		Do ..Limit("issues", 0), ..Limit("daily_issues", 5)
		Set headers = {"cookie": (token), "X-Contrast-Request": "1", "Idempotency-Key": (##class(Contrast.Test.Release).NewKey()), "X-Contrast-Generation": 1}
		If ..Expect("POST", path, headers, body, 202, .answer, .got) {
			Do $$$AssertEquals($Select($IsObject(answer.operation): answer.operation.kind, 1: ""), "analysis", "the retry goes ahead with an analysis operation")
		}
		Set counts = ..RetryCounts(ws, id)
		Do $$$AssertEquals($Piece(counts, " ", 2, 4), uid_" 0 5", "the row stays on its issue and neither the workspace's issues nor the day's are counted ("_counts_")")
	} Catch ex {
		Do $$$AssertFailure("TestRetryAnalyseAtLimit raised "_ex.DisplayString())
	}
	Kill ^Contrast.TestFailAt("retry_read", uid)
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	Do ..PutCount("issues", today, day)
	Do ..Unvisit(made)
}

/// The cancel route's refusal at a visitor's limit on a generation's events. A visitor is made through
/// <code>POST /workspace</code>, and a release of one ready order is approved in its workspace
/// (<method>Contrast.Release:Approve</method> as <code>POST /releases</code> calls it, the worker held). With the limit
/// of events at the revision that approval reached, <code>POST /releases/{releaseId}/cancel</code> with the visitor's
/// cookie answers <code>429 quota_exceeded</code> with <code>details.limit</code> <code>events</code> and
/// <code>details.value</code> that limit, the one plain sentence of that limit, the correlation id of its header,
/// <code>Retry-After: 300</code> and <code>no-store</code>, and changes nothing: the release, its packing task, its
/// reservations, the revision and the workspace's rows are as they were. With room for one more event the same route
/// cancels the release (200). It runs on a demo start with <code>CONTRAST_TEST_MODE=1</code>, as F5 is, and is skipped
/// on a local install; it raises the limits on new visitors for its time and puts back everything it changed.
Method TestCancelAtLimit()
{
	If ##class(Contrast.Setup).Setting("CONTRAST_DEMO") '= "1" {
		Do $$$AssertSkipped("this start is not a demo start")
		Quit
	}
	Set saved = ##class(Contrast.Test.API).SaveSettings(..#QUOTASETTINGS_",CONTRAST_NEW_VISITORS_PER_ADDRESS_HOUR,CONTRAST_NEW_VISITORS_PER_HOUR,CONTRAST_MAX_VISITORS")
	Set made = "", today = $ZDate($ZTimeStamp, 3), tasks = $Get(^Contrast.Count("tasks", today)), held = ##class(Contrast.Test.Worker).HoldWorker()
	Try {
		Do ..Room()
		Set a = ..Visit("198.51.100.94", .token), made = $ListBuild(a), ws = "v-"_a_"-friday"
		If '$$$AssertTrue((a '= "") && (token '= ""), "a visitor, with its cookie") Quit
		Do ..Limit("events", 100), ..Limit("releases", 10), ..Limit("daily_tasks", tasks + 10)
		Set w = ..Ws(ws, 1), preview = ..PreviewOne(w)
		If '$$$AssertTrue(preview '= "", "a preview of one ready order") Quit
		If '$$$AssertStatusOK(..Approve(w, preview), "its release is approved") Quit
		Kill ^||Contrast.Request
		Set releaseId = ..Column("SELECT id FROM Contrast_Data.Release WHERE workspaceId = ?", ws)
		Set revision = +..Column("SELECT revision FROM Contrast_Data.Workspace WHERE id = ?", ws)
		If '$$$AssertTrue((releaseId '= "") && (revision > 0), "the release "_releaseId_" moved the revision to "_revision) Quit
		Set before = ##class(Contrast.Test.Release).CancelState(ws, releaseId), path = "/releases/"_releaseId_"/cancel", body = {"reason": "Wrong orders chosen"}

		Do ..Limit("events", revision)
		Set retry = ..AtLimit("POST", path, token, body, "events", revision, "the cancel at the limit of events")
		Do $$$AssertEquals(retry, 300, "Retry-After: 300")
		Do $$$AssertEquals(##class(Contrast.Test.Release).CancelState(ws, releaseId), before, "the refused cancel changed nothing")

		Do ..Limit("events", revision + 1)
		Set headers = {"cookie": (token), "X-Contrast-Request": "1", "Idempotency-Key": (##class(Contrast.Test.Release).NewKey()), "X-Contrast-Generation": 1}
		If ..Expect("POST", path, headers, body, 200, .answer) {
			Do $$$AssertEquals($Piece(##class(Contrast.Test.Release).CancelState(ws, releaseId), " ", 1, 4), "cancelled cancelled 0 "_(revision + 1), "with room for one event the route cancels the release: the release and its packing task cancelled, no reservation active, the revision one more")
		}
	} Catch ex {
		Do $$$AssertFailure("TestCancelAtLimit raised "_ex.DisplayString())
	}
	Kill ^||Contrast.Request
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	Do ..PutCount("tasks", today, tasks)
	Do ..Unvisit(made)
	Do ##class(Contrast.Test.Worker).ReleaseWorker(held)
}

/// For the refusals at a visitor's limit by route: sends <var>method</var> <var>path</var> with the visitor cookie
/// <var>token</var>, the change marker, a key of its own, generation 1 and the JSON <var>body</var>, and asserts the
/// answer <code>429 quota_exceeded</code> with <code>details.limit</code> <var>limit</var> and
/// <code>details.value</code> <var>value</var>, a number, the sentence of that limit, which is one plain sentence with
/// no code word, the correlation id of its header and <code>no-store</code>. Returns its <code>Retry-After</code>, ""
/// when the answer was another.
Method AtLimit(method As %String, path As %String, token As %String, body As %DynamicObject, limit As %String, value As %Integer, name As %String) As %String
{
	Set headers = {"cookie": (token), "X-Contrast-Request": "1", "Idempotency-Key": (##class(Contrast.Test.Release).NewKey()), "X-Contrast-Generation": 1}
	If '..Expect(method, path, headers, body, 429, .answer, .got) Quit ""
	Set details = {"limit": (limit), "value": (value)}
	Do $$$AssertEquals(answer.code, "quota_exceeded", name_": quota_exceeded")
	Do $$$AssertEquals($Select($IsObject(answer.details): answer.details.%ToJSON(), 1: ""), details.%ToJSON(), name_": details.limit "_limit_" and details.value "_value)
	Do $$$AssertEquals($Select($IsObject(answer.details): answer.details.%GetTypeOf("value"), 1: ""), "number", name_": the value is a number")
	Set sentence = ##class(Contrast.API.Errors).QuotaSentence(details)
	Do $$$AssertEquals(answer.message, sentence, name_": the sentence of that limit")
	Do $$$AssertTrue(($Extract(answer.message, *) = ".") && ($Length(answer.message, ". ") = 1) && (answer.message '[ "_") && (answer.message '[ "quota"), name_": one plain sentence: "_answer.message)
	Do $$$AssertEquals(answer.correlationId, $Get(got("X-CORRELATION-ID")), name_": the body's correlation id is the header's")
	Do $$$AssertEquals($Get(got("CACHE-CONTROL")), "no-store", name_": no-store")
	Quit $Get(got("RETRY-AFTER"))
}

/// Tries failed decision issue <var>id</var> of <var>ws</var> again as its route does, with correlation id
/// <var>cid</var>: <method>Contrast.Operator:RetryRead</method> with no lock held, then under the workspace's lock in
/// one transaction <method>Contrast.Operator:RetryUnderLock</method>, committed when it passes, then
/// <method>Contrast.Operator:RetryAfter</method>. Returns the retry's status.
ClassMethod RetryAsRoute(ws As %String, id As %String, cid As %String) As %Status
{
	Set row = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen(ws, id, 0)
	Quit:'$IsObject(row) $$$ERROR($$$GeneralError, "no decision issue "_id)
	Set episodeId = row.episodeId, evidenceRevision = row.evidenceRevision
	Kill row
	Set sc = ##class(Contrast.Operator).RetryRead(ws, id, cid, .read, episodeId)
	Quit:$$$ISERR(sc) sc
	Quit:'##class(Contrast.Workspace).Lock(ws, .generation) $$$ERROR($$$GeneralError, "the workspace's lock was not granted")
	Set level = $TLevel, after = "", operation = ""
	Try {
		TStart
		Set sc = ##class(Contrast.Operator).RetryUnderLock(ws, generation, episodeId, id, evidenceRevision, read, cid, .operation, .after)
		If $$$ISOK(sc) TCommit
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	While $TLevel > level { TRollback 1 }
	Do ##class(Contrast.Workspace).Unlock(ws)
	If $$$ISOK(sc) Do ##class(Contrast.Operator).RetryAfter(ws, id, after, cid, operation.operationId)
	Quit sc
}

/// Decision issue <var>id</var> of <var>ws</var> in words: its state, then unless <var>stateOnly</var> whether it is
/// simulated and its product uid in brackets.
ClassMethod IssueCols(ws As %String, id As %String, stateOnly As %Boolean = 0) As %String
{
	Set out = ##class(Contrast.Test.VisitorIssues).Col(ws, id, "state")
	If stateOnly Quit out
	Quit out_" "_##class(Contrast.Test.VisitorIssues).Col(ws, id, "simulated")_" ["_##class(Contrast.Test.VisitorIssues).Col(ws, id, "productIssueUid")_"]"
}

/// The details of the log lines of calls to the product written after <var>mark</var> that carry correlation id
/// <var>cid</var> or name <var>uid</var>, joined by " | "; "" when there are none.
ClassMethod ProductCalls(mark As %Integer, cid As %String, uid As %String) As %String
{
	Set out = "", rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT Text FROM Ens_Util.Log WHERE ID > ? ORDER BY ID", mark)
	While rs.%Next() {
		Set line = ..Parse(rs.%GetData(1))
		If '$IsObject(line) || (line.event '= "product_call") Continue
		If (line.cid = cid) || (line.detail [ uid) Set out = out_$Select(out = "": "", 1: " | ")_line.detail
	}
	Quit out
}

/// Runs <method>Contrast.Operator:RetryUnderLock</method> for failed decision issue <var>id</var> of <var>ws</var>
/// (generation 1, part <var>part</var>, no product issue) under the workspace's lock in one transaction, reads the
/// row's state inside it into <var>state</var>, then rolls back. Returns the retry's status.
ClassMethod Retry(ws As %String, id As %String, part As %String, Output state As %String) As %Status
{
	Set state = ""
	Quit:'##class(Contrast.Workspace).Lock(ws, .generation) $$$ERROR($$$GeneralError, "the workspace's lock was not granted")
	Set sc = $$$OK
	Try {
		TStart
		Set read = {"checked": 1, "uid": "", "code": 0, "status": "", "analysis": "", "running": 0, "taskId": ""}
		Set sc = ##class(Contrast.Operator).RetryUnderLock(ws, generation, "se-1-"_part_"-1", id, 1, read, "c-quota-test-0000000000002", .operation, .after)
		Set state = ##class(Contrast.Test.Retry).Col(id, "state", ws)
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	While $TLevel > 0 { TRollback 1 }
	Do ##class(Contrast.Workspace).Unlock(ws)
	Quit sc
}

/// A reset of <var>ws</var> by <method>Contrast.Workspace:Reset</method> as <code>POST /workspace/reset</code> calls it, with no key, carrying
/// generation <var>generation</var>. Returns its status.
ClassMethod ResetOnce(ws As %String, generation As %Integer) As %Status
{
	Kill ^||Contrast.Request
	Set ^||Contrast.Request("cid") = "c-quota-test-0000000000003", ^||Contrast.Request("workspaceId") = ws
	Set ^||Contrast.Request("generation") = generation, ^||Contrast.Request("carried") = generation
	Set w = {"workspaceId": (ws), "kind": "visitor", "scenario": "friday", "state": "active", "revision": 0, "readOnly": false}
	Do w.%Set("generation", generation, "number")
	Quit ##class(Contrast.Workspace).Reset(w, {}, .answer, .answered)
}

/// A workspace's generation, its resets counted and the instants kept in <code>resetTimes</code>.
ClassMethod ResetState(ws As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT generation, resetsTotal, resetTimes FROM Contrast_Data.Workspace WHERE id = ?", ws)
	Do rs.%Next()
	Quit rs.%GetData(1)_" "_rs.%GetData(2)_" "_##class(%DynamicArray).%FromJSON(rs.%GetData(3)).%Size()
}

/// The approval's limits, by <method>Contrast.Release:Approve</method> as <code>POST /releases</code> calls it, on a visitor's workspace
/// made by <method>Contrast.Workspace:Create</method>, with a preview of one ready order of its plan and the worker held.
/// On a demo start each of the three limits refuses in turn when it alone has no room: <code>releases</code> at 0,
/// <code>daily_tasks</code> with today's count at its value, <code>events</code> at 0; each answers
/// <code>quota_exceeded</code> with the limit and its value and writes nothing (no release, the revision and the day's
/// count of tasks as they were, the preview still unused). With room in all three the approval is made, and the day's
/// count of tasks moves by one. On a local install only <code>events</code> applies: at 0 it refuses, and with room the
/// approval is made with <code>releases</code> and <code>daily_tasks</code> at 0, the day's count untouched.
Method TestApprovalQuota()
{
	Set saved = ##class(Contrast.Test.API).SaveSettings(..#QUOTASETTINGS), ws = "", today = $ZDate($ZTimeStamp, 3)
	Set before = $Get(^Contrast.Count("tasks", today)), held = ##class(Contrast.Test.Worker).HoldWorker()
	Try {
		Set ws = ..Visitor("p")
		If '$$$AssertTrue(ws '= "", "a visitor's workspace is created") Quit
		Set w = ..Ws(ws, 1)
		Set token = ..PreviewOne(w)
		If '$$$AssertTrue(token '= "", "a preview of one ready order") Quit
		Set demo = (##class(Contrast.Setup).Setting("CONTRAST_DEMO") = "1")
		Do ..Limit("releases", 0), ..Limit("daily_tasks", 0), ..Limit("events", 100)
		Set ^Contrast.Count("tasks", today) = 5
		If demo {
			Do ..AssertQuota(..Approve(w, token), "releases", 0, "no release allowed")
			Do ..Limit("releases", 10), ..Limit("daily_tasks", 5)
			Do ..AssertQuota(..Approve(w, token), "daily_tasks", 5, "today's packing tasks at their limit")
			Set ^Contrast.Count("tasks", today) = 4
			Do ..Limit("events", 0)
			Do ..AssertQuota(..Approve(w, token), "events", 0, "no event allowed")
			Do $$$AssertEquals(..Approved(ws, today), "0 0 4 unused", "the refusals wrote nothing")
			Do ..Limit("events", 100)
			Do $$$AssertStatusOK(..Approve(w, token), "room in all three")
			Do $$$AssertEquals(..Approved(ws, today), "1 1 5 used", "one release, the revision moved, today's count of tasks taken")
		} Else {
			Do ..Limit("events", 0)
			Do ..AssertQuota(..Approve(w, token), "events", 0, "a visitor's workspace's events, on a local install too")
			Do ..Limit("events", 100)
			Do $$$AssertStatusOK(..Approve(w, token), "a local install limits no release nor task, even at 0")
			Do $$$AssertEquals(..Approved(ws, today), "1 1 5 used", "one release, the revision moved, today's count of tasks untouched")
		}
	} Catch ex {
		Do $$$AssertFailure("TestApprovalQuota raised "_ex.DisplayString())
	}
	Kill ^||Contrast.Request
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	If ws '= "" Do ..Forget(ws)
	Do ..PutCount("tasks", today, before)
	Do ##class(Contrast.Test.Worker).ReleaseWorker(held)
}

/// The receipt's limit on a generation's events, by <method>Contrast.Release:Receive</method> as <code>POST /receipts</code> calls it, on
/// a visitor's workspace made by <method>Contrast.Workspace:Create</method>: at 0 the receipt answers
/// <code>quota_exceeded</code> with <code>events</code> and 0, and no receipt is recorded and the revision stays; with
/// room for one it is recorded, and its move of the revision is the take. The limit applies in both modes.
Method TestReceiptQuota()
{
	Set saved = ##class(Contrast.Test.API).SaveSettings(..#QUOTASETTINGS), ws = ""
	Try {
		Set ws = ..Visitor("e")
		If '$$$AssertTrue(ws '= "", "a visitor's workspace is created") Quit
		Set w = ..Ws(ws, 1)
		Set body = {"shipmentId": "a91f55ee-528e-43a5-9dfc-97b445ea05e6", "lines": [{"partId": "PART001", "quantity": 117, "expiryDate": "2028-12-31"}]}
		Do ..Limit("events", 0)
		Do ..Request(ws, 1)
		Do ..AssertQuota(##class(Contrast.Release).Receive(w, body, .answer, .answered), "events", 0, "a receipt at the limit of events")
		Do $$$AssertEquals(##class(Contrast.Test.API).Count("Receipt", ws)_" "_..Column("SELECT revision FROM Contrast_Data.Workspace WHERE id = ?", ws), "0 0", "no receipt recorded, the revision as it was")
		Do ..Limit("events", 1)
		Do ..Request(ws, 1)
		Do $$$AssertStatusOK(##class(Contrast.Release).Receive(w, body, .answer, .answered), "room for one")
		Do $$$AssertEquals(##class(Contrast.Test.API).Count("Receipt", ws)_" "_..Column("SELECT revision FROM Contrast_Data.Workspace WHERE id = ?", ws), "1 1", "the receipt recorded, its revision move the take")
	} Catch ex {
		Do $$$AssertFailure("TestReceiptQuota raised "_ex.DisplayString())
	}
	Kill ^||Contrast.Request
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	If ws '= "" Do ..Forget(ws)
}

/// A visitor's workspace <var>ws</var> of generation <var>generation</var> as <method>Contrast.Workspace:Resolve</method>
/// gives it to a route.
ClassMethod Ws(ws As %String, generation As %Integer) As %DynamicObject
{
	Set w = {"workspaceId": (ws), "kind": "visitor", "scenario": "friday", "state": "active", "readOnly": false}
	Do w.%Set("generation", generation, "number"), w.%Set("revision", 0, "number")
	Quit w
}

/// The request as <method>Contrast.Workspace:Resolve</method> leaves it for a route on <var>ws</var> carrying
/// generation <var>generation</var>, with no key.
ClassMethod Request(ws As %String, generation As %Integer)
{
	Kill ^||Contrast.Request
	Set ^||Contrast.Request("cid") = "c-quota-test-0000000000006", ^||Contrast.Request("workspaceId") = ws
	Set ^||Contrast.Request("generation") = generation, ^||Contrast.Request("carried") = generation
}

/// A preview of the first ready order of the current plan of <var>w</var> by <method>Contrast.Release:Preview</method>;
/// returns its token, or "".
ClassMethod PreviewOne(w As %DynamicObject) As %String
{
	Set orderId = ..Column("SELECT TOP 1 l.orderId FROM Contrast_Data.PlanLine l, Contrast_Data.Workspace w WHERE w.id = ? AND l.workspaceId = w.id AND l.planId = w.currentPlanId AND l.state = 'ready' ORDER BY l.position", w.workspaceId)
	If orderId = "" Quit ""
	Do ..Request(w.workspaceId, w.generation)
	Set sc = ##class(Contrast.Release).Preview(w, {"orderIds": [(orderId)]}, .answer)
	Quit $Select($$$ISOK(sc) && $IsObject(answer): answer.previewToken, 1: "")
}

/// The approval of preview <var>token</var> by <method>Contrast.Release:Approve</method> as <code>POST /releases</code> calls it, with a
/// key of its own, since a release records the key it was made by. Returns its status.
ClassMethod Approve(w As %DynamicObject, token As %String) As %Status
{
	Do ..Request(w.workspaceId, w.generation)
	Set ^||Contrast.Request("key") = ##class(Contrast.Test.Analysis).Key(), ^||Contrast.Request("requestHash") = "quota-test-approval"
	// The stored answer records the request's method and path, as the route's request gives them.
	New %request
	Set %request = ##class(%CSP.Request).%New(), %request.Method = "POST", %request.URL = "/contrast/api/v1/releases"
	Quit ##class(Contrast.Release).Approve(w, {"previewToken": (token)}, .answer, .answered)
}

/// A workspace's releases, its revision, the day's count of tasks on <var>today</var> and whether its one preview was
/// used.
ClassMethod Approved(ws As %String, today As %String) As %String
{
	Set used = ..Column("SELECT COUNT(*) FROM Contrast_Data.Preview WHERE workspaceId = ? AND state = 'used'", ws)
	Quit ##class(Contrast.Test.API).Count("Release", ws)_" "_..Column("SELECT revision FROM Contrast_Data.Workspace WHERE id = ?", ws)_" "_+$Get(^Contrast.Count("tasks", today))_" "_$Select(used: "used", 1: "unused")
}

/// The barrier of <method>TestQuotaAtOnce</method> (<var>end</var> <code>commit</code>) and
/// <method>TestQuotaRollback</method> (<code>rollback</code>), on a counter and on a limit counted by rows.
Method Barriers(end As %String)
{
	If ##class(Contrast.Setup).Setting("CONTRAST_DEMO") '= "1" {
		Do $$$AssertSkipped("this start is not a demo start: the limits apply in demo mode only")
		Quit
	}
	Set saved = ##class(Contrast.Test.API).SaveSettings(..#QUOTASETTINGS), a = "", b = "", date = ..#QUOTADATE
	Set before = ..DayIssues(date)
	Try {
		Set a = ..Visitor("a"), b = ..Visitor("b")
		If '$$$AssertTrue((a '= "") && (b '= ""), "two visitors' workspaces are created") Quit
		For case = "daily_issues", "open_issues", "open_issues:before its row" {
			Do ..Barrier($Piece(case, ":"), end, a, b, date, $Piece(case, ":", 2) '= "")
			Do ##class(Contrast.Test.API).Delete("DecisionIssue", a), ##class(Contrast.Test.API).Delete("DecisionIssue", b)
		}
	} Catch ex {
		Do $$$AssertFailure("the barrier raised "_ex.DisplayString())
	}
	Kill ^IRIS.Temp.ContrastWorkspaceTest("quota")
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	If a '= "" Do ..Forget(a)
	If b '= "" Do ..Forget(b)
	Do ..PutCount("issues", date, before)
}

/// One barrier on <var>limit</var>: the first request (workspace <var>a</var>) is held after its take until it is
/// told <var>end</var>; the second (workspace <var>b</var>) is started meanwhile and is answered while the first is
/// still held; after a rollback of the first a third (workspace <var>b</var> again) is started and read. With
/// <var>beforeRow</var> the first of <code>open_issues</code> is held after its take and before its decision issue is
/// written, and writes it only when told to commit.
Method Barrier(limit As %String, end As %String, a As %String, b As %String, date As %String, beforeRow As %Boolean = 0)
{
	Set name = limit_$Select(beforeRow: " held before its row", 1: "")
	Set node = $Name(^IRIS.Temp.ContrastWorkspaceTest("quota"))
	Kill @node
	If limit = "daily_issues" {
		Kill ^Contrast.Count("issues", date)
		Set start = 4, ^Contrast.Count("issues", date) = start
	} Else {
		Set start = ..OpenIssues()
	}
	Set value = start + 1
	Do ..Limit(limit, value)
	Job ##class(Contrast.Test.Workspace).QuotaRequest(a, limit, date, "first", beforeRow)
	If '$$$AssertTrue(..Reached("first", "taken", 30), name_": the first request took its count and is held") Set @node@("first", "end") = "rollback" Quit
	Do $$$AssertEquals($Get(@node@("first", "result")), "ok", name_": the first passed")
	Set @node@("second", "end") = "commit"
	Job ##class(Contrast.Test.Workspace).QuotaRequest(b, limit, date, "second")
	If '$$$AssertTrue(..Reached("second", "done", 10), name_": the second request is answered while the first is still held: it does not wait for the first's transaction") Set @node@("first", "end") = "rollback" Quit
	Do $$$AssertEquals($Get(@node@("first", "state")), "taken", name_": the first is still held")
	Do $$$AssertEquals($Get(@node@("second", "result")), "quota_exceeded", name_": the second is refused, the first's take counting while its transaction is open")
	Do $$$AssertEquals($Get(@node@("second", "details")), {"limit": (limit), "value": (value)}.%ToJSON(), name_": with the limit and its value")
	Set @node@("first", "end") = end
	If '$$$AssertTrue(..Reached("first", "done", 20), name_": the first ended by "_end) Quit
	If end = "commit" {
		Do $$$AssertEquals(..BarrierCount(limit, date), value, name_": the count is the limit, taken once")
		If limit = "open_issues" Do $$$AssertEquals(##class(Contrast.Test.API).Count("DecisionIssue", a)_" "_##class(Contrast.Test.API).Count("DecisionIssue", b), "1 0", name_": the first's row only")
	} Else {
		Do $$$AssertEquals(..BarrierCount(limit, date), start, name_": the rollback gave the first's count back: the count is the start again")
		Set @node@("third", "end") = "commit"
		Job ##class(Contrast.Test.Workspace).QuotaRequest(b, limit, date, "third")
		If '$$$AssertTrue(..Reached("third", "done", 20), name_": a third request ended") Quit
		Do $$$AssertEquals($Get(@node@("third", "result")), "ok", name_": after the first's rollback the third passes")
		Do $$$AssertEquals(..BarrierCount(limit, date), start + 1, name_": the durable count is the third's take, one above the start")
		If limit = "open_issues" Do $$$AssertEquals(##class(Contrast.Test.API).Count("DecisionIssue", a)_" "_##class(Contrast.Test.API).Count("DecisionIssue", b), "0 1", name_": the third's row only")
	}
	If limit = "open_issues" Do $$$AssertEquals($Data(^Contrast.Count("open_issues taking")), 0, name_": no take of an ended transaction is left behind")
}

/// The count of the barrier's <var>limit</var> as it stands: the day's issues on <var>date</var>, or the open issues.
ClassMethod BarrierCount(limit As %String, date As %String) As %Integer
{
	Quit $Select(limit = "daily_issues": ##class(Contrast.Workspace).DailyIssues(date), 1: ..OpenIssues())
}

/// One request of the barrier, in its own process: under the workspace lock of <var>ws</var> and in its own
/// transaction, <method>Contrast.Workspace:QuotaLocks</method> and <method>Contrast.Workspace:Quota</method> of
/// <var>limit</var>, then for <code>open_issues</code> its own take, a decision issue in <code>raising</code>, said
/// written as the analyse route says it; with <var>beforeRow</var> it writes that row only once it is told to commit.
/// It records its outcome under <code>^IRIS.Temp.ContrastWorkspaceTest("quota", tag)</code>, then waits there until it
/// is told to <code>commit</code> or to roll back, at most 30 seconds.
ClassMethod QuotaRequest(ws As %String, limit As %String, date As %String, tag As %String, beforeRow As %Boolean = 0)
{
	Set node = $Name(^IRIS.Temp.ContrastWorkspaceTest("quota", tag))
	Set @node@("state") = "started"
	If '##class(Contrast.Workspace).Lock(ws) {
		Set @node@("result") = "workspace_lock", @node@("state") = "done"
		Quit
	}
	Set sc = $$$OK
	Try {
		TStart
		Set w = {"workspaceId": (ws), "kind": "visitor"}
		Set sc = ##class(Contrast.Workspace).QuotaLocks(w, limit, date)
		If $$$ISOK(sc) Set sc = ##class(Contrast.Workspace).Quota(w, limit, date)
		If $$$ISOK(sc) && (limit = "open_issues") && 'beforeRow {
			Do ..Issue(ws, 1, 1, "raising", "shortage", "")
			Do ##class(Contrast.Workspace).OpenIssueWritten()
		}
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Set details = ""
	Set @node@("result") = $Select($$$ISOK(sc): "ok", 1: ##class(Contrast.Engine).ErrorCode(sc, .details))
	Set @node@("details") = $Select($IsObject(details): details.%ToJSON(), 1: "")
	Set @node@("state") = "taken"
	For i = 1:1:600 {
		Quit:$Data(@node@("end"))
		Hang 0.05
	}
	If ($Get(@node@("end")) = "commit") && $$$ISOK(sc) {
		If (limit = "open_issues") && beforeRow {
			Do ..Issue(ws, 1, 1, "raising", "shortage", "")
			Do ##class(Contrast.Workspace).OpenIssueWritten()
		}
		TCommit
	}
	While $TLevel > 0 { TRollback 1 }
	Do ##class(Contrast.Workspace).Unlock(ws)
	Set @node@("state") = "done"
}

/// Waits at most <var>seconds</var> for the barrier's request <var>tag</var> to reach <var>state</var>, or a later one.
ClassMethod Reached(tag As %String, state As %String, seconds As %Integer) As %Boolean
{
	Set order = ",started,taken,done,"
	For i = 1:1:(seconds * 20) {
		Set now = $Get(^IRIS.Temp.ContrastWorkspaceTest("quota", tag, "state"))
		If (now '= "") && ($Find(order, ","_now_",") >= $Find(order, ","_state_",")) Quit
		Hang 0.05
	}
	Set now = $Get(^IRIS.Temp.ContrastWorkspaceTest("quota", tag, "state"))
	Quit (now '= "") && ($Find(order, ","_now_",") >= $Find(order, ","_state_","))
}

/// A visitor's workspace <code>v-&lt;visitorId&gt;-friday</code> made by <method>Contrast.Workspace:Create</method> as
/// the demo makes one, under its lock and in its own transaction, for a visitor of this process named by <var>tag</var>;
/// returns its id, or "" when it could not be made.
ClassMethod Visitor(tag As %String) As %String
{
	Set visitorId = "t"_tag_$Job, ws = "v-"_visitorId_"-friday"
	Do ..Forget(ws)
	Quit:'##class(Contrast.Workspace).Lock(ws) ""
	Set sc = $$$OK
	Try {
		TStart
		Set sc = ##class(Contrast.Workspace).Create(ws, "visitor", "friday", ##class(Contrast.Stage.Workspace).Settings(), visitorId, "c-quota-test-0000000000001", "visitor", .planId, .step)
		If $$$ISOK(sc) TCommit
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	While $TLevel > 0 { TRollback 1 }
	Do ##class(Contrast.Workspace).Unlock(ws)
	Quit $Select($$$ISOK(sc): ws, 1: "")
}

/// Removes a test's workspace and every row and cache entry written for it.
ClassMethod Forget(ws As %String)
{
	For table = "AiRecord", "AuditEvent", "BoardFigure", "DecisionIssue", "ExposureEpisode", "Handoff", "LotEligibility", "Operation", "PackingTask", "PlanLine", "PlanRun", "Preview", "Receipt", "ReceiptLine", "Release", "RequestKey", "Reservation", "ShortageEpisode", "ShortageState" {
		Do ##class(Contrast.Test.API).Delete(table, ws)
	}
	Do ##class(Contrast.Test.API).RemoveWorkspace(ws)
	Kill ^Contrast.Seq(ws), ^Contrast.Effect(ws), ^Contrast.ProductRecord(ws), ^Contrast.OrderRelease(ws)
}

/// Takes <var>limits</var> (comma separated) for <var>ws</var> as a route does: under its lock and in one transaction,
/// <method>Contrast.Workspace:QuotaLocks</method> and then each <method>Contrast.Workspace:Quota</method>, committed
/// when every one passes and rolled back otherwise. Returns the first refusal, or OK.
ClassMethod Take(ws As %DynamicObject, limits As %String, date As %String) As %Status
{
	Quit:'##class(Contrast.Workspace).Lock(ws.workspaceId) $$$ERROR($$$GeneralError, "the workspace's lock was not granted")
	Set sc = $$$OK
	Try {
		TStart
		If $Length(limits, ",") > 1 Set sc = ##class(Contrast.Workspace).QuotaLocks(ws, limits, date)
		For i = 1:1:$Length(limits, ",") {
			Quit:$$$ISERR(sc)
			Set sc = ##class(Contrast.Workspace).Quota(ws, $Piece(limits, ",", i), date)
		}
		If $$$ISOK(sc) TCommit
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	While $TLevel > 0 { TRollback 1 }
	Do ##class(Contrast.Workspace).Unlock(ws.workspaceId)
	Quit sc
}

/// Asserts that <var>sc</var> is <code>quota_exceeded</code> with <code>details.limit</code> <var>limit</var> and
/// <code>details.value</code> <var>value</var>, a number.
Method AssertQuota(sc As %Status, limit As %String, value As %Integer, name As %String)
{
	If '..AssertRefusal(sc, "quota_exceeded", name, .details) Quit
	If '$$$AssertTrue($IsObject(details), name_": details") Quit
	Do $$$AssertEquals(details.%ToJSON(), {"limit": (limit), "value": (value)}.%ToJSON(), name_": details.limit and details.value")
	Do $$$AssertEquals(details.%GetTypeOf("value"), "number", name_": the value is a number")
}

/// Sets the value of <var>limit</var> for the test.
ClassMethod Limit(limit As %String, value As %Integer)
{
	Set setting = $Case(limit,
		"issues": "CONTRAST_MAX_ISSUES_PER_WORKSPACE", "open_issues": "CONTRAST_MAX_OPEN_VISITOR_ISSUES",
		"daily_issues": "CONTRAST_MAX_VISITOR_ISSUES_PER_DAY", "analyses": "CONTRAST_MAX_ANALYSES_PER_WORKSPACE",
		"events": "CONTRAST_MAX_EVENTS_PER_GENERATION", "releases": "CONTRAST_MAX_RELEASES_PER_GENERATION",
		"daily_tasks": "CONTRAST_MAX_VISITOR_TASKS_PER_DAY", "resets": "CONTRAST_MAX_RESETS_PER_HOUR")
	Do ##class(Contrast.Test.API).PutSetting(setting, value)
}

/// A workspace's issues raised and analyses run, then the day's issues and tasks on <var>date</var>.
ClassMethod Counts(ws As %String, date As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT issuesRaised, analysesRun FROM Contrast_Data.Workspace WHERE id = ?", ws)
	Do rs.%Next()
	Quit (+rs.%GetData(1))_" "_(+rs.%GetData(2))_" "_##class(Contrast.Workspace).DailyIssues(date)_" "_(+$Get(^Contrast.Count("tasks", date)))
}

/// The visitors' decision issues in an open state and not simulated, in their workspaces' current generations.
ClassMethod OpenIssues() As %Integer
{
	Quit +..Column("SELECT COUNT(*) FROM Contrast_Data.DecisionIssue d, Contrast_Data.Workspace w WHERE w.kind = 'visitor' AND d.workspaceId = w.id AND d.generation = w.generation AND d.simulated = 0 AND d.state IN ('raising', 'analysing', 'awaiting_decision', 'deciding')")
}

/// Puts a day's count back as it was before a test, every take the test left under it removed: <var>value</var> ""
/// removes it.
ClassMethod PutCount(name As %String, date As %String, value As %String)
{
	Kill ^Contrast.Count(name, date)
	If value '= "" Set ^Contrast.Count(name, date) = value
}

/// The day's count of issues on <var>date</var> for a test to put back with <method>PutCount</method>: "" when the
/// day holds nothing.
ClassMethod DayIssues(date As %String) As %String
{
	Quit $Select($Data(^Contrast.Count("issues", date)): ##class(Contrast.Workspace).DailyIssues(date), 1: "")
}

/// <var>seconds</var> (seconds since 1840, UTC) as an instant of <code>resetTimes</code>.
ClassMethod Instant(seconds As %Integer) As %String
{
	Quit $Translate($ZDateTime((seconds \ 86400)_","_(seconds # 86400), 3, 1, 0), " ", "T")_"Z"
}

/// Holds the workspace lock of <var>ws</var> in its own process, for <method>TestVisitorExpiredBeforeCreate</method>,
/// until the test sets <code>^IRIS.Temp.ContrastWorkspaceTest(ws, "release")</code>, and at most
/// <code>CONTRAST_LOCK_WAIT_SECONDS</code>, as long as a request waits for it.
ClassMethod HoldLockUntilReleased(ws As %String)
{
	Lock +^Contrast.Lock(ws):10
	If '$Test Quit
	Set ^IRIS.Temp.ContrastWorkspaceTest(ws) = 1
	Set until = $ZHorolog + ##class(Contrast.Setup).Setting("CONTRAST_LOCK_WAIT_SECONDS")
	For { Quit:$Data(^IRIS.Temp.ContrastWorkspaceTest(ws, "release"))  Quit:$ZHorolog>until  Hang 0.05 }
	Lock -^Contrast.Lock(ws)
	Kill ^IRIS.Temp.ContrastWorkspaceTest(ws, "release")
}

/// Holds the workspace lock of <var>ws</var> for <var>seconds</var> in its own process, for
/// <method>TestRetryBusy</method>.
ClassMethod HoldLock(ws As %String, seconds As %Integer)
{
	Lock +^Contrast.Lock(ws):10
	If '$Test Quit
	Set ^IRIS.Temp.ContrastWorkspaceTest(ws) = 1
	Hang seconds
	Lock -^Contrast.Lock(ws)
}

/// Sends one request to the gateway at the instance tests' base address and returns the status, the headers by
/// upper-case name and the body as text. <var>scenario</var>, when given, is added as the query parameter.
/// <var>headers</var> holds the request headers by name, among them <code>X-Contrast-Request</code>,
/// <code>Idempotency-Key</code>, <code>X-Contrast-Generation</code>, <code>If-None-Match</code> and
/// <code>Content-Type</code>; its entry <code>cookie</code> is sent as the visitor cookie's value. A non-empty
/// <var>body</var> (JSON text, or a dynamic object) is sent as <code>application/json</code> unless
/// <var>headers</var> names another <code>Content-Type</code>.
ClassMethod Call(method As %String, path As %String, scenario As %String = "", headers As %DynamicObject = "", body As %String = "", Output status As %Integer, Output answer, Output text As %String) As %Status
{
	Kill answer
	Set status = "", text = ""
	Set base = ##class(Contrast.Test.Health).Base(), hostport = $Piece(base, "/", 3)
	Set request = ##class(%Net.HttpRequest).%New()
	Set request.Server = $Piece(hostport, ":", 1)
	If $Piece(hostport, ":", 2) '= "" Set request.Port = $Piece(hostport, ":", 2)
	Set request.Timeout = 30
	Set type = "application/json"
	If $IsObject(headers) {
		Set iter = headers.%GetIterator()
		While iter.%GetNext(.name, .value) {
			If name = "cookie" {
				Do request.SetHeader("Cookie", "contrast_visitor="_value)
			} ElseIf $ZConvert(name, "L") = "content-type" {
				Set type = value
			} Else {
				Do request.SetHeader(name, value)
			}
		}
	}
	If $IsObject(body) Set body = body.%ToJSON()
	If body '= "" {
		Set request.ContentType = type
		Do request.EntityBody.Write($ZConvert(body, "O", "UTF8"))
	}
	If scenario '= "" Set path = path_$Select(path [ "?": "&", 1: "?")_"scenario="_scenario
	Set sc = request.Send(method, "/"_$Piece(base, "/", 4, *)_path)
	If $$$ISERR(sc) Quit sc
	Set response = request.HttpResponse, status = response.StatusCode
	Set name = "" For { Set name = response.GetNextHeader(name) Quit:name=""  Set answer($ZConvert(name, "U")) = response.GetHeader(name) }
	If $IsObject(response.Data) {
		Do response.Data.Rewind()
		While 'response.Data.AtEnd { Set text = text_response.Data.Read(32000) }
	} Else {
		Set text = response.Data
	}
	Set text = $ZConvert(text, "I", "UTF8")
	Quit $$$OK
}

/// Sends a request through <method>Call</method> and asserts its status and the headers every JSON answer carries.
/// Returns 1 with the parsed body when the status is <var>want</var> and the body is JSON.
Method Expect(method As %String, path As %String, headers As %DynamicObject = "", body As %String = "", want As %Integer, Output answer As %DynamicObject, Output got) As %Boolean
{
	Set answer = "", name = method_" "_path
	Set sc = ..Call(method, path, , headers, body, .status, .got, .text)
	If '$$$AssertStatusOK(sc, name) Quit 0
	If '$$$AssertEquals(status, want, name_": the status") Do $$$LogMessage($Extract(text, 1, 300)) Quit 0
	Set answer = ..Parse(text)
	If '$$$AssertTrue($IsObject(answer), name_" answers JSON") Quit 0
	Do $$$AssertEquals($ZConvert($Translate($Get(got("CONTENT-TYPE")), " "), "L"), "application/json;charset=utf-8", name_": Content-Type")
	Do $$$AssertEquals($Get(got("X-CONTENT-TYPE-OPTIONS")), "nosniff", name_": X-Content-Type-Options")
	Do $$$AssertTrue($Get(got("X-CORRELATION-ID")) '= "", name_": X-Correlation-Id")
	Quit 1
}

/// Asserts an error answer: the status, the code, a message of one sentence, the correlation id of the header and,
/// for a bad request, the field and the reason.
Method Refused(method As %String, path As %String, headers As %DynamicObject = "", body As %String = "", want As %Integer, code As %String, field As %String = "", reason As %String = "")
{
	Set name = method_" "_path_$Select(body '= "": " with body "_body, 1: "")
	If '..Expect(method, path, headers, body, want, .answer, .got) Quit
	Do $$$AssertEquals(answer.code, code, name_" answers "_code)
	Do $$$AssertEquals(answer.correlationId, $Get(got("X-CORRELATION-ID")), name_": the body's correlation id is the header's")
	Do $$$AssertTrue((answer.message '= "") && ($Extract(answer.message, *) = "."), name_": the message is a sentence")
	Do $$$AssertEquals($Get(got("CACHE-CONTROL")), "no-store", name_": no-store")
	If field '= "" {
		Set details = answer.details
		If $$$AssertTrue($IsObject(details), name_": details") {
			Do $$$AssertEquals(details.field_" "_details.reason, field_" "_reason, name_": details.field and details.reason")
		}
	}
}

/// Asserts that <var>sc</var> is a refusal of code <var>code</var>, and returns 1 then, with its details and message.
Method AssertRefusal(sc As %Status, code As %String, name As %String, Output details, Output message) As %Boolean
{
	Set details = "", message = ""
	If '$$$AssertStatusNotOK(sc, name_" is refused") Quit 0
	Set got = ##class(Contrast.Engine).ErrorCode(sc, .details, .message)
	Quit $$$AssertEquals(got, code, name_": "_code)
}

/// Writes one hand-off row of workspace <var>ws</var> in generation <var>generation</var> and <var>state</var>, with
/// <var>attempts</var> attempts made, a first attempt, a last error and a product id where the state has them, and a
/// next attempt no pass reaches.
ClassMethod Handoff(ws As %String, generation As %Integer, id As %String, state As %String, attempts As %Integer)
{
	Set now = $ZDateTime($ZTimeStamp, 3, 1, 0)
	Set row = ##class(Contrast.Data.Handoff).%New()
	Set row.workspaceId = ws, row.generation = generation, row.id = id, row.kind = "decision_issue_raise"
	Set row.state = state, row.targetGeneration = generation, row.objectType = "decision_issue"
	Set row.objectId = "di-"_generation_"-PART004-1-r1", row.payload = "{}", row.attempts = attempts
	Set row.nextAttemptAt = ..#PARKED, row.createdAt = now, row.correlationId = "c-workspace-test-000000000001"
	If state '= "queued" Set row.firstAttemptAt = now, row.claimedAt = now
	If state = "failed" Set row.lastError = "502 the product refused"
	If state = "delivered" Set row.deliveredAt = now, row.productRef = "p-"_id
	$$$ThrowOnError(row.%Save())
}

/// Every column of one hand-off row, read by SQL, as an object.
ClassMethod Row(ws As %String, id As %String) As %DynamicObject
{
	Set row = {}
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT * FROM Contrast_Data.Handoff WHERE workspaceId = ? AND id = ?", ws, id)
	If 'rs.%Next() Quit row
	Set meta = rs.%GetMetadata()
	For i = 1:1:meta.columnCount {
		Set column = meta.columns.GetAt(i).colName
		Continue:column="ID"
		Do row.%Set(column, rs.%GetData(i))
	}
	Quit row
}

/// What a call that writes nothing leaves as it was: the base workspace's revision and generation, and the rows of
/// the tables a request may write.
ClassMethod Footprint() As %String
{
	Set out = ""
	Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen("base")
	If $IsObject(row) Set out = row.generation_"."_row.revision
	For table = "Workspace", "AuditEvent", "RequestKey", "Operation", "Handoff", "Visitor" {
		Set out = out_" "_table_":"_##class(Contrast.Test.API).Count(table)
	}
	Quit out
}

/// The names of an object's fields, in order, joined by commas.
ClassMethod Keys(object As %DynamicObject) As %String
{
	Set keys = "", iter = object.%GetIterator()
	While iter.%GetNext(.key) { Set keys = keys_$Select(keys = "": "", 1: ",")_key }
	Quit keys
}

/// The JSON object of <var>text</var>, or "" when it is not one.
ClassMethod Parse(text As %String) As %DynamicObject
{
	Try { Set object = ##class(%DynamicObject).%FromJSON(text) } Catch { Set object = "" }
	Quit object
}

/// Removes a test workspace and the rows the tests wrote for it.
ClassMethod Clean(ws As %String)
{
	For table = "Handoff", "AuditEvent", "ReceiptLine", "Receipt", "PlanRun" { Do ##class(Contrast.Test.API).Delete(table, ws) }
	Do ##class(Contrast.Test.API).RemoveWorkspace(ws)
	Kill ^Contrast.Seq(ws)
}

/// On a local install whose worklist is linked, the answer carries the worklist's own sign-in: the user
/// contrast_worklist and the password the instance generated for it, with no other user's password; with
/// <code>CONTRAST_DEMO</code> 1 the answer links no worklist and carries no such sign-in.
Method TestWorklistSignIn()
{
	Set saved = ""
	Try {
		Set password = ##class(Contrast.Stage.Code).WorklistPassword()
		Quit:'$$$AssertTrue(password '= "", "the file of generated passwords holds the worklist user's password")
		If ..Expect("GET", "/workspace", , , 200, .info) {
			Do $$$AssertEquals(info.mode, "local", "a local install")
			If info.links.worklist '= "" {
				Do $$$AssertEquals(info.%GetTypeOf("worklistSignIn"), "object", "with the worklist linked, the answer carries its sign-in")
				Do $$$AssertEquals(..Keys(info.worklistSignIn), "userName,password", "its two fields")
				Do $$$AssertEquals(info.worklistSignIn.userName, "contrast_worklist", "the worklist's own user")
				Do $$$AssertTrue(info.worklistSignIn.password = password, "its password is the one the instance generated for it")
			} Else {
				Do $$$AssertEquals(info.%GetTypeOf("worklistSignIn"), "unassigned", "with no worklist linked, no sign-in")
			}
		}
		Set saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_DEMO")
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_DEMO", "1")
		Set demo = ##class(Contrast.API.Workspace).Info("base", ##class(Contrast.Workspace).Context("base"))
		Do ##class(Contrast.Test.API).RestoreSettings(saved)
		Set saved = ""
		Do $$$AssertEquals(demo.mode, "demo", "with CONTRAST_DEMO 1 the install is a demo")
		Do $$$AssertEquals(demo.links.%GetTypeOf("worklist"), "null", "the demo links no worklist")
		Do $$$AssertEquals(demo.%GetTypeOf("worklistSignIn"), "unassigned", "the demo never sends the worklist's sign-in")
		Do $$$AssertNotTrue(demo.%ToJSON() [ password, "the worklist user's password is nowhere in the demo's answer")
		Do $$$AssertNotTrue(demo.%ToJSON() [ "contrast_worklist", "nor its name")
	} Catch ex {
		Do $$$AssertFailure("TestWorklistSignIn raised " _ ex.DisplayString())
	}
	If saved '= "" Do ##class(Contrast.Test.API).RestoreSettings(saved)
}

}
