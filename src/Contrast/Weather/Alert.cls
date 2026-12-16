/// The humidity alert: the one decision issue a damp spell raises in the base workspace, and the value the warehouse
/// location's <code>contrastHumidityAlert</code> flag should hold.
/// <p><method>Raise</method> runs at the end of every weather pass, and right after a reset of the base workspace. It
/// writes our own rows only, under the base workspace's lock and in one transaction, and never calls the product: the
/// hand-offs it writes do that later. One spell raises one issue in each base generation, so after a reset of the base
/// workspace a spell still active is raised again under the new generation, by the reset itself. While a humidity issue
/// of the current generation is still open, a newer spell waits behind it and is raised by the first pass after that
/// issue is final. A failed issue counts as open: it is shown failed until it is tried again
/// (<method>Contrast.Weather.Callbacks:Reopen</method>), and the spell behind it waits for that.</p>
Class Contrast.Weather.Alert [ Abstract ]
{

/// The decision issue states after which a humidity issue is final.
Parameter FINALSTATES = ",decided,superseded,cancelled,";

/// The issue's options, as letters: A is <code>inspect</code>, B <code>dismiss</code>.
Parameter OPTIONS = "A,B";

/// The option the rules pick for every humidity issue, the first of its two; it is never shown.
Parameter RULESPICK = "inspect";

/// The route a humidity issue is raised by now: <code>api</code> when <code>CONTRAST_HUMIDITY_ROUTE</code> or
/// <code>CONTRAST_ISSUE_ROUTE</code> says <code>api</code>, else <code>kpi</code>, the product's own damp spell KPI.
ClassMethod RouteInForce() As %String
{
	If ##class(Contrast.Setup).Setting("CONTRAST_HUMIDITY_ROUTE") = "api" Quit "api"
	If ##class(Contrast.Setup).Setting("CONTRAST_ISSUE_ROUTE") = "api" Quit "api"
	Quit "kpi"
}

/// Raises the humidity decision issue of the newest active damp spell of the source in use, in the base workspace's
/// current generation, if it has none yet. Under the base workspace's lock and in one transaction it writes the
/// decision issue <code>dh-&lt;generation&gt;-&lt;episode id&gt;</code> (state <code>raising</code>, evidence
/// revision 1, options <code>A,B</code>), its analysis operation (<code>pending</code>), the hand-off
/// <code>humidity_flag_sync</code> for the warehouse location whenever the route in force is <code>kpi</code>, the
/// hand-off <code>humidity_issue_raise</code> when the issue's own route is <code>api</code>, and the audit
/// <code>decision_issue_raised</code>.
/// <p>The issue's route is <code>kpi</code> when the route in force is <code>kpi</code> and the product has not yet
/// raised a damp spell issue for the location (<code>^Contrast.KpiIssued("Location", location)</code> not set);
/// otherwise <code>api</code>, with its product uid <code>CONTRAST-H-&lt;installation id&gt;-&lt;generation&gt;-&lt;episode
/// id&gt;</code>.</p>
/// <p><var>outcome</var>: <code>raised</code>, with <var>decisionIssueId</var> the new row's id;
/// <code>queued</code>, when another humidity issue of the generation is still open, so the spell waits behind it;
/// <code>none</code>, when there is no active spell, no base workspace, or the spell's issue exists already;
/// <code>busy</code>, when the base workspace's lock was not granted, so the next pass tries again. An error status
/// only for a fault of ours, with nothing written.</p>
ClassMethod Raise(correlationId As %String, Output decisionIssueId As %String, Output outcome As %String) As %Status
{
	Set decisionIssueId = "", outcome = ""
	If $TLevel > 0 Quit $$$ERROR($$$GeneralError, "the humidity alert is not raised inside a transaction ($TLEVEL "_$TLevel_")")
	If correlationId = "" Set correlationId = ##class(Contrast.API.Errors).NewCid()
	Set sc = $$$OK, locked = 0
	Try {
		Set episodeId = ##class(Contrast.Weather.Episodes).Newest(##class(Contrast.Weather.Status).SourceInUse())
		Set episode = $Select(episodeId = "": "", 1: ##class(Contrast.Data.ExposureEpisode).KeyIdxOpen(episodeId, 0))
		If '$IsObject(episode) || (episode.state '= "active") Set outcome = "none" Quit
		If '##class(Contrast.Workspace).Lock("base", .generation) Set outcome = "busy" Quit
		Set locked = 1
		If generation = "" Set outcome = "none" Quit
		Set id = "dh-"_generation_"-"_episodeId
		If ##class(Contrast.Data.DecisionIssue).KeyIdxExists("base", id) Set outcome = "none" Quit
		Set open = ..OpenIssue("base", generation)
		If open '= "" {
			Set outcome = "queued"
			Do ##class(Contrast.Log).Write("info", "humidity_alert_queued", episodeId_" waits behind the open humidity issue "_open, correlationId, "base", generation)
			Quit
		}
		Set location = ##class(Contrast.Setup).Setting("CONTRAST_LOCATION_ID")
		Set inForce = ..RouteInForce()
		Set route = $Select((inForce = "kpi") && '$Data(^Contrast.KpiIssued("Location", location)): "kpi", 1: "api")
		Set now = $ZDateTime($ZTimeStamp, 3, 1, 0)
		TStart
		Set row = ##class(Contrast.Data.DecisionIssue).%New()
		Set row.workspaceId = "base", row.generation = generation, row.id = id
		Set row.subjectKind = "humidity", row.episodeId = episodeId, row.evidenceRevision = 1
		Set row.route = route, row.simulated = 0, row.state = "raising"
		Set row.decisionDigest = ..Digest(episode)
		If route = "api" Set row.productIssueUid = ..IssueUid(generation, episodeId)
		Set row.legalOptions = ..#OPTIONS, row.rulesPick = ..#RULESPICK
		Set row.raisedAt = now, row.correlationId = correlationId
		Set operationId = ""
		$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation("base", generation, .operationId, "analysis", "decision_issue", id, "pending", correlationId))
		Set row.analysisOperationId = operationId
		$$$ThrowOnError(row.%Save())
		If inForce = "kpi" Do ##class(Contrast.Handoff).Enqueue("base", generation, "humidity_flag_sync", "product_location", location, {}, correlationId)
		If route = "api" Do ##class(Contrast.Handoff).Enqueue("base", generation, "humidity_issue_raise", "decision_issue", id, {}, correlationId)
		$$$ThrowOnError(##class(Contrast.Engine).Audit("base", generation, "decision_issue_raised", "system", correlationId, "decision_issue", id, {"decisionIssueId": (id), "episodeId": (episodeId), "route": (route)}))
		TCommit
		Set decisionIssueId = id, outcome = "raised"
		Do ##class(Contrast.Log).Write("info", "humidity_alert_raised", id_" raised by route "_route, correlationId, "base", generation)
	} Catch ex {
		Set sc = ex.AsStatus(), decisionIssueId = "", outcome = ""
	}
	While $TLevel > 0 { TRollback 1 }
	If locked Do ##class(Contrast.Workspace).Unlock("base")
	Quit sc
}

/// The value the flag <code>contrastHumidityAlert</code> of location <var>locationId</var> should hold now: 1 while a
/// humidity decision issue of the base workspace's current generation is neither decided nor cancelled, else 0. Only
/// the warehouse location (<code>CONTRAST_LOCATION_ID</code>) has damp spells, so any other location reads 0.
ClassMethod Wanted(locationId As %String) As %Boolean
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT generation FROM Contrast_Data.Workspace WHERE id = 'base'")
	If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "the base workspace was not read: SQLCODE "_rs.%SQLCODE))
	If 'rs.%Next() Quit 0
	Quit ..WantedIn("base", rs.%GetData(1), locationId)
}

