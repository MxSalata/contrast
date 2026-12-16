/// A stand-in for the live weather service, for the instance tests only: accepted only with
/// <code>CONTRAST_TEST_MODE</code> 1, and otherwise refused as <code>not_found</code> like every test hook.
/// <p>A test sets <code>CONTRAST_WEATHER_SOURCE</code> to <code>live</code> through
/// <code>^Contrast.Config("setting", ...)</code>, calls <method>Set</method>, runs one pass with
/// <code>Contrast.BS.WeatherService.TestRun</code>, and at its end restores the setting and calls
/// <method>Clear</method>. While the stub is set, the live source reads it and no request leaves the machine.</p>
/// <p>Its control is <code>^Contrast.TestWeather("stub") = $ListBuild(kind, ageMinutes, newest hour)</code>, the
/// newest hour fixed when it is set, so a pass that runs across a full hour answers the hours the test expects. The
/// hours it has answered are noted under <code>^Contrast.TestWeather("observed")</code>, so <method>Clear</method>
/// removes exactly the rows its passes wrote.</p>
Class Contrast.Weather.Stub [ Abstract ]
{

/// The number of hourly readings one fetch answers.
Parameter HOURS = 48;

/// Sets the stub: <var>kind</var> <code>dry</code> (48 hourly readings at 60%), <code>damp</code> (the same with the
/// last 5 hours at 85%), <code>gap</code> (two damp runs of <code>CONTRAST_HUMIDITY_MIN_HOURS</code> hours at 85%, the
/// newest one ending with the newest reading, and the one hour between them not answered) or <code>fail</code> (every
/// fetch fails and nothing is stored). The newest reading is <var>ageMinutes</var> before <var>now</var> (a UTC time
/// stamp; the clock when it is ""), taken down to its UTC hour, and that hour is fixed until the stub is set again.
/// Refused as <code>not_found</code> outside test mode and as <code>bad_request</code> for another kind, a negative age
/// or a <var>now</var> that is not a time stamp.
ClassMethod Set(kind As %String, ageMinutes As %Integer = 0, now As %TimeStamp = "") As %Status
{
	Set sc = ..Gate()
	If $$$ISERR(sc) Quit sc
	If (kind '= "dry") && (kind '= "damp") && (kind '= "gap") && (kind '= "fail") {
		Quit ##class(Contrast.Engine).Error("bad_request", {"field": "kind", "reason": "not_allowed"}, "kind: not_allowed")
	}
	If (ageMinutes '= (ageMinutes \ 1)) || (ageMinutes < 0) {
		Quit ##class(Contrast.Engine).Error("bad_request", {"field": "ageMinutes", "reason": "out_of_range"}, "ageMinutes: out_of_range")
	}
	If now = "" Set now = ##class(Contrast.Weather.Readings).Now()
	If $$$ISERR(##class(%Library.TimeStamp).IsValid(now)) {
		Quit ##class(Contrast.Engine).Error("bad_request", {"field": "now", "reason": "not_a_time_stamp"}, "now: not_a_time_stamp")
	}
	Set ^Contrast.TestWeather("stub") = $ListBuild(kind, +ageMinutes, ..HourBefore(now, +ageMinutes))
	Quit $$$OK
}

/// The hour number (of <code>Contrast.Weather.Readings.Hour</code>) of the newest reading the stub answers, or ""
/// when it is not set.
ClassMethod NewestHour() As %String
{
	If ..Kind() = "" Quit ""
	Quit $ListGet(^Contrast.TestWeather("stub"), 3)
}

/// A test's own clean-up, never called by the start: removes the <code>live</code> readings the stub answered and the
/// <code>live</code> episodes that began at one of them, removes the control, and when no episode is left with
/// <code>isNewest</code> 1 gives it back to the newest episode of the source in use, so call it after the source is
/// restored. One transaction. Refused as <code>not_found</code> outside test mode.
ClassMethod Clear() As %Status
{
	Set sc = ..Gate()
	If $$$ISERR(sc) Quit sc
	Try {
		TStart
		Set at = "", changed = 0
		For {
			Set at = $Order(^Contrast.TestWeather("observed", at))
			Quit:at=""
			&sql(DELETE FROM Contrast_Data.WeatherObservation WHERE source = 'live' AND observedAt = :at)
			If SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "a stub reading was not removed: SQLCODE "_SQLCODE))
			&sql(DELETE FROM Contrast_Data.ExposureEpisode WHERE source = 'live' AND firstHourAt = :at)
			If SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "a stub episode was not removed: SQLCODE "_SQLCODE))
			If (SQLCODE = 0) && (%ROWCOUNT > 0) Set changed = 1
		}
		&sql(SELECT COUNT(*) INTO :held FROM Contrast_Data.ExposureEpisode WHERE isNewest = 1)
		If SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "isNewest was not read: SQLCODE "_SQLCODE))
		If held = 0 {
			Set source = ##class(Contrast.Weather.Status).SourceInUse()
			If ##class(Contrast.Weather.Episodes).MarkNewest(##class(Contrast.Weather.Episodes).Newest(source)) Set changed = 1
			Set ^Contrast.Weather("isNewestSource") = source
		}
		If changed Do ##class(Contrast.BS.HandoffWorker).MarkCubes(##class(Contrast.Weather.Readings).Now())
		Kill ^Contrast.TestWeather
		TCommit
	} Catch ex {
		While $TLevel > 0 { TRollback 1 }
		Set sc = ex.AsStatus()
	}
	Quit sc
}

