/// A small REST application of its own, used only by the tests, with no description written for it: three routes of
/// its own, and <class>Contrast.REST.ApiPage</class> mounted under <code>/reference</code> by
/// <class>Contrast.Test.ApiHost.BarePage</class>, which names no description, so the page shows the routes the
/// instance itself discovers from this route map. One more route, <code>/manual</code>, is served by that page's class
/// too, so the page leaves it out.
Class Contrast.Test.ApiHost.Bare Extends %CSP.REST
{

Parameter HandleCorsRequest = 0;

Parameter UseSession = 0;

XData UrlMap [ XMLNamespace = "http://www.intersystems.com/urlmap" ]
{
<Routes>
<!-- Every bin and how many packs it holds. -->
<Route Url="/bins" Method="GET" Call="listBins"/>
<!-- One bin and how many packs it holds. -->
<Route Url="/bins/:binId" Method="GET" Call="getBin"/>
<!-- Records a count of one bin. -->
<Route Url="/bins/:binId/count" Method="POST" Call="countBin"/>
<Route Url="/manual" Method="GET" Call="Contrast.Test.ApiHost.BarePage:getPage"/>
<Map Prefix="/reference" Forward="Contrast.Test.ApiHost.BarePage"/>
</Routes>
}

/// <code>GET /bins</code>.
ClassMethod listBins() As %Status
{
	Quit ..Answer([{"bin": "A1", "packs": 12}, {"bin": "A2", "packs": 0}])
}

/// <code>GET /bins/:binId</code>: <code>404</code> for a bin other than A1 and A2.
ClassMethod getBin(binId As %String) As %Status
{
	Set packs = $Case(binId, "A1": 12, "A2": 0, : "")
	If packs = "" Set %response.Status = "404 Not Found" Quit ..Answer({"code": "not_found"})
	Quit ..Answer({"bin": (binId), "packs": (packs)})
}

/// <code>POST /bins/:binId/count</code>: answers what it was sent and keeps nothing.
ClassMethod countBin(binId As %String) As %Status
{
	Quit ..Answer({"bin": (binId), "counted": 1})
}

/// Writes <var>body</var> as JSON.
ClassMethod Answer(body As %DynamicAbstractObject) As %Status
{
	Set %response.ContentType = "application/json", %response.CharSet = "utf-8"
	Write body.%ToJSON()
	Quit $$$OK
}

}
