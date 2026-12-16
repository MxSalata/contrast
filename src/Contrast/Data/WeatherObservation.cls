/// One hourly humidity reading, shared by every workspace.
/// <p>This class holds the columns only.</p>
Class Contrast.Data.WeatherObservation Extends %Persistent
{

Property source As %String(MAXLEN = 8, VALUELIST = ",live,fixture") [ Required ];

/// The UTC hour of the reading.
Property observedAt As %TimeStamp [ Required ];

Property locationId As %String(MAXLEN = 16) [ Required ];

/// 0 to 100.
Property relativeHumidityPct As %Integer [ Required ];

/// When the row was written.
Property fetchedAt As %TimeStamp [ Required ];

Index KeyIdx On (source, observedAt) [ Unique ];

Storage Default
{
<Data name="WeatherObservationDefaultData">
<Value name="1">
<Value>%%CLASSNAME</Value>
</Value>
<Value name="2">
<Value>source</Value>
</Value>
<Value name="3">
<Value>observedAt</Value>
</Value>
<Value name="4">
<Value>locationId</Value>
</Value>
<Value name="5">
<Value>relativeHumidityPct</Value>
</Value>
<Value name="6">
<Value>fetchedAt</Value>
</Value>
</Data>
<DataLocation>^Contrast.Data.WeatherObseECA9D</DataLocation>
<DefaultData>WeatherObservationDefaultData</DefaultData>
<IdLocation>^Contrast.Data.WeatherObseECA9D</IdLocation>
<IndexLocation>^Contrast.Data.WeatherObseECA9I</IndexLocation>
<StreamLocation>^Contrast.Data.WeatherObseECA9S</StreamLocation>
<Type>%Storage.Persistent</Type>
}

}