/// <method>Wanted</method> for the humidity decision issues of workspace <var>workspaceId</var> in generation
/// <var>generation</var>, as a flag sync of that workspace reads it.
ClassMethod WantedIn(workspaceId As %String, generation As %Integer, locationId As %String) As %Boolean
{
	If locationId '= ##class(Contrast.Setup).Setting("CONTRAST_LOCATION_ID") Quit 0
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND generation = ? AND subjectKind = 'humidity' AND state NOT IN ('decided', 'cancelled', 'superseded')", workspaceId, generation)
	If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "the humidity decision issues were not read: SQLCODE "_rs.%SQLCODE))
	Quit rs.%Next() && (rs.%GetData(1) > 0)
}

/// The id of a humidity decision issue of <var>workspaceId</var> in <var>generation</var> that is not final, "" when
/// there is none.
ClassMethod OpenIssue(workspaceId As %String, generation As %Integer) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 id FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND generation = ? AND subjectKind = 'humidity' AND state NOT IN ('decided', 'cancelled', 'superseded') ORDER BY raisedAt", workspaceId, generation)
	If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "the humidity decision issues were not read: SQLCODE "_rs.%SQLCODE))
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// The product uid of the humidity issue of episode <var>episodeId</var> raised through the issue API in base
/// generation <var>generation</var>: <code>CONTRAST-H-</code>, the installation id, the generation and the episode id,
/// joined by hyphens. A second installation on the same instance never meets the first one's issues.
ClassMethod IssueUid(generation As %Integer, episodeId As %String) As %String
{
	Quit "CONTRAST-H-"_$Get(^Contrast.Config("installationId"))_"-"_generation_"-"_episodeId
}

