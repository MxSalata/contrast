/// One damp spell, shared by every workspace; the source of the exposure cube.
/// <p>This class holds the columns only.</p>
Class Contrast.Data.ExposureEpisode Extends %Persistent
{

/// The cube over this table is kept current from the changes recorded here.
Parameter DSTIME = "AUTO";

Property id As %String(MAXLEN = 32) [ Required ];

Property source As %String(MAXLEN = 8, VALUELIST = ",live,fixture") [ Required ];

Property state As %String(MAXLEN = 8, VALUELIST = ",active,ended") [ Required ];

/// UTC hour.
Property firstHourAt As %TimeStamp [ Required ];

/// UTC hour.
Property lastHourAt As %TimeStamp [ Required ];

Property hours As %Integer [ Required ];

Property peakPct As %Integer [ Required ];

/// In force when it opened.
Property thresholdPct As %Integer [ Required ];

/// In force when it opened.
Property minHours As %Integer [ Required ];

/// 1 for the newest episode of the weather source in use, else 0.
Property isNewest As %Boolean [ Required ];

Property openedAt As %TimeStamp [ Required ];

Property endedAt As %TimeStamp;

Index KeyIdx On id [ Unique ];

Index SourceFirstHourAtIdx On (source, firstHourAt);

Index IsNewestIdx On isNewest;

Storage Default
{
<Data name="ExposureEpisodeDefaultData">
<Value name="1">
<Value>%%CLASSNAME</Value>
</Value>
<Value name="2">
<Value>id</Value>
</Value>
<Value name="3">
<Value>source</Value>
</Value>
<Value name="4">
<Value>state</Value>
</Value>
<Value name="5">
<Value>firstHourAt</Value>
</Value>
<Value name="6">
<Value>lastHourAt</Value>
</Value>
<Value name="7">
<Value>hours</Value>
</Value>
<Value name="8">
<Value>peakPct</Value>
</Value>
<Value name="9">
<Value>thresholdPct</Value>
</Value>
<Value name="10">
<Value>minHours</Value>
</Value>
<Value name="11">
<Value>isNewest</Value>
</Value>
<Value name="12">
<Value>openedAt</Value>
</Value>
<Value name="13">
<Value>endedAt</Value>
</Value>
</Data>
<DataLocation>^Contrast.Data.ExposureEpisodeD</DataLocation>
<DefaultData>ExposureEpisodeDefaultData</DefaultData>
<IdLocation>^Contrast.Data.ExposureEpisodeD</IdLocation>
<IndexLocation>^Contrast.Data.ExposureEpisodeI</IndexLocation>
<StreamLocation>^Contrast.Data.ExposureEpisodeS</StreamLocation>
<Type>%Storage.Persistent</Type>
}

}