/// The kind set, or "" when test mode is off or the stub is not set.
ClassMethod Kind() As %String
{
	If '$Data(^Contrast.TestWeather("stub"), control) Quit ""
	If $$$ISERR(..Gate()) Quit ""
	Quit $ListGet(control, 1)
}

/// The live fetch's stand-in: the readings of the kind set, or an error status and our own message for
/// <code>fail</code>.
ClassMethod Fetch(Output readings As %DynamicArray, Output message As %String) As %Status
{
	Set readings = [], message = ""
	Set kind = ..Kind()
	If kind = "" Quit ##class(Contrast.Engine).Error("not_found", , "the stub weather feed is not set")
	If kind = "fail" {
		Set message = "the stub weather feed fails, as it was set to"
		Quit $$$ERROR($$$GeneralError, message)
	}
	Set newest = ..NewestHour()
	Set run = +##class(Contrast.Setup).Setting("CONTRAST_HUMIDITY_MIN_HOURS")
	For hour = newest - ..#HOURS + 1:1:newest {
		// The gap: the hour after the older run is not answered, so that run ends there.
		Continue:(kind = "gap")&&(hour = (newest - run))
		Set at = ##class(Contrast.Weather.Readings).Stamp(hour)
		If kind = "damp" {
			Set pct = $Select(hour > (newest - 5): 85, 1: 60)
		} ElseIf kind = "gap" {
			Set pct = $Select(hour >= (newest - (2 * run)): 85, 1: 60)
		} Else {
			Set pct = 60
		}
		Do readings.%Push({"observedAt": (at), "relativeHumidityPct": (pct)})
		Set ^Contrast.TestWeather("observed", at) = ""
	}
	Quit $$$OK
}

/// The hour number of the time <var>minutes</var> minutes before <var>now</var>.
ClassMethod HourBefore(now As %TimeStamp, minutes As %Integer) As %Integer [ Private ]
{
	Set h = $ZDateTimeH(now, 3, 1)
	Set seconds = ($Piece(h, ",") * 86400) + $Piece(h, ",", 2) - (minutes * 60)
	Quit seconds \ 3600
}

/// The test hooks' gate: OK with <code>CONTRAST_TEST_MODE</code> 1, else <code>not_found</code>.
ClassMethod Gate() As %Status [ Private ]
{
	Set mode = ""
	Try {
		Set mode = ##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE")
	} Catch {
		Set mode = ""
	}
	If mode = "1" Quit $$$OK
	Quit ##class(Contrast.Engine).Error("not_found", , "test hooks are off (CONTRAST_TEST_MODE is not 1)")
}

}
