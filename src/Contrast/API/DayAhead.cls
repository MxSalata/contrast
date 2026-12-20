/// <code>GET /days/next</code> of <code>/contrast/api/v1</code>: the next working day, previewed. The plan is worked out
/// for the planning date and for the next working day from the same data, with nothing received in between, and the two
/// are set side by side: the orders due on each day, ready and short, and the orders ready today that would be short by
/// then, with the ingredients that stop them. It answers what waiting a day costs.
/// <p>It is a look. Nothing is recorded: no plan is published, no audit row is written, the planning date stays as it
/// is and the board keeps its day (<method>Contrast.Engine:DayAhead</method>). The answer names the plan it was worked
/// out on.</p>
Class Contrast.API.DayAhead [ Abstract ]
{

/// <code>GET /days/next</code> (<code>getDayAhead</code>). Query: <code>scenario</code> only.
/// <p>Answers <code>200 {"context", "today", "next", "becomeShort", "recorded"}</code>: each day
/// <code>{"date", "due", "ready", "short", "noLastingStock", "released"}</code> in orders, and
/// <code>becomeShort {"orders", "orderIds", "parts"}</code>; <code>recorded</code> is always false.
/// <code>400 bad_request</code> names a query parameter that is not <code>scenario</code>; <code>409
/// plan_changed</code> with <code>details.currentPlanId</code> when the plan changed twice while the answer was
/// worked out; <code>503 not_ready</code>, and the errors of the engine. The answer depends on the plan and the data, so
/// the tag covers the whole body.</p>
ClassMethod getDayAhead() As %Status
{
	If '##class(Contrast.Workspace).Resolve(0, .ws, .body, 0) Quit $$$OK
	If '..OnlyScenario() Quit $$$OK
	If '##class(Contrast.Workspace).Guard("data,python,plan", ws) Quit $$$OK
	Set context = ##class(Contrast.Workspace).Context(ws.workspaceId)
	If '$IsObject(context) Quit ##class(Contrast.API.Errors).Send("not_ready", {"failedChecks": ["plan"]})
	Set sc = $$$OK, answer = ""
	Try {
		// Given only on a context that still holds once the answer is built, as the last day's readings are.
		For attempt = 1, 2 {
			If attempt = 2 Set context = ##class(Contrast.Workspace).Context(ws.workspaceId) Quit:'$IsObject(context)
			Set result = ##class(Contrast.Engine).DayAhead(ws.workspaceId, ws.generation)
			Set built = {}
			Do built.%Set("context", context)
			Do built.%Set("today", result.today), built.%Set("next", result.next)
			Do built.%Set("becomeShort", result.becomeShort)
			Do built.%Set("recorded", 0, "boolean")
			If ##class(Contrast.Evidence).Unchanged(ws.workspaceId, context) Set answer = built Quit
		}
		If '$IsObject(answer) {
			Set now = ##class(Contrast.Workspace).Context(ws.workspaceId)
			$$$ThrowStatus(##class(Contrast.Engine).Error("plan_changed", {"currentPlanId": ($Select($IsObject(now): now.planId, 1: ""))}, "the plan changed twice while the answer was built"))
		}
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	If $$$ISERR(sc) Quit ##class(Contrast.Engine).SendError(sc)
	Set json = answer.%ToJSON()
	Set tag = ##class(Contrast.API.Board).Tag(answer.context, json)
	Do ##class(Contrast.API.Errors).Put("Cache-Control", "private, no-cache")
	Do ##class(Contrast.API.Errors).Put("ETag", tag)
	If ##class(Contrast.API.Health).Matches($Get(%request.CgiEnvs("HTTP_IF_NONE_MATCH")), tag) {
		Set %response.Status = "304 Not Modified"
		Quit $$$OK
	}
	Write json
	Quit $$$OK
}

/// Whether the request's only query parameter, if any, is <code>scenario</code>, given once. Otherwise it has answered
/// <code>400 bad_request</code> naming the parameter.
ClassMethod OnlyScenario() As %Boolean [ Private ]
{
	Set name = ""
	For {
		Set name = $Order(%request.Data(name))
		If name = "" Quit
		If name '= "scenario" Quit
		If $Order(%request.Data(name, 1)) '= "" Quit
	}
	If name = "" Quit 1
	Do ##class(Contrast.API.Errors).Send("bad_request", {"field": (name), "reason": ($Select(name = "scenario": "malformed", 1: "unknown"))})
	Quit 0
}

}
