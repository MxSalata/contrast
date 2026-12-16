/// The proposal of a shortage decision: which legal option to take first, and why, in prepared sentences.
/// <p>The rules make it unless the optional language model is in force (<method>EffectiveMode</method>
/// <code>live</code>). Then <method>Ask</method>, outside any lock or transaction, has the model rank the legal options
/// and choose among the same prepared sentences, and the checked answer is recorded under the lock by
/// <method>Propose</method>; any answer that is late, fails or is refused falls back to the rules' proposal with its
/// reason. One proposal is made per revision of a decision issue and never changes, and it always says how it was
/// made.</p>
Class Contrast.AI.Proposal [ Abstract ]
{

/// The option labels as the page, the worklist and the README write them.
Parameter LABELS = "ask_dock:Ask the dock,chase_supplier:Chase the supplier,hold_review:Hold and review tomorrow";

/// The effective AI mode of a workspace, and the reason when it is not <code>live</code>, the first that holds of,
/// in this order: <code>switched_off</code> when <code>CONTRAST_AI_MODE</code> says <code>rules</code>, since the
/// installation's owner has switched the model off, whether or not a key is set; <code>no_key</code> when the
/// provider, the model or the key is missing, so a default start with no model set up says so even though the
/// workspace's own preference is <code>rules</code>; <code>switched_off</code> when the workspace's preference says
/// <code>rules</code>; <code>budget_spent</code> when the day's model budget is spent; <code>model_not_priced</code>
/// when the model has no dated price, so that the header never says the model is in force while every analysis would
/// fall back. Otherwise <code>live</code>, with no reason.
ClassMethod EffectiveMode(workspaceId As %String, Output fallbackReason As %String) As %String
{
	Set fallbackReason = ""
	If ##class(Contrast.Setup).Setting("CONTRAST_AI_MODE") = "rules" {
		Set fallbackReason = "switched_off"
		Quit "rules"
	}
	Set provider = ##class(Contrast.Setup).Setting("CONTRAST_AI_PROVIDER")
	Set model = ##class(Contrast.Setup).Setting("CONTRAST_AI_MODEL")
	// Only whether a key is set is read here; the key itself is never kept or shown.
	Set hasKey = ($SYSTEM.Util.GetEnviron("CONTRAST_AI_KEY") '= "")
	If (provider = "") || (model = "") || 'hasKey {
		Set fallbackReason = "no_key"
		Quit "rules"
	}
	Set preference = ""
	Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen(workspaceId)
	If $IsObject(row) Set preference = row.aiPreference
	If preference = "rules" {
		Set fallbackReason = "switched_off"
		Quit "rules"
	}
	If ##class(Contrast.AI.Budget).Spent() {
		Set fallbackReason = "budget_spent"
		Quit "rules"
	}
	If '##class(Contrast.AI.Budget).Price(provider, model) {
		Set fallbackReason = "model_not_priced"
		Quit "rules"
	}
	Quit "live"
}

