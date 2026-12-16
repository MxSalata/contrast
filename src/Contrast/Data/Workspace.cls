/// One row per workspace: its identity, its rule settings and its counters.
/// <p>This class holds the columns only.</p>
Class Contrast.Data.Workspace Extends %Persistent
{

/// The workspace id, which is also the workspace of the row.
Property id As %String(MAXLEN = 32) [ Required ];

Property kind As %String(MAXLEN = 10, VALUELIST = ",base,scenario,visitor") [ Required ];

/// Fixed when the workspace is created.
Property scenario As %String(MAXLEN = 10, VALUELIST = ",friday,monday") [ Required ];

/// The owning visitor; empty for base and monday.
Property visitorId As %String(MAXLEN = 16);

/// The current generation.
Property generation As %Integer [ Required ];

/// The workspace revision: one more with every workspace event.
Property revision As %Integer [ Required ];

/// The highest plan revision published in the generation.
Property planRevision As %Integer [ Required ];

Property currentPlanId As %String(MAXLEN = 32) [ Required ];

Property state As %String(MAXLEN = 8, VALUELIST = ",active,expired,purged") [ Required ];

Property snapshotId As %String(MAXLEN = 32) [ Required ];

Property planningDate As %Date [ Required ];

Property shelfLifeDays As %Integer [ Required ];

/// Whether a lot that expires on the last day of the shelf life may ship: counts (it may) or too_soon (it may not).
/// A row made before this setting existed holds none, and reads as counts.
Property shelfLifeLastDay As %String(MAXLEN = 8, VALUELIST = ",counts,too_soon");

Property priorityRule As %String(MAXLEN = 32, VALUELIST = ",committed_placed_id,requested_placed_id") [ Required ];

Property overdueBasis As %String(MAXLEN = 16, VALUELIST = ",past_committed,past_eta") [ Required ];

/// An IANA time zone name.
Property timeZone As %String(MAXLEN = 64) [ Required ];

Property aiPreference As %String(MAXLEN = 8, VALUELIST = ",live,rules") [ Required ];

/// The digest of the current rule settings.
Property rulesHash As %String(MAXLEN = 64) [ Required ];

/// Product issues raised in this generation.
Property issuesRaised As %Integer [ Required ];

/// Analyses started in this generation.
Property analysesRun As %Integer [ Required ];

/// The last 20 reset instants, newest first, as JSON.
Property resetTimes As %String(MAXLEN = 16000) [ Required ];

/// Over all generations, kept after a purge.
Property releasesTotal As %Integer [ Required ];

/// Over all generations, kept after a purge.
Property decisionsTotal As %Integer [ Required ];

/// Over all generations, kept after a purge.
Property resetsTotal As %Integer [ Required ];

Property createdAt As %TimeStamp [ Required ];

Property generationStartedAt As %TimeStamp [ Required ];

Property expiredAt As %TimeStamp;

Property purgedAt As %TimeStamp;

Index KeyIdx On id [ Unique ];

Index KindStateIdx On (kind, state);

Index VisitorIdIdx On visitorId;

Storage Default
{
<Data name="WorkspaceDefaultData">
<Value name="1">
<Value>%%CLASSNAME</Value>
</Value>
<Value name="2">
<Value>id</Value>
</Value>
<Value name="3">
<Value>kind</Value>
</Value>
<Value name="4">
<Value>scenario</Value>
</Value>
<Value name="5">
<Value>visitorId</Value>
</Value>
<Value name="6">
<Value>generation</Value>
</Value>
<Value name="7">
<Value>revision</Value>
</Value>
<Value name="8">
<Value>planRevision</Value>
</Value>
<Value name="9">
<Value>currentPlanId</Value>
</Value>
<Value name="10">
<Value>state</Value>
</Value>
<Value name="11">
<Value>snapshotId</Value>
</Value>
<Value name="12">
<Value>planningDate</Value>
</Value>
<Value name="13">
<Value>shelfLifeDays</Value>
</Value>
<Value name="14">
<Value>priorityRule</Value>
</Value>
<Value name="15">
<Value>overdueBasis</Value>
</Value>
<Value name="16">
<Value>timeZone</Value>
</Value>
<Value name="17">
<Value>aiPreference</Value>
</Value>
<Value name="18">
<Value>rulesHash</Value>
</Value>
<Value name="19">
<Value>issuesRaised</Value>
</Value>
<Value name="20">
<Value>analysesRun</Value>
</Value>
<Value name="21">
<Value>resetTimes</Value>
</Value>
<Value name="22">
<Value>releasesTotal</Value>
</Value>
<Value name="23">
<Value>decisionsTotal</Value>
</Value>
<Value name="24">
<Value>resetsTotal</Value>
</Value>
<Value name="25">
<Value>createdAt</Value>
</Value>
<Value name="26">
<Value>generationStartedAt</Value>
</Value>
<Value name="27">
<Value>expiredAt</Value>
</Value>
<Value name="28">
<Value>purgedAt</Value>
</Value>
<Value name="29">
<Value>shelfLifeLastDay</Value>
</Value>
</Data>
<DataLocation>^Contrast.Data.WorkspaceD</DataLocation>
<DefaultData>WorkspaceDefaultData</DefaultData>
<IdLocation>^Contrast.Data.WorkspaceD</IdLocation>
<IndexLocation>^Contrast.Data.WorkspaceI</IndexLocation>
<StreamLocation>^Contrast.Data.WorkspaceS</StreamLocation>
<Type>%Storage.Persistent</Type>
}

}
