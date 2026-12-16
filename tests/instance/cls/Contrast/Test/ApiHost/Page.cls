/// The description and page of <class>Contrast.Test.ApiHost.Dispatch</class>: <class>Contrast.REST.ApiPage</class> with a
/// description of its own, given as JSON, a page folder of its own and a title of its own, all under <method>Root</method>.
/// The tests write the description from <xdata>Lockers</xdata> and remove the folder afterwards.
Class Contrast.Test.ApiHost.Page Extends Contrast.REST.ApiPage
{

/// The description, as JSON.
Parameter DESCRIPTION = "description.json";

/// The page's built files.
Parameter PAGEFILES = "page/";

/// The API's name.
Parameter TITLE = "Lockers API";

/// The global that counts each time the YAML step runs for this class.
Parameter YAMLCOUNT = "^Contrast.Test.ApiHost(""yaml"")";

/// The application's description, written to the description's file by the tests.
XData Lockers [ MimeType = application/json ]
{
{
  "openapi": "3.1.0",
  "info": {
    "title": "Lockers API",
    "version": "2.4.0",
    "x-api-page": {
      "firstCall": "listLockers",
      "label": "Lockers"
    }
  },
  "servers": [
    {
      "url": "/api/contrast-apihost-test"
    }
  ],
  "paths": {
    "/lockers": {
      "get": {
        "operationId": "listLockers",
        "summary": "Every locker and how many of its doors are free.",
        "responses": {
          "200": {
            "description": "The lockers."
          }
        }
      }
    }
  }
}
}

/// The folder of the description and the page: one of its own in the instance's manager folder.
ClassMethod Root() As %String
{
	Quit ##class(%File).NormalizeDirectory("contrast-apihost-test", $System.Util.ManagerDirectory())
}

/// The YAML step, counted in <parameter>YAMLCOUNT</parameter> each time it runs, then run as the class runs it.
ClassMethod YamlAsJson(path As %String) As %String
{
	Set @..#YAMLCOUNT = $Get(@..#YAMLCOUNT) + 1
	Quit ##super(path)
}

}
