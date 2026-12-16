/// The live humidity source: the hourly relative humidity of the public Open-Meteo forecast service for the
/// warehouse's coordinates.
/// <p>It is called only when whoever installs Contrast sets <code>CONTRAST_WEATHER_SOURCE=live</code>; the demo and a
/// default install replay the recorded humidity from Contrast's own network and nothing leaves the machine. The request carries the warehouse's latitude and
/// longitude and nothing else of ours. A fetch that fails stores nothing and never falls back to the fixture.</p>
Class Contrast.Weather.Live [ Abstract ]
{

/// The service's address.
Parameter ADDRESS = "https://api.open-meteo.com/v1/forecast";

/// Who records the live readings, as the weather status (<code>GET /contrast/api/v1/weather/status</code>) names it.
Parameter PROVIDER = "Open-Meteo forecast API";

/// The credit Open-Meteo's licence asks for, as the weather status gives it with the live readings.
Parameter CREDIT = "Weather data by Open-Meteo.com";

/// Seconds a fetch waits for the service.
Parameter TIMEOUT = 15;

/// Seconds the second, brief try of an <code>http</code> host that did not answer waits (<method>Reach</method>).
Parameter REACHSECONDS = 1;

/// The client SSL configuration in %SYS the fetch uses, made by the install: it verifies the service's certificate
/// against the system's certificate bundle. The configurations the image comes with accept any certificate, so none
/// of them is used.
Parameter SSLCONFIG = "Contrast.Client.SSL";

/// The request's address for the two coordinates: the last two days of hourly relative humidity and today's, in UTC.
ClassMethod Address(latitude As %String, longitude As %String) As %String
{
	Quit ..#ADDRESS_"?latitude="_latitude_"&longitude="_longitude_"&hourly=relative_humidity_2m&past_days=2&forecast_days=1&timezone=UTC"
}

/// The coordinates of the warehouse <code>CONTRAST_LOCATION_ID</code>, from the product's Location record
/// (<code>"40.264070, -76.795410"</code>), split at the comma. An error status naming the location when the record or
/// its coordinates are missing or are not two numbers.
ClassMethod Coordinates(Output latitude As %String, Output longitude As %String) As %Status
{
	Set latitude = "", longitude = ""
	Set locationId = ##class(Contrast.Setup).Setting("CONTRAST_LOCATION_ID")
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT coordinates FROM SC_Data.Location WHERE uid = ?", locationId)
	If rs.%SQLCODE < 0 Quit $$$ERROR($$$GeneralError, "the coordinates of "_locationId_" were not read: SQLCODE "_rs.%SQLCODE)
	If 'rs.%Next() Quit $$$ERROR($$$GeneralError, "the location "_locationId_" has no record")
	Set text = rs.coordinates
	Set lat = $ZStrip($Piece(text, ","), "<>W"), lon = $ZStrip($Piece(text, ",", 2), "<>W")
	If (lat = "") || (lon = "") || ('$IsValidNum(lat)) || ('$IsValidNum(lon)) || ($Length(text, ",") '= 2) {
		Quit $$$ERROR($$$GeneralError, "the location "_locationId_" has no coordinates as latitude, longitude")
	}
	Set latitude = lat, longitude = lon
	Quit $$$OK
}

/// One fetch: <var>readings</var> is <code>[{observedAt, relativeHumidityPct}]</code>, each a whole UTC hour up to the
/// current one; hours still to come and hours with no value are left out. In test mode with the stub set
/// (<code>Contrast.Weather.Stub</code>) the stub answers instead and no request leaves the machine; in test mode without
/// it the fetch is refused, so a test never reaches the service. The request is <method>Send</method>'s, over
/// <parameter>SSLCONFIG</parameter>: no request is made while that configuration is refused, the service's host name is
/// checked, and a connection that does not verify ends the fetch with no second try: the next pass asks again. A
/// failure answers an error status, <var>message</var> in our own words, never the service's body, and <var>kind</var>
/// as <method>Send</method> gives it, <code>content</code> for an answer that is not hourly humidity, and
/// <code>connection</code> for a failure before any request (the stub's, the test mode's refusal, the coordinates, an
/// error of ours), since no answer was read.
ClassMethod Fetch(Output readings As %DynamicArray, Output message As %String, Output kind As %String) As %Status
{
	Set readings = [], message = "", kind = ""
	If ##class(Contrast.Weather.Stub).Kind() '= "" {
		Set sc = ##class(Contrast.Weather.Stub).Fetch(.readings, .message)
		Set:$$$ISERR(sc) kind = "connection"
		Quit sc
	}
	If ##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE") = "1" {
		Set message = "in test mode the live source answers only through the stub", kind = "connection"
		Quit $$$ERROR($$$GeneralError, message)
	}
	Set sc = $$$OK
	Try {
		Set sc = ..Coordinates(.latitude, .longitude)
		If $$$ISERR(sc) {
			Set message = "the warehouse's coordinates could not be read", kind = "connection"
			Quit
		}
		Set sc = ..Send(..Address(latitude, longitude), ..#SSLCONFIG, .body, .message, , , , .kind)
		Quit:$$$ISERR(sc)
		Set sc = ..Parse(body, .readings)
		If $$$ISERR(sc) Set message = "the weather service's answer was not hourly humidity", readings = [], kind = "content"
	} Catch ex {
		Set message = "the weather fetch stopped on an error of ours", sc = ex.AsStatus(), readings = [], kind = "connection"
	}
	Quit sc
}

