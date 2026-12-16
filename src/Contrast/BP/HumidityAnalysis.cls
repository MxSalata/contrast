/// The production item that analyses a damp spell at the warehouse for the product and asks a person to decide
/// whether the stock that may have been exposed is inspected.
/// <p>The product starts it for each humidity issue: an issue Contrast raises names this item as its process, and the
/// damp-spell KPI names it as its analysis service. It opens the product's analysis record, asks
/// <class>Contrast.Weather.Callbacks</class> at each step whether the alert is still wanted, passing at the first step
/// the issue's own fields so that a KPI issue can be linked to the alert waiting for it, writes the product's analysis
/// with the two options as scenarios, A to inspect and B not to, then sends one decision task in role
/// <code>ContrastInspection</code> and waits for the answer. That task is the first task the process sends, so the
/// product's issue names it as its workflow task. The decision is made on Contrast's page: the task records that a
/// decision waits and says where it is made, and it offers no actions of its own; the choice made on the page comes
/// back as its letter when Contrast completes the task. Any other answer given in the product's worklist (the
/// worklist's own <code>Approve</code>) is not a choice: the process asks Contrast to record the alert failed, with a
/// sentence that says decisions are made on Contrast's page and that a retry opens a new task.</p>
/// <p>When the answer is A, the process first asks <parameter>INSPECTOR</parameter> for one inspection task, with the
/// same key in its subject and the actions <code>Done,Withdrawn</code>: that process sends it to a role of its own and
/// records its answer, and this one does not wait for it. Then, for A or B, the process reports the action to the product and hands
/// the choice to Contrast, and nothing follows. When the product's status call for that action fails, the choice is not
/// handed over: the process asks Contrast to record the failure with the product's message, so a choice made in the
/// product's worklist, which no hand-off follows, does not leave the alert awaiting a decision. When the workspace stays
/// busy through every attempt of that last step, the choice or its failed action is kept in
/// <code>^Contrast.KeptChoice</code>, and the hand-off worker records it at its next pass by the very callback the
/// process would have called; one line names the alert and the choice. When Contrast answered
/// <code>stop</code> once the task was made, the action is still reported to the product, which waits for it to close
/// its issue, but no inspection task is sent and the choice is not handed to Contrast.</p>
/// <p>Each step's answer from Contrast is <code>go</code> (carry on), <code>stop</code> (the alert is no longer wanted:
/// the process records no action in the product and ends, with no task) or <code>retry</code> (the workspace was busy:
/// wait a second and ask again, at most ten times, then treat it as <code>stop</code> and write an error line). At the
/// first step Contrast may also answer <code>done</code>: this is a second delivery of an analysis whose decision task
/// was already made, so the process ends at once and writes nothing, neither scenarios nor no action. A fault
/// while the evidence, the analysis or the task is being made is reported to Contrast, which marks the decision failed.
/// When the product closes the issue while the task is open, the task is answered <code>Cancelled</code> and the
/// process ends without a call.</p>
/// <p>Contrast's answers come from the class methods of <parameter>CALLBACKS</parameter>.</p>
Class Contrast.BP.HumidityAnalysis Extends Ens.BusinessProcessBPL
{

/// The class whose class methods answer each step: <method>BeginAnalysis</method>, <method>PrepareEvidence</method>,
/// <method>AnalysisText</method>, <method>ReadyForTask</method>, <method>TaskCreated</method>,
/// <method>InspectionTask</method>, <method>DecisionCompleted</method> and <method>AnalysisFailed</method>, each taking
/// the issue's uid first.
Parameter CALLBACKS = "Contrast.Weather.Callbacks";

/// The production item of the humidity decision tasks; its name is their workflow role.
Parameter INSPECTION = "ContrastInspection";

/// The production item that sends each inspection task and records its answer.
Parameter INSPECTOR = "Contrast.BP.InspectionProcess";

/// How many times a step is asked again while the workspace stays busy, one second apart.
Parameter RETRIES = 10;

/// The process, step by step.
XData BPL [ XMLNamespace = "http://www.intersystems.com/bpl" ]
{
<process language='objectscript' request='SC.Core.BP.Message.IssueAnalysisRequest' contextsuperclass='SC.Core.BP.IssueContext' height='2000' width='2000' >
<context>
<property name='issueUid' type='%String' instantiate='0' >
<parameters>
<parameter name='MAXLEN'  value='200' />
</parameters>
</property>
<property name='step' type='%String' instantiate='0' >
<parameters>
<parameter name='MAXLEN'  value='50' />
</parameters>
</property>
<property name='answer' type='%String' instantiate='0' >
<parameters>
<parameter name='MAXLEN'  value='10' />
</parameters>
</property>
<property name='workspaceId' type='%String' instantiate='0' >
<parameters>
<parameter name='MAXLEN'  value='100' />
</parameters>
</property>
<property name='generation' type='%Integer' instantiate='0' />
<property name='decisionIssueId' type='%String' instantiate='0' >
<parameters>
<parameter name='MAXLEN'  value='100' />
</parameters>
</property>
<property name='episodeId' type='%String' instantiate='0' >
<parameters>
<parameter name='MAXLEN'  value='100' />
</parameters>
</property>
<property name='evidenceRevision' type='%Integer' instantiate='0' />
<property name='subject' type='%String' instantiate='0' >
<parameters>
<parameter name='MAXLEN'  value='255' />
</parameters>
</property>
<property name='actions' type='%String' instantiate='0' >
<parameters>
<parameter name='MAXLEN'  value='100' />
</parameters>
</property>
<property name='message' type='%String' instantiate='0' >
<parameters>
<parameter name='MAXLEN'  value='' />
</parameters>
</property>
<property name='afterTask' type='%String' instantiate='0' >
<parameters>
<parameter name='MAXLEN'  value='10' />
</parameters>
</property>
<property name='letter' type='%String' instantiate='0' >
<parameters>
<parameter name='MAXLEN'  value='50' />
</parameters>
</property>
<property name='inspectionSubject' type='%String' instantiate='0' >
<parameters>
<parameter name='MAXLEN'  value='255' />
</parameters>
</property>
<property name='inspectionActions' type='%String' instantiate='0' >
<parameters>
<parameter name='MAXLEN'  value='100' />
</parameters>
</property>
<property name='inspectionMessage' type='%String' instantiate='0' >
<parameters>
<parameter name='MAXLEN'  value='' />
</parameters>
</property>
<property name='failure' type='%String' instantiate='0' >
<parameters>
<parameter name='MAXLEN'  value='500' />
</parameters>
</property>
</context>
<sequence>
<code name='Open the analysis record' >
<![CDATA[ Set context.issueUid = request.issueId, context.issueId = request.issueId
 Set context.analysis = ##class(SC.Core.Data.Internal.IssueAnalysis).%OpenId(request.issueAnalysisId)
 Set context.answer = $Select($IsObject(context.analysis): "go", 1: "end")]]>
</code>
<if name='Analysis record found?' condition='context.answer="go"' >
<true>
<code name='Begin the analysis' >
<![CDATA[ Set context.answer = process.Ask("begin", context)]]>
</code>
<if name='Begun?' condition='context.answer="go"' >
<true>
<scope name='Build the decision' >
<code name='Read the damp spell' >
<![CDATA[ Set context.answer = process.Ask("evidence", context)]]>
</code>
<if name='Evidence read?' condition='context.answer="go"' >
<true>
<code name='Write the analysis and its scenarios' >
<![CDATA[ Set context.answer = process.Ask("analysis", context)]]>
</code>
</true>
</if>
<if name='Analysis written?' condition='context.answer="go"' >
<true>
<code name='Ready for the task?' >
<![CDATA[ Set context.answer = process.Ask("ready", context)]]>
</code>
</true>
</if>
<if name='Send the task?' condition='context.answer="go"' >
<true>
<call name='Ask for the decision' target='ContrastInspection' async='1' >
<request type='EnsLib.Workflow.TaskRequest' >
<assign property="callrequest.%Subject" value="context.subject" action="set" />
<assign property="callrequest.%Actions" value='""' action="set" />
<assign property="callrequest.%Message" value="context.message" action="set" />
</request>
<response type='EnsLib.Workflow.TaskResponse' >
<assign property="context.letter" value="callresponse.%Action" action="set" />
</response>
</call>
<code name='Task created' >
<![CDATA[ Set context.afterTask = process.Ask("created", context)]]>
</code>
</true>
<false>
<code name='No action' >
<![CDATA[ Do process.NoAction(context)]]>
</code>
</false>
</if>
<faulthandlers>
<catchall name='Fault while building the decision' >
<code name='Report the fault' >
<![CDATA[ Do process.Failed(context)]]>
</code>
</catchall>
</faulthandlers>
</scope>
<if name='Task sent?' condition='context.afterTask&apos;=""' >
<true>
<sync name='Wait for the choice' calls='Ask for the decision' type='all' />
<if name='A choice to record?' condition='process.IsChoice(context)' >
<true>
<code name='Send the inspection task, report the action and hand over the choice' >
<![CDATA[ Do process.Record(context)]]>
</code>
</true>
<false>
<code name='An answer given in the worklist' >
<![CDATA[ Do process.NotAChoice(context)]]>
</code>
</false>
</if>
</true>
</if>
</true>
<false>
<code name='Not begun' >
<![CDATA[ Do:context.answer'="done" process.NoAction(context)]]>
</code>
</false>
</if>
</true>
</if>
</sequence>
</process>
}

/// Asks Contrast at one step and returns its answer: <code>go</code>, <code>stop</code>, or <code>done</code> (at the
/// first step, for a second delivery). While the answer is <code>retry</code> it waits a second and asks again, at
/// most <parameter>RETRIES</parameter> times; still <code>retry</code> after that, it returns <code>busy</code>,
/// which every step treats as <code>stop</code>, and writes one error line, event <code>analysis_busy</code>. Any
/// other answer counts as <code>stop</code> and writes one error line, event <code>analysis_unknown_answer</code>. A
/// fault of the step is thrown, so the process reports it.
Method Ask(step As %String, context As Ens.BP.Context) As %String
{
	Set context.step = step
	For try = 0:1:..#RETRIES {
		Hang:try>0 1
		Set answer = ..Once(step, context)
		Quit:answer'="retry"
	}
	If answer = "retry" {
		Do ##class(Contrast.Log).Write("error", "analysis_busy", "The humidity analysis gave up " _ ..StepPhrase(step) _ " after asking " _ (..#RETRIES + 1) _ " times: the workspace stayed busy.", "", context.workspaceId, context.generation)
		Set answer = "busy"
	} ElseIf (answer '= "go") && (answer '= "stop") && (answer '= "done") {
		Do ##class(Contrast.Log).Write("error", "analysis_unknown_answer", "The humidity analysis stopped " _ ..StepPhrase(step) _ ": Contrast gave an answer it does not know.", "", context.workspaceId, context.generation)
		Set answer = "stop"
	}
	Quit answer
}

/// The words a sentence uses for <var>step</var>, so no sentence names a step by its code word.
ClassMethod StepPhrase(step As %String) As %String
{
	Quit $Case(step, "begin": "while opening the analysis", "evidence": "while reading the damp spell", "analysis": "while writing the product's analysis", "ready": "while preparing the decision task", "created": "after the decision task was sent", "inspection": "while preparing the inspection task", "decided": "while handing over the choice", "failed": "while reporting a failure", : "while analysing the damp spell")
}

/// One call of a step. At step <code>begin</code> the issue's own fields go with its uid. At step
/// <code>analysis</code> a <code>go</code> also writes the product's analysis: severity, urgency, root cause and
/// impact, and one scenario per option in letter order.
Method Once(step As %String, context As Ens.BP.Context) As %String
{
	Set uid = context.issueUid, callbacks = ..#CALLBACKS
	If step = "begin" {
		Set issue = context.issue, (type, id, trigger, object, status) = ""
		If $IsObject(issue) Set type = issue.impactedObjectType, id = issue.impactedObjectId, trigger = issue.triggerType, object = issue.triggerObjectId, status = issue.status
		Set answer = $ClassMethod(callbacks, "BeginAnalysis", uid, type, id, trigger, object, status, .workspaceId, .generation, .decisionIssueId, .episodeId, .evidenceRevision)
		If answer = "go" {
			Set context.workspaceId = workspaceId, context.generation = generation, context.decisionIssueId = decisionIssueId
			Set context.episodeId = episodeId, context.evidenceRevision = evidenceRevision
		}
		Quit answer
	}
	If step = "evidence" {
		Quit $ClassMethod(callbacks, "PrepareEvidence", uid, context.evidenceRevision, .bundleHash)
	}
	If step = "analysis" {
		Set answer = $ClassMethod(callbacks, "AnalysisText", uid, .analysis)
		Do:answer="go" ..WriteAnalysis(context, analysis)
		Quit answer
	}
	If step = "ready" {
		Set answer = $ClassMethod(callbacks, "ReadyForTask", uid, .subject, .actions, .message)
		If answer = "go" {
			Set context.subject = subject, context.actions = actions, context.message = message
		}
		Quit answer
	}
	If step = "created" {
		Quit $ClassMethod(callbacks, "TaskCreated", uid)
	}
	If step = "inspection" {
		Set answer = $ClassMethod(callbacks, "InspectionTask", uid, .subject, .actions, .message)
		If answer = "go" {
			Set context.inspectionSubject = subject, context.inspectionActions = actions, context.inspectionMessage = message
		}
		Quit answer
	}
	If step = "decided" {
		Quit $ClassMethod(callbacks, "DecisionCompleted", uid, context.letter)
	}
	If step = "failed" {
		Quit $ClassMethod(callbacks, "AnalysisFailed", uid, context.failure)
	}
	$$$ThrowStatus($$$ERROR($$$GeneralError, "no such step: " _ step))
}

/// Writes the product's analysis record from <var>analysis</var>, the object Contrast's analysis text gives:
/// <code>{severity, urgency, rootCause, impact, scenarios: [{letter, optionId, title, description, recommended}]}</code>.
/// The options in the product are the scenarios' letters, so a choice comes back by its letter.
Method WriteAnalysis(context As Ens.BP.Context, analysis As %DynamicObject)
{
	If '$IsObject(analysis) || '$IsObject(analysis.scenarios) {
		$$$ThrowStatus($$$ERROR($$$GeneralError, "The analysis text has no scenarios."))
	}
	Set record = context.analysis
	Set record.severity = analysis.severity, record.urgency = analysis.urgency
	Set record.rootCauseAnalysis = analysis.rootCause, record.impactAnalysis = analysis.impact
	Set iterator = analysis.scenarios.%GetIterator()
	While iterator.%GetNext(, .scenario) {
		$$$ThrowOnError(context.createNewScenario())
		Set option = context.newScenario
		Set option.optionNumber = scenario.letter, option.optionName = scenario.title
		Set option.description = scenario.description, option.supportingData = scenario.optionId
		Set option.recommended = ''scenario.recommended
		Set:option.recommended record.recommendation = scenario.title
		$$$ThrowOnError(context.addScenarioToAnalysis())
	}
	$$$ThrowOnError(context.saveWorkflowAnalysisToIssue())
}

/// Records no action in the product's analysis record and ends: the alert is no longer wanted, so no task is sent.
Method NoAction(context As Ens.BP.Context)
{
	Set record = context.analysis
	Quit:'$IsObject(record)
	Set record.resolution = "noAction"
	Set sc = context.saveAnalysisToIssue()
	If $$$ISERR(sc) {
		Do ##class(Contrast.Log).Write("warn", "analysis_no_action", "The humidity analysis could not record no action in the product's analysis record.", "", context.workspaceId, context.generation)
	}
}

/// After a fault while the decision was being built: tells Contrast, which marks the decision failed.
Method Failed(context As Ens.BP.Context)
{
	Set step = context.step
	Set context.failure = ..FailureText(context, step)
	Try {
		Do ..Ask("failed", context)
	} Catch ex {
		Do ##class(Contrast.Log).Write("error", "analysis_failed", context.failure _ " Contrast could not be told: its callback failed too.", "", context.workspaceId, context.generation)
	}
	Set context.step = step
}

/// The sentence a fault is reported with, in our own words: what the process was doing and the error codes, never the
/// error's text.
Method FailureText(context As Ens.BP.Context, step As %String = "") As %String
{
	Set:step="" step = context.step
	Set codes = ""
	Try {
		Set:context.%LastError'="" codes = $System.Status.GetErrorCodes(context.%LastError)
	} Catch {
	}
	Quit "The humidity analysis failed " _ ..StepPhrase(step) _ $Select(codes '= "": " (error " _ codes _ ")", 1: "") _ "."
}

/// Whether the task's answer is a choice: A or B, one of the task's own letters. <code>Cancelled</code>, the answer
/// when the product closed the issue or the task was ended, is not.
Method IsChoice(context As Ens.BP.Context) As %Boolean
{
	Quit (context.letter '= "") && ''$ListFind($ListFromString(context.actions), context.letter)
}

/// After an answer of the task that is not a choice of ours: one given in the product's worklist, such as its own
/// <code>Approve</code>, which the decision task shows although it offers no actions. Contrast is asked to record the
/// alert failed, as a worklist answer the product refuses is, so the page offers to try again; an answer
/// <code>Cancelled</code> (the product closed the issue, or Contrast cancelled the task) or none, and a task made after
/// Contrast answered <code>stop</code>, record nothing.
Method NotAChoice(context As Ens.BP.Context)
{
	Quit:(context.letter = "")||(context.letter = "Cancelled")||(context.afterTask '= "go")
	Do ##class(Contrast.Log).Write("warn", "worklist_answer", "The decision task of " _ context.decisionIssueId _ " was answered " _ $Extract(context.letter, 1, 50) _ " in the product's worklist, which is not a choice; Contrast records the alert failed.", "", context.workspaceId, context.generation)
	Set context.failure = "The decision task was answered in the product's worklist, which offers no choice of Contrast's."
	Try {
		Do:..Ask("failed", context)="busy" ..Keep(context, "failed")
	} Catch ex {
		Do ##class(Contrast.Log).Write("error", "analysis_failed", "The worklist's answer to the decision task of " _ context.decisionIssueId _ " could not be recorded: Contrast's callback failed too.", "", context.workspaceId, context.generation)
	}
}

/// After the choice: for A, the inspection task first; then the action reported to the product, which closes the
/// issue, then the choice handed to Contrast, unless Contrast answered <code>stop</code> once the task was made: then
/// no inspection task is sent, and the process ends after the report without recording anything. When the product's
/// status call fails, the choice is not handed over, and the process asks Contrast to record the failure with the
/// product's message, unless the product's tables show the issue closed by the process with the choice
/// (<method>Contrast.BP.ShortageAnalysis:ActionTaken</method>): its minute task closed it while the call waited, and the
/// action is taken. Each line says only what has happened: when the workspace stays busy through every attempt of
/// that last step, <method>Keep</method> keeps what was to be recorded and says so.
Method Record(context As Ens.BP.Context)
{
	Set handOver = (context.afterTask = "go")
	Do:handOver&&(context.letter="A") ..Inspect(context)
	Set sc = ..ActionStatus(context.issueUid)
	// The product's minute task may close the issue with the choice while the call waits: the action is taken then.
	If $$$ISERR(sc) && ##class(Contrast.BP.ShortageAnalysis).ActionTaken(context.issueUid, context.letter, context.analysis) {
		Do ##class(Contrast.Log).Write("info", "workflow_action_taken", "The product closed the issue with the choice " _ context.letter _ " for the humidity analysis while its status call waited, so the action is taken.", "", context.workspaceId, context.generation)
		Set sc = $$$OK
	}
	If $$$ISERR(sc) {
		Do ##class(Contrast.Log).Write("error", "workflow_action_failed", "The product did not take the action of the choice " _ context.letter _ " for the humidity analysis" _ $Select(handOver: "; the choice is not handed to Contrast.", 1: "."), "", context.workspaceId, context.generation)
		Quit:'handOver
		Set context.failure = $Extract($System.Status.GetErrorText(sc), 1, 500)
		Try {
			Do:..Ask("failed", context)="busy" ..Keep(context, "failed")
		} Catch ex {
			Do ##class(Contrast.Log).Write("error", "analysis_failed", "The failed action of the choice " _ context.letter _ " could not be recorded: Contrast's callback failed too.", "", context.workspaceId, context.generation)
		}
		Quit
	}
	Quit:'handOver
	Do:..Ask("decided", context)="busy" ..Keep(context, "decided")
}

/// Keeps what the last step of a choice had to record when Contrast could not take it because the workspace stayed
/// busy through every attempt (<var>step</var> <code>failed</code> or <code>decided</code>), so the hand-off worker
/// records it at its next pass by the callback this process would have called:
/// <code>^Contrast.KeptChoice(issueUid) = $ListBuild(callbacks, step, letter, failure, keptAt)</code>, with
/// <code>callbacks</code> the class of <parameter>CALLBACKS</parameter>, <code>failure</code> the product's message of a
/// failed action ("" for <code>decided</code>) and <code>keptAt</code> the UTC time as <code>YYYY-MM-DD hh:mm:ss</code>.
/// Then one warning line, event <code>choice_kept</code>, names the alert and the choice and says that it is kept and
/// will be recorded.
Method Keep(context As Ens.BP.Context, step As %String)
{
	Set failure = $Select(step = "failed": context.failure, 1: "")
	Set ^Contrast.KeptChoice(context.issueUid) = $ListBuild(..#CALLBACKS, step, context.letter, failure, $ZDateTime($ZTimeStamp, 3, 1, 0))
	Set choice = "the choice " _ context.letter _ " of " _ context.decisionIssueId
	If step = "failed" {
		Set text = "The failed action of " _ choice _ " is kept: the workspace stayed busy, so it is recorded at the hand-off worker's next pass."
	} Else {
		Set text = "The process could not hand " _ choice _ " to Contrast yet: the workspace stayed busy, so the choice is kept and recorded at the hand-off worker's next pass."
	}
	Do ##class(Contrast.Log).Write("warn", "choice_kept", text, "", context.workspaceId, context.generation)
}

/// Asks for the one inspection task of the choice A, when Contrast answers <code>go</code>: the request goes to
/// <parameter>INSPECTOR</parameter> with no response asked for, so this process ends without waiting; that process
/// sends the task and waits for its answer. A request that cannot be sent is logged; the choice stands and is still
/// reported.
Method Inspect(context As Ens.BP.Context)
{
	Try {
		Quit:..Ask("inspection", context)'="go"
		Set request = ##class(Contrast.BP.InspectionRequest).%New()
		Set request.issueUid = context.issueUid, request.workspaceId = context.workspaceId, request.generation = context.generation
		Set request.decisionIssueId = context.decisionIssueId, request.subject = context.inspectionSubject, request.message = context.inspectionMessage
		$$$ThrowOnError(..SendRequestAsync(..#INSPECTOR, request, 0, "", "inspection"))
		Do ##class(Contrast.Log).Write("info", "inspection_requested", "The inspection task of " _ context.decisionIssueId _ " was asked of " _ ..#INSPECTOR _ ".", "", context.workspaceId, context.generation)
	} Catch ex {
		Do ##class(Contrast.Log).Write("error", "inspection_task_unsent", "The inspection task of " _ context.decisionIssueId _ " was not sent (error " _ $System.Status.GetErrorCodes(ex.AsStatus()) _ ").", "", context.workspaceId, context.generation)
	}
}

/// The product's status call for the action of a choice on issue <var>issueUid</var>. A fault of the call counts as
/// its failure. With <code>CONTRAST_TEST_MODE</code> 1, a test can make it fail once for one issue by setting
/// <code>^Contrast.TestFailAt("workflow_action_status", issueUid)</code>: the call is then not made, and the node is
/// removed. Without test mode the node is never read.
ClassMethod ActionStatus(issueUid As %String) As %Status
{
	If ..FailPoint(issueUid) {
		Kill ^Contrast.TestFailAt("workflow_action_status", issueUid)
		Quit $$$ERROR($$$GeneralError, "the test fail point workflow_action_status was reached")
	}
	Set sc = $$$OK
	Try {
		Set sc = ##class(SC.Core.Util.IssueUtil).WorkflowActionStatus(issueUid, 1)
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit sc
}

/// Whether a test asked the status call of issue <var>issueUid</var> to fail: only with <code>CONTRAST_TEST_MODE</code>
/// 1, and only while <code>^Contrast.TestFailAt("workflow_action_status", issueUid)</code> is set. A setting that cannot
/// be read is test mode off.
ClassMethod FailPoint(issueUid As %String) As %Boolean
{
	Set on = 0
	Try {
		Set on = (##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE") = "1")
	} Catch {
		Set on = 0
	}
	Quit on && (issueUid '= "") && ($Data(^Contrast.TestFailAt("workflow_action_status", issueUid)) > 0)
}

}
