/// One row per first-start stage, so a start resumes where the last one stopped and never repeats a load.
/// <p>The stage runner in <class>Contrast.Setup</class> is the only writer: it writes <code>running</code>, calls the
/// stage's body, and writes <code>done</code> or <code>failed</code> with the detail the body returns.
/// This class holds the columns only.</p>
Class Contrast.Data.InstallStage Extends %Persistent
{

/// The stage, in the order the runner takes them.
Property stage As %String(MAXLEN = 12, VALUELIST = ",instance,ipm,code,data,workspace,product_loop") [ Required ];

/// Where the stage stands.
Property state As %String(MAXLEN = 8, VALUELIST = ",pending,running,done,failed") [ Required ];

/// How many times the stage has been started.
Property attempt As %Integer [ Required ];

/// The version of the contrast module that ran the stage.
Property moduleVersion As %String(MAXLEN = 40) [ Required ];

/// The version of the supply chain product the stage ran against.
Property productVersion As %String(MAXLEN = 40) [ Required ];

/// The detail the stage's body returned, as JSON: for stage data the whole import check report, for every other stage
/// at most 2,000 characters.
Property detail As %Stream.GlobalCharacter;

/// When the stage last started and ended (UTC).
Property startedAt As %TimeStamp;

Property endedAt As %TimeStamp;

Index KeyIdx On stage [ Unique ];

Storage Default
{
<Data name="InstallStageDefaultData">
<Value name="1">
<Value>%%CLASSNAME</Value>
</Value>
<Value name="2">
<Value>stage</Value>
</Value>
<Value name="3">
<Value>state</Value>
</Value>
<Value name="4">
<Value>attempt</Value>
</Value>
<Value name="5">
<Value>moduleVersion</Value>
</Value>
<Value name="6">
<Value>productVersion</Value>
</Value>
<Value name="7">
<Value>detail</Value>
</Value>
<Value name="8">
<Value>startedAt</Value>
</Value>
<Value name="9">
<Value>endedAt</Value>
</Value>
</Data>
<DataLocation>^Contrast.Data.InstallStageD</DataLocation>
<DefaultData>InstallStageDefaultData</DefaultData>
<IdLocation>^Contrast.Data.InstallStageD</IdLocation>
<IndexLocation>^Contrast.Data.InstallStageI</IndexLocation>
<StreamLocation>^Contrast.Data.InstallStageS</StreamLocation>
<Type>%Storage.Persistent</Type>
}

}