/// Moves the humidity decision issue <var>decisionIssueId</var> of the base workspace <var>workspaceId</var> to the
/// issue API's route when
/// the product's damp spell KPI will not raise an issue for it: the product holds only closed damp spell issues for
/// the location, and it raises no second one for a record that has had one. Under the workspace's lock and in one
/// transaction: <code>^Contrast.KpiIssued("Location", location)</code> set to <var>kpiIssueUid</var>, the row's route
/// <code>api</code> with its product uid, and its <code>humidity_issue_raise</code>. Only a row still
/// <code>raising</code> by route <code>kpi</code>, with no product issue, of the current generation, is moved.
/// <var>outcome</var>: <code>moved</code>, <code>unchanged</code> or <code>busy</code>.
ClassMethod ToIssueApi(workspaceId As %String, decisionIssueId As %String, kpiIssueUid As %String, correlationId As %String, Output outcome As %String) As %Status
{
	Set outcome = ""
	If $TLevel > 0 Quit $$$ERROR($$$GeneralError, "a humidity issue's route is not moved inside a transaction ($TLEVEL "_$TLevel_")")
	If '##class(Contrast.Workspace).Lock(workspaceId, .generation) Set outcome = "busy" Quit $$$OK
	Set sc = $$$OK
	Try {
		Set location = ##class(Contrast.Setup).Setting("CONTRAST_LOCATION_ID")
		Set row = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen(workspaceId, decisionIssueId, 4)
		If '$IsObject(row) || (row.generation '= generation) || (row.subjectKind '= "humidity") || (row.state '= "raising") || (row.route '= "kpi") || (row.productIssueUid '= "") {
			Set outcome = "unchanged"
			Quit
		}
		TStart
		Set ^Contrast.KpiIssued("Location", location) = kpiIssueUid
		Set row.route = "api", row.productIssueUid = ..IssueUid(generation, row.episodeId)
		$$$ThrowOnError(row.%Save())
		Do ##class(Contrast.Handoff).Enqueue(workspaceId, generation, "humidity_issue_raise", "decision_issue", row.id, {}, correlationId)
		TCommit
		Set outcome = "moved"
		Do ##class(Contrast.Log).Write("info", "humidity_alert_rerouted", row.id_" raised through the issue API: the location's damp spell issue "_kpiIssueUid_" is closed", correlationId, workspaceId, generation)
	} Catch ex {
		Set sc = ex.AsStatus(), outcome = ""
	}
	While $TLevel > 0 { TRollback 1 }
	Do ##class(Contrast.Workspace).Unlock(workspaceId)
	Quit sc
}

/// The decision digest of a humidity issue. Its evidence is the spell itself and never changes revision, so the
/// digest is SHA-256, in lower-case hexadecimal, over the episode id, its source, its first hour, and the threshold
/// and minimum hours it was found under.
ClassMethod Digest(episode As Contrast.Data.ExposureEpisode) As %String
{
	Set text = "humidity|"_episode.id_"|"_episode.source_"|"_episode.firstHourAt_"|"_episode.thresholdPct_"|"_episode.minHours
	Quit $ZConvert(##class(%xsd.hexBinary).LogicalToXSD($System.Encryption.SHAHash(256, $ZConvert(text, "O", "UTF8"))), "L")
}

}
