/// The production item that analyses an ingredient shortage for the product and asks the planner to decide.
/// <p>The product starts it for each shortage issue Contrast raises, since the issue names this item as its process.
/// It opens the product's analysis record, asks <class>Contrast.Shortage</class> at each step whether the shortage is
/// still wanted, writes the product's analysis with one scenario per legal option, then sends the planner one decision
/// task in role <code>ContrastDecisions</code> and waits for the answer. That task is the first and only task the
/// process sends, so the product's issue names it as its workflow task. The decision is made on Contrast's page: the
/// task records that a decision waits, its text gives the page's address, and it offers no actions of its own. A
/// choice made on the page comes back as the option's letter. An answer given in the product's worklist instead (its
/// form shows <code>Approve</code> for a task with no actions) is not a choice: the process asks Contrast to record
/// the decision failed, and the page offers to try again. When the planner's choice comes back, the
/// process reports the action to the product and hands the choice to Contrast, and nothing follows: an option of a
/// shortage is a record, not an order to anyone. When the product's status call for that action fails, the choice is
/// not handed over: the decision is recorded only when the product's issue reads so, which the hand-off that completes
/// it reads. When Contrast answered <code>stop</code> once the task was made, the
/// action is still reported to the product, which waits for it to close its issue, but the choice is not handed to
/// Contrast: the shortage no longer wants it.</p>
/// <p>Each step's answer from Contrast is <code>go</code> (carry on), <code>stop</code> (the shortage is no longer
/// wanted: the process records no action in the product and ends, with no task) or <code>retry</code> (the workspace
/// was busy: wait a second and ask again, at most ten times, then treat it as <code>stop</code> and write an error
/// line). At the first step Contrast may also answer <code>done</code>: the product delivered the issue again after
/// its decision task was made, so the process ends at once, with no analysis written and no action recorded on the
/// analysis that holds the open task. A fault while the evidence, the proposal, the analysis or the task is being
/// made is reported to Contrast, which marks the shortage's decision failed. When the product closes the issue while
/// the task is open, the task is answered <code>Cancelled</code> and the process ends without a call.</p>
/// <p>Contrast's answers come from the class methods of <parameter>CALLBACKS</parameter>.</p>
Class Contrast.BP.ShortageAnalysis Extends Ens.BusinessProcessBPL
{

/// The class whose class methods answer each step: <method>BeginAnalysis</method>, <method>PrepareEvidence</method>,
/// <method>Propose</method>, <method>AnalysisText</method>, <method>ReadyForTask</method>, <method>TaskCreated</method>,
/// <method>DecisionCompleted</method> and <method>AnalysisFailed</method>, each taking the issue's uid first.
/// <method>DecisionCompleted</method> also takes the id of the task that was answered.
Parameter CALLBACKS = "Contrast.Shortage";

/// The production item of the planner's decision tasks; its name is their workflow role.
Parameter DECISIONS = "ContrastDecisions";

/// How many times a step is asked again while the workspace stays busy, one second apart.
Parameter RETRIES = 10;

/// The longest a test can hold the process before one of its steps, in seconds (<method>TestPoint</method>).
Parameter HOLDSECONDS = 600;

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
<property name='taskId' type='%String' instantiate='0' >
<parameters>
<parameter name='MAXLEN'  value='50' />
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
<code name='Build the evidence' >
<![CDATA[ Set context.answer = process.Ask("evidence", context)]]>
</code>
<if name='Evidence current?' condition='context.answer="go"' >
<true>
<code name='Make the proposal' >
<![CDATA[ Set context.answer = process.Ask("propose", context)]]>
</code>
</true>
</if>
<if name='Proposal made?' condition='context.answer="go"' >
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
<call name='Ask the planner' target='ContrastDecisions' async='1' >
<request type='EnsLib.Workflow.TaskRequest' >
<assign property="callrequest.%Subject" value="context.subject" action="set" />
<assign property="callrequest.%Message" value="context.message" action="set" />
</request>
<response type='EnsLib.Workflow.TaskResponse' >
<assign property="context.letter" value="callresponse.%Action" action="set" />
<assign property="context.taskId" value="callresponse.%Id()" action="set" />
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
<sync name='Wait for the choice' calls='Ask the planner' type='all' />
<if name='A choice to record?' condition='process.IsChoice(context)' >
<true>
<code name='Report the action and hand over the choice' >
<![CDATA[ Do process.Record(context)]]>
</code>
</true>
<false>
<if name='Answered in the worklist?' condition='process.InWorklist(context)' >
<true>
<code name='Report the answer from the worklist' >
<![CDATA[ Do process.WorklistAnswer(context)]]>
</code>
</true>
</if>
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

/// Asks Contrast at one step and returns its answer, <code>go</code>, <code>stop</code>, or <code>done</code> (at the
/// first step, for a second delivery of an issue whose decision task was already made). While the answer is
/// <code>retry</code> it waits a second and asks again, at most <parameter>RETRIES</parameter> times; still
/// <code>retry</code> after that, it returns <code>busy</code>, which every step treats as <code>stop</code>, and
/// writes one error line, event <code>analysis_busy</code>. Any other answer counts as <code>stop</code> and writes
/// one error line, event <code>analysis_unknown_answer</code>. A fault of the step is thrown, so the process reports
/// it.
Method Ask(step As %String, context As Ens.BP.Context) As %String
{
	Set context.step = step
	Do ..TestPoint(step, context.issueUid)
	For try = 0:1:..#RETRIES {
		Hang:try>0 1
		Set answer = ..Once(step, context)
		Quit:answer'="retry"
	}
	If answer = "retry" {
		Do ##class(Contrast.Log).Write("error", "analysis_busy", "The shortage analysis gave up " _ ..StepPhrase(step) _ " after asking " _ (..#RETRIES + 1) _ " times: the workspace stayed busy.", "", context.workspaceId, context.generation)
		Set answer = "busy"
	} ElseIf (answer '= "go") && (answer '= "stop") && (answer '= "done") {
		Do ##class(Contrast.Log).Write("error", "analysis_unknown_answer", "The shortage analysis stopped " _ ..StepPhrase(step) _ ": Contrast gave an answer it does not know.", "", context.workspaceId, context.generation)
		Set answer = "stop"
	}
	Quit answer
}