/// The request for <var>address</var>, by its scheme. For <code>https</code>, over the SSL configuration
/// <var>ssl</var>: a secure connection to the address's host, and to its port when it names one, that checks the host
/// name against the server's certificate. For <code>http</code>, a plain connection with no SSL configuration, for an
/// address on Contrast's own network such as the replay feed. Opening the connection and waiting for the answer are
/// each bounded by <var>timeout</var> seconds (<parameter>TIMEOUT</parameter> when empty). Nothing is sent.
ClassMethod Request(address As %String, ssl As %String, timeout As %Integer = "") As %Net.HttpRequest
{
	Set request = ##class(%Net.HttpRequest).%New()
	Set host = $Piece($Piece(address, "://", 2), "/")
	Set request.Server = $Piece(host, ":")
	If ..Scheme(address) = "http" {
		Set request.Https = 0, request.SSLCheckServerIdentity = 0
	} Else {
		Set request.Https = 1, request.SSLConfiguration = ssl
		Set request.SSLCheckServerIdentity = 1
	}
	If $Piece(host, ":", 2) '= "" Set request.Port = $Piece(host, ":", 2)
	Set:timeout="" timeout = ..#TIMEOUT
	Set request.Timeout = timeout, request.OpenTimeout = timeout
	Quit request
}

/// The scheme of <var>address</var> in lower case: <code>http</code>, <code>https</code>, or what else it names
/// before <code>://</code> ("" when it names none).
ClassMethod Scheme(address As %String) As %String
{
	If address '[ "://" Quit ""
	Quit $ZConvert($Piece(address, "://"), "L")
}

/// One GET of <var>address</var> (<method>Request</method>), never tried twice. <var>who</var> names the server in
/// the messages, and <var>timeout</var> bounds opening the connection and waiting for the answer, in seconds. For an
/// <code>https</code> address, while <method>Tls</method> refuses the configuration <var>ssl</var> no request is made
/// and <var>request</var> stays "", and a connection whose certificate or host name does not verify is the server's
/// refusal (<method>Refusal</method>). On an answer 200, <var>body</var> is its body; otherwise an error status,
/// <var>message</var> in our own words and <var>kind</var>: <code>connection</code> (refused, no such host, or a secure
/// connection that does not verify), <code>timeout</code> (no connection or no answer within <var>timeout</var>
/// seconds) or <code>http</code> (an answer other than 200). The request's own error is the same for a refused
/// connection, a host with no address and one that never answers, so for an <code>http</code> address the host is
/// tried once more, briefly, to tell them apart (<method>Reach</method>). An <code>https</code> address is never
/// opened outside its verified configuration: there, a request that failed only once its whole time had passed is
/// <code>timeout</code>, and any other failure <code>connection</code>.
ClassMethod Send(address As %String, ssl As %String, Output body, Output message As %String, Output request, who As %String = "the weather service", timeout As %Integer = "", Output kind As %String) As %Status
{
	Set body = "", message = "", request = "", kind = ""
	Set:timeout="" timeout = ..#TIMEOUT
	Set secure = (..Scheme(address) '= "http")
	Set connection = $Select(who = "the weather service": "the weather service's connection", 1: "the connection to "_who)
	If secure && '..Tls(ssl, .why) {
		Set message = connection_" would not be verified: "_why, kind = "connection"
		Quit $$$ERROR($$$GeneralError, message)
	}
	Set request = ..Request(address, ssl, timeout)
	Set started = $ZHorolog
	Set sc = request.Get("/"_$Piece($Piece(address, "://", 2), "/", 2, *))
	Set took = $ZHorolog - started
	If $$$ISERR(sc) {
		Set why = $Select(secure: ..Refusal(sc, ssl, request.Server), 1: "")
		If why '= "" {
			Set message = connection_" was refused: "_why, kind = "connection"
		} Else {
			Set late = (took >= (timeout - 0.5))
			If secure {
				Set reach = $Select(late: "open", 1: "refused")
			} Else {
				Set port = request.Port
				Set:port="" port = 80
				Set reach = ..Reach(request.Server, port, ..#REACHSECONDS)
			}
			If (reach = "timeout") || ((reach = "open") && late) {
				Set message = who_" did not answer within "_timeout_" seconds", kind = "timeout"
			} Else {
				Set message = who_" did not answer", kind = "connection"
			}
		}
		Quit $$$ERROR($$$GeneralError, message)
	}
	Set code = request.HttpResponse.StatusCode
	If code '= 200 {
		Set message = who_" answered "_code, kind = "http"
		Quit $$$ERROR($$$GeneralError, message)
	}
	Set body = request.HttpResponse.Data
	Quit $$$OK
}

