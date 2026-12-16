/// A small REST application of its own, used only by the tests, that mounts <class>Contrast.REST.ApiPage</class> at a
/// prefix of its route map, as any application of the instance could: its own route <code>GET /lockers</code>, and
/// under <code>/reference</code> its description and the page that renders it, served by
/// <class>Contrast.Test.ApiHost.Page</class>.
/// <p>It lets a request through only when it carries the header <code>X-Host-Allow: 1</code>, and answers every other
/// one 403 itself: a check of its own, which the routes it forwards to the page's class meet like its own route.</p>
Class Contrast.Test.ApiHost.Dispatch Extends %CSP.REST
{

Parameter HandleCorsRequest = 0;

Parameter UseSession = 0;

XData UrlMap [ XMLNamespace = "http://www.intersystems.com/urlmap" ]
{
<Routes>
<Route Url="/lockers" Method="GET" Call="getLockers"/>
<Map Prefix="/reference" Forward="Contrast.Test.ApiHost.Page"/>
</Routes>
}

/// The application's own check, before any route of its map, its forwarded prefix included.
ClassMethod OnPreDispatch(url As %String, method As %String, ByRef continue As %Boolean) As %Status
{
	Set continue = 1
	If $Get(%request.CgiEnvs("HTTP_X_HOST_ALLOW")) = "1" Quit $$$OK
	Set continue = 0
	Set %response.Status = "403 Forbidden"
	Set %response.ContentType = "application/json", %response.CharSet = "utf-8"
	Write {"refusedBy": "host"}.%ToJSON()
	Quit $$$OK
}

/// <code>GET /lockers</code>: the application's one route of its own.
ClassMethod getLockers() As %Status
{
	Set %response.ContentType = "application/json", %response.CharSet = "utf-8"
	Write [{"id": "L1", "free": 3}, {"id": "L2", "free": 0}].%ToJSON()
	Quit $$$OK
}

}
