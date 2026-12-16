/// The hourly humidity readings of one source, kept in <code>Contrast.Data.WeatherObservation</code>, and the hour
/// arithmetic the weather classes share.
/// <p>A reading is stored once per source and UTC hour: a repeated poll, or a second replay of the file, changes
/// nothing. Times are UTC throughout, written as <code>YYYY-MM-DD HH:00:00</code> in the table and as an instant
/// (<code>YYYY-MM-DDTHH:00:00Z</code>) in an answer.</p>
Class Contrast.Weather.Readings [ Abstract ]
{

/// Stores each reading of <var>readings</var> (<code>[{observedAt, relativeHumidityPct}]</code>, <code>observedAt</code>
/// a UTC hour as a time stamp) as a row of <var>source</var> for the warehouse, unless a row of that source and hour
/// exists. <var>added</var> is the number of rows written. A reading that is not a whole hour or not a whole per cent
/// from 0 to 100 is refused, with nothing of the call stored when the caller rolls back.
ClassMethod Store(source As %String, readings As %DynamicArray, fetchedAt As %TimeStamp, Output added As %Integer) As %Status
{
	Set added = 0, sc = $$$OK
	Try {
		Set locationId = ##class(Contrast.Setup).Setting("CONTRAST_LOCATION_ID")
		Set iter = readings.%GetIterator()
		While iter.%GetNext(.i, .reading) {
			Set at = reading.observedAt, pct = reading.relativeHumidityPct
			If '..IsHour(at) $$$ThrowStatus($$$ERROR($$$GeneralError, "reading "_(i + 1)_" of "_source_" is not a whole UTC hour"))
			If (pct = "") || (pct '= (pct \ 1)) || (pct < 0) || (pct > 100) {
				$$$ThrowStatus($$$ERROR($$$GeneralError, "reading "_(i + 1)_" of "_source_" is not a whole per cent from 0 to 100"))
			}
			Continue:##class(Contrast.Data.WeatherObservation).KeyIdxExists(source, at)
			Set row = ##class(Contrast.Data.WeatherObservation).%New()
			Set row.source = source, row.observedAt = at, row.locationId = locationId
			Set row.relativeHumidityPct = +pct, row.fetchedAt = fetchedAt
			$$$ThrowOnError(row.%Save())
			Set added = added + 1
		}
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit sc
}

/// The newest <code>observedAt</code> of <var>source</var>, "" when it has no reading.
ClassMethod Newest(source As %String) As %TimeStamp
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 observedAt FROM Contrast_Data.WeatherObservation WHERE source = ? ORDER BY observedAt DESC", source)
	If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "the newest reading of "_source_" was not read: SQLCODE "_rs.%SQLCODE))
	Quit $Select(rs.%Next(): rs.observedAt, 1: "")
}

/// The humidity of <var>source</var> at the hour <var>at</var>, "" when there is no reading.
ClassMethod At(source As %String, at As %TimeStamp) As %String
{
	Set row = ##class(Contrast.Data.WeatherObservation).KeyIdxOpen(source, at)
	Quit $Select($IsObject(row): row.relativeHumidityPct, 1: "")
}

/// The readings of <var>source</var> from <var>hours</var> minus one hours before <var>lastAt</var> up to
/// <var>lastAt</var>, oldest first, as <code>[{observedAt, relativeHumidity}]</code> with <code>observedAt</code> an
/// instant. An empty array when <var>lastAt</var> is "".
ClassMethod Window(source As %String, lastAt As %TimeStamp, hours As %Integer) As %DynamicArray
{
	Set out = []
	If lastAt = "" Quit out
	Set firstAt = ..Stamp(..Hour(lastAt) - hours + 1)
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT observedAt, relativeHumidityPct FROM Contrast_Data.WeatherObservation WHERE source = ? AND observedAt >= ? AND observedAt <= ? ORDER BY observedAt", source, firstAt, lastAt)
	If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "the readings of "_source_" were not read: SQLCODE "_rs.%SQLCODE))
	While rs.%Next() {
		Do out.%Push({"observedAt": (..Instant(rs.observedAt)), "relativeHumidity": (+rs.relativeHumidityPct)})
	}
	If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "the readings of "_source_" were not read: SQLCODE "_rs.%SQLCODE))
	Quit out
}

/// The number of whole hours from 1840-12-31 to the hour of <var>stamp</var> (a time stamp; its minutes and seconds
/// are dropped), so consecutive hours differ by 1.
ClassMethod Hour(stamp As %TimeStamp) As %Integer
{
	Set h = $ZDateTimeH($Extract(stamp, 1, 19), 3, 1)
	Quit ($Piece(h, ",") * 24) + ($Piece(h, ",", 2) \ 3600)
}

/// The time stamp of the hour number <var>hour</var> of <method>Hour</method>.
ClassMethod Stamp(hour As %Integer) As %TimeStamp
{
	Quit $ZDateTime((hour \ 24)_","_((hour # 24) * 3600), 3, 1, 0)
}

/// The current UTC time as a time stamp.
ClassMethod Now() As %TimeStamp
{
	Quit $ZDateTime($ZTimeStamp, 3, 1, 0)
}

/// A time stamp as an instant of the API: <code>2026-12-11 03:00:00</code> gives <code>2026-12-11T03:00:00Z</code>;
/// "" gives "".
ClassMethod Instant(stamp As %TimeStamp) As %String
{
	If stamp = "" Quit ""
	Quit $Translate($Extract(stamp, 1, 19), " ", "T")_"Z"
}

/// An instant of the file or the service (<code>2026-12-11T03:00:00Z</code>, or <code>2026-12-11T03:00</code>) as a
/// time stamp; "" when it is not one.
ClassMethod FromInstant(instant As %String) As %TimeStamp
{
	Set text = $Translate($Piece(instant, "Z"), "T", " ")
	If $Length(text) = 16 Set text = text_":00"
	If '..IsHour(text) Quit ""
	Quit text
}

/// 1 when <var>stamp</var> is a valid time stamp on a whole hour.
ClassMethod IsHour(stamp As %String) As %Boolean
{
	If stamp '? 4N1"-"2N1"-"2N1" "2N1":00:00" Quit 0
	Set ok = 1
	Try {
		Set check = $ZDateTime($ZDateTimeH(stamp, 3, 1), 3, 1, 0)
		Set ok = (check = stamp)
	} Catch {
		Set ok = 0
	}
	Quit ok
}

}
