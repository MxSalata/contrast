/// The install step of Contrast's Scenario Analysis template <code>ContrastDeliveries</code>
/// (<method>Contrast.SAM.Deliveries.Template</method>), run by the product loop stage after its KPIs, its check run by
/// that stage's verify, and its removal run by the uninstall.
/// <p>The step posts the template when the product holds none; leaves it when the product's copy equals ours on every
/// member the install sets; and replaces a different copy by removing the template and its parts, then posting ours,
/// because the product refuses to change a template's transformation in place. Then it schedules the product's own
/// task that deletes old snapshots, which a fresh instance does not run. On success the marker
/// <code>^Contrast.Config("scoTemplate")</code> reads <code>verified</code>; on any failure it reads
/// <code>failed</code>, with the reason in <code>^Contrast.Config("scoTemplate", "detail")</code>, and the step still
/// returns OK: the feature that runs the template switches itself off, and the stage and the start go on without
/// it.</p>
Class Contrast.Stage.Scenario [ Abstract ]
{

/// The marker's node in <code>^Contrast.Config</code>.
Parameter MARKER = "scoTemplate";

/// The name of the scheduled task that runs the product's snapshot clean-up.
Parameter TASKNAME = "Contrast delete old snapshots";

/// The product's task class that deletes old snapshots.
Parameter TASKCLASS = "SC.Core.Tasks.DeleteOldSnapshots";

/// The time of day the task runs, in seconds after midnight (04:00).
Parameter TASKTIME = 14400;

/// The install step: posts, leaves or replaces the template, schedules the clean-up task, and sets the marker.
/// <var>detail</var> says what it did, or why the feature is off. Always returns OK.
ClassMethod Run(Output detail As %String) As %Status
{
	Set detail = "", cid = ..Cid(), ok = 0
	Try {
		Set ours = ##class(Contrast.SAM.Deliveries).Template()
		Set name = ours.%Get("name")
		Set sc = ##class(Contrast.Product.Scenario).ReadTemplate(name, cid, .httpStatus, .message, .theirs)
		If $$$ISERR(sc) {
			Set detail = "the product did not answer the read of template " _ name
			Quit
		}
		If httpStatus = 200 {
			Set difference = ..Differs(ours, theirs)
			If difference = "" {
				Set done = "template " _ name _ " already installed"
			} Else {
				Set sc = ..Replace(ours, cid, .detail)
				Quit:$$$ISERR(sc)
				Set done = "template " _ name _ " replaced (" _ difference _ ")"
			}
		} ElseIf httpStatus = 404 {
			Set sc = ##class(Contrast.Product.Scenario).PostTemplate(ours, cid, .httpStatus, .message)
			If $$$ISOK(sc) && (httpStatus = 400) {
				// Parts of an earlier template can outlive it (removing a template leaves its parts), and a post then
				// meets a name already taken: remove them and post again.
				Set sc = ..Replace(ours, cid, .detail)
				Quit:$$$ISERR(sc)
			} ElseIf $$$ISERR(sc) || (httpStatus < 200) || (httpStatus > 299) {
				Set detail = "the product refused template " _ name _ ": " _ $Select(message '= "": message, 1: "no answer")
				Quit
			}
			Set done = "template " _ name _ " posted"
		} Else {
			Set detail = "the product refused the read of template " _ name _ ": " _ message
			Quit
		}
		Set sc = ..Check(ours, cid, .detail)
		Quit:detail'=""
		Set sc = ..Schedule(.scheduled)
		If $$$ISERR(sc) {
			Set detail = "the task " _ ..#TASKNAME _ " could not be scheduled: " _ $System.Status.GetErrorText(sc)
			Quit
		}
		Set detail = done _ $Select(scheduled: ", the snapshot clean-up task scheduled", 1: ""), ok = 1
	} Catch ex {
		Set detail = "the template step met an error: " _ $System.Status.GetErrorText(ex.AsStatus())
	}
	Do ..Mark(ok, detail)
	Quit $$$OK
}

/// The check the product loop stage's verify makes: the template reads back equal to ours and the clean-up task is
/// scheduled. Sets the marker as <method>Run</method> does; <var>detail</var> is "" when both hold. Always returns OK.
ClassMethod Verify(Output detail As %String) As %Status
{
	Set detail = ""
	Try {
		Set sc = ..Check(##class(Contrast.SAM.Deliveries).Template(), ..Cid(), .detail)
		If (detail = "") && '..Scheduled() Set detail = "the task " _ ..#TASKNAME _ " is not scheduled"
	} Catch ex {
		Set detail = "the template check met an error: " _ $System.Status.GetErrorText(ex.AsStatus())
	}
	Do ..Mark(detail = "", detail)
	Quit $$$OK
}

/// The uninstall's step: every run Contrast started is cleaned up first (<method>Contrast.SAM.Runs.CleanAll</method>),
/// then the template and its parts are removed, then the clean-up task. What the product refuses is added to
/// <var>left</var> and the uninstall goes on; the runs that could not be cleaned up are counted in <var>detail</var>.
/// <var>result</var> is <code>done</code> or <code>skipped</code>.
ClassMethod Remove(cid As %String, Output result As %String, Output detail As %String, ByRef left) As %Status
{
	Set result = "skipped", detail = "no Scenario Analysis template of Contrast's"
	Set did = ""
	Try {
		Set sc = ##class(Contrast.SAM.Runs).CleanAll(.cleaned, .notCleaned)
		If $$$ISERR(sc) {
			Set left($Increment(left)) = "Scenario Analysis runs Contrast started that could not be cleaned up (" _ $Extract($System.Status.GetErrorText(sc), 1, 120) _ ")"
		}
		If +cleaned > 0 Set did = cleaned _ " " _ $Select(cleaned = 1: "run", 1: "runs") _ " cleaned up"
		// A run with nothing to hand back (refused at its start, or still going) is named, not counted as a refusal.
		If +notCleaned > 0 Set did = did _ $Select(did = "": "", 1: ", ") _ notCleaned _ " not cleaned up"
	} Catch ex {
		Set left($Increment(left)) = "Scenario Analysis runs Contrast started that could not be cleaned up (" _ $System.Status.GetErrorText(ex.AsStatus()) _ ")"
	}
	Set sc = ##class(Contrast.Product.Scenario).DeleteTemplateParts(cid, .removed)
	If $$$ISERR(sc) {
		Set left($Increment(left)) = "the Scenario Analysis template ContrastDeliveries or a part of it, whose removal the product refused (" _ $Extract($System.Status.GetErrorText(sc), 1, 120) _ ")"
	} ElseIf +removed > 0 {
		Set did = did _ $Select(did = "": "", 1: ", ") _ removed
	}
	Try {
		Set id = ..TaskId()
	} Catch ex {
		Set id = "", left($Increment(left)) = "the task " _ ..#TASKNAME _ ", which could not be read (" _ $Extract($System.Status.GetErrorText(ex.AsStatus()), 1, 120) _ ")"
	}
	If id '= "" {
		Set sc = ##class(%SYS.Task).%DeleteId(id)
		If $$$ISERR(sc) {
			Set left($Increment(left)) = "the task " _ ..#TASKNAME _ " (" _ $System.Status.GetErrorText(sc) _ ")"
		} Else {
			Set did = did _ $Select(did = "": "", 1: ", ") _ "the snapshot clean-up task removed"
		}
	}
	Kill ^Contrast.Config(..#MARKER)
	If did '= "" Set result = "done", detail = did
	Quit $$$OK
}

/// Removes the template and its parts, then posts <var>template</var>. <var>detail</var> says what failed.
ClassMethod Replace(template As %DynamicObject, cid As %String, Output detail As %String) As %Status [ Private ]
{
	Set detail = ""
	Set sc = ##class(Contrast.Product.Scenario).DeleteTemplateParts(cid, .removed)
	If $$$ISERR(sc) {
		Set detail = "the old template could not be removed: " _ $System.Status.GetErrorText(sc)
		Quit sc
	}
	Set sc = ##class(Contrast.Product.Scenario).PostTemplate(template, cid, .httpStatus, .message)
	If $$$ISERR(sc) || (httpStatus < 200) || (httpStatus > 299) {
		Set detail = "the product refused template " _ template.%Get("name") _ ": " _ $Select(message '= "": message, 1: "no answer")
		Quit $$$ERROR($$$GeneralError, detail)
	}
	Quit $$$OK
}

/// Reads the template back and compares it with <var>template</var>: <var>detail</var> is "" when equal, else why not.
ClassMethod Check(template As %DynamicObject, cid As %String, Output detail As %String) As %Status [ Private ]
{
	Set detail = "", name = template.%Get("name")
	Set sc = ##class(Contrast.Product.Scenario).ReadTemplate(name, cid, .httpStatus, .message, .theirs)
	If $$$ISERR(sc) {
		Set detail = "the product did not answer the read of template " _ name
	} ElseIf httpStatus '= 200 {
		Set detail = "the product does not hold template " _ name _ ": " _ message
	} Else {
		Set difference = ..Differs(template, theirs)
		Set:difference'="" detail = "template " _ name _ " differs in the product: " _ difference
	}
	Quit $$$OK
}

/// The first member where the product's copy <var>theirs</var> differs from <var>ours</var>, in words, or "" when
/// they are equal on every member the install sets: the name, the recommendation, each component's name and rules
/// (each rule's name, type, expression, parameters, preprocessor and call action), and which validations each
/// transformation is checked by. A member ours does not set equals one the product gives empty.
ClassMethod Differs(ours As %DynamicObject, theirs As %DynamicObject) As %String
{
	Quit:'$IsObject(theirs) "no template"
	Set difference = ""
	For key = "name", "recommendation" {
		If ..Text(ours.%Get(key)) '= ..Text(theirs.%Get(key)) Set difference = key Quit
	}
	Quit:difference'="" difference
	For part = "transformation", "validation", "impact" {
		Set a = ours.%Get(part), b = theirs.%Get(part)
		If '$IsObject(b) Set difference = part Quit
		If a.%Get("name") '= b.%Get("name") Set difference = part _ " name" Quit
		Kill have
		Set iter = ..Array(b.%Get("rules")).%GetIterator()
		While iter.%GetNext(, .rule) {
			Set:$IsObject(rule) have(rule.%Get("name")) = rule
		}
		Set count = 0, iter = ..Array(a.%Get("rules")).%GetIterator()
		While iter.%GetNext(, .rule) {
			Set count = count + 1, ruleName = rule.%Get("name")
			If '$Data(have(ruleName)) Set difference = "rule " _ ruleName _ " missing" Quit
			For member = "name", "type", "expression", "parameters", "preprocessor", "callAction" {
				Set mine = rule.%Get(member), held = have(ruleName).%Get(member)
				If $IsObject(mine) && (member = "preprocessor") {
					If '$IsObject(held) Set difference = "rule " _ ruleName _ " " _ member Quit
					Set inner = mine.%GetIterator()
					While inner.%GetNext(.k, .v) {
						If ..Text(v) '= ..Text(held.%Get(k)) Set difference = "rule " _ ruleName _ " " _ member _ " " _ k Quit
					}
					Quit:difference'=""
				} ElseIf ..Text(mine) '= ..Text(held) {
					Set difference = "rule " _ ruleName _ " " _ member
					Quit
				}
			}
			Quit:difference'=""
		}
		Quit:difference'=""
		Set held = 0, k = ""
		For {
			Set k = $Order(have(k))
			Quit:k=""
			Set held = held + 1
		}
		If held '= count Set difference = part _ " holds " _ held _ " rules, ours " _ count Quit
	}
	Quit:difference'="" difference
	Quit:..Mapping(ours)'=..Mapping(theirs) "transformationValidationRulesMapping"
	Quit ""
}

/// The mapping of transformations to validations of <var>template</var>, in one sorted string.
ClassMethod Mapping(template As %DynamicObject) As %String [ Private ]
{
	Kill map
	Set iter = ..Array(template.%Get("transformationValidationRulesMapping")).%GetIterator()
	While iter.%GetNext(, .row) {
		Continue:'$IsObject(row)
		Set map(row.%Get("transformationRuleName")) = ..Text(row.%Get("validationRuleNames"))
	}
	Set text = "", k = ""
	For {
		Set k = $Order(map(k), 1, v)
		Quit:k=""
		Set text = text _ k _ "=" _ v _ ";"
	}
	Quit text
}

/// <var>value</var> as an array; an empty array when it is not one.
ClassMethod Array(value) As %DynamicArray [ Private ]
{
	Quit $Select($IsObject(value) && value.%IsA("%DynamicArray"): value, 1: [])
}

/// <var>value</var> as text for a comparison: JSON for an object or array, else the value; an empty array is "".
ClassMethod Text(value) As %String [ Private ]
{
	Quit:'$IsObject(value) value
	Set text = value.%ToJSON()
	Quit $Select(text = "[]": "", 1: text)
}

/// Schedules the product's snapshot clean-up task daily at 04:00 in this namespace, when no task of that name exists.
/// <var>scheduled</var> is 1 when this call made it.
ClassMethod Schedule(Output scheduled As %Boolean) As %Status [ Private ]
{
	Set scheduled = 0
	Quit:..TaskId()'="" $$$OK
	Set task = ##class(%SYS.Task).%New()
	Set task.Name = ..#TASKNAME
	Set task.Description = "Contrast: deletes the old snapshots of Scenario Analysis runs"
	Set task.NameSpace = $Namespace
	Set task.TaskClass = ..#TASKCLASS
	Set task.TimePeriod = 0
	Set task.TimePeriodEvery = 1
	Set task.DailyFrequency = 0
	Set task.DailyStartTime = ..#TASKTIME
	Set sc = task.%Save()
	Set:$$$ISOK(sc) scheduled = 1
	Quit sc
}

/// Whether the clean-up task is scheduled.
ClassMethod Scheduled() As %Boolean
{
	Quit ..TaskId() '= ""
}

/// The id of the clean-up task, or "". A read that fails throws, so it is never taken for a task that is absent and
/// a second task is never scheduled.
ClassMethod TaskId() As %String
{
	Set id = ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT ID FROM %SYS.Task WHERE Name = ?", ..#TASKNAME)
	Set:rs.%Next() id = rs.%GetData(1)
	If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$SQLError, rs.%SQLCODE, rs.%Message))
	Quit id
}

/// Sets the marker: <code>verified</code> when <var>ok</var>, else <code>failed</code> with <var>detail</var> kept, and
/// one warning line.
ClassMethod Mark(ok As %Boolean, detail As %String) As %Status [ Private ]
{
	If ok {
		Set ^Contrast.Config(..#MARKER) = "verified"
		Kill ^Contrast.Config(..#MARKER, "detail")
	} Else {
		Set ^Contrast.Config(..#MARKER) = "failed"
		Set ^Contrast.Config(..#MARKER, "detail") = detail
		// The detail may hold the product's own words, which a log line never carries.
		Do ##class(Contrast.Log).Write("warn", "sco_template", "the Scenario Analysis template is not installed and checked: trying deliveries in the product is off")
	}
	Quit $$$OK
}

/// A correlation id for the step's product calls.
ClassMethod Cid() As %String [ Private ]
{
	Quit "c-" _ $ZConvert(##class(%xsd.hexBinary).LogicalToXSD($System.Encryption.GenCryptRand(12)), "L")
}

}