/// Asks the model for the proposal of <var>bundle</var>, before the caller takes the workspace lock: it is refused
/// inside a transaction or while the process holds any workspace's lock, so no transaction and no lock waits on a
/// provider. Writes no row. <var>answer</var> is
/// "" when the mode is not <code>live</code>; otherwise <code>{mode, source, fallbackReason, provider, model,
/// promptVersion, choice, outputRaw, validation, inputTokens, outputTokens, costMicroUsd, durationMs, startedAt,
/// endedAt}</code>, every key present: <code>source</code> <code>model</code> with the checked <code>choice</code>
/// when the answer passed; else <code>rules</code> with the reason <code>timeout</code>,
/// <code>provider_error</code>, <code>output_refused</code>, <code>model_not_priced</code> or
/// <code>budget_spent</code>, and <code>validation.stopReason</code> when the provider's answer stopped with no text to
/// check. The budget is reserved before the request and settled after it, and the request is sent for the provider
/// and the model the budget reserved; a model with no dated price, or a spent budget, ends it with no request.
/// <var>stoppedBy</var> is the reason that stopped the request when there is no answer (the effective mode's, or the
/// adapter's <code>no_key</code> or <code>switched_off</code> at its own entry), else "". <var>sent</var> is 1 once the
/// request has gone out to the provider, even when the ask fails after it, else 0.
ClassMethod Ask(workspaceId As %String, bundle As %DynamicObject, correlationId As %String, Output answer As %DynamicObject, Output stoppedBy As %String, Output sent As %Boolean) As %Status
{
	Set answer = "", stoppedBy = "", sent = 0
	If $TLevel > 0 Quit ##class(Contrast.Engine).Error("server_error", , "the model is asked only outside a transaction")
	If $Get(^||Contrast.Request("locked")) '= "" Quit ##class(Contrast.Engine).Error("server_error", , "the model is asked only outside the workspace lock")
	Set sc = $$$OK
	Try {
		If ..EffectiveMode(workspaceId, .stoppedBy) '= "live" Quit
		$$$ThrowOnError(..Offered(bundle, .offered))
		$$$ThrowOnError(##class(Contrast.Evidence).Options(bundle, .legalOptions))
		$$$ThrowOnError(##class(Contrast.AI.Prompt).Build(bundle, offered, legalOptions, .prompt))
		Set provider = ##class(Contrast.Setup).Setting("CONTRAST_AI_PROVIDER")
		Set model = ##class(Contrast.Setup).Setting("CONTRAST_AI_MODEL")
		If ##class(Contrast.AI.Budget).Price(provider, model, , , .listed) Set model = listed
		Set startedAt = ..Now()
		Set refused = ##class(Contrast.AI.Budget).Reserve(provider, model, prompt, .reservation)
		If refused '= "" {
			Set answer = ..Answer(provider, model, refused, "", "", "", "", "", startedAt)
			Quit
		}
		Set status = ##class(Contrast.AI.Adapter).Send(prompt, correlationId, workspaceId, .call, provider, model)
		Set sent = (call.%GetTypeOf("durationMs") '= "null")
		If 'sent {
			// Refused at the adapter's own entry: nothing was sent, so nothing is spent.
			Do ##class(Contrast.AI.Budget).Settle(reservation, 0, 0)
			If (status = "no_key") || (status = "switched_off") Set stoppedBy = status Quit
			Set answer = ..Answer(provider, model, status, "", "", "", "", "", startedAt)
			Quit
		}
		Set cost = ##class(Contrast.AI.Budget).Settle(reservation, call.inputTokens, call.outputTokens)
		// In test mode only: a fault planted for the workspace after its request went out, as one raised by the check or
		// the answer's assembly would be.
		If (##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE") = "1") && $Data(^Contrast.TestFailAt("ai_after_send", workspaceId)) {
			Throw ##class(%Exception.General).%New("planted fault after the request")
		}
		Set reason = status, choice = ""
		If status = "answered" {
			Set reason = $Select(##class(Contrast.AI.Check).Answer(call.raw, bundle, legalOptions, offered, .choice, .validation): "", 1: "output_refused")
		} ElseIf call.%GetTypeOf("stopReason") = "string" {
			// An answer that stopped with no text to check (refused, cut) keeps why it stopped beside its reason.
			Set validation = {"passed": false, "reason": (reason), "stopReason": (call.stopReason)}
		}
		Set answer = ..Answer(provider, call.model, reason, choice, call.raw, call, cost, $Get(validation), startedAt)
	} Catch ex {
		Set sc = ex.AsStatus(), answer = ""
	}
	Quit sc
}

/// The longest, in seconds beyond twice <code>CONTRAST_AI_TIMEOUT_SECONDS</code> (one request's connection and its
/// answer may each take that long), that <method>AskOnce</method> waits for another process asking about the same
/// revision.
Parameter ASKWAIT = 10;

/// <method>Ask</method> at most once for revision <var>evidenceRevision</var> of shortage <var>episodeId</var> in
/// generation <var>generation</var> of <var>workspaceId</var>, whoever asks and however often: a redelivered or retried
/// step, or a second analysis of the same revision, never sends a second request. The revision's claim
/// <code>^Contrast.AiAsked(workspaceId, generation, episodeId, evidenceRevision)</code> is locked while the model is
/// asked, outside any transaction and outside the workspace lock, so a second asker waits for the first. Under it:
/// a revision that has its record already, or a workspace that is no longer active in that generation (expired or
/// reset), asks nothing; an answer kept by an earlier ask is given again; a claim left by an ask that ended before its
/// answer was kept, or that failed after its request went out, asks nothing, so that request is never sent twice. Otherwise the model is asked, and the answer is
/// kept until <method>Propose</method> records it. With no lock in that wait, nothing is asked. <var>answer</var> and
/// <var>stoppedBy</var> are <method>Ask</method>'s.
ClassMethod AskOnce(workspaceId As %String, generation As %Integer, episodeId As %String, evidenceRevision As %Integer, bundle As %DynamicObject, correlationId As %String, Output answer As %DynamicObject, Output stoppedBy As %String) As %Status
{
	Set answer = "", stoppedBy = ""
	If $TLevel > 0 Quit ##class(Contrast.Engine).Error("server_error", , "the model is asked only outside a transaction")
	If $Get(^||Contrast.Request("locked")) '= "" Quit ##class(Contrast.Engine).Error("server_error", , "the model is asked only outside the workspace lock")
	Lock +^Contrast.AiAsked(workspaceId, generation, episodeId, evidenceRevision):((2 * ##class(Contrast.AI.Adapter).Timeout()) + ..#ASKWAIT)
	If '$Test {
		Do ##class(Contrast.Log).Write("warn", "ai_ask_waited", "revision=" _ evidenceRevision, correlationId, workspaceId, generation)
		Quit $$$OK
	}
	Set sc = $$$OK
	Try {
		If $IsObject(##class(Contrast.Data.AiRecord).WsEpisodeIdEvidenceRevisionIdxOpen(workspaceId, episodeId, evidenceRevision)) Quit
		Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen(workspaceId)
		If '$IsObject(row) || (row.state '= "active") || (row.generation '= generation) Quit
		Kill row
		Set kept = $Get(^Contrast.AiAsked(workspaceId, generation, episodeId, evidenceRevision))
		If kept = "asking" {
			Do ##class(Contrast.Log).Write("warn", "ai_ask_unfinished", "revision=" _ evidenceRevision, correlationId, workspaceId, generation)
			Quit
		}
		If kept '= "" {
			Set answer = ##class(%DynamicObject).%FromJSON(kept)
			Quit
		}
		Set ^Contrast.AiAsked(workspaceId, generation, episodeId, evidenceRevision) = "asking"
		Set sc = ..Ask(workspaceId, bundle, correlationId, .answer, .stoppedBy, .sent)
		If $$$ISOK(sc) && $IsObject(answer) {
			Set ^Contrast.AiAsked(workspaceId, generation, episodeId, evidenceRevision) = answer.%ToJSON()
		} ElseIf 'sent {
			// Nothing was sent, or the ask failed before its request: a later step may ask.
			Kill ^Contrast.AiAsked(workspaceId, generation, episodeId, evidenceRevision)
		}
	} Catch ex {
		Set sc = ex.AsStatus(), answer = ""
	}
	Lock -^Contrast.AiAsked(workspaceId, generation, episodeId, evidenceRevision)
	Quit sc
}

/// The answer of <method>Ask</method>: <var>reason</var> "" for the model's checked <var>choice</var>, else the
/// fall-back's reason; <var>raw</var> the answer's text (kept only when a request was made); <var>call</var> the
/// adapter's call, for its tokens and duration; <var>validation</var> the check's, or one made from the reason.
ClassMethod Answer(provider As %String, model As %String, reason As %String, choice, raw As %String, call, cost As %Integer, validation, startedAt As %String) As %DynamicObject [ Private ]
{
	Set answer = {"mode": "live", "source": ($Select(reason = "": "model", 1: "rules"))}
	Do answer.%Set("fallbackReason", reason, $Select(reason = "": "null", 1: "string"))
	Do answer.%Set("provider", provider), answer.%Set("model", model), answer.%Set("promptVersion", "" _ ##class(Contrast.AI.Prompt).#VERSION)
	Do answer.%Set("choice", choice, $Select($IsObject(choice): "", 1: "null"))
	Set requested = $IsObject(call)
	Do answer.%Set("outputRaw", raw, $Select(requested: "string", 1: "null"))
	If '$IsObject(validation) Set validation = $Select(reason = "": {"passed": true}, 1: {"passed": false, "reason": (reason)})
	Do answer.%Set("validation", validation)
	For key = "inputTokens", "outputTokens", "durationMs" {
		Set value = $Select(requested: call.%Get(key), 1: "")
		Do answer.%Set(key, value, $Select(value = "": "null", 1: "number"))
	}
	Do answer.%Set("costMicroUsd", cost, $Select(cost = "": "null", 1: "number"))
	Do answer.%Set("startedAt", startedAt), answer.%Set("endedAt", ..Now())
	Quit answer
}

/// The time now in UTC, <code>YYYY-MM-DD hh:mm:ss</code>.
ClassMethod Now() As %String [ Private ]
{
	Quit $ZDateTime($ZTimeStamp, 3, 1, 0)
}

/// Makes the proposal of one decision issue from its evidence <var>bundle</var>, under the caller's lock and inside
/// its transaction: one <code>AiRecord</code> and one audit row. <var>answer</var> is what <method>Ask</method> gave
/// before the lock, or "". With the model's checked choice the record holds the model's ranking, the audit row is
/// <code>ai_called</code>, and the reasons are the chosen sentences in our own words; otherwise the rules' proposal,
/// with the fall-back's reason, and the audit row <code>ai_fallback</code>. When no answer was given, the reason is
/// <var>stoppedBy</var>, the one that stopped the request before the lock, in Rules mode; with none given, the reason
/// of <method>EffectiveMode</method> now. The revision's kept answer (<method>AskOnce</method>) is removed with the
/// record's writing. <var>proposal</var> is the API's <code>Proposal</code>, its reasons in
/// <code>rendered</code> and, each with the facts it cites, in <code>lines</code>, and the provider and model that made
/// or were asked for it. When the episode's revision already has its record, that record is returned, nothing is
/// written, and a given answer is dropped with one warning.
ClassMethod Propose(workspaceId As %String, generation As %Integer, decisionIssueId As %String, bundle As %DynamicObject, correlationId As %String, Output aiRecordId As %String, Output proposal As %DynamicObject, answer As %DynamicObject = "", stoppedBy As %String = "") As %Status
{
	Set aiRecordId = "", proposal = "", sc = $$$OK
	If $TLevel = 0 Quit ##class(Contrast.Engine).Error("server_error", , "a proposal is recorded only inside the caller's transaction")
	If $Get(^||Contrast.Request("locked")) '= workspaceId Quit ##class(Contrast.Engine).Error("server_error", , "a proposal is recorded only under the workspace lock")
	Try {
		Set issue = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen(workspaceId, decisionIssueId)
		If '$IsObject(issue) $$$ThrowStatus(##class(Contrast.Engine).Error("not_found", , "no decision issue "_decisionIssueId))
		Kill ^Contrast.AiAsked(workspaceId, generation, issue.episodeId, issue.evidenceRevision)
		Set existing = ##class(Contrast.Data.AiRecord).WsEpisodeIdEvidenceRevisionIdxOpen(workspaceId, issue.episodeId, issue.evidenceRevision)
		If $IsObject(existing) {
			Set aiRecordId = existing.id, proposal = ..Stored(workspaceId, aiRecordId)
			// Two analyses of one revision may each have asked the model: the first record stands.
			If $IsObject(answer) Do ##class(Contrast.Log).Write("warn", "ai_answer_dropped", "aiRecordId=" _ aiRecordId _ " revision=" _ issue.evidenceRevision, correlationId, workspaceId, generation)
			Quit
		}
		$$$ThrowOnError(##class(Contrast.Evidence).Options(bundle, .legalOptions, .rulesPick))
		Set aiRecordId = "ai-"_generation_"-"_$Increment(^Contrast.Seq(workspaceId, generation, "ai"))
		Set now = ..Now()
		Set row = ##class(Contrast.Data.AiRecord).%New()
		Set row.workspaceId = workspaceId, row.generation = generation, row.id = aiRecordId
		Set row.decisionIssueId = decisionIssueId, row.episodeId = issue.episodeId, row.evidenceRevision = issue.evidenceRevision
		Set row.bundleHash = bundle.bundleHash, row.correlationId = correlationId
		$$$ThrowOnError(row.bundle.Write(bundle.%ToJSON()))
		If '$IsObject(answer) {
			Set mode = ..EffectiveMode(workspaceId, .reason)
			If stoppedBy '= "" {
				// What stopped the request before the lock is the reason, even when the mode has changed since.
				Set mode = "rules", reason = stoppedBy
			} ElseIf mode = "live" {
				// The model is asked only before the lock; a live analysis that did not ask falls back.
				Set reason = "provider_error"
				Do ##class(Contrast.Log).Write("warn", "ai_not_asked", "revision=" _ issue.evidenceRevision, correlationId, workspaceId, generation)
			}
			Set proposal = ..RulesProposal(bundle, rulesPick, legalOptions, mode, reason, aiRecordId, issue.evidenceRevision)
			Do ..Made(proposal, "", "")
			Set row.mode = mode, row.source = "rules", row.fallbackReason = reason
			Set row.output = proposal.%ToJSON(), row.validation = {"passed": true}.%ToJSON()
			Set row.startedAt = now, row.endedAt = now, row.durationMs = 0
			$$$ThrowOnError(row.%Save())
			Set detail = {"decisionIssueId": (decisionIssueId), "aiRecordId": (aiRecordId), "fallbackReason": (reason)}
			$$$ThrowOnError(##class(Contrast.Engine).Audit(workspaceId, generation, "ai_fallback", "system", correlationId, "decision_issue", decisionIssueId, detail))
			Quit
		}
		If answer.source = "model" {
			Set proposal = ..ModelProposal(bundle, answer.choice, aiRecordId, issue.evidenceRevision)
		} Else {
			Set proposal = ..RulesProposal(bundle, rulesPick, legalOptions, "live", answer.fallbackReason, aiRecordId, issue.evidenceRevision)
		}
		Do ..Made(proposal, answer.provider, answer.model)
		Set row.mode = "live", row.source = answer.source, row.provider = answer.provider, row.model = answer.model
		If answer.source '= "model" Set row.fallbackReason = answer.fallbackReason
		Set row.promptVersion = answer.promptVersion
		If answer.%GetTypeOf("outputRaw") = "string" $$$ThrowOnError(row.outputRaw.Write(answer.outputRaw))
		Set row.output = proposal.%ToJSON(), row.validation = answer.validation.%ToJSON()
		Set row.inputTokens = answer.inputTokens, row.outputTokens = answer.outputTokens
		Set row.costMicroUsd = answer.costMicroUsd, row.durationMs = answer.durationMs
		Set row.startedAt = answer.startedAt, row.endedAt = answer.endedAt
		$$$ThrowOnError(row.%Save())
		If answer.source = "model" {
			Set detail = {"decisionIssueId": (decisionIssueId), "aiRecordId": (aiRecordId), "provider": (answer.provider), "model": (answer.model)}
			$$$ThrowOnError(##class(Contrast.Engine).Audit(workspaceId, generation, "ai_called", "system", correlationId, "decision_issue", decisionIssueId, detail))
		} Else {
			Set detail = {"decisionIssueId": (decisionIssueId), "aiRecordId": (aiRecordId), "fallbackReason": (answer.fallbackReason)}
			$$$ThrowOnError(##class(Contrast.Engine).Audit(workspaceId, generation, "ai_fallback", "system", correlationId, "decision_issue", decisionIssueId, detail))
		}
	} Catch ex {
		Set sc = ex.AsStatus(), aiRecordId = "", proposal = ""
	}
	Quit sc
}

/// The proposal of the model's checked <var>choice</var> for <var>bundle</var>: its ranking as given, its chosen
/// sentences in our own words (<method>Lines</method>), <code>factIds</code> the first-ranked option's fact then the
/// facts the lines cite, and its question ids.
ClassMethod ModelProposal(bundle As %DynamicObject, choice As %DynamicObject, aiRecordId As %String, evidenceRevision As %Integer) As %DynamicObject
{
	$$$ThrowOnError(..Lines(bundle, choice.reasons, .lines, .rendered, .sentenceIds, .cited))
	Set first = choice.ranking.%Get(0), factIds = [("option:"_first)]
	Set iter = cited.%GetIterator()
	While iter.%GetNext(, .factId) {
		If factId '= ("option:"_first) Do factIds.%Push(factId)
	}
	Set proposal = {"source": "model", "aiMode": "live"}
	Do proposal.%Set("fallbackReason", "", "null")
	Do proposal.%Set("ranking", choice.ranking), proposal.%Set("factIds", factIds), proposal.%Set("sentenceIds", sentenceIds)
	Do proposal.%Set("questionIds", choice.questionIds), proposal.%Set("rendered", rendered), proposal.%Set("lines", lines)
	Do proposal.%Set("aiRecordId", aiRecordId), proposal.%Set("evidenceRevision", evidenceRevision, "number")
	Quit proposal
}

/// Sets on <var>proposal</var> the <var>provider</var> and <var>model</var> it was made or asked by, null when "".
ClassMethod Made(proposal As %DynamicObject, provider As %String, model As %String) [ Private ]
{
	Do proposal.%Set("provider", provider, $Select(provider = "": "null", 1: "string"))
	Do proposal.%Set("model", model, $Select(model = "": "null", 1: "string"))
}

/// The stored proposal of an AI record, as the API's <code>Proposal</code>, always with its <code>lines</code>,
/// <code>provider</code> and <code>model</code>; "" when the record is not there.
ClassMethod Stored(workspaceId As %String, aiRecordId As %String) As %DynamicObject
{
	Set row = ##class(Contrast.Data.AiRecord).KeyIdxOpen(workspaceId, aiRecordId)
	If '$IsObject(row) Quit ""
	Set proposal = ##class(%DynamicObject).%FromJSON(row.output)
	// A record written before proposals had lines gets one line per rendered sentence, citing nothing.
	If '$IsObject(proposal.lines) {
		Set lines = []
		Set iter = proposal.rendered.%GetIterator()
		While iter.%GetNext(, .text) {
			Do lines.%Push({"text": (text), "factIds": []})
		}
		Do proposal.%Set("lines", lines)
	}
	// A record written before proposals named their provider and model takes them from its own columns.
	If proposal.%GetTypeOf("provider") = "unassigned" Do ..Made(proposal, row.provider, row.model)
	Quit proposal
}

/// The label of an option, as the buttons show it.
ClassMethod Label(optionId As %String) As %String
{
	Set list = ..#LABELS
	For i = 1:1:$Length(list, ",") {
		If $Piece($Piece(list, ",", i), ":") = optionId Return $Piece($Piece(list, ",", i), ":", 2)
	}
	Quit ""
}

/// The rules' proposal: the ranking (the rules' pick, then the other legal options in letter order), the facts it rests
/// on and the prepared sentences that say why, in the words a person reads. The reasons are the offered sentence of
/// kind <code>pick</code> bound to the rules' pick, then <code>effect_net</code> when it is offered, each citing the
/// one fact the rules rest it on (<code>pick_ask_dock_frees_due_now</code> the shipment and its effect), then
/// <code>effect_frees_due_now</code> when another shipment would make the orders
/// due now ready with none becoming short (<method>RulesOnly</method>), citing that shipment's effect and the
/// shipment; <method>Lines</method> writes <code>lines</code>, <code>rendered</code> and <code>sentenceIds</code> from
/// them. <code>factIds</code> is the pick's option fact, then the facts the lines cite. The ranking is the rules' own:
/// what each shipment would change is said, never ranked.
ClassMethod RulesProposal(bundle As %DynamicObject, rulesPick As %String, legalOptions As %String, mode As %String, reason As %String, aiRecordId As %String, evidenceRevision As %Integer) As %DynamicObject
{
	Set ranking = [(rulesPick)]
	For i = 1:1:$Length(legalOptions, ",") {
		Set optionId = ##class(Contrast.Evidence).OptionOfLetter($Piece(legalOptions, ",", i))
		If (optionId '= "") && (optionId '= rulesPick) Do ranking.%Push(optionId)
	}
	Set reasons = []
	$$$ThrowOnError(..Offered(bundle, .offered))
	Set facts = ##class(Contrast.Evidence).Facts(bundle)
	Set pick = facts.%Get("option:"_rulesPick)
	Set shipmentId = $Select($IsObject(pick): pick.shipmentId, 1: "")
	For kind = "pick", "effect" {
		Set iter = offered.%GetIterator()
		While iter.%GetNext(, .sentence) {
			Continue:((sentence.kind '= kind) || '..Binds(sentence, rulesPick))
			Set sentenceId = sentence.sentenceId
			Set cited = $Case(sentenceId, "pick_hold_review": ..ShortageFact(bundle), "effect_net": "effect:"_shipmentId, : "shipment:"_shipmentId)
			Set line = {"sentenceId": (sentenceId), "factIds": [(cited)]}
			// The reason that a receipt harms no order rests on the shipment and on what receiving it would change.
			If sentenceId = "pick_ask_dock_frees_due_now" Do line.factIds.%Push("effect:"_shipmentId)
			Do reasons.%Push(line)
		}
	}
	Set other = ..Sentence("effect_frees_due_now", bundle, facts)
	If $IsObject(other) && (reasons.%Size() > 0) Do reasons.%Push({"sentenceId": (other.sentenceId), "factIds": (other.mayCite)})
	// A pick no offered sentence explains is a bundle the rules cannot speak for: nothing is proposed, so nothing empty is stored.
	If (reasons.%Size() = 0) || ($Extract(reasons.%Get(0).sentenceId, 1, 5) '= "pick_") {
		$$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "no prepared sentence explains the rules' pick " _ rulesPick))
	}
	$$$ThrowOnError(..Lines(bundle, reasons, .lines, .rendered, .sentenceIds, .cited))
	Set factIds = [("option:"_rulesPick)]
	Set iter = cited.%GetIterator()
	While iter.%GetNext(, .factId) {
		If factId '= ("option:"_rulesPick) Do factIds.%Push(factId)
	}
	Set proposal = {"source": "rules", "aiMode": (mode)}
	If reason = "" {
		Do proposal.%Set("fallbackReason", "", "null")
	} Else {
		Do proposal.%Set("fallbackReason", reason)
	}
	Do proposal.%Set("ranking", ranking), proposal.%Set("factIds", factIds), proposal.%Set("sentenceIds", sentenceIds)
	Do proposal.%Set("questionIds", []), proposal.%Set("rendered", rendered), proposal.%Set("lines", lines)
	Do proposal.%Set("aiRecordId", aiRecordId), proposal.%Set("evidenceRevision", evidenceRevision, "number")
	Quit proposal
}

/// The prepared sentences offered for <var>bundle</var>, in this order: <code>pick_ask_dock_frees_due_now</code>,
/// <code>pick_ask_dock_past_committed</code>, <code>pick_ask_dock_past_eta</code>, <code>pick_chase_supplier</code>,
/// <code>pick_hold_review</code>, <code>effect_net</code>. A sentence is offered only where the rules would write it, so its words are true of the
/// bundle. Each is <code>{sentenceId, kind, optionIds, mayCite, text, reads}</code>: <code>kind</code> is
/// <code>pick</code> or <code>effect</code>; <code>optionIds</code> the options it may explain; <code>mayCite</code>
/// the facts of the bundle it may cite, and no others; <code>text</code> its words as the optional language model is
/// given them, which stay as they were so that its request does not change; <code>reads</code> the words a person
/// reads, from <method>Text</method>. An error status only for a bundle without its shortage fact or one of its three
/// option facts.
ClassMethod Offered(bundle As %DynamicObject, Output offered As %DynamicArray) As %Status
{
	Set offered = []
	If '$IsObject(bundle) Quit ##class(Contrast.Engine).Error("server_error", , "no bundle to offer sentences from")
	Set facts = ##class(Contrast.Evidence).Facts(bundle)
	If ..ShortageFact(bundle) = "" Quit ##class(Contrast.Engine).Error("server_error", , "the bundle lacks its shortage fact")
	For optionId = "ask_dock", "chase_supplier", "hold_review" {
		If '$IsObject(facts.%Get("option:"_optionId)) Return ##class(Contrast.Engine).Error("server_error", , "the bundle lacks the option fact of "_optionId)
	}
	For sentenceId = "pick_ask_dock_frees_due_now", "pick_ask_dock_past_committed", "pick_ask_dock_past_eta", "pick_chase_supplier", "pick_hold_review", "effect_net" {
		Set sentence = ..Sentence(sentenceId, bundle, facts)
		If $IsObject(sentence) Do offered.%Push(sentence)
	}
	Quit $$$OK
}

/// The words a person reads of sentence <var>sentenceId</var> for <var>bundle</var>, with its figures and dates from
/// the bundle; "" when the sentence is not written there. The one writer of a sentence's words on the page.
ClassMethod Text(sentenceId As %String, bundle As %DynamicObject) As %String
{
	If '$IsObject(bundle) Quit ""
	Set sentence = ..Sentence(sentenceId, bundle, ##class(Contrast.Evidence).Facts(bundle))
	Quit $Select($IsObject(sentence): sentence.reads, 1: "")
}

/// The sentences the rules' proposal may write for <var>bundle</var> that are never offered to the language model,
/// in the shape of <method>Offered</method>: <code>effect_frees_due_now</code> when it is written there. The model
/// ranks only what the rules offer it; this sentence says what another shipment would change.
ClassMethod RulesOnly(bundle As %DynamicObject) As %DynamicArray
{
	Set sentences = []
	If '$IsObject(bundle) Quit sentences
	Set sentence = ..Sentence("effect_frees_due_now", bundle, ##class(Contrast.Evidence).Facts(bundle))
	If $IsObject(sentence) Do sentences.%Push(sentence)
	Quit sentences
}

/// The one representation of a proposal's reasons. <var>reasons</var> is <code>[{sentenceId, factIds}]</code> in the
/// order a person reads them. For each, <var>lines</var> gains <code>{text, factIds}</code> with the words a person
/// reads of the sentence for <var>bundle</var> (<method>Text</method>) and the facts as given, <var>rendered</var> the
/// same text and <var>sentenceIds</var> its id; <var>factIds</var> is every line's facts in order, each once. A sentence not offered for the bundle is an error
/// status, and the four lists are then empty.
ClassMethod Lines(bundle As %DynamicObject, reasons As %DynamicArray, Output lines As %DynamicArray, Output rendered As %DynamicArray, Output sentenceIds As %DynamicArray, Output factIds As %DynamicArray) As %Status
{
	Set lines = [], rendered = [], sentenceIds = [], factIds = []
	If '$IsObject(bundle) Quit ##class(Contrast.Engine).Error("server_error", , "no bundle to write the lines from")
	Set facts = ##class(Contrast.Evidence).Facts(bundle), missing = ""
	Set iter = reasons.%GetIterator()
	While iter.%GetNext(, .reasonLine) {
		Set sentence = ..Sentence(reasonLine.sentenceId, bundle, facts)
		If '$IsObject(sentence) {
			Set lines = [], rendered = [], sentenceIds = [], factIds = [], missing = reasonLine.sentenceId
			Quit
		}
		Set cited = []
		Set factIter = reasonLine.factIds.%GetIterator()
		While factIter.%GetNext(, .factId) {
			Do cited.%Push(factId)
			If '$Data(seen(factId)) {
				Do factIds.%Push(factId)
				Set seen(factId) = ""
			}
		}
		Do lines.%Push({"text": (sentence.reads), "factIds": (cited)})
		Do rendered.%Push(sentence.reads), sentenceIds.%Push(reasonLine.sentenceId)
	}
	If missing '= "" Quit ##class(Contrast.Engine).Error("server_error", , "sentence "_missing_" is not offered for this bundle")
	Quit $$$OK
}

/// Whether the offered <var>sentence</var> may explain option <var>optionId</var>.
ClassMethod Binds(sentence As %DynamicObject, optionId As %String) As %Boolean [ Private ]
{
	Set iter = sentence.optionIds.%GetIterator()
	While iter.%GetNext(, .id) {
		If id = optionId Return 1
	}
	Quit 0
}

/// The id of the bundle's shortage fact, "" when it has none.
ClassMethod ShortageFact(bundle As %DynamicObject) As %String [ Private ]
{
	Set iter = bundle.facts.%GetIterator()
	While iter.%GetNext(, .fact) {
		If fact.type = "shortage" Return fact.factId
	}
	Quit ""
}

/// Sentence <var>sentenceId</var> as <method>Offered</method> gives it, when it is offered for <var>bundle</var>
/// (<var>facts</var> its facts by id); "" otherwise. A pick sentence on a shipment names the shipment its option
/// names; <code>effect_net</code> is offered on the shipment of the offered pick sentence, when its effect is computed,
/// for every legal option that names that shipment. The dock is asked about a shipment for one reason, and one pick
/// sentence says it: <code>pick_ask_dock_frees_due_now</code> when its receipt would make orders due now ready and no
/// ready order short (<method>FreedDueNow</method>), else the sentence of the date it is past. That sentence says
/// "the 3 orders due now" or "2 of the 3 orders due now", the shortage's own, only of a shipment that carries this
/// part alone; of one that carries another part too it says "3 orders due now", since those may be the other part's.
ClassMethod Sentence(sentenceId As %String, bundle As %DynamicObject, facts As %DynamicObject) As %DynamicObject [ Private ]
{
	Set part = facts.%Get("part:"_bundle.subjectId)
	Set partName = ##class(Contrast.Evidence).ShortName($Select($IsObject(part) && (part.name '= ""): part.name, 1: bundle.subjectId))
	If sentenceId = "pick_hold_review" {
		If '..Legal(facts, "hold_review") || ..Legal(facts, "chase_supplier") Quit ""
		Set mayCite = [], shortage = ..ShortageFact(bundle)
		For factId = shortage, "part:"_bundle.subjectId, "option:hold_review" {
			If (factId '= "") && $IsObject(facts.%Get(factId)) Do mayCite.%Push(factId)
		}
		Set text = "No shipment of "_partName_" is on the way, so the orders wait for the next day's review."
		Quit {"sentenceId": (sentenceId), "kind": "pick", "optionIds": ["hold_review"], "mayCite": (mayCite), "text": (text), "reads": (text)}
	}
	If sentenceId = "effect_frees_due_now" Quit ..FreesDueNow(bundle, facts)
	If sentenceId = "effect_net" {
		Set shipment = ""
		For pickId = "pick_ask_dock_frees_due_now", "pick_ask_dock_past_committed", "pick_ask_dock_past_eta", "pick_chase_supplier" {
			Set pick = ..Sentence(pickId, bundle, facts)
			If $IsObject(pick) {
				Set shipment = facts.%Get(pick.mayCite.%Get(0))
				Quit
			}
		}
		If '$IsObject(shipment) Quit ""
		Set effect = facts.%Get("effect:"_shipment.shipmentId)
		If '$IsObject(effect) || 'effect.computed Quit ""
		Set optionIds = []
		For optionId = "ask_dock", "chase_supplier" {
			If ..Legal(facts, optionId) && (facts.%Get("option:"_optionId).shipmentId = shipment.shipmentId) Do optionIds.%Push(optionId)
		}
		// A count of one takes the singular: "1 more order ready, 1 other short".
		Set text = "After a verified receipt with an expiry date: "_effect.ordersGained_" more "_..Counted(effect.ordersGained, "order")_" ready, "_effect.ordersLost_" "_..Counted(effect.ordersLost, "other")_" short"_..ShortOf(effect, facts)_", net "_effect.netOrders_" "_..Counted(effect.netOrders, "order")_" and "_effect.netBaskets_" "_..Counted(effect.netBaskets, "basket")_"."
		// What a receipt would change, said of the shipment by its supplier, the orders it costs said to be ready ones.
		Set lost = $Case(+effect.ordersLost, 0: "none become short", 1: "1 ready order becomes short"_..ShortOf(effect, facts), : effect.ordersLost_" ready orders become short"_..ShortOf(effect, facts))
		Set reads = "If the "_..Supplier(shipment)_" shipment is received with an expiry date: "_effect.ordersGained_" more "_..Counted(effect.ordersGained, "order")_" ready, "_lost_"; net "_effect.netOrders_" "_..Counted(effect.netOrders, "order")_" and "_effect.netBaskets_" "_..Counted(effect.netBaskets, "basket")_"."
		Quit {"sentenceId": (sentenceId), "kind": "effect", "optionIds": (optionIds), "mayCite": [(effect.factId), (shipment.factId)], "text": (text), "reads": (reads)}
	}
	Set optionId = $Case(sentenceId, "pick_ask_dock_frees_due_now": "ask_dock", "pick_ask_dock_past_committed": "ask_dock", "pick_ask_dock_past_eta": "ask_dock", "pick_chase_supplier": "chase_supplier", : "")
	If optionId = "" Quit ""
	If '..Legal(facts, optionId) Quit ""
	If (optionId = "chase_supplier") && ..Legal(facts, "ask_dock") Quit ""
	Set option = facts.%Get("option:"_optionId)
	Set shipment = $Select(option.shipmentId '= "": facts.%Get("shipment:"_option.shipmentId), 1: "")
	If '$IsObject(shipment) Quit ""
	Set freed = $Select(optionId = "ask_dock": ..FreedDueNow(facts.%Get("effect:"_shipment.shipmentId)), 1: 0)
	If (sentenceId = "pick_ask_dock_frees_due_now") && (freed < 1) Quit ""
	If (sentenceId = "pick_ask_dock_past_committed") && ((freed > 0) || 'shipment.pastCommitted) Quit ""
	If (sentenceId = "pick_ask_dock_past_eta") && ((freed > 0) || shipment.pastCommitted) Quit ""
	// Whether the shipment carries this part alone decides what its count of freed orders may be said of.
	Set quantity = 0, alone = 1
	Set iter = shipment.lines.%GetIterator()
	While iter.%GetNext(, .line) {
		If line.partId = bundle.subjectId { Set quantity = quantity + line.quantity } Else { Set alone = 0 }
	}
	// The quantity says its unit once: "440 packs of candy canes" for a part sold in packs.
	Set what = "Shipment "_$Extract(shipment.shipmentId, 1, 8)_" from "_$Select(shipment.name '= "": shipment.name, 1: shipment.supplierId)_" ("_##class(Contrast.Evidence).Quantity(quantity, $Select($IsObject(part) && (part.name '= ""): part.name, 1: bundle.subjectId))_")"
	Set mayCite = [(shipment.factId), (option.factId)]
	Set reads = ""
	If sentenceId = "pick_ask_dock_frees_due_now" {
		// The effect counts every order the receipt would make ready, whatever held it back. A shipment of this part
		// alone can free only orders this part holds back, so its count is said of the orders due now that are short
		// of the part, as the shortage counts them: all of them or some. A shipment that also carries another part
		// may free that part's orders and none of this shortage's, so its count is said as a count and no more.
		If alone {
			Set shortage = facts.%Get(..ShortageFact(bundle)), dueNow = 0
			If $IsObject(shortage) && $IsObject(shortage.shortageByDueGroup) Set dueNow = shortage.shortageByDueGroup.overdue + shortage.shortageByDueGroup.today
			If dueNow < freed Set dueNow = freed
			Set orders = $Select(freed < dueNow: freed_" of the "_dueNow_" orders due now", dueNow = 1: "the order due now", 1: "the "_dueNow_" orders due now")
		} Else {
			Set orders = freed_" "_..Counted(freed, "order")_" due now"
		}
		If $Extract(shipment.eta, 1, 10) '= "" Set what = what_", expected "_##class(Contrast.Evidence).SentenceDate(shipment.eta, bundle.planningDate)_","
		Set text = what_" would make "_orders_" ready with none becoming short, so the dock is asked about it first."
		Set mayCite = [(shipment.factId), ("effect:"_shipment.shipmentId), (option.factId)]
	} ElseIf sentenceId = "pick_ask_dock_past_committed" {
		Set date = ##class(Contrast.Evidence).SentenceDate(shipment.committedDelivery, bundle.planningDate)
		Set text = what_" is past its promised date of "_date_"."
		Set text = text_" "_..HowChosen(bundle)
		// The rule said as its reason: a shipment past its promised date may already be at the dock, and asking costs nothing.
		Set reads = what_" is "_..DaysPast(shipment.committedDelivery, bundle.planningDate)_"past its promised date of "_date_", so it may already be at the dock, and asking costs nothing."
	} ElseIf sentenceId = "pick_ask_dock_past_eta" {
		Set text = what_" is past its expected arrival of "_##class(Contrast.Evidence).SentenceDate(shipment.eta, bundle.planningDate)_"."
	} Else {
		Set text = what_" is the next one promised, for "_##class(Contrast.Evidence).SentenceDate(shipment.committedDelivery, bundle.planningDate)_"."
		For target = "committed", "requested" {
			Set factId = "supplier:"_shipment.supplierId_"/"_target
			If $IsObject(facts.%Get(factId)) Do mayCite.%Push(factId)
		}
	}
	Quit {"sentenceId": (sentenceId), "kind": "pick", "optionIds": [(optionId)], "mayCite": (mayCite), "text": (text), "reads": ($Select(reads '= "": reads, 1: text))}
}

/// Sentence <code>effect_frees_due_now</code> for <var>bundle</var> (<var>facts</var> its facts by id), or "": written
/// when orders due now (overdue or due today) are short of the part, the shipment of the offered pick sentence would
/// not make them all ready with none becoming short, and another undelivered shipment of the part would, by its
/// computed effect. Of those shipments the one expected first is named,
/// ties by shipment id. It explains no option: the rules' options and their order stay as they are, and the sentence
/// only says what the other shipment would change.
ClassMethod FreesDueNow(bundle As %DynamicObject, facts As %DynamicObject) As %DynamicObject [ Private ]
{
	Set shortage = facts.%Get(..ShortageFact(bundle))
	If '$IsObject(shortage) || '$IsObject(shortage.shortageByDueGroup) Quit ""
	Set dueNow = shortage.shortageByDueGroup.overdue + shortage.shortageByDueGroup.today
	If dueNow < 1 Quit ""
	Set picked = ""
	For pickId = "pick_ask_dock_frees_due_now", "pick_ask_dock_past_committed", "pick_ask_dock_past_eta", "pick_chase_supplier" {
		Set pick = ..Sentence(pickId, bundle, facts)
		If $IsObject(pick) {
			Set picked = facts.%Get(pick.mayCite.%Get(0))
			Quit
		}
	}
	If $IsObject(picked) && ..Frees(facts.%Get("effect:"_picked.shipmentId), dueNow) Quit ""
	Set iter = bundle.facts.%GetIterator()
	While iter.%GetNext(, .fact) {
		Continue:(fact.type '= "shipment")
		Continue:($IsObject(picked) && (fact.shipmentId = picked.shipmentId))
		Continue:'..Frees(facts.%Get("effect:"_fact.shipmentId), dueNow)
		// Expected first: a shipment with no expected date comes after every one that has one.
		Set eta = $Extract(fact.eta, 1, 10)
		Set found($Select(eta = "": "9999-99-99", 1: eta), fact.shipmentId) = fact
	}
	Set eta = $Order(found(""))
	If eta = "" Quit ""
	Set shipment = found(eta, $Order(found(eta, "")))
	Set effect = facts.%Get("effect:"_shipment.shipmentId)
	Set quantity = 0
	Set iter = shipment.lines.%GetIterator()
	While iter.%GetNext(, .line) {
		If line.partId = bundle.subjectId Set quantity = quantity + line.quantity
	}
	Set part = facts.%Get("part:"_bundle.subjectId)
	Set what = "The shipment from "_..Supplier(shipment)_" ("_##class(Contrast.Evidence).Quantity(quantity, $Select($IsObject(part) && (part.name '= ""): part.name, 1: bundle.subjectId))_")"
	If $Extract(shipment.eta, 1, 10) '= "" Set what = what_", expected "_##class(Contrast.Evidence).SentenceDate(shipment.eta, bundle.planningDate)_","
	Set orders = $Select(dueNow = 1: "the order due now", 1: "the "_dueNow_" orders due now")
	Set reads = what_" would make "_orders_" ready with none becoming short."
	Quit {"sentenceId": "effect_frees_due_now", "kind": "effect", "optionIds": [], "mayCite": [(effect.factId), (shipment.factId)], "text": (reads), "reads": (reads)}
}

/// Whether <var>effect</var>, a shipment's effect fact, is computed and makes at least <var>dueNow</var> orders due now
/// (overdue or due today) ready while no ready order becomes short.
ClassMethod Frees(effect As %DynamicObject, dueNow As %Integer) As %Boolean [ Private ]
{
	If '$IsObject(effect) || 'effect.computed || (effect.ordersLost '= 0) Quit 0
	If '$IsObject(effect.gainedByDueGroup) Quit 0
	Quit (effect.gainedByDueGroup.overdue + effect.gainedByDueGroup.today) >= dueNow
}

/// How many orders due now (overdue or due today) the receipt behind <var>effect</var>, a shipment's effect fact,
/// would make ready when it would make no ready order short; 0 when it would make one short, when it would make no
/// order due now ready, and when the effect is not computed. The engine names the shipment the dock is asked about
/// first by the same test.
ClassMethod FreedDueNow(effect As %DynamicObject) As %Integer [ Private ]
{
	If '$IsObject(effect) || 'effect.computed || (effect.ordersLost '= 0) Quit 0
	If '$IsObject(effect.gainedByDueGroup) Quit 0
	Quit effect.gainedByDueGroup.overdue + effect.gainedByDueGroup.today
}

/// How the rules came to ask the dock about a shipment that is past its promised date, said after the reason that
/// names it in the words the optional language model is given (<method>Offered</method>); a person reads the reason
/// of <method>Text</method>. The rules look first for a receipt that would make orders due now ready with no ready
/// order becoming short, and they can look only among the effects that are calculated: the engine calculates those
/// of a limited number of shipments, and none while they are still being worked out. So the sentence speaks of
/// calculated effects and never of every shipment. A bundle made before the rules looked for such a receipt may
/// hold one (<method>FreedDueNow</method>): of that bundle only the rule of the date is said.
ClassMethod HowChosen(bundle As %DynamicObject) As %String [ Private ]
{
	Set rule = " about a shipment that is past its promised date, the largest first."
	Set iter = bundle.facts.%GetIterator()
	While iter.%GetNext(, .fact) {
		If (fact.type = "effect") && (..FreedDueNow(fact) > 0) Return "The rules ask"_rule
	}
	Quit "No receipt whose effect is calculated would make orders due now ready with no ready order becoming short, so the rules ask"_rule
}

/// The supplier of a shipment fact as a sentence names it: its name, else its supplier's id.
ClassMethod Supplier(shipment As %DynamicObject) As %String [ Private ]
{
	Quit $Select(shipment.name '= "": shipment.name, 1: shipment.supplierId)
}

/// How long <var>date</var> (a promised date, <code>YYYY-MM-DD</code> or a date-time) lies before
/// <var>planningDate</var>, as the words before "past": "2 days " or "1 day "; "" when it is not before it or either
/// date cannot be read.
ClassMethod DaysPast(date As %String, planningDate As %String) As %String [ Private ]
{
	Set from = $ZDateH($Extract(date, 1, 10), 3, , , , , , , ""), to = $ZDateH($Extract(planningDate, 1, 10), 3, , , , , , , "")
	If (from = "") || (to = "") || (to <= from) Quit ""
	Quit (to - from)_" "_..Counted(to - from, "day")_" "
}

/// <var>word</var> for a count of <var>n</var>: the singular for 1 or -1, else the plural with "s".
ClassMethod Counted(n As %Integer, word As %String) As %String [ Private ]
{
	Quit word_$Select($ZAbs(n) = 1: "", 1: "s")
}

/// What the orders an effect costs become short of, as the words that follow "others short": " of gingerbread
/// cookies" for one ingredient, " of gingerbread cookies and ribbons" for two, and " of gingerbread cookies and 2 other
/// ingredients" for more, the first being the one the most orders become short of. The engine's list on the effect
/// gives the ingredients in that order; each is named by the bundle's part fact, else the product's record, else its
/// id, in its short form. "" when the effect carries no list or an empty one, so the sentence keeps its shorter form.
ClassMethod ShortOf(effect As %DynamicObject, facts As %DynamicObject) As %String
{
	If '$IsObject(effect) || (effect.%GetTypeOf("lostByPart") '= "array") Quit ""
	Set count = effect.lostByPart.%Size()
	If count = 0 Quit ""
	Set first = ..IngredientName(effect.lostByPart.%Get(0).partId, facts)
	If count = 1 Quit " of "_first
	If count = 2 Quit " of "_first_" and "_..IngredientName(effect.lostByPart.%Get(1).partId, facts)
	Quit " of "_first_" and "_(count - 1)_" other ingredients"
}

/// The short name of ingredient <var>partId</var> for a sentence: from its part fact in <var>facts</var>, else from
/// the product's record, else its id.
ClassMethod IngredientName(partId As %String, facts As %DynamicObject) As %String [ Private ]
{
	Set fact = facts.%Get("part:"_partId), name = ""
	If $IsObject(fact) Set name = fact.name
	If name = "" {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT name FROM SC_Data.Product WHERE uid = ?", partId)
		If (rs.%SQLCODE = 0) && rs.%Next() Set name = rs.%GetData(1)
	}
	Quit ##class(Contrast.Evidence).ShortName($Select(name '= "": name, 1: partId))
}

/// Whether option <var>optionId</var> is legal in the bundle whose facts by id are <var>facts</var>.
ClassMethod Legal(facts As %DynamicObject, optionId As %String) As %Boolean [ Private ]
{
	Set option = facts.%Get("option:"_optionId)
	Quit $IsObject(option) && ''option.legal
}

}
