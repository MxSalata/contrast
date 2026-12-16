/// The link between one evidence revision and its one product issue; also the humidity decision of the base workspace.
/// <p>This class holds the columns only.</p>
Class Contrast.Data.DecisionIssue Extends %Persistent
{

/// The workspace the row belongs to.
Property workspaceId As %String(MAXLEN = 32) [ Required ];

/// The workspace generation the row was written in.
Property generation As %Integer [ Required ];

Property id As %String(MAXLEN = 64) [ Required ];

Property subjectKind As %String(MAXLEN = 10, VALUELIST = ",shortage,humidity") [ Required ];

/// The shortage or exposure episode.
Property episodeId As %String(MAXLEN = 48) [ Required ];

Property evidenceRevision As %Integer [ Required ];

Property route As %String(MAXLEN = 4, VALUELIST = ",kpi,api") [ Required ];

/// 1 when no product issue exists.
Property simulated As %Boolean [ Required ];

Property productIssueUid As %String(MAXLEN = 64);

Property state As %String(MAXLEN = 20, VALUELIST = ",raising,analysing,awaiting_decision,deciding,decided,superseded,cancelled,failed") [ Required ];

Property decisionDigest As %String(MAXLEN = 64) [ Required ];

Property bundleHash As %String(MAXLEN = 64);

/// Option letters, comma separated, in table order.
Property legalOptions As %String(MAXLEN = 8) [ Required ];

Property rulesPick As %String(MAXLEN = 16, VALUELIST = ",ask_dock,chase_supplier,hold_review,inspect,dismiss") [ Required ];

Property rulesPickShipmentId As %String(MAXLEN = 36);

Property workflowTaskId As %String(MAXLEN = 16);

Property aiRecordId As %String(MAXLEN = 32);

Property analysisOperationId As %String(MAXLEN = 32);

/// Set once.
Property selectedOption As %String(MAXLEN = 16, VALUELIST = ",ask_dock,chase_supplier,hold_review,inspect,dismiss");

Property comment As %String(MAXLEN = 500);

Property decidedBy As %String(MAXLEN = 8, VALUELIST = ",local,visitor,product");

Property choiceSource As %String(MAXLEN = 16, VALUELIST = ",panel,product_worklist");

/// The last value read from the product, kept as the product wrote it.
Property productStatus As %String(MAXLEN = 32);

/// The last value read from the product, kept as the product wrote it.
Property productResolutionType As %String(MAXLEN = 32);

Property raisedAt As %TimeStamp [ Required ];

Property linkedAt As %TimeStamp;

Property decidedAt As %TimeStamp;

Property closedAt As %TimeStamp;

/// For a damp spell decided with inspect: when its inspection task was answered Done, by a person in the product's
/// Workflow inbox or with Mark inspected on Contrast's task page.
Property inspectedAt As %TimeStamp;

/// The correlation id of the request that caused the row, or one minted for a service.
Property correlationId As %String(MAXLEN = 64) [ Required ];

Index KeyIdx On (workspaceId, id) [ Unique ];

Index WsGenEpisodeIdEvidenceRevisionSubjectKindIdx On (workspaceId, generation, episodeId, evidenceRevision, subjectKind) [ Unique ];

Index ProductIssueUidIdx On productIssueUid [ Unique ];

Index WsGenStateIdx On (workspaceId, generation, state);

Storage Default
{
<Data name="DecisionIssueDefaultData">
<Value name="1">
<Value>%%CLASSNAME</Value>
</Value>
<Value name="2">
<Value>workspaceId</Value>
</Value>
<Value name="3">
<Value>generation</Value>
</Value>
<Value name="4">
<Value>id</Value>
</Value>
<Value name="5">
<Value>subjectKind</Value>
</Value>
<Value name="6">
<Value>episodeId</Value>
</Value>
<Value name="7">
<Value>evidenceRevision</Value>
</Value>
<Value name="8">
<Value>route</Value>
</Value>
<Value name="9">
<Value>simulated</Value>
</Value>
<Value name="10">
<Value>productIssueUid</Value>
</Value>
<Value name="11">
<Value>state</Value>
</Value>
<Value name="12">
<Value>decisionDigest</Value>
</Value>
<Value name="13">
<Value>bundleHash</Value>
</Value>
<Value name="14">
<Value>legalOptions</Value>
</Value>
<Value name="15">
<Value>rulesPick</Value>
</Value>
<Value name="16">
<Value>rulesPickShipmentId</Value>
</Value>
<Value name="17">
<Value>workflowTaskId</Value>
</Value>
<Value name="18">
<Value>aiRecordId</Value>
</Value>
<Value name="19">
<Value>analysisOperationId</Value>
</Value>
<Value name="20">
<Value>selectedOption</Value>
</Value>
<Value name="21">
<Value>comment</Value>
</Value>
<Value name="22">
<Value>decidedBy</Value>
</Value>
<Value name="23">
<Value>choiceSource</Value>
</Value>
<Value name="24">
<Value>productStatus</Value>
</Value>
<Value name="25">
<Value>productResolutionType</Value>
</Value>
<Value name="26">
<Value>raisedAt</Value>
</Value>
<Value name="27">
<Value>linkedAt</Value>
</Value>
<Value name="28">
<Value>decidedAt</Value>
</Value>
<Value name="29">
<Value>closedAt</Value>
</Value>
<Value name="30">
<Value>correlationId</Value>
</Value>
<Value name="31">
<Value>inspectedAt</Value>
</Value>
</Data>
<DataLocation>^Contrast.Data.DecisionIssueD</DataLocation>
<DefaultData>DecisionIssueDefaultData</DefaultData>
<IdLocation>^Contrast.Data.DecisionIssueD</IdLocation>
<IndexLocation>^Contrast.Data.DecisionIssueI</IndexLocation>
<StreamLocation>^Contrast.Data.DecisionIssueS</StreamLocation>
<Type>%Storage.Persistent</Type>
}

}