/// What one TCP connection to <var>host</var> and <var>port</var> meets within <var>seconds</var>: <code>open</code>
/// (it was accepted, and closed at once with nothing sent), <code>refused</code>, <code>nohost</code> (the name has no
/// address), <code>timeout</code> (no answer in that time) or <code>other</code>.
ClassMethod Reach(host As %String, port As %Integer, seconds As %Numeric) As %String [ Language = python ]
{
	import socket
	try:
		found = socket.getaddrinfo(host, int(port), type=socket.SOCK_STREAM)
	except socket.gaierror:
		return "nohost"
	except Exception:
		return "other"
	family, kind, proto, _, address = found[0]
	connection = socket.socket(family, kind, proto)
	connection.settimeout(float(seconds))
	try:
		connection.connect(address)
		return "open"
	except socket.timeout:
		return "timeout"
	except ConnectionRefusedError:
		return "refused"
	except OSError:
		return "other"
	finally:
		connection.close()
}

/// Reads the service's answer (<code>hourly.time</code> and <code>hourly.relative_humidity_2m</code>, UTC hours as
/// <code>YYYY-MM-DDTHH:MM</code>) into <var>readings</var>, leaving out hours after the current UTC hour and hours with
/// no value.
ClassMethod Parse(body As %Stream.Object, Output readings As %DynamicArray) As %Status
{
	Set readings = []
	Try {
		Set answer = ##class(%DynamicAbstractObject).%FromJSON(body)
		Set times = answer.hourly.time, values = answer.hourly."relative_humidity_2m"
	} Catch {
		Set answer = ""
	}
	If '$IsObject(answer) || '$IsObject($Get(times)) || '$IsObject($Get(values)) || (times.%Size() '= values.%Size()) {
		Quit $$$ERROR($$$GeneralError, "the answer has no hourly humidity")
	}
	Set nowHour = ##class(Contrast.Weather.Readings).Hour(##class(Contrast.Weather.Readings).Now())
	For i = 0:1:times.%Size() - 1 {
		Set at = ##class(Contrast.Weather.Readings).FromInstant(times.%Get(i))
		Continue:at=""
		Continue:##class(Contrast.Weather.Readings).Hour(at)>nowHour
		Continue:values.%GetTypeOf(i)'="number"
		Do readings.%Push({"observedAt": (at), "relativeHumidityPct": ($Normalize(values.%Get(i), 0))})
	}
	Quit $$$OK
}

/// Whether the SSL configuration <var>config</var> can carry a request to the service: it exists in %SYS, is a client
/// configuration, is enabled, verifies the server's certificate (<code>VerifyPeer</code>), and its certificate file
/// can be read, so that an untrusted certificate is refused; the fetch also checks the host name. When not,
/// <var>why</var> says what is missing and no request is made.
/// <p>A process that may read the system database (the install, every start, the production's own jobs) reads the
/// configuration itself, and for <parameter>SSLCONFIG</parameter> keeps that verdict where Contrast's own role can read
/// it (<method>Keep</method>). A process that may not, such as a request to Contrast's API, whose role reads no system
/// database, goes by the kept verdict instead (<method>Kept</method>): the connection itself still verifies with the
/// configuration as it is in %SYS, and a configuration found not to verify is kept as such, so a request refuses it.</p>
ClassMethod Tls(config As %String, Output why As %String) As %Boolean
{
	Set why = ""
	Set state = ..Inspect(config, .why, .caFile)
	If state = -1 Quit ..Kept(config, .why)
	If config = ..#SSLCONFIG Do ..Keep(state, caFile, why)
	Quit state
}