/// The words a sentence uses for <var>step</var>, so no sentence names a step by its code word.
ClassMethod StepPhrase(step As %String) As %String
{
	Quit $Case(step, "begin": "while opening the analysis", "evidence": "while building the evidence", "propose": "while making the proposal", "analysis": "while writing the product's analysis", "ready": "while preparing the decision task", "created": "after the decision task was sent", "decided": "while handing over the planner's choice", "failed": "while reporting a failure", : "while analysing the shortage")
}

/// One call of a step. At step <code>analysis</code> a <code>go</code> also writes the product's analysis: severity,
/// urgency, root cause and impact, and one scenario per legal option in letter order, the proposal's first option
/// marked recommended.
Method Once(step As %String, context As Ens.BP.Context) As %String
{
	Set uid = context.issueUid, callbacks = ..#CALLBACKS
	If step = "begin" {
		// The issue's own fields, so an issue our KPI raised can be linked to its part without asking the product,
		// which cannot read an issue while its analysis runs.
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
	If step = "propose" {
		Quit $ClassMethod(callbacks, "Propose", uid, .proposal)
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
	If step = "decided" {
		// The id of the task that was answered goes along to callbacks that take it.
		If ..Arguments(callbacks, "DecisionCompleted") < 3 Quit $ClassMethod(callbacks, "DecisionCompleted", uid, context.letter)
		Quit $ClassMethod(callbacks, "DecisionCompleted", uid, context.letter, context.taskId)
	}
	If step = "failed" {
		Quit $ClassMethod(callbacks, "AnalysisFailed", uid, context.failure)
	}
	$$$ThrowStatus($$$ERROR($$$GeneralError, "no such step: " _ step))
}

/// How many arguments the class method <var>method</var> of <var>class</var> takes, as compiled; 0 when it cannot be
/// read.
ClassMethod Arguments(class As %String, method As %String) As %Integer
{
	Set count = 0
	Try {
		Set compiled = ##class(%Dictionary.CompiledMethod).%OpenId(class_"||"_method, 0)
		Set:$IsObject(compiled) count = $ListLength(compiled.FormalSpecParsed)
	} Catch {
		Set count = 0
	}
	Quit count
}

/// Writes the product's analysis record from <var>analysis</var>, the object Contrast's analysis text gives:
/// <code>{severity, urgency, rootCause, impact, scenarios: [{letter, optionId, title, description, recommended}]}</code>.
/// The planner's options in the product are the scenarios' letters, so a choice is sent back by its letter.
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

/// Records no action in the product's analysis record and ends: the shortage is no longer wanted, so no task is sent.
Method NoAction(context As Ens.BP.Context)
{
	Set record = context.analysis
	Quit:'$IsObject(record)
	Set record.resolution = "noAction"
	Set sc = context.saveAnalysisToIssue()
	If $$$ISERR(sc) {
		Do ##class(Contrast.Log).Write("warn", "analysis_no_action", "The shortage analysis could not record no action in the product's analysis record.", "", context.workspaceId, context.generation)
	}
}

/// After a fault while the decision was being built: tells Contrast, which marks the decision failed. A fault after the
/// task was sent leaves the task to be closed with its issue.
Method Failed(context As Ens.BP.Context)
{
	Set step = context.step
	Set context.failure = ..FailureText(context, step)
	Try {
		Do:..Ask("failed", context)="busy" ..Keep(context, "failed")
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
	Quit "The shortage analysis failed " _ ..StepPhrase(step) _ $Select(codes '= "": " (error " _ codes _ ")", 1: "") _ "."
}

/// Whether the task's answer is a choice: one of the legal letters Contrast gave for the task. <code>Cancelled</code>,
/// the answer when the product closed the issue or the task was ended, is not. A choice is reported to the product
/// even when Contrast answered <code>stop</code> once the task was made, since the product waits for that report to
/// close its issue.
Method IsChoice(context As Ens.BP.Context) As %Boolean
{
	Quit (context.letter '= "") && ''$ListFind($ListFromString(context.actions), context.letter)
}

/// Whether the task was answered in the product's worklist with an answer that is not a choice: the task offers no
/// actions of its own, so the worklist's form shows its default, <code>Approve</code>, and a person may press it. An
/// empty answer or <code>Cancelled</code> (the task ended with its issue) is not such an answer, nor is any answer once
/// Contrast answered <code>stop</code> after the task was made.
Method InWorklist(context As Ens.BP.Context) As %Boolean
{
	Quit (context.afterTask = "go") && (context.letter '= "") && (context.letter '= "Cancelled")
}

/// An answer given in the product's worklist that is not a choice: nothing is reported to the product, which takes an
/// action only for a choice, and Contrast is asked to record the decision failed, since a decision is made on its
/// page. The page then offers to try again, which opens a new task.
Method WorklistAnswer(context As Ens.BP.Context)
{
	Set context.failure = "The decision task was answered in the product's worklist with " _ context.letter _ ", which is not a choice."
	Try {
		Do:..Ask("failed", context)="busy" ..Keep(context, "failed")
	} Catch ex {
		Do ##class(Contrast.Log).Write("error", "analysis_failed", "The answer " _ context.letter _ " given in the product's worklist could not be recorded as a failed decision: Contrast's callback failed.", "", context.workspaceId, context.generation)
	}
}

/// Reports the planner's action to the product, which closes the issue, then hands the choice to Contrast, unless
/// Contrast answered <code>stop</code> once the task was made: then the shortage no longer wants a choice, and the
/// process ends after the report without recording anything. A decision is recorded as made only when the product's
/// issue reads so: when the product's status call fails, the choice is not handed over, and the process asks Contrast
/// to record the failure with the product's message, so a choice made in the product's worklist, which no hand-off
/// follows, is never left awaiting a decision, and the decision is shown failed for retry. Each line says only what
/// has happened. When the workspace stays busy through every attempt of that last step, the answer is kept
/// (<method>Keep</method>) and recorded at the worker's next pass.
/// <p>The product's once-a-minute task may close the issue itself while the status call waits for the issue: the
/// call then fails because the issue no longer reads <code>workflow action triggered</code>, though the product took
/// the action. A failed call is therefore checked against the product's tables (<method>ActionTaken</method>): an issue
/// closed by the process with this choice counts as the action taken, and the choice is handed over as usual.</p>
Method Record(context As Ens.BP.Context)
{
	Set handOver = (context.afterTask = "go")
	Set sc = ..ActionStatus(context.issueUid)
	If $$$ISERR(sc) && ..ActionTaken(context.issueUid, context.letter, context.analysis) {
		Do ##class(Contrast.Log).Write("info", "workflow_action_taken", "The product closed the issue with the choice " _ context.letter _ " for the shortage analysis while its status call waited, so the action is taken.", "", context.workspaceId, context.generation)
		Set sc = $$$OK
	}
	If $$$ISERR(sc) {
		Do ##class(Contrast.Log).Write("error", "workflow_action_failed", "The product did not take the action of the choice " _ context.letter _ " for the shortage analysis" _ $Select(handOver: "; the choice is not handed to Contrast.", 1: "."), "", context.workspaceId, context.generation)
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

/// Keeps the answer of a last step that Contrast could not take because the workspace stayed busy through every
/// attempt (<var>step</var> <code>decided</code> or <code>failed</code>), so it is recorded later and never lost:
/// <code>^Contrast.KeptChoice(issueUid) = $ListBuild(callbacks, step, letter, failure, keptAt)</code>, with
/// <parameter>CALLBACKS</parameter>, the task's answer, the failure's sentence (for <code>failed</code>; "" for
/// <code>decided</code>) and the UTC time <code>YYYY-MM-DD hh:mm:ss</code>. The hand-off worker's next pass records
/// it under the lock by the very callback the step would have called, <method>DecisionCompleted</method> with the
/// letter or <method>AnalysisFailed</method> with the failure, then removes it. One warning line says so.
Method Keep(context As Ens.BP.Context, step As %String)
{
	Do ..KeepAnswer(context.issueUid, step, context.letter, context.failure, context.decisionIssueId, context.workspaceId, context.generation)
}

/// What <method>Keep</method> writes, for issue <var>issueUid</var> and decision issue <var>decisionIssueId</var> of
/// <var>workspaceId</var> and <var>generation</var>: the node, then the one warning line. <var>failure</var> is kept
/// only for the step <code>failed</code>. Nothing is kept for an empty uid.
ClassMethod KeepAnswer(issueUid As %String, step As %String, letter As %String, failure As %String, decisionIssueId As %String, workspaceId As %String, generation As %Integer)
{
	Quit:issueUid=""
	Set ^Contrast.KeptChoice(issueUid) = $ListBuild(..#CALLBACKS, step, letter, $Select(step = "failed": failure, 1: ""), $ZDateTime($ZTimeStamp, 3, 1, 0))
	Set what = $Select(step = "failed": "The failure of the decision " _ decisionIssueId, 1: "The choice " _ letter _ " of " _ decisionIssueId)
	Do ##class(Contrast.Log).Write("warn", "choice_kept", what _ " could not be recorded while the workspace stayed busy; it is kept and recorded at the hand-off worker's next pass.", "", workspaceId, generation)
}

/// The product's status call for the action of a choice on issue <var>issueUid</var>. A fault of the call counts as
/// its failure. With <code>CONTRAST_TEST_MODE</code> 1, a test can make it fail once for one issue by setting
/// <code>^Contrast.TestFailAt("workflow_action_status", issueUid)</code>: the call is then not made, and the node is
/// removed. Set to <code>taken</code>, the node makes the call and then answers the failure the product gives when
/// its minute task closed the issue first, so the product has taken the action and the call still fails. Without
/// test mode the node is never read.
ClassMethod ActionStatus(issueUid As %String) As %Status
{
	If ..FailPoint(issueUid) {
		Set how = $Get(^Contrast.TestFailAt("workflow_action_status", issueUid))
		Kill ^Contrast.TestFailAt("workflow_action_status", issueUid)
		If how = "taken" Quit ..TakenFirst(issueUid)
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

/// The fail point <code>taken</code> of <method>ActionStatus</method>: the product's status call is made, so the product
/// closes the issue with the choice, and the answer is the failure the call gives when the issue was closed before
/// it, in the product's words for it.
ClassMethod TakenFirst(issueUid As %String) As %Status [ Private ]
{
	Try {
		Set sc = ##class(SC.Core.Util.IssueUtil).WorkflowActionStatus(issueUid, 1)
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	If $$$ISERR(sc) Quit sc
	Quit $$$ERROR($$$GeneralError, "Issue with uid [" _ issueUid _ "] is not in Workflow action triggered status.")
}

/// Whether the product has taken the action of the choice <var>letter</var> on issue <var>issueUid</var>, as its tables
/// read now: the issue is <code>closed</code> with the resolution <code>bpl</code> (closed by its analysis process),
/// and the analysis record <var>analysis</var> of this process holds <var>letter</var> as the action taken. The same
/// three facts confirm a choice where the hand-off that sends it reads the issue. Any fault of the read answers 0.
ClassMethod ActionTaken(issueUid As %String, letter As %String, analysis As %RegisteredObject) As %Boolean
{
	Set taken = 0
	Try {
		Quit:(issueUid = "")||(letter = "")||'$IsObject(analysis)
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT status, resolutionType FROM SC_Data.Issue WHERE uid = ?", issueUid)
		Quit:(rs.%SQLCODE < 0)||'rs.%Next()
		Quit:(rs.%GetData(1) '= "closed")||(rs.%GetData(2) '= "bpl")
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT actionTaken FROM SC_Core_Data_Internal.IssueAnalysis WHERE ID = ?", analysis.%Id())
		Quit:(rs.%SQLCODE < 0)||'rs.%Next()
		Set taken = (rs.%GetData(1) = letter)
	} Catch {
		Set taken = 0
	}
	Quit taken
}

/// Whether a test asked the status call of issue <var>issueUid</var> to fail: only with <code>CONTRAST_TEST_MODE</code>
/// 1, and only while <code>^Contrast.TestFailAt("workflow_action_status", issueUid)</code> is set.
ClassMethod FailPoint(issueUid As %String) As %Boolean
{
	Quit ..TestMode() && (issueUid '= "") && ($Data(^Contrast.TestFailAt("workflow_action_status", issueUid)) > 0)
}

/// What a test can do to the process of issue <var>issueUid</var> just before it asks Contrast at step
/// <var>step</var>, only with <code>CONTRAST_TEST_MODE</code> 1. While
/// <code>^Contrast.TestFailAt("analysis_hold", issueUid)</code> holds the step, the process waits, at most
/// <parameter>HOLDSECONDS</parameter>, so a test can make an analysis late past its limit and then let it go on by
/// removing the node. When <code>^Contrast.TestFailAt("analysis_fault", issueUid)</code> holds the step, the node is
/// removed and the step fails with a fault, which the process reports as it reports any fault while the decision is
/// built. Without test mode neither node is read.
ClassMethod TestPoint(step As %String, issueUid As %String)
{
	If (issueUid = "") || '..TestMode() Quit
	If $Get(^Contrast.TestFailAt("analysis_fault", issueUid)) = step {
		Kill ^Contrast.TestFailAt("analysis_fault", issueUid)
		$$$ThrowStatus($$$ERROR($$$GeneralError, "the test fail point analysis_fault was reached"))
	}
	Set until = $ZHorolog + ..#HOLDSECONDS
	While ($Get(^Contrast.TestFailAt("analysis_hold", issueUid)) = step) && ($ZHorolog < until) {
		Hang 1
	}
}

/// Whether <code>CONTRAST_TEST_MODE</code> is 1. A setting that cannot be read is test mode off.
ClassMethod TestMode() As %Boolean
{
	Set on = 0
	Try {
		Set on = (##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE") = "1")
	} Catch {
		Set on = 0
	}
	Quit on
}

}
