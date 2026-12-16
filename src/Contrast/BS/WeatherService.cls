/// The production item that reads the warehouse's humidity: it is called every <code>CallInterval</code> seconds (60)
/// and makes one weather pass (<code>Contrast.Weather.Service.Pass</code>) when the last read failed or
/// <parameter>EVERYSECONDS</parameter> have passed since the last pass, so a feed put right is read within a minute.
/// A pass reads the recorded humidity over HTTP from the feed <code>CONTRAST_WEATHER_REPLAY_URL</code> names, by
/// default the weather container on Contrast's own network, by a direct HTTP call from this item; or, when whoever
/// installs Contrast sets the live source, it fetches the public weather service over the client SSL configuration the
/// install made (<code>Contrast.Weather.Live</code>'s <code>SSLCONFIG</code>), never one chosen on the item. A read
/// that fails stores nothing.
/// <p>It does nothing until the first start has switched the triggers on. <method>TestRun</method> is the test hook
/// that makes one pass at once.</p>
Class Contrast.BS.WeatherService Extends Ens.BusinessService
{

/// The inbound adapter calls the service every <code>CallInterval</code> seconds.
Parameter ADAPTER = "Ens.InboundAdapter";

/// Seconds between two passes while reads work.
Parameter EVERYSECONDS = 600;

/// One call of the adapter: nothing while <code>^Contrast.Config("triggers")</code> is not 1, nothing while the last
/// pass is less than <parameter>EVERYSECONDS</parameter> old and its read did not fail (<method>Due</method>), then
/// one pass that does not wait for another one. A pass that finds another running is not an error: the next call
/// tries again.
Method OnProcessInput(pInput As %RegisteredObject, Output pOutput As %RegisteredObject) As %Status
{
	Set pOutput = ""
	If $Get(^Contrast.Config("triggers")) '= 1 Quit $$$OK
	If '..Due() Quit $$$OK
	Set sc = ##class(Contrast.Weather.Service).Pass(0, "", .detail)
	If $$$ISERR(sc) && ($System.Status.GetErrorText(sc) [ "weather pass busy") Quit $$$OK
	Quit sc
}

/// Whether a pass is due: when no pass has reported yet, when the last read failed (a failure is kept), or when the
/// last pass (<code>^Contrast.Weather("reportedAt")</code>, UTC) is <parameter>EVERYSECONDS</parameter> old or older.
ClassMethod Due() As %Boolean
{
	Set last = $Get(^Contrast.Weather("reportedAt"))
	If (last = "") || $Data(^Contrast.Weather("fetchFailed")) Quit 1
	Set now = $ZDateTimeH(##class(Contrast.Weather.Readings).Now(), 3, 1), at = $ZDateTimeH(last, 3, 1)
	Quit ((($Piece(now, ",") - $Piece(at, ",")) * 86400) + $Piece(now, ",", 2) - $Piece(at, ",", 2)) >= ..#EVERYSECONDS
}

/// Test hook: one pass at once, waiting for one that is running; answers the pass's own status. Only with
/// <code>CONTRAST_TEST_MODE</code> 1; otherwise refused as <code>not_found</code>, and nothing is read or written. It is
/// no route.
ClassMethod TestRun() As %Status
{
	Set mode = ""
	Try {
		Set mode = ##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE")
	} Catch {
		Set mode = ""
	}
	If mode '= "1" Quit ##class(Contrast.Engine).Error("not_found", , "test hooks are off (CONTRAST_TEST_MODE is not 1)")
	Quit ##class(Contrast.Weather.Service).Pass(##class(Contrast.Weather.Service).#WAITSECONDS, "", .detail)
}

}