/// The verdict on the SSL configuration <var>config</var> read in %SYS, as <method>Tls</method> gives it: 1 when it can
/// carry a request, 0 when it cannot (<var>why</var> says why), and -1 only when this process may not read the system
/// database the configurations are kept in. An error while reading them is 0, with the error in <var>why</var>, so the
/// check fails closed instead of falling back to a verdict kept earlier. <var>caFile</var> is its certificate file.
ClassMethod Inspect(config As %String, Output why As %String, Output caFile As %String) As %Integer [ Private ]
{
	Set why = "", caFile = ""
	If '$SYSTEM.Security.Check("%DB_IRISSYS", "READ") Quit -1
	Try {
		New $Namespace
		Set $Namespace = "%SYS"
		Set state = 0
		// The configurations are kept in the security database, and Exists answers 0 when it may not be read.
		If '$SYSTEM.Security.Check("%DB_IRISSECURITY", "READ") $$$ThrowStatus($$$ERROR($$$GeneralError, "this process may not read %DB_IRISSECURITY, where the configurations are kept"))
		If '##class(Security.SSLConfigs).Exists(config, .ssl) {
			Set why = "the SSL configuration "_config_" does not exist"
		} Else {
			Set caFile = ssl.CAFile
			If ssl.Type '= 0 {
				Set why = "the SSL configuration "_config_" is not a client configuration"
			} ElseIf 'ssl.Enabled {
				Set why = "the SSL configuration "_config_" is not enabled"
			} ElseIf '(ssl.VerifyPeer # 2) {
				Set why = "the SSL configuration "_config_" does not verify the server's certificate"
			} ElseIf caFile = "" {
				Set why = "the SSL configuration "_config_" names no certificate file"
			} ElseIf '..Readable(caFile) {
				Set why = "the certificate file "_caFile_" of the SSL configuration "_config_" cannot be read"
			} Else {
				Set state = 1
			}
		}
	} Catch ex {
		Set state = 0, why = "the SSL configuration "_config_" could not be read: "_ex.DisplayString()
	}
	Quit state
}

/// Keeps the verdict on <parameter>SSLCONFIG</parameter> in <code>^Contrast.Config("clientSSL")</code>, in the namespace
/// of Contrast's data, which Contrast's API role reads: <code>$ListBuild(name, verifies, certificate file, why)</code>,
/// with the time it was last changed in <code>^Contrast.Config("clientSSL", "at")</code>. Written only when it changes.
/// It never fails its caller.
ClassMethod Keep(verifies As %Boolean, caFile As %String, why As %String) [ Private ]
{
	Try {
		Set record = $ListBuild(..#SSLCONFIG, +verifies, caFile, why)
		If $Get(^Contrast.Config("clientSSL")) '= record {
			Set ^Contrast.Config("clientSSL") = record
			Set ^Contrast.Config("clientSSL", "at") = $ZDateTime($ZTimeStamp, 3, 1)
		}
	} Catch {
	}
}

/// The kept verdict on the SSL configuration <var>config</var>, for a process that may not read %SYS: 1 only when it is
/// <parameter>SSLCONFIG</parameter>, the verdict kept says it verifies, and its certificate file can be read here.
/// Otherwise 0, with <var>why</var> saying why: the verdict kept, or that none is kept.
ClassMethod Kept(config As %String, Output why As %String) As %Boolean
{
	Set why = "", ok = 0
	Try {
		Set record = $Get(^Contrast.Config("clientSSL"))
		If (config '= ..#SSLCONFIG) || (record = "") || ($ListGet(record, 1) '= config) {
			Set why = "the SSL configuration "_config_" could not be read, and no verdict on it is kept"
		} ElseIf '$ListGet(record, 2) {
			Set why = $ListGet(record, 4)
			Set:why="" why = "the SSL configuration "_config_" was found not to verify"
		} ElseIf ($ListGet(record, 3) = "") || '..Readable($ListGet(record, 3)) {
			Set why = "the certificate file "_$ListGet(record, 3)_" of the SSL configuration "_config_" cannot be read"
		} Else {
			Set ok = 1
		}
	} Catch {
		Set why = "the SSL configuration "_config_" could not be read", ok = 0
	}
	Quit ok
}

/// Whether <var>file</var> exists, is not empty and opens for reading.
ClassMethod Readable(file As %String) As %Boolean [ Private ]
{
	If '##class(%File).Exists(file) || (##class(%File).GetFileSize(file) <= 0) Quit 0
	Set handle = ##class(%File).%New(file)
	Set ok = ''handle.Open("R")
	Do handle.Close()
	Quit ok
}

/// When the error status <var>sc</var> of a request over the configuration <var>config</var> to <var>server</var>
/// is a refused secure connection, the reason in plain words: the certificate was not trusted or the handshake
/// failed (6085), the certificate does not name the server (6156), or no configuration was given (6159). "" for
/// any other error.
ClassMethod Refusal(sc As %Status, config As %String, server As %String) As %String
{
	Set codes = ","_$SYSTEM.Status.GetErrorCodes(sc)_","
	If codes [ ",6156," Quit "the certificate of "_server_" does not name it"
	If codes [ ",6085," Quit "the secure connection to "_server_" did not verify with "_config_" (its certificate is not trusted, or the handshake failed)"
	If codes [ ",6159," Quit "no SSL configuration was given for "_server
	Quit ""
}

}
